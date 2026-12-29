"""Rebuild the tide keeper with Blender --background --factory-startup --python tools/build_keeper.py.
Also rebuild the cybernetic blossom used on the first island.
Pass -- --keeper-only to leave the blossom untouched.
Pass -- --study /absolute/path.png for optional orthographic Cycles proofs.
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
signal, ceramic, alloy = '75f8ef', '343551', '92ceca'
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
    joint = 'VisorPivot' if face else 'Hull'
    if name.startswith('Ear'):
        joint = 'ReceiverL' if centre[0] < 0 else 'ReceiverR'
    elif name in ('Lantern eye', 'Catchlight'):
        joint = 'Lids'
    elif name.startswith('Tail'):
        joint = 'Rudder'
    obj['joint'] = joint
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
# The back plate sits between the tail and the collar, clear of both pivots.
carving('Service panel', ink, (-.067, .552, .448), (.832, .032, .173), .015)
carving('Service lid', stone, (-.067, .57, .448), (.786, .023, .134), .011)
for i in range(3):
    carving('Heat sink', base, (-.174, .585, .448 + (i-1)*.039), (.414, .018, .021))
carving('Release catch', gold, (.173, .587, .448), (.093, .044, .084), .016)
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
    # Each dark earcup carries a stepped crescent and a single pilot light.
    # The short meter wraps around to the front, clear of the whiskers.
    mask('Radio rim', raw, s*.74, -.106, .021, .129, .578, .504, .064)
    mask('Radio cover', ceramic, s*.807, -.106, .021, .123, .49, .43, .053)
    mask('Tuning dial', ink, s*.868, -.106, .021, .024, .349, .341, .011)
    for y, z, d, h in [
        (-.104, 0, .073, .150), (-.057, .100, .091, .050), (-.057, -.100, .091, .050),
        (.027, .137, .106, .024), (.027, -.137, .106, .024),
    ]:
        mask('Brass crescent', gold, s*.883, -.106+y, .021+z, .021, d, h)
    mask('Pilot', signal, s*.883, -.035, .021, .021, .077, .077)
    mask('Meter', ink, s*.797, -.355, .075, .107, .074, .207, .015)
    for i in range(2):
        mask('Channel', signal, s*.797, -.393, .036+i*.078, .069, .021, .039)
    mask('Ear marker', signal, s*.651, -.226, .713, .134, .076, .047, .01)
    mask('Faceplate', base, s*.32, -.515, .024, .501, .065, .386, .054)
    mask('Catchlight', 'fff9d8', s*.341-.026, -.615, .067, .068, .018, .067, .006)
    mask('Eye socket', ink, s*.341, -.536, .011, .253, .09, .309, .036)
    mask('Lantern eye', glass, s*.341, -.591, .013, .148, .035, .211, .014)
    mask('Cheek mark', jade, s*.615, -.545, -.154, .218, .041, .085)
    mask('Whisker', gold, s*.732, -.49, -.091, .313, .069, .046)
    mask('Whisker', raw, s*.729, -.47, -.214, .204, .086, .041)
    mask('Smile', ink, s*.061, -.586, -.294, .083, .036, .041)
    mask('Smile corner', ink, s*.118, -.577, -.25, .047, .039, .053)
    # Inlaid traces from the diadem to the two receivers.
    mask('Brow bus', base, s*.318, -.504, .304, .454, .041, .066, .011)
    mask('Brow trace', alloy, s*.302, -.524, .304, .396, .018, .024)
    mask('Socket', ceramic, s*.513, -.504, .304, .114, .056, .118, .015)
    mask('Pin', gold, s*.513, -.535, .304, .057, .02, .057)
mask('Nose', ink, 0, -.578, -.201, .121, .077, .102, .019)
mask('Nose gleam', raw, 0, -.619, -.18, .068, .011, .04)
mask('Diadem', base, 0, -.499, .297, .217, .061, .263, .029)
for w, z in [(.174, .272), (.116, .33), (.058, .39)]:
    mask('Drop of amber', gold, 0, -.538, z, w, .034, .061)
mask('Drop of light', glass, 0, -.56, .265, .062, .027, .067)
bpy.context.view_layer.update()
# Keep parts editable in the source. The runtime needs only six rigid
# meshes with deliberate local origins. No animation clip or skinning.
EDITABLE.parent.mkdir(exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(EDITABLE), compress=True)
joints = {}
for key, pivot, parent in [
    ('Hull', Matrix.Identity(4), None),
    ('VisorPivot', tilt, 'Hull'),
    ('Lids', tilt @ Matrix.Translation((0,-.591,.013)), 'VisorPivot'),
    ('ReceiverL', tilt @ Matrix.Translation((-.55,-.04,.43)), 'VisorPivot'),
    ('ReceiverR', tilt @ Matrix.Translation((.55,-.04,.43)), 'VisorPivot'),
    ('Rudder', Matrix.Translation((0,.52,.15)), 'Hull')
]:
    group = [p for p in parts if p['joint'] == key]
    parts = [p for p in parts if p['joint'] != key]
    bpy.ops.object.select_all(action='DESELECT')
    for item in group:
        item.select_set(True)
    bpy.context.view_layer.objects.active = group[0]
    bpy.ops.object.join()
    model = bpy.context.object
    model.name = key
    model.data.transform(pivot.inverted() @ model.matrix_world)
    model.parent = joints.get(parent)
    model.matrix_world = pivot
    joints[key] = model
    bpy.context.view_layer.update()
assert not parts
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', use_selection=True,
                          export_yup=True, export_materials='NONE', export_vertex_color='ACTIVE',
                          export_active_vertex_color_when_no_material=True)
def study(outfile, center, size):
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
    bpy.ops.object.camera_add(location=(2.1, -6, 6.72))
    camera = scene.camera = bpy.context.object
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = size
    camera.rotation_euler = (center - camera.location).to_track_quat('-Z', 'Y').to_euler()
    for xyz, power, tint in [((-2,-3,5), 345, (1,.94,.86)), ((3,-1,2), 98, (.44,.77,1)), ((1,3,3), 245, (.58,.85,1))]:
        bpy.ops.object.light_add(type='AREA',location=xyz)
        light = bpy.context.object
        light.data.energy = power
        light.data.color = tint
        light.data.size = 2.75
        light.rotation_euler = (center-light.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath = str(outfile)
    bpy.ops.render.render(write_still=True)


if '--keeper-only' in sys.argv:
    if '--study' in sys.argv:
        study(Path(sys.argv[sys.argv.index('--study')+1]), Vector((0,0,.88)), 2.66)
    sys.exit(0)


# This little tree is an antenna assembled by the residents from damaged
# receivers. Its canopy bends away from the wind. Use broad, staggered
# patches of colour to keep it legible from the high gameplay camera.
bpy.ops.object.select_all(action='DESELECT')
for joint in joints.values():
    joint.hide_render = True
carving('Ceramic base', ink, (0,0,.055), (.86,.66,.11), .041)
carving('Base wiring', 'aec8be', (0,0,.118), (.821,.61,.047), .016)
carving('Enamel lip', base, (0,0,.172), (.885,.65,.091), .025)
carving('Copper plate', gold, (0,-.331,.169), (.26,.022,.046))
carving('Planter surface', '1f3031', (0,0,.221), (.746,.515,.024))
for i in range(5):
    carving('Receiver', '3f544d', (i*.159-.31,.182,.274), (.12,.09,.118))
for x,y,z,w,d,h in [
    (-.06,0,.403,.167,.172,.399), (-.139,0,.585,.193,.149,.179),
    (-.222,0,.689,.135,.147,.254), (-.08,0,.781,.365,.139,.114),
    (.113,0,.881,.129,.114,.276), (.234,0,1.019,.262,.095,.093),
    (-.363,-.049,.677,.254,.087,.078), (-.487,-.043,.764,.099,.103,.171),
    (.215,.035,.573,.493,.106,.091), (.458,.054,.658,.091,.097,.203),
    (.576,.054,.753,.219,.104,.075), (.25,-.234,.728,.089,.492,.085)
]:
    carving('Wire trunk', '253634', (x,y,z), (w,d,h), .018)
carving('Relay', raw, (-.077,0,.387), (.229,.226,.133), .018)
carving('Status', glass, (-.077,-.119,.395), (.067,.025,.069))
for x,y,z in [(-.128,.009,.598),(.117,.003,.94),(.441,.057,.625)]:
    carving('Joint', gold, (x,y,z), (.168,.17,.041), .011)
for k, (x,y,z,a) in enumerate([
    (-.51,-.06,.88,.88),(-.285,.281,1.027,.84),(.247,.061,1.144,1.1),
    (.65,.04,.844,.81),(.228,-.398,.843,.73),(-.211,-.224,1.163,.71)
]):
    direction = 1 if k % 2 else -1
    for dx,dy,dz,w,d,h,color in [
        (0,0,-.031,.561,.433,.161,'496565'),
        (.064,.02,.046,.585,.324,.147,'718989'),
        (-.018,-.087,.108,.484,.329,.132,'a1b2ae'),
        (-.221,-.013,.061,.28,.29,.106,'7a9894'),
        (.082,.003,.183,.308,.242,.069,'d2d2c5'),
        (-.16,-.142,.178,.172,.167,.067,'b3c2b9'),
        (.114,-.236,.137,.228,.109,.088,'a7bab3'),
        (.18,-.012,.225,.089,.074,.041,'fff9df')
    ]:
        carving('Fibre', color, (x+direction*dx*a,y+dy*a,z+dz*a), (w*a,d*a,h*a))
    if k in [0,3,4]:
        # A few filament lamps hang low, clear of the metal branches.
        u,v = x+.114*direction,y-.129
        carving('Flex', raw, (u,v,z-.237), (.021,.021,.31))
        carving('Lamp cap', gold, (u,v,z-.379), (.109,.117,.069))
        carving('Pendant', 'fff3cd', (u,v,z-.469), (.101,.094,.133), .021)

bpy.context.view_layer.update()
for item in parts:
    item.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
tree = bpy.context.object
tree.name = 'MoonBlossom'
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.export_scene.gltf(filepath=str(OUT.with_name("moon_blossom.glb")), export_format='GLB',
                          use_selection=True, export_yup=True, export_materials='NONE',
                          export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True)
if '--study' in sys.argv:
    proof = Path(sys.argv[sys.argv.index('--study')+1])
    study(proof.with_name('blossom.png'), Vector((0,0,.665)), 2.33)
    tree.hide_render = True
    for joint in joints.values():
        joint.hide_render = False
    for obj in scene.objects:
        if obj.type == 'LIGHT':
            obj.hide_render = True
    study(proof, Vector((0,0,.88)), 2.66)
