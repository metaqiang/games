"""Typeset the bilingual Demo letter on macOS with ReportLab before exporting."""
import json
from pathlib import Path
from campaign_order import in_play_order

from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import A4
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
FONTS = Path("/System/Library/Fonts/Supplemental")
OUT = ROOT / "docs/playtest/README.pdf"
CAMPAIGN = json.loads((GAME / "data/levels.json").read_text(encoding="utf-8"))
CHAPTERS, LEVELS = in_play_order(CAMPAIGN)
CONFIG = dict(line.split("=", 1) for line in (GAME / "project.godot").read_text().splitlines()
              if line.startswith(("config/name=", "config/version=")))
TITLE = json.loads(CONFIG["config/name"])
VERSION = json.loads(CONFIG["config/version"])
W, H = A4
LEFT, RIGHT = 60, W - 60
PAPER, INK, RED, GREY, RULE = "#FEFCF7", "#222B32", "#8B282B", "#5F5C54", "#C9C3B6"

# First encounters, in campaign order. No solutions or late-game highlights.
LESSONS = [
    (6, "冰面出现", "Ice"),
    (10, "水影成桥", "Shadow bridges"),
    (19, "走进金院", "The golden court"),
    (28, "传送环", "Portals"),
    (37, "菱镜倒影", "Reflections"),
    (49, "回声水滴", "The echo drop"),
    (55, "乘桥渡水", "Riding a bridge"),
    (64, "爆破降台", "Blasting ledges"),
    (73, "月冰", "Moon ice"),
]


def lesson_rows(en=False):
    previous = 0
    for number, zh, english in LESSONS:
        level = LEVELS[number - 1]
        if not previous < number or level["id"] % 9 != (number - 1) % 9:
            raise ValueError(f"Check the lesson order near {number}")
        previous = number
        name = "name_en" if en else "name_zh"
        island = CHAPTERS[(number - 1) // 9]
        # Violet Express introduces portals through play, without a HUD caption.
        introduced = ("".join(level["map"]).count("O") == 2 if number == 28
                      else level.get("teach"))
        if not introduced or island["id"] != level["island"]:
            raise ValueError(f"Missing lesson or island for {number}")
        yield f"{number:02}", island[name], level[name], english if en else zh


def setup():
    for name, family, index in [
        ("Song", "Songti", 6), ("SongBold", "Songti", 1), ("SongBlack", "Songti", 0),
        ("Bask", "Baskerville", 0), ("Bold", "Baskerville", 1), ("Italic", "Baskerville", 2),
    ]:
        pdfmetrics.registerFont(TTFont(name, str(FONTS / (family + ".ttc")), subfontIndex=index))
    OUT.parent.mkdir(parents=True, exist_ok=True)


def studio_signature(pdf, baseline):
    """Set the 24-unit pause-menu mark in the same ink as the signature."""
    name, face, size = "Finbone", "Italic", 23
    x = RIGHT - pdfmetrics.stringWidth(name, face, size)
    pdf.saveState()
    pdf.setFillColor(HexColor(INK))
    pdf.setFont(face, size)
    pdf.drawString(x, baseline, name)

    # Trace finbone.gd's resting pose as a single outline so shared
    # pixel edges don't leave hairlines at small viewing sizes.
    side, gap = 20, 9
    pdf.translate(x - gap - side, baseline + 7.5 - side / 2)
    pdf.scale(side / 24, side / 24)
    mark = pdf.beginPath()
    edge = [(0, 0)]
    for rib in (2, 6, 10):
        cut = [(rib + i, y) for i in range(5) for y in (2 * i, 2 * i + 2)]
        edge.extend(cut)
        edge.extend((u + 2, v) for u, v in reversed(cut))
    edge.append((24, 0))
    tail = [(i, j) for i in range(5) for j in (6 + i, 7 + i)]
    mark.moveTo(0, 0)
    for u, v in edge[1:]:
        mark.lineTo(u, v)
    for u, v in reversed(edge):
        mark.lineTo(u, 24 - v)
    for u, v in tail:
        mark.lineTo(u, 24 - v)
    mark.lineTo(5, 13)
    mark.lineTo(5, 11)
    for u, v in reversed(tail):
        mark.lineTo(u, v)
    mark.close()
    mark.rect(17, 14, 4, 4)
    pdf.drawPath(mark, stroke=0, fill=1, fillMode=0)  # even-odd
    pdf.restoreState()


def layout(pdf, en):
    def text(y, line, size, face, color=INK, x=LEFT, limit=RIGHT, align_right=False, spacing=0):
        width = pdfmetrics.stringWidth(line, face, size) + spacing * max(0, len(line) - 1)
        if width > limit - x + 0.1:
            raise ValueError(f"Overrun at {y} by {width - limit + x:.1f} pt: {line}")
        pen = pdf.beginText(limit - width if align_right else x, H - y)
        pen.setCharSpace(spacing)
        pen.setFont(face, size)
        pen.setFillColor(HexColor(color))
        pen.textOut(line)
        pen.setCharSpace(0)
        pdf.drawText(pen)

    def rule(y):
        pdf.setLineWidth(0.55)
        pdf.setStrokeColor(HexColor(RULE))
        pdf.line(LEFT, H - y, RIGHT, H - y)

    prose = "Bask" if en else "Song"
    strong = "Bold" if en else "SongBold"
    pdf.setFillColor(HexColor(PAPER))
    pdf.rect(0, 0, W, H, fill=1, stroke=0)
    if en:
        text(87, TITLE, 36, "Italic")
    else:
        text(87, "借月", 35, "SongBlack", spacing=5)
    text(86, "DEMO  " + VERSION, 10.2, "Bask", GREY, align_right=True, spacing=1.2)
    rule(108)

    if en:
        text(146, "Dear playtester,", 18, "Italic")
        text(175, "Thank you for taking the time to playtest Borrowed Moonlight.", 14, prose)
        text(205, "Press Esc, then type MOON for Developer mode and all 81 puzzles.", 13.5, strong, RED)
        text(229, "The fish at the bottom right turns gold. Repeat the sequence to switch back.", 13.5, prose)
        text(253, "In a puzzle, press H or the top face button to watch the solution.", 13.5, prose)
    else:
        text(146, "致试玩者", 16, strong, spacing=1)
        text(175, "谢谢你抽出时间参加《借月》的内测。", 13.5, prose)
        text(205, "按 Esc 暂停，输入 MOON 开启开发者模式，体验全部 81 关。", 13.5, strong, RED)
        text(229, "右下角的鱼标变成金色，表示已开启。再输一次即可关闭。", 13, prose)
        text(253, "关卡内按 H 或手柄上方面键（Y / △），观看本关解法。", 13, prose)

    text(296, "Where to discover new mechanics" if en else "新机制首次出现的关卡", 16 if en else 13, strong, RED)
    rule(314)
    columns = (LEFT, LEFT + 48, LEFT + 173, LEFT + 337, RIGHT + 8)
    labels = ("No.", "Island", "Puzzle", "Mechanic") if en else ("编号", "岛屿", "关卡", "新机制")
    for j, label in enumerate(labels):
        text(339, label, 11, strong, GREY, columns[j], columns[j + 1] - 8)
    for i, row in enumerate(lesson_rows(en)):
        y = 370 + 32 * i
        for j, value in enumerate(row):
            text(y, value, 12.5 if en else 12, "Bold" if j == 0 else prose,
                 [RED, GREY, INK, INK][j], columns[j], columns[j + 1] - 8)
    rule(650)

    if en:
        text(690, "I’d love to hear where you got stuck and when a puzzle suddenly made sense.", 14, prose)
    else:
        text(690, "很想听你说说，哪一关让你停留最久，又是哪一步让你豁然开朗。", 13, prose)
    studio_signature(pdf, H - 763)
    pdf.showPage()


if __name__ == "__main__":
    setup()
    target = OUT.with_suffix(".tmp")
    pdf = canvas.Canvas(str(target), pagesize=A4, pageCompression=1, invariant=True)
    pdf.setTitle("《借月》 · " + TITLE + " | 致试玩者 / A Letter to Playtesters")
    pdf.setAuthor("Finbone")
    for en in (False, True):
        layout(pdf, en)
    pdf.save()
    target.replace(OUT)
