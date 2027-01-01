"""Generate Closing Bell's crisp 32x32 pixel-art sprite sheets (relics.png & cabinet.png).

Run from workspace root:
  python3 closing-bell/art/build_pixel_sprites.py

relics.png layout (4x4 grid of 32x32 sprites -> 128x128 native pixel art, upscaled 2x to 256x256):
  Row 0: 0=buffer(气囊/热气球), 1=rebate(回扣/钱包), 2=dividend(股息/生财币), 3=bull(牛角/金牛)
  Row 1: 4=bear(熊爪), 5=swing(摆锤), 6=bookend(回环/无限), 7=ceiling(天台/摩天楼)
  Row 2: 8=wave(潮头/浪花), 9=match(双生/双樱桃), 10=rebound(回潮/回旋镖), 11=watch(怀表)
  Row 3: 12=anchor(锚), 13=keys(双钥), 14=envelope(火漆密约), 15=bell(收盘铜铃)

cabinet.png layout (4x4 grid of 32x32 pixel symbols -> uniform 4x4 grid):
  Slot 14 (row 3, col 2) = Midnight Pocket Watch (used in Handbook restart confirmation)
  All other slots populated with crisp matching exchange icons.
"""

from math import cos, pi, sin, sqrt
from pathlib import Path
from PIL import Image

OUT_DIR = Path(__file__).resolve().parents[1] / "game"

# Curated Nocturne Oxblood / Nixie Amber / Electric Phosphor Pixel Palette
BG = (16, 12, 26, 255)
BG2 = (26, 19, 42, 255)
INK = (10, 7, 18, 255)
IVORY = (252, 240, 206, 255)
CREAM = (224, 198, 152, 255)
TAN = (166, 128, 86, 255)
GOLD_HI = (255, 232, 134, 255)
GOLD = (242, 174, 54, 255)
BRASS = (168, 96, 32, 255)
HOT_HI = (255, 136, 118, 255)
HOT = (232, 66, 68, 255)
HOT_DK = (146, 28, 42, 255)
COOL_HI = (140, 252, 214, 255)
COOL = (52, 218, 166, 255)
COOL_DK = (18, 116, 98, 255)
SLATE = (74, 68, 102, 255)
SLATE_DK = (42, 36, 62, 255)


class PixCanvas:
    def __init__(self, w=32, h=32):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w, h), BG)
        self.px = self.img.load()
        # Subtle pixel-dithered midnight velvet ground + brass corner dots
        for y in range(h):
            for x in range(w):
                d = sqrt((x - 15.5) ** 2 + (y - 15.5) ** 2)
                if d < 11.5 and (x + y) % 2 == 0:
                    self.px[x, y] = BG2
        # Subtle Art-Deco 1px corner brackets
        for sx, sy in [(1, 1), (30, 1), (1, 30), (30, 30)]:
            dx = 1 if sx == 1 else -1
            dy = 1 if sy == 1 else -1
            self.p(sx, sy, BRASS)
            self.p(sx + dx, sy, SLATE_DK)
            self.p(sx, sy + dy, SLATE_DK)

    def p(self, x, y, c):
        ix, iy = int(round(x)), int(round(y))
        if 0 <= ix < self.w and 0 <= iy < self.h:
            self.px[ix, iy] = c

    def rect(self, x0, y0, x1, y1, c):
        for y in range(int(y0), int(y1) + 1):
            for x in range(int(x0), int(x1) + 1):
                self.p(x, y, c)

    def circle(self, cx, cy, r, c, fill=True):
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                d = sqrt((x - cx) ** 2 + (y - cy) ** 2)
                if (fill and d <= r + 0.15) or (not fill and abs(d - r) <= 0.65):
                    self.p(x, y, c)

    def line(self, x0, y0, x1, y1, c):
        steps = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) * 2))
        for i in range(steps + 1):
            t = i / steps
            self.p(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, c)

    def outline(self):
        """Add crisp 1px dark obsidian silhouette outline around non-BG foreground pixels."""
        fg = set()
        for y in range(2, self.h - 2):
            for x in range(2, self.w - 2):
                if self.px[x, y] not in (BG, BG2, INK):
                    fg.add((x, y))
        for x, y in fg:
            for ox, oy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
                nx, ny = x + ox, y + oy
                if 0 <= nx < self.w and 0 <= ny < self.h and (nx, ny) not in fg:
                    if self.px[nx, ny] in (BG, BG2):
                        self.px[nx, ny] = INK


def icon_buffer():  # 0: 气囊 (Hot-air balloon)
    c = PixCanvas()
    c.circle(16, 12, 8.2, HOT)
    for y in range(5, 20):
        for x in range(8, 25):
            if (x - 16) ** 2 + (y - 12) ** 2 <= 66:
                if abs(x - 16) <= 2:
                    c.p(x, y, IVORY if y < 14 else CREAM)
                elif abs(x - 16) in (5, 6):
                    c.p(x, y, COOL if y < 15 else COOL_DK)
                elif x > 18:
                    c.p(x, y, HOT_DK)
                elif y < 9 and x < 15:
                    c.p(x, y, HOT_HI)
    c.line(12, 19, 14, 24, GOLD)
    c.line(20, 19, 18, 24, GOLD)
    c.line(16, 20, 16, 24, BRASS)
    c.rect(13, 24, 19, 28, GOLD)
    c.rect(14, 25, 18, 27, BRASS)
    c.rect(13, 24, 19, 24, GOLD_HI)
    c.outline()
    return c.img


def icon_rebate():  # 1: 回扣 (Cash wallet)
    c = PixCanvas()
    # Green bills peeking out
    c.rect(9, 7, 21, 13, COOL)
    c.rect(11, 8, 19, 11, COOL_HI)
    c.rect(14, 9, 16, 10, COOL_DK)
    c.rect(7, 10, 18, 14, COOL_DK)
    # Leather wallet body
    c.rect(6, 13, 24, 26, BRASS)
    c.rect(7, 14, 23, 25, TAN)
    c.rect(7, 14, 23, 15, GOLD)
    c.rect(7, 24, 23, 25, HOT_DK)
    # Clasp tab + gold button
    c.rect(18, 17, 26, 22, HOT)
    c.rect(19, 18, 25, 21, HOT_HI)
    c.rect(20, 19, 21, 20, GOLD_HI)
    c.outline()
    return c.img


def icon_dividend():  # 2: 股息 (Sprouting coin stack)
    c = PixCanvas()
    # Coin stack
    for row, y in enumerate([25, 22, 19, 16]):
        c.rect(11, y, 22, y + 2, BRASS)
        c.rect(11, y, 22, y + 1, GOLD)
        c.rect(12, y, 18, y, GOLD_HI)
    # Leaning front coin
    c.circle(10, 23, 4.2, GOLD)
    c.circle(10, 23, 2.5, GOLD_HI)
    c.p(10, 23, BRASS)
    # Sprout growing out the top!
    c.line(16, 15, 16, 10, COOL_DK)
    c.rect(12, 8, 15, 10, COOL)
    c.p(13, 8, COOL_HI)
    c.rect(17, 6, 21, 9, COOL)
    c.rect(18, 6, 20, 7, COOL_HI)
    c.outline()
    return c.img


def icon_bull():  # 3: 牛角 (Golden Art-Deco Bull Head)
    c = PixCanvas()
    # Sweeping golden horns
    for x, y in [(6, 7), (6, 8), (6, 9), (7, 10), (8, 11), (9, 12), (10, 12),
                 (25, 7), (25, 8), (25, 9), (24, 10), (23, 11), (22, 12), (21, 12)]:
        c.p(x, y, GOLD_HI if y < 10 else GOLD)
        c.p(x, y + 1, BRASS)
    # Sculpted bull skull
    c.rect(10, 11, 21, 19, CREAM)
    c.rect(12, 19, 19, 24, TAN)
    c.rect(11, 12, 20, 15, IVORY)
    # Glowing vermilion eyes & nostrils
    c.rect(12, 15, 13, 16, HOT)
    c.rect(18, 15, 19, 16, HOT)
    c.rect(13, 21, 18, 24, HOT)
    c.p(14, 22, INK)
    c.p(17, 22, INK)
    # Brass nose ring!
    c.circle(15.5, 25.5, 2.3, GOLD_HI, fill=False)
    c.outline()
    return c.img


def icon_bear():  # 4: 熊爪 (Crimson-clawed Bear Paw)
    c = PixCanvas()
    # Main paw pad
    c.circle(16, 21, 6.2, CREAM)
    c.circle(16, 22, 4.4, TAN)
    c.circle(15, 20, 2.2, IVORY)
    # 4 toes + sharp vermilion claws
    for tx, ty in [(9, 13), (14, 11), (19, 11), (23, 14)]:
        c.circle(tx, ty, 2.3, CREAM)
        c.p(tx, ty, TAN)
        # Sharp claw above each toe
        c.p(tx, ty - 3, HOT)
        c.p(tx, ty - 4, HOT_HI)
        c.p(tx + (1 if tx > 16 else -1), ty - 5, HOT_HI)
    c.outline()
    return c.img


def icon_swing():  # 5: 摆锤 (Brass Pendulum)
    c = PixCanvas()
    c.rect(13, 4, 18, 5, GOLD)
    for y in range(6, 17, 2):
        c.p(16, y, GOLD_HI)
        c.p(16, y + 1, BRASS)
    # Swinging brass bob
    c.circle(16, 20, 5.2, GOLD)
    c.circle(14, 18, 2.4, GOLD_HI)
    c.circle(18, 22, 2.2, BRASS)
    c.line(16, 25, 16, 28, GOLD)
    # Motion arcs
    for a in (-0.5, -0.25, 0.0, 0.25, 0.5):
        c.p(16 - 9 * cos(a), 20 + 7 * sin(a), CREAM)
        c.p(16 + 9 * cos(a), 20 + 7 * sin(a), CREAM)
    c.outline()
    return c.img


def icon_bookend():  # 6: 回环 (Mobius Infinity Ribbon)
    c = PixCanvas()
    for i in range(64):
        t = i * 2 * pi / 64
        x = 16 + 10.5 * sin(t)
        y = 16 + 5.8 * sin(2 * t)
        col = IVORY if cos(t) > 0.2 else (COOL if sin(t) > 0 else HOT)
        c.circle(x, y, 1.8, col)
    # Crisp highlight pass
    for i in range(64):
        t = i * 2 * pi / 64
        if cos(t) > 0.4:
            c.p(16 + 10.5 * sin(t), 15.2 + 5.8 * sin(2 * t), GOLD_HI)
    c.outline()
    return c.img


def icon_ceiling():  # 7: 天台 (Art-Deco Skyscraper with beacon)
    c = PixCanvas()
    c.rect(7, 19, 24, 28, CREAM)
    c.rect(10, 14, 21, 28, IVORY)
    c.rect(13, 10, 18, 28, GOLD_HI)
    c.rect(15, 5, 16, 10, GOLD)
    # Glowing teal windows
    for y in range(12, 27, 3):
        c.p(15, y, COOL_DK)
        c.p(16, y, COOL)
        if y >= 15:
            c.p(12, y, COOL_DK)
            c.p(19, y, COOL_DK)
        if y >= 20:
            c.p(9, y, COOL_DK)
            c.p(22, y, COOL_DK)
    # Vermilion beacon rays at peak
    for dx, dy in [(-4, -2), (-5, 1), (4, -2), (5, 1), (-2, -4), (2, -4)]:
        c.line(16 + dx // 2, 7 + dy // 2, 16 + dx, 7 + dy, HOT)
    c.outline()
    return c.img


def icon_wave():  # 8: 潮头 (Curling Jade-Ivory Wave)
    c = PixCanvas()
    # Swelling jade wave body
    c.circle(15, 19, 9.2, COOL_DK)
    c.circle(16, 18, 7.6, COOL)
    # Cut hollow under curl
    c.circle(18, 17, 4.5, BG)
    # Frothy ivory crest curling right
    for i in range(24):
        a = pi * 0.95 + i * pi * 0.85 / 24
        x = 16 + 7.5 * cos(a)
        y = 16 + 7.5 * sin(a)
        c.circle(x, y, 1.8, IVORY)
    c.rect(6, 24, 26, 27, COOL_DK)
    c.rect(8, 23, 25, 24, HOT)  # vermilion undertow accent
    for sx, sy in [(21, 9), (24, 12), (25, 8), (11, 8)]:
        c.p(sx, sy, IVORY)
    c.outline()
    return c.img


def icon_match():  # 9: 双生 (Twin Vermilion Cherries)
    c = PixCanvas()
    c.line(17, 7, 11, 18, COOL)
    c.line(17, 7, 21, 19, COOL)
    # Leaf
    c.rect(10, 7, 16, 9, COOL)
    c.rect(11, 7, 14, 8, COOL_HI)
    # Twin cherries
    for cx, cy in [(11, 21), (21, 22)]:
        c.circle(cx, cy, 4.6, HOT_DK)
        c.circle(cx - 0.5, cy - 0.5, 3.8, HOT)
        c.circle(cx - 1.5, cy - 1.8, 1.3, IVORY)
    c.outline()
    return c.img


def icon_rebound():  # 10: 回潮 (Art-Deco Boomerang)
    c = PixCanvas()
    for i in range(22):
        t = i / 21.0
        # Curved V boomerang
        if t < 0.5:
            u = t * 2
            x = 7 + u * 13
            y = 24 - u * 11
        else:
            u = (t - 0.5) * 2
            x = 20 + u * 5
            y = 13 - u * 7
        col = IVORY
        if t < 0.18 or t > 0.82:
            col = HOT
        elif 0.25 < t < 0.36:
            col = COOL
        elif 0.45 < t < 0.58:
            col = GOLD
        c.circle(x, y, 2.2, col)
    # Motion lines
    c.line(8, 13, 15, 7, GOLD_HI)
    c.line(17, 24, 24, 17, GOLD)
    c.outline()
    return c.img


def icon_watch():  # 11: 怀表 (Gold Pocket Watch)
    c = PixCanvas()
    c.rect(14, 4, 17, 7, GOLD)
    c.circle(16, 17, 9.0, GOLD)
    c.circle(16, 17, 7.6, BRASS)
    c.circle(16, 17, 6.8, IVORY)
    # Crimson Art-Deco sunburst at 6 o'clock
    c.circle(16, 22, 2.5, HOT)
    # Hands
    c.line(16, 17, 16, 11, INK)
    c.line(16, 17, 20, 15, INK)
    c.p(16, 17, HOT)
    # 12/3/9 tick marks
    for tx, ty in [(16, 11), (22, 17), (10, 17)]:
        c.p(tx, ty, INK)
    c.outline()
    return c.img


def icon_anchor():  # 12: Anchor
    c = PixCanvas()
    c.circle(16, 8, 2.6, GOLD_HI, fill=False)
    c.rect(15, 10, 16, 25, GOLD)
    c.rect(11, 13, 20, 14, GOLD_HI)
    for i in range(20):
        a = pi * 0.15 + i * pi * 0.7 / 19
        c.circle(16 + 8 * cos(a), 19 + 7 * sin(a), 1.3, GOLD)
    c.rect(7, 19, 10, 21, HOT)
    c.rect(21, 19, 24, 21, HOT)
    c.outline()
    return c.img


def icon_keys():  # 13: Crossed Brass Keys
    c = PixCanvas()
    c.line(9, 9, 23, 23, GOLD)
    c.line(23, 9, 9, 23, GOLD_HI)
    c.circle(9, 9, 3.2, GOLD_HI, fill=False)
    c.circle(23, 9, 3.2, GOLD_HI, fill=False)
    c.rect(21, 21, 25, 24, BRASS)
    c.rect(7, 21, 11, 24, BRASS)
    c.outline()
    return c.img


def icon_envelope():  # 14: Wax-sealed Contract Envelope
    c = PixCanvas()
    c.rect(5, 9, 26, 23, IVORY)
    c.rect(6, 10, 25, 22, CREAM)
    c.line(6, 10, 16, 17, TAN)
    c.line(25, 10, 16, 17, TAN)
    c.line(6, 22, 13, 16, TAN)
    c.line(25, 22, 19, 16, TAN)
    # Crimson wax seal!
    c.circle(16, 16, 3.8, HOT_DK)
    c.circle(16, 16, 2.8, HOT)
    c.p(15, 15, HOT_HI)
    c.p(16, 16, GOLD_HI)
    c.outline()
    return c.img


def icon_bell():  # 15: Closing Brass Bell
    c = PixCanvas()
    c.rect(14, 7, 17, 9, GOLD_HI)
    c.rect(15, 9, 16, 11, BRASS)
    # Dome
    for y in range(11, 22):
        t = (y - 11) / 10.0
        hw = int(2 + 8.5 * sin(t * pi * 0.5))
        c.rect(16 - hw, y, 16 + hw, y, GOLD if y < 18 else BRASS)
        if hw >= 4 and y < 19:
            c.rect(16 - hw + 2, y, 16 - hw + 3, y, GOLD_HI)
    c.rect(7, 19, 25, 20, INK)  # enamel waist
    c.rect(5, 22, 26, 26, SLATE_DK)
    c.rect(6, 23, 25, 23, GOLD)
    c.outline()
    return c.img


def icon_raven_badge():  # Bonus badge for cabinet
    c = PixCanvas()
    c.circle(17, 15, 9, HOT)
    c.circle(18, 17, 6, INK)
    c.rect(8, 15, 16, 17, SLATE)
    c.rect(6, 16, 10, 17, IVORY)
    c.p(16, 14, GOLD_HI)
    c.outline()
    return c.img


def build_sheet(icons, out_path: Path):
    sheet = Image.new("RGBA", (128, 128), BG)
    for idx, fn in enumerate(icons):
        tile = fn()
        sheet.paste(tile, ((idx % 4) * 32, (idx // 4) * 32))
    # Save native 128x128 (or 2x 256x256 nearest) for ultra-clean crispness
    up = sheet.resize((256, 256), Image.Resampling.NEAREST)
    up.save(out_path)
    print(f"Saved crisp pixel sheet {out_path} ({up.size[0]}x{up.size[1]})")


if __name__ == "__main__":
    relic_icons = [
        icon_buffer, icon_rebate, icon_dividend, icon_bull,
        icon_bear, icon_swing, icon_bookend, icon_ceiling,
        icon_wave, icon_match, icon_rebound, icon_watch,
        icon_anchor, icon_keys, icon_envelope, icon_bell,
    ]
    build_sheet(relic_icons, OUT_DIR / "relics.png")
    # Cabinet uses slot 14 (pocket watch) for restart dialog; populate uniform 4x4 grid!
    cabinet_icons = [
        icon_bell, icon_bull, icon_bear, icon_ceiling,
        icon_swing, icon_bookend, icon_keys, icon_dividend,
        icon_wave, icon_rebate, icon_rebound, icon_match,
        icon_anchor, icon_envelope, icon_watch, icon_raven_badge,
    ]
    build_sheet(cabinet_icons, OUT_DIR / "cabinet.png")
