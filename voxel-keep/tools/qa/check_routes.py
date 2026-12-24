"""Run interface, layout, and unassisted play checks in a disposable Godot project."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", "godot")
SEEDS = ["KEEP-2026", "FOREST-258", *(f"ROUTE-{n:04d}" for n in range(1, 11))]


def check(folder, seeds):
    work = folder / "game"
    shutil.copytree(ROOT / "game", work, ignore=shutil.ignore_patterns(
        "addons", ".godot", ".DS_Store", "screenshots", "export_credentials.cfg"))
    home = folder / "home"
    home.mkdir()
    cfg = work / "project.godot"
    cfg.write_text(re.sub(r"(?ms)^\[editor_plugins\].*?(?=^\[|\Z)", "", cfg.read_text()))
    # Fixed-clock headless tests do not drive a real-time audio mixer.
    audio = work / "scripts/core/audio_bank.gd"
    audio.write_text(re.sub(r"(?m)^([ \t]*)\w+\.play\(\)[ \t]*$", r"\1pass", audio.read_text()))
    env = dict(os.environ, HOME=str(home), USERPROFILE=str(home), XDG_DATA_HOME=str(home / "data"),
               XDG_CONFIG_HOME=str(home / "config"), XDG_CACHE_HOME=str(home / "cache"))
    ca = re.compile(r'ERROR: Condition "ret != noErr" is true. Returning: ""\s*at: get_system_ca_certificates \(platform/macos/os_macos.mm:1015\)')

    def run(*args, marker=""):
        p = subprocess.run([GODOT, "--headless", "--audio-driver", "Dummy", "--path", work, *args],
                           cwd=folder, env=env, capture_output=True, text=True, timeout=90)
        log = p.stdout + p.stderr
        if p.returncode or marker not in log or re.search("ERROR:|SCRIPT ERROR|Parse Error|Assertion failed", ca.sub("", log)):
            raise SystemExit(f"Failed {args}\n{log[-2600:]}")
        if marker:
            print(next(line for line in log.splitlines() if marker in line), flush=True)
        elif ca.search(log):
            print("macOS system certificate discovery unavailable to headless Godot.", flush=True)

    run("--import")
    for test in ("test_compile_all", "test_unit_gameplay"):
        run("--script", f"res://tests/{test}.gd", marker="0 failed")
    for test, marker in [("test_interface", "INTERFACE OK"), ("test_routes", "failures=0")]:
        run("--fixed-fps", "60", "--quit-after", "400", f"res://tests/{test}.tscn", marker=marker)
    for seed in seeds:
        run("--fixed-fps", "30", "--quit-after", "1400", "res://tests/auto_playtest.tscn",
            "--", "--test-seed", seed, marker=f"VICTORY STATE VERIFIED | Seed={seed} Floor=3/3")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="voxel-qa-") as tmp:
        check(Path(tmp).resolve(), sys.argv[1:] or SEEDS)
