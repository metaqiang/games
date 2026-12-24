"""Procedural 32x32 seamlessly tileable pixel-art texture generator (Pillow) for 'Voxel Keep: Ember Relic'."""

import math
import os
import random
from typing import List, Tuple

from PIL import Image

OUTPUT_DIR = "/Users/metaqiang/code/games/voxel-keep/game/assets/textures"
SIZE = 32


def hex_rgb(h: str) -> Tuple[int, int, int]:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def wrap(v: int) -> int:
    return v % SIZE


def build_stone_base_grid() -> Tuple[List[List[Tuple[int, int, int]]], List[List[bool]]]:
    """Builds the twilight keep offset-flagstone 32x32 base (also reused under moss)."""
    c_mortar = hex_rgb("#1A1F2C")
    c_dark = hex_rgb("#252B3B")
    c_mid_dark = hex_rgb("#31394E")
    c_mid = hex_rgb("#3D465C")
    c_light = hex_rgb("#4B5670")
    c_hi = hex_rgb("#566380")

    rng = random.Random(1042)
    pixels = [[c_mid_dark for _ in range(SIZE)] for _ in range(SIZE)]
    is_mortar = [[False for _ in range(SIZE)] for _ in range(SIZE)]

    # 2 unequal staggered flagstone rows (each 16px tall) with wrap-around vertical joints
    # Row 0 (y=0..15): slabs [0..17] (18px) and [18..31] (14px)
    # Row 1 (y=16..31): slabs [8..23] (16px) and [24..31,0..7] (16px)
    slabs = [
        # (y_start, y_end, x_start, width, base_col, light_col, dark_col)
        (0, 15, 0, 18, c_mid, c_light, c_mid_dark),
        (0, 15, 18, 14, c_mid_dark, c_mid, c_dark),
        (16, 31, 8, 16, c_mid_dark, c_light, c_dark),
        (16, 31, 24, 16, c_mid, c_light, c_mid_dark),
    ]

    for y0, y1, x0, w, base_c, light_c, dark_c in slabs:
        h = y1 - y0 + 1
        for dy in range(h):
            y = wrap(y0 + dy)
            for dx in range(w):
                x = wrap(x0 + dx)
                # Mortar on bottom edge and right edge of each flagstone
                if dy == h - 1 or dx == w - 1:
                    pixels[y][x] = c_mortar
                    is_mortar[y][x] = True
                    continue
                # Chamfered dark pixel corners where stones meet
                if (dx == 0 and dy == 0) or (dx == w - 2 and dy == h - 2):
                    pixels[y][x] = c_dark
                    continue
                if (dx == w - 2 and dy == 0) or (dx == 0 and dy == h - 2):
                    pixels[y][x] = c_dark
                    continue

                # Crisp top-left bevel highlight
                if dy == 0 or dx == 0:
                    col = c_hi if (dy == 0 and dx <= 3) else light_c
                # Bottom-right inner shadow edge
                elif dy == h - 2 or dx == w - 2:
                    col = dark_c
                else:
                    # Subtle stone texture variation & micro-speckle
                    r = rng.random()
                    if r < 0.14:
                        col = dark_c
                    elif r < 0.25:
                        col = light_c
                    elif (x + y) % 5 == 0 and r < 0.45:
                        col = c_mid_dark if base_c == c_mid else c_mid
                    else:
                        col = base_c
                pixels[y][x] = col

    # Subtle weathered stone edge-chips (kept understated so 24x24m floor shows zero grid repetition)
    chips = [
        (4, 2), (5, 2),
        (25, 11), (26, 12),
        (13, 19), (14, 19),
        (30, 27),
    ]
    for cx, cy in chips:
        pixels[wrap(cy)][wrap(cx)] = c_dark
        if not is_mortar[wrap(cy - 1)][wrap(cx)]:
            pixels[wrap(cy - 1)][wrap(cx)] = c_mid

    return pixels, is_mortar


def generate_stone_tile() -> str:
    pixels, _ = build_stone_base_grid()
    img = Image.new("RGB", (SIZE, SIZE))
    for y in range(SIZE):
        for x in range(SIZE):
            img.putpixel((x, y), pixels[y][x])
    path = os.path.join(OUTPUT_DIR, "tex_stone_tile.png")
    img.save(path, format="PNG")
    return path


def generate_moss_tile() -> str:
    stone_pixels, is_mortar = build_stone_base_grid()

    c_moss_deep = hex_rgb("#255939")
    c_moss_mid = hex_rgb("#34784A")
    c_moss_bright = hex_rgb("#4FA866")
    c_moss_hi = hex_rgb("#6CC47A")

    rng = random.Random(2088)
    # Periodic multi-harmonic moss heightfield -> 100% seamless with organic non-repeating pockets
    field = [[0.0 for _ in range(SIZE)] for _ in range(SIZE)]
    for y in range(SIZE):
        vy = 2.0 * math.pi * y / SIZE
        for x in range(SIZE):
            vx = 2.0 * math.pi * x / SIZE
            val = (
                0.30 * math.sin(vx + 0.5) * math.cos(vy - 0.3)
                + 0.28 * math.cos(2.0 * vx + 0.4) * math.sin(2.0 * vy + 1.2)
                + 0.22 * math.sin(vx - 2.0 * vy + 2.1)
                + 0.18 * math.cos(3.0 * vx - vy + 0.8)
                + 0.14 * math.sin(2.0 * vx + 3.0 * vy - 1.5)
            )
            # Moss loves clinging along stone mortar seams!
            if is_mortar[y][x]:
                val += 0.24
            # Subtle pixel-art dither jitter
            val += rng.uniform(-0.18, 0.18)
            field[y][x] = val

    # Classify moss mask (~66% moss, ~34% slate stone peeking through)
    moss_mask = [[field[y][x] > -0.14 for x in range(SIZE)] for y in range(SIZE)]

    img = Image.new("RGB", (SIZE, SIZE))
    for y in range(SIZE):
        for x in range(SIZE):
            if not moss_mask[y][x]:
                img.putpixel((x, y), stone_pixels[y][x])
                continue

            touches_stone = any(
                not moss_mask[wrap(y + dy)][wrap(x + dx)]
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))
            )
            top_left_moss = moss_mask[wrap(y - 1)][wrap(x)] and moss_mask[wrap(y)][wrap(x - 1)]
            bottom_right_stone = (not moss_mask[wrap(y + 1)][wrap(x)]) or (not moss_mask[wrap(y)][wrap(x + 1)])

            v = field[y][x]
            if bottom_right_stone:
                col = c_moss_deep
            elif touches_stone:
                col = c_moss_mid if v > 0.04 else c_moss_deep
            elif v > 0.34 and top_left_moss and ((x * 3 + y * 5) % 3 != 0):
                col = c_moss_hi
            elif v > 0.08:
                col = c_moss_bright if ((x + y) % 2 == 0 or v > 0.22) else c_moss_mid
            else:
                col = c_moss_mid

            # Crisp 1-2px organic moss leaf flecks scattered cleanly
            r = rng.random()
            if col == c_moss_bright and r < 0.16 and top_left_moss:
                col = c_moss_hi
            elif col == c_moss_mid and r < 0.14:
                col = c_moss_deep
            elif col == c_moss_bright and r > 0.88:
                col = c_moss_mid

            img.putpixel((x, y), col)

    path = os.path.join(OUTPUT_DIR, "tex_moss_tile.png")
    img.save(path, format="PNG")
    return path


def generate_wall_brick() -> str:
    c_mortar = hex_rgb("#131722")
    c_dark = hex_rgb("#1D2230")
    c_mid = hex_rgb("#283044")
    c_light = hex_rgb("#343E57")
    c_weath = hex_rgb("#424E6B")
    c_hi = hex_rgb("#4F5D7E")

    rng = random.Random(3099)
    img = Image.new("RGB", (SIZE, SIZE))

    # 4 courses of 8px-tall running-bond castle bricks (16px wide, staggered by 8px)
    # Assign curated brick tone profiles per (course, brick_idx) for weathered castle look
    brick_profiles = {
        (0, 0): (c_mid, c_light, c_dark),
        (0, 1): (c_light, c_weath, c_mid),       # Weathered lighter brick
        (1, 0): (c_dark, c_mid, c_mortar),
        (1, 1): (c_mid, c_light, c_dark),
        (2, 0): (c_light, c_hi, c_mid),          # Occasional sun-bleached stone brick
        (2, 1): (c_mid, c_light, c_dark),
        (3, 0): (c_mid, c_light, c_dark),
        (3, 1): (c_dark, c_mid, c_dark),
    }

    for y in range(SIZE):
        course = y // 8
        by = y % 8
        x_offset = 8 if (course % 2 == 1) else 0

        for x in range(SIZE):
            sx = (x + x_offset) % SIZE
            brick_idx = sx // 16
            bx = sx % 16

            base_c, hi_c, sh_c = brick_profiles[(course, brick_idx)]

            # Crisp 1px dark mortar seams (horizontal bottom & vertical right)
            if by == 7 or bx == 15:
                img.putpixel((x, y), c_mortar)
                continue
            # Slightly rounded weathered stone brick corners
            if (bx == 0 and by == 0) or (bx == 14 and by == 6):
                img.putpixel((x, y), sh_c)
                continue
            if (bx == 14 and by == 0) or (bx == 0 and by == 6):
                img.putpixel((x, y), c_dark)
                continue

            # Top highlight ridge & left lit bevel
            if by == 0:
                col = hi_c
            elif bx == 0:
                col = hi_c if by <= 3 else base_c
            # Bottom & right brick underside shadow
            elif by == 6 or bx == 14:
                col = sh_c
            else:
                # Subtle pixel masonry grain
                r = rng.random()
                if r < 0.14:
                    col = sh_c
                elif r < 0.24:
                    col = hi_c
                else:
                    col = base_c

            img.putpixel((x, y), col)

    path = os.path.join(OUTPUT_DIR, "tex_wall_brick.png")
    img.save(path, format="PNG")
    return path


def generate_terrace_tile() -> str:
    c_mortar = hex_rgb("#222838")
    c_groove = hex_rgb("#2C344A")
    c_dark = hex_rgb("#363E54")
    c_mid = hex_rgb("#46506B")
    c_light = hex_rgb("#566180")
    c_hi = hex_rgb("#667396")
    c_gold_dark = hex_rgb("#8C7036")
    c_gold_mid = hex_rgb("#CCA64B")
    c_gold_hi = hex_rgb("#ECCB6A")

    rng = random.Random(4077)
    img = Image.new("RGB", (SIZE, SIZE))

    # 2x2 ceremonial ancient runic pavers (each 16x16 = 1.0m x 1.0m at uv1_scale 0.5)
    for tile_y in range(2):
        for tile_x in range(2):
            for ly in range(16):
                for lx in range(16):
                    x = tile_x * 16 + lx
                    y = tile_y * 16 + ly

                    # Outer mortar seam (right & bottom of 16x16 tile)
                    if lx == 15 or ly == 15:
                        img.putpixel((x, y), c_mortar)
                        continue

                    # Outer raised stone rim (lx/ly == 0 or 14)
                    if lx == 0 or ly == 0:
                        col = c_hi if (lx <= 2 and ly <= 2) else c_light
                    elif lx == 14 or ly == 14:
                        col = c_dark
                    # Carved ornamental border trim channel (at inset 2)
                    elif (lx in (2, 12) and 2 <= ly <= 12) or (ly in (2, 12) and 2 <= lx <= 12):
                        # Warm gold/slate corner accents at the 4 corners of the carved frame!
                        if (lx in (2, 12) and ly in (2, 12)):
                            col = c_gold_hi if (lx == 2 and ly == 2) else c_gold_mid
                        elif (lx in (2, 12) and ly in (3, 11)) or (ly in (2, 12) and lx in (3, 11)):
                            col = c_gold_dark
                        else:
                            col = c_groove
                    # Inner raised bevel right inside carved border (inset 3)
                    elif (lx == 3 and 3 <= ly <= 11) or (ly == 3 and 3 <= lx <= 11):
                        col = c_light
                    elif (lx == 11 and 3 <= ly <= 11) or (ly == 11 and 3 <= lx <= 11):
                        col = c_dark
                    # Subtle carved central diamond rune emblem (around lx=7, ly=7)
                    elif abs(lx - 7) + abs(ly - 7) == 2:
                        col = c_dark if (lx >= 7 and ly >= 7) else c_light
                    elif lx == 7 and ly == 7:
                        # Subtle gold/slate dot alternating on checkerboard tiles
                        col = c_gold_mid if ((tile_x + tile_y) % 2 == 0) else c_light
                    else:
                        # Ceremonial stone face with delicate weathered pixel speckle
                        r = rng.random()
                        if r < 0.12:
                            col = c_dark
                        elif r < 0.22:
                            col = c_light
                        else:
                            col = c_mid

                    # Outer border strip (inset 1) slight subtle gold corner pin at (1,1) / (13,13)
                    if (lx, ly) in ((1, 1), (13, 1), (1, 13), (13, 13)):
                        col = c_gold_dark

                    img.putpixel((x, y), col)

    path = os.path.join(OUTPUT_DIR, "tex_terrace_tile.png")
    img.save(path, format="PNG")
    return path


def verify_textures(paths: List[str]) -> None:
    print("\n=== PIXEL TEXTURE GENERATION REPORT ===")
    for p in paths:
        size_b = os.path.getsize(p)
        with Image.open(p) as im:
            colors = len(im.getcolors(maxcolors=2048) or [])
            print(f"{os.path.basename(p):<22} | {size_b:>5} B | {im.size[0]}x{im.size[1]} {im.mode} | unique_colors={colors}")


def main() -> None:
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    paths = [
        generate_stone_tile(),
        generate_moss_tile(),
        generate_wall_brick(),
        generate_terrace_tile(),
    ]
    verify_textures(paths)


if __name__ == "__main__":
    main()
