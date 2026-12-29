"""Offline material study using the native mesh profiles, glyphs and camera."""
from pathlib import Path
from math import pi, sin, cos, radians
from mathutils import Vector, Matrix
import bpy, bmesh
import re,sys,ast
import numpy as np

game=Path(__file__).resolve().parents[1] / 'game'
mesh=(game/'scripts/world/tabletop_mesh.gd').read_text()
rig=(game/'scripts/world/camera_rig.gd').read_text()
renderer=(game/'scripts/world/board_renderer_3d.gd').read_text()
def const(txt,key):
    return ast.literal_eval(re.search(r'const '+key+r'\s*:=\s*(\[.*?\])\n',txt,re.S).group(1))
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

def side_gradient(mat,base,mid,crown):
    nt=mat.node_tree
    p=nt.nodes.get('Principled BSDF')
    coord=nt.nodes.new("ShaderNodeTexCoord")
    pos=nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp=nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation="EASE"
    for t,col in [(0.,base),(.8,mid),(1.,crown)]:
        e=ramp.color_ramp.elements.new(t) if t==.8 else ramp.color_ramp.elements[int(t)]
        e.color=(*col,1)
    nt.links.new(coord.outputs["Generated"],pos.inputs[0])
    nt.links.new(pos.outputs[2],ramp.inputs[0])
    nt.links.new(ramp.outputs[0],p.inputs["Base Color"])

def inlay(mat,water,mid,crown,milk):
    rows=const(renderer,'WATER_RUNE' if water else 'FIRE_RUNE')
    cols=[Vector((0,0,0)),color('f0fffe' if water else 'fffbc6'),color('118f9a' if water else 'ffd463')]
    glyph=np.array([[0 if pixel=="." else int(pixel) for pixel in row] for row in rows])
    n=768
    Y,X=np.mgrid[0:n,0:n]
    x=(X+.5)/n-.5
    y=.5-(Y+.5)/n
    t=np.clip(.48-1.05*y+.51*x,0,1)[:,:,None]
    surf=np.array(mid)+(np.array(crown)-np.array(mid))*t
    surf+=(np.array(milk)-surf)*.21*t*t
    d=x+.57*y
    def streak(q,w):
        a=np.clip(np.abs(q)/w,0,1)
        return 1-a*a*(3-2*a)
    surf+=np.array(milk)*(.12*streak(d+.32,.105)+.09*streak(d+.22,.012))[:,:,None]
    u=x/(.43 if water else .47)+.5
    v=y/.52+.5
    def glyph_at(u,v):
        inside=(u>=0)&(v>=0)&(u<1)&(v<1)
        q=np.zeros_like(Y)
        q[inside]=glyph[(v[inside]*len(rows)).astype(int),(u[inside]*len(rows[0])).astype(int)]
        return q
    pix=glyph_at(u,v)
    inset=glyph_at(u,v-.04)
    surf[inset>0]*=.58
    surf[pix>0]=np.array(cols)[pix[pix>0]]
    lighting=np.broadcast_to(np.array(crown)*.15,surf.shape).copy()
    lighting[pix>0]=np.array(cols)[pix[pix>0]]*.65
    nt=mat.node_tree
    bsdf=nt.nodes.get('Principled BSDF')
    for prop,rgba in [('Base Color',surf),('Emission Color',lighting)]:
        im=bpy.data.images.new(mat.name+prop,n,n,float_buffer=True,alpha=False)
        im.colorspace_settings.name='Non-Color'
        rgb1=np.concatenate((rgba,np.ones((n,n,1))),axis=2).astype(np.float32).reshape(-1)
        im.pixels.foreach_set(rgb1)
        im.update()
        tex=nt.nodes.new('ShaderNodeTexImage')
        tex.image=im
        tex.interpolation='Linear'
        nt.links.new(tex.outputs[0],bsdf.inputs[prop])
    bsdf.inputs['Emission Strength'].default_value=1

def enamel(w):
    base=Vector((.006,.075,.19) if w else (.20,.011,.043))
    mid=Vector((.004,.46,.49) if w else (.85,.041,.056))
    cr=Vector((.025,.81,.68) if w else (1.,.147,.061))
    milk=Vector((.50,1.,.96) if w else (1.,.63,.25))
    out=[]
    for i,c in enumerate([base,base*.73,base.lerp(milk,.36 if w else .19),mid,mid.lerp(milk,.38) if w else cr.lerp(milk,.14),cr.lerp(milk,.48 if w else .22),milk.lerp(cr,.2),mid*.78,cr]):
        mat=material(('Sea' if w else 'Sun')+str(i),c,.175 if w else .29,.23 if i in [1,6] else .04,.18 if i==6 else .036)
        if i==3:
            side_gradient(mat,base,mid,cr)
            if w:
                nt=mat.node_tree
                # Narrow refractions within the water under the rolled shoulder.
                mapping=nt.nodes.new('ShaderNodeTexCoord')
                ray=nt.nodes.new('ShaderNodeVectorMath')
                ray.operation='DOT_PRODUCT'
                ray.inputs[1].default_value=(.65,.06,.29)
                nt.links.new(mapping.outputs['Generated'],ray.inputs[0])
                ramp=nt.nodes.new('ShaderNodeValToRGB')
                for e in ramp.color_ramp.elements: e.color=(0,0,0,1)
                for x,width,strength in [(.315,.034,.23),(.399,.01,.15),(.629,.009,.126)]:
                    for f,power in [(-1,0),(0,strength),(1,0)]:
                        e=ramp.color_ramp.elements.new(x+f*width)
                        e.color=(*(milk*power),1)
                nt.links.new(ray.outputs[1],ramp.inputs[0])
                shader=nt.nodes.get('Principled BSDF')
                shader.inputs['Emission Strength'].default_value=1
                nt.links.new(ramp.outputs[0],shader.inputs['Emission Color'])
        if i==8: inlay(mat,w,mid,cr,milk)
        out.append(mat)
    return out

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
    solid('Water',profile("CRYSTAL"),1,enamel(True),left)
    solid('Flame',profile("PORCELAIN"),4,enamel(False),right)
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
    scene.render.filepath = str(game.parent / 'docs' / 'screens' / ('material-study.png' if final else 'material-draft.png'))
    bpy.ops.render.render(write_still=True)

stage()
render()
