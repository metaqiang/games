"""Build and locally verify Closing Bell for macOS and Windows on macOS with Godot 4.8 and isolated save data."""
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
import tempfile
import zipfile

PROJECT = Path(__file__).resolve().parents[1]
GAME = PROJECT / "game"
CONFIG = dict(line.split("=", 1) for line in (GAME / "project.godot").read_text(encoding="utf-8").splitlines()
              if line.startswith(("config/name=", "config/version=")))
TITLE = json.loads(CONFIG["config/name"])
RELEASE = json.loads(CONFIG["config/version"])
PLATFORMS = ("steam", "taptap-play")
TARGETS = ("all", "macos", "windows")
GODOT = os.getenv("GODOT", "godot")
VERSION = "4.8.stable"
SUPPORT = Path("Library/Application Support/Godot")
TEMPLATES = Path("export_templates") / VERSION
MAC_TEMPLATE = "macos.zip"
WIN_TEMPLATE = "windows_release_x86_64.exe"
# templates/windows_release_x86_64.exe from Godot_v4.8-stable_export_templates.tpz
WIN_TEMPLATE_SHA256 = "582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb"
BUNDLE = "com.finbone.closingbell"

# Consume the license information from the actual engine used at build time.
NOTICES = """extends SceneTree
func _initialize():
    var notes := FileAccess.open("res://Notices.txt", FileAccess.READ_WRITE)
    notes.seek_end()
    notes.store_line("\\n" + Engine.get_license_text())
    for part in Engine.get_copyright_info():
        notes.store_line("\\n" + part.name)
        for info in part.parts:
            notes.store_line("Copyright " + ", ".join(info.copyright) + " (" + info.license + ")")
    var licenses := Engine.get_license_info()
    for key in licenses:
        notes.store_line("\\n" + key + "\\n" + licenses[key])
    notes.close()
    quit()
"""
# Read both exported packs through Godot so the same checks cover remapped
# textures, fonts, scenes and compiled GDScript on either platform.
CHECK = f"""extends SceneTree
func _initialize():
    var expected := {{
        "application/config/name": "{TITLE}",
        "application/config/version": "{RELEASE}",
        "application/run/main_scene": "res://boot.tscn",
        "display/window/size/mode": Window.MODE_FULLSCREEN,
        "display/window/vsync/vsync_mode": 1,
        "display/window/stretch/mode": "canvas_items",
        "display/window/stretch/aspect": "expand",
        "display/window/dpi/allow_hidpi": true,
    }}
    for key in expected:
        if ProjectSettings.get_setting(key) != expected[key]:
            printerr("Wrong packaged setting ", key, " = ", ProjectSettings.get_setting(key))
            quit(2)
            return
    if root.content_scale_size != Vector2i(1440, 810) \\
            or root.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS \\
            or root.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_EXPAND:
        printerr("Wrong viewport policy")
        quit(2)
        return
    if FileAccess.get_file_as_string("res://Notices.txt").length() < 10000:
        quit(3)
        return
    for name in ["boot.tscn", "finbone.gd", "preferences.gd", "run_setup.gd", "route.gd", "fieldguide.gd", "lessons.gd", "table_cues.gd", "desk.tscn", "desk.gd", "foley.gd", "market.gd", "handbook.gd",
            "engraving.gd", "score.gd", "exchange.gd", "marquee.gd", "hand.gd", "order_ticket.gd", "skill_icons.gd", "reward.gd",
            "studies.gd", "advice.gd", "pixel_ui.gd", "epiphany.gd",
            "archive.gd", "office_mesh.gd", "rain_office.gd", "rain_city.gd", "rain_glass.gdshader",
            "rain_skyline.gdshader", "prop_finish.gdshader", "prop_outline.gdshader", "prop_steam.gdshader",
            "contact.gdshader", "phosphor_glass.gdshader", "trader_props.gd", "quote_surface.gd", "desk_focus.gdshader", "tape_motion.gd",
            "order_glaze.gdshader", "security_paper.gdshader",
            "financial_district.png", "treasury.gd", "gilt.png", "banknotes.png", "itinerary.gd", "map_surface.gd", "contract_slip.gd", "pile_label.gd", "desk_transition.gd", "folio_tabs.gd", "desk_input.gd", "fonts/moonquay_text.ttf", "fonts/press_latin.ttf", "fonts/terminal.ttf", "fonts/press_serif.ttf", "fonts/press_serif_bold.ttf", "fonts/press_serifkr.ttf", "fonts/press_serifkr_bold.ttf", "fonts/crt_pixel_16.ttf", "desk_veneer.gdshader", "desk_finish.gdshader", "night_felt.gdshader", "night_metal.gdshader",
            "localization.gd", "felt.gdshader", "undertow.gdshader", "phosphor.gdshader", "banknote.gd",
            "dealer.png", "daybreak.png", "wordmark.png", "exchange_hall.png", "icon.svg", "cabinet.png", "relics.png", "fonts/ark_pixel_12px_zh_cn.ttf", "fonts/hangul.gd", "fonts/pixel_fallback.gd", "prop_halation.gdshader"]:
        var path: String = "res://" + name
        if not ResourceLoader.exists(path) or load(path) == null:
            printerr("Missing packaged resource ", path)
            quit(4)
            return
    var language = load("res://localization.gd").new()
    for table in language.FILES:
        var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + table + ".json"))
        if not data is Dictionary or data.is_empty():
            printerr("Invalid language file ", table)
            quit(10)
            return
    language.set_language("en")
    if language.text("开始游戏") != "Start" or language.text("收盘明细") != "Breakdown" or language.text("翻面") == "翻面":
        printerr("Failed to render packed UI strings")
        quit(11)
        return
    var studies = load("res://studies.gd").new()
    if studies.book.size() != 8:
        printerr("Missing study data")
        quit(8)
        return
    studies.go(7)
    if studies.market.hand.size() != 2 or studies.market.candles != 4:
        quit(9)
        return
    var market = load("res://market.gd").new()
    for count in [3, 5, 8]:
        if not market.start(2026, 2, count) or market.deltas.size() != count or not market.Route.try_clear(market):
            printerr("Packaged market failed at ", count, " candles")
            quit(7)
            return
    var lengths := {{"opening-bell": 48.0, "ticker-room": 160.0, "fast-tape": 160.0, "margin-call": 160.0}}
    for stem in lengths:
        var music = load("res://audio/" + stem + ".ogg")
        if music == null or not music.loop or absf(music.get_length()-lengths[stem])>0.01:
            printerr("Invalid soundtrack ", stem)
            quit(6)
            return
    _check_layout.call_deferred()

func _check_layout():
    # Headless display drivers do not support changing the real window size.
    # Resize the actual packed scene in a virtual viewport instead.
    var viewport := SubViewport.new()
    root.add_child(viewport)
    var desk = load("res://desk.tscn").instantiate()
    desk.profile_path = "user://verify-pack.json"
    viewport.add_child(desk)
    for size in [Vector2i(1440,900), Vector2i(1440,1080), Vector2i(1890,810), Vector2i(1440,810)]:
        viewport.size = size
        var visible := Rect2(-desk.position, Vector2(size))
        if not visible.get_center().is_equal_approx(Vector2(720,405)) or not desk._bounds().encloses(visible):
            printerr("Uncovered or off-center desk at ", size)
            viewport.free()
            quit(5)
            return
    viewport.free()
    print("PACK_OK")
    quit()
"""


def parse_args(description=__doc__):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--platform", choices=PLATFORMS, default="steam",
                        help="Local output folder only. No SDK integration or upload.")
    parser.add_argument("--target", choices=TARGETS, default="all",
                        help="Export both desktop platforms (default) or a single target.")
    return parser.parse_args()


def build_dir(platform="steam"):
    if platform not in PLATFORMS:
        raise ValueError(f"Unknown platform: {platform}")
    return PROJECT / "build" / platform / RELEASE


def archive_name(target):
    stem = TITLE.replace(" ", "-")
    if target == "macos":
        return f"{stem}-macOS-{RELEASE}.zip"
    if target == "windows":
        return f"{stem}-Windows-x64-{RELEASE}.zip"
    raise ValueError(f"Unknown target: {target}")


def check_windows(exe):
    raw = exe.read_bytes()
    pe = struct.unpack_from("<I", raw, 60)[0]
    if (raw[:2] != b"MZ" or raw[pe:pe + 6] != b"PE\0\0\x64\x86"
            or struct.unpack_from("<H", raw, pe + 24)[0] != 0x20B):
        raise SystemExit("Invalid x64 executable")
    for field in (TITLE, RELEASE + ".0", "Finbone"):
        if (field + "\0").encode("utf-16-le") not in raw:
            raise SystemExit(f"Missing Windows resource: {field}")


def find_template(name):
    roots = [PROJECT.parent / ".studio-local/godot" / VERSION, Path.home() / SUPPORT / TEMPLATES]
    src = next((root / name for root in roots if (root / name).is_file()), None)
    if not src:
        raise SystemExit(f"Missing {name} in {roots}")
    return src


def make_runner(cwd, home):
    (home / SUPPORT).mkdir(parents=True, exist_ok=True)

    def run(*args):
        r = subprocess.run(args, cwd=cwd, env=dict(os.environ, HOME=str(home)),
                           timeout=180, capture_output=True, text=True)
        log = r.stdout + r.stderr
        # macOS headless sandbox can deny access to the CA store during offline exports.
        log = re.sub(r'(?m)^ERROR: Condition "ret != noErr" is true\. Returning: ""\s*'
                     r'at: get_system_ca_certificates \(platform/macos/os_macos\.mm:1015\)$', "", log)
        if r.returncode or "ERROR:" in log:
            raise SystemExit(f"Failed {args}\n{log[-3500:]}")
        return log

    return run


def verify_gameplay(runner, pack):
    # Run through the freshly extracted data. These scripts live outside the
    # archive so shipping builds need neither developer controls nor test data.
    for script, marker in (("desk_test.gd", "DESK_OK"),
                           ("intro_test.gd", "0 failures"),
                           ("test_preferences.gd", "0 failures"),
                           ("test_languages.gd", "0 failures"),
                           ("test_districts.gd", "District UI failures: 0"),
                           ("test_profile_recovery.gd", "0 failures"),
                           ("test_seed.gd", "0 failures"),
                           ("test_archive.gd", "0 failures"),
                           ("test_rain_desk.gd", "0 failures"),
                           ("test_tape_motion.gd", "0 failures"),
                           ("test_pad.gd", "0 failures"),
                           ("test_run_inputs.gd", "0 failures"),
                           ("test_quotes.gd", "0 failures")):
        report = runner(GODOT, "--headless", "--audio-driver", "Dummy",
                        "--main-pack", pack, "--fixed-fps", "60", "--quit-after", "6000",
                        "--script", PROJECT / "tests" / script)
        if marker not in report or "FAIL" in report:
            raise SystemExit(f"Gameplay check failed for {pack} / {script}\n{report[-900:]}")
        print(f"  {script}  {report.strip().splitlines()[-1]}", flush=True)


def build(tmp, platform="steam", target="all"):
    if target not in TARGETS:
        raise ValueError(f"Unknown target: {target}")
    want_mac = target in ("all", "macos")
    want_win = target in ("all", "windows")

    home, work = tmp / "home", tmp / "game"
    local = home / SUPPORT / TEMPLATES
    local.mkdir(parents=True)
    if want_mac:
        (local / MAC_TEMPLATE).symlink_to(find_template(MAC_TEMPLATE))
    if want_win:
        win_template = find_template(WIN_TEMPLATE)
        with win_template.open("rb") as f:
            if hashlib.file_digest(f, "sha256").hexdigest() != WIN_TEMPLATE_SHA256:
                raise SystemExit(f"Unexpected Godot release template: {win_template}")
        (local / WIN_TEMPLATE).symlink_to(win_template)

    run = make_runner(tmp, home)
    if not run(GODOT, "--version").startswith(VERSION + "."):
        raise SystemExit(f"Expected Godot {VERSION}")
    shutil.copytree(GAME, work, ignore=shutil.ignore_patterns(
        ".godot", "addons", "fallback.ttf*", "kr.ttf*", "sans.ttf*", "serif.ttf*", "models", "shaders", "broker.gd*", "pixel_stage.gd*",
        "PressStart2P-Regular.ttf*", "moonquay_display.ttf*", "fusion.ttf*", "silk.ttf*", "ark.ttf*", "counter.ttf*",
        "masthead.png*", "midnight.png*", "night_desk.png*", "bell_press_*.png*",
        "hall.png*", "skyline.png*", "dawn.png*", "signal.png*",
        "screenshots", "tests", ".DS_Store", "export_credentials.cfg", "override.cfg"))
    headless = ("--headless", "--audio-driver", "Dummy")
    engine = (GODOT, *headless, "--path", work)
    run(*engine, "--import")
    script = tmp / "notices.gd"
    script.write_text(NOTICES, encoding="utf-8")
    run(*engine, "--script", script)
    with (work / "Notices.txt").open("a", encoding="utf-8") as out:
        for file in sorted(work.rglob("LICENSE*.txt")):
            out.write("\n" + file.read_text(encoding="utf-8"))

    app, exe, pck = TITLE + ".app", TITLE + ".exe", TITLE + ".pck"
    check = tmp / "check.gd"
    check.write_text(CHECK, encoding="utf-8")

    released_app = None
    mz = None
    wz = None

    if want_mac:
        mz = tmp / archive_name("macos")
        print("Exporting macOS universal...", flush=True)
        with tempfile.TemporaryDirectory(prefix="staging-mac-", dir=tmp) as staging:
            mac = Path(staging)
            run(*engine, "--export-release", "macOS", mac / app)
            run("ditto", "-c", "-k", "--norsrc", mac, mz)
        with zipfile.ZipFile(mz) as z:
            if any(p.endswith((".gd", ".tscn", ".godot", ".pdb", ".bak", ".new", "night.json", ".DS_Store"))
                   or set(p.split("/")) & {".git", "tests", ".godot", "screenshots"}
                   for p in z.namelist()):
                raise SystemExit(f"Development files or saves in {mz.name}")
            if {p.split("/")[0] for p in z.namelist()} != {app} or z.testzip():
                raise SystemExit(f"Unexpected contents or CRC in {mz.name}")
        checked_mac = tmp / "verified-mac"
        run("ditto", "-x", "-k", mz, checked_mac)
        released_app = checked_mac / app
        contents = released_app / "Contents"
        info = plistlib.loads((contents / "Info.plist").read_bytes())
        if (info["CFBundleIdentifier"], info["CFBundleShortVersionString"], info["CFBundleExecutable"]) != (
                BUNDLE, RELEASE, TITLE):
            raise SystemExit("Unexpected app metadata")
        if info.get("NSHighResolutionCapable") is not True:
            raise SystemExit("Retina support disabled in macOS bundle")
        binary = contents / "MacOS" / TITLE
        run("codesign", "--verify", "--deep", "--strict", released_app)
        if set(run("lipo", "-archs", binary).split()) != {"arm64", "x86_64"}:
            raise SystemExit("Expected a universal macOS executable")
        mac_verify = make_runner(tmp, tmp / "home-mac-verify")
        if "PACK_OK" not in mac_verify(GODOT, *headless, "--main-pack", contents / "Resources" / pck,
                                       "--script", check, "--quit-after", "30"):
            raise SystemExit("macOS pack or notices check failed")
        verify_gameplay(mac_verify, contents / "Resources" / pck)
        mac_boot = make_runner(tmp, tmp / "home-mac-boot")
        mac_boot(binary, *headless, "--fixed-fps", "60", "--quit-after", "220")

    if want_win:
        wz = tmp / archive_name("windows")
        print("Exporting Windows x64...", flush=True)
        with tempfile.TemporaryDirectory(prefix="staging-windows-", dir=tmp) as staging:
            win = Path(staging)
            run(*engine, "--export-release", "Windows Desktop", win / exe)
            with zipfile.ZipFile(wz, "w", zipfile.ZIP_DEFLATED) as z:
                for name in (exe, pck):
                    z.write(win / name, name)
        with zipfile.ZipFile(wz) as z:
            if {p.split("/")[0] for p in z.namelist()} != {exe, pck} or z.testzip():
                raise SystemExit(f"Unexpected contents or CRC in {wz.name}")
        checked_win = tmp / "verified-win"
        run("ditto", "-x", "-k", wz, checked_win)
        check_windows(checked_win / exe)
        win_verify = make_runner(tmp, tmp / "home-win-verify")
        if "PACK_OK" not in win_verify(GODOT, *headless, "--main-pack", checked_win / pck,
                                       "--script", check, "--quit-after", "30"):
            raise SystemExit("Windows pack or notices check failed")
        verify_gameplay(win_verify, checked_win / pck)
        win_boot = make_runner(tmp, tmp / "home-win-boot")
        win_boot(GODOT, "--main-pack", checked_win / pck, *headless, "--fixed-fps", "60", "--quit-after", "220")

    # Only publish once all requested targets started correctly in headless mode.
    dest = build_dir(platform)
    dest.mkdir(parents=True, exist_ok=True)
    if released_app is not None:
        target_app = dest / app
        if target_app.exists():
            if target_app.is_symlink() or plistlib.loads(
                    (target_app / "Contents/Info.plist").read_bytes())["CFBundleIdentifier"] != BUNDLE:
                raise SystemExit(f"Unrelated app at {target_app}")
            target_app.rename(tmp / "previous.app")
        released_app.rename(target_app)
        run("codesign", "--verify", "--deep", "--strict", target_app)
        path = mz.replace(dest / mz.name)
        with path.open("rb") as f:
            print(path, hashlib.file_digest(f, "sha256").hexdigest())
    if wz is not None:
        path = wz.replace(dest / wz.name)
        with path.open("rb") as f:
            print(path, hashlib.file_digest(f, "sha256").hexdigest())
        print("Native Windows execution remains untested.")


if __name__ == "__main__":
    args = parse_args(__doc__)
    dest_parent = build_dir(args.platform).parent
    dest_parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".export-", dir=dest_parent) as folder:
        build(Path(folder).resolve(), args.platform, args.target)
