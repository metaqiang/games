#!/usr/bin/env python3
"""
Generates crisp nearest-neighbor 9-slice Pixel-Art UI sprites (matching demo.html's
stepped-corner pixel silhouettes) for Borrowed Moonlight 3D Pixel-Art PC Edition.
"""
import os
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "game/assets/ui"
os.makedirs(OUT, exist_ok=True)


def hex_rgba(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def make_stepped_9slice(filename, size, fill, border, inner_hi, shadow_col, alpha=232):
    """Creates a crisp pixel-art 9-slice panel with 2px stepped corners (no smooth AA!)."""
    w = h = size
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    c_fill = hex_rgba(fill, alpha)
    c_bord = hex_rgba(border, 255)
    c_hi = hex_rgba(inner_hi, 190) if inner_hi else None
    c_sh = hex_rgba(shadow_col, 220) if shadow_col else None

    for y in range(h):
        for x in range(w):
            # 2-pixel stepped corner cutout matching demo.html round()
            dx = min(x, w - 1 - x)
            dy = min(y, h - 1 - y)
            if dx + dy < 2:
                continue
            on_outer = (dx == 0 or dy == 0 or (dx == 1 and dy == 1))
            if on_outer:
                px[x, y] = c_bord
                continue
            if c_hi and y == 1 and dx >= 2:
                px[x, y] = c_hi
            elif c_sh and y == h - 2 and dx >= 2:
                px[x, y] = c_sh
            else:
                px[x, y] = c_fill

    img.save(os.path.join(OUT, filename))


def make_pixel_slider_grabber(filename, fill, border, hi):
    w, h = 10, 14
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    cf, cb, ch = hex_rgba(fill), hex_rgba(border), hex_rgba(hi)
    for y in range(h):
        for x in range(w):
            dx = min(x, w - 1 - x)
            dy = min(y, h - 1 - y)
            if dx + dy < 1:
                continue
            if dx == 0 or dy == 0:
                px[x, y] = cb
            elif y == 1:
                px[x, y] = ch
            else:
                px[x, y] = cf
    img.save(os.path.join(OUT, filename))


def main():
    make_stepped_9slice("panel_dark.png", 24, "#111730", "#65b8b8", "#2d4c68", "#070b1a", alpha=228)
    make_stepped_9slice("panel_modal.png", 24, "#121833", "#7ef2de", "#375f78", "#070b1a", alpha=244)
    make_stepped_9slice("panel_brass.png", 24, "#171c36", "#f0c869", "#785c34", "#080c1c", alpha=236)
    make_stepped_9slice("panel_subtle.png", 24, "#0d1329", "#4e6d94", "#243757", "#060917", alpha=198)

    make_stepped_9slice("btn_norm.png", 20, "#1c2748", "#7494bd", "#344b78", "#0e152b", alpha=232)
    make_stepped_9slice("btn_hover.png", 20, "#243c60", "#89f5db", "#4a789e", "#101b33", alpha=245)
    make_stepped_9slice("btn_focus.png", 20, "#29466a", "#ffdf73", "#ffeaa0", "#13213c", alpha=250)
    make_stepped_9slice("btn_press.png", 20, "#2f6b70", "#d4fff8", "#5eb8b4", "#15363d", alpha=255)

    make_stepped_9slice("btn_primary.png", 20, "#3ac4ad", "#b3fff0", "#7cf5de", "#1e7a72", alpha=255)
    make_stepped_9slice("btn_primary_hover.png", 20, "#50dec6", "#e8fffa", "#a8fff0", "#26968b", alpha=255)
    make_stepped_9slice("btn_primary_focus.png", 20, "#50dec6", "#ffe47a", "#fff7c2", "#26968b", alpha=255)

    make_pixel_slider_grabber("slider_grab.png", "#89f5db", "#142941", "#e6fff9")
    make_pixel_slider_grabber("slider_grab_hi.png", "#ffdf73", "#142941", "#fff9d4")
    print("Generated all 9-slice Pixel-Art UI sprites in", OUT)


if __name__ == "__main__":
    main()
