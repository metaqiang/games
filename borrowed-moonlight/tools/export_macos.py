"""Build and locally smoke-test the macOS release, without using player saves."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import re
import sys
import warnings
import subprocess
import tempfile
import zipfile

PROJECT = Path(__file__).resolve().parents[1]
GAME = PROJECT / "game"
CONFIG = dict(line.split("=", 1) for line in (GAME / "project.godot").read_text(encoding="utf-8").splitlines()
              if line.startswith(("config/name=", "config/version=")))
TITLE = json.loads(CONFIG["config/name"])
RELEASE = json.loads(CONFIG["config/version"])
ZIP = TITLE.replace(" ", "-") + "-macOS.zip"
VERSION = "4.8.stable"
SUPPORT = Path("Library/Application Support/Godot")
TEMPLATE = Path("export_templates") / VERSION / "macos.zip"
GODOT = os.environ.get("GODOT", "godot")
CHECK = f"""extends SceneTree
func _initialize():
	if ProjectSettings.get_setting("application/config/name") != "{TITLE}" or ProjectSettings.get_setting("display/window/size/mode") != Window.MODE_FULLSCREEN:
		quit(2)
		return
	var notes = FileAccess.open("res://../Notices.txt", FileAccess.WRITE)
	notes.store_line(Engine.get_license_text())
	for part in Engine.get_copyright_info():
		notes.store_line("\\n" + part.name)
		for info in part.parts:
			notes.store_line("Copyright " + ", ".join(info.copyright) + " (" + info.license + ")")
	var licenses = Engine.get_license_info()
	for key in licenses:
		notes.store_line("\\n" + key + "\\n" + licenses[key])
	notes.close()
	quit()
"""


def engine_failed(log, args):
    """Match native_check.py for the offline macOS headless engine only."""
    if sys.platform == "darwin" and "--headless" in args:
        log, count = re.subn(
            r'(?m)^ERROR: Condition "ret != noErr" is true\. Returning: ""\s*'
            r'at: get_system_ca_certificates \(platform/macos/os_macos\.mm:1015\)$', "", log)
        if count:
            warnings.warn("Godot could not read the system CA store in the offline headless build.")
    return "ERROR:" in log


PLATFORMS = ("steam", "taptap-play")


def parse_target(description):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--platform", choices=PLATFORMS, default="steam",
                        help="Local output folder only. No SDK integration or upload.")
    channel = parser.add_mutually_exclusive_group()
    channel.add_argument("--demo", "--playtest", dest="playtest", action="store_true",
                         help="Export to build/<platform>/demo/.")
    channel.add_argument("--release", dest="playtest", action="store_false",
                         help="Export to build/<platform>/release/ (default).")
    parser.set_defaults(playtest=False)
    return parser.parse_args()


def build_dir(platform, playtest):
    if platform not in PLATFORMS:
        raise ValueError(f"Unknown platform: {platform}")
    return PROJECT / "build" / platform / ("demo" if playtest else "release")


def archive_name(filename, playtest):
    return Path(filename).stem + "-Demo.zip" if playtest else filename


def prepare_export(work, playtest, platform="steam"):
    """Keep retail presets intact. Change only the disposable copy for testers."""
    dest = build_dir(platform, playtest)
    shutil.copytree(GAME, work, ignore=shutil.ignore_patterns(
        ".godot", "addons", "screenshots", ".git", ".DS_Store", "export_credentials.cfg"))
    if playtest:
        presets = work / "export_presets.cfg"
        source = presets.read_text(encoding="utf-8")
        if source.count('custom_features="retail"') != 2:
            raise SystemExit("Check the desktop presets before making a Demo build.")
        presets.write_text(source.replace('custom_features="retail"', 'custom_features="playtest"'),
                           encoding="utf-8")
    return dest


def include_notices(tmp, work):
    """Keep the full engine and typeface notices with the game in each PCK."""
    notes = (tmp / "Notices.txt").read_text(encoding="utf-8")
    font = (work / "assets/fonts/LICENSE-OFL.txt").read_text(encoding="utf-8")
    (work / "Notices.txt").write_text(notes + "\n" + font, encoding="utf-8")


def verify_pack(tmp, pack, run, playtest):
    test = (PROJECT / "tools" / "verify_release.gd").read_text(encoding="utf-8")
    script = tmp / "verify.gd"
    channel = "playtest" if playtest else "retail"
    test = test.replace("@CHANNEL@", channel).replace("@VERSION@", RELEASE).replace("@TITLE@", TITLE)
    script.write_text(test, encoding="utf-8")
    log = run("--headless", "--audio-driver", "Dummy", "--main-pack", pack,
              "--fixed-fps", "60", "--script", script, "--quit-after", "300")
    if f"CHANNEL_OK {channel}" not in log or "PACKED_LEVELS_OK 81/81" not in log:
        raise SystemExit("Packaged level check did not finish\n" + log[-1500:])
    print(f"Verified {'Demo' if playtest else channel} settings, developer mode and locked progression.", flush=True)
    print("Verified pause controls, title and score, 81 packaged puzzles, single-cell landings, "
          "row pushes, courtyard centers, portal travel, undo and progression.", flush=True)



def prepare_icon_template(source, destination):
    """Give macOS a new resource key when the artwork changes, before signing."""
    icon = (GAME / "assets/ui/rain_icon.icns").read_bytes()
    filename = f"Borrowed Moonlight-{hashlib.sha256(icon).hexdigest()[:12]}.icns"
    # Only rewrite resources in the disposable copy. Keep Godot's executable,
    # signing step, bundle identifier and the installed templates intact.
    with zipfile.ZipFile(source) as src, zipfile.ZipFile(destination, "w") as dst:
        for item in src.infolist():
            if item.filename.endswith("/Contents/Info.plist"):
                plist = src.read(item)
                if plist.count(b"<string>icon.icns</string>") != 1:
                    raise SystemExit("Unexpected icon key in the macOS template")
                dst.writestr(item, plist.replace(b"icon.icns", filename.encode()))
            elif item.filename.endswith("/Contents/Resources/icon.icns"):
                dst.writestr(item.filename.removesuffix("icon.icns") + filename, icon)
            else:
                with src.open(item) as origin, dst.open(item, "w") as output:
                    shutil.copyfileobj(origin, output, length=1024 * 1024)
    return filename


def build(tmp, playtest=False, platform="steam"):
    home = tmp / "home"
    template = home / SUPPORT / TEMPLATE
    template.parent.mkdir(parents=True)
    locations = [PROJECT.parent / ".studio-local/godot" / VERSION / "macos.zip",
                 Path.home() / SUPPORT / TEMPLATE]
    src = next((path for path in locations if path.is_file()), None)
    if not src:
        raise SystemExit(f"Missing Godot {VERSION} macOS template. Expected one of {locations}")
    icon_name = prepare_icon_template(src, template)
    work = tmp / "game"
    dest = prepare_export(work, playtest, platform)
    stage = tmp / "stage"
    stage.mkdir()
    app = stage / f"{TITLE}.app"

    def run(*args, timeout=120):
        result = subprocess.run(args, cwd=tmp, env=dict(os.environ, HOME=str(home)),
                                capture_output=True, text=True, timeout=timeout)
        log = result.stdout + result.stderr
        if result.returncode or engine_failed(log, args):
            raise SystemExit(f"Failed {args}\n{log[-3500:]}")
        return log

    if not run(GODOT, "--version").startswith(VERSION + "."):
        raise SystemExit("Godot engine and export template versions must match")
    engine = (GODOT, "--headless", "--path", work)
    print("Importing a fresh copy and checking startup configuration...", flush=True)
    run(*engine, "--import")
    script = tmp / "notices.gd"
    script.write_text(CHECK)
    run(*engine, "--script", script)
    include_notices(tmp, work)
    print("Exporting macOS...", flush=True)
    run(*engine, "--export-release", "macOS", app)
    archive = tmp / archive_name(ZIP, playtest)
    run("ditto", "-c", "-k", "--norsrc", stage, archive)
    extracted = tmp / "extracted"
    run("ditto", "-x", "-k", archive, extracted)
    if {item.name for item in extracted.iterdir()} != {app.name}:
        raise SystemExit("Expected only the game application in the macOS ZIP")
    released = extracted / app.name
    run("codesign", "--verify", "--deep", "--strict", released)
    info = plistlib.loads((released / "Contents/Info.plist").read_bytes())
    if info.get("CFBundleShortVersionString") != RELEASE:
        raise SystemExit("macOS app version does not match the title screen")
    if info.get("CFBundleIconFile") != icon_name:
        raise SystemExit("macOS is referring to an outdated application icon")
    packed_icon = released / "Contents/Resources" / icon_name
    if packed_icon.read_bytes() != (GAME / "assets/ui/rain_icon.icns").read_bytes():
        raise SystemExit("macOS archive contains a stale or substituted icon")
    for key in ["CFBundleExecutable", "CFBundleName", "CFBundleDisplayName"]:
        if info[key] != TITLE:
            raise SystemExit(f"Unexpected {key}: {info[key]}")
    binary = released / "Contents/MacOS" / TITLE
    if not {"arm64", "x86_64"}.issubset(run("lipo", "-archs", binary).split()):
        raise SystemExit("Release is missing a macOS architecture")
    verify_pack(tmp, released / "Contents/Resources" / (TITLE + ".pck"),
                lambda *args: run(GODOT, *args), playtest)
    # Exercise the real legacy save location even when the storefront name changes.
    save = home / SUPPORT / "app_userdata" / "影子会流 · When Shadows Flow" / "shadow_flows_save.json"
    save.parent.mkdir(parents=True, exist_ok=True)
    book = json.loads((work / "data/levels.json").read_text())
    levels = book["levels"]
    coast = {a["previous_id"]: a["id"] * 9 for a in book["islands"]}
    # Cover every old pointer, including retired puzzles and moved islands.
    now = {lv["legacy_id"] - 1: i for i, lv in enumerate(levels) if lv["legacy_id"] not in {42, 44, 46, 48}}
    print("Testing 80 previous save slots against the 81-puzzle release...", flush=True)
    for level in range(80):
        seed = dict(lang="en" if level % 2 else "zh", level=level,
                    record={"0": True}, bests={"0": 2}, bgm_enabled=False, sfx_enabled=False)
        save.write_text(json.dumps(seed))
        run(binary, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60",
            "--quit-after", "20", timeout=30)
        loaded = json.loads(save.read_text())
        settings = json.loads(save.with_name("settings.json").read_text())
        seed["level"] = now.get(level, coast.get(level // 8, 0) + (1 if level < 8 else 0))
        seed.pop("bests")
        if ("anim_speed" not in settings or "lang" in loaded or "record" in settings
                or loaded.get("progression_version") != 8 or loaded.get("format") != 10
                or {"bests", "best_stars", "legacy_bests", "legacy_island"}.intersection(loaded)
                or not seed.items() <= (loaded | settings).items()):
            raise SystemExit(f"Save compatibility failed on level {level + 1}")
    dest.mkdir(parents=True, exist_ok=True)
    # Replace only our previous generated app, leaving other builds and files alone.
    target = dest / app.name
    if target.exists():
        meta = plistlib.loads((target / "Contents/Info.plist").read_bytes())
        if meta["CFBundleIdentifier"] != info["CFBundleIdentifier"]:
            raise SystemExit(f"Different bundle already exists at {target}")
        shutil.move(target, tmp / "previous.app")
    shutil.move(released, target)
    shutil.copy2(archive, dest / archive.name)
    run("codesign", "--verify", "--deep", "--strict", target)
    print(f"Verified {dest / archive.name}\nSHA256 {hashlib.sha256(archive.read_bytes()).hexdigest()}")


if __name__ == "__main__":
    args = parse_target(__doc__)
    with tempfile.TemporaryDirectory(prefix="wsf-release-") as folder:
        build(Path(folder).resolve(), args.playtest, args.platform)
