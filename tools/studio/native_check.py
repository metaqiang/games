#!/usr/bin/env python3
"""Run Borrowed Moonlight's Godot 4.8 checks in a disposable copy, with no editor MCP or audio.
python3 tools/studio/native_check.py [--project borrowed-moonlight] [--visual]
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

SPECS = {
    "borrowed-moonlight": ("test_puzzle_engine", "playtest_director", 558,
        ("COMPILE & SCENE LOAD CHECK PASSED", "ALL PUZZLE ENGINE TESTS PASSED!"),
        (14, 111, 135, 152, 183, 214, 236, 292, 320, 348, 378, 408, 438, 468, 490, 503, 516, 527)),
}
ERROR = re.compile(r"SCRIPT ERROR|ERROR:|Parse Error|Failed to load resource|Assertion failed", re.I)


def run_project(binary, source, logs, visual):
    project = source.parent.name
    unit, director, frame_count, markers, shots = SPECS[project]
    logs.mkdir()
    with tempfile.TemporaryDirectory(prefix="game-") as tmp:
        work = Path(tmp).resolve()
        if source.resolve() in work.parents:
            raise ValueError("Temporary directory must be outside the game tree")
        game, home = work / "game", work / "home"
        for folder in ["Library/Application Support/Godot", "Library/Caches/Godot",
                       "data", "config", "cache", "temp"]:
            (home / folder).mkdir(parents=True, exist_ok=True)
        env = dict(os.environ, HOME=str(home), USERPROFILE=str(home), XDG_DATA_HOME=str(home / "data"),
                   XDG_CACHE_HOME=str(home / "cache"), XDG_CONFIG_HOME=str(home / "config"),
                   APPDATA=str(home / "data"), LOCALAPPDATA=str(home / "cache"), TMPDIR=str(home / "temp"))
        skip = shutil.ignore_patterns("screenshots", ".godot", ".git", ".DS_Store", "addons")
        def filtered(folder, files):
            return skip(folder, files) | {name for name in files if (Path(folder) / name).is_symlink()}
        shutil.copytree(source, game, ignore=filtered)
        cfg = game / "project.godot"
        data = cfg.read_text(encoding="utf8")
        data = re.sub(r"(?ms)^\[editor_plugins\].*?(?=^\[|\Z)", "", data)
        data = re.sub(r"(?m)^config/(use_custom_user_dir|custom_user_dir_name)=.*$", "", data)
        data = data.replace("[application]", '[application]\nconfig/use_custom_user_dir=true\n'
                            f'config/custom_user_dir_name="qa-{work.name}"')
        cfg.write_text(data, encoding="utf8")
        # Dummy playback alone doesn't stop mixing. Skip calls in the copied autoloads.
        for audio in (game / "scripts/core").glob("audio*.gd"):
            data = re.sub(r"(?m)^([ \t]*)\w+\.play\(\)[ \t]*$", r"\1pass", audio.read_text(encoding="utf8"))
            audio.write_text(data, encoding="utf8")

        def check(label, *flags, marker=None, graphical=False):
            cmd = [binary, "--path", str(game), "--audio-driver", "Dummy"]
            if not graphical:
                cmd += ["--headless"]
            elif sys.platform == "darwin":
                cmd += ["--rendering-driver", "metal"]
            cmd.extend(flags)
            path = logs / (label + ".log")
            # Larger islands increase the cost of exhaustive mechanic checks
            # and the fixed-seed gameplay probes. Keep their sample sizes.
            timeout = 180 if graphical or label in ("physics", "shadow_pushes", "framing", "motion") else 90
            if label in ("courtyard_design", "echo_design", "difficulty", "moonrise"):
                timeout = 600
            with path.open("w") as out:
                try:
                    result = subprocess.run(cmd, env=env, cwd=game, stdout=out,
                        stderr=subprocess.STDOUT, timeout=timeout)
                except subprocess.TimeoutExpired as exc:
                    raise RuntimeError(f"{label} timed out. Check desktop access and {path}") from exc
            text = path.read_text(errors="replace")
            # These tests run offline. Report the exact macOS sandbox diagnostic
            # from Godot's CA lookup and leave the original error in the raw log.
            if sys.platform == "darwin" and not graphical:
                text, count = re.subn(
                    r'(?m)^ERROR: Condition "ret != noErr" is true\. Returning: ""\s*'
                    r'at: get_system_ca_certificates \(platform/macos/os_macos\.mm:1015\)$', "", text)
                if count:
                    print(f"WARN {label} macOS headless CA lookup unavailable", flush=True)
            errors = [s for s in text.splitlines() if ERROR.search(s)]
            if result.returncode or errors or (marker and marker not in text):
                reason = errors[:2] or [f"exit {result.returncode}, required marker {marker}"]
                raise RuntimeError(f"{project} {label} failed: {reason} — {path}")
            print(f"PASS {project} {label}", flush=True)

        if project == "borrowed-moonlight":
            for guard in ("check_shaders", "check_localizations"):
                tool = source.parent / "tools" / (guard + ".py")
                result = subprocess.run([sys.executable, str(tool.resolve())], env=env,
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                        timeout=30, text=True)
                (logs / (guard + ".log")).write_text(result.stdout, encoding="utf8")
                if result.returncode:
                    raise RuntimeError(f"{guard} failed: {result.stdout[:700]}")
                print(f"PASS {project} {guard}", flush=True)
        check("import", "--import")
        for script, marker in zip(("test_compile_all", unit), markers):
            check(script, "--script", f"res://tests/{script}.gd", marker=marker)
        check("main", "--fixed-fps", "30", "--quit-after", "8")
        if project == "borrowed-moonlight":
            check("font_coverage", "--script", "res://tests/test_font_coverage.gd", marker="FONT COVERAGE CHECK PASSED")
            check("difficulty", "--script", str(source.parent.resolve() / "tools/check_difficulty.gd"), marker="DIFFICULTY CHECK PASSED")
            check("moonrise", "--script", str(source.parent.resolve() / "tools/check_difficulty.gd"),
                  "--", "--moonrise", marker="DIFFICULTY CHECK PASSED")
            check("physics", "--script", str(source.parent.resolve() / "tools/check_physics.gd"), marker="PHYSICS CHECK PASSED")
            check("pagination", "--fixed-fps", "60", "--quit-after", "4500",
                  "res://tests/test_pagination.tscn", marker="PAGINATION CHECK PASSED")
            check("courtyard_design", "--script", str(source.parent.resolve() / "tools/check_courtyard.gd"), marker="COURTYARD CHECK PASSED")
            check("shade_design", "--script", str(source.parent.resolve() / "tools/check_shade.gd"), marker="SHADE CHECK PASSED")
            check("echo_design", "--script", str(source.parent.resolve() / "tools/check_echo.gd"), marker="ECHO CHECK PASSED")
            check("echo_rules", "--script", "res://tests/test_echo_rules.gd", marker="failures 0")
            check("push_rules", "--script", "res://tests/test_push_rules.gd", marker="failures 0")
            check("beams", "--script", "res://tests/test_beams.gd", marker="BEAM CHECK PASSED")
            check("shadow_pushes", "--script", str(source.parent.resolve() / "tools/check_shadow_pushes.gd"), marker="SHADOW PUSH CHECK PASSED")
            check("framing", "--fixed-fps", "60", "--quit-after", "2400",
                  "res://tests/test_framing.tscn", marker="FRAMING CHECK PASSED")
            check("slots", "--script", "res://tests/test_slots.gd", marker="SLOT CHECK PASSED")
            check("save_recovery", "--script", "res://tests/test_save_recovery.gd", marker="SAVE RECOVERY CHECK PASSED")
            check("demo_import", "--script", "res://tests/test_demo_import.gd", marker="DEMO IMPORT CHECK PASSED")
            check("profiles_ui", "--fixed-fps", "60", "--quit-after", "1300",
                  "res://tests/test_profiles_ui.tscn", marker="PROFILE UI CHECK PASSED")
            check("menus", "--fixed-fps", "60", "--quit-after", "1000",
                  "res://tests/test_menus.tscn", marker="MENU CHECK PASSED")
            check("campaign", "--fixed-fps", "60", "--quit-after", "9500",
                  "res://tests/test_campaign.tscn", marker="CAMPAIGN CHECK PASSED")
            # The twelve-island arrival checks alone watch 18 × 64 frames.
            check("archipelago", "--fixed-fps", "60", "--quit-after", "2000",
                  "res://tests/test_archipelago.tscn", marker="ARCHIPELAGO CHECK PASSED")
            check("story", "--fixed-fps", "60", "--quit-after", "2000",
                  "res://tests/test_story.tscn", marker="STORY CHECK PASSED")
            check("motion", "--fixed-fps", "60", "--quit-after", "1200",
                  "res://tests/test_motion.tscn", marker="MOTION CHECK PASSED")
        scene = f"res://tests/{director}.tscn"
        run = ("--fixed-fps", "30", "--quit-after", str(frame_count), scene)
        check("play", *run)
        if project == "borrowed-moonlight":
            save = next((p for p in home.rglob("shadow_flows_save.json") if "profiles" not in p.parts), None)
            if not save:
                raise RuntimeError("Missing playtest save in isolated HOME")
            rec = json.loads(save.read_text(encoding="utf8"))
            # The director confirms 02 manually after waiting at 01. Later
            # developer travel must not overwrite the active puzzle.
            if rec.get("record") != {"0": True} or "best_stars" in rec or "bests" in rec or rec.get("level") != 1:
                raise RuntimeError("Director did not solve #1 or developer travel leaked into the profile")
        if visual:
            # No --headless with a graphical recording. Keep only selected diagnostic frames.
            check("metal" if sys.platform == "darwin" else "capture", "--write-movie",
                  str(work / "shot.png"), *run, graphical=True)
            frames = sorted(work.glob("shot*.png"))
            if len(frames) <= max(shots):
                raise RuntimeError(f"Only {len(frames)} frames were captured")
            for pos in shots:
                frame = frames[pos]
                if frame.stat().st_size < 2048:
                    raise RuntimeError("Possibly empty image: " + str(frame))
                shutil.copyfile(frame, logs / f"frame_{pos:04d}.png")
            print(f"REVIEW {len(shots)} captured frames in {logs}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--project", choices=tuple(SPECS), help="Default: borrowed-moonlight")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN") or shutil.which("godot"))
    parser.add_argument("--visual", action="store_true", help="Record native frames on a desktop session")
    parser.add_argument("--output", type=Path, help="Parent of a new directory for logs and images")
    args = parser.parse_args()
    root = args.root.resolve()
    if not args.godot or not shutil.which(args.godot):
        parser.error("Set GODOT_BIN to the Godot 4.8 executable")
    binary = str(Path(shutil.which(args.godot)).resolve())
    projects = [args.project] if args.project else list(SPECS)
    for name in projects:
        if not (root / name / "game/project.godot").is_file():
            parser.error("No game found under " + str(root / name))
    if args.output:
        if any((root / name / "game").resolve() in (args.output.resolve(), *args.output.resolve().parents)
               for name in SPECS):
            parser.error("Use a result directory outside the game roots")
        args.output.mkdir(exist_ok=True, parents=True)
    out = Path(tempfile.mkdtemp(prefix="studio-qa-", dir=args.output)).resolve()
    print(f"Logs: {out}", flush=True)
    failures = []
    for name in projects:
        try:
            run_project(binary, root / name / "game", out / name, args.visual)
        except (RuntimeError, ValueError, OSError) as error:
            failures.append(name)
            print(f"FAIL {error}", file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
