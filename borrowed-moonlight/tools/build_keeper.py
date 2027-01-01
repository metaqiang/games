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
# Tilt the plane of the lunar dial toward the boat.
tilt = Matrix.Translation((0, 0.055, 1.035)) @ Matrix.Rotation(math.radians(-46), 4, 'X')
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

def carving(name, color, centre, size, cut=.0, face=False, sides=0, spin=0.0):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    if sides:
        bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=.5, radius2=.5, depth=1)
    else:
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
    obj.matrix_world @= Matrix.Rotation(spin, 4, 'Y')
    obj['joint'] = 'Armillary' if name.startswith('Lunar') else 'Hull'
    parts.append(obj)


# The empty circle of sky is as important as the stone. Keep the plinth
# low and leave the suspended light clear of its orbit at every angle.
for z, width, height, tone in [
    (.060,1.17,.12,ink), (.15,1.06,.07,stone), (.204,.96,.04,raw),
    (.269,.90,.10,base), (.335,.78,.049,gold), (.366,.74,.038,ink)]:
    carving('Tide step',tone,(0,.06,z),(width,width,height),.012,sides=12)
for sign in (-1,1):
    for z, x, span, height, tone in [
        (.34,.408,.208,.30,base), (.51,.474,.179,.14,raw),
        (.65,.51,.137,.237,jade), (.729,.53,.153,.056,gold),
        (.85,.55,.093,.20,ink), (.97,.571,.068,.091,gold)]:
        carving('Yoke',tone,(sign*x,.091,z),(span,span*1.46,height),.016)
for k in range(32):
    angle = k * math.tau / 32
    for radius, y, width, depth, length, tone in [
            (.627,0,.131,.143,.082,base), (.642,-.071,.123,.039,.029,raw),
            (.567,-.016,.117,.074,.033,gold if k%4==0 else jade),
            (.405,0,.081,.037,.029,gold if k%4 else raw)]:
        name = 'Lunar orbit' if radius < .5 else 'Meridian'
        carving(name,tone,(radius*math.sin(angle),y,radius*math.cos(angle)),
                (width,depth,length),.008,True,spin=angle)
    if k % 2 == 0:
        large = k % 8 == 0
        for y, radius, length, width, tone in [
                (-.083,.623,.177 if large else .072,.05 if large else .023,gold),
                (-.012,.407,.213 if large else .043,.048,stone)]:
            carving('Lunar hand' if radius < .5 else 'Mark', tone,
                    (radius*math.sin(angle),y,radius*math.cos(angle)),
                    (width,.057,length),.009,True,spin=angle)
        if large:
            carving('North light',glass,(.62*math.sin(angle),-.122,.62*math.cos(angle)),
                    (.065,.058,.064),.009,True,spin=angle+math.pi/4)
for width, y, tone in [(.329,-.017,ink), (.256,-.071,gold), (.217,-.106,glass)]:
    carving('Star',tone,(0,y,0),(width,.095,width),.035,True,spin=math.pi/4)
for sign in (-1,1):
    carving('Lunar needle',gold,(0,.042,sign*.286),(.029,.046,.298),.009,True)
    carving('Lunar bead',glass,(0,-.045,sign*.405),(.103,.094,.103),.017,True,spin=math.pi/4)
bpy.context.view_layer.update()
# Two draw calls. Leave the masonry fixed and rotate the inner ring.
EDITABLE.parent.mkdir(exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(EDITABLE), compress=True)
joints = {}
for key, pivot, parent in [
    ('Hull', Matrix.Identity(4), None),
    ('Armillary', tilt, 'Hull')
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
