"""Build the standalone TapTap H5 zip and a matching offline preview."""
from hashlib import sha256
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

from campaign_order import in_play_order

ROOT = Path(__file__).resolve().parents[1]
GAME, H5 = ROOT / 'game', ROOT / 'h5'
TARGET = ROOT / 'build/taptap-h5'
ASSETS = GAME / 'assets'
FILES = ('index.html', 'preload.js', 'rules.js', 'harbour.js', 'tabletop.js', 'porcelain.js', 'sprout.js', 'board.js', 'run.js', 'hud.js', 'game.js', 'tap.js')


def rescue_tables(levels, extra):
    """Check Store.signature at build time and defer parsing each table until a hint."""
    source = json.loads((GAME / 'data/rescues.json').read_text())
    result = {}
    boards = {str(level['id']): level for level in levels}
    boards.update({'+' + key: level for key, level in extra.items()})
    for key, level in boards.items():
        entry = source.get(key)
        if not entry:
            continue
        layout = [level.get(k) for k in ('map', 'rings', 'inside', 'door', 'drive', 'relief', 'ice')]
        layout.extend(level[k] for k in ('light', 'moon') if k in level)
        # Godot's JSON.parse_string represents all JSON numbers as floats.
        layout = json.loads(json.dumps(layout), parse_int=float)
        encoded = json.dumps(layout, ensure_ascii=False, separators=(',', ':')).encode()
        if sha256(encoded).hexdigest() != entry['layout']:
            raise ValueError(f'Stale rescue data for level id {key}. Rebuild with tools/review_routes.py --write-rescues')
        if entry['moves']:
            result[key] = json.dumps(entry['moves'], separators=(',', ':'))
    return result


def puzzle_book(chapters, levels):
    voyage = json.loads((GAME / 'data/voyage.json').read_text())
    extra = json.loads((GAME / 'data/moonrise.json').read_text())
    fields = 'id island name_zh map inside relief door drive rings moon light ice solution nudge_zh'.split()
    story_fields = fields + ['teach', 'teach_shadow', 'cue_zh', 'hint_zh']
    names, titles = voyage['islands']['zh'], voyage['titles']['zh']
    ids = voyage['ids']
    if (len(levels) != 81 or len(names) != 3 or len(titles) != 27 or len(ids) != 27
            or len(set(ids)) != len(ids) or set(map(str, ids)) != extra.keys()):
        raise ValueError('Expected nine main islands and three new islands with nine unique stops each')
    # AudioManager uses the score ID before the original island reorder.
    # Translate that ID to the same nine filenames already warmed by H5.
    styles = re.search(r'^const OUTER_STYLES := (\[.*\])$', (GAME / 'scripts/core/game_data.gd').read_text(), re.M)
    if not styles:
        raise ValueError('Could not extract GameData.OUTER_STYLES')
    by_score = {item['previous_id']: item['id'] for item in chapters}
    tracks = [by_score[style] for style in json.loads(styles.group(1))]
    if len(tracks) != len(names):
        raise ValueError('Missing outer island score')
    boards = [{k: level[k] for k in story_fields if k in level} for level in levels]
    for i, board_id in enumerate(ids):
        level = extra[str(board_id)]
        if level['id'] != board_id or not level.get('nudge_zh') or not titles[i]:
            raise ValueError(f'Incomplete voyage board {board_id}')
        board = {k: level[k] for k in fields if k in level}
        # Keep persistent keys independent of both the map and the soundtrack.
        board.update(island=9 + i // 9, name_zh=titles[i], track=tracks[i // 9])
        boards.append(board)
    assert all(row['solution'] and row['map'] for row in boards)
    return dict(islands=[i['name_zh'] for i in chapters] + names,
                rescues=rescue_tables(levels, extra), levels=boards)


def collect():
    chapters, levels = in_play_order(json.loads((GAME / 'data/levels.json').read_text()))
    book = puzzle_book(chapters, levels)
    files = {name: (H5 / name).read_bytes() for name in FILES}
    files['art/sprout.webp'] = (H5 / 'art/sprout.webp').read_bytes()
    # Keep every stone chamfer and stratum in sync with TabletopMesh._mesh_for.
    source = (GAME / 'scripts/world/tabletop_mesh.gd').read_text()
    profiles = {}
    for key in ('SLATE', 'BASALT'):
        match = re.search(r'^const ' + key + r' := (\[.*?^\])', source, re.M | re.S)
        if not match:
            raise ValueError('Could not extract TabletopMesh.' + key)
        profiles[key] = json.loads(match.group(1))
    book['profiles'] = profiles
    files['book.js'] = ('globalThis.Book=' + json.dumps(book, ensure_ascii=False, separators=(',', ':')) + ';\n').encode()
    for name, path in [('logo.svg', 'ui/drop_zh.svg'), ('kitten.png', 'ui/kitten.png'),
                       ('OFL.txt', 'fonts/LICENSE-OFL.txt'), ('moonquay.ttf', 'fonts/moonquay_display.ttf')]:
        files[name] = (ASSETS / path).read_bytes()
    # Keep just the glyphs referenced by this build. A full-font fallback
    # permits offline builds without installing fonttools on a new machine.
    font = ASSETS / 'fonts/ark_pixel_12px_zh_cn.ttf'
    subset = shutil.which('pyftsubset')
    if subset:
        with tempfile.TemporaryDirectory() as tmp:
            text = Path(tmp) / 'glyphs.txt'
            chars = ''.join(data.decode() for name,data in files.items() if name.endswith(('.html','.js')))
            text.write_text(''.join(sorted(set(chars) | set(map(chr,range(32,127))))))
            out = Path(tmp) / 'subset.ttf'
            subprocess.run([subset, str(font), '--text-file='+str(text), '--output-file='+str(out),
                            '--no-recalc-timestamp', '--name-IDs=*'], check=True)
            files['pixel.ttf'] = out.read_bytes()
    else:
        files['pixel.ttf'] = font.read_bytes()
    for chapter in chapters:
        name = 'isle_%d.mp3' % chapter['id']
        # Desktop AudioManager looks up the original (pre-reorder) score ID.
        source = 'isle_%d.mp3' % chapter['previous_id']
        files['audio/'+name] = (ASSETS / 'audio/bgm' / source).read_bytes()
    for name in 'pick.mp3 step.mp3 wave1.mp3 wave2.mp3 win.mp3 deny.mp3 rewind.wav blast.wav'.split():
        files['audio/'+name] = (ASSETS / 'audio/sfx' / name).read_bytes()
    # Start the complete media set before the much larger puzzle book parses.
    # Extract the studio's own hand lettering from the desktop intro.
    brand = (GAME / 'scripts/ui/finbone.gd').read_text()
    letters = re.search(r'^const GLYPHS := (\[.*?^\])', brand, re.M | re.S)
    if not letters:
        raise ValueError('Could not extract Finbone.GLYPHS')
    media = [name for name in files if name.startswith('audio/')]
    files['preload.js'] = (files['preload.js']
                           .replace(b'/* LETTERS */[]', letters.group(1).encode())
                           .replace(b'/* MEDIA */[]', json.dumps(media).encode()))
    return files


def main():
    files = collect()
    preview = TARGET / 'preview'
    archive = TARGET / 'release/Borrowed-Moonlight-TapTap-H5.zip'
    archive.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=TARGET) as tmp:
        pending = Path(tmp) / archive.name
        with ZipFile(pending, 'w') as z:
            for name, data in sorted(files.items()):
                item = ZipInfo(name)
                item.external_attr = 0o100644 << 16
                z.writestr(item, data, compress_type=ZIP_DEFLATED, compresslevel=9)
        with ZipFile(pending) as z:
            assert z.testzip() is None and 'index.html' in z.namelist()
            for name in files:
                path = preview / name
                path.parent.mkdir(exist_ok=True, parents=True)
                path.write_bytes(z.read(name))
        pending.replace(archive)
    print(f'{archive} ({archive.stat().st_size/1048576:.2f} MiB, {len(files)} files)\n{preview / "index.html"}')


if __name__ == '__main__':
    main()
