#!/usr/bin/env python3
"""Voxel graybox -> Blender CPU preview -> GLB -> validated Godot test scene.

python3 blender_bridge.py --out <new-folder> [--accent '#54e8ce'] [--power 75]
Edit a COPY of the generated model.json; pass --spec <copy> and a fresh --out.
Block format [palette name, x, y, z, width, depth, height], Blender Z up.
Collision boxes omit the palette name. 1 unit is 0.125 m. No external packages.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


STEP = 0.125


def lantern_arch():
    blocks = []
    # The origin is on the floor, centered on the opening.
    for x in (-7, 7):
        blocks.extend([
            ["basalt", x-3, -3, 0, 6, 6, 1], ["slate", x-2, -2, 1, 4, 4, 2],
            ["brass", x-2, -2, 3, 4, 4, 1], ["slate", x-2, -2, 4, 4, 4, 12],
            ["basalt", x-1, -2, 4, 2, 1, 12], ["accent", x-1, -2, 12, 2, 1, 3],
            ["brass", x-2, -2, 16, 4, 4, 1], ["ice", x-3, -3, 17, 6, 6, 1],
            ["basalt", x-2, -2, 18, 4, 4, 2]
        ])
    blocks.extend([
        ["basalt", -5, -2, 19, 10, 4, 1], ["slate", -10, -3, 20, 20, 6, 1],
        ["ice", -9, -2, 21, 18, 4, 1], ["slate", -7, -2, 22, 14, 4, 1],
        ["ice", -5, -1, 23, 10, 2, 1], ["brass", -2, -3, 20, 4, 1, 2],
        ["accent", -1, -3, 20, 2, 1, 2], ["brass", -1, -1, 17, 2, 2, 2],
        ["accent", -2, -2, 14, 4, 4, 3], ["brass", -1, -2, 15, 2, 1, 1],
        ["accent", -1, -1, 13, 2, 2, 1]
    ])
    return {"palette": {"basalt": "#26304a", "slate": "#546794", "brass": "#efa754",
                        "ice": "#c5e6fa", "accent": "#54e8ce"}, "blocks": blocks,
            "boxes": [[-9,-2,1,4,4,18], [5,-2,1,4,4,18], [-9,-2,19,18,4,4],
                      [-2,-2,13,4,4,6], [-10,-3,0,6,6,1], [4,-3,0,6,6,1]]}


def validate(spec):
    palette = spec["palette"]
    if "accent" not in palette or not 1 <= len(palette) <= 16:
        raise ValueError("Palette must contain 'accent' and at most 16 colors")
    for name, color in palette.items():
        if not re.fullmatch("[a-z][a-z0-9_]{0,23}", name) or not re.fullmatch("#[0-9A-Fa-f]{6}", color):
            raise ValueError("Use snake_case keys and #RRGGBB values")
    if not 1 <= len(spec["blocks"]) <= 256 or not 1 <= len(spec["boxes"]) <= 48:
        raise ValueError("Expected 1–256 blocks and 1–48 collision boxes")
    for name, *_ in spec["blocks"]:
        if name not in palette:
            raise ValueError("Missing palette entry " + str(name))
    if "accent" not in {b[0] for b in spec["blocks"]}:
        raise ValueError("An accent block is required to validate materials")
    for box in [b[1:] for b in spec["blocks"]] + spec["boxes"]:
        if (len(box) != 6 or not all(type(n) is int and abs(n) <= 32 for n in box)
                or min(box[3:]) <= 0 or box[2] < 0):
            raise ValueError("Box must be integer [x,y,z,w,d,h], |n| <= 32, dimensions > 0, z >= 0")
    if sum(w*d*h for _, x,y,z,w,d,h in spec["blocks"]) > 8192:
        raise ValueError("Graybox budget exceeded")
    if min(b[3] for b in spec["blocks"]) != 0:
        raise ValueError("Object must touch z=0")


def build(out, power):
    import bpy
    from mathutils import Vector
    if not bpy.app.background or any((out/f).exists() for f in ("scene.blend","preview.png","front.png","godot/prop.glb")):
        raise RuntimeError("Use an isolated, fresh background run")
    spec = json.loads((out / "model.json").read_text())
    validate(spec)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 18
    scene.cycles.seed = 2401
    scene.cycles.use_animated_seed = False
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = "OPENIMAGEDENOISE"
    scene.cycles.denoising_use_gpu = False
    scene.cycles.max_bounces = 2
    scene.render.resolution_x = 480
    scene.render.resolution_y = 360
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.world = bpy.data.worlds.new("Nightsky")
    scene.world.color = (0.15, 0.21, 0.38)
    scene.view_settings.view_transform = "AgX"

    def material(name, color):
        mat = bpy.data.materials.new(name)
        if bpy.app.version < (5,0,0):
            mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        channels = [int(color[j:j+2], 16)/255 for j in (1,3,5)]
        rgba = tuple(c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in channels)+(1.,)
        mat.diffuse_color = rgba
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = 0.78
        if name == "accent":
            bsdf.inputs["Emission Color"].default_value = rgba
            bsdf.inputs["Emission Strength"].default_value = 0.82
        return mat

    # Rasterize boxes with last-write-wins occupancy, then cull internal faces.
    cells = {}
    for name, x,y,z,w,d,h in spec["blocks"]:
        for i in range(x,x+w):
            for j in range(y,y+d):
                for k in range(z,z+h):
                    cells[i,j,k] = name
    names = sorted(set(cells.values()))
    if "accent" not in names:
        raise ValueError("The accent layer is hidden")
    verts, faces, indices = {}, [], []
    for pos, name in cells.items():
        for a in range(3):
            for sign in (-1,1):
                adj = list(pos)
                adj[a] += sign
                if tuple(adj) in cells:
                    continue
                quad = []
                for u,v in [(0,0),(1,0),(1,1),(0,1)]:
                    p = list(pos)
                    p[a] += int(sign > 0)
                    p[(a+1)%3] += u
                    p[(a+2)%3] += v
                    quad.append(verts.setdefault(tuple(n*STEP for n in p), len(verts)))
                faces.append(quad if sign > 0 else quad[::-1])
                indices.append(names.index(name))
    mesh = bpy.data.meshes.new("VoxelProp")
    mesh.from_pydata(list(verts), [], faces)
    for name in names:
        mesh.materials.append(material(name, spec["palette"][name]))
    for poly, idx in zip(mesh.polygons, indices):
        poly.material_index = idx
    if mesh.validate():
        raise ValueError("Invalid mesh topology")
    mesh.update()
    obj = bpy.data.objects.new("VoxelProp", mesh)
    scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.context.view_layer.update()
    project = out / "godot"
    bpy.ops.export_scene.gltf(filepath=str(project/"prop.glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_apply=True,
                              export_cameras=False, export_lights=False, export_animations=False)
    xyz = [max(p[a] for p in verts)-min(p[a] for p in verts) for a in range(3)]
    meta = {"bounds": [xyz[0],xyz[2],xyz[1]], "materials": names, "solids": len(cells),
            "triangles": 2*len(faces), "voxel_m": STEP, "blender": bpy.app.version_string,
            "boxes": spec["boxes"], "accent": spec["palette"]["accent"], "power": power}
    (project/"manifest.json").write_text(json.dumps(meta,indent=2)+"\n")
    center = Vector(tuple((max(p[a] for p in verts)+min(p[a] for p in verts))/2 for a in range(3)))
    span = max(xyz)
    bpy.ops.mesh.primitive_plane_add(size=span*80, location=(0,0,-.002))
    stage = bpy.context.object
    stage.name = "StudioFloor"
    stage.data.materials.append(material("floor", "#273253"))

    def aim(o, direction):
        o.location = center+Vector(direction)*span
        o.rotation_euler = (center-o.location).to_track_quat("-Z","Y").to_euler()

    for name, direction, color, ratio in [("Key", (-1.1,-1.4,1.8), (1.,.87,.72),1.7),
            ("Fill", (1.4,-.6,1.2), (.34,.56,1.),1.), ("Edge", (.3,1.1,1.5),(.4,.9,1.),1.4)]:
        light = bpy.data.lights.new(name,"AREA")
        light.energy = power*span**2*ratio
        light.size = span*1.25
        light.color = color
        lamp = bpy.data.objects.new(name,light)
        scene.collection.objects.link(lamp)
        aim(lamp,direction)
    camera = bpy.data.cameras.new("HeroCamera")
    camera.type = "ORTHO"
    cam = bpy.data.objects.new("HeroCamera",camera)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.filepath = "//preview.png"
    for label, direction in [("front",(0,-3,.20)),("preview",(1.4,-3.2,1.52))]:
        aim(cam,direction)
        bpy.context.view_layer.update()
        inv = cam.matrix_world.inverted()
        points = [inv@Vector(p) for p in obj.bound_box]
        camera.ortho_scale = max(max(abs(p.x),abs(p.y)*4/3) for p in points)*2.46
        if label == "preview":
            bpy.ops.wm.save_as_mainfile(filepath=str(out/"scene.blend"))
        scene.render.filepath = str(out/(label+".png"))
        bpy.ops.render.render(write_still=True)


GODOT_CHECK = '''extends SceneTree

func _initialize() -> void:
    var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    if doc.append_from_file("res://prop.glb", state) != OK:
        fail("GLB read failed")
        return
    var root := doc.generate_scene(state) as Node3D
    if not root:
        fail("GLB scene missing")
        return
    var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
    if meshes.size() != 1:
        fail("Expected a single mesh")
        return
    var prop := meshes[0] as MeshInstance3D
    var box: AABB = prop.transform * prop.get_aabb()
    var dims: Array = spec["bounds"]
    var expected := Vector3(dims[0],dims[1],dims[2])
    if not box.size.is_equal_approx(expected) or not is_zero_approx(box.position.y):
        fail("Wrong scale, axis or pivot")
        return
    var colors: Array = spec["materials"]
    var triangles: int = 0
    for i: int in prop.mesh.get_surface_count():
        var mat := prop.mesh.surface_get_material(i) as StandardMaterial3D
        if not mat or not colors.has(mat.resource_name):
            fail("PBR material missing or renamed")
            return
        if mat.resource_name == "accent":
            var rgb := Color.from_string(spec["accent"], Color.WHITE)
            var delta := mat.albedo_color-rgb
            if not mat.emission_enabled or maxf(absf(delta.r),maxf(absf(delta.g),absf(delta.b))) > 0.015:
                fail("Accent emission or color missing")
                return
        colors.erase(mat.resource_name)
        var data: Array = prop.mesh.surface_get_arrays(i)
        triangles += int(data[Mesh.ARRAY_INDEX].size() / 3.0)
    if not colors.is_empty() or triangles != int(spec["triangles"]):
        fail("Material count or triangle count mismatch")
        return
    var body := StaticBody3D.new()
    body.name = "Collision"
    root.add_child(body)
    body.owner = root
    for item: Array in spec["boxes"]:
        var piece := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        var scale_m: float = float(spec["voxel_m"])
        shape.size = Vector3(item[3],item[5],item[4]) * scale_m
        piece.shape = shape
        piece.position = Vector3(item[0],item[2],-item[1]) * scale_m + shape.size * Vector3(.5,.5,-.5)
        body.add_child(piece,true)
        piece.owner = root
    var packed := PackedScene.new()
    if packed.pack(root) != OK or ResourceSaver.save(packed,"res://prop.tscn") != OK:
        fail("Cannot pack prop scene")
        return
    root.free()
    var loaded := ResourceLoader.load("res://prop.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
    if loaded == null:
        fail("Cannot reload prop scene")
        return
    var copy := loaded.instantiate()
    var boxes: int = copy.find_children("*", "CollisionShape3D", true, false).size()
    if copy.find_children("*", "MeshInstance3D", true, false).size() != 1 or boxes != spec["boxes"].size():
        fail("Scene lost mesh or collision proxies")
        return
    copy.free()
    print("BRIDGE_OK ",Engine.get_version_info()["string"]," bounds=",box.size," triangles=",triangles," boxes=",boxes)
    quit(0)

func fail(message: String) -> void:
    push_error(message)
    quit(1)
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--spec", type=Path)
    parser.add_argument("--accent")
    parser.add_argument("--power", type=float, default=75.)
    args = parser.parse_args()
    if not 1 <= args.power <= 500:
        parser.error("Light power must be in 1..500")
    spec = json.loads(args.spec.read_text()) if args.spec else lantern_arch()
    if args.accent:
        spec["palette"]["accent"] = args.accent
    validate(spec)
    blender = shutil.which("blender") or "/Applications/Blender.app/Contents/MacOS/Blender"
    godot = shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot"
    for binary in [blender,godot]:
        if not Path(binary).is_file():
            parser.error(f"Missing {binary}")
    if args.out.is_symlink() or args.out.exists():
        parser.error("--out must point to a fresh, nonexisting directory")
    args.out.mkdir(mode=0o700)
    out = args.out.resolve()
    (out/"model.json").write_text(json.dumps(spec, indent=2)+"\n")
    project = out/"godot"
    project.mkdir()
    (project/"project.godot").write_text('config_version=5\n[application]\nconfig/name="BridgeQA"\nconfig/features=PackedStringArray("4.8")\n[debug]\nfile_logging/enable_file_logging=false\n')
    (project/"check.gd").write_text(GODOT_CHECK)
    env = dict(os.environ)
    for key in ["HOME","TMPDIR","XDG_DATA_HOME","XDG_CACHE_HOME","XDG_CONFIG_HOME","BLENDER_USER_RESOURCES"]:
        path = out / ".sandbox" / key.lower()
        path.mkdir(parents=True)
        env[key] = str(path)
    env["PYTHONDONTWRITEBYTECODE"] = "1"

    def run(label, cmd, marker=None):
        logfile = out/(label+".log")
        with logfile.open("w") as stream:
            p = subprocess.run(cmd, cwd=out, env=env, stdout=stream,
                               stderr=subprocess.STDOUT, timeout=120, check=False)
        log = logfile.read_text(errors="replace")
        if p.returncode or "ERROR:" in log or "SCRIPT ERROR" in log or (marker and marker not in log):
            raise RuntimeError(f"{label} exit={p.returncode} see {logfile}\n{log[-1400:]}")
        if marker:
            print(next(line for line in log.splitlines() if marker in line))

    run("blender", [blender,"--background","--factory-startup","--disable-autoexec","--offline-mode",
                    "--threads","3","--python-exit-code","42","--python",str(Path(__file__).resolve()),
                    "--","build",str(out),str(args.power)])
    for filename in ["scene.blend","preview.png","front.png","godot/prop.glb","godot/manifest.json"]:
        if (out/filename).stat().st_size < 100:
            raise RuntimeError("Missing output " + filename)
    cmd = [godot,"--headless","--path",str(project),"--audio-driver","Dummy"]
    run("syntax",cmd+["--check-only","--script","res://check.gd"])
    run("import",cmd+["--script","res://check.gd"],"BRIDGE_OK")
    print("Inspect", out/"preview.png", "and", out/"front.png")


if __name__ == "__main__":
    if "bpy" in sys.modules and "--" in sys.argv:
        mode, root, power = sys.argv[sys.argv.index("--")+1:]
        if mode != "build" or Path(root).resolve() != Path.cwd():
            raise SystemExit("Internal stage requires the dedicated output directory")
        build(Path(root), float(power))
    else:
        main()
