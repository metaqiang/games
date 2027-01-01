"""Build Closing Bell's 3D pixel-art / voxel assets in Blender 5.3.

Run from workspace root:
  blender -b --factory-startup --python-exit-code 1 -P closing-bell/art/build_voxel_assets.py
Optional preview renders:
  blender -b --factory-startup --python-exit-code 1 -P closing-bell/art/build_voxel_assets.py -- --preview /tmp/cb_voxel_preview
"""

import argparse
from math import cos, pi, radians, sin, tau
from pathlib import Path
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

parser = argparse.ArgumentParser()
parser.add_argument("--preview", default="")
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else [])

BASE = Path(__file__).resolve().parent
OUT_MODELS = BASE.parent / "game" / "models"
OUT_MODELS.mkdir(parents=True, exist_ok=True)

VOX = 0.125  # Shared 0.125m voxel grid (1m = 8 voxels)


def srgb_to_linear(hex_code: str):
    vals = [int(hex_code[i : i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in vals] + [1.0]


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0


def make_palette():
    """Signature Nocturne Oxblood, Obsidian & Nixie Amber palette."""
    specs = {
        # Raven & Velvet Midnight
        "obsidian": ("120e1c", 0.08, 0.55, None, 0.0),
        "plum_black": ("1c152b", 0.06, 0.58, None, 0.0),
        "feather_mid": ("27203d", 0.10, 0.50, None, 0.0),
        "feather_rim": ("443b63", 0.14, 0.44, None, 0.0),
        "beak_dark": ("1f1d2b", 0.16, 0.36, None, 0.0),
        "beak_hi": ("56516e", 0.18, 0.32, None, 0.0),
        # Suit & Accents
        "coat_dark": ("171321", 0.05, 0.65, None, 0.0),
        "coat_stripe": ("2d2640", 0.05, 0.60, None, 0.0),
        "ivory": ("f7e8c6", 0.02, 0.62, None, 0.0),
        "crimson": ("cf2b3a", 0.06, 0.42, None, 0.0),
        "crimson_dark": ("7d1824", 0.08, 0.48, None, 0.0),
        # Brass, Amber & Nixie Glow
        "brass_dark": ("7d4418", 0.65, 0.38, None, 0.0),
        "brass_mid": ("d4882a", 0.72, 0.28, None, 0.0),
        "brass_bright": ("ffcf5c", 0.75, 0.22, None, 0.0),
        "gold_gleam": ("fff0a8", 0.45, 0.18, "ffcf5c", 0.35),
        "amber_glow": ("ffb833", 0.05, 0.25, "ffaa22", 2.4),
        "eye_glow": ("ffbd2e", 0.02, 0.20, "ff9e14", 3.2),
        # Desk Wood & Leather
        "mahogany_dark": ("2b1014", 0.06, 0.55, None, 0.0),
        "mahogany_mid": ("4f1d1d", 0.08, 0.48, None, 0.0),
        "mahogany_hi": ("732c25", 0.08, 0.44, None, 0.0),
        "slate_felt": ("16242b", 0.02, 0.80, None, 0.0),
        "jade_lamp": ("1c7a62", 0.08, 0.28, "2be0a8", 1.35),
        "jade_lamp_rim": ("3bf0b8", 0.05, 0.22, "48ffca", 2.1),
        # Paper & Skyline
        "paper": ("eddab0", 0.02, 0.72, None, 0.0),
        "paper_shade": ("bfa578", 0.02, 0.76, None, 0.0),
        "tower_dark": ("161326", 0.05, 0.70, None, 0.0),
        "tower_mid": ("251f3b", 0.06, 0.66, None, 0.0),
        "window_lit": ("ffd466", 0.02, 0.20, "ffae2b", 2.8),
        "glass_dome": ("788fa3", 0.15, 0.16, "a8c9de", 0.28),
    }
    mats = {}
    for name, (hex_c, metal, rough, emit_hex, emit_str) in specs.items():
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        col = srgb_to_linear(hex_c)
        m.diffuse_color = col
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        if emit_hex and emit_str > 0.0:
            bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emit_hex)
            bsdf.inputs["Emission Strength"].default_value = emit_str
        mats[name] = m
    return mats


class VoxelGrid:
    """Collect integer voxel cells (x, y, z) in Y-up game space, build clean
    culled flat-shaded mesh with hidden interior faces removed."""

    def __init__(self, vox_size=VOX):
        self.vox = vox_size
        self.cells = {}  # (ix, iy, iz) -> mat_name

    def set(self, x: int, y: int, z: int, mat: str):
        self.cells[(int(x), int(y), int(z))] = mat

    def clear(self, x: int, y: int, z: int):
        self.cells.pop((int(x), int(y), int(z)), None)

    def box(self, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, mat: str):
        for x in range(int(x0), int(x1) + 1):
            for y in range(int(y0), int(y1) + 1):
                for z in range(int(z0), int(z1) + 1):
                    self.cells[(x, y, z)] = mat

    def ellipsoid(self, cx: float, cy: float, cz: float, rx: float, ry: float, rz: float, mat: str):
        x0, x1 = int(cx - rx - 1), int(cx + rx + 1)
        y0, y1 = int(cy - ry - 1), int(cy + ry + 1)
        z0, z1 = int(cz - rz - 1), int(cz + rz + 1)
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                for z in range(z0, z1 + 1):
                    dx = (x - cx) / max(rx, 0.01)
                    dy = (y - cy) / max(ry, 0.01)
                    dz = (z - cz) / max(rz, 0.01)
                    if dx * dx + dy * dy + dz * dz <= 1.0:
                        self.cells[(x, y, z)] = mat

    def cyl_y(self, cx: float, cz: float, y0: int, y1: int, r: float, mat: str, hollow=False):
        r0, r1 = int(-r - 1), int(r + 1)
        for y in range(int(y0), int(y1) + 1):
            for dx in range(r0, r1 + 1):
                for dz in range(r0, r1 + 1):
                    d2 = dx * dx + dz * dz
                    if d2 <= r * r + 0.15:
                        if hollow and d2 < (r - 1.15) ** 2:
                            continue
                        self.cells[(int(round(cx + dx)), y, int(round(cz + dz)))] = mat

    def build_object(self, name: str, mats: dict, pivot_vox=(0.0, 0.0, 0.0), parent=None):
        """Convert game Y-up voxels into Blender Z-up mesh (x, -z, y) so GLTF export_yup=True restores exact Y-up!"""
        px, py, pz = pivot_vox
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        used_mats = []
        mat_idx = {}

        def get_mat_index(mname):
            if mname not in mat_idx:
                mat_idx[mname] = len(used_mats)
                used_mats.append(mats[mname])
            return mat_idx[mname]

        # Faces in game Y-up space: (neighbor_offset, 4 corners in CCW order when viewed from outside)
        # Note: converting (gx, gy, gz) -> Blender (gx, -gz, gy) preserves handedness!
        face_defs = [
            ((1, 0, 0), [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)]),
            ((-1, 0, 0), [(0, 0, 1), (0, 1, 1), (0, 1, 0), (0, 0, 0)]),
            ((0, 1, 0), [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)]),
            ((0, -1, 0), [(0, 0, 1), (0, 0, 0), (1, 0, 0), (1, 0, 1)]),
            ((0, 0, 1), [(1, 0, 1), (1, 1, 1), (0, 1, 1), (0, 0, 1)]),
            ((0, 0, -1), [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)]),
        ]

        s = self.vox
        cells = self.cells
        for (x, y, z), mname in cells.items():
            mi = get_mat_index(mname)
            for (nx, ny, nz), corners in face_defs:
                if (x + nx, y + ny, z + nz) in cells:
                    continue
                verts = []
                for cx, cy, cz in corners:
                    gx = (x + cx - px) * s
                    gy = (y + cy - py) * s
                    gz = (z + cz - pz) * s
                    verts.append(bm.verts.new((gx, -gz, gy)))
                try:
                    f = bm.faces.new(verts)
                    f.material_index = mi
                    f.smooth = False
                except ValueError:
                    pass

        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()
        for m in used_mats:
            me.materials.append(m)
        me.update()

        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        if parent is not None:
            ob.parent = parent
        return ob


def empty_node(name: str, game_pos=(0.0, 0.0, 0.0), parent=None):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    gx, gy, gz = game_pos
    ob.location = (gx, -gz, gy)
    return ob


def export_glb(path: Path):
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        export_yup=True,
        export_animations=False,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
    )


def render_preview(out_path: Path, cam_loc, target, ortho_scale=None, res=(480, 270)):
    sc = bpy.context.scene
    world = bpy.data.worlds.new("PrevWorld")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.015, 0.01, 0.03, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6

    bpy.ops.object.camera_add()
    cam = bpy.context.object
    if ortho_scale:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho_scale
    else:
        cam.data.lens = 45
    cam.location = (cam_loc[0], -cam_loc[2], cam_loc[1])
    tgt = Vector((target[0], -target[2], target[1]))
    cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam

    def add_lamp(pos, energy, color_hex, size=2.0):
        bpy.ops.object.light_add(type="AREA")
        l = bpy.context.object
        l.location = (pos[0], -pos[2], pos[1])
        l.data.energy = energy
        l.data.size = size
        l.data.color = srgb_to_linear(color_hex)[:3]
        l.rotation_euler = (tgt - l.location).to_track_quat("-Z", "Y").to_euler()

    add_lamp((-3.5, 4.5, 3.5), 350, "ffcf80", 2.5)
    add_lamp((4.0, 3.0, -3.5), 420, "ffaa38", 2.0)
    add_lamp((2.5, 2.0, 4.0), 120, "5f8ad6", 3.0)

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 16
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = str(out_path)
    sc.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)


# ============================================================================
# 1. VOXEL RAVEN BROKER (High-Craft Articulated: Body, Head, Jaw, Hat, WingArm)
# ============================================================================
def build_voxel_raven():
    reset_scene()
    mats = make_palette()
    # Add two refined accent materials for razor-sharp Raven face & silhouette readability
    for name, hex_c, metal, rough, emit_hex, emit_str in [
        ("beak_ridge", "787499", 0.22, 0.28, None, 0.0),
        ("eye_core", "fff7cc", 0.0, 0.15, "ffdf70", 3.6),
        ("suit_lapel", "352e4f", 0.08, 0.45, None, 0.0),
    ]:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        col = srgb_to_linear(hex_c)
        m.diffuse_color = col
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        if emit_hex and emit_str > 0.0:
            bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emit_hex)
            bsdf.inputs["Emission Strength"].default_value = emit_str
        mats[name] = m

    v = 0.044  # Crisp high-craft 3D voxel density for ultra-clear beak, monocle & facial expression!

    root = empty_node("RavenRoot", (0, 0, 0))

    # --- TORSO (Tailored Pinstriped Tailcoat, Crisp Ivory Shirt, Scarlet Tie, Watch Chain) ---
    torso_pivot = empty_node("Torso", (0, 0, 0), root)
    g = VoxelGrid(v)
    # Clean tailored broad shoulders & V-taper torso
    for y in range(2, 29):
        t = (y - 2) / 26.0
        rx = 8.4 + 5.0 * sin(t * pi * 0.78)
        rz = 5.4 + 2.0 * sin(t * pi * 0.85)
        for x in range(-15, 16):
            for z in range(-9, 10):
                if (x / rx) ** 2 + (z / rz) ** 2 <= 1.0:
                    mat = "coat_stripe" if (x % 4 == 0 and y > 5 and z > 1) else "coat_dark"
                    g.set(x, y, z, mat)
    # Clean pointed coat swallow-tails in back
    for sx in (-1, 1):
        for y in range(-7, 5):
            w = max(1, (y + 8) // 2)
            for dx in range(w):
                g.set(sx * (3 + dx), y, -6, "obsidian")
                g.set(sx * (3 + dx), y, -5, "coat_dark")
    # Crisp bright ivory dress-shirt V-front & stiff Art-Deco wing collar
    for y in range(11, 29):
        half_w = max(1, int((y - 10) * 0.31))
        for x in range(-half_w, half_w + 1):
            g.set(x, y, 7, "ivory")
            if y >= 24:
                g.set(x, y, 8, "ivory")
    # Sharp sculpted satin lapels framing the ivory V
    for y in range(12, 29):
        edge = max(2, int((y - 10) * 0.31) + 1)
        g.box(-edge - 2, y, 7, -edge, y, 7, "suit_lapel")
        g.box(edge, y, 7, edge + 2, y, 7, "suit_lapel")
        if y == 21:
            g.box(-edge - 3, y, 7, -edge - 1, y + 1, 7, "suit_lapel")  # lapel notch
            g.box(edge + 1, y, 7, edge + 3, y + 1, 7, "suit_lapel")
    # Bold scarlet silk necktie + Windsor knot + gleaming brass tie bar
    g.box(-1, 23, 8, 1, 25, 8, "crimson")
    for y in range(11, 23):
        g.set(0, y, 8, "crimson")
        if y in (12, 13, 14, 15):
            g.set(-1, y, 8, "crimson")
            g.set(1, y, 8, "crimson")
        elif y == 11:
            g.set(0, y, 8, "crimson_dark")
    g.box(-1, 17, 9, 1, 17, 9, "brass_bright")  # gleaming tie clip
    # Crisp folded crimson pocket square & gold vest watch chain
    g.box(7, 21, 7, 9, 22, 7, "crimson")
    for wx, wy in [(-6, 10), (-5, 9), (-4, 8), (-3, 8), (-2, 7), (-1, 7), (0, 7), (1, 7), (2, 8), (3, 8), (4, 9), (5, 10)]:
        g.set(wx, wy, 7, "brass_bright" if wx % 2 == 0 else "brass_mid")
    g.box(-2, 5, 7, -1, 6, 7, "brass_bright")  # coat buttons
    g.box(1, 5, 7, 2, 6, 7, "brass_bright")
    # Clean feathered neck ruff
    g.ellipsoid(0, 29.2, 0, 6.0, 2.8, 5.2, "plum_black")
    for x in (-5, -3, -1, 1, 3, 5):
        g.box(x, 28, 5, x, 29, 5, "feather_mid")
    # Resting left sleeve on the right (+X)
    g.box(10, 8, -1, 15, 24, 5, "coat_dark")
    g.box(10, 5, 1, 14, 8, 6, "ivory")
    g.box(13, 6, 6, 14, 7, 6, "brass_bright")
    g.box(10, 3, 3, 14, 5, 9, "obsidian")
    g.build_object("TorsoMesh", mats, (0, 0, 0), torso_pivot)

    # --- HEAD (Pivoted at neck y=30: Clean, Razor-Sharp Iconic Raven Profile!) ---
    head_pivot = empty_node("Head", (0, 30 * v, 0), torso_pivot)
    gh = VoxelGrid(v)
    # Sleek, clean raven cranium (no noisy random speckles!)
    gh.ellipsoid(1.0, 6.8, 0.0, 7.2, 6.4, 5.8, "plum_black")
    gh.ellipsoid(3.4, 5.2, -0.4, 5.5, 4.8, 4.8, "obsidian")
    # Clean glossy crown & swept-back nape feather blades (+X)
    for hx, hy, length in [(6, 9, 4), (7, 7, 5), (7, 5, 5), (6, 3, 4), (5, 1, 3)]:
        for d in range(length):
            mat = "feather_rim" if d == length - 1 else ("feather_mid" if d == length - 2 else "plum_black")
            gh.box(hx + d, hy - (d // 2), -2, hx + d, hy - (d // 2) + 1, 2, mat)

    # RAZOR-SHARP SCULPTED HOOKED RAVEN UPPER BEAK pointing LEFT (-X)!
    # Smooth continuous taper from thick raven bridge down to wicked hooked tip.
    beak_profile = [
        (-5, 4, 10, 3), (-6, 4, 10, 3), (-7, 4, 10, 3), (-8, 4, 10, 2),
        (-9, 4, 9, 2), (-10, 4, 9, 2), (-11, 4, 9, 2), (-12, 4, 9, 2),
        (-13, 3, 8, 2), (-14, 3, 8, 2), (-15, 3, 8, 1), (-16, 3, 7, 1),
        (-17, 2, 7, 1), (-18, 2, 6, 1), (-19, 1, 5, 1), (-20, 0, 4, 1),
        (-21, -1, 3, 0), (-22, -2, 2, 0), (-23, -3, 0, 0),
    ]
    for bx, y0, y1, wz in beak_profile:
        for by in range(y0, y1 + 1):
            for bz in range(-wz, wz + 1):
                if by == y1:
                    mat = "beak_ridge"  # clean cool-silver top ridge for silhouette pop!
                elif by == y1 - 1 and bz == wz:
                    mat = "beak_hi"
                elif by == y0 and bz == wz and bx > -19:
                    mat = "ivory"  # razor-crisp cutting edge separating upper & lower beak!
                else:
                    mat = "beak_dark"
                gh.set(bx, by, bz, mat)
    # Recessed nostril oval on upper cheek of beak
    gh.box(-9, 7, 2, -7, 7, 3, "obsidian")

    # ULTRA-CLEAR EXPRESSIVE AMBER EYE + CLEAN SEPARATED GOLD MONOCLE!
    # Step 1: Deep clean 7x6 obsidian shadow socket on camera-facing cheek (+Z = 5..6)
    gh.box(-5, 4, 5, 2, 10, 6, "obsidian")
    # Step 2: Crisp glowing amber iris (centered at x=-2..-1, y=6..7) with dark border space all around!
    gh.box(-3, 6, 6, 0, 8, 6, "obsidian")
    gh.box(-2, 6, 6, -1, 8, 6, "eye_glow")      # glowing golden amber iris
    gh.set(-2, 8, 6, "eye_core")                 # bright specular highlight
    gh.set(-1, 7, 6, "obsidian")                 # sharp piercing raven pupil!
    # Step 3: Sculpted stern raven brow ridge just above the eye
    gh.box(-5, 10, 6, 2, 10, 7, "obsidian")
    gh.box(-4, 11, 6, 1, 11, 6, "feather_rim")
    # Step 4: Clean circular 1-voxel-thick GLEAMING GOLD MONOCLE RING on Z=7 (clearly outside eye!)
    monocle_pts = [
        (-4, 10), (-3, 11), (-2, 11), (-1, 11), (0, 11), (1, 10),
        (2, 9), (2, 8), (2, 7), (2, 6), (2, 5),
        (1, 4), (0, 3), (-1, 3), (-2, 3), (-3, 3), (-4, 4),
        (-5, 5), (-5, 6), (-5, 7), (-5, 8), (-5, 9),
    ]
    for mx, my in monocle_pts:
        mat = "gold_gleam" if (mx <= -3 and my >= 9) else ("brass_bright" if my >= 7 or mx <= -4 else "brass_mid")
        gh.set(mx, my, 7, mat)
    # Crisp hanging brass monocle chain curving down right cheek to collar
    for cx, cy, cz in [
        (3, 6, 7), (3, 5, 7), (4, 4, 7), (4, 3, 7), (4, 2, 7),
        (5, 1, 6), (5, 0, 6), (5, -1, 6), (5, -2, 5),
    ]:
        gh.set(cx, cy, cz, "brass_bright" if cy % 2 == 0 else "brass_dark")
    gh.build_object("HeadMesh", mats, (0, 0, 0), head_pivot)

    # --- LOWER JAW (Pivoted at beak base for dramatic caw / victory laugh) ---
    jaw_pivot = empty_node("Jaw", (-5 * v, 3 * v, 0), head_pivot)
    gj = VoxelGrid(v)
    for bx in range(-13, 1):
        w = 2 if bx > -6 else (1 if bx > -10 else 0)
        for bz in range(-w, w + 1):
            gj.set(bx, 0, bz, "obsidian")
            if bx > -10:
                gj.set(bx, 1, bz, "beak_dark")
    gj.box(-6, 1, 1, -3, 1, 1, "crimson")
    gj.build_object("JawMesh", mats, (0, 0, 0), jaw_pivot)

    # --- SLEEK SILK TOP HAT (Clean crisp cylinder + wide brim + bold scarlet band & buckle) ---
    hat_pivot = empty_node("Hat", (1.4 * v, 12.6 * v, 0), head_pivot)
    hat_pivot.rotation_euler = (radians(-4), radians(8), radians(-9))
    gt = VoxelGrid(v)
    # Wide sweeping crisp brim
    gt.cyl_y(0, 0, 0, 0, 10.4, "obsidian")
    gt.cyl_y(0, 0, 1, 1, 9.2, "plum_black")
    for a_deg in range(110, 250, 10):
        a = radians(a_deg)
        gt.set(round(10.0 * cos(a)), 1, round(10.0 * sin(a)), "feather_rim")
    # Crisp vibrant scarlet ribbon band + gleaming gold buckle
    gt.cyl_y(0, 0, 2, 6, 6.9, "crimson")
    gt.box(-3, 2, 7, 1, 6, 7, "brass_bright")
    gt.box(-2, 3, 7, 0, 5, 7, "crimson_dark")
    # Tall slightly flared silk crown with clean specular highlight band
    gt.cyl_y(0, 0, 7, 16, 6.8, "obsidian")
    gt.cyl_y(0, 0, 17, 20, 7.4, "plum_black")
    gt.cyl_y(0, 0, 20, 20, 7.1, "feather_mid")
    for hy in range(7, 20):
        gt.set(-6, hy, 3, "feather_rim")
        gt.set(-5, hy, 4, "feather_rim")
        gt.set(-4, hy, 5, "feather_mid")
    gt.build_object("HatMesh", mats, (0, 0, 0), hat_pivot)

    # --- STRIKING RIGHT WING-ARM (Clean continuous sleeve + ivory cuff + sculpted talon!) ---
    arm_pivot = empty_node("WingArm", (-11.0 * v, 22.5 * v, 2.0 * v), torso_pivot)
    ga = VoxelGrid(v)
    # Smooth, continuous solid sleeve curving cleanly forward-left toward the Brass Bell
    for step in range(23):
        u = step / 22.0
        ax = -step
        ay = int(round(-step * 0.48 + sin(u * pi) * 3.0))
        az = int(round(step * 0.62))
        rad = 3 if step < 14 else 2
        ga.box(ax - 1, ay - rad, az - rad, ax + 1, ay + rad, az + rad, "coat_dark")
        # Crisp subtle upper sleeve rim highlight
        ga.box(ax, ay + rad, az, ax, ay + rad, az + 1, "suit_lapel")
    # Crisp bright ivory cuff + gleaming gold cufflink
    ga.box(-25, -13, 12, -21, -8, 16, "ivory")
    ga.box(-24, -10, 17, -23, -9, 17, "brass_bright")
    # Sculpted black feathered raven talon poised right over the Brass Bell plunger!
    ga.box(-29, -12, 13, -25, -8, 18, "obsidian")
    ga.box(-28, -8, 14, -26, -8, 17, "feather_mid")
    # Long dramatic hooked striking index claw pointing down at the bell plunger!
    for fx, fy, fz in [
        (-30, -10, 17), (-31, -10, 18), (-32, -11, 18), (-33, -12, 18),
        (-33, -13, 18), (-33, -14, 18), (-33, -15, 18),
    ]:
        ga.box(fx, fy, fz, fx, fy + 1, fz, "obsidian")
    ga.set(-33, -16, 18, "ivory")  # razor-sharp claw tip
    # Gold signet ring with crimson ruby!
    ga.box(-29, -8, 17, -28, -7, 18, "brass_bright")
    ga.set(-29, -7, 18, "crimson")
    # Secondary curled talons
    ga.box(-30, -13, 14, -28, -11, 16, "plum_black")
    ga.box(-28, -13, 14, -26, -11, 15, "plum_black")
    ga.build_object("WingArmMesh", mats, (0, 0, 0), arm_pivot)

    export_glb(OUT_MODELS / "voxel_raven.glb")
    if args.preview:
        render_preview(Path(args.preview) / "voxel_raven.png", (-1.4, 2.15, 4.8), (-0.45, 1.42, 0.1), ortho_scale=3.7, res=(720, 405))


# ============================================================================
# 2. VOXEL BRASS SERVICE BELL (Articulated: Base, Dome, Plunger)
# ============================================================================
def build_voxel_bell():
    reset_scene()
    mats = make_palette()
    v = 0.06  # Crisp chunky voxel bell (~1.0m wide)

    root = empty_node("BellRoot", (0, 0, 0))

    # Weighted obsidian plinth with gleaming brass rim bands
    base_node = empty_node("Base", (0, 0, 0), root)
    gb = VoxelGrid(v)
    gb.cyl_y(0, 0, 0, 1, 9.2, "obsidian")
    gb.cyl_y(0, 0, 2, 2, 8.6, "brass_mid")
    gb.cyl_y(0, 0, 3, 4, 8.0, "plum_black")
    gb.cyl_y(0, 0, 5, 5, 7.2, "brass_bright")
    gb.build_object("BaseMesh", mats, (0, 0, 0), base_node)

    # Resonator brass dome (pivoted at base top so it can rock/wobble!)
    dome_node = empty_node("Dome", (0, 6 * v, 0), root)
    gd = VoxelGrid(v)
    radii = [
        (0, 7.5, "brass_dark"),
        (1, 7.6, "brass_mid"),
        (2, 7.2, "obsidian"),      # iconic enamel waist
        (3, 6.9, "brass_mid"),
        (4, 6.4, "brass_mid"),
        (5, 5.7, "brass_bright"),
        (6, 4.8, "brass_bright"),
        (7, 3.7, "brass_bright"),
        (8, 2.5, "gold_gleam"),
        (9, 1.7, "obsidian"),      # top collar
    ]
    for ry, rad, mname in radii:
        gd.cyl_y(0, 0, ry, ry, rad, mname)
    # Golden chased chevron teeth around enamel waist
    for i in range(16):
        a = i * tau / 16
        gd.set(round(7.2 * cos(a)), 2, round(7.2 * sin(a)), "brass_bright")
    # Crisp pixel specular highlight crescent on front-left of dome
    for hx, hy, hz in [
        (-4, 5, 4), (-3, 5, 5), (-4, 6, 3), (-3, 6, 4), (-2, 7, 3), (-3, 7, 2), (-2, 8, 2)
    ]:
        gd.set(hx, hy, hz, "gold_gleam")
    gd.build_object("DomeMesh", mats, (0, 0, 0), dome_node)

    # Independent spring-loaded brass plunger!
    plunger_node = empty_node("Plunger", (0, 16 * v, 0), root)
    gp = VoxelGrid(v)
    gp.cyl_y(0, 0, -2, 1, 1.1, "brass_dark")  # stem
    gp.cyl_y(0, 0, 2, 2, 2.6, "brass_bright")  # button lip
    gp.cyl_y(0, 0, 3, 3, 2.2, "obsidian")      # lacquer thumb pad
    gp.set(0, 3, 0, "gold_gleam")              # starburst center
    gp.set(1, 3, 0, "brass_bright")
    gp.set(-1, 3, 0, "brass_bright")
    gp.set(0, 3, 1, "brass_bright")
    gp.set(0, 3, -1, "brass_bright")
    gp.build_object("PlungerMesh", mats, (0, 0, 0), plunger_node)

    export_glb(OUT_MODELS / "voxel_bell.glb")
    if args.preview:
        render_preview(Path(args.preview) / "voxel_bell.png", (-1.8, 1.6, 2.4), (0, 0.55, 0), ortho_scale=1.9)


# ============================================================================
# 3. VOXEL EXCHANGE PROPS & ARCHITECTURE (Modular Named Objects)
# ============================================================================
def build_voxel_props():
    reset_scene()
    mats = make_palette()
    v = 0.08

    # 1) Banker's Lamp (iconic 1920s glowing green/jade shade on brass neck)
    gl = VoxelGrid(v)
    gl.cyl_y(0, 0, 0, 1, 4.0, "brass_dark")
    gl.cyl_y(0, 0, 2, 2, 3.2, "brass_mid")
    gl.box(-1, 3, -1, 0, 11, 0, "brass_mid")
    gl.box(-1, 11, 0, 0, 12, 3, "brass_bright")  # gooseneck
    # Iconic emerald-jade pixel banker shade (hollow bottom glowing!)
    gl.box(-5, 10, 2, 5, 13, 7, "jade_lamp")
    gl.box(-4, 13, 3, 4, 14, 6, "jade_lamp_rim")
    gl.box(-5, 10, 2, -5, 13, 7, "brass_bright")  # brass end caps
    gl.box(5, 10, 2, 5, 13, 7, "brass_bright")
    gl.box(-3, 9, 3, 3, 10, 6, "amber_glow")  # warm tungsten bulb inside
    lamp = gl.build_object("BankerLamp", mats, (0, 0, 0))
    lamp.location = (0, 0, 0)

    # 2) Glass-Dome Stock Ticker Machine with curling paper tape!
    gt = VoxelGrid(v)
    gt.cyl_y(0, 0, 0, 1, 5.2, "obsidian")
    gt.cyl_y(0, 0, 2, 2, 4.6, "brass_mid")
    gt.cyl_y(0, 0, 3, 4, 4.0, "brass_dark")
    # Brass ticker mechanism gears inside
    gt.box(-2, 5, -1, 2, 7, 1, "brass_bright")
    gt.set(0, 8, 0, "gold_gleam")
    # Chunky faceted glass dome shell
    gt.cyl_y(0, 0, 5, 9, 3.6, "glass_dome", hollow=True)
    gt.cyl_y(0, 0, 10, 10, 2.7, "glass_dome")
    gt.cyl_y(0, 0, 11, 11, 1.5, "brass_bright")
    # Unspooling voxel ticker tape strip!
    for i in range(18):
        tx = -4 - i
        ty = int(2 + max(0, 2 - i * 0.25) + sin(i * 0.65) * 1.1)
        tz = int(2 + cos(i * 0.45) * 2.2)
        gt.box(tx, ty, tz - 1, tx, ty, tz + 1, "paper" if i % 3 else "paper_shade")
        if i % 2 == 0:
            gt.set(tx, ty + 1, tz, "obsidian")  # punched tick marks
    ticker = gt.build_object("TickerMachine", mats, (0, 0, 0))
    ticker.location = (2.5, 0, 0)

    # 3) Coin Stack (5 stacked minted brass coins)
    gc = VoxelGrid(0.05)
    for k in range(5):
        ox = [0, 0, 1, 0, -1][k]
        oz = [0, 1, 0, -1, 0][k]
        gc.cyl_y(ox, oz, k * 2, k * 2, 3.6, "brass_dark")
        gc.cyl_y(ox, oz, k * 2 + 1, k * 2 + 1, 3.4, "brass_bright" if k == 4 else "brass_mid")
    gc.set(-1, 9, 0, "gold_gleam")
    gc.set(0, 9, 0, "gold_gleam")
    coin_stack = gc.build_object("CoinStack5", mats, (0, 0, 0))
    coin_stack.location = (5.0, 0, 0)

    # 4) Single Gold Coin (for coin bursts & scattered tokens)
    gs = VoxelGrid(0.05)
    gs.cyl_y(0, 0, 0, 0, 3.5, "brass_mid")
    gs.cyl_y(0, 0, 1, 1, 3.5, "brass_bright")
    gs.set(0, 1, 0, "gold_gleam")
    coin_one = gs.build_object("CoinSingle", mats, (0, 0, 0))
    coin_one.location = (6.0, 0, 0)

    # 5) Black-Lacquer & Gold Fountain Pen
    gp = VoxelGrid(0.045)
    for i in range(28):
        rad = 1 if i < 24 else 0
        m = "obsidian"
        if i in (6, 7, 16, 23):
            m = "brass_bright"
        elif i >= 24:
            m = "gold_gleam"
        gp.box(-rad, 0, i, rad, 2 if rad else 1, i, m)
    gp.set(0, 2, 26, "brass_dark")
    pen = gp.build_object("FountainPen", mats, (0, 0, 14))
    pen.location = (7.2, 0, 0)

    # 6) Oxblood Leather Account Ledger Book
    gb = VoxelGrid(0.08)
    gb.box(-7, 0, -10, 7, 0, 10, "crimson_dark")
    gb.box(-6, 1, -9, 6, 3, 9, "paper")
    gb.box(-7, 1, -10, -6, 3, 10, "crimson_dark")  # spine
    gb.box(-7, 4, -10, 7, 4, 10, "crimson_dark")
    # Gilt corner trim + spine bands
    for sz in (-10, 10):
        gb.box(-7, 4, sz, 7, 4, sz, "brass_mid")
    for bz in (-7, -2, 3, 8):
        gb.box(-7, 1, bz, -7, 4, bz, "brass_bright")
    gb.box(-2, 4, -2, 2, 4, 2, "brass_bright")  # center emblem
    ledger = gb.build_object("LedgerBook", mats, (0, 0, 0))
    ledger.location = (9.5, 0, 0)

    # 7) Art-Deco Voxel Manhattan Skyscraper Tower (Tall spire + glowing amber windows!)
    gsky = VoxelGrid(0.18)
    gsky.box(-4, 0, -4, 4, 16, 4, "tower_dark")
    gsky.box(-3, 17, -3, 3, 24, 3, "tower_mid")
    gsky.box(-2, 25, -2, 2, 29, 2, "tower_mid")
    gsky.box(-1, 30, -1, 1, 32, 1, "brass_mid")
    gsky.box(0, 33, 0, 0, 37, 0, "gold_gleam")  # Art-Deco beacon spire!
    # Glowing pixel window grid on front (+Z) and side (-X)
    for wy in range(3, 15, 2):
        for wx in (-3, -1, 1, 3):
            if (wx * 7 + wy * 13) % 5 != 0:
                gsky.set(wx, wy, 4, "window_lit")
                gsky.set(-4, wy, wx, "window_lit")
    for wy in range(18, 24, 2):
        for wx in (-2, 0, 2):
            gsky.set(wx, wy, 3, "window_lit")
    for wy in range(26, 29, 2):
        gsky.set(0, wy, 2, "window_lit")
    tower = gsky.build_object("SkylineTowerTall", mats, (0, 0, 0))
    tower.location = (13.0, 0, 0)

    # 8) Art-Deco Voxel Medium Tower (Stepped Crown)
    gsky2 = VoxelGrid(0.18)
    gsky2.box(-4, 0, -3, 4, 14, 3, "tower_dark")
    gsky2.box(-3, 15, -2, 3, 19, 2, "tower_mid")
    gsky2.box(-2, 20, -2, 2, 20, 2, "brass_dark")
    for wy in range(2, 13, 2):
        for wx in (-3, -1, 1, 3):
            if (wx * 5 + wy * 11) % 3 != 0:
                gsky2.set(wx, wy, 3, "window_lit")
    for wy in range(16, 19, 2):
        for wx in (-2, 0, 2):
            gsky2.set(wx, wy, 2, "window_lit")
    tower2 = gsky2.build_object("SkylineTowerMed", mats, (0, 0, 0))
    tower2.location = (17.0, 0, 0)

    # 9) Art-Deco Wall Sconce Lantern (for Reward Auction Vault)
    gwal = VoxelGrid(0.08)
    gwal.box(-2, 0, -1, 2, 1, 1, "brass_dark")
    gwal.box(-1, 2, -1, 1, 5, 1, "brass_mid")
    gwal.box(-2, 6, -2, 2, 10, 2, "amber_glow")
    gwal.box(-2, 6, -2, -2, 10, 2, "brass_dark")
    gwal.box(2, 6, -2, 2, 10, 2, "brass_dark")
    gwal.box(-3, 11, -3, 3, 11, 3, "brass_bright")
    lantern = gwal.build_object("WallLantern", mats, (0, 0, 0))
    lantern.location = (20.5, 0, 0)

    # 10) Brass Ruler
    gr = VoxelGrid(0.05)
    gr.box(-18, 0, -2, 18, 1, 2, "brass_mid")
    for rx in range(-16, 17, 2):
        gr.set(rx, 1, -2, "obsidian")
        if rx % 4 == 0:
            gr.set(rx, 1, -1, "obsidian")
    ruler = gr.build_object("BrassRuler", mats, (0, 0, 0))
    ruler.location = (23.0, 0, 0)

    export_glb(OUT_MODELS / "voxel_props.glb")
    if args.preview:
        render_preview(Path(args.preview) / "voxel_props.png", (3.0, 4.5, 11.0), (4.5, 1.0, 0), ortho_scale=11.0)


if __name__ == "__main__":
    if args.preview:
        Path(args.preview).mkdir(parents=True, exist_ok=True)
    build_voxel_raven()
    build_voxel_bell()
    build_voxel_props()
    print("OK: exported voxel_raven.glb, voxel_bell.glb, voxel_props.glb")
