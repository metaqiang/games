"""Build both desktop releases using the local Godot 4.8 templates on macOS."""
import hashlib
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True
from windows_launcher import build_launcher, check_exe

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
TITLE = "Voxel Keep"
VERSION = "4.8.stable"
GODOT = os.getenv("GODOT", "godot")
WIN_TEMPLATE = "windows_release_x86_64.exe"
WIN_SHA = "582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb"
WIN_ZIP = "Voxel-Keep-Windows-x64.zip"
MAC_ZIP = "Voxel-Keep-macOS.zip"
# macOS may deny system trust-store lookup to a headless, sandboxed editor.
# Keep it visible. This game is offline. Do not alter the runtime TLS settings.
CA_WARNING = re.compile(r'ERROR: Condition "ret != noErr" is true. Returning: ""\s*at: get_system_ca_certificates \(platform/macos/os_macos.mm:1015\)')
NOTICES = r'''extends SceneTree
func _initialize() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_line(Engine.get_license_text())
	for part: Dictionary in Engine.get_copyright_info():
		out.store_line("\n" + str(part.name))
		for item: Dictionary in part.parts:
			out.store_line("Copyright " + ", ".join(item.copyright) + " (" + item.license + ")")
	var terms: Dictionary = Engine.get_license_info()
	for license_name: String in terms:
		out.store_line("\n" + license_name + "\n" + terms[license_name])
	out.close()
	quit()
'''


def main(tmp):
    home = tmp / "home"
    support = Path("Library/Application Support/Godot/export_templates") / VERSION
    templates = home / support
    templates.mkdir(parents=True)
    for target in ("macos.zip", WIN_TEMPLATE):
        paths = [ROOT.parent / ".studio-local/godot" / VERSION / target, Path.home() / support / target]
        template = next((p for p in paths if p.is_file()), None)
        if not template:
            raise SystemExit(f"Missing Godot {VERSION} template {target}")
        if target == WIN_TEMPLATE:
            with template.open("rb") as fp:
                if hashlib.file_digest(fp, "sha256").hexdigest() != WIN_SHA:
                    raise SystemExit("Unexpected Windows release template")
        (templates / target).symlink_to(template)
    project = tmp / "game"
    shutil.copytree(ROOT / "game", project, ignore=shutil.ignore_patterns(
        "addons", "screenshots", "tests", ".godot", ".DS_Store", ".git", "export_credentials.cfg"))
    cfg = project / "project.godot"
    content = re.sub(r'(?ms)^\[editor_plugins\].*?(?=^\[|\Z)', '', cfg.read_text())
    # A colon is invalid in an executable name. Leave the project on disk intact.
    cfg.write_text(re.sub(r'(?m)^config/name=.*$', f'config/name="{TITLE}"', content))
    editor = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", project]
    env = dict(os.environ, HOME=str(home))
    warned = False

    def run(*cmd):
        nonlocal warned
        result = subprocess.run(cmd, cwd=tmp, env=env, text=True, capture_output=True, timeout=180)
        log = result.stdout + result.stderr
        if CA_WARNING.search(log) and not warned:
            print("macOS headless system CA lookup unavailable. Checking all other engine diagnostics.")
            warned = True
        log = CA_WARNING.sub("", log)
        errors = [s for s in log.splitlines() if "ERROR:" in s or "SCRIPT ERROR" in s]
        if result.returncode or errors:
            raise SystemExit(f"Failed {cmd}\n" + "\n".join(errors[:8]) + "\n" + log[-1800:])
        return log

    def verify_pack(path):
        log = run(GODOT, "--headless", "--audio-driver", "Dummy", "--main-pack", path,
                  "--fixed-fps", "30", "--quit-after", "800", "--script", ROOT / "tools/verify_release.gd",
                  "--", ROOT / "game/tests/auto_playtest.gd")
        if "VICTORY STATE VERIFIED" not in log or log.count("[TRACE] Crossed floor") < 3:
            raise SystemExit("Packaged run did not finish\n" + log[-1400:])
        print(path.name, next(x for x in log.splitlines() if "VICTORY STATE VERIFIED" in x))

    if not run(GODOT, "--version").startswith(VERSION + "."):
        raise SystemExit("Godot and export templates must match")
    run(*editor, "--import")
    script = tmp / "licenses.gd"
    script.write_text(NOTICES)
    notice = tmp / "Notices.txt"
    run(*editor, "--script", script, "--", notice)
    notice.write_text(notice.read_text() + "\n" + (project / "assets/fonts/LICENSE-OFL.txt").read_text())
    win, mac = tmp / "windows", tmp / "mac"
    (win / "runtime").mkdir(parents=True)
    mac.mkdir()
    for folder in (win, mac):
        shutil.copyfile(notice, folder / notice.name)

    print("Exporting Windows x64 and compiling the launcher")
    entry = TITLE + ".exe"
    runtime, pack = "runtime/engine.exe", "runtime/engine.pck"
    run(*editor, "--export-release", "Windows Desktop", win / runtime)
    build_launcher(tmp, win / entry, win / runtime)
    files = {entry, runtime, pack, notice.name}
    if {p.relative_to(win).as_posix() for p in win.rglob("*") if p.is_file()} != files:
        raise SystemExit("Unexpected Windows release files")
    with zipfile.ZipFile(tmp / WIN_ZIP, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in sorted(files):
            z.write(win / name, name)
    restored = tmp / "restored"
    with zipfile.ZipFile(tmp / WIN_ZIP) as z:
        if set(z.namelist()) != files or z.testzip() is not None:
            raise SystemExit("Windows archive failed verification")
        z.extractall(restored)
    for name in (entry, runtime, pack):
        print(name, (restored / name).stat().st_size, "bytes")
        if name.endswith(".exe"):
            check_exe(restored / name)
    verify_pack(restored / pack)

    print("Exporting universal macOS")
    app = mac / (TITLE + ".app")
    run(*editor, "--export-release", "macOS", app)
    run("ditto", "-c", "-k", "--norsrc", mac, tmp / MAC_ZIP)
    run("ditto", "-x", "-k", tmp / MAC_ZIP, restored)
    final = restored / app.name
    run("codesign", "--verify", "--deep", "--strict", final)
    info = plistlib.loads((final / "Contents/Info.plist").read_bytes())
    if info["CFBundleExecutable"] != TITLE or info["CFBundleIdentifier"] != "com.metaqiang.voxelkeep":
        raise SystemExit("Unexpected app identity")
    binary = final / "Contents/MacOS" / TITLE
    if not {"arm64", "x86_64"}.issubset(run("lipo", "-archs", binary).split()):
        raise SystemExit("Both macOS architectures are required")
    run(binary, "--headless", "--audio-driver", "Dummy", "--quit-after", "10")
    verify_pack(final / "Contents/Resources" / (TITLE + ".pck"))

    # Publish only archives that have passed all checks. Keep unrelated outputs.
    for path in (tmp / WIN_ZIP, tmp / MAC_ZIP, final, notice):
        dest = BUILD / path.name
        if dest.is_dir():
            dest.rename(tmp / "previous.app")
        path.replace(dest)
        print(dest, dest.stat().st_size if dest.is_file() else "verified")


if __name__ == "__main__":
    BUILD.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=BUILD, prefix=".desktop-") as location:
        main(Path(location).resolve())
