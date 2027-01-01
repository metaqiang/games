"""Generate Closing Bell's crisp 3D-extruded pixel-art masthead ("收盘之前").

Run from workspace root:
  python3 closing-bell/art/build_pixel_masthead.py
Produces game/masthead.png on a strict 168x41 logical pixel grid (upscaled 3x
with NEAREST to 504x123 to align 1:1 with the 480x270 -> 1440x810 3D pixel grid).
"""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONT_PATH = ROOT / "borrowed-moonlight" / "game" / "assets" / "fonts" / "ark_pixel_12px_zh_cn.ttf"
OUT_PATH = Path(__file__).resolve().parents[1] / "game" / "masthead.png"

W, H = 168, 41  # exact 1/3 of 504x123


def build():
    # Render crisp 1-bit pixel glyph mask using Ark Pixel 12px at exact 2x (24px)
    mask = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(mask)
    font = ImageFont.truetype(str(FONT_PATH), 24)
    # Disable font antialiasing for razor-sharp pixel bitmap strokes
    draw.fontmode = "1"

    chars = list("收盘之前")
    # Native 2x Ark Pixel (24px = clean 2px strokes) keeps every stroke & counter razor-sharp
    xs = [14, 53, 92, 131]
    y0 = 7
    for ch, x in zip(chars, xs):
        draw.text((x, y0), ch, fill=255, font=font)

    px = mask.load()
    solid = {(x, y) for y in range(H) for x in range(W) if px[x, y] > 128}

    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out = img.load()

    # Palette (Nocturne Obsidian & Burnished Nixie Gold)
    INK = (14, 10, 24, 255)
    EXT_DEEP = (76, 32, 18, 255)
    EXT_COPPER = (148, 70, 28, 255)
    GOLD_LOW = (196, 118, 36, 255)
    GOLD_MID = (242, 178, 62, 255)
    GOLD_HI = (255, 226, 122, 255)
    GOLD_SPEC = (255, 250, 212, 255)
    CRIMSON_DOT = (224, 54, 68, 255)

    # 1) Deep obsidian outline around 3px extruded block + front face
    extruded = set()
    for x, y in solid:
        for d in range(1, 4):
            if x + (d // 2) < W and y + d < H:
                extruded.add((x + (d // 2), y + d))

    all_shape = solid | extruded
    for x, y in all_shape:
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                nx, ny = x + ox, y + oy
                if 0 <= nx < W and 0 <= ny < H and (nx, ny) not in all_shape:
                    out[nx, ny] = INK

    # 2) 3D stepped copper/bronze extrusion underneath
    for x, y in extruded:
        if (x, y) in solid:
            continue
        # Darker further down
        is_near = (x, y - 1) in solid or (x, y - 2) in solid
        out[x, y] = EXT_COPPER if is_near else EXT_DEEP

    # 3) Banded Art-Deco metallic gold front face with crisp pixel gleam!
    min_y = min(y for _, y in solid)
    max_y = max(y for _, y in solid)
    span = max(1, max_y - min_y)

    for x, y in solid:
        t = (y - min_y) / span
        # Diagonal glint stripe across the 4 characters
        glint = abs(((x * 0.45 + y * 1.15) % 28) - 10.0)
        top_edge = (x, y - 1) not in solid
        bot_edge = (x, y + 1) not in solid

        if top_edge:
            col = GOLD_SPEC
        elif bot_edge:
            col = GOLD_LOW
        elif glint < 1.5 and t < 0.72:
            col = GOLD_SPEC
        elif t < 0.28:
            col = GOLD_HI
        elif t < 0.56:
            col = GOLD_MID
        elif t < 0.76:
            # Subtle 1px Bayer dither band between mid & low gold
            col = GOLD_MID if ((x + y) % 2 == 0) else GOLD_LOW
        else:
            col = GOLD_LOW
        out[x, y] = col

    # 4) Tiny Art-Deco pixel diamond glints flanking the title
    for sx, sy in [(4, 18), (163, 18)]:
        out[sx, sy] = GOLD_SPEC
        for ox, oy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            if 0 <= sx + ox < W and 0 <= sy + oy < H:
                out[sx + ox, sy + oy] = CRIMSON_DOT
                if 0 <= sx + ox * 2 < W and 0 <= sy + oy * 2 < H:
                    out[sx + ox * 2, sy + oy * 2] = INK

    # 5) Crisp sparkle star on upper-left of "收" and upper-right of "前"
    for sx, sy in [(11, 5), (156, 7)]:
        out[sx, sy] = GOLD_SPEC
        for ox, oy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            out[sx + ox, sy + oy] = GOLD_HI

    # Upscale exact 3x with NEAREST so every logical pixel is a crisp 3x3 block!
    final = img.resize((W * 3, H * 3), Image.Resampling.NEAREST)
    final.save(OUT_PATH)
    print(f"Saved crisp pixel masthead to {OUT_PATH} ({final.size[0]}x{final.size[1]})")


if __name__ == "__main__":
    build()
