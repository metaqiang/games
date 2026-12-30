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

# Use player numbers, including the first and last stops on Duskbridge.
LESSONS = [
    (1, "相邻灭火", "Linked flames"),
    (2, "水影", "Water shadows"),
    (3, "转动棋盘", "Board rotation"),
    (4, "落差与影长", "Shadow length"),
    (6, "冰面滑行", "Ice"),
    (7, "冰上截停", "Stopping on ice"),
    (8, "火影", "Fire shadows"),
    (10, "水影成桥", "Shadow bridges"),
    (18, "暮桥岛终点", "Island finale"),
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
        if number > 18 or island["id"] != level["island"]:
            raise ValueError(f"Unexpected Demo puzzle {number}")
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
        text(146, "Welcome to Tideport,", 18, "Italic")
        text(175, "Explore two islands with 18 puzzles and three bonus challenges.", 14, prose)
        text(205, "Light five lanterns to reach Duskbridge and unlock Routes Ahead.", 13.5, strong, RED)
        text(229, "On the map, press T to try a moving courtyard, an echo drop or a ride on a shadow.", 13.5, prose)
        text(253, "Need a clue? Press Esc. Select a locked island on the map for a glimpse of what’s next.", 13.5, prose)
    else:
        text(146, "致试玩者", 16, strong, spacing=1)
        text(175, "欢迎来到《借月》。两座岛上有 18 道谜题，还有 3 道试玩专属挑战。", 13.5, prose)
        text(205, "在潮汐港点亮五盏海灯，暮桥岛和「未来航线」就会一同开放。", 13.5, strong, RED)
        text(229, "在海图上按 T，试试推着金院走，让水滴模仿脚步，或搭影桥渡海。", 13, prose)
        text(253, "卡关时按 Esc 看线索。想知道远方有什么？在群岛海图上选中一座锁定的岛。", 13, prose)

    text(296, "Along the way" if en else "沿途看点", 16 if en else 13, strong, RED)
    rule(314)
    columns = (LEFT, LEFT + 48, LEFT + 173, LEFT + 337, RIGHT + 8)
    labels = ("No.", "Island", "Puzzle", "Look for") if en else ("编号", "岛屿", "关卡", "看点")
    for j, label in enumerate(labels):
        text(339, label, 11, strong, GREY, columns[j], columns[j + 1] - 8)
    for i, row in enumerate(lesson_rows(en)):
        y = 370 + 32 * i
        for j, value in enumerate(row):
            text(y, value, 12.5 if en else 12, "Bold" if j == 0 else prose,
                 [RED, GREY, INK, INK][j], columns[j], columns[j + 1] - 8)
    rule(650)

    if en:
        text(690, "Which puzzle made you curious about the islands ahead? I’d love to hear why.", 14, prose)
    else:
        text(690, "哪一道谜题最让你想去下一座岛？很想听听你那一刻的想法。", 13, prose)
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
