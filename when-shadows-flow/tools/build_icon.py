"""Render a transparent level marker and a separate desktop application icon.

blender -b --factory-startup --python-exit-code 1 -P when-shadows-flow/tools/build_icon.py
For quick lighting checks append -- --draft /tmp/sprout-draft.png
"""
import argparse
from math import cos, sin, pi, exp, copysign, radians
from pathlib import Path
import runpy
import sys

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
OUTPUT = HERE.parent / "game/assets/ui/sprout_icon.png"
MARKER = HERE.parent / "game/assets/ui/kitten.png"
TOY = runpy.run_path(str(HERE / "build_sprout.py"))
rgb = TOY["pigment"]


def vitreous():
    """Convex enamel backing. Per-vertex colour keeps the falloff resolution independent."""

    low, mid, gleam = rgb("0b113a"), rgb("144975"), rgb("0bb9b3")

    def glaze(x, y):
        t = min(1, max(0, .44 + y * .43))
        wet = exp(-((x + .16)**2 + (y - .28)**2)/.36)
        return low.lerp(mid, t).lerp(gleam, .53 * wet)

    def surface(t, a):
        # The last four rings make the rolled glass edge around the blue enamel.
        index = round(40 * t)
        radius = min(index / 36, 1) * .809
        depth = -.545 - .018 * radius**2
        if index > 36:
            radius, depth = [(.820, -.561), (.830, -.572), (.831, -.59), (0, -.61)][index - 37]
        x = radius * copysign(abs(cos(a))**.397, cos(a))
        y = radius * copysign(abs(sin(a))**.397, sin(a))
        color = glaze(x, y)
        if index in (37, 38):
            color = color.lerp(rgb("6ee8ee"), .13 if index == 37 else .025)
        return (x, y, depth), color
    vertices, colors, faces = [], [], []
    count = 192
    for row in range(40):
        for i in range(count):
            p, shade = surface(row / 40, 2*pi*i / count)
            vertices.append(p)
            colors.append((*shade, 1))
            if row:
                a = count*(row-1) + i
                b = count*(row-1) + (i+1) % count
                faces.append((a, a+count, b+count, b))
    mesh = bpy.data.meshes.new("Enamel")
    mesh.from_pydata(vertices, [], faces)
    glaze = mesh.color_attributes.new(name="Glaze", type="FLOAT_COLOR", domain="POINT")
    for dot, col in zip(glaze.data, colors):
        dot.color = col
    for face in mesh.polygons:
        face.use_smooth = True
    material = bpy.data.materials["SproutPorcelain"].copy()
    material.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = .36
    mesh.materials.append(material)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("Enamel", mesh))


def portrait(marker):
    TOY["kitten"]()
    bpy.context.view_layer.update()
    camera_pitch = Matrix.Rotation(radians(-32), 4, 'X')
    roll = Matrix.Rotation(radians(0 if marker else -4), 4, 'Z')
    turn = Matrix.Rotation(radians(0 if marker else 3), 4, 'Z')
    pose = roll @ camera_pitch @ turn @ Matrix.Translation((0, 0, -.63))
    for obj in bpy.context.scene.objects:
        if not obj.parent:
            obj.matrix_world = pose @ obj.matrix_world
    bpy.context.view_layer.update()
    bounds = [obj.matrix_world @ Vector(corner) for obj in bpy.context.scene.objects
              if obj.type == "MESH" for corner in obj.bound_box]
    lo, hi = [Vector([op(v[i] for v in bounds) for i in (0, 1)]) for op in (min, max)]
    centre = (lo + hi) * .5
    scale = (1.95 if marker else 1.40) / max(hi - lo)
    adjust = Matrix.Scale(scale, 4) @ Matrix.Translation((-centre.x, -centre.y, 0))
    for obj in bpy.context.scene.objects:
        if not obj.parent:
            obj.matrix_world = adjust @ obj.matrix_world
    if not marker:
        vitreous()


def area(position, hue, size, power):
    bpy.ops.object.light_add(type="AREA", location=position)
    light = bpy.context.object
    light.data.color = rgb(hue)
    light.data.shape = "DISK"
    light.data.size = size
    light.data.energy = power
    light.rotation_euler = (-light.location).to_track_quat("-Z", "Y").to_euler()


def render(draft, marker):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16 if draft or marker else 36
    scene.cycles.seed = 125
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = "OPENIMAGEDENOISE"
    scene.cycles.denoising_use_gpu = False
    scene.render.resolution_x = scene.render.resolution_y = 256 if marker else 512 if draft else 1024
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.world = bpy.data.worlds.new("Indigo")
    scene.world.color = (.20, .28, .49)
    area((-1.6, 2.7, 3.6), "fff1d3", 2.9, 236)
    area((2.7, -.2, 2.4), "d9eeff", 2.8, 111)
    area((0, -1.36, 2.35), "adcaff", 2.18, 29)
    area((1.5, 1.75, -.36), "fff7fb", 1.5, 78)
    bpy.ops.object.camera_add(location=(0, 0, 5))
    scene.camera = bpy.context.object
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = 2.04
    scene.render.filepath = str(MARKER if marker else draft.resolve() if draft else OUTPUT)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--draft", type=Path)
    parser.add_argument("--marker-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    if not bpy.app.background:
        raise RuntimeError("Use Blender background mode")
    for marker in ([True] if args.marker_only else [False] if args.draft else [True, False]):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        portrait(marker)
        render(args.draft, marker)
