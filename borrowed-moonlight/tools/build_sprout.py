"""Sculpt the moon harbour keeper in Blender 5.3.

blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_sprout.py
Add -- --preview /tmp/sprout.png for a Cycles CPU portrait.
The articulated pieces share one vertex-colour material. The Blender to glTF
axis conversion puts the feet on Y=0 and the character facing +Z.
"""
import argparse
from math import cos, sin, sqrt, radians
from pathlib import Path
import sys

import bpy
from mathutils import Vector

MODEL = Path(__file__).resolve().parents[1] / "game/assets/models/sprout_toy.glb"
UNIT = .032
TILT = radians(55)
ORIGIN = Vector((0, 0, .725))
UP = Vector((0, sin(TILT), cos(TILT)))
FRONT = Vector((0, -cos(TILT), sin(TILT)))
RIGHT = Vector((1, 0, 0))


def pigment(value):
    # Palette values are sRGB. glTF stores COLOR_0 in linear space.
    def linear(channel):
        c = channel / 255
        return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4
    return Vector(tuple(linear(c) for c in bytes.fromhex(value)))


def paint():
    mat = bpy.data.materials.new("SproutPorcelain")
    mat.use_backface_culling = True
    nodes = mat.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .64
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Glaze"
    mat.node_tree.links.new(attr.outputs["Color"], shader.inputs["Base Color"])


def anchor(x, y, z):
    return ORIGIN + UNIT*(x*RIGHT + y*UP + z*FRONT)


class Carving:
    """Cells are indexed by screen-right, up the face and outward from the face."""

    def __init__(self):
        self.cells = {}

    def fill(self, x, y, near, far, tone):
        for z in range(near, far + 1):
            self.cells[x, y, z] = tone

    def skin(self):
        # Omit hidden faces, then merge adjacent rectangles of the same glaze.
        planes = {}
        for p, tone in self.cells.items():
            for axis in range(3):
                u, v = (axis + 1) % 3, (axis + 2) % 3
                for sign in (-1, 1):
                    q = list(p)
                    q[axis] += sign
                    if tuple(q) not in self.cells:
                        key = axis, sign, p[axis] + sign * .5, tone
                        planes.setdefault(key, set()).add((p[u], p[v]))
        for (axis, sign, depth, tone), grid in planes.items():
            u, v = (axis + 1) % 3, (axis + 2) % 3
            while grid:
                x, y = min(grid)
                w = h = 1
                while (x + w, y) in grid:
                    w += 1
                while all((i, y + h) in grid for i in range(x, x + w)):
                    h += 1
                for i in range(x, x + w):
                    for j in range(y, y + h):
                        grid.remove((i, j))
                corners = []
                for i, j in ((0, 0), (w, 0), (w, h), (0, h)):
                    p = [0, 0, 0]
                    p[axis], p[u], p[v] = depth, x + i - .5, y + j - .5
                    corners.append(Vector((p[0], -p[2], p[1])))
                yield corners[::sign], tone

    def finish(self, name, origin, pivot=(0, 0, 0), tilt=TILT, ground=False):
        points, faces, colors = [], [], []
        offset = Vector((pivot[0], -pivot[2], pivot[1]))
        for verts, tone in self.skin():
            start = len(points)
            points.extend((v - offset) * UNIT for v in verts)
            colors.extend([(*pigment(tone), 1)]*4)
            faces.append(tuple(range(start, start + 4)))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points, [], faces)
        glaze = mesh.color_attributes.new(name="Glaze", type="FLOAT_COLOR", domain="POINT")
        for point, col in zip(glaze.data, colors):
            point.color = col
        mesh.materials.append(bpy.data.materials["SproutPorcelain"])
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = origin
        obj.rotation_euler.x = -tilt
        if ground:
            obj.location.z = -min(v.z for v in points)


# Salt-bleached sailcloth, oilskin and an iron-red strip of signal flag.
# Every colour except the lantern eyes has a cool, low-value shadow.
IVORY, LINEN, HAZE, FOLD, BIND = "fbf6e5", "e2e9e5", "b8cdd2", "819eae", "536f83"
MASK, VEIL = "0c1423", "18283a"
INK, INDIGO, OIL, SEA, FOAM = "101c2b", "153046", "1d4960", "326c79", "6e9d9f"
BRONZE, COPPER, BRASS = "7a4b36", "b97745", "e1af67"
WINE, RUST, RED, SELVEDGE = "712d30", "a63f31", "d95a33", "f28d4b"


def parent(name, target):
    obj = bpy.data.objects[name]
    frame = obj.matrix_world.copy()
    obj.parent = bpy.data.objects[target]
    obj.matrix_world = frame


def ears(sign, side):
    # The low points are folds of the hood, turning out along the ear seam.
    ear = Carving()
    for j, row in enumerate([
        ".....hh", "....hlw", "...hlww", "..hlelw", ".hleehl", "hlleebh", "hlllhh."
    ]):
        for i, c in enumerate(row):
            if c == ".":
                continue
            rim = {"w": IVORY, "l": LINEN, "h": HAZE, "e": FOLD, "b": BIND}[c]
            depth = min(j + 1, 4)
            ear.fill(sign*i, -j, -depth, depth - 1, HAZE if j > 3 else LINEN)
            ear.fill(sign*i, -j, depth, depth, rim)
    ear.finish("Ear"+side, anchor(sign*5.85, 5.75, .64), (sign*3, -5, 0))


def eyes():
    # Two slivers of warm light inside the recessed hood. Their common
    # origin is also the pivot for blinks and the lids drawn at runtime.
    eyes = bpy.data.objects.new("Eyes", None)
    bpy.context.scene.collection.objects.link(eyes)
    eyes.location = anchor(0, 1.14, 5.18)
    eyes.rotation_euler.x = -TILT
    for sign, side in [(-1, "L"), (1, "R")]:
        iris = Carving()
        for x in range(-1, 2):
            iris.fill(x, 0, 0, 0, "ffbc57" if x else "ffea99")
        iris.finish("Pupil"+side, anchor(sign*3.31, 1.14, 5.18))
        bpy.data.objects["Pupil"+side].scale.z = 1.43


def paws(sign, side):
    # A narrow visible paw beneath the brass-bound cuff, dark leather boots.
    hand = Carving()
    for y, (width, tone) in enumerate([(1, HAZE), (2, LINEN), (2, INDIGO),
                                        (2, COPPER), (2, OIL), (2, SEA), (1, SEA)]):
        for x in range(-width, width):
            d = 2 if -1 <= x <= 0 and 1 <= y <= 5 else 1
            hand.fill(x, y, -d, d, tone if x*sign < 1 or y < 2 else INDIGO)
    hand.finish("Hand" + side, anchor(sign * 6.06, -10.6, 4.64), (-.5, 3, 0))
    foot = Carving()
    for y, tone in enumerate([INK, INDIGO, OIL, BRONZE, INK, INK, INK]):
        for x in range(-2, 2):
            toe = 3 if y <= 1 else 2 if y == 2 else 1
            foot.fill(x, y, -2, toe, tone)
    foot.finish("Foot" + side, (sign * .106, -.20, 0), (-.5, 3, 0), tilt=0, ground=True)


def mantle(body):
    # The shoulders overlap like shingles. Draw both layers from the hem
    # inwards, alternating long and short tips instead of a horizontal band.
    for sign in (-1, 1):
        for x, hem in enumerate([-11, -11, -12, -11, -10, -9, -10, -9, -9, -8, -9]):
            for y in range(hem, -2):
                if x > 6 and y > 1-x:
                    continue
                depth = 6 - x//4
                tone = (INK, OIL, SEA, SEA, OIL)[min(y-hem, 4)]
                if y == hem + 1 and x in (2, 6, 9):
                    tone = FOAM
                body.fill(sign*x, y, -5, depth, tone)
                if y >= -8 + x//3:
                    body.fill(sign*x, y, depth+1, depth+1, INDIGO if y == -8+x//3 else SEA)


def neckwear(body):
    # A high, asymmetrically wrapped collar and a broken bronze crescent.
    for x in range(-8, 9):
        bottom = -7 + abs(x+1)//4
        for y in range(bottom, -2 + abs(x)//4):
            d = 8 - (abs(x)//3)**2
            body.fill(x, y, d-4, d, WINE if y == bottom else RUST)
            if y == bottom+1 or y == -4 + x//4:
                body.fill(x, y, d, d+1, SELVEDGE if x in (2, 3) else RED)
    for j, row in enumerate([".aa.", "a...", "ab..", ".ba.", "..bb"]):
        for i, c in enumerate(row):
            if c != ".":
                body.fill(i-3, -5-j, 9, 10, BRASS if c == "a" else COPPER)

    # The loose end leaves the knot and drops in a shallow S. It has its own
    # hinge so walking, stops and the breeze can move it without moving the coat.
    scarf = Carving()
    for x, top in enumerate([0, 0, 1, 1, 1, 0, 0, -1, -2, -3, -4, -5, -5, -6]):
        depth = -min(x, 7)
        for k in range((4, 4, 3, 2)[max(0, x-10)]):
            tone = (RED, RUST, RED, WINE)[k]
            if x == 10 + k//2:
                tone = SELVEDGE
            scarf.fill(x, top-k, depth-2, depth, tone)
    scarf.finish("Scarf", anchor(4.12, -3.4, 6.18))


def torso():
    body = Carving()
    # High waist, divided hem and a pair of recessed boots. The stepped
    # lining reaches both the overhead board feet and the level harbour rig.
    for sign in (-1, 1):
        for x in range(2, 5):
            for y in range(-17, -12):
                body.fill(sign*x, y, -4, 0, INK)
        for x, hem in enumerate([-14, -14, -15, -16, -16, -17, -17, -16, -17, -16]):
            for y in range(hem, -4):
                if x > 5 + max(0, (-10-y)*2//3):
                    continue
                depth = 4 - x//3
                fold = (INK, INDIGO, OIL, INDIGO, OIL, INK, INDIGO, SEA, OIL, INDIGO)[x]
                if y == hem:
                    fold = INK
                elif y == hem + 1 and x >= 2:
                    fold = SEA
                elif y == -11:
                    fold = BRONZE
                back = -4 - (3 if -16 <= y <= -12 and x < 5 else 1)
                body.fill(sign*x, y, back, depth, fold)
    mantle(body)
    # A rain cape hangs in tapering panels from the back of the collar.
    for x in range(-9, 10):
        u = abs(x)
        hem = -17 + u//2
        for y in range(hem, -1-u//2):
            back = -7 - (y < -8) + u//4
            depth = back - int(u in (0, 3, 4, 8))
            tone = INDIGO if u in (2, 5) else OIL
            if y == hem + 1:
                tone = SEA
            elif y == hem:
                tone = INK
            if y >= -7 + u//3:
                tone = RUST if y >= -4 else SEA
                depth -= 1
            body.fill(x, y, depth, -3, tone)
    neckwear(body)
    body.finish("Body", ORIGIN)

    # A taper of white fur beyond the far edge of the mantle.
    tail = Carving()
    for j, x in enumerate([0, -3, -5, -6, -7, -7, -7, -6, -6]):
        start = x if j == 8 else x-1
        stop = (2, 1, -1, -3, -5, -6, -6, -5, -5)[j]
        for i in range(start, stop+1):
            tail.fill(i, j, -1, 1, (FOLD, FOLD, HAZE, HAZE, HAZE, LINEN, LINEN, IVORY, IVORY)[j])
    tail.finish("Tail", anchor(-5, -13, -4.28))


def head():
    hood = Carving()
    # Rows from crown to throat. A peaked opening over a deep, dark lining
    # keeps the eye slits legible from oblique angles and at a single tile.
    profile = [(2, 2, -1), (4, 4, -1), (6, 5, -1), (7, 6, -1),
               (8, 7, 1), (8, 7, 3), (9, 7, 5), (9, 7, 6),
               (9, 7, 6), (9, 7, 6), (9, 7, 6), (9, 7, 6),
               (8, 7, 5), (7, 6, 4), (6, 5, 2)]
    for j, (width, radius, opening) in enumerate(profile):
        y = 10 - j
        for x in range(-width, width+1):
            u = abs(x)
            d = max(1, round(radius * sqrt(1 - (u / (width + .6))**5)))
            tone = HAZE if u >= width-1 or j >= 11 else LINEN
            hood.fill(x, y, -d, min(4, d), tone)
            if u == width and 3 < j < 13:
                hood.fill(x, y, -d, 0, HAZE if j < 10 else FOLD)
            if y < 5 and u in (5, 6):
                hood.fill(x, y, -d-1, -d, HAZE if u == 5 else FOLD)
            if u <= opening:
                hood.fill(x, y, 4, 4, VEIL if y < 0 else MASK)
            elif opening >= 0 or y == 7:
                edge = u-opening
                d = max(d, 7 if edge <= 2 else d)
                trim = (IVORY if edge <= 2 else LINEN) if y > 0 else HAZE
                if u == width or edge == 3:
                    trim = FOLD if j > 8 else HAZE
                hood.fill(x, y, 5, d, BIND if edge == 1 else tone)
                hood.fill(x, y, d, d + int(edge <= 2), trim)
            else:
                hood.fill(x, y, min(4, d), d, IVORY if x < 0 else LINEN)
    hood.finish("Head", ORIGIN)


def kitten():
    paint()
    torso()
    head()
    eyes()
    for sign, side in ((-1, "L"), (1, "R")):
        ears(sign, side)
        paws(sign, side)
    bpy.context.view_layer.update()
    for side in ("L", "R"):
        parent("Pupil"+side, "Eyes")
        parent("Ear"+side, "Head")
    parent("Eyes", "Head")


def preview(path):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 20
    scene.cycles.seed = 17
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = "OPENIMAGEDENOISE"
    scene.cycles.denoising_use_gpu = False
    scene.render.resolution_x = scene.render.resolution_y = 384
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (.38, .43, .53)
    bpy.ops.mesh.primitive_plane_add(size=40)
    ground = bpy.data.materials.new("Ground")
    ground.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (.07, .135, .28, 1)
    bpy.context.object.data.materials.append(ground)
    for xyz, power, size in [((-2, -2, 4), 155, 3.7), ((2, 2, 3), 118, 2.3)]:
        bpy.ops.object.light_add(type="AREA", location=xyz)
        light = bpy.context.object
        light.data.energy = power
        light.data.shape = "DISK"
        light.data.size = size
        light.rotation_euler = (ORIGIN - light.location).to_track_quat("-Z", "Y").to_euler()
    target = Vector((0, 0, .72))
    angle = radians(59)
    direction = Vector((0, -cos(angle), sin(angle)))
    bpy.ops.object.camera_add(location=target + direction * 6)
    scene.camera = bpy.context.object
    scene.camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = 1.56
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    if not bpy.app.background:
        raise RuntimeError("Run in Blender background mode")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kitten()
    bpy.ops.export_scene.gltf(filepath=str(MODEL), export_format="GLB", export_vertex_color="ACTIVE",
                              export_yup=True, export_animations=False, export_texcoords=False)
    if args.preview:
        preview(args.preview.resolve())
