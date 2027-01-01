"""Blender proof using the indexed Godot models and gameplay camera. Requires godot on PATH."""
from pathlib import Path
from math import pi, sin, cos, radians
from mathutils import Vector, Matrix
import bpy
import re,sys,ast
import json, shutil, subprocess, tempfile

game=Path(__file__).resolve().parents[1] / 'game'
mesh=(game/'scripts/world/tabletop_mesh.gd').read_text()
rig=(game/'scripts/world/camera_rig.gd').read_text()
def profile(key):
    return ast.literal_eval(re.search(r'const '+key+r'\s*:=\s*(\[.*?\n\])',mesh,re.S).group(1))
def color(hex):
    return Vector(tuple((max(0,min(1,v/255))+.055)**2.4/(1.055**2.4) if v>=10 else v/255/12.92 for v in bytes.fromhex(hex)))
def param(name): return float(re.search(r'const '+name+r': float = (.*)',rig).group(1))
yaw=param('BASE_AZIMUTH_OFFSET')
pitch=radians(param('BASE_PITCH_DEG'))
rt=Vector((cos(yaw),sin(yaw),0))
back=Vector((-sin(yaw),cos(yaw),0))
up=Vector((0,0,1))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene

def material(name, hue, rough=.3, metal=0, glow=0):
    m=bpy.data.materials.new(name)
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value=(*hue,1)
    p.inputs['Metallic'].default_value=metal
    p.inputs['Roughness'].default_value=rough
    p.inputs['Emission Color'].default_value=(*hue,1)
    p.inputs['Emission Strength'].default_value=glow
    return m

def game_pieces():
    """Read actual triangles in an empty project without touching the save or importing assets."""
    with tempfile.TemporaryDirectory(prefix="moon-models-") as folder:
        temp = Path(folder)
        (temp / "project.godot").write_text("config_version=5\n")
        (temp / "tabletop_mesh.gd").write_text(mesh)
        (temp / "read_meshes.gd").write_text("""
extends SceneTree
const Models := preload("res://tabletop_mesh.gd")
func _initialize() -> void:
    var solids := []
    for water in [true, false]:
        var data := Models.piece(water).surface_get_arrays(0)
        var points := []
        var faces := []
        var bands := []
        for point: Vector3 in data[Mesh.ARRAY_VERTEX]:
            points.append([point.x, -point.z, point.y])
        var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
        for i in range(0, indices.size(), 3):
            faces.append([indices[i], indices[i+2], indices[i+1]])
            bands.append(int(data[Mesh.ARRAY_TEX_UV2][indices[i]].x))
        solids.append([points, faces, bands])
    var out := FileAccess.open("res://solids.json", FileAccess.WRITE)
    out.store_string(JSON.stringify(solids))
    out.close()
    quit()
""")
        subprocess.run([shutil.which("godot") or "godot", "--headless", "--audio-driver", "Dummy",
                        "--path", folder, "--script", "res://read_meshes.gd"], timeout=25, check=True)
        return json.loads((temp / "solids.json").read_text())


def piece(data, pos, water):
    points, faces, bands = data
    name = "Aquamarine" if water else "Brazier"
    model = bpy.data.meshes.new(name)
    model.from_pydata(points, [], faces)
    tones = ["192132", "98643d", "f5c687"] + (
        ["05666e", "0c7991", "20cbc3", "afffef"] if water else
        ["ae270b", "ff611c", "ffac42", "ffcd73"])
    for index, tone in enumerate(tones):
        lit = index >= 3
        model.materials.append(material(name + str(index), color(tone), .24 if lit else .38,
                                        0 if lit else .54, (.22 if water else 1.25) if lit else 0))
    for poly, band in zip(model.polygons, bands, strict=True):
        poly.material_index = band
    obj = bpy.data.objects.new(name, model)
    scene.collection.objects.link(obj)
    obj.location = pos


def solid(name,profile,cuts,materials,pos):
    points=[]; faces=[]; bands=[]
    count=4*(cuts+1)
    for j,(z,width,r,band) in enumerate(profile):
        offset=width-r
        start=len(points)
        for corner in range(4):
            x=offset if corner in (0,3) else -offset
            y=offset if corner<2 else -offset
            for i in range(cuts+1):
                t=(corner+i/cuts)*pi*.5
                points.append((x+r*cos(t),-y-r*sin(t),z))
        if j>0:
            for i in range(count):
                a=start+i; b=start+(i+1)%count
                faces.append((b-count,a-count,a,b))
                bands.append(band)
    faces.append(tuple(range(count))); bands.append(0)
    faces.append(tuple(reversed(range(start,start+count)))); bands.append(8)
    me=bpy.data.meshes.new(name)
    me.from_pydata(points,[],faces)
    for m in materials: me.materials.append(m)
    uv=me.uv_layers.new(name='UVMap')
    for idx,loop in enumerate(me.loops):
        v=me.vertices[loop.vertex_index].co
        uv.data[idx].uv=(.5+v.dot(rt),.5+v.dot(back))
    for i,pol in enumerate(me.polygons): pol.material_index=bands[i] if len(materials)>1 else 0
    o=bpy.data.objects.new(name,me); scene.collection.objects.link(o);o.location=pos
    return o

stone=material("Slate",color('435878'),.76)
bright=material('Periwinkle',color('678ba6'),.76)
cliff=material("Cliff",color('1f3454'),.78)
rim=material("Collar",color('346f89'),.45)
def pedestal(pos):
    height=.42+pos.z
    plinth=[[-height,.413,.084,0],[.07-height,.465,.074,0],[.114-height,.474,.065,0],[-.122,.474,.065,0],[-.09,.457,.062,0]]
    solid('Plinth',plinth,2,[cliff],pos)
    solid('Slate',profile("SLATE"),2,[bright if pos.z>0 else stone],pos)
    bpy.ops.mesh.primitive_cube_add(location=pos-.155*up,scale=(.476,.476,.0145))
    bpy.context.object.data.materials.append(rim)

def stage():
    hero=up*.23+back*.15
    left=rt*(-1.33)-back*.11
    right=rt*1.33-back*.11
    for spot in (hero,left,right):pedestal(spot)
    water, fire = game_pieces()
    piece(water, left, True)
    piece(fire, right, False)
    bpy.ops.import_scene.gltf(filepath=str(game/'assets/models/sprout_toy.glb'))
    bpy.context.view_layer.update()
    pose=Matrix.Translation(hero)@Matrix.Rotation(yaw,4,'Z')
    for ob in bpy.context.selected_objects:
        if ob.parent is None: ob.matrix_world=pose@ob.matrix_world
    bpy.ops.mesh.primitive_plane_add(size=80,location=(0,0,-.422))
    bpy.context.object.data.materials.append(material('Dusk',color('101336'),.66))

def area(x,y,z,hue,power,size):
    bpy.ops.object.light_add(type='AREA',location=rt*x+back*y+up*z)
    light=bpy.context.object
    light.data.shape='DISK'
    light.data.color=color(hue)
    light.data.energy=power
    light.data.size=size
    light.rotation_euler=(-light.location).to_track_quat('-Z','Y').to_euler()

def render():
    final='--final' in sys.argv
    scene.render.engine='CYCLES'
    scene.cycles.device='CPU';scene.cycles.samples=48 if final else 10
    scene.cycles.max_bounces=4;scene.cycles.seed=14
    scene.cycles.use_denoising=True;scene.cycles.denoiser="OPENIMAGEDENOISE"
    scene.cycles.denoising_use_gpu=False
    scene.render.resolution_x=1200;scene.render.resolution_y=750
    scene.render.resolution_percentage=100 if final else 64
    scene.view_settings.view_transform="Khronos PBR Neutral"
    scene.world=bpy.data.worlds.new("Indigo")
    scene.world.color=(.21,.24,.46)
    area(-2.8,-2.7,5.1,'fff6eb',246,2.8)
    area(-2.8,-2.0,2.4,'8ebaff',54,1.8)
    area(1.3,-4.4,1.1,'c7d6ff',54,2.4)
    area(-.5,3.68,3.81,'fffcdf',71,1.1)
    area(2.8,-1.6,3.0,'deeaff',87,3.3)
    area(-2.88,1.8,1.75,'66c7ff',96,1.7)
    area(2.4,2.19,2.02,'ffbd84',86,1.65)
    direction=up*sin(pitch)-back*cos(pitch)
    bpy.ops.object.camera_add(location=direction*7+up*.36)
    scene.camera=bpy.context.object
    scene.camera.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler()
    scene.camera.data.type='ORTHO';scene.camera.data.ortho_scale=4.68
    scene.render.filepath = sys.argv[sys.argv.index('--output') + 1] if '--output' in sys.argv else str(game.parent / 'docs' / 'screens' / ('material-study.png' if final else 'material-draft.png'))
    bpy.ops.render.render(write_still=True)

stage()
render()
