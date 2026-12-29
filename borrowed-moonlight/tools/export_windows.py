"""Cross-export Windows x64 from macOS, then validate the unpacked PCK in Godot.

Run with python3 borrowed-moonlight/tools/export_windows.py. No Windows binary
is executed. Extract the EXE and its same-name PCK together.
"""
import hashlib
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True
from export_macos import (CHECK, GAME, GODOT, PROJECT, RELEASE, SUPPORT, TITLE, VERSION,
                          archive_name, engine_failed, include_notices, parse_target, prepare_export, verify_pack)

ZIP = TITLE.replace(" ", "-") + "-Windows-x64.zip"
TEMPLATE = "windows_release_x86_64.exe"
# templates/windows_release_x86_64.exe from Godot_v4.8-stable_export_templates.tpz
TEMPLATE_SHA256 = "582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb"


def check_exe(path):
    """Check x64 PE32+, graphical subsystem, product metadata and icon sizes."""
    with path.open("rb") as stream:
        header = stream.read(4096)
        offset = struct.unpack_from("<I", header, 60)[0]
        sig, machine, count = struct.unpack_from("<4sHH", header, offset)
        opt = offset + 24
        fmt = struct.unpack_from("<H", header, opt)[0]
        subsystem = struct.unpack_from("<H", header, opt + 68)[0]
        if header[:2] != b"MZ" or (sig, machine, fmt, subsystem) != (b"PE\0\0", 0x8664, 0x20B, 2):
            raise SystemExit("Expected a Windows x86_64 GUI executable")
        start = opt + struct.unpack_from("<H", header, offset + 20)[0]
        for index in range(count):
            name, size, pos = struct.unpack_from("<8s8xII", header, start + index * 40)
            if name.rstrip(b"\0") == b".rsrc":
                stream.seek(pos)
                resources = stream.read(size)
                break
        else:
            raise SystemExit("Missing Windows application resources")
    for text in (TITLE, RELEASE + ".0", "Finbone"):
        if (text + "\0").encode("utf-16-le") not in resources:
            raise SystemExit(f"Missing Windows metadata: {text}")
    # Compare the artwork as well as its size. A missing entry can silently
    # leave a valid Godot template image in the executable.
    ico = (GAME / "assets/ui/rain_icon.ico").read_bytes()
    for i, side in enumerate((16, 32, 48, 64, 128, 256)):
        length, start = struct.unpack_from("<II", ico, 6 + 16 * i + 8)
        image = ico[start:start + length]
        if (len(image) != length or image[16:24] != struct.pack(">II", side, side)
                or image not in resources):
            raise SystemExit(f"Wrong {side}px Windows icon in {path.name}")


def build(tmp, playtest=False, platform="steam"):
    home = tmp / "home"
    rel = Path("export_templates") / VERSION / TEMPLATE
    locations = [PROJECT.parent / ".studio-local/godot" / VERSION / TEMPLATE,
                 Path.home() / SUPPORT / rel]
    template = next((item for item in locations if item.is_file()), None)
    if not template:
        raise SystemExit(f"Install the official Godot {VERSION} Windows x64 template at {locations}")
    with template.open("rb") as file:
        if hashlib.file_digest(file, "sha256").hexdigest() != TEMPLATE_SHA256:
            raise SystemExit(f"Unexpected Godot release template: {template}")
    local = home / SUPPORT / rel
    local.parent.mkdir(parents=True)
    local.symlink_to(template)
    work, stage, unpacked = tmp / "game", tmp / "stage", tmp / "unpacked"
    dest = prepare_export(work, playtest, platform)
    stage.mkdir()

    def run(*args):
        result = subprocess.run([GODOT, *args], cwd=tmp, env=dict(os.environ, HOME=str(home)),
                                capture_output=True, text=True, timeout=180)
        log = result.stdout + result.stderr
        if result.returncode or engine_failed(log, args):
            errors = [line for line in log.splitlines() if "ERROR:" in line]
            raise SystemExit(f"Failed {args}\n" + "\n".join(errors[:10]) + "\n" + log[-2000:])
        return log

    if not run("--version").startswith(VERSION + "."):
        raise SystemExit("Godot engine and export template versions must match")
    engine = ("--headless", "--audio-driver", "Dummy", "--path", work)
    print("Importing isolated project and collecting notices...", flush=True)
    run(*engine, "--import")
    script = tmp / "notices.gd"
    script.write_text(CHECK, encoding="utf-8")
    run(*engine, "--script", script)
    include_notices(tmp, work)
    print("Exporting Windows x86_64 release...", flush=True)
    exe = TITLE + ".exe"
    pack = TITLE + ".pck"
    # The Godot export itself is the entry point. Its sibling PCK is
    # discovered by the engine, including when run from a different cwd.
    run(*engine, "--export-release", "Windows Desktop", stage / exe)
    names = {exe, pack}
    if {p.name for p in stage.iterdir()} != names or not all((stage / n).is_file() for n in names):
        raise SystemExit(f"Expected only {sorted(names)} at the ZIP root")
    archive = tmp / archive_name(ZIP, playtest)
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
        for name in sorted(names):
            z.write(stage / name, name)
    with zipfile.ZipFile(archive) as z:
        if set(z.namelist()) != names or z.testzip() is not None:
            raise SystemExit("Windows ZIP contents or CRC failed")
        z.extractall(unpacked)
    check_exe(unpacked / exe)
    print(f"Godot EXE {(unpacked / exe).stat().st_size:,} bytes, "
          f"pack {(unpacked / pack).stat().st_size:,} bytes.", flush=True)
    print("Testing the extracted Windows PCK with local headless Godot...", flush=True)
    verify_pack(tmp, unpacked / pack, run, playtest)
    destination = dest / archive.name
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent, prefix=".win-") as folder:
        pending = Path(folder) / archive.name
        shutil.copyfile(archive, pending)
        pending.replace(destination)
    with destination.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    print(f"Verified x64 PE, title, icons, ZIP and 81/81 packed levels.\n{destination}\nSHA256 {digest}")
    print("Native Windows startup, graphics and signing require separate validation.")


if __name__ == "__main__":
    args = parse_target(__doc__)
    with tempfile.TemporaryDirectory(prefix="wsf-win-") as folder:
        build(Path(folder).resolve(), args.playtest, args.platform)
