#!/usr/bin/env python3
"""
Automated QA Suite for A Drop of Shadow (一滴月影) Godot 4.8 PC Edition:
1. Headless full resource & scene compile check (zero SCRIPT ERROR / zero leaks)
2. Headless 50-level solution replay + 50-level routes.json optimal hint verification
3. Real macOS Metal --write-movie visual capture (1280x720) across 18 key states
4. Extracts 18 labeled keyframe PNGs and cleans up raw burst frames to save disk space.
"""
import glob
import os
import shutil
import subprocess
import sys
from pathlib import Path

PROJECT = str(Path(__file__).resolve().parents[1] / "game")
GODOT = "/opt/homebrew/bin/godot"
SHOTS_DIR = os.path.join(PROJECT, "screenshots")
RAW_DIR = os.path.join(SHOTS_DIR, "raw_capture")

KEYFRAMES = {
    14: "01_sunwake_level1_hud.png",
    111: "02_clear.png",
    135: "03_kitten_on_trail.png",
    152: "04_destination_l2.png",
    183: "05_title_l2.png",
    214: "06_new_board_l2.png",
    236: "07_moonlight_shadows_l3.png",
    292: "08_portals_eddybay_l11.png",
    320: "09_courtyard_pip_l21.png",
    348: "10_mirror_ghost_l26.png",
    378: "11_bomb_terrain_l41.png",
    408: "12_ice_aurora_gamepad_l46.png",
    438: "13_archipelago_atlas.png",
    468: "14_pc_settings_modal.png",
    490: "15_threshold_l16.png",
    503: "16_stepping_in_l16.png",
    516: "17_inner_court_l16.png",
    527: "18_stepping_out_l16.png",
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

    # 2. 50-Level Solution & Hint Verification
    run_step("50-Level PuzzleEngine Check", [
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
