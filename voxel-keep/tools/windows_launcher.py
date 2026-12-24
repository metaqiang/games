"""Build a small native entry point with the exported Voxel Keep icon and manifest."""
import os
from pathlib import Path
import shutil
import struct
import subprocess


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
    for text in ("Voxel Keep", "2.1.0.0"):
        if (text + "\0").encode("utf-16-le") not in resources:
            raise SystemExit(f"Missing Windows metadata: {text}")
    for side in (16, 32, 48, 64, 128, 256):
        if b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR" + struct.pack(">II", side, side) not in resources:
            raise SystemExit(f"Missing {side}px Windows icon")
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
    source = Path(__file__).resolve().parent / "windows"
    zig = os.environ.get("ZIG") or (
        source.parents[2] / ".studio-local/zig-0.14.1/ziglang/zig")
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
