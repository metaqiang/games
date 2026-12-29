"""Sculpt the moonwatcher, the seated counterpart of Sprout.
blender -b --factory-startup --python-exit-code 1 -P tools/build_title_cat.py
Pass -- --preview /tmp/titlecat.png for a 3x CPU proof from the pier camera.
"""
import argparse
from math import sqrt, radians
from pathlib import Path
import sys

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
import build_sprout as sprout

UNIT = 0.030
# Local axes x right, y up, z towards the player, exactly as at runtime.
# A separate ramp for the golden rim leaves the backlit coat blue.
SHADOW = "42527a"
FUR = ("52658e", "60769b", "768bb1", "90a3c4", "a6b4ce", "b8c6d9", "d9dbe0")
HALO = "fff3cf"
PEACH = "ffd7b8"
RIM = "e8eaf0"


def glaze(value):
    return FUR[min(len(FUR) - 1, max(0, int(value)))] if value >= 0 else SHADOW


def ink(mesh, x, y, z, col):
    mesh.cells[x, y, z] = col


def volume(mesh, cx, cy, cz, rx, ry, rz, tone, lean=0):
    """Round a small ellipsoid on the integer lattice, painting in broad facets."""
    for y in range(max(0, int(cy - ry)), int(cy + ry) + 1):
        for x in range(int(cx - rx - abs(lean)) - 1, int(cx + rx + abs(lean)) + 2):
            v = (y - cy) / ry
            u = (x - cx - lean * v) / rx
            if u*u + v*v > 1:
                continue
            edge = round(rz * sqrt(1-u*u-v*v))
            for z in range(cz - edge, cz + edge + 1):
                ink(mesh, x, y, z, tone(u, v, (z-cz) / rz))


def ears(cat, side):
    for y in range(13):
        outer = 13 - int(y >= 11)
        inside = 3 + int(.78*y)
        for dx in range(inside, outer+1):
            depth = max(1, round((13-y)*.33))
            for z in range(-depth, depth+1):
                colour = glaze(2 + .17*y - .35*z)
                if dx <= inside+1:
                    colour = RIM
                if y > 7:
                    colour = "cfb6bb" if z >= 0 else "eaa4ab"
                if side < 0 and dx > 9 and z >= depth - 1:
                    colour = ("d89b9e", "f2bab0", "f3c8b7")[min(2, dx-10)]
                if dx == outer or dx == inside or y >= 11:
                    colour = HALO if side < 0 or dx == inside else PEACH
                ink(cat, side*dx - 4, y+42, z - 3, colour)


def head():
    mesh = sprout.Carving()
    # Plump, slightly flared cheeks and a level crown between the ears.
    spans = (5, 8, 10, 11, 13, 14, 14, 15, 15, 15, 15, 15, 15,
             15, 14, 14, 14, 13, 13, 12, 11, 9, 7, 4)
    for row, w in enumerate(spans):
        for x in range(-w, w+1):
            dz = max(1, round(w * .81 * sqrt(1 - (x / (w + .3))**2)))
            for z in range(-dz, dz+1):
                y = row+24
                u, v = (x + .34*z) / w, (row-11)/11
                col = glaze(2.48 + 1.14*v - 1.12*u - .64*z/dz + 1.05*u*u + .45*v*v)
                if row < 2:
                    col = "50668e"
                if u < -.76:
                    col = FUR[5]
                if u < -.93 or (y >= 46 and x < 0):
                    col = HALO
                if u > .96:
                    col = "b5acb8"
                if u > 1.02:
                    col = "efc7aa"
                if row >= 22:
                    col = RIM if x < 2 else FUR[5]
                ink(mesh, x - 4, y, z - 2, col)
    for sign in [-1, 1]:
        ears(mesh, sign)
        # Tiny tufts at the corners of the muzzle break the circular contour.
        for i, width in enumerate([0, 1, 2, 3, 1, 1, 2, 1]):
            for dx in range(width):
                for z in range(-3, 2):
                    ink(mesh, -4+sign*(14+dx), 29+i, z-4, HALO if sign < 0 else "c1bcc8")
        # The whiskers are deliberately only a single illuminated voxel wide.
        for strand in range(2):
            for i in range(10 if sign < 0 else 9):
                ink(mesh, -4+sign*(13+i), 33-strand*3-(i//5)*strand + (i//6)*(1-strand), -3,
                    FUR[5] if sign < 0 else "b3b0be")
    return mesh


def body():
    mesh = sprout.Carving()
    # Chest, tucked far paw, near foreleg, haunch, near hind paw.
    volume(mesh, 0, 16, 1, 10.4, 14.9, 8.8,
           lambda u,v,z: RIM if u+.3*z < -.90 else glaze(3.15-.8*z-2.15*u-3.0*max(0,v)-.2*abs(v)), -4.2)
    for x in [-4,-9]:
        volume(mesh, x, 10, -4, 3.2, 10.4, 3.3,
               lambda u,v,z: HALO if u+.32*z < -.78 else glaze(3.4-1.5*u-1.4*z))
        volume(mesh, x-1, 1, -5, 3.4, 2.1, 4.3,
               lambda u,v,z: RIM if u < -.5 else glaze(3.2+2*v-1.8*z))
    def haunch(u,v,z):
        k = u+.34*z
        if k > .97 and v > 0:
            return PEACH
        if k < -.8 and v > .1:
            return FUR[4]
        return glaze(1.8 + v*2 - .9*z + .65*abs(u) - u*.77)
    volume(mesh, 3, 9, 3, 11.2, 10.8, 9.8, haunch, -1.1)
    volume(mesh, -1, 9, 6, 7.8, 8.9, 7.5,
           lambda u,v,z: FUR[4] if (u+.3*z < -.72 and v >= 0) else glaze(2.3+v*1.75-.75*z-u*1.45))
    volume(mesh, -5, 1, 5, 4.2, 2.4, 3.9, lambda u,v,z: glaze(1.5 + v*2.5 - u))
    # Small, layered tufts down the chest and at the shoulder.
    for x,y in [(-13,17),(-12,16),(-13,20)]:
        for i in range(3):
            mesh.fill(x+i, y, -5, -3+i, RIM if i==0 else FUR[5])
        mesh.fill(x+1,y+1,-4,0,FUR[5])
    # Grazing moonlight and lantern highlights along opposite sides of the coat.
    for y in range(29):
        row = [(x+.34*z, x, z) for (x,j,z) in mesh.cells if j == y]
        if not row:
            continue
        left, right = min(row)[0], max(row)[0]
        for projected, x, z in row:
            if projected-left < .95:
                ink(mesh,x,y,z,HALO if y > 14 else FUR[6])
            elif projected-left < 2.1:
                ink(mesh,x,y,z,FUR[5])
            elif right-projected < .82 and 10 < y < 24:
                ink(mesh,x,y,z,PEACH if y > 16 else "ccc1bf")
    return mesh


def tail():
    mesh = sprout.Carving()
    # Curl the tip back over the rising arc, leaving an open teardrop of night.
    centers = [(6,5,9),(8,4,10),(11,4,11),(14,4,11),(17,5,11),(19,6,11),
               (21,8,10),(22,10,10),(22,12,10),(21,14,10),(19,15,10),(17,15,10)]
    for i,(x,y,z) in enumerate(centers):
        radius = 3.55 if i < 9 else 3.15 if i < 11 else 2.4
        volume(mesh, x,y,z,radius,radius,radius,
               lambda u,v,t: (PEACH if u+.34*t > 1 and i > 5 else
                                glaze(1.3+.35*i + 1.35*v-.82*t)))
    return mesh


def sculpt():
    # Quads of equal pigment are merged by the same mesher as the in-game cat.
    sprout.UNIT = UNIT
    sprout.paint()
    for part, name, pivot in [(body(), "Body", (0,0,0)), (head(), "Head", (-3,26,-2)),
                              (tail(), "Tail", (6,5,9))]:
        x,y,z = pivot
        origin = Vector((x,-z,y+.5))*UNIT
        part.finish(name, origin, pivot, tilt=0)
        if name == "Body":
            obj = bpy.data.objects[name]
            for vertex in obj.data.vertices:
                vertex.co += origin
            obj.location = (0, 0, 0)
    bpy.context.view_layer.update()


def proof(path):
    scene = bpy.context.scene
    mat = bpy.data.materials["SproutPorcelain"]
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    emit = nodes.new("ShaderNodeEmission")
    color = next(node for node in nodes if node.type == "VERTEX_COLOR")
    links.new(color.outputs["Color"], emit.inputs["Color"])
    links.new(emit.outputs[0], nodes.get("Material Output").inputs[0])
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    scene.cycles.use_denoising = False
    scene.world = bpy.data.worlds.new("Blue hour")
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (*sprout.pigment("123454"), 1.0)
    scene.render.resolution_x = scene.render.resolution_y = 650
    scene.render.resolution_percentage = 100
    bpy.ops.object.camera_add(location=(-3.85,-10.8,2.05))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (radians(90), 0, 0)
    cam.data.lens = 36 * 938 * 3 / scene.render.resolution_x
    cam.data.shift_x = 4.0 * 938 * 3 / (10.8 * scene.render.resolution_x)
    cam.data.shift_y = -1.22 * 938 * 3 / (10.8 * scene.render.resolution_y)
    cam.data.clip_start = .02
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"art/title_cat.blend"), compress=True)
    if path:
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("Run in Blender background mode")
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sculpt()
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "game/assets/models/title_cat.glb"),
        export_format="GLB", export_vertex_color="ACTIVE", export_yup=True,
        export_animations=False, export_texcoords=False)
    proof(args.preview)
