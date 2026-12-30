"""Build and locally verify Borrowed Moonlight for macOS and Windows on macOS, without using player saves."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import warnings
import zipfile

PROJECT = Path(__file__).resolve().parents[1]
GAME = PROJECT / "game"
CONFIG = dict(line.split("=", 1) for line in (GAME / "project.godot").read_text(encoding="utf-8").splitlines()
              if line.startswith(("config/name=", "config/version=", "config/custom_user_dir_name=")))
TITLE = json.loads(CONFIG["config/name"])
RELEASE = json.loads(CONFIG["config/version"])
USER_DIR = json.loads(CONFIG["config/custom_user_dir_name"])
DEMO_USER_DIR = USER_DIR + " Demo"
PLATFORMS = ("steam", "taptap-play")
TARGETS = ("all", "macos", "windows")
VERSION = "4.8.stable"
SUPPORT = Path("Library/Application Support/Godot")
TEMPLATES = Path("export_templates") / VERSION
MAC_TEMPLATE = "macos.zip"
WIN_TEMPLATE = "windows_release_x86_64.exe"
# templates/windows_release_x86_64.exe from Godot_v4.8-stable_export_templates.tpz
WIN_TEMPLATE_SHA256 = "582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb"
GODOT = os.environ.get("GODOT", "godot")

# Stable IDs differ from chart order. Keep only the two public islands.
DEMO_ISLANDS = (0, 2)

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


def parse_args(description=__doc__):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--platform", choices=PLATFORMS, default="steam",
                        help="Local output folder only. No SDK integration or upload.")
    parser.add_argument("--target", choices=TARGETS, default="all",
                        help="Export both desktop platforms (default) or a single target.")
    channel = parser.add_mutually_exclusive_group()
    channel.add_argument("--demo", "--playtest", dest="playtest", action="store_true",
                         help=f"Export Demo to build/<platform>/{RELEASE}-demo/.")
    channel.add_argument("--release", dest="playtest", action="store_false",
                         help=f"Export release to build/<platform>/{RELEASE}/ (default).")
    parser.set_defaults(playtest=False)
    return parser.parse_args()


def build_tag(playtest=False):
    return f"{RELEASE}-demo" if playtest else RELEASE


def build_dir(platform="steam", playtest=False):
    if platform not in PLATFORMS:
        raise ValueError(f"Unknown platform: {platform}")
    return PROJECT / "build" / platform / build_tag(playtest)


def archive_name(target, playtest=False):
    stem = TITLE.replace(" ", "-")
    suffix = "-Demo" if playtest else ""
    if target == "macos":
        return f"{stem}-macOS-{RELEASE}{suffix}.zip"
    if target == "windows":
        return f"{stem}-Windows-x64-{RELEASE}{suffix}.zip"
    raise ValueError(f"Unknown target: {target}")


def edition_data(playtest):
    files = {p.name: p.read_bytes() for p in sorted((GAME / "data").glob("*.json"))}
    if not playtest:
        return {name: content for name, content in files.items() if not name.startswith("bonus")}
    book = json.loads(files["levels.json"])
    routes = json.loads(files["routes.json"])
    keep = [i for i, row in enumerate(book["levels"]) if row["island"] in DEMO_ISLANDS]
    if keep != [*range(9), *range(18, 27)] or len(book["levels"]) != len(routes):
        raise SystemExit("Check Demo island assignments before exporting.")
    # Retain only ID metadata for map previews and older save formats.
    # Excluded levels have no terrain, walkthrough, hint text or solver data.
    for i, row in enumerate(book["levels"]):
        if i not in keep:
            book["levels"][i] = {k: row[k] for k in ("id", "island", "legacy_id", "previous_id")}
            routes[i] = {}

    def encode(obj):
        return json.dumps(obj, ensure_ascii=False, separators=(",", ":")).encode("utf-8")

    files["levels.json"] = encode(book)
    files["routes.json"] = encode(routes)
    for name in files:
        if name.startswith("lang_"):
            lang = json.loads(files[name])
            lang["levels"] = [row if i in keep else [] for i, row in enumerate(lang["levels"])]
            files[name] = encode(lang)
    return files


def prepare_export(work, playtest, platform="steam"):
    """Keep retail presets intact. Change only the disposable copy for testers."""
    dest = build_dir(platform, playtest)
    shutil.copytree(GAME, work, ignore=shutil.ignore_patterns(
        ".godot", "addons", "screenshots", ".git", ".DS_Store", "export_credentials.cfg", "override.cfg"))
    if not playtest:
        for path in (work / "data").glob("bonus*.json"):
            path.unlink()
    if playtest:
        data = edition_data(True)
        for filename, content in data.items():
            (work / "data" / filename).write_bytes(content)
        islands = json.loads(data["levels.json"])["islands"]
        tracks = {f"isle_{islands[i]['previous_id']}.mp3" for i in DEMO_ISLANDS}
        for score in (work / "assets/audio/bgm").glob("isle_*.mp3"):
            if score.name not in tracks:
                score.unlink()
                score.with_suffix(".mp3.import").unlink(missing_ok=True)
        project = work / "project.godot"
        config = project.read_text(encoding="utf-8")
        config = config.replace(CONFIG["config/custom_user_dir_name"], json.dumps(DEMO_USER_DIR, ensure_ascii=False))
        config = config.replace("across nine islands and 81 puzzles.", "to light your way across the islands.")
        app_id = os.getenv("STEAM_FULL_APP_ID", "").strip()
        released = os.getenv("STEAM_FULL_RELEASED", "0").strip()
        if released not in ("0", "1"):
            raise SystemExit("Set STEAM_FULL_RELEASED to 0 (wishlist) or 1 (buy).")
        if app_id:
            if not re.fullmatch(r"[1-9][0-9]{0,9}", app_id) or int(app_id) in (480,) or int(app_id) > 4294967295:
                raise SystemExit("STEAM_FULL_APP_ID must be the full game's Steam AppID.")
            config += f'\n[store]\nfull_app_id={app_id}\nreleased={json.dumps(released == "1")}\n'
        project.write_text(config, encoding="utf-8")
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
    tmp.mkdir(parents=True, exist_ok=True)
    test = (PROJECT / "tools" / "verify_release.gd").read_text(encoding="utf-8")
    script = tmp / "verify.gd"
    channel = "playtest" if playtest else "retail"
    test = test.replace("@CHANNEL@", channel).replace("@VERSION@", RELEASE).replace("@TITLE@", TITLE)
    # A version string alone cannot distinguish two candidates cut on the same day.
    data = {"res://data/" + name: hashlib.sha256(content).hexdigest()
            for name, content in edition_data(playtest).items()}
    test = test.replace("@PACKED_DATA@", json.dumps(data))
    script.write_text(test, encoding="utf-8")
    log = run("--headless", "--audio-driver", "Dummy", "--main-pack", pack,
              "--fixed-fps", "60", "--script", script, "--quit-after", "300")
    count = 18 if playtest else 81
    if playtest and ("BONUS_PACK_OK 3/3" not in log or "LOCKED_PREVIEWS_OK 7/7" not in log):
        raise SystemExit("Demo preview or bonus verification did not finish\n" + log[-2000:])
    if f"CHANNEL_OK {channel}" not in log or f"PACKED_LEVELS_OK {count}/{count}" not in log:
        raise SystemExit("Packaged level check did not finish\n" + log[-1500:])
    print(f"Verified {'Demo' if playtest else channel} settings, developer mode and locked progression.", flush=True)
    print(f"Verified pause controls, title and score, {count} packaged puzzles, hints and progression.", flush=True)
    if playtest:
        print("Verified 3 bonus puzzles, suspended campaign, store states and 7 locked previews.", flush=True)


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


def check_native_saves(home, work, binary, run, playtest):
    # Exercise the real legacy save location even when the storefront name changes.
    save = home / "Library/Application Support" / USER_DIR / "shadow_flows_save.json"
    save.parent.mkdir(parents=True, exist_ok=True)
    if playtest:
        # Give the real binary an existing retail profile and an independent
        # old-format Demo save. Only the latter should be migrated.
        sentinel = json.dumps({"level": 78, "record": {"60": True}})
        save.write_text(sentinel)
        demo_save = home / "Library/Application Support" / DEMO_USER_DIR / save.name
        demo_save.parent.mkdir(parents=True, exist_ok=True)
        demo_save.write_text(json.dumps({"level": 0, "lang": "en", "record": {"0": True}}))
        run(binary, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--quit-after", "20")
        migrated = json.loads(demo_save.read_text())
        if (save.read_text() != sentinel or not migrated.get("record", {}).get("0")
                or migrated.get("format") != 11 or not demo_save.with_name("settings.json").is_file()):
            raise SystemExit("Demo did not use its own save location")
        print("Verified independent Demo save and intact retail save.", flush=True)
        return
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
                or loaded.get("progression_version") != 8 or loaded.get("format") != 11
                or {"bests", "best_stars", "legacy_bests", "legacy_island"}.intersection(loaded)
                or not seed.items() <= (loaded | settings).items()):
            raise SystemExit(f"Save compatibility failed on level {level + 1}")


def find_template(name):
    roots = [PROJECT.parent / ".studio-local/godot" / VERSION, Path.home() / SUPPORT / TEMPLATES]
    src = next((root / name for root in roots if (root / name).is_file()), None)
    if not src:
        raise SystemExit(f"Missing Godot {VERSION} template {name}. Expected in {roots}")
    return src


def make_runner(cwd, home):
    (home / SUPPORT).mkdir(parents=True, exist_ok=True)

    def run(*args, timeout=180):
        result = subprocess.run(args, cwd=cwd, env=dict(os.environ, HOME=str(home)),
                                capture_output=True, text=True, timeout=timeout)
        log = result.stdout + result.stderr
        if result.returncode or engine_failed(log, args):
            errors = [line for line in log.splitlines() if "ERROR:" in line]
            prefix = "\n".join(errors[:10]) + "\n" if errors else ""
            raise SystemExit(f"Failed {args}\n{prefix}{log[-3500:]}")
        return log

    return run


def build(tmp, playtest=False, platform="steam", target="all"):
    if target not in TARGETS:
        raise ValueError(f"Unknown target: {target}")
    want_mac = target in ("all", "macos")
    want_win = target in ("all", "windows")

    home = tmp / "home"
    templates = home / SUPPORT / TEMPLATES
    templates.mkdir(parents=True)
    icon_name = None
    if want_mac:
        icon_name = prepare_icon_template(find_template(MAC_TEMPLATE), templates / MAC_TEMPLATE)
    if want_win:
        win_template = find_template(WIN_TEMPLATE)
        with win_template.open("rb") as file:
            if hashlib.file_digest(file, "sha256").hexdigest() != WIN_TEMPLATE_SHA256:
                raise SystemExit(f"Unexpected Godot release template: {win_template}")
        (templates / WIN_TEMPLATE).symlink_to(win_template)

    work = tmp / "game"
    dest = prepare_export(work, playtest, platform)
    run = make_runner(tmp, home)

    if not run(GODOT, "--version").startswith(VERSION + "."):
        raise SystemExit("Godot engine and export template versions must match")
    engine = (GODOT, "--headless", "--audio-driver", "Dummy", "--path", work)
    print("Importing isolated project and checking startup configuration...", flush=True)
    run(*engine, "--import")
    script = tmp / "notices.gd"
    script.write_text(CHECK, encoding="utf-8")
    run(*engine, "--script", script)
    include_notices(tmp, work)

    released_app = None
    app_info = None
    mac_archive = None
    win_archive = None

    if want_mac:
        stage_mac = tmp / "stage-mac"
        stage_mac.mkdir()
        app = stage_mac / f"{TITLE}.app"
        print("Exporting macOS universal...", flush=True)
        run(*engine, "--export-release", "macOS", app)
        mac_archive = tmp / archive_name("macos", playtest)
        run("ditto", "-c", "-k", "--norsrc", stage_mac, mac_archive)
        extracted = tmp / "extracted-mac"
        run("ditto", "-x", "-k", mac_archive, extracted)
        if {item.name for item in extracted.iterdir()} != {app.name}:
            raise SystemExit("Expected only the game application in the macOS ZIP")
        released_app = extracted / app.name
        run("codesign", "--verify", "--deep", "--strict", released_app)
        app_info = plistlib.loads((released_app / "Contents/Info.plist").read_bytes())
        if app_info.get("CFBundleShortVersionString") != RELEASE:
            raise SystemExit("macOS app version does not match the title screen")
        if app_info.get("CFBundleIconFile") != icon_name:
            raise SystemExit("macOS is referring to an outdated application icon")
        packed_icon = released_app / "Contents/Resources" / icon_name
        if packed_icon.read_bytes() != (GAME / "assets/ui/rain_icon.icns").read_bytes():
            raise SystemExit("macOS archive contains a stale or substituted icon")
        for key in ["CFBundleExecutable", "CFBundleName", "CFBundleDisplayName"]:
            if app_info[key] != TITLE:
                raise SystemExit(f"Unexpected {key}: {app_info[key]}")
        binary = released_app / "Contents/MacOS" / TITLE
        if not {"arm64", "x86_64"}.issubset(run("lipo", "-archs", binary).split()):
            raise SystemExit("Release is missing a macOS architecture")
        mac_verify_run = make_runner(tmp, tmp / "home-mac-verify")
        verify_pack(tmp / "verify-mac", released_app / "Contents/Resources" / (TITLE + ".pck"),
                    lambda *args: mac_verify_run(GODOT, *args), playtest)
        mac_save_home = tmp / "home-mac-saves"
        check_native_saves(mac_save_home, work, binary, make_runner(tmp, mac_save_home), playtest)

    if want_win:
        stage_win = tmp / "stage-win"
        stage_win.mkdir()
        exe, pack = TITLE + ".exe", TITLE + ".pck"
        print("Exporting Windows x86_64...", flush=True)
        # The Godot export itself is the entry point. Its sibling PCK is
        # discovered by the engine, including when run from a different cwd.
        run(*engine, "--export-release", "Windows Desktop", stage_win / exe)
        names = {exe, pack}
        if {p.name for p in stage_win.iterdir()} != names or not all((stage_win / n).is_file() for n in names):
            raise SystemExit(f"Expected only {sorted(names)} at the ZIP root")
        win_archive = tmp / archive_name("windows", playtest)
        with zipfile.ZipFile(win_archive, "w", zipfile.ZIP_DEFLATED) as z:
            for name in sorted(names):
                z.write(stage_win / name, name)
        unpacked = tmp / "unpacked-win"
        with zipfile.ZipFile(win_archive) as z:
            if set(z.namelist()) != names or z.testzip() is not None:
                raise SystemExit("Windows ZIP contents or CRC failed")
            z.extractall(unpacked)
        check_exe(unpacked / exe)
        print(f"Godot EXE {(unpacked / exe).stat().st_size:,} bytes, "
              f"pack {(unpacked / pack).stat().st_size:,} bytes.", flush=True)
        print("Testing the extracted Windows PCK with local headless Godot...", flush=True)
        win_verify_run = make_runner(tmp, tmp / "home-win-verify")
        verify_pack(tmp / "verify-win", unpacked / pack,
                    lambda *args: win_verify_run(GODOT, *args), playtest)

    # Only publish once all requested targets pass verification.
    dest.mkdir(parents=True, exist_ok=True)
    if released_app is not None:
        target_app = dest / released_app.name
        if target_app.exists():
            if target_app.is_symlink() or plistlib.loads(
                    (target_app / "Contents/Info.plist").read_bytes())["CFBundleIdentifier"] != app_info["CFBundleIdentifier"]:
                raise SystemExit(f"Different bundle already exists at {target_app}")
            target_app.rename(tmp / "previous.app")
        released_app.rename(target_app)
        run("codesign", "--verify", "--deep", "--strict", target_app)
        published_mac = mac_archive.replace(dest / mac_archive.name)
        with published_mac.open("rb") as file:
            print(f"{published_mac} {hashlib.file_digest(file, 'sha256').hexdigest()}")
    if win_archive is not None:
        published_win = win_archive.replace(dest / win_archive.name)
        with published_win.open("rb") as file:
            print(f"{published_win} {hashlib.file_digest(file, 'sha256').hexdigest()}")
        print("Native Windows startup, graphics and signing require separate validation.")


if __name__ == "__main__":
    args = parse_args(__doc__)
    dest_parent = build_dir(args.platform, args.playtest).parent
    dest_parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".export-", dir=dest_parent) as folder:
        build(Path(folder).resolve(), args.playtest, args.platform, args.target)
