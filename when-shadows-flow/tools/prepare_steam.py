"""Create a separate Steam export project, without uploading or changing the standalone build."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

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
        raise SystemExit("Provide the assigned Steam AppID for When Shadows Flow.")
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


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app-id", type=int, required=True)
    parser.add_argument("--plugin", type=Path, required=True)
    parser.add_argument("--out", type=Path, default=PROJECT / "build/steam-stage")
    args = parser.parse_args()
    prepare(args.app_id, args.plugin.resolve(), args.out.resolve())
