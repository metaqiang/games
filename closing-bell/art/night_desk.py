"""Build Closing Bell's private desk with Blender 5.3, including all materials.
blender -b --factory-startup --python-exit-code 1 -P closing-bell/art/night_desk.py
Add -- --proof /tmp/desk.png for a fast proof without saving the source asset.
"""

import argparse
from math import cos, sin, pi, tau, radians
from pathlib import Path
from random import Random
import sys
import bpy
from mathutils import Vector

parser = argparse.ArgumentParser()
parser.add_argument("--proof")
parser.add_argument("--samples", type=int)
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else [])
base = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
s = bpy.context.scene
rng = Random(9375)
unit = 0.01
angle = radians(54)
v, h = cos(angle), sin(angle)


def group(name):
    global current
    current = bpy.data.collections.new(name)
    s.collection.children.link(current)


def obj(name, data):
    ob = bpy.data.objects.new(name, data)
    current.objects.link(ob)
    return ob


def rgb(hexcode):
    return tuple((int(hexcode[i : i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4))


def paint(name, hexcode, metal, roughness, kind=None):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb(hexcode), 1)
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = m.diffuse_color
    p.inputs["Roughness"].default_value = roughness
    p.inputs["Metallic"].default_value = metal

    def node(t, x, y, **kwargs):
        n = nt.nodes.new("ShaderNode" + t)
        n.location = x, y
        for k, value in kwargs.items():
            if isinstance(value, bpy.types.NodeSocket):
                nt.links.new(value, n.inputs[k])
            else:
                n.inputs[k].default_value = value
        return n

    if not kind:
        return m
    uv = node("TexCoord", -1400, 250).outputs["Object"]
    if kind == "wood":
        uv = node("Mapping", -1190, 320, Vector=uv, Scale=(0.66, 9.1, 2)).outputs[0]
    grain = node(
        "TexNoise",
        -920,
        380,
        Vector=uv,
        Scale={"wood": 1.4, "hide": 1.65, "brass": 32}[kind],
        Detail=5.5,
        Roughness=0.68,
        Distortion=0.45 if kind == "wood" else 0.06,
    ).outputs[0]
    ramp = node("ValToRGB", -590, 350, Fac=grain)
    dark, light = {
        "wood": ("160b0d", "663224"),
        "hide": ("061c22", "184149"),
        "brass": ("ac6c25", "ffcd62"),
    }[kind]
    for e, x, c in zip(ramp.color_ramp.elements, (0.24, 0.76), (dark, light)):
        e.position = x
        e.color = (*rgb(c), 1)
    nt.links.new(ramp.outputs[0], p.inputs["Base Color"])
    micro = node(
        "TexNoise",
        -890,
        -125,
        Vector=uv,
        Scale={"wood": 6, "hide": 70, "brass": 130}[kind],
        Detail=2.7,
        Roughness=0.64,
    ).outputs[0]
    if kind == "hide":
        cells = node("TexVoronoi", -875, -510, Vector=uv, Scale=39)
        cells.feature = "DISTANCE_TO_EDGE"
        micro = node("MixRGB", -590, -165, Fac=0.45, Color1=micro, Color2=cells.outputs[0]).outputs[0]
        p.inputs["Specular IOR Level"].default_value = 0.22
    height = node(
        "Bump",
        -280,
        -140,
        Height=micro,
        Strength={"wood": 0.45, "hide": 0.62, "brass": 0.17}[kind],
        Distance={"wood": 0.003, "hide": 0.0035, "brass": 0.0004}[kind],
    )
    nt.links.new(height.outputs[0], p.inputs["Normal"])
    r = node("MapRange", -295, 120, Value=micro)
    r.inputs["To Min"].default_value = roughness - (0.058 if kind == "brass" else 0.13)
    r.inputs["To Max"].default_value = roughness + (0.06 if kind == "brass" else 0.12)
    nt.links.new(r.outputs[0], p.inputs["Roughness"])
    return m


leather = paint("Spruce • embossed morocco", "13363a", 0, 0.65, "hide")
wood = paint("Burl walnut • oxblood shellac", "633727", 0.09, 0.39, "wood")
brass = paint("Spun brass • brushed", "b87632", 0.91, 0.19, "brass")
gold = paint("Gilded fillet", "ffcd70", 0.88, 0.21)
black = paint("Black ebonite", "13141a", 0.19, 0.25)
lacquer = paint("Midnight enamel", "0b2022", 0.32, 0.27)
patina = paint("Antique bronze", "734127", 0.69, 0.35)
ink = paint("Blind tooling", "071313", 0, 0.64)
gilt = paint("Worn gold leaf", "966b36", 0.64, 0.55)
thread = paint("Silk thread", "625038", 0.24, 0.56)


# Screen positions are measured on the table surface; objects stand in real depth.
def at(x, y, z):
    return Vector((x - 720, (405 - y) / v, z)) * unit


def mesh(name, verts, faces, mat, smooth=False, bevel=0):
    m = bpy.data.meshes.new(name)
    m.from_pydata(verts, [], faces)
    m.update()
    m.materials.append(mat)
    a = obj(name, m)
    if smooth:
        for f in m.polygons:
            f.use_smooth = True
    if bevel:
        b = a.modifiers.new("Eased edges", "BEVEL")
        b.width = bevel * unit
        b.segments = 4
        a.modifiers.new("Face normals", "WEIGHTED_NORMAL")
    return a


def lines(name, paths, mat, width):
    cv = bpy.data.curves.new(name, "CURVE")
    cv.dimensions = "3D"
    cv.bevel_depth = width * unit * 0.5
    cv.bevel_resolution = 2
    cv.materials.append(mat)
    for path in paths:
        strip = cv.splines.new("POLY")
        strip.points.add(len(path) - 1)
        for point, pos in zip(strip.points, path):
            point.co = (*pos, 1)
    return obj(name, cv)


def lathe(name, c, profile, mat, steps=160):
    verts = []
    faces = []
    for i, (r, z) in enumerate(profile):
        j = i * steps
        for a in range(steps):
            angle = a * tau / steps
            verts.append(c + unit * Vector((max(0.001, r) * cos(angle), max(0.001, r) * sin(angle), z)))
            if i > 0:
                k = j + a
                l = j + (a + 1) % steps
                faces.append((k - steps, l - steps, l, k))
    return mesh(name, verts, faces, mat, True)


def bead(name, c, r, z, rad, mat, n=160):
    points = [(r + rad * cos(tau * a / 12), z + rad * sin(tau * a / 12)) for a in range(13)]
    return lathe(name, c, points, mat, n)


def slab(name, x0, y0, x1, y1, bottom, top, corner, mat, bevel):
    xy = [
        (x0 + corner, y0),
        (x0, y0 + corner),
        (x0, y1 - corner),
        (x0 + corner, y1),
        (x1 - corner, y1),
        (x1, y1 - corner),
        (x1, y0 + corner),
        (x1 - corner, y0),
    ]
    pts = [at(x, y, z) for z in (bottom, top) for x, y in xy]
    faces = [tuple(reversed(range(8))), tuple(range(8, 16))]
    faces.extend((i, (i + 1) % 8, 8 + (i + 1) % 8, 8 + i) for i in range(8))
    return mesh(name, pts, faces, mat, False, bevel)


group("01   |   Cabinetry")
slab("Walnut writing surface", -400, -380, 1800, 1340, -46, -7, 10, wood, 4)
for x in [12, 15, 1019, 1023, 1392, 1396]:
    lines("Brass string inlay", [[at(x, y, -7) for y in [-160, 990]]], gilt, 1 if x % 2 else 2)
slab("Leather binding", 23, 8, 1012, 804, -7, -2, 19, black, 3)
slab("Pad • skived edge", 27, 10, 1008, 801, -4, 0, 17, leather, 2.8)
group("02   |   Tooling")


def surround(inset, mat, thickness):
    x0, x1, y0, y1 = 27 + inset, 1008 - inset, 10 + inset * 0.59, 801 - inset * 0.59
    p = 16 - inset * 0.36
    coords = [
        (x0 + p, y0),
        (x0, y0 + p),
        (x0, y1 - p),
        (x0 + p, y1),
        (x1 - p, y1),
        (x1, y1 - p),
        (x1, y0 + p),
        (x1 - p, y0),
        (x0 + p, y0),
    ]
    lines("Tooled rule", [[at(x, y, 0) for x, y in coords]], mat, thickness)


surround(6, ink, 2.6)
surround(15, ink, 4)
surround(15, gilt, 2.1)
surround(21, gilt, 0.88)
stitches = []
for x in (36, 999):
    stitches += [[at(x, y, 0), at(x, y + 2.7, 0)] for y in range(30, 780, 5)]
for y in (15, 796):
    stitches += [[at(x, y, 0), at(x + 4, y, 0)] for x in range(56, 974, 8)]
lines("Saddle stitch", stitches, thread, 1.1)
for x, dx in [(42, 1), (993, -1)]:
    for y, dy in [(19, 1), (792, -1)]:

        def motif(a, b):
            return at(x + dx * a, y + dy * b * 0.84, 0.15)

        for coords in [
            [(60, 0), (27, 0), (27, 9), (9, 9), (9, 28), (0, 28), (0, 60)],
            [(72, 4), (41, 4), (26, 18), (18, 18), (18, 26), (6, 38), (6, 76)],
            [(19, 9), (9, 19), (19, 29), (29, 19), (19, 9)],
        ]:
            lines("Corner key", [[motif(a, b) for a, b in coords]], gilt, 1.35)
        for j in range(4):
            lines("Gilt comb", [[motif(8, 42 + 6 * j), motif(13, 38 + 6 * j)]], gilt, 1)
group("03   |   Service bell")
c = at(1180, 174, -7)
lathe(
    "Weighted ebonite foot",
    c,
    [
        (0, 0),
        (99, 0),
        (104, 0.8),
        (107, 3),
        (108, 6),
        (108, 9),
        (107, 10),
        (104, 11),
        (104, 14),
        (102, 16),
        (96, 17),
        (93, 20),
        (86, 21),
        (85, 24),
        (0, 24),
    ],
    black,
)
for r, z, d, mat in [
    (106, 4, 1, gold),
    (105, 11, 1.4, brass),
    (101, 16, 0.8, gold),
    (94, 19, 1.2, brass),
    (77, 24, 1, gold),
]:
    bead("Brass molding", c, r, z, d, mat)
lathe(
    "Lower lip", c, [(0, 25), (86, 25), (90, 27), (91, 29), (91, 32), (89, 33), (76, 34), (0, 34)], patina
)
# The bowl follows a flattened ellipsoid, with a rolled rim and narrow crown.
profile = [(0, 30), (87, 30), (90, 31), (91, 32), (91, 34), (90, 35), (88, 36), (86, 37)]
profile += [(86 * cos(0.5 * pi * i / 55), 37 + 79 * sin(0.5 * pi * i / 55)) for i in range(56)]
lathe("Resonator", c, profile, brass, 224)
for r, z, d, mat in [
    (91, 33, 1.4, gold),
    (86, 38, 0.66, gold),
    (85.4, 47.8, 0.9, patina),
    (84.95, 50, 0.48, gold),
    (84.4, 52.3, 0.45, patina),
    (33, 110.5, 0.68, gold),
]:
    bead("Burnished line", c, r, z, d, mat)
lathe("Black enamel waist", c, [(86.1, 38), (86, 41), (85.8, 45), (85.4, 47)], lacquer)
marks = []
for i in range(96):
    a = i * tau / 96
    marks.append(
        [
            c + Vector((r * cos(a + rot), r * sin(a + rot), z)) * unit
            for r, z, rot in [(86.2, 39.3, -0.02), (86.2, 45.6, 0), (86.2, 39.3, 0.02)]
        ]
    )
lines("Chased chevrons", marks, gold, 1.25)
lathe(
    "Collar",
    c,
    [
        (0, 112),
        (25, 112),
        (25, 114),
        (24, 115),
        (20, 116),
        (17, 117),
        (16, 119),
        (16, 120),
        (13, 123),
        (0, 124),
    ],
    black,
)
for r, z in [(24, 114), (16, 120), (12, 123)]:
    bead("Collar ring", c, r, z, 1, gold)
lathe(
    "Plunger",
    c,
    [
        (0, 120),
        (9, 120),
        (9, 136),
        (12, 139),
        (21, 139),
        (24, 141),
        (25, 142),
        (25, 146),
        (24, 148),
        (20, 149),
        (0, 149),
    ],
    brass,
)
bead("Button rim", c, 24, 146, 1.2, gold)
lathe("Thumb pad", c, [(0, 147), (20, 148.5), (20, 149.5), (18, 150.6), (0, 151.3)], lacquer)
bead("Button inlay", c, 15, 151, 0.6, gold)

for rot in [0, pi / 4]:
    for j in range(4):
        a = j * 0.5 * pi + rot

        def point(length, side=0):
            return c + unit * Vector(
                (length * cos(a) - side * sin(a), length * sin(a) + side * cos(a), 151.5)
            )

        mesh(
            "Starburst",
            [point(0), point(4, -2), point(12 if rot == 0 else 9), point(4, 2)],
            [(0, 1, 2, 3)],
            gold,
        )

group("04   |   Tokens")


def coin(x, y, z, rot):
    o = at(x, y, z)
    lathe("Minted token", o, [(0, 0), (25, 0), (26, 0.5), (26, 4), (25, 5), (0, 5)], brass, 80)
    bead("Coin rim", o, 24, 4.9, 0.78, gold, 80)
    bead("Coin die", o, 18.7, 5, 0.47, patina, 80)

    def face(radius, phi, height):
        return o + Vector((radius * cos(phi + rot), radius * sin(phi + rot), height)) * unit

    edge = []
    rays = []
    for j in range(54):
        a = tau * j / 54
        edge.append([face(26, a, 1), face(26, a, 3.7)])
        rays.append([face(20, a, 5), face(22, a, 5)])
    lines("Reeded edge", edge, patina, 1)
    lines("Mint marks", rays, gold, 1)
    # Raised eight-point star.
    shape = [face(16 if j % 4 == 0 else (10 if j % 2 == 0 else 5.8), j * pi / 8, 5.2) for j in range(16)]
    shape.append(face(0, 0, 8.1))
    mesh("Compass rose", shape, [(i, (i + 1) % 16, 16) for i in range(16)], gold)


for x, y, n in [
    (1325, 197, 5),
    (1361, 215, 2),
    (1334, 229, 1),
    (1329, 129, 1),
    (-38, 379, 3),
    (-105, 402, 1),
    (-81, 350, 9),
    (-31, 418, 1),
    (69, 846, 1),
    (21, 872, 6),
    (1607, 71, 2),
    (1568, 113, 1),
]:
    for j in range(n):
        coin(x + rng.uniform(-2, 2), y + rng.uniform(-2, 2), -7 + 5.7 * j, rng.uniform(0, pi))

group("05   |   Black lacquer fountain pen")
# A single slanted shaft; tip grazes the vellum beneath the account book.
o = at(1392, 692, 10)
stem = Vector((0.17, 1, 0)).normalized()
side = Vector((stem.y, -stem.x, 0))
up = Vector((0, 0, 1))


def pen(x, y, z):
    return o + (x * side + y * stem + z * up) * unit


def turned(name, profile, mat):
    ob = lathe(name, Vector((0, 0, 0)), profile, mat, 80)
    ob.location = o
    ob.rotation_euler = stem.to_track_quat("Z", "Y").to_euler()
    return ob


turned(
    "Blind cap",
    [
        (0, 0),
        (13, 0),
        (14, 2),
        (14, 5),
        (11, 16),
        (11, 60),
        (15, 78),
        (16, 86),
        (16, 401),
        (17, 403),
        (18, 405),
        (18, 608),
        (15, 621),
        (10, 624),
        (0, 624),
    ],
    black,
)
for z, rr, w, alloy in [
    (0, 14, 2, gold),
    (66, 13, 2, brass),
    (81, 16, 4, brass),
    (90, 16, 2, gold),
    (395, 16, 1, gold),
    (405, 18, 10, brass),
    (422, 18, 2, gold),
    (439, 18, 0.9, gold),
    (602, 18, 3, brass),
    (614, 17, 2, gold),
]:
    turned("Collar", [(rr - 3, z - 1), (rr + 1, z), (rr + 1, z + w), (rr - 3, z + w + 1)], alloy)
for z in range(105, 386, 22):
    lines(
        "Chased grip",
        [
            [
                pen(15 * sin(t), z + 3 * cos(t * 4), 15.9 * cos(t))
                for t in [j * pi / 24 for j in range(-12, 13)]
            ]
        ],
        brass,
        0.52,
    )
lines("Pocket clip", [[pen(-3, 608, 12), pen(-3, 594, 22), pen(-3, 490, 23), pen(-3, 483, 18)]], gold, 6)
nib = [
    pen(x, y, z)
    for x, y, z in [
        (-11, 0, 5),
        (-13, -22, 4),
        (0, -67, -4),
        (13, -22, 4),
        (11, 0, 5),
        (0, 0, 13),
        (0, -28, 10),
    ]
]
mesh("Split nib", nib, [(0, 1, 6, 5), (1, 2, 6), (2, 3, 6), (4, 5, 6, 3)], gold)
lines("Vent", [[pen(0, -28, 10), pen(0, -67, -4)]], ink, 1.25)
lines("Inlaid nib", [[pen(-7, -15, 8), pen(0, -27, 10.5), pen(7, -15, 8)]], patina, 1.35)

group("06   |   Ledger and ribbon")
paper = paint("Manila", "b48b59", 0.09, 0.63)
seal = paint("Sangria book cloth", "471217", 0.05, 0.53)


def ledger(x, y, angle):
    o = at(x, y, -7)

    def corner(u, v, z):
        return o + Vector((cos(angle) * u - sin(angle) * v, cos(angle) * v + sin(angle) * u, z)) * unit

    for z, k, mat in [(0, 0, seal), (4, 7, paper), (39, 0, seal)]:
        xy = [(k, k), (448 - k, k), (448 - k, 785 - k), (k, 785 - k)]
        points = [corner(a, b, z + dz) for dz in [0, 35 if k else 4] for a, b in xy]
        mesh(
            "Signed journal",
            points,
            [(3, 2, 1, 0), (4, 5, 6, 7)] + [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)],
            mat,
            False,
            1.8,
        )
    for j in [12, 18, 41]:
        p = [(j, j), (448 - j, j), (448 - j, 785 - j), (j, 785 - j), (j, j)]
        lines("Folio rule", [[corner(a, b, 43.2) for a, b in p]], gilt, 1.45 if j != 18 else 0.7)
    lines("Hinge", [[corner(31, 0, 43), corner(31, 785, 43)]], black, 4)
    for i in range(5):
        y = 44 + i * 173
        lines("Spine bands", [[corner(0, y, 43), corner(29, y, 43)]], brass, 5)
    for i in [29, 52, 75]:
        pts = [corner(224 + i * cos(j / 64 * tau), 521 + i * sin(j / 64 * tau), 43) for j in range(65)]
        lines("Embossed seal", [pts], gilt, 1.9)


ledger(1613, 841, radians(5))
ledger(-545, 915, radians(-10))


# A ticker strip arches off the table and rolls back into shadow.
def tape(t, cross):
    x = -135 + 88 * sin(6 * t + 1.25) + 42 * sin(16 * t + 0.8)
    z = 6 + 55 * (1 + cos(15 * t - 1.5)) * 0.5 + 8 * sin(22 * t)
    tw = 0.61 * sin(t * 21)
    return at(x, 284 - t * 460, z) + unit * Vector((cross * cos(tw), 0, cross * sin(tw)))


n = 170
ribbon = [tape(i / n, side) for i in range(n + 1) for side in [-31, 31]]
mesh("Ticker paper", ribbon, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n)], paper, True)
lines("Roll feed", [[tape(i / n, x) for i in range(n + 1)] for x in [-25, 25]], patina, 1)
for lane in [-14, 1, 15]:
    marks = []
    for i in range(108):
        if i % 6 == 0:
            continue
        t = i / 108
        marks.append([tape(t, lane + w) + up * 0.004 for w in (-4, rng.uniform(1, 5))])
    lines("Tape print", marks, ink, 2)

group("07   |   The issue room")


# A telescoping brass rule and clipped sheaf, away from the active play area.
def rule(ox, oy, theta):
    def q(x, y, z):
        return at(ox, oy, -7) + unit * Vector(
            (x * cos(theta) - y * sin(theta), x * sin(theta) + y * cos(theta), z)
        )

    box = [q(x, y, z) for z in (0, 6) for x, y in [(0, 0), (560, 0), (560, 57), (0, 57)]]
    mesh(
        "Brass ruler",
        box,
        [(3, 2, 1, 0), (4, 5, 6, 7)] + [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)],
        brass,
        False,
        1,
    )
    cuts = []
    for i in range(131):
        x = 20 + 4 * i
        l = 18 if i % 10 == 0 else 12 if i % 5 == 0 else 6
        for y, d in [(1, 1), (56, -1)]:
            cuts.append([q(x, y, 6), q(x, y + l * d, 6)])
    lines("Ruler divisions", cuts, ink, 0.95)
    for x in (10, 550):
        pos = q(x, 28, 6)
        lathe("Punch", pos, [(0, 0), (6, 0), (6, 1), (0, 1)], black, 24)
        bead("Rim", pos, 6, 1, 0.75, gold, 24)


rule(260, -20, 0.115)
# The enamel dome and foot of an old tape machine at the far upper right.
c = at(1100, -100, -7)
lathe(
    "Ticker wheel",
    c,
    [
        (0, 0),
        (148, 0),
        (152, 4),
        (152, 12),
        (149, 14),
        (142, 17),
        (139, 26),
        (131, 30),
        (124, 32),
        (119, 46),
        (0, 47),
    ],
    black,
)
for r, z, d in [
    (151, 6, 1.5),
    (148, 14, 2.6),
    (140, 18, 1.25),
    (133, 29, 2),
    (128, 32, 1.75),
    (120, 45, 3.5),
]:
    bead("Turned rim", c, r, z, d, brass)
lathe(
    "Ticker dome",
    c,
    [(118 * cos(0.5 * pi * i / 64), 47 + 147 * sin(0.5 * pi * i / 64)) for i in range(65)],
    lacquer,
)
bead("Dome rim", c, 117, 57, 1, gold)


# Paired engraved statement slips aligned under an offset binder.
def stock(x0, y0, swing, z0):
    def q(x, y, z):
        return at(x0, y0, z0) + unit * Vector(
            (x * cos(swing) - y * sin(swing), x * sin(swing) + y * cos(swing), z)
        )

    box = [q(x, y, z) for z in (0, 1) for x, y in [(0, 0), (356, 0), (356, 420), (0, 420)]]
    mesh(
        "Statement stock",
        box,
        [(3, 2, 1, 0), (4, 5, 6, 7)] + [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)],
        paper,
    )
    for i in [11, 16, 23]:
        pts = [q(x, y, 1.1) for x, y in [(i, i), (356 - i, i), (356 - i, 420 - i), (i, 420 - i), (i, i)]]
        lines("Letterpress", [pts], patina, 1.4 if i != 16 else 3)
    paths = [[q(34, y, 1.3), q(322, y, 1.3)] for y in range(40, 325, 23)]
    paths += [[q(x, 40, 1.3), q(x, 316, 1.3)] for x in (34, 93, 201, 276, 322)]
    lines("Accounting grid", paths, patina, 1.25)
    for r in [25, 28, 37]:
        pts = [q(74 + r * cos(a * tau / 120), 354 + r * sin(a * tau / 120), 1.1) for a in range(121)]
        lines("Pressed seal", [pts], patina, 1.5)
    lines("Leader rules", [[q(124, y, 1.2), q(314, y, 1.2)] for y in (342, 348, 374)], seal, 1.7)


stock(792, 1111, 0.112, -7)
stock(841, 1115, 0.185, -5.8)
stock(836, 1118, 0.215, -4.6)
group("08   |   Photographic setup")
s.world = bpy.data.worlds.new("Midnight")
s.world.color = (0.195, 0.23, 0.285)
cam = obj("Orthographic • shipping frame", bpy.data.cameras.new("Axonometric"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 19.2
cam.location = (0, -24 * h, 24 * v)
cam.rotation_euler = (angle, 0, 0)
s.camera = cam


def light(name, xyz, target, w, xy, col):
    l = obj(name, bpy.data.lights.new(name, "AREA"))
    l.data.shape = "RECTANGLE"
    l.data.size, l.data.size_y = xy
    l.data.energy = w
    l.data.color = rgb(col)
    l.location = xyz
    l.rotation_euler = (Vector(target) - l.location).to_track_quat("-Z", "Y").to_euler()


light("Ivory desk lamp", (-5, 6.7, 5.3), (-2, 0, 0), 365, (5, 3), "ffe6b5")
light("Raking rim", (7, 5.5, 2.7), (4.6, 4, 0), 72, (2, 0.38), "ffbb62")
light("Vault softbox", (2, 3, 4.0), (4.6, 4, 0), 142, (1.4, 2.7), "ffedc9")
light("Window reflection", (9, -1, 4), (4.6, 4, 1), 275, (1.5, 5.3), "b4d8ff")
light("Blue bounce", (-3, -4, 6), (0, 0, 0), 320, (5, 3), "abdcff")
# A glazed window with mullions behind the viewer, visible only in reflections.
pane = paint("Streetlights • window", "abdcff", 0, 0.5)
shader = pane.node_tree.nodes["Principled BSDF"]
shader.inputs["Emission Color"].default_value = (*rgb("ffebbd"), 1)
shader.inputs["Emission Strength"].default_value = 2.2
for i in range(5):
    for j in range(2):
        x, z = 2.6 + i * 0.72, 2 + j * 1.34
        panel = mesh(
            "Window reflection",
            [(x, -6, z), (x + 0.51, -6, z), (x + 0.51, -6, z + 1.1), (x, -6, z + 1.1)],
            [(0, 1, 2, 3)],
            pane,
        )
        panel.visible_camera = False
        panel.visible_diffuse = False
        panel.visible_shadow = False
s.render.engine = "CYCLES"
s.cycles.samples = args.samples or (4 if args.proof else 16)
s.cycles.use_denoising = True
s.cycles.max_bounces = 5
s.cycles.diffuse_bounces = 2
s.cycles.glossy_bounces = 4
s.render.resolution_x = 3072
s.render.resolution_y = 1728
s.render.resolution_percentage = 50 if args.proof else 100
s.render.image_settings.file_format = "PNG"
s.render.image_settings.color_mode = "RGB"
s.render.filepath = args.proof or "//../game/night_desk.png"
s.view_settings.view_transform = "AgX"
s.view_settings.look = "AgX - Medium High Contrast"
s.view_settings.exposure = -0.25
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        space = area.spaces.active
        space.region_3d.view_perspective = "CAMERA"
        space.region_3d.view_camera_zoom = 0
        space.overlay.show_overlays = False
        space.shading.color_type = "MATERIAL"
if not args.proof:
    bpy.ops.wm.save_as_mainfile(
        filepath=str(base / "night_desk.blend"), compress=True, relative_remap=False
    )
bpy.ops.render.render(write_still=True)
