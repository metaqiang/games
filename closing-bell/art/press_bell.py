"""Render four partial bell travel states from the matching Blender scene.

blender -b --factory-startup --python-exit-code 1 -P closing-bell/art/press_bell.py
Godot draws these layers at Rect2(1120,15,120,120) above the unmodified plate.
The rest pose is the plate itself. The master .blend is never saved here.
"""
from pathlib import Path

import bpy

base = Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(base / "night_desk.blend"))
scene = bpy.context.scene
r = scene.render
width, height = r.resolution_x, r.resolution_y
assert (width, height, r.resolution_percentage) == (3072, 1728, 100)

# Keep the same sensor, camera, sample sequence, and color management.
left, top, size = 2176, 240, 192
r.use_border = r.use_crop_to_border = True
r.border_min_x = (left + 0.05) / width
r.border_max_x = (left + size + 0.05) / width
r.border_min_y = (height - top - size + 0.05) / height
r.border_max_y = (height - top + 0.05) / height
r.image_settings.color_mode = "RGBA"
r.use_persistent_data = True

# Feather the corners within static areas of the bowl and the wood.
graph = bpy.data.node_groups.new("Plunger • drop-in patch", "CompositorNodeTree")
scene.compositing_node_group = graph
graph.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")
source = graph.nodes.new("CompositorNodeRLayers")
zero = graph.nodes.new("ShaderNodeMath")
zero.operation = 'MULTIPLY'
zero.inputs[1].default_value = 0
graph.links.new(source.outputs['Alpha'], zero.inputs[0])
mask = graph.nodes.new("CompositorNodeEllipseMask")
mask.inputs['Position'].default_value = (.50, .50)
mask.inputs['Size'].default_value = (.77, .77)
graph.links.new(zero.outputs[0], mask.inputs['Mask'])
blur = graph.nodes.new("CompositorNodeBlur")
blur.inputs['Size'].default_value = (18, 18)
graph.links.new(mask.outputs[0], blur.inputs['Image'])
apply = graph.nodes.new("CompositorNodeSetAlpha")
graph.links.new(source.outputs["Image"], apply.inputs['Image'])
graph.links.new(blur.outputs[0], apply.inputs['Alpha'])
output = graph.nodes.new("NodeGroupOutput")
graph.links.new(apply.outputs[0], output.inputs[0])

# The collar is stationary. The machined stem slides into its hollow, and
# the rim, black thumb pad, brass inlay and eight star points follow the stem.
assembly = [
    ob for ob in bpy.data.collections["03   |   Service bell"].objects
    if ob.name.partition(".")[0] in {"Plunger", "Button rim", "Button inlay", "Thumb pad", "Starburst"}
]
assert len(assembly) == 12
for step in range(1, 5):
    for part in assembly:
        part.location.z = -.036 * step
    r.filepath = str(base.parent / "game" / f"bell_press_{step}.png")
    bpy.ops.render.render(write_still=True)
