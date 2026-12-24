#!/usr/bin/env python3
"""Automated Godot 4.8 QA & Visual Capture Harness for Voxel Keep: Ember Relic."""

import argparse
import glob
import os
import shutil
import subprocess
import sys

WS_ROOT = "/Users/metaqiang/code/games/voxel-keep"
GAME_DIR = os.path.join(WS_ROOT, "game")
GODOT_BIN = "/opt/homebrew/bin/godot"

SCRIPTS_TO_CHECK = [
    "res://scripts/core/game_state.gd",
    "res://scripts/core/audio_bank.gd",
    "res://scripts/core/main_game.gd",
    "res://scripts/entities/player_controller.gd",
    "res://scripts/entities/enemy_slime.gd",
    "res://scripts/entities/relic_gem.gd",
    "res://scripts/entities/shrine_goal.gd",
    "res://scripts/level/camera_pixel_rig.gd",
    "res://scripts/level/keep_arena.gd",
    "res://scripts/ui/hud_controller.gd",
    "res://tests/test_unit_gameplay.gd",
    "res://tests/auto_playtest.gd",
]


def _build_godot_env():
    env = os.environ.copy()
    real_godot_dir = os.path.expanduser("~/Library/Application Support/Godot")
    try:
        os.makedirs(real_godot_dir, exist_ok=True)
        probe = os.path.join(real_godot_dir, ".write_probe")
        with open(probe, "w") as f:
            f.write("ok")
        os.remove(probe)
    except OSError:
        sandbox_home = "/tmp/voxel_keep_godot_home"
        os.makedirs(os.path.join(sandbox_home, "Library", "Application Support", "Godot"), exist_ok=True)
        os.makedirs(os.path.join(sandbox_home, "Library", "Caches", "Godot"), exist_ok=True)
        env["HOME"] = sandbox_home
    return env


def run_step(cmd, timeout=90, label=""):
    print(f"\n=== [{label}] {' '.join(cmd)} ===")
    proc = subprocess.run(
        cmd,
        cwd=WS_ROOT,
        env=_build_godot_env(),
        capture_output=True,
        text=True,
        timeout=timeout,
    )
    out = (proc.stdout or "") + "\n" + (proc.stderr or "")
    lines = [ln for ln in out.splitlines() if ln.strip()]
    for ln in lines[-35:]:
        print(ln)
    if proc.returncode != 0:
        print(f"[ERROR] {label} exited with code {proc.returncode}")
        return False, out
    bad = []
    for idx, ln in enumerate(lines):
        next_ln = lines[idx + 1] if idx + 1 < len(lines) else ""
        if "SCRIPT ERROR" in ln or "Parse Error" in ln or "Failed to load resource" in ln:
            bad.append(ln)
        elif "ERROR: Condition" in ln and "get_system_ca_certificates" not in next_ln:
            bad.append(ln)
    if bad:
        print(f"[ERROR] {label} logged script/resource errors:")
        for b in bad:
            print("  ->", b)
        return False, out
    return True, out


def step_import():
    ok, _ = run_step(
        [GODOT_BIN, "--path", GAME_DIR, "--headless", "--import"],
        timeout=90,
        label="GODOT IMPORT",
    )
    return ok


def step_static_check():
    ok, out = run_step(
        [GODOT_BIN, "--path", GAME_DIR, "--headless", "--script", "res://tests/test_compile_all.gd"],
        timeout=60,
        label="FULL GDSCRIPT & SCENE COMPILE CHECK",
    )
    if ok and "0 failed" not in out:
        print("[ERROR] Compile check did not confirm '0 failed'")
        return False
    return ok


def step_unit_tests():
    ok, out = run_step(
        [GODOT_BIN, "--path", GAME_DIR, "--headless", "--script", "res://tests/test_unit_gameplay.gd"],
        timeout=60,
        label="HEADLESS UNIT TESTS",
    )
    if ok and "0 failed" not in out:
        print("[ERROR] Unit tests did not confirm '0 failed'")
        return False
    return ok


def step_capture(tag: str, frames: int):
    shot_dir = os.path.join(GAME_DIR, "screenshots", tag)
    if os.path.exists(shot_dir):
        shutil.rmtree(shot_dir)
    os.makedirs(shot_dir, exist_ok=True)
    gdignore = os.path.join(GAME_DIR, "screenshots", ".gdignore")
    if not os.path.exists(gdignore):
        open(gdignore, "w").close()

    movie_base = os.path.join(shot_dir, "frame.png")
    ok, out = run_step(
        [
            GODOT_BIN,
            "--path",
            GAME_DIR,
            "--write-movie",
            movie_base,
            "--fixed-fps",
            "30",
            "--quit-after",
            str(frames),
            "res://tests/auto_playtest.tscn",
        ],
        timeout=120,
        label=f"AUTO PLAYTEST CAPTURE ({tag})",
    )
    pngs = sorted(glob.glob(os.path.join(shot_dir, "frame*.png")))
    print(f"[CAPTURE] Generated {len(pngs)} frames in {shot_dir}")
    if len(pngs) < 10:
        print("[ERROR] Too few frames captured!")
        return False
    # Extract key diagnostic snapshots covering Title(ZH), Floor1 Combat, Draft Cards, Floor2(EN+Pad), Floor3 Boss, Victory(ZH)
    import re
    tick_draft = None
    tick_fl2 = None
    tick_fl3 = None
    for ln in out.splitlines():
        m = re.search(r"Tick (\d+):.*Entering Floor 2", ln)
        if m:
            tick_draft = max(10, int(m.group(1)) - 18)
        m2 = re.search(r"Tick (\d+): Floor 2 switched to EN", ln)
        if m2:
            tick_fl2 = int(m2.group(1)) + 30
        m3 = re.search(r"Tick (\d+): Floor 3 restored to ZH", ln)
        if m3:
            tick_fl3 = int(m3.group(1)) + 45

    def t2f(tick, fallback_ratio):
        if tick is not None:
            return min(len(pngs) - 1, max(0, int(tick / 2)))
        return min(len(pngs) - 1, int(len(pngs) * fallback_ratio))

    picks = [
        ("01_title_zh_seed.png", 4),
        ("02_floor1_combat_zh.png", 60),
        ("03_blessing_draft_3pick1.png", t2f(tick_draft, 0.30)),
        ("04_floor2_en_gamepad.png", t2f(tick_fl2, 0.50)),
        ("05_floor3_boss_warden.png", t2f(tick_fl3, 0.72)),
        ("06_victory_rank_zh.png", len(pngs) - 1),
    ]
    key_dir = os.path.join(shot_dir, "keyframes")
    os.makedirs(key_dir, exist_ok=True)
    for name, idx in picks:
        src = pngs[min(idx, len(pngs) - 1)]
        shutil.copy2(src, os.path.join(key_dir, name))
        print(f"[KEYFRAME] {os.path.join(key_dir, name)} (from {os.path.basename(src)})")

    if "VICTORY STATE VERIFIED" in out:
        print("[PASS] Automated bot completed full loop -> VICTORY STATE VERIFIED!")
    else:
        print("[WARN] Bot did not reach VICTORY within frame budget; inspect keyframes & logs.")
    return ok


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=["static", "unit", "capture", "all"], default="all")
    parser.add_argument("--tag", default="greybox")
    parser.add_argument("--frames", type=int, default=480)
    args = parser.parse_args()

    if args.mode in ("static", "all"):
        if not step_import():
            sys.exit(1)
        if not step_static_check():
            sys.exit(1)
    if args.mode in ("unit", "all"):
        if not step_unit_tests():
            sys.exit(1)
    if args.mode in ("capture", "all"):
        if not step_capture(args.tag, args.frames):
            sys.exit(1)
    print("\n=== QA SUITE COMPLETED SUCCESSFULLY ===")


if __name__ == "__main__":
    main()
