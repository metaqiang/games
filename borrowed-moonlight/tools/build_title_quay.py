"""Moonlit shore for the title diorama. Build the GLB and editable Blender source.

blender -b --factory-startup --python-exit-code 1 -P tools/build_title_quay.py -- --preview /tmp/shore.png

The fixed light on the pier is hand-coloured. Every block has separate
faces for the water bounce, blue moonlight, lantern spill and dark side.
Dimensions follow the game's perspective camera, with +Y into the scene.
"""

from math import pi, sin, cos, radians, exp
from pathlib import Path
from random import Random
import sys

import bpy

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
from build_quay_lantern import Lantern, linear

LAMP = 5.02, 9.32, 4.12
rand = Random(3024)
between = rand.uniform
choice = rand.choice


def shade(ink, gain=1.0, tint=(0, 0, 0)):
    return bytes(max(0, min(255, round(c * gain + t))) for c, t in zip(bytes.fromhex(ink), tint)).hex()


class Pier(Lantern):
    def box(self, x, y, z, w, d, h, base, top=None, left=None):
        """Bottom centre in Blender space. Faces are split to preserve a pixel edge."""
        corners = [
            (x + dx * w / 2, y + dy * d / 2, a) for a in (z, z + h) for dx, dy in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ]
        self.face(corners[:4][::-1], shade(base, 0.55))
        for i, c in enumerate((base, shade(base, 0.66), base, left or shade(base, 1.45))):
            j = (i + 1) % 4
            self.face([corners[i], corners[j], corners[j + 4], corners[i + 4]], c)
        self.face(corners[4:], top or shade(base, 1.67))

    def shaft(self, x, y, profile, sides=8):
        """Octagonal carved masonry, turned brass and glass."""
        prev = None
        for z, r, base in profile:
            ring = [
                (x + r * cos((i + 0.5) * 2 * pi / sides), y + r * sin((i + 0.5) * 2 * pi / sides), z)
                for i in range(sides)
            ]
            if prev is None:
                self.face(ring[::-1], base)
            else:
                for i in range(sides):
                    j = (i + 1) % sides
                    c = shade(base, (0.78, 0.81, 1.28, 1.63, 1.17, 0.78, 0.54, 0.63)[i % 8])
                    self.face([prev[i], prev[j], ring[j], ring[i]], c)
            prev = ring
        self.face(prev, base)

    def lamp(self):
        x, y, z = LAMP
        # Curled iron bracket with a polished upper edge.
        self.box(5.402, y, z + 0.186, 0.105, 0.111, 0.568, "241e31", "ad7c4f")
        for rise in (0.213, 0.696):
            self.box(5.339, y, z + rise, 0.024, 0.137, 0.06, "573429", "86603d", "986b45")
        self.box(x + 0.028, y, z + 0.41, 0.084, 0.043, 0.04, "302134", "edb877")
        self.box(5.37, y, z + 0.64, 0.765, 0.062, 0.066, "201c29", "c7945c", "b88455")
        self.box(5.37, y - 0.033, z + 0.685, 0.66, 0.014, 0.008, "9e7144")
        for i in range(24):
            a = 0.58 + i * 0.23
            r = 0.172 * (1 - i * 0.026)
            self.box(4.98 - r * sin(a), y, z + 0.536 + r * cos(a), 0.045, 0.043, 0.048, "272031", "634536", "ae895e")
        for i in range(13):
            a = pi * 0.5 * (i / 12)
            self.box(
                5.104 + 0.257 * sin(a),
                y,
                z + 0.195 + 0.432 * cos(a),
                0.065,
                0.046,
                0.058,
                "281f32",
                "967049",
                "63412b",
            )
        for i in range(3):
            self.box(
                x, y, z + 0.253 + 0.048 * i, 0.029 if i % 2 else 0.045, 0.031, 0.062, "49312a", "966735", "c29258"
            )
        self.shaft(
            x,
            y,
            [
                (z - 0.341, 0.014, "503422"),
                (z - 0.30, 0.046, "6e5028"),
                (z - 0.255, 0.048, "513427"),
                (z - 0.21, 0.143, "553222"),
                (z - 0.178, 0.165, "956022"),
                (z - 0.154, 0.167, "5f3922"),
                (z - 0.147, 0.151, "eb9a35"),
                (z - 0.11, 0.155, "efa133"),
                (z - 0.035, 0.155, "ffbb50"),
                (z + 0.057, 0.155, "ffcd64"),
                (z + 0.125, 0.158, "f6a535"),
                (z + 0.148, 0.178, "995e2c"),
                (z + 0.17, 0.202, "493026"),
                (z + 0.198, 0.202, "a8783c"),
                (z + 0.205, 0.164, "3a282b"),
                (z + 0.282, 0.081, "35252b"),
                (z + 0.299, 0.074, "8e542b"),
                (z + 0.337, 0.044, "39292c"),
                (z + 0.368, 0.015, "644733"),
            ],
        )
        for i in range(8):
            a = (i + 0.5) * pi / 4
            u, v = cos(a), sin(a)
            self.box(x + 0.16 * u, y + 0.16 * v, z - 0.179, 0.021, 0.021, 0.335, "6e3821", "eba957", "89431d")
            self.box(x + 0.189 * u, y + 0.189 * v, z + 0.184, 0.026, 0.026, 0.049, "70432e", "f9ce67")
        self.box(x, y, z - 0.075, 0.162, 0.299, 0.134, "ffed9a", "ffce62", "fffabb")
        self.box(x - 0.017, y - 0.153, z - 0.041, 0.046, 0.011, 0.096, "fffed5")
        self.box(x - 0.122, y - 0.121, z - 0.014, 0.042, 0.016, 0.091, "ffefa2")

    def pillar(self):
        # Stepped plinth. Broad left cheek covers the old painted pier.
        x, y = 6.14, 9.69
        for h in range(3):
            self.box(x, y, 1.35 + h * 0.18, 1.91 - h * 0.16, 1.53 - h * 0.15, 0.174, "0b142e", "374462", "152c4c")
        for i in range(10):
            z = 1.89 + i * 0.475
            hot = exp(-((z + 0.237 - 4.12) ** 2) / 0.34)
            stone = shade("121d39", between(0.9, 1.1), (18 * hot, 9 * hot, 2 * hot))
            face = shade("1d3455", between(0.91, 1.09), (100 * hot, 46 * hot, 4 * hot))
            start = len(self.vertices)
            self.box(x, y, z, 1.39, 1.15, 0.469, stone, "15274a", face)
            # Let the light pool cross the gaps between the blocks. The
            # prelit occlusion falls off both upwards and along the column.
            for k in range(start + 16, start + 20):
                _, depth, high = self.vertices[k]
                warm = exp(-((high - 4.12) ** 2 + (depth - y + 0.39) ** 2) * 1.86)
                cool = shade("162a48", 1.0 + 0.05 * sin(13 * z), (126 * warm, 57 * warm, 12 * warm))
                self.colors[k] = tuple(map(linear, bytes.fromhex(cool))) + (1.0,)
            # Cut sandstone, flecks of mica and the vertical moulding.
            for j in range(7):
                u, v = between(9.14, 10.08), between(z + 0.048, z + 0.407)
                self.box(
                    x - 0.698,
                    u,
                    v,
                    0.01,
                    between(0.045, 0.163),
                    between(0.02, 0.06),
                    stone,
                    left=shade(face, choice((0.77, 0.63, 0.79))),
                )
            self.box(5.43, 10.118, z, 0.068, 0.105, 0.469, stone, "213655", shade(face, 1.19))
            self.box(5.394, 10.101, z + 0.02, 0.007, 0.04, 0.429, stone, left=shade("2e4860", 1.55))
            self.box(5.532, 9.128, z, 0.204, 0.166, 0.47, shade(stone, 1.19), "212942", face)
            self.box(5.594, 9.038, z, 0.04, 0.031, 0.47, shade(stone, 1.52), "343952", face)
        for px, py in [(5.83, 9.09), (6.26, 9.106)]:
            self.shaft(
                px,
                py,
                [
                    (1.83, 0.209, "1a2641"),
                    (2.04, 0.203, "0c1428"),
                    (2.11, 0.243, "15294a"),
                    (2.15, 0.24, "273656"),
                    (2.2, 0.18, "2b3c54"),
                    (2.24, 0.157, "191f38"),
                    (3.6, 0.151, "101832"),
                    (4.87, 0.15, "192038"),
                    (5.56, 0.154, "131f3d"),
                    (5.61, 0.192, "1f3351"),
                    (5.72, 0.194, "1a243d"),
                    (5.76, 0.237, "304466"),
                ],
            )
        for z, s, h, c in [
            (2.06, 0.80, 0.039, "162646"),
            (2.1, 0.824, 0.07, "0c172f"),
            (2.17, 0.816, 0.039, "233952"),
            (2.21, 0.758, 0.058, "192c44"),
            (5.53, 0.77, 0.10, "1a3155"),
            (5.63, 0.826, 0.18, "111d39"),
            (5.81, 0.87, 0.066, "283d5c"),
            (5.88, 0.92, 0.049, "101b30"),
            (5.93, 0.90, 0.14, "14253e"),
        ]:
            self.box(x, y, z, 2 * s, 1.54 * s, h, c, "354567")
        # Right edge of a second cloister arch. Concentric, separated
        # voussoirs catch the moon differently from their recessed soffit.
        for j in range(11):
            lo, hi = j * 0.105, (j + 1) * 0.105 - 0.002
            for radius, width, depth, col in [
                (4.11, 0.45, 9.45, "0f1d39"),
                (4.07, 0.06, 9.27, "1a375c"),
                (4.32, 0.05, 9.32, "1b3050"),
            ]:
                pts = [
                    (1.18 + r * cos(a), d, 6.01 + r * sin(a))
                    for d in [depth, depth + 0.97]
                    for r, a in [(radius, lo), (radius + width, lo), (radius + width, hi), (radius, hi)]
                ]
                tint = shade(col, between(0.88, 1.13))
                self.face(pts[:4], tint)
                self.face(pts[4:][::-1], tint)
                for k in range(4):
                    end = (k + 1) % 4
                    self.face([pts[k], pts[k + 4], pts[end + 4], pts[end]], shade(tint, 1.43 if k == 3 else 0.74))
        # Behind the voussoirs the back wall turns into the night.
        for i in range(5):
            self.box(7.23, 10.362, 5.733 + 0.431 * i, 2.34, 0.617, 0.427, "0c1630", "203a56")
        self.lamp()

    def pavement(self):
        # Waterline corbels are set back from each projecting course.
        for j in range(3):
            ht = 0.39
            for i in range(5):
                x = 3.88 + i * 0.89 - 0.084 * j
                self.box(
                    x,
                    10.86,
                    -0.19 + ht * j,
                    0.88,
                    2.05 + 0.19 * j,
                    ht - 0.008,
                    shade("0b1833", 0.7 + 0.14 * j),
                    "101d3d",
                    "163252",
                )
                self.box(
                    x - 0.439, 9.83 - 0.095 * j, 0.12 + 0.366 * j, 0.073, 0.22, 0.12, "152849", "173353", "204366"
                )
            for k in range(9):
                side = shade("11233e", between(0.61, 1.13))
                self.box(
                    3.453 - 0.084 * j,
                    10.0 + k * 0.233,
                    -0.16 + ht * j,
                    0.126,
                    0.228,
                    between(0.11, 0.31),
                    side,
                    "1a3753",
                    shade(side, 1.53),
                )
            self.box(5.7, 10.8, 0.108 + ht * j, 4.72 + 0.16 * j, 2.21 + 0.19 * j, 0.078, "101e39", "1b3057", "1f4461")
        # Raised ashlar with a narrow silver salt line at the water-facing top edge.
        for j in range(5):
            y = 9.67 + 0.544 * j
            x = 2.932 + max(0, j - 1) * 0.077
            for i in range(7):
                w = between(0.684, 1.11)
                side = shade("112342", between(0.7, 1.16))
                light = exp(-((x + w * 0.5 - 3.44) ** 2 + (y - 11.32) ** 2) * 0.7)
                top = shade("263b58", between(0.88, 1.086), (32 * light, 37 * light, 27 * light))
                self.box(x + w * 0.5, y, 0.968, w - 0.009, 0.535, 0.382, side, top, "294567")
                if i == 0:
                    self.box(x + 0.035, y, 1.327, 0.067, 0.535, 0.025, "37577b", "92b7bd", "58798e")
                if not j:
                    self.box(x + w * 0.5, y - 0.26, 1.302, w - 0.008, 0.025, 0.043, shade(top, 1.03), shade(top, 1.32))
                    for k in range(8):
                        self.box(
                            x + between(0.057, w - 0.057),
                            y - 0.272,
                            between(1.001, 1.291),
                            between(0.02, 0.077),
                            0.015,
                            between(0.016, 0.065),
                            shade(side, between(0.73, 1.48)),
                        )
                for k in range(6):
                    self.box(
                        x + between(0.065, w - 0.065),
                        y + between(-0.226, 0.226),
                        1.35,
                        between(0.037, 0.117),
                        between(0.046, 0.075),
                        0.005,
                        "132947",
                        shade(top, between(0.7, 1.4)),
                    )
                x += w
        # Stairs lead out of frame. Shift each nosing outward with perspective.
        for j in range(6):
            x, y, z = 4.71 - 0.257 * j, 9.04 - j * 0.73, 1.26 - 0.132 * j
            for i in range(4):
                self.box(x + 0.38 + 0.76 * i, y, -0.07, 0.749, 0.731, z + 0.07, "07162c", "172a4a", "091734")
                self.box(x + 0.38 + 0.76 * i, y - 0.34, z - 0.188, 0.751, 0.087, 0.191, "0b1730", "334960", "172c48")
                for k in range(4):
                    self.box(
                        x + 0.09 + 0.76 * i + 0.173 * k,
                        y - 0.375,
                        z - 0.042,
                        0.171,
                        0.035,
                        0.029,
                        shade("263d56", between(0.67, 1.35)),
                    )
            for k in range(4):
                self.box(
                    x - 0.036,
                    y + k * 0.16 - 0.224,
                    z - 0.42,
                    0.087,
                    0.152,
                    between(0.18, 0.35),
                    "0a142b",
                    "192844",
                    choice(("0c1930", "0e2137", "112041")),
                )
        # Pixel-stepped contact penumbra beneath the cat.
        for j in range(-8, 9):
            w = 0.86 * (1 - (j / 8.6) ** 2) ** 0.5
            for f, col, z in [(1, "172640", 1.356), (0.8, "0d1a36", 1.358), (0.58, "09162b", 1.36)]:
                self.box(3.98 - 0.011 * j, 10.75 + j * 0.049, z, w * f * 1.87, 0.05, 0.001, col, col)

    def leaves(self, x, y, z, scale, light):
        f = scale
        for j in range(5):
            k = 1 - j / 5
            a = j * 2.4 + 3.1
            x1, y1 = x + 0.083 * f * k * cos(a), y + 0.097 * f * k * sin(a)
            tone = light * between(0.79, 1.19)
            tint = choice(("619c91", "51858e", "5d8f87", "427779", "748f72"))
            self.box(
                x1, y1, z + j * 0.011 * f, 0.081 * f, 0.071 * f, 0.069 * f, shade(tint, tone * 0.57), shade(tint, tone)
            )
            self.box(
                x1 + 0.036 * f * cos(a),
                y1 + 0.05 * f * sin(a),
                z + j * 0.011 * f + 0.062 * f,
                0.051 * f,
                0.038 * f,
                0.034 * f,
                shade(tint, 0.8 * tone),
                shade(tint, 1.32 * tone),
            )

    def ivy(self):
        for x, y, z, n in [
            (5.018, 9.488, 7.649, 13),
            (5.12, 9.064, 6.02, 10),
            (5.18, 9.184, 6, 6),
            (4.97, 9.30, 7.21, 12),
            (5.24, 9.31, 2.23, 9),
            (5.35, 9.14, 2.23, 4),
            (5.13, 9.18, 1.87, 4),
            (4.84, 9.40, 1.36, 10),
            (3.12, 9.39, 1.37, 6),
            (3.81, 9.4, 1.35, 3),
            (4.6, 9.06, 1.26, 7),
            (4.26, 8.22, 1.128, 8),
            (3.93, 7.81, 0.99, 8),
            (4.38, 9.39, 1.36, 5),
        ]:
            self.box(x + 0.102, y, z - 0.022, 0.218, 0.036, 0.04, "1b3545", "497567")
            for i in range(n):
                t = 1 - i / n
                self.box(x, y, z - 0.108, 0.021, 0.022, 0.121, "316060")
                self.leaves(x, y, z - 0.097, 0.51 * t + 0.42, between(0.4, 0.76) * (0.64 + 0.36 * t))
                z -= 0.097
                x += between(-0.029, 0.017)
        for x, y, z, num in [
            (4.9, 9.7, 1.355, 12),
            (5.54, 8.95, 1.26, 6),
            (4.52, 8.26, 1.128, 7),
            (4.31, 7.58, 0.996, 11),
            (5.13, 9.14, 1.71, 4),
            (4.2, 9.58, 1.355, 3),
            (3.48, 9.48, 1.355, 3),
            (3.27, 11.78, 1.355, 3),
        ]:
            for i in range(num):
                self.leaves(
                    x + between(-0.22, 0.22), y + between(-0.12, 0.12), z, between(0.45, 1.04), between(0.58, 1.08)
                )
        for x, y, z in [
            (4.75, 9.62, 1.36),
            (5.09, 9.68, 1.36),
            (4.36, 7.48, 0.997),
            (4.54, 7.41, 0.997),
            (4.54, 8.16, 1.13),
        ]:
            h = between(0.16, 0.31)
            self.box(x, y, z, 0.018, 0.02, h, "385e53")
            self.box(x, y, z + h, 0.06, 0.06, 0.061, "febd65", "fffab2")
            for k in range(5):
                a = 2 * pi * k / 5 + 0.45
                c = choice(("aed4cd", "b7d3da", "adc2d2", "ecd999"))
                self.box(x + cos(a) * 0.053, y + sin(a) * 0.054, z + h + 0.034, 0.048, 0.045, 0.041, shade(c, 0.72), c)
                self.box(x + cos(a) * 0.071, y + sin(a) * 0.073, z + h + 0.069, 0.034, 0.035, 0.03, c, "fffbd8")

    def build(self):
        self.pavement()
        self.pillar()
        self.ivy()
        asset = self.finish()
        asset.name = asset.data.name = "MoonQuay"
        asset.data.materials[0].name = "Siltstone"
        return asset


def archive(asset):
    # A view through the game's opening camera with only baked pigment.
    mat = asset.data.materials[0]
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    pigment = next(n for n in nodes if n.type == "VERTEX_COLOR")
    emit = nodes.new("ShaderNodeEmission")
    links.new(pigment.outputs["Color"], emit.inputs["Color"])
    links.new(emit.outputs[0], nodes.get("Material Output").inputs[0])
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    scene.cycles.max_bounces = 0
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.resolution_percentage = 100
    scene.render.filter_size = 0.05
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    bpy.ops.object.camera_add(location=(0, 0, 3.4), rotation=(pi / 2, 0, 0))
    scene.camera = bpy.context.object
    scene.camera.data.sensor_fit = "VERTICAL"
    scene.camera.data.angle = radians(42)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "art/title_quay.blend"), compress=True)
    if "--preview" in sys.argv:
        scene.render.filepath = str(Path(sys.argv[sys.argv.index("--preview") + 1]).resolve())
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("Run with blender -b")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    model = Pier().build()
    bpy.ops.export_scene.gltf(
        filepath=str(ROOT / "game/assets/models/title_quay.glb"),
        export_format="GLB",
        export_vertex_color="ACTIVE",
        export_yup=True,
        export_animations=False,
        export_texcoords=False,
    )
    archive(model)
