"""Authentic 100% Pixel-Art UI Kit generator (Pillow) for 'Voxel Keep: Ember Relic'.

Generates 20 crisp nearest-neighbor RGBA PNG pixel-art UI assets into
`/Users/metaqiang/code/games/voxel-keep/game/assets/ui/`:
- 6 x 24x24 9-slice safe panels & buttons (strictly invariant 6px margins)
- 6 x 16x16 retro HUD icons (hearts, relic, coin, dash, seed)
- 8 x 24x24 Roguelike blessing card emblems (1px dark outline, limited retro palette)
"""

import os
from typing import Dict, List, Tuple

from PIL import Image

OUTPUT_DIR = "/Users/metaqiang/code/games/voxel-keep/game/assets/ui"


def hex_rgba(h: str, a: int = 255) -> Tuple[int, int, int, int]:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


# Strictly limited retro dungeon palette matching our 3D world
PALETTE: Dict[str, Tuple[int, int, int, int]] = {
    ".": (0, 0, 0, 0),            # Transparent
    "K": hex_rgba("#090B14"),     # Dark crisp outline
    "N": hex_rgba("#101423"),     # Deep twilight navy
    "D": hex_rgba("#1A2033"),     # Dark slate shadow
    "S": hex_rgba("#252E47"),     # Twilight slate
    "M": hex_rgba("#354162"),     # Mid slate
    "L": hex_rgba("#495A82"),     # Slate highlight
    "I": hex_rgba("#7C90B8"),     # Bright forged steel / ice bevel
    "W": hex_rgba("#FFF6D6"),     # Pure pixel highlight
    "g": hex_rgba("#6E4612"),     # Deep bronze shadow
    "b": hex_rgba("#9E6919"),     # Antique bronze-gold shadow
    "G": hex_rgba("#D99B26"),     # Antique gold
    "Y": hex_rgba("#FFD166"),     # Bright gold
    "o": hex_rgba("#C23B18"),     # Deep ember red-orange
    "O": hex_rgba("#FF6B2B"),     # Ember orange
    "r": hex_rgba("#941830"),     # Crimson shadow
    "R": hex_rgba("#E8354E"),     # Crimson heart
    "p": hex_rgba("#FF788E"),     # Crimson highlight
    "t": hex_rgba("#169285"),     # Deep arcane teal
    "T": hex_rgba("#3BE8C8"),     # Arcane teal
    "a": hex_rgba("#245B9E"),     # Deep azure
    "A": hex_rgba("#3E8ED0"),     # Hero azure
    "C": hex_rgba("#74ECFF"),     # Electric cyan highlight
}


def render_ascii(
    rows: List[str],
    expected_w: int,
    expected_h: int,
    overrides: Dict[str, Tuple[int, int, int, int]] | None = None,
) -> Image.Image:
    assert len(rows) == expected_h, f"Expected {expected_h} rows, got {len(rows)}"
    pal = dict(PALETTE)
    if overrides:
        pal.update(overrides)
    img = Image.new("RGBA", (expected_w, expected_h), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        assert len(row) == expected_w, f"Row {y} expected width {expected_w}, got {len(row)}: {row!r}"
        for x, ch in enumerate(row):
            assert ch in pal, f"Unknown palette char {ch!r} at ({x}, {y})"
            img.putpixel((x, y), pal[ch])
    return img


def verify_nine_slice_invariance(img: Image.Image, border: int = 6, name: str = "") -> None:
    """Asserts exact 9-slice stretch safety for margins of `border` px on a 24x24 image."""
    w, h = img.size
    assert w == 24 and h == 24, f"{name}: expected 24x24"
    # Horizontal stretch band: x in [border .. w - border - 1] must be identical across x for every y
    for y in range(h):
        ref = img.getpixel((border, y))
        for x in range(border + 1, w - border):
            px = img.getpixel((x, y))
            assert px == ref, f"{name}: horizontal 9-slice mismatch at ({x},{y}): {px} != {ref}"
    # Vertical stretch band: y in [border .. h - border - 1] must be identical across y for every x
    for x in range(w):
        ref = img.getpixel((x, border))
        for y in range(border + 1, h - border):
            px = img.getpixel((x, y))
            assert px == ref, f"{name}: vertical 9-slice mismatch at ({x},{y}): {px} != {ref}"


def save_png(img: Image.Image, filename: str) -> str:
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    path = os.path.join(OUTPUT_DIR, filename)
    img.save(path, format="PNG")
    return path


# =============================================================================
# 1. SIX 24x24 9-SLICE UI PANELS & BUTTONS (strict 6px border invariance)
# =============================================================================

def build_ui_panel_dark() -> str:
    """24x24 stepped-notch dark twilight slate panel (translucent fill alpha 230)."""
    fill = hex_rgba("#101423", 230)
    fill_hi = hex_rgba("#192036", 234)
    fill_sh = hex_rgba("#0B0E1A", 236)
    overrides = {"f": fill, "h": fill_hi, "d": fill_sh}
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KILIIIIIIIIIIIIIIIILIK.",
        "KILSSSSSSSSSSSSSSSSSSMDK",
        "KISLDNNNNNNNNNNNNNNDLNDK",
        "KISNDhhhhhhhhhhhhhhdDNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNhffffffffffffffhdNDK",
        "KISNddddddddddddddddDNDK",
        "KISNddddddddddddddddDNDK",
        "KISMDNNNNNNNNNNNNNNDMNDK",
        "KISDDDDDDDDDDDDDDDDDDNDK",
        ".KDNDDDDDDDDDDDDDDDDNDK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    # Make top-left corner notch extra crisp and ensure exact 6px invariance
    # Re-craft with strictly clean 6px corners (0..5, 18..23) and invariant 6..17 center strips
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KLLLLLLLLLLLLLLLLLLLLK.",
        "KLIISSSSSSSSSSSSSSSSMMDK",
        "KLSMLDDDDDDDDDDDDDDDMNDK",
        "KLSDfhhhhhhhhhhhhhhdfNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDhffffffffffffffhdNDK",
        "KLSDddddddddddddddddDNDK",
        "KLSMDDDDDDDDDDDDDDDDMNDK",
        "KLMDDDDDDDDDDDDDDDDDDNDK",
        ".KNNNNNNNNNNNNNNNNNNNNK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    # Note: let's add subtle stepped corner rivets inside 0..5 & 18..23 without breaking 6..17!
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KLLLLLLLLLLLLLLLLLLLLK.",
        "KLIISSSSSSSSSSSSSSSSLMK.",
        "KLSMLDDDDDDDDDDDDDDMNDK.",
        "KLSDDhhhhhhhhhhhhhhdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDhffffffffffffffdNDK.",
        "KLSDddddddddddddddddNDK.",
        "KLSMDDDDDDDDDDDDDDDMNDK.",
        "KLMDDDDDDDDDDDDDDDDDNDK.",
        ".KNNNNNNNNNNNNNNNNNNNNK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    # Wait: rows above had '.' on col 23 for rows 2..21! Fix full width 24 with symmetrical notch!
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KLLLLLLLLLLLLLLLLLLLLK.",
        "KLIISSSSSSSSSSSSSSSSMMDK",
        "KLSILDDDDDDDDDDDDDDLMNDK",
        "KLSDDhhhhhhhhhhhhhhdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDhffffffffffffffdDNDK",
        "KLSDddddddddddddddddDNDK",
        "KLSMMDDDDDDDDDDDDDDMMNDK",
        "KLMDDDDDDDDDDDDDDDDDDNDK",
        ".KNNNNNNNNNNNNNNNNNNNNK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    img = render_ascii(rows, 24, 24, overrides)
    verify_nine_slice_invariance(img, 6, "ui_panel_dark.png")
    return save_png(img, "ui_panel_dark.png")


def build_ui_panel_gold() -> str:
    """24x24 ornate stepped antique-gold frame with corner studs & royal-slate fill (alpha 240)."""
    fill = hex_rgba("#12172A", 240)
    fill_hi = hex_rgba("#1D2542", 242)
    fill_sh = hex_rgba("#0B0E1A", 244)
    overrides = {"f": fill, "h": fill_hi, "d": fill_sh}
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KWWYYYYYYYYYYYYYYYYYYK.",
        "KWWGGGGGGGGGGGGGGGGGGGbK",
        "KYWGbbbbbbbbbbbbbbbbGYbK",
        "KYGbbKKKKKKKKKKKKKKbbGbK",
        "KYGbKhhhhhhhhhhhhhhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKhffffffffffffhKbGbK",
        "KYGbKddddddddddddddKbGbK",
        "KYGbbKKKKKKKKKKKKKKbbgbK",
        "KYGbbbbbbbbbbbbbbbbgGgbK",
        "KGGGggggggggggggggggggbK",
        ".KbbbbbbbbbbbbbbbbbbbbK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    # Add gleaming gold corner studs inside the 6x6 corners (strictly x<6 or x>=18, y<6 or y>=18)
    img = render_ascii(rows, 24, 24, overrides)
    # Place crisp 2x2 corner studs with bright specular pixels
    stud_coords = [
        # (cx, cy, hi_color, main_color, sh_color)
        (2, 2, "W", "Y", "b"),
        (20, 2, "Y", "G", "g"),
        (2, 20, "Y", "G", "g"),
        (20, 20, "G", "b", "g"),
    ]
    for sx, sy, c_hi, c_mid, c_sh in stud_coords:
        img.putpixel((sx, sy), PALETTE[c_hi])
        img.putpixel((sx + 1, sy), PALETTE[c_mid])
        img.putpixel((sx, sy + 1), PALETTE[c_mid])
        img.putpixel((sx + 1, sy + 1), PALETTE[c_sh])
    # Corner inner gold filigree pips at (4,4), (19,4), (4,19), (19,19) -> all within 6px margin!
    for fx, fy, col in [(4, 4, "Y"), (19, 4, "G"), (4, 19, "G"), (19, 19, "b")]:
        img.putpixel((fx, fy), PALETTE[col])
    verify_nine_slice_invariance(img, 6, "ui_panel_gold.png")
    return save_png(img, "ui_panel_gold.png")


def build_ui_panel_card() -> str:
    """24x24 Roguelike blessing card frame in deep slate & bronze-gold trim (alpha 246)."""
    fill = hex_rgba("#161D32", 246)
    fill_hi = hex_rgba("#212B48", 246)
    fill_sh = hex_rgba("#0E1222", 248)
    overrides = {"f": fill, "h": fill_hi, "d": fill_sh}
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KYYGLLLLLLLLLLLLLLGYYK.",
        "KYGGbMMMMMMMMMMMMMMbGGbK",
        "KGGbKGGGGGGGGGGGGGGKbGbK",
        "KLbKGhhhhhhhhhhhhhhGKbDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKhffffffffffffhKGMDK",
        "KLMGKddddddddddddddKGMDK",
        "KLbKGddddddddddddddGKbDK",
        "KGGbKbbbbbbbbbbbbbbKbGbK",
        "KGGgbDDDDDDDDDDDDDDbgGbK",
        ".KGGgDDDDDDDDDDDDDDgGGK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    img = render_ascii(rows, 24, 24, overrides)
    # Bright glint on top-left bronze-gold corner clasp
    img.putpixel((2, 1), PALETTE["W"])
    img.putpixel((1, 2), PALETTE["W"])
    # Subtle corner clasp rivets at (4,4), (19,4), (4,19), (19,19)
    img.putpixel((4, 4), PALETTE["Y"])
    img.putpixel((19, 4), PALETTE["G"])
    img.putpixel((4, 19), PALETTE["G"])
    img.putpixel((19, 19), PALETTE["b"])
    verify_nine_slice_invariance(img, 6, "ui_panel_card.png")
    return save_png(img, "ui_panel_card.png")


def build_ui_panel_card_hover() -> str:
    """24x24 glowing bright gold + arcane-teal highlighted blessing card frame."""
    fill = hex_rgba("#1C2845", 252)
    fill_hi = hex_rgba("#273A61", 252)
    fill_sh = hex_rgba("#131C33", 252)
    overrides = {"f": fill, "h": fill_hi, "d": fill_sh}
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KWWYYYYYYYYYYYYYYYYWWK.",
        "KWWYGGGGGGGGGGGGGGGGYWGK",
        "KWYGTttttttttttttttTGYGK",
        "KYGTThhhhhhhhhhhhhhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTThffffffffffffhTTGGK",
        "KYGTTddddddddddddddTTGGK",
        "KYGTTttttttttttttttTTGGK",
        "KYGGTTttttttttttttTTGGbK",
        "KGGYGGGGGGGGGGGGGGGGYGbK",
        ".KYYYYYYYYYYYYYYYYYYYYK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    # Refine inner teal glow line cleanly so top/bottom/sides are symmetric & 9-slice exact
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KWWYYYYYYYYYYYYYYYYWWK.",
        "KWWYGGGGGGGGGGGGGGGGYWGK",
        "KWYGTTTTTTTTTTTTTTTTGYGK",
        "KYGTthhhhhhhhhhhhhhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTthffffffffffffhtTGGK",
        "KYGTtddddddddddddddtTGGK",
        "KYGTTddddddddddddddTTGGK",
        "KYGGTTTTTTTTTTTTTTTTGGbK",
        "KGGYGGGGGGGGGGGGGGGGYGbK",
        ".KWWGGGGGGGGGGGGGGGGWWK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    img = render_ascii(rows, 24, 24, overrides)
    # Arcane teal glowing corner gems nestled inside the 6x6 gold corners
    for cx, cy in [(3, 3), (20, 3), (3, 20), (20, 20)]:
        img.putpixel((cx, cy), PALETTE["W"])
    for cx, cy in [(4, 4), (19, 4), (4, 19), (19, 19)]:
        img.putpixel((cx, cy), PALETTE["C"])
    verify_nine_slice_invariance(img, 6, "ui_panel_card_hover.png")
    return save_png(img, "ui_panel_card_hover.png")


def build_ui_btn_normal() -> str:
    """24x24 tactile raised pixel button (gold/slate bevel with top highlight & bottom shadow)."""
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KWWYYYYYYYYYYYYYYYYYYK.",
        "KWYGGGGGGGGGGGGGGGGGGGbK",
        "KYGLLLLLLLLLLLLLLLLLLGbK",
        "KYGLMMMMMMMMMMMMMMMMDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLSSSSSSSSSSSSSSSSDGbK",
        "KYGLDDDDDDDDDDDDDDDDDGbK",
        "KYGDDDDDDDDDDDDDDDDDDGbK",
        "KGGbbbbbbbbbbbbbbbbbbgbK",
        "KbbgggggggggggggggggggbK",
        ".KggggggggggggggggggggK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    img = render_ascii(rows, 24, 24)
    # Corner rivets strictly inside 6px border
    img.putpixel((4, 4), PALETTE["Y"])
    img.putpixel((19, 4), PALETTE["G"])
    img.putpixel((4, 18), PALETTE["b"])
    img.putpixel((19, 18), PALETTE["g"])
    verify_nine_slice_invariance(img, 6, "ui_btn_normal.png")
    return save_png(img, "ui_btn_normal.png")


def build_ui_btn_hover() -> str:
    """24x24 lit golden tactile pixel button on hover (warm radiant gold bevel & fill)."""
    # Rich antique golden fill (#B87B1A) keeps crisp contrast with bright text + dark shadow
    gold_fill = hex_rgba("#BA7E1C")
    gold_hi = hex_rgba("#E0A52B")
    gold_sh = hex_rgba("#8F5C12")
    overrides = {"F": gold_fill, "H": gold_hi, "E": gold_sh}
    rows = [
        "..KKKKKKKKKKKKKKKKKKKK..",
        ".KWWWWWWWWWWWWWWWWWWWWK.",
        "KWWYYYYYYYYYYYYYYYYYYWK.",
        "KWYHHHHHHHHHHHHHHHHHHGYK",
        "KYGHHHHHHHHHHHHHHHHHHGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGHFFFFFFFFFFFFFFFFEGYK",
        "KYGEEEEEEEEEEEEEEEEEEGYK",
        "KYGbbbbbbbbbbbbbbbbbbGYK",
        "KGGbbbbbbbbbbbbbbbbbbgbK",
        "KbbgggggggggggggggggggbK",
        ".KggggggggggggggggggggK.",
        "..KKKKKKKKKKKKKKKKKKKK..",
    ]
    # Fix row 2 col 23 so full symmetrical notch matches btn_normal
    rows[2] = "KWWYYYYYYYYYYYYYYYYYYWWK"
    img = render_ascii(rows, 24, 24, overrides)
    # Corner gleam accents inside 6px border
    img.putpixel((4, 4), PALETTE["W"])
    img.putpixel((19, 4), PALETTE["Y"])
    img.putpixel((4, 18), PALETTE["O"])
    img.putpixel((19, 18), PALETTE["o"])
    verify_nine_slice_invariance(img, 6, "ui_btn_hover.png")
    return save_png(img, "ui_btn_hover.png")


# =============================================================================
# 2. SIX 16x16 RETRO PIXEL-ART HUD ICONS
# =============================================================================

def build_icon_heart_full() -> str:
    rows = [
        "................",
        "..KKKK....KKKK..",
        ".KppppK..KRRRRK.",
        "KpWWppRKKRRRRRRK",
        "KpWpppRRRRRRRRRK",
        "KpRRRRRRRRRRRRrK",
        "KRRRRRRRRRRRRrrK",
        "KRRRRRRRRRRRRrrK",
        ".KRRRRRRRRRRrrK.",
        "..KRRRRRRRRrrK..",
        "...KRRRRRRrrK...",
        "....KRRRRrrK....",
        ".....KRRrrK.....",
        "......KrrK......",
        ".......KK.......",
        "................",
    ]
    return save_png(render_ascii(rows, 16, 16), "icon_heart_full.png")


def build_icon_heart_empty() -> str:
    rows = [
        "................",
        "..KKKK....KKKK..",
        ".KSSSSK..KSSSSK.",
        "KSDDDDSKKSDDDDSK",
        "KSNNNNDSSNNNNDSK",
        "KSNNNNNNNNNNNDSK",
        "KSNNNNNNNNNNNMSK",
        "KSNNNNNNNNNNMLSK",
        ".KSNNNNNNNNMLSK.",
        "..KSNNNNNNMLSK..",
        "...KSNNNNMLSK...",
        "....KSNNMLSK....",
        ".....KSMLSK.....",
        "......KLSK......",
        ".......KK.......",
        "................",
    ]
    return save_png(render_ascii(rows, 16, 16), "icon_heart_empty.png")


def build_icon_relic() -> str:
    """16x16 glowing molten-amber ember relic diamond crystal with dark outline."""
    rows = [
        ".......KK.......",
        "......KYYK......",
        ".....KYWWYK..Y..",
        "....KYWWYYOK....",
        "...KYWWYYOOK....",
        "..KGYWYYOOoGK...",
        ".KGYYWWYOOooGK..",
        ".KGGYYYYOOooGK..",
        ".KGGYYYOOOooGK..",
        "..KGYOOOOooGK...",
        "...KOOOOoooK....",
        "..Y.KOOoooK.....",
        ".....KoooK......",
        "......KooK......",
        ".......KK.......",
        "................",
    ]
    # Ensure exact 16-char rows & clean 1px outline around diamond + subtle corner sparkles
    rows = [
        ".......KK.......",
        "......KYYK......",
        ".....KYWWYK.....",
        "..Y.KYWWYYOK....",
        "...KYWWYYOOoK...",
        "..KGYWYYOOooGK..",
        ".KGGYWWYOOoooGK.",
        ".KGGYYYYOOoooGK.",
        ".KGGYYOOOOoooGK.",
        "..KGYOOOOoooGK..",
        "...KOOOOooooK...",
        "....KOOooooK.Y..",
        ".....KooooK.....",
        "......KooK......",
        ".......KK.......",
        "................",
    ]
    return save_png(render_ascii(rows, 16, 16), "icon_relic.png")


def build_icon_coin() -> str:
    """16x16 gleaming pixel gold coin."""
    rows = [
        "................",
        ".....KKKKKK.....",
        "...KKYYYYYYKK...",
        "..KYYWWYYYYGGK..",
        ".KYWWYGGGGGGbGK.",
        ".KYWYGGWWGGGbGK.",
        ".KYYGGGYWGGGbGK.",
        ".KYYGGGYWGGGbGK.",
        ".KYYGGGYbGGGbGK.",
        ".KYYGGGYbGGGbGK.",
        ".KYGGGbbbbGGbGK.",
        ".KGbGGGGGGGGbgK.",
        "..KGGbbbbbbggK..",
        "...KKggggggKK...",
        ".....KKKKKK.....",
        "................",
    ]
    return save_png(render_ascii(rows, 16, 16), "icon_coin.png")


def build_icon_dash() -> str:
    """16x16 electric cyan lightning dash emblem with speed trails."""
    rows = [
        "................",
        "........KKKKK...",
        ".......KCCWWK...",
        "......KCWWCTK...",
        "..KKKKCWCTTK....",
        ".KCCKCCWTTKKKK..",
        "..KKKCWWTTCWWWK.",
        ".....KTTTTCWWCK.",
        ".KKKK.KKKTCWCK..",
        "KCCCK...KCTTK...",
        ".KKKK..KCTTK....",
        "......KCTTK.....",
        ".....KCTK.......",
        "....KCTK........",
        "....KKK.........",
        "................",
    ]
    return save_png(render_ascii(rows, 16, 16), "icon_dash.png")


def build_icon_seed() -> str:
    """16x16 pixel antique-gold dungeon key emblem for Seed indicator."""
    rows = [
        "................",
        "........KKKKK...",
        ".......KYYWWYK..",
        "......KYWGTTWYK.",
        "......KYGTCCTYK.",
        "......KYGTtTGYK.",
        ".....KKGGGGbGK..",
        "....KYYGbbbKK...",
        "...KYYGbbKK.....",
        "..KYYGbbK.......",
        ".KYYGbbK........",
        ".KYGbbGKK.......",
        ".KGGbKGbYK......",
        "..KKK.KGbYK.....",
        ".......KKK......",
        "................",
    ]
    return save_png(render_ascii(rows, 16, 16), "icon_seed.png")


# =============================================================================
# 3. EIGHT 24x24 ROGUELIKE BLESSING CARD PIXEL EMBLEMS
# =============================================================================

def build_card_ember_blade() -> str:
    """24x24 flaming golden broadsword."""
    rows = [
        ".................K......",
        "................KOK..K..",
        "...............KOYOKKOK.",
        "..............KOYWOKOYK.",
        ".............KOYYWWKOYK.",
        "............KOYWWYWWOK..",
        "...........KOYWWYYWWOK..",
        "........K.KOYWWYYWWYOK..",
        ".......KOKOYWWYYWWYOK...",
        "......KOYKOYYWWYWWYOK...",
        "......KOYKWWYYWWYYOK....",
        ".....KOYWWYYWWYYOOK.....",
        "....KOYWWYYWWYYOOK......",
        "....KOYWYYWWYYOOK.......",
        "...K.KYWWYYWOOOK........",
        "..KYKKYWWYYOOOK.........",
        ".KYYGKWWYYOOK...........",
        ".KGGbKGGbOKK............",
        "..KKbGYYGKK.............",
        "...KgGYYGbK.............",
        "..KbbKGGbGYK............",
        ".KYGK.KKGGbK............",
        ".KGGK...KKK.............",
        "..KK....................",
    ]
    # Polish crossguard & pommel symmetry around diagonal bottom-left -> top-right!
    rows = [
        "..................KK....",
        ".................KOYK...",
        "................KOYWOK..",
        ".............K.KOYWWYOK.",
        "............KOKOYWWYYOK.",
        "...........KOYKOWWYYWOK.",
        "..........KOYOKWWYYWWOK.",
        ".........KOYWKKWYYWWOK..",
        "........KOYWKKWYYWWYOK..",
        ".......KOYWKKWYYWWYOK...",
        "......KOYWKKWYYWWYOK....",
        ".....KOYWKKWYYWWYOK.....",
        "....KOYWKKWYYWWYOK......",
        "....KOYKKWYYWWYOK.......",
        "..KK.KKKWYYWWYOK........",
        ".KYYKKKKYYWWYOK.........",
        ".KGGYGGYWWYOKK..........",
        "..KKbGYYGOKK............",
        "...KgGYYGbK.............",
        "..KgbGKKGGYK............",
        ".KYGbK..KGYYK...........",
        ".KGGbK...KGGK...........",
        "..KKK.....KK............",
        "........................",
    ]
    # Make blade solid (no internal black line cutting along spine!) and vibrant flames licking upward
    rows = [
        "..................KK....",
        ".................KOYK...",
        "................KOYWOK..",
        "............K..KOYWWYOK.",
        "...........KOKKOYWWYYOK.",
        "..........KOYOKOWWYYWOK.",
        ".........KOYWOKWWYYWWOK.",
        "........KOYWOKWWYYWWYOK.",
        ".......KOYWOKWWYYWWYOK..",
        "......KOYOOKWWYYWWYOK...",
        ".....KOYOOKWWYYWWYOK....",
        ".....KOYOKWWYYWWYOK.....",
        "....KOYOKWWYYWWYOK......",
        "....KOYKWWYYWWYOK.......",
        "..KK.KKWWYYWWYOK........",
        ".KYYKKWWYYWWYOK.........",
        ".KGGYGGYYWWYOK..........",
        "..KKbGYYGYYOK...........",
        "...KgGYYGbKK............",
        "..KgbGKKGGYK............",
        ".KYGbK..KGYYK...........",
        ".KGGbK...KGGK...........",
        "..KKK.....KK............",
        "........................",
    ]
    # Add inner dark-ember flame shading 'o' and clean blade edge
    rows = [
        "..................KK....",
        ".................KOYK...",
        "................KOYWOK..",
        "............K..KOYWWYOK.",
        "...........KOKKOYWWYWoK.",
        "..........KOYOKOWWYYWoK.",
        ".........KOYWOKWWYYWWoK.",
        "........KOYWOKWWYYWWYoK.",
        ".......KOYOOKWWYYWWYoK..",
        "......KOYOoKWWYYWWYoK...",
        ".....KOYOoKWWYYWWYoK....",
        ".....KOYoKWWYYWWYoK.....",
        "....KOYoKWWYYWWYoK......",
        "....KOYKWWYYWWYoK.......",
        "..KK.KKWWYYWWYoK........",
        ".KYYKKWWYYWWYoK.........",
        ".KGGYGGYYWWYoK..........",
        "..KKbGYYGYYoK...........",
        "...KgGYYGbKK............",
        "..KgbGKKGGYK............",
        ".KYGbK..KGYYK...........",
        ".KGGbK...KGGK...........",
        "..KKK.....KK............",
        "........................",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_ember_blade.png")


def build_card_whirlwind() -> str:
    """24x24 spinning cyan-gold twin blade vortex."""
    rows = [
        "........KKKKKK..........",
        "......KKCCTTTTKK........",
        "....KKCWCCCTTTTTKK......",
        "...KCWWCCKKKTTTTTTK.....",
        "..KCWWCK....KKTTTTTK....",
        "..KCCCK..KKKK.KKTTTK....",
        ".KCCCK..KYYYYK..KTTK....",
        ".KCCK..KYWWYYGK..KK.....",
        ".KCK..KYWWYGGbGK...KK...",
        ".KK..KYYWYKKGGbGK.KCK...",
        ".....KYYK.WW.KGGK.KCCK..",
        "....KYYK.WYYW.KGGKKCCK..",
        "...KTTKKGYGGYGK.KYYCK...",
        "..KTTK.KGbGGKKWYKYYK....",
        "..KCK...KGGbKWWYYK.KK...",
        "...KK...KGGYYWWYK..KCK..",
        "....KK...KYYYYGK..KCCK..",
        "...KTTK...KKKK...KCCCK..",
        "...KTTTK........KCWWCK..",
        "...KTTTTKK....KKCWWCK...",
        "....KTTTTTKKKKCCWWCK....",
        ".....KKTTTTTTCCWWKK.....",
        ".......KKTTTTCCKK.......",
        ".........KKKKKK.........",
    ]
    # Ensure super crisp S-curve twin golden blades + circular cyan wind trails
    rows = [
        "........KKKKKKK.........",
        "......KKCCCTTTTKK.......",
        "....KKCWWCCCTTTTTK......",
        "...KCWWCCKKKKTTTTTK.....",
        "..KCWWCK..KKKKKTTTK.....",
        ".KCCWCK..KYYYYYKTTK.....",
        ".KCCCK..KYWWYYYGK.K.....",
        ".KCCK..KYWWYYGGbGK......",
        ".KCK..KYWWYKKKGGbGK.KK..",
        ".KK...KYYK.KK.KGGbKKCK..",
        ".....KYYK.KWWK.KGGKCCK..",
        "....KTTK.KWYYWK.KGYCCK..",
        "...KTTK..KWYYWK.KYYCCK..",
        "...KTTK..KGGGGK.KYYCK...",
        "..KTTK.KKGKKKKWYKYYK....",
        "..KTTKKGbGGKKWWYYK..KK..",
        "...KK.KGbGGYYWWYK..KCK..",
        "......KGGYYYWWYK..KCCK..",
        ".....KTTKYYYYYK..KCCCK..",
        ".....KTTKKKKKK..KCWWCK..",
        ".....KTTTTTKKKKCCWWCK...",
        "......KTTTTTCCWWCCKK....",
        ".......KKTTTTCCCKK......",
        ".........KKKKKKK........",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_whirlwind.png")


def build_card_volt_dash() -> str:
    """24x24 electric blue lightning boot."""
    rows = [
        ".............KKKK.......",
        "............KCCWWK......",
        "...........KCWWCCK......",
        ".....KKKKKKCWWCTK.......",
        "....KYYGGYWCCTKK........",
        "....KAAAAAWCTKKKK.......",
        "....KAAaAACWWCCWWK......",
        "..KKKAAaAAKCCWWCTK......",
        ".KCCKAAaAAK.KCWCTK......",
        "..KKKAAaAAK.KCCTK.......",
        "....KAAaAAKKCTTK........",
        ".KKKKAAaAAKCTTK.........",
        "KCCCKAAaAAKCTK..........",
        ".KKKKaaAAAKTK...........",
        "....KaaAAAAAAKK.........",
        "...KaaAAAWWAAAAKK...KK..",
        "...KaaAAAAAAAAAAAaKKCCK.",
        "...KaaAAAaAAAAaAAaKCCWK.",
        "...KYYGGGGGGGGGGYbK.KK..",
        "...KbbbbggggggggbbK.....",
        "....KKKKKKKKKKKKKK......",
        "........................",
        "........................",
        "........................",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_volt_dash.png")


def build_card_aegis_parry() -> str:
    """24x24 golden knight shield deflecting a bright spark."""
    rows = [
        "..................K.....",
        ".................KCK....",
        "................KCWCK...",
        "....KKKKKKKKKKKK.KCK....",
        "...KYYWWWWYYYYGGKKWKK...",
        "..KYYGGGGGGGGGGbKWWWK...",
        "..KYGAAaAAYYaAAKKWWCK...",
        "..KYGAAWWAYYaAAbKWWKK...",
        "..KYGAAWAAYYaAAbKCK.K...",
        "..KYGAAaAAYYaAAbGK......",
        "..KYGYYYYYYYYYYbGK......",
        "..KYGGGGGGGGGGGbGK......",
        "..KYGAAaAAYYaAAbGK......",
        "..KYGAAaAAYYaAAbGK......",
        "...KYGAAaAYYaAbGK.......",
        "...KYGAAaAYYaAbGK.......",
        "....KYGAAaYYAbGK........",
        "....KYGAAaYYAbGK........",
        ".....KYGAAYYbGK.........",
        "......KYGYYbGK..........",
        ".......KYGbGK...........",
        "........KGGK............",
        ".........KK.............",
        "........................",
    ]
    # Clean up deflection star burst at upper-right rim (x=17..23, y=0..8)
    rows = [
        "..................K.....",
        ".................KCK....",
        "................KCWCK...",
        "....KKKKKKKKKKKKKWWCK...",
        "...KYYWWWWYYYYGGKWWWK...",
        "..KYYGGGGGGGGGGbWWWWWKK.",
        "..KYGAAaAAYYaAAbWWCCWWCK",
        "..KYGAAWWAYYaAAbWWWWWKK.",
        "..KYGAAWAAYYaAAbKWWWK...",
        "..KYGAAaAAYYaAAbKCWCK...",
        "..KYGYYYYYYYYYYbGKCK....",
        "..KYGGGGGGGGGGGbGKK.....",
        "..KYGAAaAAYYaAAbGK......",
        "..KYGAAaAAYYaAAbGK......",
        "...KYGAAaAYYaAbGK.......",
        "...KYGAAaAYYaAbGK.......",
        "....KYGAAaYYAbGK........",
        "....KYGAAaYYAbGK........",
        ".....KYGAAYYbGK.........",
        "......KYGYYbGK..........",
        ".......KYGbGK...........",
        "........KGGK............",
        ".........KK.............",
        "........................",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_aegis_parry.png")


def build_card_vampirism() -> str:
    """24x24 crimson glowing ruby chalice with overflowing ruby droplet."""
    rows = [
        "...........KK...........",
        "..........KppK..........",
        ".........KpWWpK.........",
        ".........KpRRrK.........",
        "..........KrrK..........",
        "....KKKKKKK..KKKKKKK....",
        "...KYYWWWWWWWWWWWWYYK...",
        "..KYGGRRRRRRRRRRRRGGbK..",
        "..KYGpWWpRRRRRRRRrrGbK..",
        "..KYGpWppRRRRRRRRrrGbK..",
        "..KGGpRRRRRRRRRRrrrGbK..",
        "...KGGpRRRRRRRRrrrGbK...",
        "...KGGGRRRRRRRRRrrGbK...",
        "....KGGGRRRRRRRrrGbK....",
        ".....KGGGRRRRRrrGbK.....",
        "......KGGGbbbbGGbK......",
        ".......KKGYYGGbKK.......",
        ".........KYYGbK.........",
        ".........KYYGbK.........",
        "........KYYGGbbK........",
        "......KKYYGGGGbbKK......",
        ".....KYYWWWWGGGGbbK.....",
        ".....KbbbbbbbbggggK.....",
        "......KKKKKKKKKKKK......",
    ]
    # Add dripping crimson ruby drop over the right rim of the chalice!
    rows = [
        "...........KK...........",
        "..........KppK..........",
        ".........KpWWpK.........",
        ".........KpRRrK.........",
        "..........KrrK..........",
        "....KKKKKKKKKKKKKKKK....",
        "...KYYWWWWWWWWWWWWYYK...",
        "..KYGGRRRRRRRRRRRRGGbK..",
        "..KYGpWWpRRRRRRRRRppGK..",
        "..KYGpWppRRRRRRRRRRpRK..",
        "..KGGpRRRRRRRRRRrrKRRK..",
        "...KGGpRRRRRRRRrrK.KRK..",
        "...KGGGRRRRRRRRrrK..K...",
        "....KGGGRRRRRRrrGK......",
        ".....KGGGRRRRrrGbK......",
        "......KGGGbbbbGGbK......",
        ".......KKGYYGGbKK.......",
        ".........KYYGbK.........",
        ".........KYYGbK.........",
        "........KYYGGbbK........",
        "......KKYYGGGGbbKK......",
        ".....KYYWWWWGGGGbbK.....",
        ".....KbbbbbbbbggggK.....",
        "......KKKKKKKKKKKK......",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_vampirism.png")


def build_card_sky_boots() -> str:
    """24x24 winged azure jump boot with crisp stepped pixel feathers."""
    rows = [
        ".KKKKK..................",
        "KWWWWWKK................",
        "KWWWWCWWKK..............",
        ".KKWWCCWWWKK............",
        "..KWWWCCCWWKK.KKKKKK....",
        "..KKWWCCCCWWKKKYYGGYK...",
        "...KWWCCCTTCCKKAAWWAK...",
        "...KKWWCCTTCWWKAAAAAK...",
        "....KWWCCTTTCWKAAaAAK...",
        "....KKWCTTTTTWKAAaAAK...",
        ".....KKTTTTTCWKAAaAAK...",
        ".......KKKKKKWKAAaAAK...",
        "............KKKAAaAAK...",
        ".............KKaaAAAK...",
        "............KaaAAAAAKK..",
        "...........KaaAAWWAAAAK.",
        "...........KaaAAAAAAAAaK",
        "...........KaaAAaAAaAAaK",
        "...........KYYGGGGGGGGbK",
        "...........KbbbbgggggbbK",
        "............KKKKKKKKKKK.",
        "....KKK....KKK..........",
        "...KCCCK..KCCCK.........",
        "....K.K....K.K..........",
    ]
    # Clean crisp feathered wing outline + upward wind chevron pips
    rows = [
        ".KKKKK..................",
        "KWWWWWKK................",
        "KWWWWCWWKK..............",
        ".KKWWCCWWWKK............",
        "..KWWWCCCWWKK.KKKKKK....",
        "..KKWWCCCCWWK.KYYGGYK...",
        "...KWWCCCTTCCKKAAWWAK...",
        "...KKWWCCTTCWWKAAAAAK...",
        "....KWWCCTTTCWKAAaAAK...",
        "....KKWCTTTTTWKAAaAAK...",
        ".....KKTTTTTCWKAAaAAK...",
        ".......KKKKKKWKAAaAAK...",
        "............KKKAAaAAK...",
        ".............KKaaAAAK...",
        "............KaaAAAAAKK..",
        "...........KaaAAWWAAAAK.",
        "...........KaaAAAAAAAAaK",
        "...........KaaAAaAAaAAaK",
        "...........KYYGGGGGGGGbK",
        "...........KbbbbgggggbbK",
        "............KKKKKKKKKKK.",
        ".....K......K...........",
        "....KCK....KCK..........",
        "...KCKCK..KCKCK.........",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_sky_boots.png")


def build_card_crit_rune() -> str:
    """24x24 glowing golden star-rune blade strike."""
    rows = [
        "...........KK.......KK..",
        "..........KOYK.....KWWK.",
        ".........KOYWOK...KWWYK.",
        "........KOYWWYOK.KWWYKK.",
        ".......KOYGWWGYOKWWYK...",
        "......KOYGSDDSGKWWYK....",
        ".....KOYGSDYYDSWWYK.....",
        "....KOYGSDYWWYWWYK......",
        "...KOYGSDYWWWWWWK.......",
        "..KOYGSDYWWWWWYYOK......",
        ".KOYGSDYWWWWWYDYGOK.....",
        "KOOYYWWWWWYYWWYYOOYK....",
        "KOOYYWWYYWWWWWYYOOYK....",
        ".KOGYDYWWWWWYDSGYYK.....",
        "..KOYWWWWWYYDSGYYK......",
        "...KWWWWWYYDSGYYK.......",
        "..KWWYWYYDSGYYOK........",
        ".KWWYKSYYDSGYYOK........",
        "KWWYK.KGSDDSGYOK........",
        "KWWK...KOYGWWYOK........",
        ".KK.....KOYWWYOK........",
        ".........KOYWOK.........",
        "..........KOYK..........",
        "...........KK...........",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_crit_rune.png")


def build_card_iron_bastion() -> str:
    """24x24 fortified steel tower shield + crimson heart emblem."""
    rows = [
        "........................",
        "..KKKK....KKKK....KKKK..",
        ".KIIIIKKKKIIIIKKKKIIIIK.",
        ".KIWWIIIIIIIIIIIIIIILLK.",
        ".KIWLLLLLLLLLLLLLLLLSSK.",
        ".KILYGLLMMMMMMMMMMGYSSK.",
        ".KILLLMMKKKKKKKKMMLLSSK.",
        ".KILLMKKppKKKKRRKKMLSSK.",
        ".KILLKpWWppKKRRRRRKMSSK.",
        ".KILLKpWpppRRRRRRrKMSSK.",
        ".KILLKpRRRRRRRRRrrKMSSK.",
        ".KILLKRRRRRRRRRRrrKMSSK.",
        ".KILLMKRRRRRRRRrrKMLSSK.",
        ".KILLMMKRRRRRRrrKMMLSSK.",
        ".KILLMMMKRRRRrrKMMMLSSK.",
        ".KILLMMMMKRRrrKMMMMLSSK.",
        ".KILLMMMMMKrrKMMMMMLSSK.",
        ".KILLMMMMMMKKMMMMMMLSSK.",
        ".KILYGLLMMMMMMMMMMGYSSK.",
        ".KILLLSSSSSSSSSSSSSDSSK.",
        "..KLLSDDDDDDDDDDDDDSSK..",
        "...KKSDDDDDDDDDDDDDKK...",
        ".....KKKKKKKKKKKKKK.....",
        "........................",
    ]
    return save_png(render_ascii(rows, 24, 24), "card_iron_bastion.png")


def verify_all(paths: List[str]) -> None:
    print("\n=== PIXEL UI KIT GENERATION REPORT ===")
    for p in paths:
        size_b = os.path.getsize(p)
        with Image.open(p) as im:
            colors = len(im.getcolors(maxcolors=4096) or [])
            print(
                f"{os.path.basename(p):<26} | {size_b:>5} B | "
                f"{im.size[0]:>2}x{im.size[1]:<2} {im.mode:<4} | unique_colors={colors:>2}"
            )


def main() -> None:
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    builders = [
        # 6 x 24x24 9-slice panels & buttons
        build_ui_panel_dark,
        build_ui_panel_gold,
        build_ui_panel_card,
        build_ui_panel_card_hover,
        build_ui_btn_normal,
        build_ui_btn_hover,
        # 6 x 16x16 HUD icons
        build_icon_heart_full,
        build_icon_heart_empty,
        build_icon_relic,
        build_icon_coin,
        build_icon_dash,
        build_icon_seed,
        # 8 x 24x24 Roguelike blessing card emblems
        build_card_ember_blade,
        build_card_whirlwind,
        build_card_volt_dash,
        build_card_aegis_parry,
        build_card_vampirism,
        build_card_sky_boots,
        build_card_crit_rune,
        build_card_iron_bastion,
    ]
    paths = [fn() for fn in builders]
    verify_all(paths)


if __name__ == "__main__":
    main()
