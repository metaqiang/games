"""Sculpt the moving voxel kitten in Blender 5.3.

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
UNIT = .038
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


# Warm white in the key light, cool off-white only on the undersides.
WHITE = "fffdfa"
PEARL = "f3f5fa"
SHADE = "d8dfee"
PINK = "ffb5b5"
INK = "191928"


def parent(name, target):
    obj = bpy.data.objects[name]
    frame = obj.matrix_world.copy()
    obj.parent = bpy.data.objects[target]
    obj.matrix_world = frame


def ears(sign, side):
    ear = Carving()
    for j, row in enumerate(reversed([
        ".....ww.", "....wwww", "...wwpww", "..wwppww",
        ".wwpppww", "wwppppww", "wwwwwwww", "wwwwwww."
    ])):
        for i, c in enumerate(row):
            if c != ".":
                ear.fill(sign*i, j, -1, 3 if c=="p" else 4, PINK if c=="p" else WHITE)
    ear.finish("Ear"+side, anchor(sign*2, 5, 1))


def eyes():
    # Separate bean-shaped eyes with one glint each. Rotate / blink around
    # their shared centre instead of compressing the cheeks with the lids.
    eyes = bpy.data.objects.new("Eyes", None)
    bpy.context.scene.collection.objects.link(eyes)
    eyes.location = anchor(0, -.72, 7.15)
    eyes.rotation_euler.x = -TILT
    for center, side in [(-5, "L"), (5, "R")]:
        iris = Carving()
        for y in range(-2, 3):
            for x in range(-2, 2):
                if abs(y) == 2 and x in (-2, 1):
                    continue
                c = "ffffff" if (x, y) == (-1, 1) else INK
                iris.fill(x, y, 0, 0, c)
        iris.finish("Pupil"+side, anchor(center, -.72, 7.15), (-.5, 0, 0))


def paws(sign, side):
    hand = Carving()
    for y, width in enumerate((1, 2, 2, 2, 1)):
        for x in range(-width, width):
            d = 2 if -1 <= x <= 0 and y in (1, 2, 3) else 1
            hand.fill(x, y, -d, d, [SHADE, PEARL, WHITE, WHITE, WHITE][y])
    hand.finish("Hand" + side, anchor(sign * 6.15, -7.6, 7.5), (-.5, 2, 0))
    foot = Carving()
    for y, width in enumerate((2, 3, 3, 2)):
        for x in range(-width, width):
            d = 3 if -2 <= x <= 1 and y in (1, 2) else 2
            foot.fill(x, y, -d, d, [SHADE, PEARL, WHITE, WHITE][y])
    foot.finish("Foot" + side, (sign * .135, -.20, 0), (-.5, 1.5, 0), tilt=0, ground=True)


def torso():
    body = Carving()
    for sign in (-1, 1):
        for x in range(2, 6):
            for y in range(-14, -10):
                body.fill(sign*x, y, -8, -3, PEARL)
        for y in (-7, -8, -9):
            for x in (5, 6):
                body.fill(sign*x, y, 3, 6, PEARL)
    for j, half in enumerate((4, 5, 6, 6, 6, 6, 6, 5)):
        for x in range(-half, half+1):
            fur = WHITE if j>1 and abs(x)<half else PEARL
            body.fill(x, j-13, -3, 4 if abs(x)<half-1 else 3, fur if j else SHADE)
    body.finish("Body", ORIGIN)
    # Curl the tail out and back in, so it reads as a tail at thumbnail size.
    tail = Carving()
    for j, row in enumerate(reversed([
        ".......ww.", "......wwww", "......wwww", ".......www",
        ".......www", "......wwww", ".....wwww.", "...wwwww..",
        "wwwwwww...", "wwwww.....", "www......."
    ])):
        for x, c in enumerate(row):
            if c != ".":
                tail.fill(-x, j, -1, 1, WHITE if j>4 else PEARL)
    tail.finish("Tail", anchor(-5, -11, -4))


def head():
    face = Carving()
    # A domed forehead with a flat centre for the moving eye meshes, wide
    # cheeks and a short chin. Use geometry to shade the white coat.
    profile = [(3,3), (6,4), (7,5), (8,6), (9,6), (9,7),
               (10,7), (10,7), (10,7), (10,7), (10,7), (10,7),
               (9,7), (9,6), (8,5), (6,4), (4,3)]
    for j, (width, radius) in enumerate(profile):
        y = 8 - j
        for x in range(-width, width+1):
            d = max(1, round(radius * sqrt(1 - (x / (width + .6))**6)))
            if abs(x)<=7 and -4<=y<=3:
                d = 7
            tone = SHADE if y == -8 else PEARL if y <= -6 else WHITE
            face.fill(x, y, -d, d, tone)
            if y == -3 and abs(x) in (7, 8, 9):
                face.fill(x, y, d, d, PINK)
    face.fill(0, -2, 7, 7, PINK)
    for x, y in [(-2,-3),(-1,-4),(0,-3),(1,-4),(2,-3)]:
        face.fill(x, y, 7, 7, INK)
    face.finish("Head", ORIGIN)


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
