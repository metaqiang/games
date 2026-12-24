#!/usr/bin/env python3
"""
Automated QA Suite for Shadow Flows (影子会流) Godot 4.8 PC Edition:
1. Headless full resource & scene compile check (zero SCRIPT ERROR / zero leaks)
2. Headless 80-level solution replay + 80-level routes.json optimal hint verification
3. Real macOS Metal --write-movie visual capture (1600x900) across 10 key states
4. Extracts 10 labeled keyframe PNGs and cleans up raw burst frames to save disk space.
"""
import glob
import os
import shutil
import subprocess
import sys

PROJECT = "/Users/metaqiang/code/games/when-shadows-flow/game"
GODOT = "/opt/homebrew/bin/godot"
SHOTS_DIR = os.path.join(PROJECT, "screenshots")
RAW_DIR = os.path.join(SHOTS_DIR, "raw_capture")

KEYFRAMES = {
    14: "01_sunwake_level1_hud.png",
    114: "02_victory_3star_modal.png",
    136: "03_moonlight_shadows_l3.png",
    192: "04_portals_eddybay_l17.png",
    220: "05_courtyard_pip_l33.png",
    248: "06_mirror_ghost_l41.png",
    278: "07_bomb_rocks_l65.png",
    308: "08_ice_aurora_gamepad_l73.png",
    338: "09_archipelago_atlas.png",
    368: "10_pc_settings_modal.png",
}


def filter_benign(output: str) -> list[str]:
    bad = []
    for line in output.splitlines():
        if "get_system_ca_certificates" in line or "sec_trust_store" in line:
            continue
        if "SCRIPT ERROR" in line or "ERROR:" in line or "WARNING:" in line and "ObjectDB" in line:
            bad.append(line)
    return bad


def run_step(name: str, cmd: list[str]) -> str:
    print(f"\n=== [{name}] ===")
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print(res.stdout)
    errs = filter_benign(res.stdout)
    if res.returncode != 0 or errs:
        print(f"FAILED [{name}] rc={res.returncode}, errors={errs}")
        sys.exit(1)
    return res.stdout


def main():
    os.makedirs(SHOTS_DIR, exist_ok=True)
    if os.path.exists(RAW_DIR):
        shutil.rmtree(RAW_DIR)
    os.makedirs(RAW_DIR, exist_ok=True)

    # 1. Compile & Scene instantiation check
    run_step("Compile & Scene Check", [
        GODOT, "--path", PROJECT, "--headless", "--script", "res://tests/test_compile_all.gd"
    ])

    # 2. 80-Level Solution & Hint Verification
    run_step("80-Level PuzzleEngine Check", [
        GODOT, "--path", PROJECT, "--headless", "--script", "res://tests/test_puzzle_engine.gd"
    ])

    # 3. Real Metal Visual Capture (1280x720 = exact 2x integer upscale of 640x360 3D pixel SubViewport!)
    movie_out = os.path.join(RAW_DIR, "frame.png")
    run_step("Real Metal Visual Capture", [
        GODOT, "--path", PROJECT,
        "--resolution", "1280x720",
        "--fixed-fps", "30",
        "--write-movie", movie_out,
        "res://tests/playtest_director.tscn"
    ])

    # 4. Extract keyframes and wipe raw frames
    extracted = []
    for frame_num, fname in sorted(KEYFRAMES.items()):
        candidates = [
            os.path.join(RAW_DIR, f"frame{frame_num:08d}.png"),
            os.path.join(RAW_DIR, f"frame{frame_num:04d}.png"),
        ]
        src = next((c for c in candidates if os.path.exists(c)), None)
        if src:
            dst = os.path.join(SHOTS_DIR, fname)
            shutil.copy2(src, dst)
            extracted.append(dst)
        else:
            print(f"WARN: Missing frame {frame_num}")

    shutil.rmtree(RAW_DIR, ignore_errors=True)
    print(f"\nEXTRACTED {len(extracted)} / {len(KEYFRAMES)} KEYFRAMES:")
    for p in extracted:
        print(f"  - {p}")


if __name__ == "__main__":
    main()
