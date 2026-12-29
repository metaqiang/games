"""
Blender 5.3 Headless Stylized 3D Diorama Asset Generator for Borrowed Moonlight (借月).
Generates cleanly pivoted (+Y up in GLTF, foot at Y=0, 1m = 1 grid tile) multi-material
GLB assets for all gameplay entities and island background monuments.
"""
import math
import os
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector, Matrix

OUT_DIR = Path(__file__).resolve().parents[1] / "game/assets/models"
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.45, metallic=0.0, emission=None, emission_strength=0.0, alpha=1.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 0.999:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "HASHED"
    return mat


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(pow(int(h[i:i+2], 16) / 255.0, 2.2) for i in (0, 2, 4))


def set_smooth(obj):
    if obj.type != "MESH":
        return
    for poly in obj.data.polygons:
        poly.use_smooth = True


def add_bevel(obj, width=0.03, segments=2):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def export_glb(filename):
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )
    print(f"Exported {path}")


def create_box(name, size, loc, mat, bevel=0.03, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        add_bevel(obj, bevel, 2)
    obj.data.materials.append(mat)
    return obj


def create_sphere(name, radius, loc, mat, scale=(1, 1, 1), segs=24, rings=16, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    set_smooth(obj)
    obj.data.materials.append(mat)
    return obj


def create_cyl(name, radius, depth, loc, mat, verts=20, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0:
        add_bevel(obj, bevel, 2)
    set_smooth(obj)
    obj.data.materials.append(mat)
    return obj


# ==============================================================================
# 1. SPRING BUD HERO (Pearl-shelled water-sprout spirit)
# ==============================================================================
def build_spring_bud():
    clear_scene()
    m_pearl = make_mat("PearlBody", hex_rgb("#f5f7ff"), roughness=0.28, emission=hex_rgb("#dbeeff"), emission_strength=0.08)
    m_aqua = make_mat("AquaFoot", hex_rgb("#4de2d0"), roughness=0.35, emission=hex_rgb("#35d6c5"), emission_strength=0.14)
    m_eye = make_mat("InkEye", hex_rgb("#111b36"), roughness=0.12)
    m_shine = make_mat("EyeShine", hex_rgb("#ffffff"), roughness=0.05, emission=hex_rgb("#ffffff"), emission_strength=1.2)
    m_blush = make_mat("RosyBlush", hex_rgb("#ff9fb2"), roughness=0.55)
    m_leaf_a = make_mat("LeafLight", hex_rgb("#54ec9a"), roughness=0.35, emission=hex_rgb("#2ed687"), emission_strength=0.22)
    m_leaf_b = make_mat("LeafDark", hex_rgb("#28b97c"), roughness=0.38, emission=hex_rgb("#1c9967"), emission_strength=0.15)
    m_stem = make_mat("Stem", hex_rgb("#2d9468"), roughness=0.45)
    m_collar = make_mat("GoldCollar", hex_rgb("#ffd670"), roughness=0.28, metallic=0.65, emission=hex_rgb("#ffbe45"), emission_strength=0.18)

    # Note: In Blender Z is up -> exported with export_yup=True maps Blender (X, Y, Z) -> Godot (X, Z, -Y).
    # So facing -Y in Blender faces +Z in Godot!
    # Feet
    create_sphere("FootL", 0.115, (-0.13, -0.02, 0.085), m_aqua, scale=(0.95, 1.25, 0.72))
    create_sphere("FootR", 0.115, (0.13, -0.02, 0.085), m_aqua, scale=(0.95, 1.25, 0.72))

    # Plump pearl shell body (slightly wider near bottom, cute teardrop bean)
    body = create_sphere("Body", 0.30, (0.0, 0.0, 0.39), m_pearl, scale=(1.04, 0.98, 1.06), segs=28, rings=20)
    # Soft scalloped aqua mantle collar near base
    create_cyl("Collar", 0.24, 0.055, (0.0, 0.0, 0.175), m_aqua, verts=24, bevel=0.018)
    create_cyl("GoldTrim", 0.12, 0.04, (0.0, 0.0, 0.69), m_collar, verts=20, bevel=0.01)

    # Side paddle fins
    create_sphere("FinL", 0.11, (-0.31, -0.01, 0.36), m_aqua, scale=(0.55, 0.78, 1.15), rot=(0.0, 0.32, 0.0))
    create_sphere("FinR", 0.11, (0.31, -0.01, 0.36), m_aqua, scale=(0.55, 0.78, 1.15), rot=(0.0, -0.32, 0.0))

    # Face (facing -Y in Blender -> +Z in Godot)
    create_sphere("EyeL", 0.052, (-0.115, -0.275, 0.43), m_eye, scale=(0.88, 0.55, 1.12), segs=16, rings=12)
    create_sphere("EyeR", 0.052, (0.115, -0.275, 0.43), m_eye, scale=(0.88, 0.55, 1.12), segs=16, rings=12)
    create_sphere("ShineL", 0.018, (-0.098, -0.302, 0.452), m_shine, segs=10, rings=8)
    create_sphere("ShineR", 0.018, (0.132, -0.302, 0.452), m_shine, segs=10, rings=8)
    create_sphere("BlushL", 0.045, (-0.185, -0.245, 0.355), m_blush, scale=(1.1, 0.45, 0.7), segs=12, rings=8)
    create_sphere("BlushR", 0.045, (0.185, -0.245, 0.355), m_blush, scale=(1.1, 0.45, 0.7), segs=12, rings=8)

    # Head sprout stem + twin swaying leaves
    create_cyl("Stem", 0.028, 0.14, (0.0, 0.0, 0.76), m_stem, verts=12)
    create_sphere("LeafL", 0.13, (-0.12, 0.0, 0.87), m_leaf_a, scale=(1.35, 0.72, 0.35), rot=(0.15, 0.42, 0.25))
    create_sphere("LeafR", 0.115, (0.11, 0.02, 0.85), m_leaf_b, scale=(1.25, 0.68, 0.33), rot=(-0.12, -0.48, -0.2))

    export_glb("spring_bud.glb")


# ==============================================================================
# 2. WATER CRYSTAL (Faceted translucent aqua cube + raised droplet emblem)
# ==============================================================================
def build_water_crystal():
    clear_scene()
    m_shell = make_mat("WaterShell", hex_rgb("#1fd3cc"), roughness=0.14, metallic=0.05, emission=hex_rgb("#13a8b8"), emission_strength=0.35)
    m_core = make_mat("WaterCore", hex_rgb("#a8fff6"), roughness=0.08, emission=hex_rgb("#6efaf0"), emission_strength=1.45)
    m_trim = make_mat("WaterTrim", hex_rgb("#0b5d74"), roughness=0.32, metallic=0.35)
    m_seal = make_mat("WaterSeal", hex_rgb("#f5ffff"), roughness=0.18, emission=hex_rgb("#b8fff9"), emission_strength=0.85)

    # Outer jewel-cut beveled crystal block (0.84m x 0.84m x 0.84m)
    create_box("CrystalShell", (0.84, 0.84, 0.84), (0, 0, 0.43), m_shell, bevel=0.095)
    # Recessed dark teal base plinth for crisp ground contact
    create_box("CrystalBase", (0.86, 0.86, 0.09), (0, 0, 0.045), m_trim, bevel=0.02)
    # Inner glowing crystal octahedron core
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.25, location=(0, 0, 0.44))
    core = bpy.context.active_object
    core.name = "CrystalCore"
    core.data.materials.append(m_core)

    # Sculpted droplet crest on top face (z = 0.86)
    create_sphere("DropletRound", 0.165, (0, 0.045, 0.855), m_seal, scale=(1.0, 1.0, 0.28), segs=20, rings=12)
    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.145, radius2=0.01, depth=0.24, location=(0, -0.095, 0.86), rotation=(math.pi * 0.5, 0, 0))
    tip = bpy.context.active_object
    tip.name = "DropletTip"
    tip.scale = (1.0, 0.28, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    set_smooth(tip)
    tip.data.materials.append(m_seal)

    export_glb("water_crystal.glb")


# ==============================================================================
# 3. FIRE CUBE (Ornate coral-magma enamel crate + sculpted flame crest)
# ==============================================================================
def build_fire_cube():
    clear_scene()
    m_enamel = make_mat("FireEnamel", hex_rgb("#e84b3c"), roughness=0.28, metallic=0.08, emission=hex_rgb("#ff542e"), emission_strength=0.45)
    m_bronze = make_mat("FireBronze", hex_rgb("#5e2433"), roughness=0.38, metallic=0.45)
    m_ember = make_mat("FireEmber", hex_rgb("#ffbe55"), roughness=0.2, emission=hex_rgb("#ff8a30"), emission_strength=1.55)
    m_seal = make_mat("FireSeal", hex_rgb("#fff6da"), roughness=0.22, emission=hex_rgb("#ffe08a"), emission_strength=0.95)

    # Main beveled enamel body
    create_box("FireBody", (0.84, 0.84, 0.84), (0, 0, 0.43), m_enamel, bevel=0.08)
    # Dark bronze base plinth & 4 corner pillars
    create_box("FireBase", (0.87, 0.87, 0.09), (0, 0, 0.045), m_bronze, bevel=0.02)
    for sx in (-0.37, 0.37):
        for sy in (-0.37, 0.37):
            create_box(f"Corner_{sx}_{sy}", (0.14, 0.14, 0.82), (sx, sy, 0.42), m_bronze, bevel=0.025)
    # Glowing side ember bars
    create_box("EmberBandX", (0.86, 0.38, 0.14), (0, 0, 0.43), m_ember, bevel=0.025)
    create_box("EmberBandY", (0.38, 0.86, 0.14), (0, 0, 0.43), m_ember, bevel=0.025)

    # Sculpted flame crest on top (z = 0.86)
    create_sphere("FlameBase", 0.16, (0, 0.045, 0.855), m_seal, scale=(1.08, 0.95, 0.28), segs=18, rings=10)
    for idx, (ox, oy, rad, d) in enumerate([
        (0.0, -0.09, 0.125, 0.24),
        (-0.11, -0.03, 0.085, 0.18),
        (0.11, -0.02, 0.085, 0.17),
    ]):
        bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=rad, radius2=0.01, depth=d, location=(ox, oy, 0.86), rotation=(math.pi * 0.5, 0, ox * 1.4))
        fl = bpy.context.active_object
        fl.name = f"FlameTip_{idx}"
        fl.scale = (1.0, 0.28, 1.0)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        set_smooth(fl)
        fl.data.materials.append(m_seal)

    export_glb("fire_cube.glb")


# ==============================================================================
# 4. CRACKED BASALT ROCK (Octagonal obsidian pillar with amber magma fissures)
# ==============================================================================
def build_basalt_rock():
    clear_scene()
    m_dark = make_mat("BasaltDark", hex_rgb("#352744"), roughness=0.78)
    m_mid = make_mat("BasaltMid", hex_rgb("#684f69"), roughness=0.68)
    m_cap = make_mat("BasaltCap", hex_rgb("#c78566"), roughness=0.55)
    m_crack = make_mat("MagmaCrack", hex_rgb("#ffae4f"), roughness=0.25, emission=hex_rgb("#ff7b29"), emission_strength=1.2)

    # Octagonal stepped basalt boulder
    create_cyl("RockLower", 0.46, 0.28, (0, 0, 0.14), m_dark, verts=8, rot=(0, 0, math.pi / 8.0), bevel=0.03)
    create_cyl("RockMid", 0.44, 0.48, (0, 0, 0.49), m_mid, verts=8, rot=(0, 0, math.pi / 8.0), bevel=0.045)
    create_cyl("RockCap", 0.37, 0.16, (0, 0, 0.78), m_cap, verts=8, rot=(0, 0, math.pi / 8.0), bevel=0.04)

    # Glowing X-shaped fissure veins across the top & upper sides
    create_box("Crack1", (0.58, 0.055, 0.42), (0.02, 0.0, 0.68), m_crack, bevel=0.01, rot=(0, 0, 0.62))
    create_box("Crack2", (0.52, 0.05, 0.38), (-0.04, 0.02, 0.68), m_crack, bevel=0.01, rot=(0, 0, -0.78))

    export_glb("basalt_rock.glb")


# ==============================================================================
# 5. BRASS SPARK BOMB (Iron sphere + gold star studs + brass fuse cap & spark)
# ==============================================================================
def build_brass_bomb():
    clear_scene()
    m_iron = make_mat("BombIron", hex_rgb("#26223d"), roughness=0.35, metallic=0.65)
    m_brass = make_mat("BombBrass", hex_rgb("#f5ba4b"), roughness=0.25, metallic=0.82, emission=hex_rgb("#d68824"), emission_strength=0.15)
    m_fuse = make_mat("BombFuse", hex_rgb("#d6b58a"), roughness=0.82)
    m_spark = make_mat("BombSpark", hex_rgb("#fff6b5"), roughness=0.05, emission=hex_rgb("#ffaa33"), emission_strength=3.2)

    # Base ring collar
    create_cyl("BombCollar", 0.29, 0.08, (0, 0, 0.04), m_brass, verts=20, bevel=0.015)
    # Main iron orb
    create_sphere("BombSphere", 0.36, (0, 0, 0.40), m_iron, segs=26, rings=18)
    # Brass equator band
    create_cyl("BombBand", 0.375, 0.075, (0, 0, 0.40), m_brass, verts=24, bevel=0.015)
    # Brass crown neck
    create_cyl("BombCap", 0.14, 0.14, (0, 0, 0.74), m_brass, verts=16, bevel=0.02)
    # Curved stub fuse + glowing spark star
    create_cyl("Fuse", 0.032, 0.16, (0.04, 0.0, 0.86), m_fuse, verts=10, rot=(0, 0.45, 0))
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.085, location=(0.095, 0.0, 0.94))
    spark = bpy.context.active_object
    spark.name = "SparkCore"
    spark.data.materials.append(m_spark)

    export_glb("brass_bomb.glb")


# ==============================================================================
# 6. MIRROR GEM (Ornamental octagonal plinth + hovering bi-color crystal prism)
# ==============================================================================
def build_mirror_gem():
    clear_scene()
    m_plinth = make_mat("MirrorPlinth", hex_rgb("#2e245f"), roughness=0.35, metallic=0.4)
    m_rim = make_mat("MirrorRim", hex_rgb("#e8ddff"), roughness=0.15, metallic=0.75, emission=hex_rgb("#d0bfff"), emission_strength=0.45)
    m_violet = make_mat("MirrorViolet", hex_rgb("#b58fff"), roughness=0.1, emission=hex_rgb("#9c72ff"), emission_strength=0.85)
    m_aqua = make_mat("MirrorAqua", hex_rgb("#7ff5e0"), roughness=0.1, emission=hex_rgb("#48e5d0"), emission_strength=0.85)

    create_cyl("Plinth", 0.34, 0.055, (0, 0, 0.028), m_plinth, verts=8, rot=(0, 0, math.pi / 8.0), bevel=0.012)
    create_cyl("PlinthRim", 0.36, 0.022, (0, 0, 0.055), m_rim, verts=8, rot=(0, 0, math.pi / 8.0))

    # Hovering diamond halves
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.22, radius2=0.0, depth=0.30, location=(0, 0, 0.35))
    top_p = bpy.context.active_object
    top_p.name = "PrismTop"
    top_p.data.materials.append(m_aqua)

    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.22, radius2=0.0, depth=0.24, location=(0, 0, 0.18), rotation=(math.pi, 0, 0))
    bot_p = bpy.context.active_object
    bot_p.name = "PrismBot"
    bot_p.data.materials.append(m_violet)

    export_glb("mirror_gem.glb")


# ==============================================================================
# 7. PORTAL RING PEDESTAL (Ornate runic stone & amethyst collar)
# ==============================================================================
def build_portal_ring():
    clear_scene()
    m_ring = make_mat("PortalFrame", hex_rgb("#4c3991"), roughness=0.32, metallic=0.35, emission=hex_rgb("#6d52d6"), emission_strength=0.35)
    m_gold = make_mat("PortalRune", hex_rgb("#eedcff"), roughness=0.2, metallic=0.65, emission=hex_rgb("#c9a8ff"), emission_strength=0.95)

    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.40,
        minor_radius=0.052,
        major_segments=32,
        minor_segments=12,
        location=(0, 0, 0.042),
    )
    tor = bpy.context.active_object
    tor.name = "PortalTorus"
    tor.scale = (1.0, 1.0, 0.65)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    set_smooth(tor)
    tor.data.materials.append(m_ring)

    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        create_box(f"Stud_{k}", (0.09, 0.09, 0.07), (math.cos(ang) * 0.40, math.sin(ang) * 0.40, 0.05), m_gold, bevel=0.018, rot=(0, 0, ang))

    export_glb("portal_ring.glb")


if __name__ == "__main__":
    build_spring_bud()
    build_water_crystal()
    build_fire_cube()
    build_basalt_rock()
    build_brass_bomb()
    build_mirror_gem()
    build_portal_ring()
    print("ALL 7 STYLIZED DIORAMA MODELS GENERATED SUCCESSFULLY!")
