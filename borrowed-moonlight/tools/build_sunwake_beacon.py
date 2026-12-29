"""Build the miniature beacon for the Sunwake archipelago map in Blender 5.3.

blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_sunwake_beacon.py

The lantern's front faces Blender -Y and Godot +Z. Each painted facet stays
flat when the map zooms from the 18-pixel silhouette to the local landing.
"""
from math import cos, pi, sin
from pathlib import Path

import bpy


MODEL = Path(__file__).resolve().parents[1] / "game/assets/models/sunwake_beacon.glb"
NAVY = "1e2b46"
SLATE = "41607a"
SHADOW = "293952"
GOLD = "f7b655"
BRASS = "c77738"
CHALK = "fff2ce"
STONE = "e2d5bd"
VERMILION = "f56242"
TILE = "c53739"


def pigment(value, exposure):
    """The glTF vertex colour field stores linear components."""
    def channel(byte):
        c = min(1.0, byte * exposure / 255)
        return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4
    return (*[channel(b) for b in bytes.fromhex(value)], 1.0)


class Beacon:
    def __init__(self):
        self.vertices = []
        self.colours = []
        self.faces = []

    def face(self, points, tone, exposure=1.0):
        start = len(self.vertices)
        self.vertices.extend(points)
        self.faces.append(tuple(range(start, len(self.vertices))))
        self.colours.extend([pigment(tone, exposure)] * len(points))

    def course(self, bottom, top, width, tone, *, taper=1.0, lid=None,
               centre=(0, 0), sides=8, depth=None, glow=False):
        """Stack regular courses by their apothem, with the first pane facing south."""
        def corners(z, factor):
            ring = []
            for i in range(sides):
                a = (i - .5) * 2 * pi / sides
                r = factor / cos(pi / sides)
                ring.append((centre[0] + width * sin(a) * r,
                             centre[1] - (depth or width) * cos(a) * r, z))
            return ring

        low = corners(bottom, 1.0)
        high = corners(top, taper)
        for i in range(sides):
            j = (i + 1) % sides
            angle = i * 2 * pi / sides
            light = .78 + .22 * cos(angle + 1.0)
            self.face([low[i], low[j], high[j], high[i]], tone, 1.0 if glow else light)
        self.face(high, lid or tone)
        self.face(low[::-1], tone, .51)

    def brick(self, x, front, bottom, width, depth, height, tone, glow=False):
        self.course(bottom, bottom + height, width * .5, tone, sides=4, depth=depth * .5,
                    centre=(x, -front), glow=glow)

    def plinth(self):
        self.course(0, .62, 6.72, SHADOW, lid=SLATE)
        self.course(.62, 1.12, 6.35, SLATE, lid=STONE)
        self.course(1.12, 1.42, 5.84, STONE, lid=CHALK)
        self.course(1.42, 1.93, 4.61, SLATE, lid=NAVY)
        # Three receding pale steps lead into the recessed blue door.
        for i in range(3):
            self.brick(0, 6.98 - .84 * i, .02, 3.62 - .22 * i, 1.22, .64 * (i + 1), STONE)
        for side in (-1, 1):
            self.brick(side * 2.08, 4.75, 1.42, .73, .72, 1.22, NAVY)
            self.brick(side * 2.08, 4.75, 2.64, .91, .9, .29, GOLD)
            self.brick(side * 2.08, 4.75, 2.93, .65, .65, .62, "fff09a", True)

    def tower(self):
        for bottom, top, width, tone in [
            (1.93, 3.95, 4.14, CHALK),
            (3.95, 5.97, 3.92, VERMILION),
            (5.97, 8.02, 3.70, CHALK),
            (8.02, 10.0, 3.48, VERMILION),
        ]:
            self.course(bottom, top, width, tone, taper=.965)
        self.course(9.65, 10.28, 3.33, NAVY, taper=1.27)
        self.course(10.28, 10.61, 4.72, SHADOW, lid=GOLD)
        self.course(10.61, 10.84, 4.57, GOLD, lid=SLATE)
        self.course(10.84, 11.18, 3.31, NAVY, lid=BRASS)
        # A stepped arch, brass knob and inset sea-blue porthole.
        for x, front, z, w, h, tone in [
            (0, 4.04, 1.94, 2.67, 2.55, SHADOW), (0, 4.04, 4.49, 1.94, .49, SHADOW),
            (0, 4.32, 1.94, 1.96, 2.33, "2d5c72"), (0, 4.32, 4.27, 1.35, .37, "2d5c72"),
            (.49, 4.51, 2.93, .28, .34, GOLD),
            (0, 3.72, 6.22, 1.52, 1.59, NAVY), (0, 3.88, 6.53, .97, 1.02, "65a6b3"),
        ]:
            self.brick(x, front, z, w, .31, h, tone)
        for i in range(12):
            angle = 2 * pi * (i + .5) / 12
            self.brick(4.43 * sin(angle), 4.43 * cos(angle), 10.81, .27, .27, 1.14, SHADOW)
        # An open rail leaves the glowing window visible from above.
        for i in range(12):
            a = 2 * pi * (i + .5) / 12
            b = 2 * pi * (i + 1.5) / 12
            def point(phi, r, z):
                return (r * sin(phi), -r * cos(phi), z)
            self.face([point(a, 4.60, 11.8), point(b, 4.60, 11.8),
                       point(b, 4.60, 12.03), point(a, 4.60, 12.03)], NAVY)
            self.face([point(a, 4.60, 12.03), point(b, 4.60, 12.03),
                       point(b, 4.30, 12.03), point(a, 4.30, 12.03)], GOLD)

    def lantern(self):
        self.course(11.18, 14.67, 2.86, "ffb840", glow=True)
        self.brick(0, 2.89, 11.37, 2.18, .14, 3.18, "ffeb71", True)
        self.brick(0, 3.03, 11.83, 1.16, .15, 2.13, "ffffdd", True)
        for i in range(8):
            a = (i + .5) * pi / 4
            self.brick(3.15 * sin(a), 3.15 * cos(a), 11.1, .36, .36, 3.7, NAVY)
        self.course(14.49, 14.86, 3.73, NAVY, lid=GOLD)
        # Overhanging red tiles, a bronze socket and a final point of light.
        for i, width in enumerate((3.86, 3.27, 2.63, 1.97, 1.27)):
            z = 14.86 + i * .52
            self.course(z, z + .52, width, TILE, taper=.94, lid=VERMILION)
        self.course(17.46, 18.02, .72, BRASS)
        self.course(18.02, 18.74, .47, GOLD, taper=.73, lid=CHALK)

    def finish(self):
        mesh = bpy.data.meshes.new("SunwakeBeacon")
        mesh.from_pydata(self.vertices, [], self.faces)
        if mesh.validate():
            raise RuntimeError("Invalid beacon geometry")
        paint = mesh.color_attributes.new(name="Paint", type="FLOAT_COLOR", domain="POINT")
        for target, source in zip(paint.data, self.colours):
            target.color = source
        material = bpy.data.materials.new("SunwakeEnamel")
        attr = material.node_tree.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Paint"
        shader = material.node_tree.nodes.get("Principled BSDF")
        material.node_tree.links.new(attr.outputs["Color"], shader.inputs["Base Color"])
        mesh.materials.append(material)
        obj = bpy.data.objects.new("SunwakeBeacon", mesh)
        bpy.context.scene.collection.objects.link(obj)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("Use Blender background mode")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    model = Beacon()
    model.plinth()
    model.tower()
    model.lantern()
    model.finish()
    source = MODEL.parents[3] / 'art/sunwake_beacon.blend'
    source.parent.mkdir(exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)
    bpy.ops.export_scene.gltf(filepath=str(MODEL), export_format="GLB", export_vertex_color="ACTIVE",
                              export_yup=True, export_animations=False, export_texcoords=False)
