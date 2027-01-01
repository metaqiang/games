"""Draw the original fonts for Borrowed Moonlight. Rebuild with Python and fontTools."""
from pathlib import Path
import unicodedata as ud

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

OUT = Path(__file__).resolve().parents[1] / 'game/assets/fonts'
# One cell is 1/12 em. A heavier stem in the display cut always grows
# *inside* the letter, so a selected item keeps its line breaks.
GLYPHS = {}
STEMS = {}


def ink(char, pattern, top=8, stems=()):
    pixels = {(x, top - 1 - y) for y, row in enumerate(pattern.split('/'))
              for x, cell in enumerate(row) if cell == '#'}
    GLYPHS[char] = pixels
    STEMS[char] = stems


# Broad bowls, tapered diagonals, short bracketed serifs. Stem columns
# are specified from the left, negative ink directions use a tuple.
CAPS = {
    'A': ('..##../.#..#/.#..#/#....#/#....#/######/#....#/#....#', (0,)),
    'B': ('#####/#....#/#....#/#####/#....#/#....#/#....#/#####', (0,)),
    'C': ('..###./.#...#/#....#/#/#/#....#/.#...#/..###', (0,)),
    'D': ('####/#...#/#....#/#....#/#....#/#....#/#...#/####', (0,)),
    'E': ('######/#....#/#/####/#/#/#....#/######', (0,)),
    'F': ('######/#....#/#/####/#/#/#/##', (0,)),
    'G': ('..###/.#...#/#/#/#..###/#....#/.#...#/..###', (0,)),
    'H': ('##..##/#....#/#....#/######/#....#/#....#/#....#/##..##', (0, (5, -1))),
    'I': ('###/.#/.#/.#/.#/.#/.#/###', (1,)),
    'J': ('..###/...#/...#/...#/...#/...#/#..#/.##', ((3, -1),)),
    'K': ('##...#/#...#/#..#/###/#..#/#...#/#...#/##...#', (0,)),
    'L': ('##/#/#/#/#/#/#....#/######', (0,)),
    'M': ('#.....#/##...##/#.#.#.#/#..#..#/#..#..#/#.....#/#.....#/##...##', (0,(6,-1))),
    'N': ('#....#/##...#/#.#..#/#.#..#/#..#.#/#..#.#/#...##/#....#', (0,)),
    'O': ('..###/.#...#/#.....#/#.....#/#.....#/#.....#/.#...#/..###', (0,(6,-1))),
    'P': ('#####/#....#/#....#/#....#/#####/#/#/##', (0,(5,-1))),
    'Q': ('..###/.#...#/#.....#/#.....#/#.....#/#..#..#/.#..##/..###/.....##', (0,(6,-1))),
    'R': ('#####/#....#/#....#/#....#/####/#..#/#...#/##...#', (0,)),
    'S': ('.####/#....#/#/.##/...##/.....#/#....#/.####', (0,(5,-1))),
    'T': ('#######/#..#..#/...#/...#/...#/...#/...#/..###', (3,)),
    'U': ('##..##/#....#/#....#/#....#/#....#/#....#/#....#/.####', (0,)),
    'V': ('#.....#/#.....#/.#...#/.#...#/.#...#/..#.#/..#.#/...#', (0,1)),
    'W': ('#.......#/#.......#/#...#...#/#...#...#/.#.#.#.#/.#.#.#.#/.##...##/.#.....#', (0,(8,-1))),
    'X': ('#....#/#....#/.#..#/..##/..##/.#..#/#....#/#....#', (0,(5,-1))),
    'Y': ('#.....#/.#...#/.#...#/..#.#/...#/...#/...#/..###', (3,)),
    'Z': ('######/#....#/....#/...#/..#/.#/#....#/######', ()),
}
for ch, (pattern, thick) in CAPS.items():
    ink(ch, pattern, 8, thick)

# A small hook on ascenders. Keep the opening in c, e and s large at 12 px.
LOWER = {
    'a': ('.###/....#/.####/#...#/#...#/.####', ((4,-1),)),
    'b': ('##/.#/.#/.####/.#...#/.#...#/.#...#/.#...#/.####', (1,)),
    'c': ('.###/#...#/#/#/#...#/.###', (0,)),
    'd': ('...##/....#/....#/.####/#...#/#...#/#...#/#...#/.####', ((4,-1),)),
    'e': ('.###/#...#/#####/#/#...#/.###', (0,)),
    'f': ('..##/.#/.#/####/.#/.#/.#/.#/##', (1,)),
    'g': ('.####/#...#/#...#/#...#/.####/....#/#...#/.###', ((4,-1),)),
    'h': ('##/.#/.#/.#.##/.##..#/.#...#/.#...#/.#...#/.#...#', (1,)),
    'i': ('.#/./##/.#/.#/.#/.#/###', (1,)),
    'j': ('..#/./.##/..#/..#/..#/..#/..#/..#/##', ((2,-1),)),
    'k': ('##/.#/.#/.#..#/.#.#/.##/.#.#/.#..#/.#..#', (1,)),
    'l': ('##/.#/.#/.#/.#/.#/.#/.#/..#', (1,)),
    'm': ('##..##/#.##..#/#..#..#/#..#..#/#..#..#/#..#..#', (0,)),
    'n': ('#.##/##..#/#...#/#...#/#...#/#...#', (0,)),
    'o': ('.###/#...#/#...#/#...#/#...#/.###', (0,)),
    'p': ('####/#...#/#...#/#...#/#...#/####/#/#', (0,)),
    'q': ('.####/#...#/#...#/#...#/#...#/.####/....#/....#', ((4,-1),)),
    'r': ('#.##/##.#/#/#/#/##', (0,)),
    's': ('.####/#/.##/...##/....#/####', (0,(4,-1))),
    't': ('.#/.#/####/.#/.#/.#/.#../..##', (1,)),
    'u': ('#...#/#...#/#...#/#...#/#..##/.##.#', (0,)),
    'v': ('#...#/#...#/#...#/.#.#/.#.#/..#', (0,)),
    'w': ('#.....#/#..#..#/#..#..#/#..#..#/.##.##/.#...#', (0,(6,-1))),
    'x': ('#...#/.#.#/..#/..#/.#.#/#...#', (2,)),
    'y': ('#...#/#...#/#...#/#...#/.####/....#/...#/###', ((4,-1),)),
    'z': ('#####/....#/...#/..#/.#/#####', ()),
}
for ch, (pattern, thick) in LOWER.items():
    ink(ch, pattern.replace(' ', ''), 9 if ch in 'bdfhkl' else 8 if ch in 'ijt' else 6, thick)

# Tabular numbers. Zero has a glint inside to separate it from O.
for i, rows in enumerate([
    '.###/#...#/#...#/#..##/##..#/#...#/#...#/.###',
    '..#/.##/..#/..#/..#/..#/..#/.###',
    '.###/#...#/....#/...#/..#/.#/#...#/#####',
    '####/....#/....#/.###/....#/....#/#...#/.###',
    '...#/..##/.#.#/#..#/#..#/#####/...#/...#',
    '#####/#/#/####/....#/....#/#...#/.###',
    '..##/.#/#/####/#...#/#...#/#...#/.###',
    '#####/#...#/....#/...#/..#/..#/.#/.#',
    '.###/#...#/#...#/.###/#...#/#...#/#...#/.###',
    '.###/#...#/#...#/#...#/.####/....#/...#/.##',
]):
    ink(str(i), rows, 8, ((4,-1),) if i in (2,3,5,7,9) else (2,) if i==1 else (0,))

for ch, (top, rows) in {
    '.': (2,'##/##'), ',': (2,'.#/.#/#'), ':':(6,'#/#/././#/#'), ';':(6,'.#/.#/././.#/.#/#'),
    '·': (5,'##/##'), '!':(8,'#/#/#/#/#/./#/#'), '¡':(6,'#/#/./#/#/#/#/#'),
    '?':(8,'.###/#...#/....#/...#/..#/./..#/..#'), '¿':(6,'..#/..#/./..#/.#/#/#...#/.###'),
    "'":(9,'#/#'), '"':(9,'#.#/#.#'), '’':(9,'.#/.#/#'), '‘':(9,'.#/ #/#'),
    '“':(9,'.#..#/#..#/#..#'), '”':(9,'.#..#/.#..#/#..#'), '…':(1,'#.#.#'),
    '-':(4,'####'), '–':(4,'######'), '—':(4,'#########'), '_':(0,'#####'),
    '/':(8,'...#/...#/..#/..#/.#/.#/#/#'), '+':(6,'..#/..#/#####/..#/..#'),
    '=':(5,'#####/./#####'), '×':(6,'#...#/.#.#/..#/.#.#/#...#'),
    '°':(9,'.##/#..#/#..#/.##'), '%':(8,'.#...#/#.#..#/.#..#/...#/..#/.#..#/#..#.#/#...#'),
    '&':(8,'.##/#..#/#..#/.##/.##..#/#..##/#...#/.###.#'),
    '(': (9,'..#/.#/#/#/#/#/#/#/.#/..#'), ')':(9,'#/.#/..#/..#/..#/..#/..#/..#/.#/#'),
    '[':(9,'###/#/#/#/#/#/#/#/#/###'), ']':(9,'###/..#/..#/..#/..#/..#/..#/..#/..#/###'),
}.items():
    ink(ch, rows.replace(' ','').strip('/'), top)

# Russian shares some drawings with the Latin alphabet. The remaining
# capitals and lowercase letters use their own skeletons and descenders.
for target, source in zip('АВЕКМНОРСТХаеорсху','ABEKMHOPCTXaeopcxy', strict=True):
    GLYPHS[target] = GLYPHS[source]
    STEMS[target] = STEMS[source]

for ch, pattern in {
    'Б':'######/#/#/#####/#....#/#....#/#....#/#####',
    'Г':'#####/#...#/#/#/#/#/#/##',
    'Д':'..####/..#..#/..#..#/..#..#/..#..#/.#...#/.#...#/#######/#.....#/#.....#',
    'Ж':'#...#...#/#...#...#/.#..#..#/..#####/.#..#..#/.#..#..#/#...#...#/#...#...#',
    'З':'.####/#....#/.....#/..###/.....#/.....#/#....#/.####',
    'И':'#....#/#...##/#..#.#/#..#.#/#.#..#/#.#..#/##...#/#....#',
    'Л':'..####/..#..#/..#..#/..#..#/..#..#/.#...#/.#...#/#....#',
    'П':'######/#....#/#....#/#....#/#....#/#....#/#....#/##..##',
    'У':'#....#/#....#/.#..#/.#..#/..##/...#/..#/##',
    'Ф':'...#/.#####/#..#..#/#..#..#/#..#..#/.#####/...#/...#',
    'Ц':'#....#/#....#/#....#/#....#/#....#/#....#/#....#/#######/......#/......#',
    'Ч':'#....#/#....#/#....#/#....#/.#####/.....#/.....#/.....#',
    'Ш':'#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/#######',
    'Щ':'#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/########/.......#/.......#',
    'Ъ':'###/#.#/..#/..#####/..#....#/..#....#/..#....#/..#####',
    'Ы':'#......#/#......#/#......#/####...#/#...#..#/#...#..#/#...#..#/####...#',
    'Ь':'#/#/#/#####/#....#/#....#/#....#/#####',
    'Э':'.####/#....#/.....#/..####/.....#/.....#/#....#/.####',
    'Ю':'#...###/#..#...#/#..#...#/####...#/#..#...#/#..#...#/#..#...#/#...###',
    'Я':'.#####/#....#/#....#/#....#/.#####/...#.#/..#..#/.#...#',
    'б':'....#/.###/#/####/#...#/#...#/#...#/#...#/.###',
    'в':'####/#...#/####/#...#/#...#/####',
    'г':'#####/#...#/#/#/#/#',
    'д':'..###/..#.#/..#.#/.#..#/.#..#/######/#....#/#....#',
    'ж':'#..#..#/.#.#.#/..###/.#.#.#/.#.#.#/#..#..#',
    'з':'####/....#/..##/....#/....#/####',
    'и':'#...#/#..##/#.#.#/#.#.#/##..#/#...#',
    'к':'#...#/#..#/###/#..#/#..#/#...#',
    'л':'..###/..#.#/..#.#/.#..#/.#..#/#...#',
    'м':'#.....#/##...##/#.#.#.#/#..#..#/#.....#/#.....#',
    'н':'#...#/#...#/#####/#...#/#...#/#...#',
    'п':'#####/#...#/#...#/#...#/#...#/#...#',
    'т':'#####/..#/..#/..#/..#/..#',
    'ф':'...#/...#/.#####/#..#..#/#..#..#/#..#..#/#..#..#/.#####/...#/...#',
    'ц':'#...#/#...#/#...#/#...#/#...#/######/.....#/.....#',
    'ч':'#...#/#...#/#...#/.####/....#/....#',
    'ш':'#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/#######',
    'щ':'#..#..#/#..#..#/#..#..#/#..#..#/#..#..#/########/.......#/.......#',
    'ъ':'##/.#/.####/.#...#/.#...#/.####',
    'ы':'#.....#/#.....#/####..#/#...#.#/#...#.#/####..#',
    'ь':'#/#/####/#...#/#...#/####',
    'э':'.###/....#/..###/....#/....#/.###',
    'ю':'#..###/#.#...#/###...#/#.#...#/#.#...#/#..###',
    'я':'.####/#...#/#...#/.####/.#..#/#...#',
    'Ł':'.##/.#/.#..#/.#.#/.##/##/.#...#/.#####',
    'ł':'.#/.#/.#/.##/##/.#/.#/.#/..#',
    'ß':'.##/#..#/#..#/#.#/#..#/#...#/#...#/#...#/#.##',
    'ẞ':'.####/#....#/#...#/#..#/#...#/#....#/#....#/#.###',
    'œ':'.##.##/#..#..#/#..####/#..#/#..#..#/.##.##',
    'Œ':'.######/#..#/#..#/#..###/#..#/#..#/#..#/.######',
}.items():
    top = 9 if ch in 'бłß' else 8 if ch.isupper() or ch=='ф' else 6
    if ch in 'БГПЦШЩЫЬЮбвгкмнпцшыьщИиУßẞœŒ':
        thick = (0,)
    elif ch in 'ДЛЯЧдлчяЭэЗз':
        thick = ((max(map(len, pattern.split('/'))) - (2 if ch in 'Дд' else 1), -1),)
    elif ch in 'ЖжФфт':
        thick = (max(map(len, pattern.split('/'))) // 2,)
    elif ch in 'łŁъЪ':
        thick = (2 if ch == 'Ъ' else 1,)
    else:
        thick = ()
    ink(ch, pattern, top, thick)


def ornament(letter):
    plain, *marks = ud.normalize('NFD', letter)
    base = GLYPHS[plain].copy()
    if not marks:
        return base
    # Draw the dotless accented i and optically centre every mark.
    if plain=='i':
        base.discard((1,7))
    mx = max(x for x,y in base)//2
    top = max(y for x,y in base)+2
    accents={
        '\u0300': [(-1,1),(0,0)], '\u0301': [(1,1),(0,0)],
        '\u0302': [(-1,0),(0,1),(1,0)], '\u0303': [(-1,0),(0,1),(1,0),(2,1)],
        '\u0307': [(0,0)], '\u0308': [(-1,0),(1,0)],
        '\u0306': [(-1,1),(0,0),(1,1)],
    }
    for mark in marks:
        if mark=='\u0327':
            base.update([(mx,-1),(mx+1,-1),(mx,-2),(mx-1,-2)])
        elif mark=='\u0328':
            at=max(x for x,y in base if y==0)
            base.update([(at-1,-1),(at-1,-2),(at,-2)])
        else:
            base.update((mx+dx,top+dy) for dx,dy in accents[mark])
    return base


def display_ink(letter, base):
    """Cut half-cell steps into the large face, preserving small counters."""
    plain = ud.normalize('NFD', letter)[0]
    cells = {(2*x+i, 2*y+j) for x,y in base for i in (0,1) for j in (0,1)}
    for stem in STEMS[plain]:
        col, side = stem if isinstance(stem, tuple) else (stem, 1)
        edge = 2*col + (2 if side == 1 else -1)
        for x,y in GLYPHS[plain] & base:
            if x != col or not ((x,y+1) in base or (x,y-1) in base):
                continue
            if (x+side,y) not in base and (x+2*side,y) in base:
                continue
            cells.update([(edge,2*y),(edge,2*y+1)])
            # A small inward foot echoes the serif on the painted wordmark.
            if y == 0 and (x,-1) not in base and (x,2) in base:
                cells.add((edge+side,0))
    # Join diagonal strokes across the corners of the original 12px grid.
    for x,y in base:
        for dx in (-1,1):
            if (x+dx,y+1) in base and (x+dx,y) not in base and (x,y+1) not in base:
                cx = x*2 + (2 if dx==1 else 0)
                cells.update([(cx,2*y+1),(cx-1,2*y+2)] if dx==1 else
                             [(cx-1,2*y+1),(cx,2*y+2)])
    return cells


def outline(cells, side, unit=100):
    """Trace clockwise exterior contours and counter-clockwise counters."""
    edges=set()
    for x,y in cells:
        ring=[(x,y),(x,y+1),(x+1,y+1),(x+1,y),(x,y)]
        for a,b in zip(ring,ring[1:]):
            if (b,a) in edges:
                edges.remove((b,a))
            else:
                edges.add((a,b))
    pen=TTGlyphPen(None)
    while edges:
        p,q=min(edges)
        points=[p]
        while True:
            edges.remove((p,q))
            if q==points[0]:
                break
            dx,dy=q[0]-p[0],q[1]-p[1]
            for tx,ty in [(dy,-dx),(dx,dy),(-dy,dx)]:
                n=(q[0]+tx,q[1]+ty)
                if (q,n) in edges:
                    if (tx,ty)!=(dx,dy):
                        points.append(q)
                    p,q=q,n
                    break
            else:
                raise ValueError('Broken contour')
        for i,(x,y) in enumerate(points):
            (pen.moveTo if i==0 else pen.lineTo)((x*unit+side,y*unit))
        pen.closePath()
    return pen.glyph()


def build(display):
    suffix='Display' if display else 'Text'
    family='Moonquay '+suffix
    glyphs={'.notdef':outline(set(),0)}
    metrics={'.notdef':(600,0)}
    accents='àáâãäçèéêëìíîïñòóôõöùúûüýÿąćęńśźżйё'
    alphabet=sorted(set(GLYPHS)|set(accents+accents.upper()+' \u00a0'))
    mapping={}
    for ch in alphabet:
        key='uni%04X'%ord(ch)
        mapping[ord(ch)]=key
        cells=ornament(ch) if not ch.isspace() else set()
        gap=100
        width=max((x for x,y in cells),default=1)+1
        if ch.isspace():
            width=3
        if ch.isdigit():
            width=5
        # Keep the optical side bearing even for narrow punctuation.
        pad=50
        if ch in "ltiIJj:;'!’.":
            gap+=50
        unit=50 if display else 100
        if display and cells:
            cells=display_ink(ch,cells)
        lsb=pad+min((x*unit for x,y in cells),default=-pad)
        glyphs[key]=outline(cells,pad,unit)
        metrics[key]=(width*100+gap,lsb)
    f=FontBuilder(1200,isTTF=True)
    f.font.recalcTimestamp=False
    f.font['head'].created=f.font['head'].modified=3860000000
    f.setupGlyphOrder(list(glyphs))
    f.setupCharacterMap(mapping)
    f.setupGlyf(glyphs)
    f.setupHorizontalMetrics(metrics)
    f.setupHorizontalHeader(ascent=1100,descent=-300)
    f.setupOS2(sTypoAscender=1100,sTypoDescender=-300,usWinAscent=1100,usWinDescent=300,
               sCapHeight=800,sxHeight=600,usWeightClass=600 if display else 400)
    f.setupNameTable(dict(familyName=family,styleName="Regular",uniqueFontIdentifier=family+" 1.000",
                          fullName=family,psName=family.replace(" ","-"),version="Version 1.000"))
    f.setupPost()
    f.setupMaxp()
    path=OUT/('moonquay_'+suffix.lower()+'.ttf')
    f.save(path)
    print(path, len(mapping), 'characters')


if __name__=='__main__':
    build(False)
    build(True)
