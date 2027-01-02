"""Build Closing Bell for the TapTap feed. All game assets are bundled locally."""
import base64
import json
from pathlib import Path
import re
from tempfile import TemporaryDirectory
import shutil
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'game'
WEB = ROOT / 'h5'
TARGET = ROOT / 'build' / 'taptap-h5'


def media(*args):
    return subprocess.check_output(['ffmpeg', '-nostdin', '-loglevel', 'error', *args, 'pipe:1'])


def collect():
    assets = {name: (WEB / name).read_bytes() for name in
              ('index.html', 'desk.css', 'cards.js', 'game.js', 'market.js', 'quiet.js', 'quiet.css',
               'exchange.js', 'locale.js', 'archive.js')}
    words = {}
    for table in ('lang_core.json', 'lang_guide.json', 'lang_lessons.json', 'lang_desk.json',
                  'lang_seed.json', 'lang_archive.json'):
        words.update(json.loads((GAME / 'data' / table).read_text()))
    words.update(json.loads((WEB / 'h5_mobile.json').read_text()))
    for source, row in words.items():
        if len(row) != 11 or not all(row):
            raise ValueError(f'Incomplete translation for {source}')
    def table_from_game(source, key):
        text = (GAME / source).read_text()
        table = re.search(rf'^const {key} := (\{{.*?^\}})', text, re.S | re.M)
        if not table:
            raise ValueError(f'Missing {key} in {source}')
        return json.loads(re.sub(r',\s*}', '}', table.group(1)))

    records = {'DICTIONARY': words, 'SHORT_RULES': table_from_game('hand.gd', 'RULES'),
               'STARS': table_from_game('epiphany.gd', 'CATALOG'),
               'STAR_HINT': table_from_game('epiphany.gd', 'HINTS')}
    assets['dictionary.js'] = ''.join(
        f'globalThis.{key}=' + json.dumps(value, ensure_ascii=False, separators=(',', ':')) + ';\n'
        for key, value in records.items()).encode()
    studies = json.loads((GAME / 'data/studies.json').read_text())
    assets['studies.js'] = ('globalThis.STUDIES=' + json.dumps(studies, ensure_ascii=False) + ';\n').encode()
    for name in ('icon.svg', 'relics.png'):
        assets[name] = (GAME / name).read_bytes()
    # A local file: preview has an opaque origin, so some WebViews reject a
    # separate font URL even for a sibling file. Keep the OFL next to the CSS.
    for face in ['ark', 'sans', 'kr', 'counter', 'silk']:
        font = (GAME / f'fonts/{face}.ttf').read_bytes()
        url = f'./fonts/{face}.ttf'.encode()
        if not font or assets['desk.css'].count(url) != 1:
            raise ValueError(f'Expected a single font reference to {face}.ttf')
        assets['desk.css'] = assets['desk.css'].replace(url, b'data:font/ttf;base64,' + base64.b64encode(font))
        if face != 'counter':  # The arcade numerals are original game artwork.
            license_file = 'LICENSE-OFL.txt' if face == 'ark' else f'fonts/LICENSE-{face}.txt'
            assets[f'LICENSE-{face}.txt'] = (GAME / license_file).read_bytes()
    # Bake the acoustic performance and light paper rhythm at desk volume.
    # The state-dependent risk part stays out of this single-decoder mix.
    assets['audio/desk.mp3'] = media('-i', GAME / 'audio/ticker-room.ogg',
                                     '-i', GAME / 'audio/fast-tape.ogg',
                                     '-filter_complex', 'amix=inputs=2:weights=1 0.6:normalize=0,volume=0.47',
                                     '-b:a', '96k', '-f', 'mp3')
    with TemporaryDirectory() as temp:
        samples = Path(temp)
        desk = (GAME / 'desk.gd').read_text()
        palette = [re.search(rf'^const {name} := Color\("([0-9a-fA-F]{{6}})"\)', desk, re.M).group(1)
                   for name in ('HOT', 'COOL')]
        atlas = samples / 'skills.png'
        subprocess.run(['godot', '--headless', '--log-file', samples / 'skills.log', '--path', GAME,
                        '--script', ROOT / 'tools/print_skills.gd', '--', atlas, *palette], check=True)
        assets['skills.png'] = atlas.read_bytes()
        subprocess.run(['godot', '--headless', '--log-file', samples / 'audio.log', '--path', GAME,
                        '--script', ROOT / 'tools/print_foley.gd', '--', samples], check=True)
        for cue in 'paper stamp bell chime jackpot undo tally cash loss shuffle click'.split():
            assets[f'audio/{cue}.wav'] = (samples / f'{cue}.wav').read_bytes()
    return assets


def main():
    for tool in ('godot', 'ffmpeg'):
        if not shutil.which(tool):
            raise SystemExit(f'{tool} must be on PATH')
    assets = collect()
    preview = TARGET / 'preview'
    release = TARGET / 'release' / 'Closing-Bell-TapTap-H5.zip'
    release.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=TARGET) as temp:
        pending = Path(temp) / release.name
        with zipfile.ZipFile(pending, 'w') as package:
            for name, data in sorted(assets.items()):
                entry = zipfile.ZipInfo(name)
                entry.external_attr = 0o100644 << 16
                package.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
        with zipfile.ZipFile(pending) as package:
            if package.testzip() or any(not data for data in assets.values()):
                raise ValueError('Damaged or empty game file')
            package.extractall(preview)
        pending.replace(release)
    print(f'{release} ({release.stat().st_size / 1048576:.2f} MiB, {len(assets)} files)')
    print(preview / 'index.html')


if __name__ == '__main__':
    main()
