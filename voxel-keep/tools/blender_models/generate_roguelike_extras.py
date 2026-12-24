"""Headless Blender 5.3.1 procedural 3D voxel asset generator for Roguelike Extras:
- enemy_mage.glb   (Arcane Cinder Mage Slime: ~1.125m tall, ~0.875m wide, facing -Z)
- boss_warden.glb  (The Ember Warden Floor 3 Boss: ~2.00m tall, ~1.75m wide, facing -Z)
- spike_trap.glb   (Dungeon Iron Grate Spike Trap: 1.5m x 1.5m baseplate Y:0..0.0625m,
                    9 sharp stepped iron spikes Y:0.0625..0.625m, separate Base & Spikes meshes)

Coordinate Contract (identical to generate_voxel_assets.py):
- All authoring helpers operate in Godot world coordinates (+X Right, +Y Up, -Z Forward).
- VoxelGrid maps Godot (gx, gy, gz) -> Blender (bx, by, bz) = (gx, -gz, gy) (det = +1).
- Exporting with `export_yup=True` maps Blender (bx, by, bz) -> glTF/Godot (gx, gy, gz).
- Canonical Voxel Scale: 1 voxel = 0.125 m (sub-voxel = 0.0625 m / 0.03125 m for sharp tips & grate steps).
- Origins: exact bottom center (0, 0, 0), applied transforms, flat shading, interior-face culling.
"""

import json
import os
import struct
from typing import Dict, List, Optional, Tuple

import bmesh
import bpy

OUTPUT_DIR = "/Users/metaqiang/code/games/voxel-keep/game/assets/models"

VOXEL = 0.125
HALF_VOXEL = 0.0625
QUARTER_VOXEL = 0.03125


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

    def set_sym_x(self, ix: int, iy: int, iz: int, mat_name: str) -> None:
        self.set(ix, iy, iz, mat_name)
        self.set(-1 - ix, iy, iz, mat_name)

    def fill_round_layer(
        self,
        iy: int,
        half_x: int,
        half_z: int,
        corner_cut: int,
        mat_name: str,
        z_shift: int = 0,
    ) -> None:
        """Fills a chamfered octagonal voxel slab centered on X=0 and Z=z_shift."""
        for ix in range(-half_x, half_x):
            dx = max(-ix - 1, ix)
            for iz in range(-half_z + z_shift, half_z + z_shift):
                rz = iz - z_shift
                dz = max(-rz - 1, rz)
                if dx + dz > (half_x + half_z - 2 - corner_cut):
                    continue
                self.voxels[(ix, iy, iz)] = mat_name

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

    def build_object(
        self,
        obj_name: str,
        material_defs: Dict[str, dict],
        greedy_merge: bool = False,
        shared_materials: Optional[Dict[str, bpy.types.Material]] = None,
    ) -> bpy.types.Object:
        used_mat_names = sorted(set(self.voxels.values()))
        mat_index_map: Dict[str, int] = {m: idx for idx, m in enumerate(used_mat_names)}

        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.verify()
        uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]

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

        def emit_quad(corners: List[Tuple[int, int, int]], mat_idx: int) -> None:
            fverts = [get_vert(*pt) for pt in corners]
            try:
                face = bm.faces.new(fverts)
            except ValueError:
                fverts = [
                    bm.verts.new((ox + pt[0] * c, -(oz + pt[2] * c), oy + pt[1] * c))
                    for pt in corners
                ]
                face = bm.faces.new(fverts)
            face.material_index = mat_idx
            face.smooth = False
            for loop, uv in zip(face.loops, uvs):
                loop[uv_layer].uv = uv

        voxels = self.voxels
        if not greedy_merge:
            for (ix, iy, iz), mat_name in voxels.items():
                mat_idx = mat_index_map[mat_name]
                for (dx, dy, dz), corner_fn in self.FACE_SPECS:
                    if (ix + dx, iy + dy, iz + dz) in voxels:
                        continue
                    emit_quad(corner_fn(ix, ix + 1, iy, iy + 1, iz, iz + 1), mat_idx)
        else:
            # Slice-wise greedy 2D rectangular face merging (exact same stepped silhouette, lean tris!)
            # For each face normal direction, collect exposed faces keyed by slice coordinate
            # Normal axis specs: (dx, dy, dz, slice_axis, u_axis, v_axis, corner_builder)
            merge_specs = [
                # +X: slice=ix+1, u=iz, v=iy -> [(s, v0, u1), (s, v0, u0), (s, v1, u0), (s, v1, u1)]
                (1, 0, 0, 0, 2, 1, lambda s, u0, u1, v0, v1: [(s, v0, u1), (s, v0, u0), (s, v1, u0), (s, v1, u1)]),
                # -X: slice=ix, u=iz, v=iy
                (-1, 0, 0, 0, 2, 1, lambda s, u0, u1, v0, v1: [(s, v0, u0), (s, v0, u1), (s, v1, u1), (s, v1, u0)]),
                # +Y: slice=iy+1, u=ix, v=iz
                (0, 1, 0, 1, 0, 2, lambda s, u0, u1, v0, v1: [(u0, s, v1), (u1, s, v1), (u1, s, v0), (u0, s, v0)]),
                # -Y: slice=iy, u=ix, v=iz
                (0, -1, 0, 1, 0, 2, lambda s, u0, u1, v0, v1: [(u0, s, v0), (u1, s, v0), (u1, s, v1), (u0, s, v1)]),
                # +Z: slice=iz+1, u=ix, v=iy
                (0, 0, 1, 2, 0, 1, lambda s, u0, u1, v0, v1: [(u0, v0, s), (u1, v0, s), (u1, v1, s), (u0, v1, s)]),
                # -Z: slice=iz, u=ix, v=iy
                (0, 0, -1, 2, 0, 1, lambda s, u0, u1, v0, v1: [(u1, v0, s), (u0, v0, s), (u0, v1, s), (u1, v1, s)]),
            ]
            for dx, dy, dz, sa, ua, va, rect_fn in merge_specs:
                slices: Dict[int, Dict[Tuple[int, int], int]] = {}
                delta_pos = 1 if (dx + dy + dz) > 0 else 0
                for coord, mat_name in voxels.items():
                    if (coord[0] + dx, coord[1] + dy, coord[2] + dz) in voxels:
                        continue
                    s_val = coord[sa] + delta_pos
                    grid_2d = slices.setdefault(s_val, {})
                    grid_2d[(coord[ua], coord[va])] = mat_index_map[mat_name]

                for s_val, grid_2d in slices.items():
                    visited = set()
                    for (u, v) in sorted(grid_2d.keys()):
                        if (u, v) in visited:
                            continue
                        m_idx = grid_2d[(u, v)]
                        # Expand width along u
                        u1 = u + 1
                        while grid_2d.get((u1, v)) == m_idx and (u1, v) not in visited:
                            u1 += 1
                        # Expand height along v
                        v1 = v + 1
                        while True:
                            if all(grid_2d.get((uu, v1)) == m_idx and (uu, v1) not in visited for uu in range(u, u1)):
                                v1 += 1
                            else:
                                break
                        for uu in range(u, u1):
                            for vv in range(v, v1):
                                visited.add((uu, vv))
                        emit_quad(rect_fn(s_val, u, u1, v, v1), m_idx)

        mesh = bpy.data.meshes.new(obj_name + "_Mesh")
        bm.to_mesh(mesh)
        bm.free()

        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
        mesh.update()

        for mname in used_mat_names:
            if shared_materials is not None and mname in shared_materials:
                mat = shared_materials[mname]
            else:
                mat = create_material(name=mname, **material_defs[mname])
                if shared_materials is not None:
                    shared_materials[mname] = mat
            mesh.materials.append(mat)

        obj = bpy.data.objects.new(obj_name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)
        return obj


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(objs: List[bpy.types.Object], filename: str) -> str:
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    filepath = os.path.join(OUTPUT_DIR, filename)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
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
    mesh_reports = []

    for mesh in gltf.get("meshes", []):
        m_min = [float("inf")] * 3
        m_max = [float("-inf")] * 3
        m_tris = 0
        for prim in mesh.get("primitives", []):
            pos_idx = prim["attributes"]["POSITION"]
            pos_acc = accessors[pos_idx]
            total_verts += pos_acc["count"]
            for i in range(3):
                min_pt[i] = min(min_pt[i], pos_acc["min"][i])
                max_pt[i] = max(max_pt[i], pos_acc["max"][i])
                m_min[i] = min(m_min[i], pos_acc["min"][i])
                m_max[i] = max(m_max[i], pos_acc["max"][i])
            if "indices" in prim:
                idx_acc = accessors[prim["indices"]]
                tris = idx_acc["count"] // 3
            else:
                tris = pos_acc["count"] // 3
            total_tris += tris
            m_tris += tris
        mesh_reports.append({
            "name": mesh.get("name", "?"),
            "tris": m_tris,
            "min": [round(v, 4) for v in m_min],
            "max": [round(v, 4) for v in m_max],
        })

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
        "meshes": mesh_reports,
    }


# =============================================================================
# 1. ARCANE CINDER MAGE SLIME (enemy_mage.glb) — 1.125m tall, 0.875m wide, -Z
# =============================================================================
def build_enemy_mage() -> dict:
    reset_scene()
    mats = {
        "MAT_MAGE_RIM": dict(base_hex="#1A1138", roughness=0.80, metallic=0.08, specular=0.15),
        "MAT_MAGE_BODY": dict(base_hex="#3B207A", roughness=0.72, metallic=0.06, specular=0.18),
        "MAT_MAGE_LIGHT": dict(base_hex="#6138C2", roughness=0.68, metallic=0.08, specular=0.18),
        "MAT_MAGE_HAT_DARK": dict(base_hex="#261452", roughness=0.84, metallic=0.05, specular=0.15),
        "MAT_MAGE_HAT_MID": dict(base_hex="#462594", roughness=0.80, metallic=0.06, specular=0.15),
        "MAT_MAGE_HOOD_SHADOW": dict(base_hex="#0E081C", roughness=0.90, metallic=0.04, specular=0.12),
        "MAT_MAGE_GOLD": dict(base_hex="#F4C430", roughness=0.50, metallic=0.68, specular=0.15),
        "MAT_MAGE_GOLD_DARK": dict(base_hex="#B58016", roughness=0.60, metallic=0.62, specular=0.15),
        "MAT_MAGE_EYE": dict(
            base_hex="#FF52F6", roughness=0.36, metallic=0.0, specular=0.15,
            emission_hex="#F024FF", emission_strength=3.6
        ),
        "MAT_MAGE_RUNE": dict(
            base_hex="#C84CFF", roughness=0.40, metallic=0.0, specular=0.15,
            emission_hex="#B52BFF", emission_strength=2.2
        ),
        "MAT_ORB_CORE": dict(
            base_hex="#FFF5AD", roughness=0.32, metallic=0.0, specular=0.15,
            emission_hex="#FFE866", emission_strength=3.8
        ),
        "MAT_ORB_SHELL": dict(
            base_hex="#FF6A14", roughness=0.42, metallic=0.08, specular=0.15,
            emission_hex="#FF4E00", emission_strength=2.8
        ),
    }

    g = VoxelGrid(cell_size=HALF_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # --- Deep Royal Indigo/Purple Stepped Voxel Body (iy = 0..8, Y = 0..0.5625m) ---
    g.fill_round_layer(0, 6, 6, 2, "MAT_MAGE_RIM")
    g.fill_round_layer(1, 6, 6, 1, "MAT_MAGE_RIM")
    for iy in range(2, 5):
        g.fill_round_layer(iy, 6, 6, 1, "MAT_MAGE_BODY")
    for iy in range(5, 8):
        g.fill_round_layer(iy, 5, 5, 1, "MAT_MAGE_BODY")
    g.fill_round_layer(8, 5, 5, 1, "MAT_MAGE_HOOD_SHADOW")

    # Subtle bright purple highlights along mid body folds
    for ix in (-5, 4):
        g.fill(ix, ix, 3, 4, -3, 2, "MAT_MAGE_LIGHT")
    g.fill(-3, 2, 3, 4, 5, 5, "MAT_MAGE_LIGHT")

    # Ornate golden arcane hem/belt around lower body (iy = 2) with rune pips
    for ix in range(-5, 5):
        g.set(ix, 2, -6, "MAT_MAGE_GOLD_DARK")
        g.set(ix, 2, 5, "MAT_MAGE_GOLD_DARK")
    for iz in range(-5, 5):
        g.set(-6, 2, iz, "MAT_MAGE_GOLD_DARK")
        g.set(5, 2, iz, "MAT_MAGE_GOLD_DARK")
    # Glowing arcane runes along belt front, sides, back
    g.fill(-1, 0, 2, 3, -6, -6, "MAT_MAGE_GOLD")
    g.set(-1, 3, -6, "MAT_MAGE_RUNE")
    g.set(0, 3, -6, "MAT_MAGE_RUNE")
    g.fill(-6, -6, 2, 3, -1, 0, "MAT_MAGE_RUNE")
    g.fill(5, 5, 2, 3, -1, 0, "MAT_MAGE_RUNE")
    g.fill(-1, 0, 2, 3, 5, 5, "MAT_MAGE_RUNE")

    # --- Mysterious Shadowed Face & Glowing Magenta-Violet Eyes facing -Z ---
    # Deep dark recessed shadow mask on front (-Z)
    g.fill(-4, 3, 5, 7, -5, -5, "MAT_MAGE_HOOD_SHADOW")
    # Fierce glowing magenta-violet eyes facing -Z (iz = -5, flush in shadow alcove!)
    g.fill(-3, -2, 6, 7, -5, -5, "MAT_MAGE_EYE")
    g.fill(1, 2, 6, 7, -5, -5, "MAT_MAGE_EYE")
    # Cheek arcane wisps on sides of face
    g.set_sym_x(4, 5, -4, "MAT_MAGE_LIGHT")

    # --- Wide Ornate Pointed Golden-Trimmed Wizard Hat Brim (iy = 9, 0.875m wide/deep) ---
    g.fill_round_layer(9, 7, 7, 2, "MAT_MAGE_HAT_DARK")
    # Crisp antique-gold & bright-gold trim framing the entire outer edge of the wide brim!
    for ix in range(-7, 7):
        for iz in range(-7, 7):
            if (ix, 9, iz) not in g.voxels:
                continue
            is_edge = any(
                (ix + dx, 9, iz + dz) not in g.voxels
                for dx, dz in ((-1, 0), (1, 0), (0, -1), (0, 1))
            )
            if is_edge:
                g.set(ix, 9, iz, "MAT_MAGE_GOLD" if iz <= 0 else "MAT_MAGE_GOLD_DARK")

    # --- Ornate Golden Horned Crown Band & Hat Steeple (iy = 10..17 -> Y = 1.125m!) ---
    g.fill_round_layer(10, 5, 5, 1, "MAT_MAGE_HAT_MID")
    # Golden crown band around hat base (iy = 10)
    for ix in range(-5, 5):
        for iz in range(-5, 5):
            if (ix, 10, iz) not in g.voxels:
                continue
            is_edge = any(
                (ix + dx, 10, iz + dz) not in g.voxels
                for dx, dz in ((-1, 0), (1, 0), (0, -1), (0, 1))
            )
            if is_edge:
                g.set(ix, 10, iz, "MAT_MAGE_GOLD")

    # Golden Horned Crown peaks rising from the front/sides of the hat band (iy = 11..12)
    # Central front crown peak with glowing magenta rune gem
    g.fill(-1, 0, 11, 11, -5, -5, "MAT_MAGE_GOLD")
    g.fill(-1, 0, 12, 12, -5, -5, "MAT_MAGE_GOLD")
    g.set(-1, 11, -5, "MAT_MAGE_RUNE")
    g.set(0, 11, -5, "MAT_MAGE_RUNE")
    # Twin curved golden crown horns flanking left & right (-X/+X)
    g.fill_sym_x(4, 5, 11, 11, -3, -2, "MAT_MAGE_GOLD_DARK")
    g.fill_sym_x(5, 5, 12, 12, -4, -3, "MAT_MAGE_GOLD")
    g.fill_sym_x(5, 5, 13, 13, -4, -4, "MAT_MAGE_GOLD")
    # Rear crown finials
    g.fill_sym_x(3, 4, 11, 11, 3, 4, "MAT_MAGE_GOLD_DARK")

    # Crooked Pointed Stepped Wizard Hat Steeple sweeping gracefully toward +Z (iy = 11..17)
    g.fill_round_layer(11, 4, 4, 1, "MAT_MAGE_HAT_MID", z_shift=0)
    g.fill_round_layer(12, 4, 4, 1, "MAT_MAGE_HAT_DARK", z_shift=0)
    g.fill_round_layer(13, 3, 3, 1, "MAT_MAGE_HAT_MID", z_shift=1)
    g.fill_round_layer(14, 3, 3, 1, "MAT_MAGE_HAT_LIGHT" if False else "MAT_MAGE_HAT_MID", z_shift=1)
    # Golden arcane band around upper steeple (iy = 14)
    g.fill(-2, 1, 14, 14, -1, -1, "MAT_MAGE_GOLD")
    g.fill(-2, 1, 14, 14, 3, 3, "MAT_MAGE_GOLD_DARK")
    g.fill(-3, -3, 14, 14, 0, 2, "MAT_MAGE_GOLD_DARK")
    g.fill(2, 2, 14, 14, 0, 2, "MAT_MAGE_GOLD_DARK")
    # Narrowing crooked tip (iy = 15..17, reaching exact Y = 18 * 0.0625 = 1.125m!)
    g.fill(-2, 1, 15, 15, 0, 3, "MAT_MAGE_HAT_DARK")
    g.fill(-2, 1, 16, 16, 1, 4, "MAT_MAGE_HAT_MID")
    g.fill(-1, 0, 16, 16, 1, 1, "MAT_MAGE_LIGHT")
    g.fill(-1, 0, 17, 17, 3, 5, "MAT_MAGE_LIGHT")

    # --- Floating Glowing Ember Orb hovering just above its crown/front (-Z)! ---
    # Cleanly separated in midair: iy in 14..17 (gap at iy=13 above front crest iy=12),
    # iz in -7..-4 (gap at iz=-3 in front of hat steeple iz >= -2)
    g.fill(-1, 0, 14, 17, -6, -5, "MAT_ORB_SHELL")   # vertical core shell (top Y=1.125m exact!)
    g.fill(-2, 1, 15, 16, -6, -5, "MAT_ORB_SHELL")   # horizontal X facets
    g.fill(-1, 0, 15, 16, -7, -4, "MAT_ORB_SHELL")   # front/back Z facets (-Z = -0.4375m)
    # Expose blazing golden-white core on center front/top/side diamonds so orb radiates hot light!
    g.fill(-1, 0, 15, 16, -7, -7, "MAT_ORB_CORE")    # blazing front face (-Z)
    g.fill(-1, 0, 17, 17, -6, -5, "MAT_ORB_CORE")    # blazing crown tip (+Y)
    g.set(-1, 16, -4, "MAT_ORB_CORE")                # back sparkle (+Z)
    g.set(0, 15, -4, "MAT_ORB_CORE")

    obj = g.build_object("SM_EnemyMage", mats, greedy_merge=True)
    path = export_glb([obj], "enemy_mage.glb")
    info = inspect_glb(path)

    eye_bounds = g.get_material_godot_bounds("MAT_MAGE_EYE")
    orb_bounds = g.get_material_godot_bounds("MAT_ORB_CORE")
    assert eye_bounds[0][2] < 0.0 and eye_bounds[1][2] < 0.0, f"Mage eyes must face -Z: {eye_bounds}"
    assert orb_bounds[0][2] < 0.0 and orb_bounds[1][2] < 0.0, f"Mage ember orb must hover on -Z front: {orb_bounds}"
    assert abs(info["min"][1]) < 1e-4, f"Mage bottom must be at Y=0: {info['min']}"
    info["facing_check"] = (
        f"PASS (eyes Z={eye_bounds[0][2]:.3f}, orb Z={orb_bounds[0][2]:.3f}..{orb_bounds[1][2]:.3f}, "
        f"hat tip Z={info['max'][2]:.3f})"
    )
    return info


# =============================================================================
# 2. THE EMBER WARDEN BOSS (boss_warden.glb) — 2.00m tall, 1.75m wide, facing -Z
# =============================================================================
def build_boss_warden() -> dict:
    reset_scene()
    mats = {
        "MAT_OBSIDIAN_DEEP": dict(base_hex="#131622", roughness=0.80, metallic=0.22, specular=0.15),
        "MAT_OBSIDIAN": dict(base_hex="#202536", roughness=0.72, metallic=0.28, specular=0.15),
        "MAT_OBSIDIAN_EDGE": dict(base_hex="#363E57", roughness=0.64, metallic=0.34, specular=0.16),
        "MAT_IRON_DARK": dict(base_hex="#2B3242", roughness=0.66, metallic=0.60, specular=0.15),
        "MAT_IRON_STEEL": dict(base_hex="#55617A", roughness=0.55, metallic=0.68, specular=0.15),
        "MAT_IRON_BRIGHT": dict(base_hex="#8797B5", roughness=0.48, metallic=0.74, specular=0.15),
        "MAT_GOLD_DARK": dict(base_hex="#A36E14", roughness=0.58, metallic=0.68, specular=0.15),
        "MAT_GOLD": dict(base_hex="#F2BE2C", roughness=0.46, metallic=0.74, specular=0.15),
        "MAT_GOLD_BRIGHT": dict(base_hex="#FFE885", roughness=0.38, metallic=0.76, specular=0.15),
        "MAT_MAGMA_DEEP": dict(
            base_hex="#D93208", roughness=0.48, metallic=0.05, specular=0.15,
            emission_hex="#CC2800", emission_strength=2.2
        ),
        "MAT_MAGMA_HOT": dict(
            base_hex="#FF6A0A", roughness=0.42, metallic=0.0, specular=0.15,
            emission_hex="#FF5600", emission_strength=3.2
        ),
        "MAT_MAGMA_CORE": dict(
            base_hex="#FFF04C", roughness=0.34, metallic=0.0, specular=0.15,
            emission_hex="#FFE024", emission_strength=4.0
        ),
        "MAT_CROWN_GEM": dict(
            base_hex="#FF3024", roughness=0.34, metallic=0.08, specular=0.15,
            emission_hex="#FF2014", emission_strength=3.2
        ),
    }

    g = VoxelGrid(cell_size=HALF_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # --- Massive Obsidian Slime Titan Base & Torso (iy = 0..24) ---
    g.fill_round_layer(0, 11, 10, 3, "MAT_OBSIDIAN_DEEP")
    g.fill_round_layer(1, 11, 10, 2, "MAT_OBSIDIAN_DEEP")
    for iy in range(2, 7):
        g.fill_round_layer(iy, 11, 10, 2, "MAT_OBSIDIAN")
    for iy in range(7, 15):
        g.fill_round_layer(iy, 10, 9, 2, "MAT_OBSIDIAN")
    for iy in range(15, 23):
        g.fill_round_layer(iy, 10, 9, 2, "MAT_OBSIDIAN")
    for iy in range(23, 25):
        g.fill_round_layer(iy, 8, 8, 2, "MAT_OBSIDIAN_DEEP")

    # Faceted obsidian armor edge plates & iron chest harness
    # Heavy forged iron lower skirt plates (front/back/sides)
    g.fill_sym_x(3, 8, 2, 7, -10, -10, "MAT_IRON_DARK")
    g.fill_sym_x(4, 7, 3, 6, -10, -10, "MAT_IRON_STEEL")
    g.fill_sym_x(5, 6, 3, 3, -10, -10, "MAT_GOLD_DARK")
    # Heavy forged iron chest armor flanking the central magma rift
    g.fill_sym_x(3, 8, 15, 17, -10, -9, "MAT_IRON_DARK")
    g.fill_sym_x(4, 7, 15, 16, -10, -10, "MAT_IRON_STEEL")
    g.fill_sym_x(7, 7, 16, 16, -10, -10, "MAT_GOLD")  # chest rivet
    # Obsidian highlight bevel corners along torso flanks
    g.fill_sym_x(8, 9, 7, 14, -8, -7, "MAT_OBSIDIAN_EDGE")
    g.fill_sym_x(8, 9, 7, 14, 6, 7, "MAT_OBSIDIAN_EDGE")

    # --- Glowing Molten Orange Magma Veins & Cracks (All 4 Sides!) ---
    # 1) Front central belly magma rift (below jaw, iy = 2..9)
    g.clear_box(-2, 1, 2, 9, -10, -10)
    g.fill(-2, 1, 2, 9, -9, -9, "MAT_MAGMA_HOT")
    g.fill(-1, 0, 3, 8, -9, -9, "MAT_MAGMA_CORE")
    # Branching front lower magma fissures snaking left & right
    for k, (fx, fy) in enumerate([(2, 7), (3, 6), (4, 5), (5, 4), (6, 3), (7, 2)]):
        g.set_sym_x(fx, fy, -10, "MAT_MAGMA_DEEP")
        if k % 2 == 0:
            g.set_sym_x(fx, fy + 1, -10, "MAT_MAGMA_HOT")
    # Crack lips in obsidian highlight
    g.fill_sym_x(2, 2, 2, 8, -10, -10, "MAT_OBSIDIAN_EDGE")

    # 2) Side flanks (-X and +X) jagged molten magma veins (iy = 2..12)
    side_vein = [
        (0, 2), (0, 3), (-1, 4), (-1, 5), (-2, 6), (-1, 7), (0, 8), (1, 9), (1, 10), (0, 11), (0, 12),
        (2, 4), (3, 5), (3, 6), (-3, 8), (-4, 9),
    ]
    for vz, vy in side_vein:
        x_outer = 10 if vy <= 6 else 9
        # Recessed molten fissure on both +X and -X sides!
        g.set_sym_x(x_outer, vy, vz, "MAT_MAGMA_HOT")
        if (vy + vz) % 3 == 0:
            g.set_sym_x(x_outer, vy, vz, "MAT_MAGMA_CORE")
        g.set_sym_x(x_outer, vy, vz + 1, "MAT_MAGMA_DEEP")

    # 3) Back (+Z) massive volcanic furnace spine & iron ribcage (iy = 3..21, iz = 8..9)
    g.fill(-2, 1, 3, 20, 8, 8, "MAT_MAGMA_HOT")
    g.fill(-1, 0, 4, 19, 8, 8, "MAT_MAGMA_CORE")
    # Clear outer back skin along magma spine so molten glow shines brightly
    g.clear_box(-2, 1, 3, 6, 9, 9)
    # 3 Heavy iron spine-clasp ribs bridging across the glowing magma back furnace!
    for ry in (6, 12, 18):
        g.fill(-6, 5, ry, ry + 1, 9, 9, "MAT_IRON_DARK")
        g.fill(-5, 4, ry + 1, ry + 1, 9, 9, "MAT_IRON_STEEL")
        g.fill(-1, 0, ry, ry + 1, 9, 9, "MAT_GOLD_DARK")
    # Diagonal magma veins radiating out from back spine
    for k in range(4):
        g.set_sym_x(3 + k, 8 + k, 8, "MAT_MAGMA_HOT")
        g.set_sym_x(3 + k, 15 - k, 8, "MAT_MAGMA_DEEP")

    # --- Fierce Armored Jaw / Roaring Magma Maw facing -Z (iy = 10..15, iz = -11..-9) ---
    # Heavy forged iron lower mandible protruding forward to iz = -11
    g.fill(-6, 5, 10, 11, -11, -9, "MAT_IRON_DARK")
    g.fill(-5, 4, 11, 11, -11, -11, "MAT_IRON_STEEL")
    g.fill(-2, 1, 10, 10, -11, -11, "MAT_GOLD_DARK")
    # Deep roaring molten furnace mouth cavity (iy = 12..14)
    g.clear_box(-5, 4, 12, 14, -10, -9)
    g.fill(-5, 4, 12, 14, -8, -8, "MAT_MAGMA_HOT")
    g.fill(-4, 3, 12, 14, -8, -8, "MAT_MAGMA_CORE")
    g.fill(-5, 4, 12, 12, -9, -9, "MAT_MAGMA_DEEP")
    # Side jaw cheeks in iron
    g.fill_sym_x(5, 6, 11, 15, -10, -9, "MAT_IRON_DARK")
    # Jagged interlocking iron/steel fangs framing the roaring magma maw (iz = -11..-10)
    # Bottom fangs pointing up
    for fx in (-5, -2, 1, 4):
        g.fill(fx, fx, 12, 12, -11, -10, "MAT_IRON_BRIGHT")
    # Upper fangs hanging down
    for fx in (-4, -1, 0, 3):
        g.fill(fx, fx, 14, 14, -11, -10, "MAT_IRON_BRIGHT")
    # Upper jaw iron lip
    g.fill(-6, 5, 15, 15, -11, -9, "MAT_IRON_DARK")
    g.fill(-5, 4, 15, 15, -11, -11, "MAT_IRON_STEEL")

    # --- Fierce Glowing Yellow-Orange Pixel Eyes & Heavy Angry Brow facing -Z (iy = 17..22) ---
    # Recessed obsidian eye sockets
    g.fill_sym_x(2, 6, 17, 20, -10, -9, "MAT_OBSIDIAN_DEEP")
    # Blazing glowing orange-yellow eyes (iz = -10, recessed 1 cell under overhanging brow at iz = -11)
    g.fill_sym_x(2, 6, 18, 20, -10, -10, "MAT_MAGMA_HOT")
    g.fill_sym_x(2, 5, 18, 19, -10, -10, "MAT_MAGMA_CORE")
    # Fierce diagonal eye corners (slanted inward for boss glare!)
    g.set_sym_x(6, 18, -10, "MAT_OBSIDIAN_DEEP")
    g.set_sym_x(2, 20, -10, "MAT_OBSIDIAN_DEEP")
    # Heavy overhanging angry V-shaped iron armored brow ridge (iz = -11..-9)
    g.fill(-7, 6, 21, 22, -11, -9, "MAT_IRON_DARK")
    g.fill(-7, 6, 22, 22, -11, -10, "MAT_IRON_STEEL")
    # Angry center V-dip right between the glowing eyes!
    g.fill(-2, 1, 20, 21, -11, -10, "MAT_IRON_DARK")
    g.fill(-1, 0, 19, 20, -11, -11, "MAT_IRON_STEEL")
    g.fill(-1, 0, 21, 22, -11, -11, "MAT_GOLD")  # Golden forehead helm crest

    # --- Heavy Forged Iron Shoulder Pauldrons (iy = 13..25, exact width 1.75m -> ix = -14..13!) ---
    # Glowing ember furnace vents tucked beneath each pauldron
    g.fill_sym_x(10, 12, 13, 13, -3, 2, "MAT_MAGMA_HOT")
    g.fill_sym_x(10, 11, 13, 13, -2, 1, "MAT_MAGMA_CORE")
    # Lower tiered iron pauldron guard skirt (iy = 14..16, ix = 9..13 -> ±0.875m!)
    g.fill_sym_x(9, 13, 14, 15, -5, 4, "MAT_IRON_DARK")
    g.fill_sym_x(10, 13, 14, 14, -5, 4, "MAT_GOLD_DARK")  # Antique gold lower edge trim
    # Main massive stepped steel pauldron body (iy = 16..21, chamfered front/back)
    g.fill_sym_x(9, 13, 16, 19, -6, 5, "MAT_IRON_STEEL")
    g.fill_sym_x(9, 12, 20, 21, -5, 4, "MAT_IRON_STEEL")
    g.fill_sym_x(9, 11, 22, 22, -4, 3, "MAT_IRON_BRIGHT")
    # Crisp chamfer & outer golden trim ridges on pauldrons
    g.clear_box(13, 13, 16, 19, -6, -6)
    g.clear_box(13, 13, 16, 19, 5, 5)
    g.clear_box(-14, -14, 16, 19, -6, -6)
    g.clear_box(-14, -14, 16, 19, 5, 5)
    # Bold gold pauldron crest stripe & front/outer bevel highlights
    g.fill_sym_x(13, 13, 16, 18, -3, 2, "MAT_GOLD")
    g.fill_sym_x(12, 12, 19, 20, -4, 3, "MAT_IRON_BRIGHT")
    g.fill_sym_x(10, 12, 16, 18, -6, -6, "MAT_IRON_BRIGHT")
    # Twin forged iron shoulder spikes rising atop each pauldron (iy = 23..25)
    g.fill_sym_x(10, 11, 23, 24, -3, -2, "MAT_IRON_STEEL")
    g.fill_sym_x(11, 11, 25, 25, -3, -2, "MAT_IRON_BRIGHT")
    g.fill_sym_x(10, 11, 23, 24, 1, 2, "MAT_IRON_STEEL")
    g.fill_sym_x(11, 11, 25, 25, 1, 2, "MAT_IRON_BRIGHT")

    # --- Tall Jagged Golden King's Crown (iy = 24..31 -> exact Y_max = 32*0.0625 = 2.000m!) ---
    # Glowing volcanic magma caldera inside the top of the obsidian head under the crown
    g.fill(-5, 4, 24, 25, -5, 4, "MAT_MAGMA_HOT")
    g.fill(-3, 2, 25, 25, -3, 2, "MAT_MAGMA_CORE")

    # Heavy stepped golden crown circlet ring (iy = 24..26)
    for iy in (24, 25, 26):
        mat_c = "MAT_GOLD_DARK" if iy == 24 else ("MAT_GOLD" if iy == 25 else "MAT_GOLD_BRIGHT")
        for ix in range(-8, 8):
            for iz in range(-8, 8):
                dx = max(-ix - 1, ix)
                dz = max(-iz - 1, iz)
                if dx + dz > 13:
                    continue
                if dx >= 6 or dz >= 6:
                    g.set(ix, iy, iz, mat_c)

    # Glowing crimson ember rubies mounted around the golden crown band!
    g.fill(-1, 0, 25, 26, -8, -8, "MAT_CROWN_GEM")   # Front jewel (-Z)
    g.fill(-1, 0, 25, 26, 7, 7, "MAT_CROWN_GEM")     # Back jewel (+Z)
    g.fill(-8, -8, 25, 26, -1, 0, "MAT_CROWN_GEM")   # Left jewel (-X)
    g.fill(7, 7, 25, 26, -1, 0, "MAT_CROWN_GEM")     # Right jewel (+X)

    # 7 Towering Jagged Golden Crown Spires!
    # 1) Central royal front spire stepping up to EXACT iy = 31 (Y = 2.000m!)
    g.fill(-2, 1, 27, 28, -8, -7, "MAT_GOLD")
    g.fill(-1, 0, 29, 30, -8, -7, "MAT_GOLD")
    g.fill(-1, 0, 31, 31, -8, -8, "MAT_GOLD_BRIGHT")
    g.fill(-1, 0, 28, 29, -8, -8, "MAT_GOLD_BRIGHT")
    # 2) Two dramatic front-corner jagged spires (iy = 27..30)
    g.fill_sym_x(5, 7, 27, 28, -8, -6, "MAT_GOLD")
    g.fill_sym_x(6, 7, 29, 29, -8, -7, "MAT_GOLD")
    g.fill_sym_x(7, 7, 30, 30, -8, -7, "MAT_GOLD_BRIGHT")
    # 3) Two mid-side jagged spires (iy = 27..29)
    g.fill_sym_x(6, 7, 27, 28, -1, 0, "MAT_GOLD")
    g.fill_sym_x(7, 7, 29, 29, -1, 0, "MAT_GOLD_BRIGHT")
    # 4) Two rear-corner jagged spires (iy = 27..29)
    g.fill_sym_x(5, 6, 27, 28, 5, 7, "MAT_GOLD_DARK")
    g.fill_sym_x(6, 6, 29, 29, 6, 7, "MAT_GOLD")
    # Central rear crown point (iy = 27..28)
    g.fill(-1, 0, 27, 28, 6, 7, "MAT_GOLD")

    obj = g.build_object("SM_BossWarden", mats, greedy_merge=True)
    path = export_glb([obj], "boss_warden.glb")
    info = inspect_glb(path)

    eye_bounds = g.get_material_godot_bounds("MAT_MAGMA_CORE")
    assert info["size"][0] == 1.75, f"Boss width should be 1.75m, got {info['size'][0]}"
    assert info["size"][1] == 2.0, f"Boss height should be 2.00m, got {info['size'][1]}"
    assert abs(info["min"][1]) < 1e-4, f"Boss bottom must be Y=0, got {info['min'][1]}"
    assert info["min"][2] < -0.60, f"Boss armored jaw/brow must protrude toward -Z, got {info['min'][2]}"
    info["facing_check"] = (
        f"PASS (jaw/brow front Z={info['min'][2]:.3f}, back spine Z={info['max'][2]:.3f}, "
        f"pauldrons X={info['min'][0]:.3f}..{info['max'][0]:.3f})"
    )
    return info


# =============================================================================
# 3. DUNGEON SPIKE TRAP (spike_trap.glb) — 1.5m x 1.5m baseplate Y:0..0.0625m,
#    9 sharp stepped iron spikes rising cleanly Y:0.0625..0.625m, origin (0,0,0)
# =============================================================================
def build_spike_trap() -> dict:
    reset_scene()
    mats = {
        "MAT_GRATE_PIT": dict(base_hex="#0E111A", roughness=0.90, metallic=0.20, specular=0.12),
        "MAT_IRON_FRAME": dict(base_hex="#262C3C", roughness=0.72, metallic=0.60, specular=0.15),
        "MAT_IRON_BAR": dict(base_hex="#3A4359", roughness=0.64, metallic=0.66, specular=0.15),
        "MAT_IRON_BEVEL": dict(base_hex="#586580", roughness=0.56, metallic=0.72, specular=0.15),
        "MAT_BOLT_BRONZE": dict(base_hex="#B88224", roughness=0.52, metallic=0.70, specular=0.15),
        "MAT_SPIKE_BASE": dict(base_hex="#2E3547", roughness=0.62, metallic=0.68, specular=0.15),
        "MAT_SPIKE_SHAFT": dict(base_hex="#697794", roughness=0.50, metallic=0.76, specular=0.16),
        "MAT_SPIKE_EDGE": dict(base_hex="#A7B6D0", roughness=0.42, metallic=0.80, specular=0.18),
        "MAT_SPIKE_TIP": dict(base_hex="#DCE6F7", roughness=0.34, metallic=0.84, specular=0.20),
    }

    shared_mats: Dict[str, bpy.types.Material] = {}

    # 3x3 spike grid centers in QUARTER_VOXEL (0.03125m) coords across [-24..23] (= 1.500m exact!):
    # Centers at -16 (-0.50m), 0 (0.00m), +16 (+0.50m) -> pairs (-17,-16), (-1,0), (15,16)
    spike_pairs = [(-17, -16), (-1, 0), (15, 16)]

    # --- Mesh 1: SM_SpikeTrapBase (exact 1.5m x 1.5m, Y: 0.0000..0.0625m) ---
    base = VoxelGrid(cell_size=QUARTER_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    # Solid recessed dark under-plate at iy = 0 (Y: 0.0..0.03125m)
    base.fill(-24, 23, 0, 0, -24, 23, "MAT_GRATE_PIT")

    # Stepped raised dark iron grate lattice at iy = 1 (Y: 0.03125..0.0625m)
    # 1) Heavy outer bolted iron frame (3 cells = 0.09375m rim all around)
    for ix in range(-24, 24):
        for iz in range(-24, 24):
            ax = max(-ix - 1, ix)
            az = max(-iz - 1, iz)
            if ax >= 21 or az >= 21:
                if ax == 23 or az == 23:
                    base.set(ix, 1, iz, "MAT_IRON_FRAME")
                elif ax == 21 or az == 21:
                    base.set(ix, 1, iz, "MAT_IRON_BEVEL")
                else:
                    base.set(ix, 1, iz, "MAT_IRON_BAR")

    # 2) Crisscrossing dark iron grate structural ribs between the 3x3 spike bays!
    # Main divider beams at x/z in [-9..-8] and [7..8]
    for bar_lo, bar_hi in [(-9, -8), (7, 8)]:
        base.fill(bar_lo, bar_hi, 1, 1, -21, 20, "MAT_IRON_BAR")
        base.fill(-21, 20, 1, 1, bar_lo, bar_hi, "MAT_IRON_BAR")
    # Secondary thin iron cross-slats passing right through spike socket axes
    for p0, p1 in spike_pairs:
        base.fill(p0, p1, 1, 1, -21, 20, "MAT_IRON_FRAME")
        base.fill(-21, 20, 1, 1, p0, p1, "MAT_IRON_FRAME")

    # 3) 9 Reinforced octagonal iron spike collars surrounding recessed dark spike sockets!
    for cx0, cx1 in spike_pairs:
        for cz0, cz1 in spike_pairs:
            # Outer reinforced collar ring (8x8 chamfered)
            for ix in range(cx0 - 3, cx1 + 4):
                for iz in range(cz0 - 3, cz1 + 4):
                    dx = 0 if cx0 <= ix <= cx1 else (cx0 - ix if ix < cx0 else ix - cx1)
                    dz = 0 if cz0 <= iz <= cz1 else (cz0 - iz if iz < cz0 else iz - cz1)
                    if dx + dz <= 5:
                        base.set(ix, 1, iz, "MAT_IRON_BEVEL" if (dx == 3 or dz == 3) else "MAT_IRON_BAR")
            # Carve open dark 6x6 chamfered socket hole in iy = 1 so spikes emerge straight from the grate!
            for ix in range(cx0 - 2, cx1 + 3):
                for iz in range(cz0 - 2, cz1 + 3):
                    dx = 0 if cx0 <= ix <= cx1 else (cx0 - ix if ix < cx0 else ix - cx1)
                    dz = 0 if cz0 <= iz <= cz1 else (cz0 - iz if iz < cz0 else iz - cz1)
                    if dx + dz <= 3:
                        base.clear(ix, 1, iz)

    # 4) Four antique bronze corner anchor bolts (strictly inside Y: 0..0.0625m!)
    for bx in (-23, 21):
        for bz in (-23, 21):
            base.fill(bx, bx + 1, 1, 1, bz, bz + 1, "MAT_BOLT_BRONZE")

    # --- Mesh 2: SM_SpikeTrapSpikes (9 sharp stepped iron spikes, Y: 0.0625..0.6250m) ---
    # iy = 2..19 at QUARTER_VOXEL (0.03125m) -> exact Y: [0.0625, 0.6250] m!
    spikes = VoxelGrid(cell_size=QUARTER_VOXEL, origin_offset=(0.0, 0.0, 0.0))

    for cx0, cx1 in spike_pairs:
        for cz0, cz1 in spike_pairs:
            # Tier 1: Heavy octagonal forged iron spike base collar (iy = 2..4, 6x6 chamfered)
            for iy in range(2, 5):
                for ix in range(cx0 - 2, cx1 + 3):
                    for iz in range(cz0 - 2, cz1 + 3):
                        dx = 0 if cx0 <= ix <= cx1 else (cx0 - ix if ix < cx0 else ix - cx1)
                        dz = 0 if cz0 <= iz <= cz1 else (cz0 - iz if iz < cz0 else iz - cz1)
                        if dx + dz <= 3:
                            spikes.set(ix, iy, iz, "MAT_SPIKE_BASE")

            # Tier 2: Squared 4x4 forged steel lower blade (iy = 5..8)
            spikes.fill(cx0 - 1, cx1 + 1, 5, 8, cz0 - 1, cz1 + 1, "MAT_SPIKE_SHAFT")
            # Highlight cutting ridge on -X/-Z leading corners
            spikes.fill(cx0 - 1, cx0 - 1, 5, 8, cz0 - 1, cz0 - 1, "MAT_SPIKE_EDGE")
            spikes.fill(cx1 + 1, cx1 + 1, 5, 8, cz1 + 1, cz1 + 1, "MAT_SPIKE_EDGE")

            # Tier 3: Cross-fluted honed steel mid blade (iy = 9..13, 4x4 minus 4 corners!)
            for iy in range(9, 14):
                for ix in range(cx0 - 1, cx1 + 2):
                    for iz in range(cz0 - 1, cz1 + 2):
                        dx = 0 if cx0 <= ix <= cx1 else 1
                        dz = 0 if cz0 <= iz <= cz1 else 1
                        if dx + dz <= 1:
                            mat_s = "MAT_SPIKE_EDGE" if (iy >= 11 or dx + dz == 1) else "MAT_SPIKE_SHAFT"
                            spikes.set(ix, iy, iz, mat_s)

            # Tier 4: Razor-sharp 2x2 gleaming steel upper tip (iy = 14..19 -> exact Y = 0.625m!)
            spikes.fill(cx0, cx1, 14, 16, cz0, cz1, "MAT_SPIKE_EDGE")
            spikes.fill(cx0, cx1, 17, 19, cz0, cz1, "MAT_SPIKE_TIP")

    obj_base = base.build_object("SM_SpikeTrapBase", mats, greedy_merge=True, shared_materials=shared_mats)
    obj_spikes = spikes.build_object("SM_SpikeTrapSpikes", mats, greedy_merge=True, shared_materials=shared_mats)

    path = export_glb([obj_base, obj_spikes], "spike_trap.glb")
    info = inspect_glb(path)

    assert info["size"] == [1.5, 0.625, 1.5], f"Spike trap expected [1.5, 0.625, 1.5], got {info['size']}"
    assert abs(info["min"][1]) < 1e-4, f"Spike trap bottom must be Y=0, got {info['min'][1]}"
    base_m = next(m for m in info["meshes"] if "Base" in m["name"])
    spikes_m = next(m for m in info["meshes"] if "Spikes" in m["name"])
    assert base_m["min"][1] == 0.0 and base_m["max"][1] == 0.0625, f"Baseplate Y mismatch: {base_m}"
    assert spikes_m["min"][1] == 0.0625 and spikes_m["max"][1] == 0.625, f"Spikes Y mismatch: {spikes_m}"
    info["facing_check"] = (
        f"PASS (Base Y={base_m['min'][1]}..{base_m['max'][1]}m [{base_m['tris']} tris], "
        f"9 Spikes Y={spikes_m['min'][1]}..{spikes_m['max'][1]}m [{spikes_m['tris']} tris])"
    )
    return info


def main() -> None:
    builders = [
        build_enemy_mage,
        build_boss_warden,
        build_spike_trap,
    ]
    reports = [fn() for fn in builders]

    print("\n=== ROGUELIKE EXTRAS GLB GENERATION REPORT ===")
    for r in reports:
        print(
            f"{r['file']:<20} | {r['bytes']:>7} B | tris={r['tris']:>5} | mats={r['materials']:>2} "
            f"| min={r['min']} max={r['max']} size={r['size']} | {r['facing_check']}"
        )


if __name__ == "__main__":
    main()
