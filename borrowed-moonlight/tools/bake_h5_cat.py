"""Render H5 Sprout directly from the original Godot rig, with Blender 5.3.

blender -b --factory-startup --python-exit-code 1 -P tools/bake_h5_cat.py
Cells in this sheet correspond to h5/sprout.js. No changes to the input GLB.
"""
from math import sin, cos, pi, radians
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "h5/art/sprout.webp"
SIZE = 192
COLUMNS = 16
ROWS = 8
CELL = 1.55
TAU = 2*pi
ANGLE = radians(57)
UP = Vector((0, sin(ANGLE), cos(ANGLE)))
RIGHT = Vector((1, 0, 0))
FRONT = Vector((0, -cos(ANGLE), sin(ANGLE)))
TARGET = Vector((0, 0, .725)) - .06*UP
DIRECTIONS = [(0, -1), (1, 0), (0, 1), (-1, 0)]


def rotation(axis, amount):
    return Matrix.Rotation(amount, 4, axis)


def child_at(parent, local, obj):
    obj.parent = parent
    obj.matrix_basis = local
    bpy.context.scene.collection.objects.link(obj)


def lid_pieces(head, eyes, source, ember, straining):
    for side, suffix in [(-1, 'L'), (1, 'R')]:
        centre = source['Pupil'+suffix].location
        for j in [-1, 0, 1]:
            lift = .015*j if straining else (-.012 if j else -.004)
            local = centre + Vector((side*j*.032, 0, lift))
            scale = Matrix.Diagonal((.032, .022, .026 if straining else .016, 1))
            child_at(head, eyes.matrix_basis @ Matrix.Translation(local) @ scale, ember.copy())


def animate(frame, root, model, ember):
    # 24 breathing / looking, 16 waving, 8 * 6 walking, 4 * 6 pushing,
    # 16 celebrating. Keep the pose independent of the final screen size.
    idle = frame < 24
    waving = 24 <= frame < 40
    walking = 40 <= frame < 112
    pushing = 88 <= frame < 112
    dancing = frame >= 112
    phase = TAU*frame / 24 if idle else 0
    breath = sin(phase)
    look = max(0, -sin(phase))
    blink = 1.0 if frame == 8 else (.36 if frame in (7, 9) else 0)
    wave = pi*(frame-24)/15 if waving else 0
    hello = min(1, 1.8 * sin(wave))
    beat = (frame-112)/15 if dancing else 0
    side_step = sin(TAU * min(1, beat/.47))
    leap = sin(pi * max(0, (beat-.47)/.53))
    joy = .48 * abs(side_step) + leap
    step = sin(pi*((frame-40)%6+1)/7) if walking else 0
    sign = -1 if walking and frame < 88 and (frame-40)//6%2 else 1
    direction = (frame-88)//6 if pushing else (frame-40)//12 if walking else 0
    return_x, return_y = DIRECTIONS[direction]
    stride = Vector((return_x,-return_y,0))
    press = step if pushing else 0
    turn = .30 * step * return_x + .25*side_step - .11*look
    squash = .04 * step + .068 * press
    bob = .045*step + .023*abs(side_step) + .009*breath
    local_placement = RIGHT*(.043*side_step) + UP*bob + stride*(.023*step)
    root.matrix_basis = root.matrix_basis @ Matrix.Translation(local_placement) @ rotation('Z', turn) @ rotation('Y', .05*step*return_x + .1*side_step) @ Matrix.Diagonal((1+squash*.3,1,1-squash,1))

    rig = {}
    for name, src in model.items():
        obj = src.copy()
        parent = root if not src.parent else rig[src.parent.name]
        child_at(parent, src.matrix_basis.copy(), obj)
        rig[name] = obj
    head, eyes = rig['Head'], rig['Eyes']
    head.matrix_basis = head.matrix_basis @ rotation('Y', -.079*look + .088*hello - .105*side_step) @ rotation('X', .22*return_y*step) @ rotation('Z', .17*step*return_x)
    eyes.scale.z = 1-.9*blink
    if joy > 0.1 or hello > .67 or frame == 112 or press > .75:
        lid_pieces(head,eyes,model,ember,press > .75)
        rig['PupilL'].hide_render = rig['PupilR'].hide_render = True
    tail = rig['Tail']
    roll = .18*sin(phase) + .22*step*sign - .21*joy + .09*sin(wave*5)
    tail.matrix_basis = tail.matrix_basis @ rotation('Y',roll)
    scarf = rig['Scarf']
    drift = .055*sin(phase + .6) - .16*step - .14*press - .23*leap
    scarf.matrix_basis = scarf.matrix_basis @ rotation('Y', drift)
    for i, side in enumerate(('L', 'R')):
        s = 2*i-1
        ear, pupil = rig['Ear'+side], rig['Pupil'+side]
        foot, hand = rig['Foot'+side], rig['Hand'+side]
        pupil.location.x += -.024*look + .019*step*return_x
        pupil.location.z += .008*look - .019*step*return_y
        flick = (.2 if idle else 0) * max(0, cos(phase + .8*i - 1.1))**15
        ear.matrix_basis = ear.matrix_basis @ rotation('Y',s * (.3*flick+.09*joy+.065*press))
        gait = (step*sign - side_step)*s
        foot.location += stride * (.077*gait)
        foot.location.z += .077*max(0,gait)
        hi = hello if i else 0
        lifted = max(0, side_step*s) + leap
        paw = -.072*gait if not pushing else .084*press
        hand.location += stride * paw
        hand.location.x += s*(.091*lifted+.093*hi)
        hand.location += UP*(.173*lifted + hi*(.16+.036*sin(5*wave)) + .006*breath)
        hand.location.z += .06*max(0,-gait)
        hand.matrix_basis = hand.matrix_basis @ rotation('Y',-s*(.58*lifted + hi*(.37+.32*sin(5*wave))))


def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 8
    scene.cycles.max_bounces = 0
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = 'OPENIMAGEDENOISE'
    scene.cycles.denoising_use_gpu = False
    scene.cycles.seed = 11
    scene.render.film_transparent = True
    scene.render.resolution_x = COLUMNS*SIZE
    scene.render.resolution_y = ROWS*SIZE
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'Standard'
    scene.render.dither_intensity = 0
    scene.world = bpy.data.worlds.new("MoonlitCity")
    scene.world.color = (.15,.205,.31)
    scene.render.image_settings.file_format = 'WEBP'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.quality = 96
    scene.render.filepath = str(OUTPUT)
    bpy.ops.object.camera_add(location=TARGET+FRONT*20)
    scene.camera=bpy.context.object
    scene.camera.rotation_euler = (-FRONT).to_track_quat('-Z','Y').to_euler()
    scene.camera.data.type = 'ORTHO'
    scene.camera.data.ortho_scale = CELL*COLUMNS
    # Shadowless directional sources prevent poses in adjacent cells from
    # occluding one another. Surface AO is local to each articulated model.
    for vec, power, color in [((-3,-3,5), 1.75, (1,.925,.875)),
                               ((3,3,1), 1.6, (.23,.75,1))]:
        bpy.ops.object.light_add(type='SUN')
        sun = bpy.context.object
        sun.rotation_euler = (-Vector(vec)).to_track_quat('-Z','Y').to_euler()
        sun.data.energy = power
        sun.data.color = color
        sun.data.angle = .05
        sun.data.use_shadow = False
    bpy.ops.mesh.primitive_cube_add(size=1)
    ember = bpy.context.object
    mat = bpy.data.materials.new("Lids")
    lids = mat.node_tree.nodes.get('Principled BSDF')
    lids.inputs['Base Color'].default_value = (0,0,0,1)
    lids.inputs['Emission Color'].default_value = (.87,.46,.09,1)
    lids.inputs['Emission Strength'].default_value = 1
    lids.inputs['Specular IOR Level'].default_value=.03
    ember.data.materials.append(mat)
    scene.collection.objects.unlink(ember)
    return ember


def glaze(model):
    mat = model['Head'].data.materials[0]
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    attr = bsdf.inputs['Base Color'].links[0].from_socket
    bsdf.inputs['Roughness'].default_value=.78
    bsdf.inputs['Specular IOR Level'].default_value=.065
    # Cool bounce on the coat, but let the two eyes stay lit under the hood.
    lamp = mat.copy()
    eye = lamp.node_tree.nodes.get("Principled BSDF")
    lamp.node_tree.links.new(eye.inputs["Base Color"].links[0].from_socket, eye.inputs["Emission Color"])
    eye.inputs["Emission Strength"].default_value = 1.08
    for side in ("L", "R"):
        model["Pupil"+side].data.materials[0] = lamp
    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs['Distance'].default_value = .129
    ao.samples=8
    mix = nodes.new("ShaderNodeMixRGB")
    mix.blend_type = 'MULTIPLY'
    mix.inputs[0].default_value = .61
    links.new(attr, mix.inputs[1])
    links.new(ao.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], bsdf.inputs['Base Color'])
    bounce = nodes.new("ShaderNodeMixRGB")
    bounce.blend_type = 'MULTIPLY'
    bounce.inputs[0].default_value = 1
    bounce.inputs[2].default_value = (.29,.36,.54,1)
    links.new(mix.outputs[0], bounce.inputs[1])
    links.new(bounce.outputs[0], bsdf.inputs['Emission Color'])
    bsdf.inputs['Emission Strength'].default_value=1


def bake():
    ember=setup()
    bpy.ops.import_scene.gltf(filepath=str(ROOT / "game/assets/models/sprout_toy.glb"))
    items = list(bpy.context.selected_objects)
    model={}
    def gather(obj):
        model[obj.name] = obj
        for child in obj.children:
            gather(child)
    for obj in items:
        if obj.parent is None:
            gather(obj)
    glaze(model)
    for obj in model.values():
        bpy.context.scene.collection.objects.unlink(obj)
    for frame in range(COLUMNS*ROWS):
        x = frame%COLUMNS - (COLUMNS-1)/2
        y = (ROWS-1)/2 - frame//COLUMNS
        root = bpy.data.objects.new("Pose",None)
        bpy.context.scene.collection.objects.link(root)
        root.location = CELL*(x*RIGHT+y*UP)
        animate(frame,root,model,ember)
    OUTPUT.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.render.render(write_still=True)


if __name__=='__main__':
    bake()
