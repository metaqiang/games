"""Build the little bronze navigation lamps that line the flooded courtyard.

blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_quay_lantern.py
Pass -- --preview /tmp/quay_lantern.png for a two-angle Cycles study.
The single mesh is one unit wide. COLOR_0 is linear, with red >= 0.9
reserved for luminous amber glass in the court material.
"""
import argparse
from math import cos, radians, sin
from pathlib import Path
import sys

import bpy
from mathutils import Vector

MODEL = Path(__file__).resolve().parents[1] / "game/assets/models/quay_lantern.glb"
EDITABLE = Path(__file__).resolve().parents[1] / "art/quay_lantern.blend"
DEEP = "1c293b"
BRONZE = "865336"
BRASS = "bd804c"
RIM = "e2ae65"
SLATE = "31485c"
LICHEN = "42686a"
JADE = "337573"
OXIDE = "25545a"
WICK = "fff3a4"
HONEY = "ffb43e"
TOPAZ = "ffdb67"


def linear(value):
    c = value / 255.0
    return c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def octagon(z, radius, clip):
    """A square with the corners dressed back by a single stone chamfer."""
    a, b = radius, radius - clip
    return [(x, y, z) for x, y in [(a, b), (b, a), (-b, a), (-a, b),
                                   (-a, -b), (-b, -a), (b, -a), (a, -b)]]


class Lantern:
    def __init__(self):
        self.vertices = []
        self.colors = []
        self.faces = []

    def face(self, corners, paint):
        start = len(self.vertices)
        self.vertices.extend(corners)
        color = tuple(map(linear, bytes.fromhex(paint))) + (1.0,)
        self.colors.extend([color] * len(corners))
        self.faces.append(tuple(range(start, start + len(corners))))

    def turn(self, courses):
        """Welded visual profile. Each step keeps a hard edge in the GLB."""
        ring = None
        for z, radius, cut, shade in courses:
            edge = octagon(z, radius, cut)
            if ring is None:
                self.face(edge[::-1], shade)
            else:
                for i in range(8):
                    j = (i + 1) % 8
                    color = shade[i % len(shade)] if isinstance(shade, tuple) else shade
                    self.face([ring[i], ring[j], edge[j], edge[i]], color)
            ring = edge
        self.face(ring, shade)

    def beam(self, x, y, z, w, d, h, body, top=BRASS, angle=0):
        rect = [(-w, -d), (w, -d), (w, d), (-w, d)]
        points = [(x + (u*cos(angle) - v*sin(angle)) / 2,
                   y + (v*cos(angle) + u*sin(angle)) / 2, rise)
                  for rise in (z, z + h) for u, v in rect]
        self.face(points[:4][::-1], body)
        for i in range(4):
            j = (i + 1) % 4
            self.face([points[i], points[j], points[j+4], points[i+4]], body)
        self.face(points[4:], top)

    def model(self):
        # Quarter-course granite foot, bronze lip, double-painted lantern
        # glazing, a vented salt-green cap and its raised amber skylight.
        self.turn([
            (0.000, .462, .108, DEEP), (.040, .500, .122, SLATE),
            (.117, .500, .122, OXIDE), (.156, .456, .109, LICHEN),
            (.156, .387, .096, SLATE), (.190, .387, .096, BRONZE),
            (.201, .424, .119, BRASS), (.241, .424, .119, RIM),
            (.258, .319, .092, BRONZE), (.296, .313, .095, HONEY),
            (.384, .313, .095, (HONEY, TOPAZ)),
            (.593, .313, .095, (TOPAZ, WICK)),
            (.716, .313, .095, (HONEY, TOPAZ)),
            (.735, .363, .108, DEEP), (.737, .465, .113, BRONZE),
            (.778, .465, .113, BRASS), (.792, .455, .117, RIM),
            (.808, .443, .120, OXIDE), (.808, .360, .092, JADE),
            (.852, .360, .092, OXIDE), (.872, .331, .094, LICHEN),
            (.872, .247, .073, JADE), (.939, .247, .073, OXIDE),
            (.955, .218, .064, LICHEN), (.955, .158, .053, DEEP),
            (.978, .158, .053, BRASS), (.995, .156, .053, RIM),
            (.995, .109, .028, BRASS), (1.083, .109, .028, TOPAZ),
            (1.111, .079, .028, WICK),
        ])
        for quarter in range(4):
            angle = radians(quarter * 90)
            x, y = cos(angle), sin(angle)
            # Thin ribs divide the big amber panes. Four pier caps echo
            # the upward curl at the corners of the big beacon roofs.
            self.beam(.329*x, .329*y, .234, .045, .031, .509, BRASS, angle=angle)
            self.beam(.322*x, .322*y, .427, .052, .45, .025, BRASS, RIM, angle)
            u, v = .28*(x - y), .28*(x + y)
            self.beam(u, v, .230, .096, .096, .539, DEEP)
            self.beam(u, v, .251, .114, .114, .088, BRONZE, BRASS)
            self.beam(u, v, .645, .123, .123, .097, BRONZE, RIM)
            u, v = .363*(x - y), .363*(x + y)
            self.beam(u, v, .767, .116, .117, .087, OXIDE, JADE)
            self.beam(u*1.105, v*1.105, .848, .071, .073, .054, BRASS, RIM)
        return self

    def finish(self):
        name = "QuayLantern"
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        attr = mesh.color_attributes.new(name="Enamel", type="FLOAT_COLOR", domain="POINT")
        for point, color in zip(attr.data, self.colors):
            point.color = color
        mat = bpy.data.materials.new("SaltBronze")
        mat.use_backface_culling = True
        shader = mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Roughness"].default_value = .54
        pigment = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        pigment.layer_name = "Enamel"
        mat.node_tree.links.new(pigment.outputs["Color"], shader.inputs["Base Color"])
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def archive(lamp):
    # Mirror the game's pane mask for the artist's Cycles study.
    material = lamp.data.materials[0]
    nodes, links = material.node_tree.nodes, material.node_tree.links
    pigment = next(node for node in nodes if node.type == "VERTEX_COLOR")
    pigment.location = (-610, 230)
    split = nodes.new("ShaderNodeSeparateColor")
    split.location = (-430, 20)
    mask = nodes.new("ShaderNodeMath")
    mask.location = (-230, 20)
    mask.operation = "GREATER_THAN"
    mask.inputs[1].default_value = 0.90
    shade = nodes.get("Principled BSDF")
    links.new(pigment.outputs["Color"], split.inputs[0])
    links.new(split.outputs[0], mask.inputs[0])
    links.new(mask.outputs[0], shade.inputs["Emission Strength"])
    links.new(pigment.outputs["Color"], shade.inputs["Emission Color"])
    EDITABLE.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(EDITABLE), compress=True)


def preview(lamp, path):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 20
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = "OPENIMAGEDENOISE"
    scene.cycles.denoising_use_gpu = False
    scene.render.resolution_x, scene.render.resolution_y = 800, 440
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (.32, .43, .54)
    camera_vector = Vector((.22, -.84, .51)).normalized()
    camera_frame = (-camera_vector).to_track_quat("-Z", "Y")
    horizontal = camera_frame @ Vector((1, 0, 0))
    lamp.location = horizontal * -.763
    second = lamp.copy()
    scene.collection.objects.link(second)
    second.location = horizontal * .763 + Vector((0, .065, .144))
    second.rotation_euler.x = radians(28)
    for pos, power, size in [((-2, -3, 4), 263, 3.2), ((3, 1, 2), 137, 2.5)]:
        bpy.ops.object.light_add(type="AREA", location=pos)
        source = bpy.context.object
        source.data.energy = power
        source.data.size = size
        source.rotation_euler = (-source.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add(location=Vector((0, 0, .53)) + camera_vector * 5)
    scene.camera = bpy.context.object
    scene.camera.rotation_euler = camera_frame.to_euler()
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = 3.38
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("Run in Blender background mode")
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lamp = Lantern().model().finish()
    bpy.ops.export_scene.gltf(filepath=str(MODEL), export_format="GLB", export_vertex_color="ACTIVE",
                              export_yup=True, export_animations=False, export_texcoords=False)
    archive(lamp)
    if args.preview:
        preview(lamp, args.preview.resolve())
