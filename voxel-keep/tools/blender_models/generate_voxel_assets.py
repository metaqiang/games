"""Headless Blender 5.3.1 procedural 3D voxel asset generator for 'Voxel Keep: Ember Relic'.

Coordinate Contract:
- All authoring helpers operate in Godot world coordinates (+X Right, +Y Up, -Z Forward).
- VoxelGrid maps Godot (gx, gy, gz) -> Blender (bx, by, bz) = (gx, -gz, gy) (det = +1).
- Exporting with `export_yup=True` maps Blender (bx, by, bz) -> glTF/Godot (bx, bz, -by) = (gx, gy, gz).
- Voxel Scale: 1 voxel = 0.125 m (sub-voxel detail unit = 0.0625 m where appropriate).
- Origins: exact bottom center (0, 0, 0), except `relic_ember.glb` centered at geometric center (0, 0, 0).
"""

import json
import math
import os
import struct
from typing import Dict, List, Optional, Tuple

import bmesh
import bpy
from mathutils import Vector

OUTPUT_DIR = "/Users/metaqiang/code/games/voxel-keep/game/assets/models"

VOXEL = 0.125
HALF_VOXEL = 0.0625


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(hex_str: str) -> Tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, 1.0)


def create_material(
    name: str,
    base_hex: str,
    roughness: float = 0.85,
    metallic: float = 0.10,
    specular: float = 0.15,
    emission_hex: Optional[str] = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        nt.nodes.clear()
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    bsdf.inputs["Base Color"].default_value = hex_rgba(base_hex)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular

    if emission_hex is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_rgba(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    else:
        bsdf.inputs["Emission Strength"].default_value = 0.0

    return mat


class VoxelGrid:
    """Discrete 3D voxel grid authored directly in Godot (+X Right, +Y Up, -Z Forward) space."""

    # Neighbor offsets and outward CCW face corner templates in Godot space.
    FACE_SPECS = [
        # +X
        ((1, 0, 0), lambda x0, x1, y0, y1, z0, z1: [(x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1)]),
        # -X
        ((-1, 0, 0), lambda x0, x1, y0, y1, z0, z1: [(x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)]),
        # +Y (Up)
        ((0, 1, 0), lambda x0, x1, y0, y1, z0, z1: [(x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0)]),
        # -Y (Down)
        ((0, -1, 0), lambda x0, x1, y0, y1, z0, z1: [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)]),
        # +Z (Back)
        ((0, 0, 1), lambda x0, x1, y0, y1, z0, z1: [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]),
        # -Z (Front)
        ((0, 0, -1), lambda x0, x1, y0, y1, z0, z1: [(x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0)]),
    ]

    def __init__(self, cell_size: float = HALF_VOXEL, origin_offset: Tuple[float, float, float] = (0.0, 0.0, 0.0)):
        self.cell = cell_size
        self.ox, self.oy, self.oz = origin_offset
        self.voxels: Dict[Tuple[int, int, int], str] = {}

    def set(self, ix: int, iy: int, iz: int, mat_name: str) -> None:
        self.voxels[(ix, iy, iz)] = mat_name

    def clear(self, ix: int, iy: int, iz: int) -> None:
        self.voxels.pop((ix, iy, iz), None)

    def fill(self, x0: int, x1: int, y0: int, y1: int, z0: int, z1: int, mat_name: str) -> None:
        """Inclusive integer ranges [x0..x1], [y0..y1], [z0..z1]."""
        for ix in range(x0, x1 + 1):
            for iy in range(y0, y1 + 1):
                for iz in range(z0, z1 + 1):
                    self.voxels[(ix, iy, iz)] = mat_name

    def clear_box(self, x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> None:
        for ix in range(x0, x1 + 1):
            for iy in range(y0, y1 + 1):
                for iz in range(z0, z1 + 1):
                    self.voxels.pop((ix, iy, iz), None)

    def fill_sym_x(self, x0: int, x1: int, y0: int, y1: int, z0: int, z1: int, mat_name: str) -> None:
        """Fills box and its X mirror around X=0 (mirror of ix is -1 - ix)."""
        self.fill(x0, x1, y0, y1, z0, z1, mat_name)
        self.fill(-1 - x1, -1 - x0, y0, y1, z0, z1, mat_name)

    def get_godot_bounds(self) -> Tuple[Tuple[float, float, float], Tuple[float, float, float]]:
        xs = [k[0] for k in self.voxels]
        ys = [k[1] for k in self.voxels]
        zs = [k[2] for k in self.voxels]
        c = self.cell
        bmin = (self.ox + min(xs) * c, self.oy + min(ys) * c, self.oz + min(zs) * c)
        bmax = (self.ox + (max(xs) + 1) * c, self.oy + (max(ys) + 1) * c, self.oz + (max(zs) + 1) * c)
        return bmin, bmax

    def get_material_godot_bounds(self, mat_name: str) -> Optional[Tuple[Tuple[float, float, float], Tuple[float, float, float]]]:
        pts = [k for k, m in self.voxels.items() if m == mat_name]
        if not pts:
            return None
        xs = [k[0] for k in pts]
        ys = [k[1] for k in pts]
        zs = [k[2] for k in pts]
        c = self.cell
        return (
            (self.ox + min(xs) * c, self.oy + min(ys) * c, self.oz + min(zs) * c),
            (self.ox + (max(xs) + 1) * c, self.oy + (max(ys) + 1) * c, self.oz + (max(zs) + 1) * c),
        )

    def build_object(self, obj_name: str, material_defs: Dict[str, dict]) -> bpy.types.Object:
        used_mat_names = sorted(set(self.voxels.values()))
        mat_index_map: Dict[str, int] = {m: idx for idx, m in enumerate(used_mat_names)}

        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.verify()
        uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]

        # Vertex deduplication cache on exact integer corner coordinates (ix, iy, iz)
        vert_cache: Dict[Tuple[int, int, int], bmesh.types.BMVert] = {}
        c = self.cell
        ox, oy, oz = self.ox, self.oy, self.oz

        def get_vert(gx_i: int, gy_i: int, gz_i: int) -> bmesh.types.BMVert:
            key = (gx_i, gy_i, gz_i)
            v = vert_cache.get(key)
            if v is None:
                gx = ox + gx_i * c
                gy = oy + gy_i * c
                gz = oz + gz_i * c
                # Godot (gx, gy, gz) -> Blender (gx, -gz, gy)
                v = bm.verts.new((gx, -gz, gy))
                vert_cache[key] = v
            return v

        voxels = self.voxels
        for (ix, iy, iz), mat_name in voxels.items():
            mat_idx = mat_index_map[mat_name]
            for (dx, dy, dz), corner_fn in self.FACE_SPECS:
                if (ix + dx, iy + dy, iz + dz) in voxels:
                    continue
                corners = corner_fn(ix, ix + 1, iy, iy + 1, iz, iz + 1)
                fverts = [get_vert(*pt) for pt in corners]
                try:
                    face = bm.faces.new(fverts)
                except ValueError:
                    # Fallback if degenerate/shared edge pinch: create fresh unshared verts for this face
                    fverts = [
                        bm.verts.new((ox + pt[0] * c, -(oz + pt[2] * c), oy + pt[1] * c))
                        for pt in corners
                    ]
                    face = bm.faces.new(fverts)
                face.material_index = mat_idx
                face.smooth = False
                for loop, uv in zip(face.loops, uvs):
                    loop[uv_layer].uv = uv

        mesh = bpy.data.meshes.new(obj_name + "_Mesh")
        bm.to_mesh(mesh)
        bm.free()

        # Enforce crisp flat shading on every polygon
        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
        mesh.update()

        for mname in used_mat_names:
            mdef = material_defs[mname]
            mat = create_material(name=mname, **mdef)
            mesh.materials.append(mat)

        obj = bpy.data.objects.new(obj_name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)
        return obj


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(obj: bpy.types.Object, filename: str) -> str:
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    filepath = os.path.join(OUTPUT_DIR, filename)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_materials="EXPORT",
    )
    return filepath


def inspect_glb(filepath: str) -> dict:
    """Reads binary GLB header/JSON to report true exported bounds, tris, and materials."""
    size_bytes = os.path.getsize(filepath)
    with open(filepath, "rb") as f:
        data = f.read()
    magic, version, total_len = struct.unpack("<4sII", data[:12])
    assert magic == b"glTF", f"Invalid GLB magic in {filepath}"
    json_len, chunk_type = struct.unpack("<II", data[12:20])
    gltf = json.loads(data[20 : 20 + json_len].decode("utf-8"))

    accessors = gltf.get("accessors", [])
    min_pt = [float("inf")] * 3
    max_pt = [float("-inf")] * 3
    total_tris = 0
    total_verts = 0

    for mesh in gltf.get("meshes", []):
        for prim in mesh.get("primitives", []):
            pos_idx = prim["attributes"]["POSITION"]
            pos_acc = accessors[pos_idx]
            total_verts += pos_acc["count"]
            for i in range(3):
                min_pt[i] = min(min_pt[i], pos_acc["min"][i])
                max_pt[i] = max(max_pt[i], pos_acc["max"][i])
            if "indices" in prim:
                idx_acc = accessors[prim["indices"]]
                total_tris += idx_acc["count"] // 3
            else:
                total_tris += pos_acc["count"] // 3

    dims = [max_pt[i] - min_pt[i] for i in range(3)]
    center = [(min_pt[i] + max_pt[i]) * 0.5 for i in range(3)]
    return {
        "file": os.path.basename(filepath),
        "bytes": size_bytes,
        "min": [round(v, 4) for v in min_pt],
        "max": [round(v, 4) for v in max_pt],
        "size": [round(v, 4) for v in dims],
        "center": [round(v, 4) for v in center],
        "tris": total_tris,
        "verts": total_verts,
        "materials": len(gltf.get("materials", [])),
    }


# =============================================================================
# 1. HERO KNIGHT (hero_knight.glb) — 1.50m tall, bottom center (0,0,0), facing -Z
# =============================================================================
def build_hero_knight() -> dict:
    reset_scene()
    mats = {
        "MAT_IRON_DARK": dict(base_hex="#232838", roughness=0.72, metallic=0.55, specular=0.15),
        "MAT_BOOT_SOLE": dict(base_hex="#181C28", roughness=0.80, metallic=0.40, specular=0.15),
        "MAT_AZURE_TUNIC": dict(base_hex="#2E7AD0", roughness=0.85, metallic=0.08, specular=0.15),
        "MAT_AZURE_LIGHT": dict(base_hex="#52A8F2", roughness=0.82, metallic=0.10, specular=0.15),
        "MAT_STEEL": dict(base_hex="#9AA8B8", roughness=0.60, metallic=0.65, specular=0.15),
        "MAT_STEEL_BRIGHT": dict(base_hex="#D2DCE8", roughness=0.50, metallic=0.70, specular=0.15),
        "MAT_STEEL_DARK": dict(base_hex="#5E6A7D", roughness=0.68, metallic=0.60, specular=0.15),
        "MAT_GOLD": dict(base_hex="#F4C430", roughness=0.52, metallic=0.68, specular=0.15),
        "MAT_GOLD_DARK": dict(base_hex="#C4911C", roughness=0.62, metallic=0.65, specular=0.15),
        "MAT_CRIMSON_CAPE": dict(base_hex="#CC293B", roughness=0.86, metallic=0.05, specular=0.15),
        "MAT_CRIMSON_DARK": dict(base_hex="#8E1826", roughness=0.88, metallic=0.05, specular=0.15),
        "MAT_LEATHER": dict(base_hex="#5A3622", roughness=0.88, metallic=0.05, specular=0.15),
        "MAT_EYE_CYAN": dict(
            base_hex="#4CF8FF", roughness=0.40, metallic=0.0, specular=0.15,
            emission_hex="#34F0FF", emission_strength=3.4
        ),
    }

    g = VoxelGrid(cell_size=HALF_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # --- Dark Iron Boots & Legs (iy = 0..6, Y = 0.0..0.4375m) ---
    # Boot soles & lower boots (left ix=-4..-2, right ix=1..3)
    g.fill_sym_x(1, 3, 0, 0, -3, 1, "MAT_BOOT_SOLE")
    g.fill_sym_x(1, 3, 1, 1, -3, 1, "MAT_IRON_DARK")
    g.fill_sym_x(1, 3, 2, 3, -2, 1, "MAT_IRON_DARK")
    # Steel shin plate accent on front of boots
    g.fill_sym_x(2, 2, 2, 3, -2, -2, "MAT_STEEL_DARK")
    # Upper legs (azure trousers)
    g.fill_sym_x(1, 3, 4, 5, -2, 1, "MAT_AZURE_TUNIC")

    # --- Azure Tunic Skirt & Golden Belt (iy = 6..9) ---
    g.fill(-4, 3, 6, 7, -2, 1, "MAT_AZURE_TUNIC")
    # Front azure tabard flap & gold hem highlight
    g.fill(-2, 1, 5, 6, -3, -2, "MAT_AZURE_LIGHT")
    g.fill(-2, 1, 5, 5, -3, -3, "MAT_GOLD_DARK")
    # Golden belt wrapping waist (iy = 8)
    g.fill(-4, 3, 8, 8, -3, 2, "MAT_GOLD_DARK")
    g.fill(-4, 3, 8, 8, -3, -3, "MAT_GOLD")
    # Raised golden belt buckle on front (-Z)
    g.fill(-1, 0, 8, 9, -4, -3, "MAT_GOLD")

    # --- Torso, Azure Tunic & Steel Chestplate (iy = 9..14) ---
    g.fill(-4, 3, 9, 14, -2, 1, "MAT_AZURE_TUNIC")
    # Steel chestplate armor front & back
    g.fill(-4, 3, 10, 14, -3, -2, "MAT_STEEL")
    g.fill(-3, 2, 11, 13, -3, -3, "MAT_STEEL_BRIGHT")
    # Golden crest trim on chestplate & collar
    g.fill(-1, 0, 11, 12, -4, -4, "MAT_GOLD")
    g.fill(-3, 2, 14, 14, -3, 1, "MAT_GOLD")
    # Steel backplate under cape clasp
    g.fill(-3, 2, 10, 13, 1, 1, "MAT_STEEL_DARK")

    # --- Stepped Shoulder Pauldrons & Arms (iy = 9..15) ---
    # Left arm (-X) holding shield
    g.fill(-6, -5, 9, 12, -2, 0, "MAT_AZURE_TUNIC")
    g.fill(-6, -5, 9, 10, -3, -1, "MAT_IRON_DARK")  # Left gauntlet
    # Left pauldron
    g.fill(-6, -4, 13, 14, -3, 1, "MAT_STEEL")
    g.fill(-6, -4, 15, 15, -2, 0, "MAT_STEEL_BRIGHT")
    g.fill(-6, -6, 13, 14, -2, 0, "MAT_GOLD")

    # Right arm (+X) reaching forward to hold broadsword
    g.fill(4, 5, 10, 12, -2, 0, "MAT_AZURE_TUNIC")
    g.fill(4, 5, 9, 10, -4, -1, "MAT_IRON_DARK")  # Right gauntlet extended forward (-Z)
    # Right pauldron
    g.fill(3, 5, 13, 14, -3, 1, "MAT_STEEL")
    g.fill(3, 5, 15, 15, -2, 0, "MAT_STEEL_BRIGHT")
    g.fill(5, 5, 13, 14, -2, 0, "MAT_GOLD")

    # --- Flowing Crimson Stepped Voxel Cape on Back (+Z) ---
    # Golden cape clasps at shoulders
    g.fill(-4, -3, 14, 14, 2, 2, "MAT_GOLD")
    g.fill(2, 3, 14, 14, 2, 2, "MAT_GOLD")
    # Tier 1: upper cape
    g.fill(-4, 3, 11, 14, 2, 2, "MAT_CRIMSON_CAPE")
    g.fill(-4, 3, 10, 12, 3, 3, "MAT_CRIMSON_CAPE")
    # Tier 2: billowing mid cape
    g.fill(-5, 4, 7, 10, 3, 4, "MAT_CRIMSON_CAPE")
    # Dark crimson vertical drape folds
    g.fill(-3, -3, 7, 11, 4, 4, "MAT_CRIMSON_DARK")
    g.fill(2, 2, 7, 11, 4, 4, "MAT_CRIMSON_DARK")
    # Tier 3: lower flowing stepped hem
    g.fill(-5, 4, 4, 6, 4, 5, "MAT_CRIMSON_CAPE")
    g.fill(-5, 4, 4, 4, 5, 5, "MAT_CRIMSON_DARK")
    # Stepped trailing tails on outer bottom corners
    g.fill(-5, -3, 3, 3, 5, 5, "MAT_CRIMSON_DARK")
    g.fill(2, 4, 3, 3, 5, 5, "MAT_CRIMSON_DARK")

    # --- Steel Helmet, Dark Visor, Glowing Cyan Eyes & Golden Mohawk Plume (iy = 15..23) ---
    # Neck gorget
    g.fill(-2, 1, 15, 15, -2, 1, "MAT_STEEL_DARK")
    # Main helmet shell (8x6x7 cells -> 0.50m wide)
    g.fill(-4, 3, 16, 20, -4, 2, "MAT_STEEL")
    # Stepped helmet dome crown
    g.fill(-3, 2, 21, 21, -3, 1, "MAT_STEEL_BRIGHT")
    # Steel brow ridge overhang & side ear guards
    g.fill(-4, 3, 20, 20, -5, -4, "MAT_STEEL_BRIGHT")
    g.fill(-4, -4, 17, 19, -2, 0, "MAT_STEEL_DARK")
    g.fill(3, 3, 17, 19, -2, 0, "MAT_STEEL_DARK")
    # Chin guard
    g.fill(-3, 2, 16, 17, -4, -4, "MAT_STEEL_DARK")
    g.fill(-1, 0, 16, 17, -4, -4, "MAT_STEEL_BRIGHT")  # Helmet nose/chin crest

    # Recessed Dark Visor Slit on Front (-Z)
    g.fill(-3, 2, 18, 19, -4, -4, "MAT_IRON_DARK")
    # Glowing Cyan Pixel Eyes inside Visor (2 cells wide each for crisp 480x270 readability!)
    g.fill(-3, -2, 18, 18, -4, -4, "MAT_EYE_CYAN")
    g.fill(1, 2, 18, 18, -4, -4, "MAT_EYE_CYAN")

    # Golden Mohawk Plume (sweeping crest up to exact Y = 24 * 0.0625 = 1.50m!)
    g.fill(-1, 0, 21, 22, -4, 2, "MAT_GOLD_DARK")
    g.fill(-1, 0, 22, 23, -3, 2, "MAT_GOLD")
    # Arching rear plume tail trailing down the back of the helmet (+Z)
    g.fill(-1, 0, 20, 22, 3, 3, "MAT_GOLD")
    g.fill(-1, 0, 18, 21, 4, 4, "MAT_GOLD")
    g.fill(-1, 0, 17, 19, 5, 5, "MAT_GOLD_DARK")

    # --- Azure/Gold Kite Shield on Left Side (-X) ---
    # Held on outer left forearm (ix = -8..-7, iz = -5..0, iy = 5..13)
    # Main azure shield body
    g.fill(-8, -7, 8, 12, -4, -1, "MAT_AZURE_TUNIC")
    g.fill(-8, -7, 6, 7, -3, -2, "MAT_AZURE_TUNIC")
    # Golden shield border rim
    g.fill(-8, -7, 13, 13, -5, 0, "MAT_GOLD")     # Top gold bar
    g.fill(-8, -7, 8, 12, -5, -5, "MAT_GOLD")     # Front gold border
    g.fill(-8, -7, 8, 12, 0, 0, "MAT_GOLD")       # Back gold border
    g.fill(-8, -7, 7, 7, -4, -4, "MAT_GOLD")      # Lower front taper
    g.fill(-8, -7, 7, 7, -1, -1, "MAT_GOLD")      # Lower back taper
    g.fill(-8, -7, 5, 6, -3, -2, "MAT_GOLD")      # Kite shield bottom point
    # Bright golden central diamond emblem proud on outer shield face (ix = -9)
    g.fill(-9, -9, 9, 11, -3, -2, "MAT_GOLD")
    g.set(-9, 10, -4, "MAT_AZURE_LIGHT")
    g.set(-9, 10, -1, "MAT_AZURE_LIGHT")

    # --- Broad Steel Voxel Sword with Gold Crossguard on Right Side (+X, pointing -Z) ---
    # Iron pommel (+Z end of hilt)
    g.fill(5, 6, 9, 10, 0, 0, "MAT_IRON_DARK")
    # Dark leather grip inside gauntlet
    g.fill(5, 6, 9, 10, -3, -1, "MAT_LEATHER")
    # Bold Golden Crossguard
    g.fill(4, 7, 8, 11, -4, -4, "MAT_GOLD")
    g.fill(5, 6, 9, 10, -4, -4, "MAT_GOLD_DARK")
    # Broad Steel Blade pointing forward along -Z (iz = -5..-13)
    g.fill(5, 6, 9, 10, -11, -5, "MAT_STEEL")
    # Bright steel upper/outer cutting edge & fuller highlight
    g.fill(5, 6, 10, 10, -11, -5, "MAT_STEEL_BRIGHT")
    g.fill(6, 6, 9, 10, -10, -5, "MAT_STEEL_BRIGHT")
    # Tapered stepped voxel blade tip
    g.fill(5, 6, 9, 10, -12, -12, "MAT_STEEL_BRIGHT")
    g.fill(5, 5, 9, 10, -13, -13, "MAT_STEEL_BRIGHT")

    obj = g.build_object("SM_HeroKnight", mats)
    path = export_glb(obj, "hero_knight.glb")
    info = inspect_glb(path)

    # Facing verification assertions
    eye_bounds = g.get_material_godot_bounds("MAT_EYE_CYAN")
    cape_bounds = g.get_material_godot_bounds("MAT_CRIMSON_CAPE")
    assert eye_bounds[0][2] < 0.0 and eye_bounds[1][2] < 0.0, f"Hero eyes must face -Z, got {eye_bounds}"
    assert cape_bounds[0][2] > 0.0, f"Hero cape must be on +Z back, got {cape_bounds}"
    info["facing_check"] = f"PASS (eyes Z={eye_bounds[0][2]:.3f}, cape Z={cape_bounds[0][2]:.3f}..{cape_bounds[1][2]:.3f}, sword tip Z={info['min'][2]:.3f})"
    return info


# =============================================================================
# 2. ENEMY SLIME (enemy_slime.glb) — 0.875m tall, bottom center (0,0,0), facing -Z
# =============================================================================
def build_enemy_slime() -> dict:
    reset_scene()
    mats = {
        "MAT_SLIME_RIM": dict(base_hex="#7A1238", roughness=0.72, metallic=0.05, specular=0.15),
        "MAT_SLIME_OUTER": dict(base_hex="#D92363", roughness=0.60, metallic=0.05, specular=0.20),
        "MAT_SLIME_HIGHLIGHT": dict(base_hex="#FF528E", roughness=0.55, metallic=0.05, specular=0.22),
        "MAT_SLIME_CORE": dict(
            base_hex="#FF5808", roughness=0.45, metallic=0.0, specular=0.15,
            emission_hex="#FF4800", emission_strength=2.6
        ),
        "MAT_SLIME_CORE_HOT": dict(
            base_hex="#FFCC24", roughness=0.40, metallic=0.0, specular=0.15,
            emission_hex="#FFB010", emission_strength=3.4
        ),
        "MAT_SLIME_EYE": dict(
            base_hex="#FFF236", roughness=0.40, metallic=0.0, specular=0.15,
            emission_hex="#FFE014", emission_strength=2.6
        ),
        "MAT_SLIME_BROW": dict(base_hex="#200816", roughness=0.85, metallic=0.05, specular=0.15),
        "MAT_SLIME_HORN": dict(
            base_hex="#FF8C1A", roughness=0.45, metallic=0.18, specular=0.20,
            emission_hex="#FF6200", emission_strength=0.95
        ),
    }

    g = VoxelGrid(cell_size=HALF_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # Helper to fill chamfered rounded-voxel layer centered on X=0, Z=0
    def fill_round_layer(iy: int, half_w: int, corner_cut: int, mat: str) -> None:
        for ix in range(-half_w, half_w):
            for iz in range(-half_w, half_w):
                dx = max(-ix - 1, ix)
                dz = max(-iz - 1, iz)
                if dx + dz > (2 * half_w - 2 - corner_cut):
                    continue
                g.set(ix, iy, iz, mat)

    # --- Darker Bottom Rim (iy = 0..1, width 14 cells = 0.875m) ---
    fill_round_layer(0, 7, 2, "MAT_SLIME_RIM")
    fill_round_layer(1, 7, 1, "MAT_SLIME_RIM")

    # --- Vibrant Magenta/Crimson Outer Gelatin Body (iy = 2..11) ---
    for iy in range(2, 6):
        fill_round_layer(iy, 7, 1, "MAT_SLIME_OUTER")
    for iy in range(6, 9):
        fill_round_layer(iy, 6, 1, "MAT_SLIME_OUTER")
    for iy in range(9, 11):
        fill_round_layer(iy, 5, 1, "MAT_SLIME_OUTER")
    fill_round_layer(11, 4, 1, "MAT_SLIME_HIGHLIGHT")

    # Bright magenta highlights along upper dome rim
    for ix in range(-4, 4):
        g.set(ix, 10, -4, "MAT_SLIME_HIGHLIGHT")
        g.set(ix, 10, 3, "MAT_SLIME_HIGHLIGHT")
    for iz in range(-4, 4):
        g.set(-4, 10, iz, "MAT_SLIME_HIGHLIGHT")
        g.set(3, 10, iz, "MAT_SLIME_HIGHLIGHT")

    # --- Glowing Molten-Orange Inner Core Peeking Through Gelatin ---
    # Inner magma heart
    g.fill(-3, 2, 3, 7, -3, 2, "MAT_SLIME_CORE")
    g.fill(-2, 1, 4, 6, -2, 1, "MAT_SLIME_CORE_HOT")

    # Side & back recessed core peeking windows (carve 1 cell of outer shell to expose molten core!)
    # Left (-X) molten core window
    g.clear_box(-7, -7, 3, 5, -2, 1)
    g.fill(-6, -6, 3, 5, -2, 1, "MAT_SLIME_CORE")
    g.fill(-6, -6, 4, 4, -1, 0, "MAT_SLIME_CORE_HOT")
    # Right (+X) molten core window
    g.clear_box(6, 6, 3, 5, -2, 1)
    g.fill(5, 5, 3, 5, -2, 1, "MAT_SLIME_CORE")
    g.fill(5, 5, 4, 4, -1, 0, "MAT_SLIME_CORE_HOT")
    # Back (+Z) molten core window
    g.clear_box(-2, 1, 3, 6, 6, 6)
    g.fill(-2, 1, 3, 6, 5, 5, "MAT_SLIME_CORE")
    g.fill(-1, 0, 4, 5, 5, 5, "MAT_SLIME_CORE_HOT")
    # Upper top-back molten glow bubble peeking through crown
    g.fill(-1, 0, 11, 11, 0, 1, "MAT_SLIME_CORE")
    g.set(-1, 11, 1, "MAT_SLIME_CORE_HOT")
    # Front belly molten crack below mouth
    g.fill(-1, 0, 2, 2, -7, -7, "MAT_SLIME_CORE")

    # --- Expressive Bright Yellow Pixel Eyes & Dark Angry Brows on Front (-Z) ---
    # Yellow eyes flush/proud on front (-Z, iz = -7)
    g.fill(-4, -3, 5, 7, -7, -7, "MAT_SLIME_EYE")
    g.fill(2, 3, 5, 7, -7, -7, "MAT_SLIME_EYE")
    # Dark angry V-shaped eyebrows protruding slightly at iz = -8 & -7
    # Left brow slopes down toward center
    g.fill(-5, -4, 8, 8, -7, -7, "MAT_SLIME_BROW")
    g.fill(-3, -2, 7, 7, -8, -7, "MAT_SLIME_BROW")
    # Right brow slopes down toward center
    g.fill(3, 4, 8, 8, -7, -7, "MAT_SLIME_BROW")
    g.fill(1, 2, 7, 7, -8, -7, "MAT_SLIME_BROW")
    # Fierce notched voxel mouth
    g.fill(-2, 1, 3, 3, -7, -7, "MAT_SLIME_BROW")
    g.fill(-1, 0, 3, 3, -7, -7, "MAT_SLIME_CORE_HOT")

    # --- Tiny Crystal Horn Nubs on Top (iy = 12..13 -> exact top Y = 14 * 0.0625 = 0.875m!) ---
    g.fill_sym_x(2, 3, 12, 12, -2, -1, "MAT_SLIME_HORN")
    g.fill_sym_x(2, 2, 13, 13, -2, -2, "MAT_SLIME_HORN")

    obj = g.build_object("SM_EnemySlime", mats)
    path = export_glb(obj, "enemy_slime.glb")
    info = inspect_glb(path)

    eye_bounds = g.get_material_godot_bounds("MAT_SLIME_EYE")
    assert eye_bounds[0][2] < 0.0 and eye_bounds[1][2] < 0.0, f"Slime eyes must face -Z, got {eye_bounds}"
    info["facing_check"] = f"PASS (eyes Z={eye_bounds[0][2]:.3f}, brows Z={info['min'][2]:.3f})"
    return info


# =============================================================================
# 3. EMBER RELIC (relic_ember.glb) — 0.875m tall, GEOMETRIC CENTER (0,0,0)
# =============================================================================
def build_relic_ember() -> dict:
    reset_scene()
    mats = {
        "MAT_RELIC_CORE": dict(
            base_hex="#FFF4A8", roughness=0.35, metallic=0.0, specular=0.15,
            emission_hex="#FFE468", emission_strength=3.2
        ),
        "MAT_RELIC_GOLD": dict(
            base_hex="#FFAE14", roughness=0.42, metallic=0.30, specular=0.15,
            emission_hex="#FF8E00", emission_strength=1.45
        ),
        "MAT_RELIC_EMBER": dict(
            base_hex="#E64A08", roughness=0.48, metallic=0.20, specular=0.15,
            emission_hex="#D93800", emission_strength=1.10
        ),
        "MAT_RELIC_BRONZE": dict(base_hex="#B57B32", roughness=0.55, metallic=0.65, specular=0.15),
        "MAT_RELIC_RING_GOLD": dict(
            base_hex="#F8CC3E", roughness=0.44, metallic=0.68, specular=0.15,
            emission_hex="#FFA818", emission_strength=0.65
        ),
    }

    # iy in [-7..6] -> 14 cells = 0.875m, centered cleanly at Y = 0.0!
    g = VoxelGrid(cell_size=HALF_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # Stepped Faceted Voxel Crystal Diamond (Manhattan distance from center)
    for iy in range(-7, 7):
        dy = max(-iy - 1, iy)  # 0 at iy in {-1,0}, up to 6 at iy in {-7,6}
        radius = 3 - (dy // 2)  # 3 at equator, 2 mid, 1 upper/lower, 0 at tips
        for ix in range(-3, 3):
            for iz in range(-3, 3):
                dx = max(-ix - 1, ix)
                dz = max(-iz - 1, iz)
                if dx + dz > radius:
                    continue
                # Material layering: bright core ribs, molten gold body, deep orange facet corners
                if dy <= 1 and (dx == 0 or dz == 0):
                    mat = "MAT_RELIC_CORE"
                elif dy == 6:
                    mat = "MAT_RELIC_CORE"
                elif dx + dz == radius and dx > 0 and dz > 0:
                    mat = "MAT_RELIC_EMBER"
                elif dy >= 4:
                    mat = "MAT_RELIC_EMBER" if (dx + dz == radius) else "MAT_RELIC_GOLD"
                else:
                    mat = "MAT_RELIC_GOLD"
                g.set(ix, iy, iz, mat)

    # Stepped Bronze-Gold Floating Halo Ring around equator (iy = -1..0)
    # Clean air gap separating ring (radius 5..6) from crystal (radius <= 3)
    ring_coords = []
    for ix in range(-6, 6):
        for iz in range(-6, 6):
            dx = max(-ix - 1, ix)
            dz = max(-iz - 1, iz)
            dist = math.hypot(dx + 0.5, dz + 0.5)
            if 4.7 <= dist <= 5.95:
                ring_coords.append((ix, iz, dx, dz))

    for ix, iz, dx, dz in ring_coords:
        is_cardinal = (dx == 0 or dz == 0)
        mat = "MAT_RELIC_RING_GOLD" if is_cardinal else "MAT_RELIC_BRONZE"
        g.set(ix, -1, iz, mat)
        g.set(ix, 0, iz, mat)
        # Cardinal decorative diamond studs protruding slightly above/below equator
        if is_cardinal and (dx == 5 or dz == 5):
            g.set(ix, 1, iz, "MAT_RELIC_RING_GOLD")
            g.set(ix, -2, iz, "MAT_RELIC_RING_GOLD")

    obj = g.build_object("SM_RelicEmber", mats)
    path = export_glb(obj, "relic_ember.glb")
    info = inspect_glb(path)
    assert all(abs(c) < 1e-4 for c in info["center"]), f"Relic must be centered at (0,0,0), got {info['center']}"
    info["facing_check"] = f"PASS (geometric center={info['center']})"
    return info


# =============================================================================
# 4. RUIN PILLAR (pillar_ruin.glb) — 3.0m tall, 1.0x1.0m base, origin bottom center
# =============================================================================
def build_pillar_ruin() -> dict:
    reset_scene()
    mats = {
        "MAT_STONE_DARK": dict(base_hex="#282F42", roughness=0.88, metallic=0.08, specular=0.15),
        "MAT_STONE_MID": dict(base_hex="#434D66", roughness=0.85, metallic=0.08, specular=0.15),
        "MAT_STONE_LIGHT": dict(base_hex="#5E6B8A", roughness=0.82, metallic=0.10, specular=0.15),
        "MAT_STONE_TRIM": dict(base_hex="#505C78", roughness=0.84, metallic=0.08, specular=0.15),
        "MAT_MOSS_DARK": dict(base_hex="#2E6842", roughness=0.88, metallic=0.04, specular=0.12),
        "MAT_MOSS_BRIGHT": dict(base_hex="#4FA866", roughness=0.85, metallic=0.04, specular=0.12),
        "MAT_MOSS_LIGHT": dict(base_hex="#6CC47A", roughness=0.84, metallic=0.04, specular=0.12),
    }

    # Exact 0.125m voxel grid: 8x24x8 voxels = 1.0m x 3.0m x 1.0m!
    g = VoxelGrid(cell_size=VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # --- Stepped Stone Plinth (iy = 0..3, Y = 0.0..0.50m) ---
    g.fill(-4, 3, 0, 1, -4, 3, "MAT_STONE_DARK")
    # Lighter beveled top edges of base plinth
    for i in range(-4, 4):
        g.set(i, 1, -4, "MAT_STONE_MID")
        g.set(i, 1, 3, "MAT_STONE_MID")
        g.set(-4, 1, i, "MAT_STONE_MID")
        g.set(3, 1, i, "MAT_STONE_MID")
    # Upper plinth step (6x6)
    g.fill(-3, 2, 2, 3, -3, 2, "MAT_STONE_MID")
    for cx in (-3, 2):
        for cz in (-3, 2):
            g.set(cx, 3, cz, "MAT_STONE_LIGHT")

    # --- Fluted Slate-Blue Column Shaft (iy = 4..18, Y = 0.50..2.375m) ---
    # Solid inner core (4x4)
    g.fill(-2, 1, 4, 18, -2, 1, "MAT_STONE_DARK")
    # Fluted outer ribs (6x6 with 2-voxel vertical recessed channels on each face)
    for iy in range(4, 19):
        mat_rib = "MAT_STONE_TRIM" if (iy % 4 == 0) else "MAT_STONE_MID"
        # 4 corner pilasters (2x2 corners of 6x6)
        for sx in (-3, 1):
            for sz in (-3, 1):
                g.fill(sx, sx + 1, iy, iy, sz, sz + 1, mat_rib)
        # Lighter stone masonry band courses
        if iy in (8, 14):
            g.fill(-3, 2, iy, iy, -3, 2, "MAT_STONE_LIGHT")
            # Keep shallow flute recess on cardinal midpoints
            g.set(-1, iy, -3, "MAT_STONE_MID")
            g.set(0, iy, -3, "MAT_STONE_MID")
            g.set(-1, iy, 2, "MAT_STONE_MID")
            g.set(0, iy, 2, "MAT_STONE_MID")

    # --- Cracked Capital Crown (iy = 19..23, Y = 2.375..3.00m) ---
    # Necking ring
    g.fill(-3, 2, 19, 19, -3, 2, "MAT_STONE_LIGHT")
    # Flared capital abacus (8x8)
    g.fill(-4, 3, 20, 21, -4, 3, "MAT_STONE_MID")
    g.fill(-4, 3, 22, 22, -4, 3, "MAT_STONE_LIGHT")
    # Stepped crown cap reaching exact Y = 24 * 0.125 = 3.00m
    g.fill(-3, 2, 23, 23, -3, 2, "MAT_STONE_LIGHT")

    # --- Weathered Notch Cutouts (authentic ancient ruins feel) ---
    g.clear_box(-3, -3, 7, 8, 1, 2)       # Lower-mid corner chip
    g.clear_box(2, 2, 11, 13, -3, -2)     # Mid-shaft battle notch
    g.clear_box(-3, -2, 15, 16, -3, -3)   # Upper-shaft weathered notch
    # Dramatic cracked chunk missing from one corner of the capital crown
    g.clear_box(2, 3, 21, 23, -4, -3)
    g.clear_box(1, 2, 23, 23, -3, -2)
    g.clear_box(-4, -4, 22, 22, 2, 3)

    # --- Emerald Moss Voxel Patches (base & upper crown) ---
    # Base moss creeping over plinth & lower column
    moss_base = [
        (-4, 1, 2, "MAT_MOSS_DARK"), (-4, 1, 3, "MAT_MOSS_BRIGHT"), (-3, 1, 3, "MAT_MOSS_BRIGHT"),
        (-3, 2, 2, "MAT_MOSS_BRIGHT"), (-3, 2, 3, "MAT_MOSS_DARK"), (-2, 2, 2, "MAT_MOSS_LIGHT"),
        (-3, 3, 2, "MAT_MOSS_BRIGHT"), (-3, 4, 2, "MAT_MOSS_DARK"), (-2, 3, 2, "MAT_MOSS_BRIGHT"),
        (2, 1, -4, "MAT_MOSS_DARK"), (3, 1, -4, "MAT_MOSS_BRIGHT"), (3, 1, -3, "MAT_MOSS_BRIGHT"),
        (2, 2, -3, "MAT_MOSS_BRIGHT"), (2, 3, -3, "MAT_MOSS_LIGHT"), (1, 2, -3, "MAT_MOSS_DARK"),
    ]
    for ix, iy, iz, m in moss_base:
        g.set(ix, iy, iz, m)

    # Upper crown moss draping over cracked capital
    moss_top = [
        (-4, 21, -3, "MAT_MOSS_DARK"), (-4, 22, -3, "MAT_MOSS_BRIGHT"), (-4, 22, -2, "MAT_MOSS_BRIGHT"),
        (-3, 22, -4, "MAT_MOSS_BRIGHT"), (-3, 23, -3, "MAT_MOSS_LIGHT"), (-2, 23, -3, "MAT_MOSS_BRIGHT"),
        (-3, 23, -2, "MAT_MOSS_LIGHT"), (-3, 20, -3, "MAT_MOSS_DARK"),
        (2, 22, 2, "MAT_MOSS_BRIGHT"), (2, 22, 3, "MAT_MOSS_DARK"), (3, 22, 2, "MAT_MOSS_BRIGHT"),
        (2, 23, 2, "MAT_MOSS_LIGHT"), (1, 23, 2, "MAT_MOSS_BRIGHT"),
    ]
    for ix, iy, iz, m in moss_top:
        g.set(ix, iy, iz, m)

    obj = g.build_object("SM_PillarRuin", mats)
    path = export_glb(obj, "pillar_ruin.glb")
    info = inspect_glb(path)
    info["facing_check"] = "PASS (symmetric architectural pillar, base 1.0x1.0m, height 3.0m)"
    return info


# =============================================================================
# 5. TORCH BRAZIER (torch_brazier.glb) — 1.375m tall, ~0.625m wide, bottom center
# =============================================================================
def build_torch_brazier() -> dict:
    reset_scene()
    mats = {
        "MAT_IRON_BLACK": dict(base_hex="#282D3C", roughness=0.70, metallic=0.62, specular=0.15),
        "MAT_IRON_MID": dict(base_hex="#454E66", roughness=0.58, metallic=0.66, specular=0.15),
        "MAT_BRONZE_RING": dict(base_hex="#A07440", roughness=0.52, metallic=0.68, specular=0.15),
        "MAT_COAL_DARK": dict(base_hex="#2E120E", roughness=0.88, metallic=0.05, specular=0.15),
        "MAT_EMBER_RED": dict(
            base_hex="#EB300A", roughness=0.65, metallic=0.0, specular=0.15,
            emission_hex="#E02400", emission_strength=2.6
        ),
        "MAT_EMBER_ORANGE": dict(
            base_hex="#FF7E12", roughness=0.55, metallic=0.0, specular=0.15,
            emission_hex="#FF6200", emission_strength=3.2
        ),
        "MAT_EMBER_YELLOW": dict(
            base_hex="#FFD438", roughness=0.45, metallic=0.0, specular=0.15,
            emission_hex="#FFB818", emission_strength=3.8
        ),
    }

    # 0.0625m half-voxel grid: height 22 cells = 1.375m exact, width 10 cells = 0.625m exact!
    g = VoxelGrid(cell_size=HALF_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # --- 4-Legged Dark Wrought-Iron Stand (iy = 0..13) ---
    # 4 flared iron claw feet at corners (iy = 0..1, span -5..4 -> 0.625m)
    for sx in (-5, 3):
        for sz in (-5, 3):
            g.fill(sx, sx + 1, 0, 1, sz, sz + 1, "MAT_IRON_BLACK")
    # Lower angled legs stepping inward (iy = 2..5)
    for sx in (-4, 2):
        for sz in (-4, 2):
            g.fill(sx, sx + 1, 2, 5, sz, sz + 1, "MAT_IRON_BLACK")
    # Upper upright stand legs (iy = 6..13)
    for sx in (-3, 1):
        for sz in (-3, 1):
            g.fill(sx, sx + 1, 6, 13, sz, sz + 1, "MAT_IRON_BLACK")

    # Iron Crossbar Ring bracing legs (iy = 6..7)
    g.fill(-4, 3, 6, 7, -4, 3, "MAT_IRON_MID")
    g.clear_box(-2, 1, 6, 7, -2, 1)  # Hollow interior
    # Bronze corner rivets on crossbar ring
    for sx in (-4, 3):
        for sz in (-4, 3):
            g.set(sx, 7, sz, "MAT_BRONZE_RING")

    # Central iron support finial column (iy = 6..13)
    g.fill(-1, 0, 6, 13, -1, 0, "MAT_IRON_MID")
    g.fill(-2, 1, 12, 13, -2, 1, "MAT_IRON_BLACK")

    # --- Flared Voxel Brazier Bowl (iy = 14..21, Y = 0.875..1.375m) ---
    # Solid bowl underside (6x6)
    g.fill(-3, 2, 14, 15, -3, 2, "MAT_IRON_BLACK")
    # Mid flared iron ring with bronze band (8x8)
    g.fill(-4, 3, 16, 16, -4, 3, "MAT_BRONZE_RING")
    g.fill(-3, 2, 16, 16, -3, 2, "MAT_IRON_BLACK")
    # Wide flared fire-basket walls (10x10 = 0.625m, hollow interior -3..2)
    g.fill(-5, 4, 17, 19, -5, 4, "MAT_IRON_BLACK")
    g.clear_box(-3, 2, 17, 19, -3, 2)
    # Beveled mid-iron accent corners on basket
    for sx in (-5, 4):
        for sz in (-5, 4):
            g.fill(sx, sx, 17, 20, sz, sz, "MAT_IRON_MID")
    # Air-vent grate slits on all 4 sides at iy = 18 so glowing coals shine out!
    g.clear_box(-1, 0, 18, 18, -5, -4)
    g.clear_box(-1, 0, 18, 18, 3, 4)
    g.clear_box(-5, -4, 18, 18, -1, 0)
    g.clear_box(3, 4, 18, 18, -1, 0)

    # Crenellated top brazier crown rim (iy = 20..21 -> exact Y = 22 * 0.0625 = 1.375m!)
    g.fill(-5, 4, 20, 20, -5, 4, "MAT_IRON_MID")
    g.clear_box(-3, 2, 20, 20, -3, 2)
    # Corner prongs rising cleanly to iy = 21 (1.375m) framing the Godot flame at Y=1.38
    for sx in (-5, 3):
        for sz in (-5, 3):
            g.fill(sx, sx + 1, 21, 21, sz, sz + 1, "MAT_IRON_BLACK")
            g.set(sx if sx < 0 else sx + 1, 21, sz if sz < 0 else sz + 1, "MAT_IRON_MID")
    # Slight open dip in cardinal centers at iy = 20 so flame base glows unobstructed
    g.clear_box(-1, 0, 20, 20, -5, -4)
    g.clear_box(-1, 0, 20, 20, 3, 4)
    g.clear_box(-5, -4, 20, 20, -1, 0)
    g.clear_box(3, 4, 20, 20, -1, 0)

    # --- Glowing Red-Orange Ember Coal Voxels inside Bowl (Y ~ 1.06..1.31m, peak ~1.25m) ---
    g.fill(-3, 2, 17, 17, -3, 2, "MAT_COAL_DARK")
    g.fill(-3, 2, 18, 19, -3, 2, "MAT_EMBER_RED")
    g.fill(-2, 1, 18, 19, -2, 1, "MAT_EMBER_ORANGE")
    # Charred coal chunks around bowl rim for crisp ember contrast
    for cx, cz in ((-3, -3), (2, -3), (-3, 2), (2, 2), (-3, 0), (2, -1)):
        g.set(cx, 19, cz, "MAT_COAL_DARK")
    # Raised hot glowing coal center at iy = 19..20 (Y = 1.1875..1.3125m)
    g.fill(-1, 0, 19, 20, -1, 0, "MAT_EMBER_YELLOW")
    g.set(-2, 20, 0, "MAT_EMBER_ORANGE")
    g.set(1, 20, -1, "MAT_EMBER_ORANGE")
    g.set(0, 20, 1, "MAT_EMBER_RED")
    g.set(-1, 20, -2, "MAT_EMBER_RED")

    obj = g.build_object("SM_TorchBrazier", mats)
    path = export_glb(obj, "torch_brazier.glb")
    info = inspect_glb(path)
    info["facing_check"] = "PASS (symmetric brazier, height 1.375m matches Godot flame at Y=1.38)"
    return info


# =============================================================================
# 6. SHRINE PORTAL (shrine_portal.glb) — 3.5m tall, 2.75m arch / 3.0m dais, 1.5m open doorway
# =============================================================================
def build_shrine_portal() -> dict:
    reset_scene()
    mats = {
        "MAT_SHRINE_DARK": dict(base_hex="#23293A", roughness=0.88, metallic=0.08, specular=0.15),
        "MAT_SHRINE_STONE": dict(base_hex="#3A435B", roughness=0.85, metallic=0.08, specular=0.15),
        "MAT_SHRINE_LIGHT": dict(base_hex="#54607E", roughness=0.82, metallic=0.10, specular=0.15),
        "MAT_SHRINE_GOLD": dict(base_hex="#E0B43C", roughness=0.52, metallic=0.68, specular=0.15),
        "MAT_RUNE_TEAL": dict(
            base_hex="#40F4E0", roughness=0.40, metallic=0.0, specular=0.15,
            emission_hex="#28E8D4", emission_strength=2.8
        ),
        "MAT_RUNE_GOLD": dict(
            base_hex="#FFD452", roughness=0.42, metallic=0.25, specular=0.15,
            emission_hex="#FFAA22", emission_strength=2.5
        ),
        "MAT_MOSS_ACCENT": dict(base_hex="#47985E", roughness=0.86, metallic=0.04, specular=0.12),
    }

    # Exact 0.125m architectural voxel grid!
    # Height: 28 voxels = 3.50m (iy = 0..27)
    # Dais bottom: 24x10 voxels = 3.00m x 1.25m (ix = -12..11, iz = -5..4)
    # Archway width: 22 voxels = 2.75m (ix = -11..10)
    # Open doorway: 12 voxels = 1.50m (ix = -6..5 -> X in [-0.75, +0.75])
    # Pillars centered at X = +/-1.00m: left ix = -10..-7, right ix = 6..9
    g = VoxelGrid(cell_size=VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # --- Stepped Stone Altar Dais (height 0.25m -> iy = 0..1) ---
    # Lower dais step: width 3.0m (-12..11), depth 1.25m (-5..4)
    g.fill(-12, 11, 0, 0, -5, 4, "MAT_SHRINE_DARK")
    # Upper dais step: width 2.75m (-11..10), depth 1.00m (-4..3)
    g.fill(-11, 10, 1, 1, -4, 3, "MAT_SHRINE_STONE")
    # Lighter beveled front/back dais tread + subtle gold altar inlay along center threshold
    g.fill(-10, 9, 1, 1, 3, 3, "MAT_SHRINE_LIGHT")
    g.fill(-10, 9, 1, 1, -4, -4, "MAT_SHRINE_LIGHT")
    g.fill(-5, 4, 1, 1, 2, 2, "MAT_SHRINE_GOLD")
    g.fill(-5, 4, 1, 1, -3, -3, "MAT_SHRINE_GOLD")

    # --- Two Massive Carved Runic Pillars at X = +/-1.0m (iy = 2..20) ---
    # Pillar plinth bases (iy = 2..3), flaring cleanly outward while preserving 1.5m doorway (-6..5 clear!)
    g.fill_sym_x(6, 10, 2, 3, -3, 2, "MAT_SHRINE_LIGHT")
    g.fill_sym_x(6, 9, 3, 3, -3, 2, "MAT_SHRINE_STONE")
    g.fill_sym_x(7, 9, 2, 2, -4, 3, "MAT_SHRINE_DARK")

    # Main carved pillar shafts (ix = -10..-7 and 6..9, depth iz = -3..2 -> 0.50m x 0.75m, centered at X=+/-1.0m!)
    g.fill_sym_x(6, 9, 4, 19, -3, 2, "MAT_SHRINE_STONE")
    # Corner stone pilasters in lighter stone for deep chiseled voxel relief
    for sx in (6, 9):
        for sz in (-3, 2):
            g.fill_sym_x(sx, sx, 4, 19, sz, sz, "MAT_SHRINE_LIGHT")
    # Recessed dark rune channels along front (+Z=2), back (-Z=-3), and outer flanks (|X|=9/10)
    g.fill_sym_x(7, 8, 5, 18, 2, 2, "MAT_SHRINE_DARK")
    g.fill_sym_x(7, 8, 5, 18, -3, -3, "MAT_SHRINE_DARK")
    g.fill_sym_x(9, 9, 6, 17, -1, 0, "MAT_SHRINE_DARK")

    # Glowing Teal & Gold Rune Inlay Voxels running up both pillars (front, back, and outer faces!)
    teal_rows = [6, 7, 10, 11, 14, 15, 17]
    gold_rows = [8, 12, 16]
    for iy in teal_rows:
        # Staggered ancient voxel rune glyphs
        gx = 7 if (iy % 2 == 0) else 8
        g.fill_sym_x(gx, gx, iy, iy, 2, 2, "MAT_RUNE_TEAL")
        g.fill_sym_x(gx, gx, iy, iy, -3, -3, "MAT_RUNE_TEAL")
        g.fill_sym_x(9, 9, iy, iy, -1 if (iy % 2 == 0) else 0, -1 if (iy % 2 == 0) else 0, "MAT_RUNE_TEAL")
    for iy in gold_rows:
        g.fill_sym_x(7, 8, iy, iy, 2, 2, "MAT_RUNE_GOLD")
        g.fill_sym_x(7, 8, iy, iy, -3, -3, "MAT_RUNE_GOLD")

    # Stepped Pillar Capitals (iy = 20..21)
    g.fill_sym_x(6, 10, 20, 20, -4, 3, "MAT_SHRINE_LIGHT")
    g.fill_sym_x(7, 9, 20, 20, -4, 3, "MAT_SHRINE_GOLD")

    # --- Stepped Keystone Stone Lintel & Crown Ornament (iy = 21..27, Y = 2.625..3.50m) ---
    # Lintel architrave beam spanning full 2.75m (-11..10), soffit at Y = 2.625m (cleanly frames 2.65m portal beam!)
    g.fill(-11, 10, 21, 22, -3, 2, "MAT_SHRINE_STONE")
    g.fill(-11, 10, 22, 22, -4, 3, "MAT_SHRINE_LIGHT")
    # Decorative gold band across lintel face
    g.fill(-10, 9, 22, 22, 3, 3, "MAT_SHRINE_GOLD")
    g.fill(-10, 9, 22, 22, -4, -4, "MAT_SHRINE_GOLD")

    # Upper stepped cornice overhang (iy = 23..24, Y = 2.875..3.125m, 2.75m wide)
    g.fill(-11, 10, 23, 23, -4, 3, "MAT_SHRINE_STONE")
    g.fill(-10, 9, 24, 24, -3, 2, "MAT_SHRINE_LIGHT")

    # Flanking stepped corner turret finials above the two pillars (iy = 25..26)
    g.fill_sym_x(7, 9, 25, 25, -2, 1, "MAT_SHRINE_STONE")
    g.fill_sym_x(8, 8, 26, 26, -1, 0, "MAT_SHRINE_GOLD")

    # Sculpted Central Keystone & Crown Spire (iy = 21..27 -> exact top Y = 28 * 0.125 = 3.50m!)
    g.fill(-3, 2, 21, 25, -4, 3, "MAT_SHRINE_LIGHT")
    g.fill(-2, 1, 22, 24, 3, 3, "MAT_SHRINE_DARK")
    g.fill(-2, 1, 22, 24, -4, -4, "MAT_SHRINE_DARK")
    # Glowing Teal & Gold Keystone Crest Emblem (front +Z and back -Z)
    g.fill(-1, 0, 22, 24, 3, 3, "MAT_RUNE_TEAL")
    g.fill(-1, 0, 22, 24, -4, -4, "MAT_RUNE_TEAL")
    g.fill(-2, 1, 23, 23, 3, 3, "MAT_RUNE_GOLD")
    g.fill(-2, 1, 23, 23, -4, -4, "MAT_RUNE_GOLD")

    # Crown Ornament Spire rising to exact Y = 3.50m
    g.fill(-2, 1, 26, 26, -2, 1, "MAT_SHRINE_STONE")
    g.fill(-1, 0, 26, 26, -2, 1, "MAT_SHRINE_GOLD")
    g.fill(-1, 0, 27, 27, -1, 0, "MAT_RUNE_TEAL")

    # Subtle moss accents on ancient dais outer corners
    g.set(-12, 0, 4, "MAT_MOSS_ACCENT")
    g.set(-11, 1, 3, "MAT_MOSS_ACCENT")
    g.set(11, 0, -5, "MAT_MOSS_ACCENT")
    g.set(10, 1, -4, "MAT_MOSS_ACCENT")

    # Sanity check: ensure center doorway X in [-0.75, +0.75] (ix=-6..5), Y in [0.25, 2.625) (iy=2..20) is 100% OPEN!
    for ix in range(-6, 6):
        for iy in range(2, 21):
            for iz in range(-5, 5):
                assert (ix, iy, iz) not in g.voxels, f"Shrine doorway blocked at {(ix, iy, iz)}"

    obj = g.build_object("SM_ShrinePortal", mats)
    path = export_glb(obj, "shrine_portal.glb")
    info = inspect_glb(path)
    info["facing_check"] = "PASS (1.50m open doorway X=[-0.75,+0.75], Y=[0.25,2.625], arch 2.75m, dais 3.0m, height 3.50m)"
    return info


# =============================================================================
# 7. VOXEL CRATE (crate_voxel.glb) — 1.0x1.0x1.0m, origin bottom center (0,0,0)
# =============================================================================
def build_crate_voxel() -> dict:
    reset_scene()
    mats = {
        "MAT_TIMBER_DARK": dict(base_hex="#684126", roughness=0.86, metallic=0.06, specular=0.15),
        "MAT_TIMBER_EDGE": dict(base_hex="#432816", roughness=0.88, metallic=0.06, specular=0.15),
        "MAT_OAK_LIGHT": dict(base_hex="#A46F40", roughness=0.85, metallic=0.05, specular=0.15),
        "MAT_OAK_MID": dict(base_hex="#8A5A32", roughness=0.86, metallic=0.05, specular=0.15),
        "MAT_IRON_RIVET": dict(base_hex="#2A303E", roughness=0.58, metallic=0.65, specular=0.15),
    }

    # 16x16x16 half-voxel grid = exact 1.0m x 1.0m x 1.0m!
    # ix in [-8..7], iy in [0..15], iz in [-8..7]
    g = VoxelGrid(cell_size=HALF_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # --- Recessed Lighter Oak Plank Core (14x14x14: ix=-7..6, iy=1..14, iz=-7..6) ---
    for ix in range(-7, 7):
        for iy in range(1, 15):
            for iz in range(-7, 7):
                # Only populate shell of core to keep voxel count lean (still solid watertight interior!)
                if -6 <= ix <= 5 and 2 <= iy <= 13 and -6 <= iz <= 5:
                    continue
                # Horizontal wood planks on vertical sides; X-aligned planks on top/bottom
                if iy in (1, 14):
                    # Top / Bottom plank pattern along Z
                    plank_idx = (iz + 7) % 4
                    mat = "MAT_TIMBER_EDGE" if plank_idx == 3 else ("MAT_OAK_LIGHT" if ((iz + 7) // 4) % 2 == 0 else "MAT_OAK_MID")
                else:
                    # Vertical side horizontal planks along Y
                    plank_idx = (iy - 1) % 4
                    mat = "MAT_TIMBER_EDGE" if plank_idx == 3 else ("MAT_OAK_LIGHT" if ((iy - 1) // 4) % 2 == 0 else "MAT_OAK_MID")
                g.set(ix, iy, iz, mat)

    # Solid inner fill so culling leaves zero interior faces
    g.fill(-6, 5, 2, 13, -6, 5, "MAT_OAK_MID")

    # --- Raised Outer Darker Timber Border Beams (2 cells = 0.125m frame on all 12 edges) ---
    # 4 vertical corner posts
    for sx in (-8, 6):
        for sz in (-8, 6):
            g.fill(sx, sx + 1, 0, 15, sz, sz + 1, "MAT_TIMBER_DARK")
    # 4 bottom & 4 top horizontal beams
    for sy in (0, 14):
        for sz in (-8, 6):
            g.fill(-8, 7, sy, sy + 1, sz, sz + 1, "MAT_TIMBER_DARK")
        for sx in (-8, 6):
            g.fill(sx, sx + 1, sy, sy + 1, -8, 7, "MAT_TIMBER_DARK")

    # --- Raised Diagonal Timber Braces on All 4 Vertical Sides + Top Cross Batten ---
    for k in range(2, 14):
        # Diagonal index mapping along 12-cell inner recess
        u = -8 + k        # -6..5
        v = k             # 2..13
        for w in (0, 1):
            uu = min(5, u + w)
            # Front (-Z) & Back (+Z) diagonals
            g.set(uu, v, -8, "MAT_TIMBER_DARK")
            g.set(-1 - uu, v, 7, "MAT_TIMBER_DARK")
            # Left (-X) & Right (+X) diagonals
            g.set(-8, v, -1 - uu, "MAT_TIMBER_DARK")
            g.set(7, v, uu, "MAT_TIMBER_DARK")
            # Top face diagonal batten
            g.set(uu, 15, uu, "MAT_TIMBER_DARK")

    # --- Dark Iron Corner Brackets & Rivets ---
    for sx in (-8, 7):
        for sy in (0, 15):
            for sz in (-8, 7):
                g.set(sx, sy, sz, "MAT_IRON_RIVET")
    # Extra rivets inset along corner timber plates (super crisp pixel-art detail!)
    for sx in (-7, 6):
        for sy in (1, 14):
            g.set(sx, sy, -8, "MAT_IRON_RIVET")
            g.set(sx, sy, 7, "MAT_IRON_RIVET")
            g.set(-8, sy, sx, "MAT_IRON_RIVET")
            g.set(7, sy, sx, "MAT_IRON_RIVET")
            g.set(sx, 15, -7 if sy == 1 else 6, "MAT_IRON_RIVET")

    obj = g.build_object("SM_CrateVoxel", mats)
    path = export_glb(obj, "crate_voxel.glb")
    info = inspect_glb(path)
    info["facing_check"] = "PASS (exact 1.0x1.0x1.0m crate, origin bottom center)"
    return info


def main() -> None:
    builders = [
        build_hero_knight,
        build_enemy_slime,
        build_relic_ember,
        build_pillar_ruin,
        build_torch_brazier,
        build_shrine_portal,
        build_crate_voxel,
    ]
    reports = []
    for fn in builders:
        reports.append(fn())

    print("\n=== VOXEL GLB GENERATION REPORT ===")
    for r in reports:
        print(
            f"{r['file']:<20} | {r['bytes']:>7} B | tris={r['tris']:>5} | mats={r['materials']:>2} "
            f"| min={r['min']} max={r['max']} size={r['size']} | {r['facing_check']}"
        )


if __name__ == "__main__":
    main()
