"""Draw the original Closing Bell price numerals. Rebuild with Python + fontTools."""
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

# Each row is a bit mask, top first. The shared baseline and 12-unit em
# put mixed amounts and Ark Pixel captions on the same writing line.
GLYPHS = {
    "0": "3e 7f 63 63 63 63 63 63 7f 3e",
    "1": "0e 1e 3e 0e 0e 0e 0e 0e 3f 3f",
    "2": "3e 7f 63 03 07 1e 38 70 7f 7f",
    "3": "3e 7f 63 03 1e 1f 03 63 7f 3e",
    "4": "07 0f 1f 3b 73 63 7f 7f 03 03",
    "5": "7f 7f 60 60 7e 7f 03 63 7f 3e",
    "6": "1e 3e 70 60 7e 7f 63 63 7f 3e",
    "7": "7f 7f 03 07 0e 1c 1c 1c 1c 1c",
    "8": "3e 7f 63 63 3e 7f 63 63 7f 3e",
    "9": "3e 7f 63 63 7f 3f 03 07 3e 3c",
    "$": "08 3e 7f 68 78 3e 0f 0b 7f 3e 08",
    "+": "00 00 0c 0c 3f 3f 0c 0c 00 00",
    "-": "00 00 00 00 3f 3f 00 00 00 00",
    "×": "00 00 33 3f 1e 1e 3f 33 00 00",
    "%": "00 63 67 0e 1c 38 73 63 00 00",
    "/": "03 03 06 06 0c 0c 18 18 30 30",
    ".": "00 00 00 00 00 00 00 03 03 03",
    ",": "00 00 00 00 00 00 00 03 03 03 01 02",
    ":": "00 00 03 03 03 00 00 03 03 03",
    "#": "00 12 12 7f 36 36 7f 24 24 00",
    "!": "07 07 07 07 07 02 00 07 07 07",
    "?": "3e 7f 63 07 0e 1c 00 1c 1c 1c",
}

def draw(symbol, bitmap):
    pen = TTGlyphPen(None)
    rows = bytes.fromhex(bitmap)
    width = 7 if symbol.isdigit() else max(rows).bit_length()
    # Remove interior edges so scaling the font cannot introduce hairlines.
    edges = set()
    for y, row in enumerate(rows):
        for x in range(width):
            if not row & (1 << (width - x - 1)):
                continue
            box = [(x,y), (x+1,y), (x+1,y+1), (x,y+1)]
            for a,b in zip(box, box[1:] + box[:1]):
                if (b,a) in edges:
                    edges.remove((b,a))
                else:
                    edges.add((a,b))
    while edges:
        start, cur = min(edges)
        edges.remove((start,cur))
        points = [start]
        while cur != start:
            points.append(cur)
            dest = min(b for a,b in edges if a == cur)
            edges.remove((cur,dest))
            cur = dest
        simplified = []
        for a,b,c in zip(points[-1:] + points[:-1], points, points[1:] + points[:1]):
            if a[0] != c[0] and a[1] != c[1]:
                simplified.append((b[0] * 100 + 50, 970 - b[1]*100))
        pen.moveTo(simplified[0])
        for point in simplified[1:]:
            pen.lineTo(point)
        pen.closePath()
    return pen.glyph(), (width+1)*100

def main():
    font = FontBuilder(1200, isTTF=True)
    glyphs = {".notdef": TTGlyphPen(None).glyph()}
    metrics = {".notdef": (600, 0)}
    cmap = {}
    for symbol, bitmap in GLYPHS.items():
        name = f"uni{ord(symbol):04X}"
        cmap[ord(symbol)] = name
        glyph, advance = draw(symbol, bitmap)
        glyphs[name] = glyph
        glyph.recalcBounds(None)
        metrics[name] = (advance, glyph.xMin)
    cmap[ord("−")] = cmap[ord("-")]
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap(cmap)
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics(metrics)
    font.setupHorizontalHeader(ascent=1100, descent=-300)
    font.setupNameTable({"familyName":"Closing Bell Counter", "styleName":"Regular",
                         "uniqueFontIdentifier":"Finbone-Counter-1.0", "fullName":"Closing Bell Counter",
                         "psName":"ClosingBellCounter", "version":"Version 1.0"})
    font.setupOS2(sTypoAscender=1100, sTypoDescender=-300, usWinAscent=1100, usWinDescent=300)
    font.setupPost()
    font.font["head"].created = font.font["head"].modified = 3881692800
    font.font.recalcTimestamp = False
    font.save(Path(__file__).resolve().parents[1] / "game/fonts/counter.ttf")

if __name__ == "__main__":
    main()
