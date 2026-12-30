"""Render the four-letter gilded masthead on macOS using Blender 5.3.

blender -b --factory-startup --python-exit-code 1 -P closing-bell/art/masthead.py
Optional preview: append -- /private/tmp/title.png 50
"""

from pathlib import Path
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
output = Path(args[0]) if args else Path(__file__).resolve().parents[1] / "game/masthead.png"
percent = int(args[1]) if len(args) > 1 else 100

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 32 if percent == 100 else 20
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 3
scene.render.resolution_x = 2048
scene.render.resolution_y = 500
scene.render.resolution_percentage = percent
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.film_transparent = True
scene.render.filepath = str(output)
scene.view_settings.view_transform = "Khronos PBR Neutral"

scene.world = bpy.data.worlds.new("Warm studio")
scene.world.color = (0.36, 0.28, 0.18)
bpy.ops.object.camera_add(location=(0, 0, 6))
scene.camera = bpy.context.object
scene.camera.data.type = 'ORTHO'
scene.camera.data.ortho_scale = 4.22


def lamp(name, location, aim, size, power, color):
    bpy.ops.object.light_add(type="AREA", location=location)
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = (Vector(aim) - obj.location).to_track_quat('-Z', 'Y').to_euler()
    light = obj.data
    light.shape = 'RECTANGLE'
    light.size, light.size_y = size
    light.color = color
    light.energy = power


lamp("Upper window", (0, 0.45, 1.5), (0, 0.35, 0), (5.0, 0.7), 36, (1, .93, .8))
lamp("Countertop", (0, -0.54, 1.25), (0, -.52, 0), (5, .38), 14, (1, .75, .54))
lamp("Left strip", (-2.4, 1.2, .75), (0, 0, 0), (2.2, .48), 60, (1, .84, .69))
lamp("Right strip", (2.5, 1.0, .45), (0, 0, 0), (3.8, .62), 86, (1, .92, .88))


def alloy(name, base, roughness):
    mat = bpy.data.materials.new(name)
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = .88
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Base Color"].default_value = (*base, 1)
    return mat


gold = alloy("Pressed leaf", (.95, .55, .14), .255)
nodes = gold.node_tree.nodes
connect = gold.node_tree.links.new
grain = nodes.new('ShaderNodeTexNoise')
grain.inputs['Scale'].default_value = 112
grain.inputs['Detail'].default_value = 2
grain.inputs['Roughness'].default_value = .68
position = nodes.new('ShaderNodeNewGeometry')
connect(position.outputs['Position'], grain.inputs['Vector'])
bump = nodes.new('ShaderNodeBump')
bump.inputs['Strength'].default_value = .27
bump.inputs['Distance'].default_value = .0026
connect(grain.outputs["Fac"], bump.inputs['Height'])
connect(bump.outputs["Normal"], nodes["Principled BSDF"].inputs['Normal'])

# Slightly irregular edge to the broad reflection of the window.
slope = nodes.new("ShaderNodeVectorMath")
slope.operation = "DOT_PRODUCT"
slope.inputs[1].default_value = (-.04, .84, 0)
connect(position.outputs['Position'], slope.inputs[0])
bias = nodes.new("ShaderNodeMath")
bias.operation = "ADD"
bias.inputs[1].default_value = .50
connect(slope.outputs["Value"], bias.inputs[0])
bands = nodes.new("ShaderNodeValToRGB")
connect(bias.outputs[0], bands.inputs[0])
tints = [
    (0, (.67, .33, .10, 1)),
    (.24, (1, .69, .24, 1)),
    (.40, (.89, .48, .139, 1)),
    (.49, (.90, .49, .14, 1)),
    (.55, (1, .87, .53, 1)),
    (.78, (.92, .60, .255, 1)),
    (1, (1, .84, .47, 1)),
]
bands.color_ramp.elements.remove(bands.color_ramp.elements[1])
for i, (x, tint) in enumerate(tints):
    band = bands.color_ramp.elements.new(x) if i else bands.color_ramp.elements[0]
    band.color = tint
leaf = nodes.new("ShaderNodeMixRGB")
leaf.blend_type = "MULTIPLY"
leaf.inputs[0].default_value = .67
connect(bands.outputs[0], leaf.inputs[1])
connect(grain.outputs["Fac"], leaf.inputs[2])
connect(leaf.outputs[0], nodes["Principled BSDF"].inputs["Base Color"])

copper = alloy("Dark cut edge", (.28, .079, .022), .38)
font = bpy.data.fonts.load("/System/Library/Fonts/Supplemental/Songti.ttc")
if font.name != "Songti SC Black":
    raise RuntimeError("Expected the Songti SC Black face")
# Only rasterized lettering is shipped. The system font is never bundled.
for i, letter in enumerate("收盘之前"):
    for mat, depth, offset, bevel in [(copper, 0, -.012, .008), (gold, .042, .008, .007)]:
        bpy.ops.object.text_add()
        glyph = bpy.context.object
        glyph.name = f"{letter} {mat.name}"
        glyph.data.body = letter
        glyph.data.font = font
        glyph.data.align_x = 'CENTER'
        glyph.data.offset = 0
        glyph.data.resolution_u = 9
        glyph.data.extrude = .012
        glyph.data.bevel_depth = bevel
        glyph.data.bevel_resolution = 3
        glyph.data.materials.append(mat)
        glyph.location = ((i - 1.5) * 1.056, -.355 + offset, depth)

bpy.ops.render.render(write_still=True)
