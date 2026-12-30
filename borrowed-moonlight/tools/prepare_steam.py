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
import export as exp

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
    (home / exp.SUPPORT).mkdir(parents=True)

    def run(*args):
        result = subprocess.run([exp.GODOT, *args], cwd=tmp, env=dict(os.environ, HOME=str(home)),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=180)
        if result.returncode or exp.engine_failed(result.stdout, args):
            raise SystemExit(result.stdout[-2000:])
        return result.stdout

    exp.verify_pack(tmp, pack, run, demo)


def stage_depots(output, demo, app_id, windows_id, macos_id):
    """Stage verified standalone archives, never the entire build directory."""
    packages = exp.build_dir("steam", demo)
    if output.exists():
        raise SystemExit(f"Already staged: {output}. Choose a new directory with --out.")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as scratch:
        tmp = Path(scratch)
        stage = tmp / "stage"
        depots = []
        for folder, depot_id, target in [("windows-x64", windows_id, "windows"), ("macos", macos_id, "macos")]:
            dest = stage / "content" / folder
            app = exp.TITLE + ".app"
            archive = exp.archive_name(target, demo)
            with zipfile.ZipFile(packages / archive) as z:
                files = z.namelist()
                roots = {name.split("/")[0] for name in files}
                expected = {app} if folder == "macos" else {exp.TITLE + ext for ext in (".exe", ".pck")}
                if (roots != expected or len(files) != len(set(files)) or
                        any(".." in Path(name).parts or "\\" in name for name in files)):
                    raise SystemExit(f"Unexpected archive layout: {archive}")
                z.extractall(dest)
            if folder == "macos":
                (dest / app / "Contents/MacOS" / exp.TITLE).chmod(0o755)
                subprocess.run(["codesign", "--verify", "--deep", "--strict", dest / app], check=True)
                pack = dest / app / "Contents/Resources" / (exp.TITLE + ".pck")
            else:
                exp.check_exe(dest / (exp.TITLE + ".exe"))
                pack = dest / (exp.TITLE + ".pck")
            verify_depot(tmp / folder, pack, demo)
            if app_id is None:
                continue
            depots.append(f'''        "{depot_id}"
        {{
            "ContentRoot" "content/{folder}"
            "FileMapping" {{ "LocalPath" "*" "DepotPath" "." "Recursive" "1" }}
            "FileExclusion" "*.DS_Store"
        }}''')
        if app_id is None:
            print("Both standalone depots verified locally. No Steam files generated.")
            return
        (stage / "logs").mkdir()
        mappings = "\n".join(depots)
        channel = "demo" if demo else "release"
        for name, preview in (("preview", 1), ("app_build", 0)):
            (stage / (name + ".vdf")).write_text(f'''"AppBuild"
{{
    "AppID" "{app_id}"
    "Desc" "{exp.TITLE} {exp.RELEASE} {channel}"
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
    parser.add_argument("--app-id", type=int)
    parser.add_argument("--verify-only", action="store_true",
                        help="Check both archives locally without Steam IDs, staging or upload.")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--plugin", type=Path, help="Stage a GodotSteam project for manual SDK export.")
    mode.add_argument("--demo", action="store_true", help="Stage the Steam Demo ZIPs for SteamPipe.")
    mode.add_argument("--release", action="store_true", help="Stage the Steam release ZIPs for SteamPipe.")
    parser.add_argument("--windows-depot", type=int)
    parser.add_argument("--macos-depot", type=int)
    parser.add_argument("--out", type=Path, help="New staging directory outside build/.")
    args = parser.parse_args()
    if args.verify_only:
        if args.plugin or args.out or any(i is not None for i in (args.app_id, args.windows_depot, args.macos_depot)):
            parser.error("--verify-only takes just --demo or --release.")
        with tempfile.TemporaryDirectory(prefix="moon-verify-") as folder:
            stage_depots(Path(folder) / "verify", args.demo, None, None, None)
        sys.exit(0)
    if not args.app_id or not 0 < args.app_id < 2**32 or args.app_id == 480:
        parser.error("Provide the assigned Steam AppID.")
    stage = Path("godotsteam") if args.plugin else Path("steampipe") / exp.build_tag(args.demo)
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
