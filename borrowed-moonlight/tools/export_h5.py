"""Build the standalone TapTap H5 zip and a matching offline preview."""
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
FILES = ('index.html', 'rules.js', 'harbour.js', 'tabletop.js', 'porcelain.js', 'sprout.js', 'board.js', 'run.js', 'hud.js', 'game.js', 'tap.js')


def collect():
    chapters, levels = in_play_order(json.loads((GAME / 'data/levels.json').read_text()))
    fields = 'id island name_zh map inside relief door rings moon light ice solution teach cue_zh nudge_zh hint_zh'.split()
    book = dict(islands=[i['name_zh'] for i in chapters],
                levels=[{k: level[k] for k in fields if k in level} for level in levels])
    assert len(levels) == 81 and all(row['solution'] for row in levels)
    files = {name: (H5 / name).read_bytes() for name in FILES}
    files['art/sprout.webp'] = (H5 / 'art/sprout.webp').read_bytes()
    # Keep every chamfer and stratum in sync with TabletopMesh._mesh_for.
    source = (GAME / 'scripts/world/tabletop_mesh.gd').read_text()
    profiles = {}
    for key in ('PORCELAIN', 'CRYSTAL', 'SLATE', 'BASALT'):
        match = re.search(r'^const ' + key + r' := (\[.*?^\])', source, re.M | re.S)
        if not match:
            raise ValueError('Could not extract TabletopMesh.' + key)
        profiles[key] = json.loads(match.group(1))
    book['profiles'] = profiles
    files['book.js'] = ('globalThis.Book=' + json.dumps(book, ensure_ascii=False, separators=(',', ':')) + ';\n').encode()
    for name, path in [('logo.svg', 'ui/drop_zh.svg'), ('kitten.png', 'ui/kitten.png'),
                       ('OFL.txt', 'fonts/LICENSE-OFL.txt')]:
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
