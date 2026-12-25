"""Build and locally smoke-test the macOS release, without using player saves."""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile

PROJECT = Path(__file__).resolve().parents[1]
GAME = PROJECT / "game"
TITLE = "A Drop of Shadow"
RELEASE = next(json.loads(line.split("=", 1)[1]) for line in
               (GAME / "project.godot").read_text(encoding="utf-8").splitlines()
               if line.startswith("config/version="))
ZIP = TITLE.replace(" ", "-") + "-macOS.zip"
VERSION = "4.8.stable"
SUPPORT = Path("Library/Application Support/Godot")
TEMPLATE = Path("export_templates") / VERSION / "macos.zip"
GODOT = os.environ.get("GODOT", "godot")
CHECK = """extends SceneTree
func _initialize():
	if ProjectSettings.get_setting("application/config/name") != "A Drop of Shadow" or ProjectSettings.get_setting("display/window/size/mode") != Window.MODE_FULLSCREEN:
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


def verify_pack(tmp, pack, run):
    test = (PROJECT / "tools" / "verify_release.gd").read_text(encoding="utf-8")
    script = tmp / "verify.gd"
    script.write_text(test.replace("@VERSION@", RELEASE).replace("@TITLE@", TITLE), encoding="utf-8")
    log = run("--headless", "--audio-driver", "Dummy", "--main-pack", pack,
              "--fixed-fps", "60", "--script", script, "--quit-after", "300")
    if "PACKED_LEVELS_OK 100/100" not in log:
        raise SystemExit("Packaged level check did not finish\n" + log[-1500:])
    print("Verified pixel titles, L2 crystal cue and first push, L3 keyboard turn, box-top shadow and undo, L4 shadow cue and optional camera drag, current-island picker and map navigation without Q/E, automatic map walk, L22 portal walk and undo, stage title, 100/100 packaged levels, completion records, L2–4 shadow distance and undo, L5 shadow meeting, L12 drop, courtyard entry/exit, rotation undo and L52–55 echoes.", flush=True)


def build(tmp):
    home = tmp / "home"
    template = home / SUPPORT / TEMPLATE
    template.parent.mkdir(parents=True)
    locations = [PROJECT.parent / ".studio-local/godot" / VERSION / "macos.zip",
                 Path.home() / SUPPORT / TEMPLATE]
    src = next((path for path in locations if path.is_file()), None)
    if not src:
        raise SystemExit(f"Missing Godot {VERSION} macOS template. Expected one of {locations}")
    template.symlink_to(src)
    work = tmp / "game"
    shutil.copytree(GAME, work, ignore=shutil.ignore_patterns(
        ".godot", "addons", "screenshots", ".git", ".DS_Store", "export_credentials.cfg"))
    stage = tmp / "stage"
    stage.mkdir()
    app = stage / f"{TITLE}.app"

    def run(*args, timeout=120):
        result = subprocess.run(args, cwd=tmp, env=dict(os.environ, HOME=str(home)),
                                capture_output=True, text=True, timeout=timeout)
        log = result.stdout + result.stderr
        if result.returncode or "ERROR:" in log:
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
    notes = (tmp / "Notices.txt").read_text()
    font = (GAME / "assets/fonts/LICENSE-OFL.txt").read_text()
    (stage / "Notices.txt").write_text(notes + "\n" + font)
    print("Exporting macOS Release...", flush=True)
    run(*engine, "--export-release", "macOS", app)
    archive = tmp / ZIP
    run("ditto", "-c", "-k", "--norsrc", stage, archive)
    extracted = tmp / "extracted"
    run("ditto", "-x", "-k", archive, extracted)
    released = extracted / app.name
    run("codesign", "--verify", "--deep", "--strict", released)
    packed_icon = released / "Contents/Resources/icon.icns"
    if packed_icon.read_bytes() != (GAME / "assets/ui/sprout_icon.icns").read_bytes():
        raise SystemExit("macOS archive contains a stale or substituted icon")
    info = plistlib.loads((released / "Contents/Info.plist").read_bytes())
    for key in ["CFBundleExecutable", "CFBundleName", "CFBundleDisplayName"]:
        if info[key] != TITLE:
            raise SystemExit(f"Unexpected {key}: {info[key]}")
    binary = released / "Contents/MacOS" / TITLE
    if not {"arm64", "x86_64"}.issubset(run("lipo", "-archs", binary).split()):
        raise SystemExit("Release is missing a macOS architecture")
    verify_pack(tmp, released / "Contents/Resources" / (TITLE + ".pck"),
                lambda *args: run(GODOT, *args))
    # Exercise the real legacy save location even when the storefront name changes.
    save = home / SUPPORT / "app_userdata" / "影子会流 · When Shadows Flow" / "shadow_flows_save.json"
    save.parent.mkdir(parents=True, exist_ok=True)
    levels = json.loads((work / "data/levels.json").read_text())["levels"]
    # Cover every old pointer, including retired puzzles and moved islands.
    now = {lv["legacy_id"] - 1: i for i, lv in enumerate(levels) if lv["legacy_id"] not in {42, 44, 46, 48}}
    print("Testing 80 previous save slots against the 100-puzzle release...", flush=True)
    for level in range(80):
        seed = dict(lang="en" if level % 2 else "zh", level=level,
                    record={"0": True}, bests={"0": 2}, bgm_enabled=False, sfx_enabled=False)
        save.write_text(json.dumps(seed))
        run(binary, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60",
            "--quit-after", "20", timeout=30)
        loaded = json.loads(save.read_text())
        settings = json.loads(save.with_name("settings.json").read_text())
        seed["level"] = now.get(level, level // 8 * 10 + (1 if level < 8 else 0))
        seed.pop("bests")
        if ("anim_speed" not in settings or "lang" in loaded or "record" in settings
                or loaded.get("progression_version") != 4 or loaded.get("format") != 6
                or {"bests", "best_stars", "legacy_bests", "legacy_island"}.intersection(loaded)
                or not seed.items() <= (loaded | settings).items()):
            raise SystemExit(f"Save compatibility failed on level {level + 1}")
    dest = PROJECT / "build"
    dest.mkdir(exist_ok=True)
    # Replace only our previous generated app, leaving other builds and files alone.
    target = dest / app.name
    if target.exists():
        meta = plistlib.loads((target / "Contents/Info.plist").read_bytes())
        if meta["CFBundleIdentifier"] != info["CFBundleIdentifier"]:
            raise SystemExit(f"Different bundle already exists at {target}")
        shutil.move(target, tmp / "previous.app")
    shutil.move(released, target)
    shutil.copy2(extracted / "Notices.txt", dest / "Notices.txt")
    shutil.copy2(archive, dest / ZIP)
    run("codesign", "--verify", "--deep", "--strict", target)
    print(f"Verified {dest / ZIP}\nSHA256 {hashlib.sha256(archive.read_bytes()).hexdigest()}")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="wsf-release-") as folder:
        build(Path(folder).resolve())
