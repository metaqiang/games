"""Rebuild the tide keeper with Blender --background --factory-startup --python tools/build_keeper.py.
Pass -- --study /absolute/path.png for an optional orthographic Cycles proof.
"""
import math
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/assets/models/keeper_statue.glb"
EDITABLE = ROOT / "art/keeper_statue.blend"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
# The mask looks up at the returning boat. Body and lamp stay plumb.
tilt = Matrix.Translation((0, 0.055, 1.025)) @ Matrix.Rotation(math.radians(-40), 4, 'X')
ink, base, stone, jade = '15273b', '254159', '44647b', '418387'
edge, foam, raw, gold, glass = '75b2af', 'bdd4bf', '97593a', 'dea557', 'ffdf86'
mat = bpy.data.materials.new("Sea glass and bronze")
nodes, links = mat.node_tree.nodes, mat.node_tree.links
pigment = nodes.new('ShaderNodeVertexColor')
pigment.layer_name = 'Pigment'
pigment.location = (-520, 220)
shader = nodes.get('Principled BSDF')
links.new(pigment.outputs['Color'], shader.inputs['Base Color'])
shader.inputs['Roughness'].default_value = 0.61
# Match the game's vertex-paint convention. Only the amber inlays emit.
red = nodes.new('ShaderNodeSeparateColor')
red.location = (-520, -40)
test = nodes.new('ShaderNodeMath')
test.operation = 'GREATER_THAN'
test.inputs[1].default_value = .9
test.location = (-320, -40)
links.new(pigment.outputs['Color'], red.inputs[0])
links.new(red.outputs[0], test.inputs[0])
links.new(test.outputs[0], shader.inputs['Emission Strength'])
links.new(pigment.outputs['Color'], shader.inputs['Emission Color'])
parts = []

def linear(hexcode):
    return tuple(((byte / 255 + .055) / 1.055) ** 2.4 for byte in bytes.fromhex(hexcode)) + (1.,)

def carving(name, color, centre, size, cut=.0, face=False):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, verts=list(bm.verts), vec=Vector(size))
    if cut:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=cut, segments=1, affect='EDGES')
    bm.to_mesh(mesh)
    bm.free()
    pigment = mesh.color_attributes.new(name='Pigment', type='FLOAT_COLOR', domain='POINT')
    pigment.data.foreach_set('color', linear(color) * len(mesh.vertices))
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.matrix_world = (tilt if face else Matrix.Identity(4)) @ Matrix.Translation(centre)
    parts.append(obj)

def mask(name, c, x, y, z, w, d, h, cut=0):
    carving(name, c, (x, y, z), (w, d, h), cut, True)

# Seated haunches, turned tail, clasped paws. Use a quiet stepped profile
# behind the silhouette so that the statue reads at either end of an orbit.
carving('Haunches', base, (0, .035, .27), (1.20, 1.01, .54), .118)
carving('Mantle', jade, (0, .082, .56), (1.13, .94, .59), .088)
carving('Collar', raw, (0, .025, .61), (1.27, .99, .12), .035)
carving('Gilt braid', gold, (0, .024, .655), (1.28, 1.01, .061), .021)
carving('Tail', stone, (0, .548, .17), (1.26, .27, .31), .06)
carving('Tail crook', jade, (.586, .461, .286), (.3, .344, .41), .05)
carving('Tail tip', edge, (.542, .417, .495), (.245, .28, .12), .026)
for sign in (-1, 1):
    carving('Sleeve', stone, (sign*.487, -.308, .276), (.417, .536, .55), .078)
    carving('Foot', edge, (sign*.44, -.514, .146), (.446, .41, .284), .051)
    for i in (-1, 1):
        carving('Carved toes', base, (sign*.44+i*.066, -.702, .132), (.027, .044, .113))
    carving('Cuff', gold, (sign*.472, -.454, .318), (.386, .327, .06), .017)
# A small lantern between the paws, with a cutout cage and a warm core.
carving('Lantern foot', raw, (0, -.568, .051), (.46, .409, .102), .026)
carving('Lantern glass', glass, (0, -.578, .241), (.344, .345, .29), .032)
for sign in (-1, 1):
    carving('Cage', gold, (sign*.157, -.741, .236), (.043, .047, .29))
carving('Lintel', raw, (0, -.584, .388), (.456, .377, .067), .019)
carving('Crown', gold, (0, -.582, .443), (.298, .254, .059), .018)
# Chiselled visor. Negative local Y is the front, local Z points to the ears.
mask('Head', base, 0, 0, .015, 1.47, .839, 1.02, .156)
mask('Brow', jade, 0, -.143, .21, 1.50, .717, .587, .114)
mask('Patina', edge, 0, -.082, .466, 1.22, .567, .141, .041)
mask('Visor', stone, 0, -.406, -.041, 1.495, .229, .674, .086)
mask('Left and right cheeks', edge, 0, -.457, -.213, 1.39, .175, .337, .061)
mask('Muzzle', foam, 0, -.49, -.309, .702, .158, .245, .049)
for s in (-1, 1):
    # Three receding notches per ear, with a small copper lining.
    for i in range(3):
        mask('Ear', jade if i<2 else edge, s*(.554 + .061*i), -.031,
             .476 + .117*i, .496 - .127*i, .491 - .085*i, .166, .032)
    mask('Ear inlay', raw, s*.586, -.276, .511, .246, .044, .131)
    mask('Ear tip', gold, s*.639, -.245, .599, .132, .068, .091)
    mask('Eye socket', ink, s*.341, -.536, .011, .253, .09, .309, .036)
    mask('Lantern eye', glass, s*.341, -.591, .013, .121, .035, .192, .014)
    mask('Cheek mark', jade, s*.615, -.545, -.154, .218, .041, .085)
    mask('Whisker', gold, s*.732, -.49, -.091, .313, .069, .046)
    mask('Whisker', raw, s*.729, -.47, -.214, .204, .086, .041)
    mask('Smile', ink, s*.061, -.586, -.294, .083, .036, .041)
    mask('Smile corner', ink, s*.118, -.577, -.25, .047, .039, .053)
mask('Nose', ink, 0, -.578, -.201, .121, .077, .102, .019)
mask('Nose gleam', raw, 0, -.619, -.18, .068, .011, .04)
mask('Diadem', base, 0, -.499, .297, .217, .061, .263, .029)
for w, z in [(.174, .272), (.116, .33), (.058, .39)]:
    mask('Drop of amber', gold, 0, -.538, z, w, .034, .061)
mask('Drop of light', glass, 0, -.56, .265, .062, .027, .067)
bpy.context.view_layer.update()
# Preserve the editable components in the artist's source file. GLB is joined
# after saving, so one indexed surface can be folded into the quay in Godot.
EDITABLE.parent.mkdir(exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(EDITABLE), compress=True)
for item in parts:
    item.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
model = bpy.context.object
model.name = 'Keeper'
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for i, limit in enumerate((.952, .777, 1.857)):
    distance = max(abs(v.co[i]) for v in model.data.vertices)
    if distance > limit:
        for v in model.data.vertices:
            v.co[i] *= limit / distance
bpy.context.view_layer.update()
print('Keeper bounds', model.dimensions[:])
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', use_selection=True,
                          export_yup=True, export_materials='NONE', export_vertex_color='ACTIVE',
                          export_active_vertex_color_when_no_material=True)
if '--study' in sys.argv:
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 44
    scene.cycles.use_denoising = False
    scene.render.threads_mode = 'FIXED'
    scene.render.threads = 4
    scene.render.resolution_x = 840
    scene.render.resolution_y = 800
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Blue hour")
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.017, .025, .064, 1.)
    center = Vector((0, 0, .88))
    bpy.ops.object.camera_add(location=(2.1, -6, 6.72))
    camera = scene.camera = bpy.context.object
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = 2.66
    camera.rotation_euler = (center - camera.location).to_track_quat('-Z', 'Y').to_euler()
    for xyz, power, tint in [((-2,-3,5), 345, (1,.94,.86)), ((3,-1,2), 98, (.44,.77,1)), ((1,3,3), 245, (.58,.85,1))]:
        bpy.ops.object.light_add(type='AREA',location=xyz)
        light = bpy.context.object
        light.data.energy = power
        light.data.color = tint
        light.data.size = 2.75
        light.rotation_euler = (center-light.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath = sys.argv[sys.argv.index('--study')+1]
    bpy.ops.render.render(write_still=True)
