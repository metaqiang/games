"""Cross-export Windows x64 from macOS, then validate the unpacked PCK in Godot.

Run with python3 a-drop-of-shadow/tools/export_windows.py. No Windows binary
is executed. Unpack the full ZIP, preserving the runtime folder.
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
from export_macos import CHECK, GAME, GODOT, PROJECT, RELEASE, SUPPORT, TITLE, VERSION, verify_pack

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
            name, addr, size, pos = struct.unpack_from("<8s4xIII", header, start + index * 40)
            if name.rstrip(b"\0") == b".rsrc":
                stream.seek(pos)
                resources = stream.read(size)
                break
        else:
            raise SystemExit("Missing Windows application resources")
    for text in (TITLE, RELEASE + ".0"):
        if (text + "\0").encode("utf-16-le") not in resources:
            raise SystemExit(f"Missing Windows metadata: {text}")
    # Compare the artwork as well as its size. A missing entry can silently
    # leave a valid Godot template image in the executable.
    ico = (GAME / "assets/ui/sprout_icon.ico").read_bytes()
    for i, side in enumerate((16, 32, 48, 64, 128, 256)):
        length, start = struct.unpack_from("<II", ico, 6 + 16 * i + 8)
        image = ico[start:start + length]
        if (len(image) != length or image[16:24] != struct.pack(">II", side, side)
                or image not in resources):
            raise SystemExit(f"Wrong {side}px Windows icon in {path.name}")
    return resources, addr


def windows_resources(resources, addr):
    """Reuse the exported icon set, version and application manifest as a .res."""
    def entries(offset):
        named, numbered = struct.unpack_from("<HH", resources, offset + 12)
        for n in range(named + numbered):
            yield struct.unpack_from("<II", resources, offset + 16 + 8 * n)

    # Resource compiler format. Map Godot's named icon group to numeric ID 1.
    header = struct.Struct("<IIHHHHIHHII")
    data = bytearray(header.pack(0, 32, 65535, 0, 65535, 0, 0, 0, 0, 0, 0))
    for kind, directory in entries(0):
        if kind not in (3, 14, 16, 24):
            continue
        for number, languages in entries(directory & 0x7fffffff):
            for language, entry in entries(languages & 0x7fffffff):
                rva, length = struct.unpack_from("<II", resources, entry)
                start = rva - addr
                if not (0 <= start < start + length <= len(resources)):
                    raise SystemExit("Invalid resource bounds")
                number = 1 if kind == 14 else number
                data.extend(header.pack(length, 32, 65535, kind, 65535, number, 0, 0x30, language, 0, 0))
                data.extend(resources[start:start + length])
                data.extend(bytes(-length % 4))
    return data


def build_launcher(tmp, dest, runtime):
    """Compile a native x64 GUI launcher without a separate C runtime install."""
    source = PROJECT / "tools/windows"
    zig = os.environ.get("ZIG") or (
        PROJECT.parent / ".studio-local/zig-0.14.1/ziglang/zig")
    if not Path(zig).is_file():
        zig = shutil.which("zig")
    if not zig:
        raise SystemExit("Install the project Zig compiler as described in docs/STUDIO.md or set ZIG.")
    env = dict(os.environ, ZIG_LOCAL_CACHE_DIR=str(tmp / "zig-local"),
               ZIG_GLOBAL_CACHE_DIR=str(tmp / "zig-global"))
    cmd = [zig, "cc", "-target", "x86_64-windows-gnu"]
    launcher = tmp / "launcher.obj"
    res = tmp / "game.res"
    res.write_bytes(windows_resources(*check_exe(runtime)))
    # Compile separately so Zig provides the Win32 SDK headers, but link only
    # system imports. No external DLLs or runtime extraction are needed.
    subprocess.run([*cmd, "-Oz", "-Wall", "-Werror", "-c", source / "launcher.c",
                    "-o", launcher], cwd=tmp, env=env, check=True, timeout=120)
    subprocess.run([*cmd, "-nostdlib", "-Wl,--subsystem,windows", "-Wl,--entry,start",
                    "-s", launcher, res, "-lkernel32", "-luser32", "-o", dest],
                   cwd=tmp, env=env, check=True, timeout=120)
    if dest.stat().st_size > 512 * 1024:
        raise SystemExit("Launcher exceeded 512 KiB. Check resources and linkage.")
    # Exercise the identical C source with a simulated Win32 process API.
    test = tmp / "launcher-tests"
    subprocess.run(["clang", "-std=c11", "-fshort-wchar", "-fno-builtin", "-O2",
                    "-I", source / "tests", "-I", source, source / "tests/test_launcher.c",
                    "-o", test], cwd=tmp, check=True, timeout=30)
    subprocess.run([test], cwd=tmp, check=True, timeout=20)


def build(tmp):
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
    shutil.copytree(GAME, work, ignore=shutil.ignore_patterns(
        ".godot", "addons", "screenshots", ".git", ".DS_Store", "export_credentials.cfg"))
    stage.mkdir()

    def run(*args):
        result = subprocess.run([GODOT, *args], cwd=tmp, env=dict(os.environ, HOME=str(home)),
                                capture_output=True, text=True, timeout=180)
        log = result.stdout + result.stderr
        if result.returncode or "ERROR:" in log:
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
    font = (work / "assets/fonts/LICENSE-OFL.txt").read_text(encoding="utf-8")
    notes = (tmp / "Notices.txt").read_text(encoding="utf-8")
    (stage / "Notices.txt").write_text(notes + "\n" + font, encoding="utf-8")
    print("Exporting Windows x86_64 release...", flush=True)
    exe = TITLE + ".exe"
    runtime, pack = "runtime/engine.exe", "runtime/engine.pck"
    (stage / "runtime").mkdir()
    run(*engine, "--export-release", "Windows Desktop", stage / runtime)
    print("Building the Windows launcher and testing argument forwarding...", flush=True)
    build_launcher(tmp, stage / exe, stage / runtime)
    names = {exe, runtime, pack, "Notices.txt"}
    if {p.relative_to(stage).as_posix() for p in stage.rglob("*") if p.is_file()} != names:
        raise SystemExit("Unexpected Windows export contents")
    archive = tmp / ZIP
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
        for name in sorted(names):
            z.write(stage / name, name)
    with zipfile.ZipFile(archive) as z:
        if set(z.namelist()) != names or z.testzip() is not None:
            raise SystemExit("Windows ZIP contents or CRC failed")
        z.extractall(unpacked)
    check_exe(unpacked / runtime)
    check_exe(unpacked / exe)
    print(f"Launcher {(unpacked / exe).stat().st_size:,} bytes, "
          f"runtime {(unpacked / runtime).stat().st_size:,} bytes, "
          f"pack {(unpacked / pack).stat().st_size:,} bytes.", flush=True)
    print("Testing the extracted Windows PCK with local headless Godot...", flush=True)
    verify_pack(tmp, unpacked / pack, run)
    destination = PROJECT / "build" / ZIP
    destination.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent, prefix=".win-") as folder:
        pending = Path(folder) / ZIP
        shutil.copyfile(archive, pending)
        pending.replace(destination)
    with destination.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    print(f"Verified x64 PE, title, icons, ZIP and 100/100 packed levels.\n{destination}\nSHA256 {digest}")
    print("Native Windows startup, graphics and signing require separate validation.")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="wsf-win-") as folder:
        build(Path(folder).resolve())
