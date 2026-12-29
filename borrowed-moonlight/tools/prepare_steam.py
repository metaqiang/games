"""Prepare local SteamPipe depots or an optional GodotSteam project. Never upload."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True
import export_macos as mac
import export_windows as win

PROJECT = Path(__file__).resolve().parents[1]
CHECK = """extends SceneTree
func _initialize() -> void:
	if not Engine.has_singleton("Steam"):
		printerr("Missing GodotSteam native libraries for this host")
		quit(1)
		return
	var api: Object = Engine.get_singleton("Steam")
	for method: String in ["steamInitEx", "getSteamID", "getAppID", "setAchievement", "getAchievement", "storeStats", "run_callbacks"]:
		if not api.has_method(method):
			printerr("Missing GodotSteam method ", method)
			quit(1)
			return
	if not api.has_signal("user_stats_stored"):
		printerr("Missing GodotSteam user_stats_stored")
		quit(1)
		return
	print("STEAM METHODS OK")
	quit()
"""


def prepare(app_id: int, plugin: Path, output: Path) -> None:
    if not 0 < app_id < 2**32 or app_id == 480:
        raise SystemExit("Provide the assigned Steam AppID for Borrowed Moonlight.")
    if not plugin.is_dir() or not any(plugin.rglob("*.gdextension")):
        raise SystemExit("Pass the extracted addons/godotsteam folder, including its GDExtension.")
    if output.exists():
        raise SystemExit(f"Choose a new staging directory. Already exists: {output}")
    with tempfile.TemporaryDirectory(prefix="wsf-steam-") as scratch:
        work = Path(scratch) / "game"
        shutil.copytree(PROJECT / "game", work, ignore=shutil.ignore_patterns(
            "addons", "screenshots", ".godot", ".git", ".DS_Store", "export_credentials.cfg", "override.cfg"))
        shutil.copytree(plugin, work / "addons/godotsteam", ignore=shutil.ignore_patterns(
            "steam_appid.txt", ".git", ".godot", ".DS_Store"))
        with (work / "project.godot").open("a", encoding="utf8") as file:
            file.write(f"\n[wsf]\nsteam/app_id={app_id}\n")
        presets = work / "export_presets.cfg"
        presets.write_text(presets.read_text(encoding="utf8").replace("addons/*,", ""), encoding="utf8")
        probe = Path(scratch) / "probe.gd"
        probe.write_text(CHECK, encoding="utf8")
        home = Path(scratch) / "home"
        for directory in ("data", "config", "cache", "Library/Application Support/Godot"):
            (home / directory).mkdir(parents=True, exist_ok=True)
        env = dict(os.environ, HOME=str(home), USERPROFILE=str(home), APPDATA=str(home / "data"),
                   XDG_DATA_HOME=str(home / "data"), XDG_CONFIG_HOME=str(home / "config"),
                   XDG_CACHE_HOME=str(home / "cache"))
        for args in (["--import"], ["--script", str(probe)]):
            result = subprocess.run(["godot", "--path", str(work), "--headless", "--audio-driver", "Dummy", *args],
                                    text=True, capture_output=True, timeout=180, env=env, cwd=work)
            log = result.stdout + result.stderr
            if result.returncode or "ERROR:" in log or (args[0] == "--script" and "STEAM METHODS OK" not in log):
                raise SystemExit(log[-3000:])
        output.mkdir(parents=True)
        (output / "build").mkdir()
        shutil.copytree(work, output / "game", ignore=shutil.ignore_patterns(".godot"))
    print(f"Prepared {output / 'game/project.godot'} for AppID {app_id}. No upload performed.")


def verify_depot(tmp, pack, demo):
    # Each exported PCK runs the onboarding and save tests against its own empty profile.
    home = tmp / "home"
    (home / mac.SUPPORT).mkdir(parents=True)

    def run(*args):
        result = subprocess.run([mac.GODOT, *args], cwd=tmp, env=dict(os.environ, HOME=str(home)),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=180)
        if result.returncode or mac.engine_failed(result.stdout, args):
            raise SystemExit(result.stdout[-2000:])
        return result.stdout

    mac.verify_pack(tmp, pack, run, demo)


def stage_depots(output, demo, app_id, windows_id, macos_id):
    """Stage verified standalone archives, never the entire build directory."""
    packages = mac.build_dir("steam", demo)
    if output.exists():
        raise SystemExit(f"Already staged: {output}. Choose a new directory with --out.")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as scratch:
        tmp = Path(scratch)
        stage = tmp / "stage"
        depots = []
        for folder, depot_id, archive in [("windows-x64", windows_id, win.ZIP), ("macos", macos_id, mac.ZIP)]:
            dest = stage / "content" / folder
            app = mac.TITLE + ".app"
            with zipfile.ZipFile(packages / mac.archive_name(archive, demo)) as z:
                files = z.namelist()
                roots = {name.split("/")[0] for name in files}
                expected = {app} if folder == "macos" else {mac.TITLE + ext for ext in (".exe", ".pck")}
                if (roots != expected or len(files) != len(set(files)) or
                        any(".." in Path(name).parts or "\\" in name for name in files)):
                    raise SystemExit(f"Unexpected archive layout: {archive}")
                z.extractall(dest)
            if folder == "macos":
                (dest / app / "Contents/MacOS" / mac.TITLE).chmod(0o755)
                subprocess.run(["codesign", "--verify", "--deep", "--strict", dest / app], check=True)
                pack = dest / app / "Contents/Resources" / (mac.TITLE + ".pck")
            else:
                win.check_exe(dest / (mac.TITLE + ".exe"))
                pack = dest / (mac.TITLE + ".pck")
            verify_depot(tmp / folder, pack, demo)
            depots.append(f'''        "{depot_id}"
        {{
            "ContentRoot" "content/{folder}"
            "FileMapping" {{ "LocalPath" "*" "DepotPath" "." "Recursive" "1" }}
            "FileExclusion" "*.DS_Store"
        }}''')
        (stage / "logs").mkdir()
        mappings = "\n".join(depots)
        for name, preview in (("preview", 1), ("app_build", 0)):
            (stage / (name + ".vdf")).write_text(f'''"AppBuild"
{{
    "AppID" "{app_id}"
    "Desc" "{mac.TITLE} {mac.RELEASE} {packages.name}"
    "Preview" "{preview}"
    "BuildOutput" "logs"
    "Depots"
    {{
{mappings}
    }}
}}
''', encoding="utf-8")
        stage.rename(output)
    print(f"Prepared {output} for AppID {app_id}. No upload performed.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app-id", type=int, required=True)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--plugin", type=Path, help="Stage a GodotSteam project for manual SDK export.")
    mode.add_argument("--demo", action="store_true", help="Stage the Steam Demo ZIPs for SteamPipe.")
    mode.add_argument("--release", action="store_true", help="Stage the Steam release ZIPs for SteamPipe.")
    parser.add_argument("--windows-depot", type=int)
    parser.add_argument("--macos-depot", type=int)
    parser.add_argument("--out", type=Path, help="New staging directory outside build/.")
    args = parser.parse_args()
    if not 0 < args.app_id < 2**32 or args.app_id == 480:
        parser.error("Provide the assigned Steam AppID.")
    channel = "demo" if args.demo else "release"
    stage = Path("godotsteam") if args.plugin else Path("steampipe") / channel
    out = (args.out or PROJECT / ".staging" / stage).resolve()
    if out.is_relative_to((PROJECT / "build").resolve()):
        parser.error("Keep staging files outside the build directory.")
    ids = (args.windows_depot, args.macos_depot)
    if args.plugin:
        if any(i is not None for i in ids):
            parser.error("Depot IDs apply only to --demo or --release.")
        prepare(args.app_id, args.plugin.resolve(), out)
    else:
        if ids[0] == ids[1] or not all(i and 0 < i < 2**32 for i in ids):
            parser.error("Provide distinct --windows-depot and --macos-depot IDs.")
        stage_depots(out, args.demo, args.app_id, *ids)
