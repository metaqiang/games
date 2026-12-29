"""Package the desktop artwork and render the independent 3D level marker.

blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_icon.py
Use -- --app-only for a desktop update or -- --marker-only for a new 3D cat.
"""
import argparse
import os
from math import radians
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
OUTPUT = HERE.parent / "game/assets/ui/rain_icon.png"
MARKER = HERE.parent / "game/assets/ui/kitten.png"
TOY = runpy.run_path(str(HERE / "build_sprout.py"))
rgb = TOY["pigment"]


def desktop(draft):
    """Build all platform sizes from the same source, outside the game tree."""
    master = HERE.parent / "art/moonwake.png"
    with tempfile.TemporaryDirectory(prefix="wsf-icon-") as tmp:
        stage = Path(tmp)
        subprocess.run(["swift", "-module-cache-path", os.environ.get("SWIFT_MODULECACHE_PATH", str(stage / "cache")),
                        str(HERE / "pack_icon.swift"), str(master), tmp], check=True)
        if draft:
            shutil.copyfile(stage / OUTPUT.name, draft)
            return
        for extension in [".png", ".icns", ".ico"]:
            target = OUTPUT.with_suffix(extension)
            shutil.copyfile(stage / target.name, target)


def portrait():
    TOY["kitten"]()
    bpy.context.view_layer.update()
    # The two white voxel shells share a face above each eye. Move the
    # ears 1/100 voxel forward for this portrait so Cycles sees one surface.
    for side in ("L", "R"):
        ear = bpy.data.objects["Ear" + side]
        ear.matrix_world = ear.matrix_world @ Matrix.Translation((0, -0.01 * TOY["UNIT"], 0))
    bpy.context.view_layer.update()
    camera_pitch = Matrix.Rotation(radians(-32), 4, 'X')
    pose = camera_pitch @ Matrix.Translation((0, 0, -.63))
    for obj in bpy.context.scene.objects:
        if not obj.parent:
            obj.matrix_world = pose @ obj.matrix_world
    bpy.context.view_layer.update()
    bounds = [obj.matrix_world @ Vector(corner) for obj in bpy.context.scene.objects
              if obj.type == "MESH" for corner in obj.bound_box]
    lo, hi = [Vector([op(v[i] for v in bounds) for i in (0, 1)]) for op in (min, max)]
    centre = (lo + hi) * .5
    scale = 1.95 / max(hi - lo)
    adjust = Matrix.Scale(scale, 4) @ Matrix.Translation((-centre.x, -centre.y, 0))
    for obj in bpy.context.scene.objects:
        if not obj.parent:
            obj.matrix_world = adjust @ obj.matrix_world


def area(position, hue, size, power):
    bpy.ops.object.light_add(type="AREA", location=position)
    light = bpy.context.object
    light.data.color = rgb(hue)
    light.data.shape = "DISK"
    light.data.size = size
    light.data.energy = power
    light.rotation_euler = (-light.location).to_track_quat("-Z", "Y").to_euler()


def render_marker():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    scene.cycles.seed = 125
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = "OPENIMAGEDENOISE"
    scene.cycles.denoising_use_gpu = False
    scene.render.resolution_x = scene.render.resolution_y = 256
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
    scene.render.filepath = str(MARKER)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    choice = parser.add_mutually_exclusive_group()
    choice.add_argument("--draft", type=Path)
    choice.add_argument("--app-only", action="store_true")
    choice.add_argument("--marker-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    if not bpy.app.background:
        raise RuntimeError("Use Blender background mode")
    if not args.marker_only:
        desktop(args.draft)
    if not args.app_only and not args.draft:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        portrait()
        render_marker()
