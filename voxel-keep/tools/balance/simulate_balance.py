#!/usr/bin/env python3
"""Headless Monte Carlo Roguelike Balance Simulator & CI/CD Regression Gate.

Reads the EXACT same game/data/balance_config.json used by Godot 4.8,
runs deterministic seeded simulations across 3 player skill archetypes and all 8
Roguelike Blessings, verifies progression/economy/synergy balance invariants,
and renders tools/balance/balance_curves.png.
"""

import json
import math
import os
import random
import statistics
import sys
from PIL import Image, ImageDraw

WS = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CFG_PATH = os.path.join(WS, "game", "data", "balance_config.json")
OUT_JSON = os.path.join(WS, "tools", "balance", "balance_report.json")
OUT_PNG = os.path.join(WS, "tools", "balance", "balance_curves.png")


def load_cfg():
    with open(CFG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def compute_player_metrics(cfg, active_blessings):
    p = cfg["player"]
    b_map = {b["id"]: b for b in cfg["blessings"]}
    st = {
        "max_hp": p["base_max_hp"],
        "sword_dmg": p["base_sword_damage"],
        "atk_cd": p["base_attack_cooldown"],
        "spin_bonus": 0,
        "crit_chance": p["base_crit_chance"],
        "crit_mult": p["crit_multiplier"],
        "dash_cd": p["base_dash_cooldown"],
        "dash_shock_dmg": 0,
        "parry_dmg": cfg["combat_and_scoring"]["parry_base_damage"],
        "parry_heal": 0,
        "vamp_kills": 0,
        "extra_jumps": 0,
        "move_mult": 1.0,
        "invuln_mult": 1.0,
        "combo_decay_mult": 1.0,
    }
    for bid in active_blessings:
        b = b_map[bid]
        st["sword_dmg"] += b.get("sword_damage_add", 0)
        st["atk_cd"] *= b.get("attack_cooldown_mult", 1.0)
        st["spin_bonus"] += b.get("spin_bonus_dmg", 0)
        st["dash_cd"] *= b.get("dash_cooldown_mult", 1.0)
        st["dash_shock_dmg"] += b.get("dash_shockwave_dmg", 0)
        st["parry_dmg"] = int(round(st["parry_dmg"] * b.get("parry_dmg_mult", 1.0)))
        st["parry_heal"] += b.get("parry_heal_hp", 0)
        st["max_hp"] += b.get("max_hp_add", 0)
        if b.get("heal_every_kills", 0) > 0:
            st["vamp_kills"] = b["heal_every_kills"]
        st["extra_jumps"] += b.get("extra_jumps", 0)
        st["move_mult"] *= b.get("move_speed_mult", 1.0)
        st["crit_chance"] = min(0.85, st["crit_chance"] + b.get("crit_chance_add", 0.0))
        st["invuln_mult"] *= b.get("hurt_invuln_mult", 1.0)
        st["combo_decay_mult"] *= b.get("combo_decay_mult", 1.0)

    # Expected damage per 3-hit cycle + occasional dash shockwave
    m0, m1, m2 = p["combo_multipliers"]
    h1 = st["sword_dmg"] * m0
    h2 = st["sword_dmg"] * m1
    h3 = math.ceil(st["sword_dmg"] * m2) + st["spin_bonus"]
    avg_hit = (h1 + h2 + h3) / 3.0
    crit_ev = 1.0 + st["crit_chance"] * (st["crit_mult"] - 1.0)
    # Effective combat uptime ~0.48 (positioning/dodging between swings)
    dps = (avg_hit * crit_ev / st["atk_cd"]) * 0.45 + (st["dash_shock_dmg"] / max(0.3, st["dash_cd"])) * 0.35
    st["effective_dps"] = dps
    return st


def simulate_run(cfg, rng, skill_profile, forced_first_blessing=None):
    """Simulate a full 3-floor Roguelike run using balance_config.json."""
    route = {}
    b_map = {b["id"]: b for b in cfg["blessings"]}
    active = []
    hp = cfg["player"]["base_max_hp"]
    max_hp = hp
    kills = 0
    total_dmg_taken = 0
    total_healed = 0
    score = 0
    elapsed = 0.0
    boss_ttk = 0.0

    for fl in cfg["floors"]:
        before = score
        st = compute_player_metrics(cfg, active)
        max_hp = st["max_hp"]
        dodge_skill = skill_profile["dodge"] + (0.07 if st["extra_jumps"] > 0 else 0.0) + (st["move_mult"] - 1.0) * 0.25
        dodge_skill = min(0.94, dodge_skill)
        parry_skill = skill_profile["parry"]
        mitigation = 1.0 / st["invuln_mult"]

        # 1. Simulate floor enemies (Slimes + Arcane Mages)
        floor_enemies = fl["slime_count"] + fl["mage_count"]
        for _ in range(fl["slime_count"]):
            ttk = max(0.65, fl["slime_hp"] / max(0.5, st["effective_dps"]))
            elapsed += ttk + 1.8
            hit_prob = max(0.04, (0.48 + 0.08 * fl["floor"]) * (1.0 - dodge_skill) * mitigation)
            if rng.random() < hit_prob:
                dmg = fl["enemy_damage"]
                hp -= dmg
                total_dmg_taken += dmg
            kills += 1
            score += int(cfg["combat_and_scoring"]["score_slime"] * skill_profile["avg_combo"])
            if st["vamp_kills"] > 0 and kills % st["vamp_kills"] == 0 and hp > 0 and hp < max_hp:
                hp += 1
                total_healed += 1
            if hp <= 0:
                return {"won": False, "floor": fl["floor"], "score": score, "time": elapsed, "dmg": total_dmg_taken, "heal": total_healed, "boss_ttk": 0.0, "blessings": active}

        for _ in range(fl["mage_count"]):
            parried = rng.random() < parry_skill
            if parried:
                rem_hp = max(0, fl["mage_hp"] - st["parry_dmg"])
                ttk = 0.9 + (rem_hp / max(0.5, st["effective_dps"]))
                score += cfg["combat_and_scoring"]["parry_score_bonus"]
                if st["parry_heal"] > 0 and hp < max_hp:
                    healed = min(max_hp - hp, st["parry_heal"])
                    hp += healed
                    total_healed += healed
            else:
                ttk = max(0.85, fl["mage_hp"] / max(0.5, st["effective_dps"])) + 1.0
                hit_prob = max(0.05, (0.58 + 0.09 * fl["floor"]) * (1.0 - dodge_skill) * mitigation)
                if rng.random() < hit_prob:
                    dmg = fl["enemy_damage"]
                    hp -= dmg
                    total_dmg_taken += dmg
            elapsed += ttk + 1.6
            kills += 1
            score += int(cfg["combat_and_scoring"]["score_mage"] * skill_profile["avg_combo"])
            if st["vamp_kills"] > 0 and kills % st["vamp_kills"] == 0 and hp > 0 and hp < max_hp:
                hp += 1
                total_healed += 1
            if hp <= 0:
                return {"won": False, "floor": fl["floor"], "score": score, "time": elapsed, "dmg": total_dmg_taken, "heal": total_healed, "boss_ttk": 0.0, "blessings": active}

        # 2. Spike traps & platforming traversal risk
        # Assume one route per floor. An echo retraces the path concurrently
        # with the knight except while drawing the Warden through the seal.
        weave = cfg["time_weave"]
        marks = weave["sealed_relics"][fl["floor"] - 1]
        elapsed += (12.0 + 1.8 * (marks - 1)) / st["move_mult"] + weave["rewind_time"]
        healed = min(max_hp - hp, route.get("rewind_heal", 0))
        total_healed += healed
        hp += healed
        traps = fl["spike_count"] + route.get("extra_traps", 0)
        if route.get("disable_traps"):
            traps *= 0.35  # Only before the first rewind.
        if rng.random() < max(0.02, traps * 0.09 * (1.0 - dodge_skill)):
            hp -= 1
            total_dmg_taken += 1
            if hp <= 0:
                return {"won": False, "floor": fl["floor"], "score": score, "time": elapsed, "dmg": total_dmg_taken, "heal": total_healed, "boss_ttk": 0.0, "blessings": active}

        # 3. Crates loot (coins or hearts)
        crate_cfg = cfg["crates"]
        smashed = int(round(fl["crate_count"] * skill_profile["explore"]))
        for _ in range(smashed):
            chance = crate_cfg["heart_drop_chance"] + (crate_cfg["heart_drop_low_hp_bonus"] if hp <= crate_cfg["low_hp_threshold"] else 0.0)
            if rng.random() < chance:
                if hp < max_hp:
                    hp += 1
                    total_healed += 1
            else:
                score += int(cfg["combat_and_scoring"]["score_crate_coin"] * skill_profile["avg_combo"])

        # 4. Floor 3 Boss: The Ember Warden
        if fl["has_boss"]:
            boss = cfg["boss_warden"]
            # One mandatory shield-breaking echo. Extra passes depend on play.
            b_hp = float(boss["hp"] - weave["boss_damage"] - route.get("echo_bonus", 0))
            b_time = 12.0 / weave["echo_speed"] + weave["rewind_time"]
            cycle = 0
            while b_hp > 0 and hp > 0:
                cycle += 1
                b_time += 3.3
                b_hp -= st["effective_dps"] * 1.15
                if rng.random() < parry_skill:
                    b_hp -= st["parry_dmg"]
                    score += cfg["combat_and_scoring"]["parry_score_bonus"]
                    if st["parry_heal"] > 0 and hp < max_hp:
                        healed = min(max_hp - hp, st["parry_heal"])
                        hp += healed
                        total_healed += healed
                boss_hit_prob = max(0.06, 0.68 * (1.0 - dodge_skill) * mitigation)
                if b_hp > 0 and rng.random() < boss_hit_prob:
                    dmg = boss.get("slam_damage", 2) if (cycle % 2 == 1) else boss["damage"]
                    hp -= dmg
                    total_dmg_taken += dmg
            boss_ttk = b_time
            elapsed += b_time
            if hp <= 0:
                return {"won": False, "floor": fl["floor"], "score": score, "time": elapsed, "dmg": total_dmg_taken, "heal": total_healed, "boss_ttk": boss_ttk, "blessings": active}
            score += cfg["combat_and_scoring"]["score_boss"]

        # 5. Relics & floor clear reward
        score += cfg["meta"]["relics_per_floor"] * cfg["combat_and_scoring"]["score_relic"]
        score += cfg["combat_and_scoring"]["score_floor_clear"]

        score = before + round((score - before) * route.get("score_mult", 1.0))

        # Between-floor heal + 3-pick-1 Roguelike Blessing Draft
        if fl["floor"] < cfg["meta"]["total_floors"]:
            heal_amt = min(max_hp - hp, cfg["player"]["floor_clear_heal"])
            hp += heal_amt
            total_healed += heal_amt
            offered = [rng.choice([bid for bid in group if bid not in active])
                       for group in cfg["draft_pools"]]
            pick = forced_first_blessing if forced_first_blessing and fl["floor"] == 1 else rng.choice(offered)
            route = rng.choice(list(cfg["routes"].values()))
            active.append(pick)
            b = b_map[pick]
            if b.get("max_hp_add", 0) > 0:
                max_hp += b["max_hp_add"]
            if b.get("instant_heal", 0) > 0:
                gain = min(max_hp - hp, b["instant_heal"])
                hp += gain
                total_healed += gain

    time_bonus = max(0, int((cfg["combat_and_scoring"]["score_time_par_seconds"] - elapsed) * cfg["combat_and_scoring"]["score_time_bonus_per_sec"]))
    score += cfg["combat_and_scoring"]["score_victory_base"] + time_bonus
    return {"won": True, "floor": 3, "score": score, "time": elapsed, "dmg": total_dmg_taken, "heal": total_healed, "boss_ttk": boss_ttk, "blessings": active}


def render_balance_chart(archetype_stats, blessing_rates, floor_dps):
    W, H = 960, 560
    img = Image.new("RGB", (W, H), (16, 20, 34))
    d = ImageDraw.Draw(img)

    # Title banner
    d.rectangle([0, 0, W, 44], fill=(26, 33, 56))
    d.text((18, 14), "VOXEL KEEP: EMBER RELIC  -  HEADLESS ROGUELIKE BALANCE CURVES (900 HERO RUNS + 1200 FIRST PICKS)", fill=(255, 212, 102))

    # Panel 1: Archetype Win Rates & Clear Times (Top Left)
    d.rectangle([20, 62, 465, 280], fill=(22, 28, 46), outline=(66, 82, 118), width=2)
    d.text((34, 72), "1. Win Rate by Player Skill Archetype", fill=(120, 232, 210))
    colors = [(235, 110, 120), (255, 198, 72), (82, 224, 178)]
    for i, (name, st) in enumerate(archetype_stats.items()):
        y = 112 + i * 50
        bar_w = int(260 * st["win_rate"])
        d.text((34, y), f"{name:10s}", fill=(220, 226, 240))
        d.rectangle([130, y, 390, y + 24], fill=(34, 42, 66))
        d.rectangle([130, y, 130 + bar_w, y + 24], fill=colors[i % 3])
        d.text((398, y + 4), f"{st['win_rate']*100:4.1f}%", fill=(255, 244, 210))

    # Panel 2: DPS vs Enemy HP Scaling across Floors (Top Right)
    d.rectangle([490, 62, 940, 280], fill=(22, 28, 46), outline=(66, 82, 118), width=2)
    d.text((504, 72), "2. Effective DPS by Floor", fill=(120, 232, 210))
    for i, item in enumerate(floor_dps):
        y = 112 + i * 50
        d.text((504, y), item["label"], fill=(220, 226, 240))
        w_dps = int(min(220, item["dps"] * 38))
        d.rectangle([650, y, 870, y + 22], fill=(34, 42, 66))
        d.rectangle([650, y, 650 + w_dps, y + 22], fill=(95, 185, 245))
        d.text((878, y + 3), f"{item['dps']:.2f}", fill=(255, 244, 210))

    # Panel 3: All 8 Roguelike Blessings Win-Rate Fairness (Bottom Full Width)
    d.rectangle([20, 300, 940, 540], fill=(22, 28, 46), outline=(66, 82, 118), width=2)
    d.text((34, 310), "3. Roguelike Blessing Balance Audit (Skilled Archetype Win-Rate per First Pick)", fill=(255, 212, 102))
    avg_b = statistics.mean(blessing_rates.values())
    avg_x = 180 + int(640 * avg_b)
    d.line([(avg_x, 336), (avg_x, 526)], fill=(255, 212, 102), width=2)
    for i, (bid, rate) in enumerate(blessing_rates.items()):
        y = 338 + i * 23
        d.text((34, y + 2), f"{bid:15s}", fill=(220, 226, 240))
        d.rectangle([180, y, 820, y + 16], fill=(34, 42, 66))
        bw = int(640 * rate)
        delta = abs(rate - avg_b)
        col = (82, 224, 178) if delta <= 0.14 else (240, 120, 90)
        d.rectangle([180, y, 180 + bw, y + 16], fill=col)
        d.text((830, y + 2), f"{rate*100:5.1f}% ({(rate-avg_b)*100:+4.1f}%)", fill=(235, 240, 250))

    os.makedirs(os.path.dirname(OUT_PNG), exist_ok=True)
    img.save(OUT_PNG)


def main():
    cfg = load_cfg()
    rng = random.Random(20261224)

    archetypes = {
        "Novice":  {"dodge": 0.36, "parry": 0.12, "explore": 0.55, "avg_combo": 1.4},
        "Skilled": {"dodge": 0.62, "parry": 0.38, "explore": 0.80, "avg_combo": 2.4},
        "Master":  {"dodge": 0.82, "parry": 0.68, "explore": 0.95, "avg_combo": 3.6},
    }

    archetype_stats = {}
    for name, prof in archetypes.items():
        runs = [simulate_run(cfg, rng, prof) for _ in range(300)]
        wins = [r for r in runs if r["won"]]
        boss_ttks = [r["boss_ttk"] for r in runs if r["boss_ttk"] > 0]
        dmg_sum = sum(r["dmg"] for r in runs)
        heal_sum = sum(r["heal"] for r in runs)
        rank_counts = dict.fromkeys("SABC", 0)
        for win in wins:
            rank = next((k for k in "SAB" if win["score"] >= cfg["ranks"][k + "_min_score"]), "C")
            rank_counts[rank] += 1
        archetype_stats[name] = {
            "rank_counts_win": rank_counts,
            "win_rate": len(wins) / len(runs),
            "avg_score_win": statistics.mean(r["score"] for r in wins) if wins else 0.0,
            "avg_time_win": statistics.mean(r["time"] for r in wins) if wins else 0.0,
            "avg_boss_ttk": statistics.mean(boss_ttks) if boss_ttks else 0.0,
            "sustain_ratio": heal_sum / max(1, dmg_sum),
        }

    # Evaluate every single one of the 8 Roguelike Blessings as Floor-1 pick for Skilled player
    blessing_rates = {}
    for b in cfg["blessings"]:
        bid = b["id"]
        runs = [simulate_run(cfg, rng, archetypes["Skilled"], forced_first_blessing=bid) for _ in range(150)]
        blessing_rates[bid] = sum(1 for r in runs if r["won"]) / len(runs)

    # Effective DPS progression benchmarks
    floor_dps = [
        {"label": "Floor 1 (Base)", "dps": compute_player_metrics(cfg, [])["effective_dps"]},
        {"label": "Floor 2 (+1 Bls)", "dps": statistics.mean(compute_player_metrics(cfg, [b["id"]])["effective_dps"] for b in cfg["blessings"])},
        {"label": "Floor 3 (+2 Bls)", "dps": statistics.mean(compute_player_metrics(cfg, [cfg["blessings"][i]["id"], cfg["blessings"][(i+2)%8]["id"]])["effective_dps"] for i in range(8))},
    ]

    render_balance_chart(archetype_stats, blessing_rates, floor_dps)

    report = {
        "archetypes": archetype_stats,
        "blessings_win_rate": blessing_rates,
        "dps_progression": floor_dps,
        "blessing_spread": max(blessing_rates.values()) - min(blessing_rates.values()),
    }
    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    print("=== HEADLESS ROGUELIKE BALANCE SIMULATION REPORT ===")
    for name, st in archetype_stats.items():
        print(f"  [{name:7s}] WinRate={st['win_rate']*100:5.1f}% | AvgScore={st['avg_score_win']:6.0f} | ClearTime={st['avg_time_win']:5.1f}s | BossTTK={st['avg_boss_ttk']:4.1f}s | Heal/Dmg={st['sustain_ratio']:.2f}")
    print(f"  [Blessing Spread] max-min = {report['blessing_spread']*100:.1f}%")
    for bid, rate in blessing_rates.items():
        print(f"    - {bid:14s}: {rate*100:5.1f}%")

    # CI/CD Balance Regression Gates
    failures = []
    if not all(sum(a["rank_counts_win"][tier] for a in archetype_stats.values()) for tier in "SABC"):
        failures.append("A rank does not occur in the reference runs")
    weave = cfg["time_weave"]
    if weave["gate_recharge"] <= weave["arrival_grace"]:
        failures.append("A short route could chain invulnerability")
    if max(weave["sealed_relics"]) > cfg["meta"]["relics_per_floor"]:
        failures.append("Unfinishable crystal requirement")
    nov = archetype_stats["Novice"]["win_rate"]
    skl = archetype_stats["Skilled"]["win_rate"]
    mst = archetype_stats["Master"]["win_rate"]
    bttk = archetype_stats["Skilled"]["avg_boss_ttk"]
    sust = archetype_stats["Skilled"]["sustain_ratio"]

    if not (0.30 <= nov <= 0.75):
        failures.append(f"Novice win rate {nov:.2f} outside [0.30, 0.75]")
    if not (0.70 <= skl <= 0.98):
        failures.append(f"Skilled win rate {skl:.2f} outside [0.70, 0.98]")
    if mst < 0.90:
        failures.append(f"Master win rate {mst:.2f} < 0.90")
    if not (8.0 <= bttk <= 30.0):
        failures.append(f"Skilled Boss TTK {bttk:.1f}s outside [8s, 30s]")
    if not (0.45 <= sust <= 1.35):
        failures.append(f"Skilled Heal/Dmg sustain ratio {sust:.2f} outside [0.45, 1.35]")
    if max(abs(rate - statistics.mean(blessing_rates.values())) for rate in blessing_rates.values()) > 0.22:
        failures.append("First-pick win rate differs from the mean by more than 22 points")
    if report["blessing_spread"] > 0.28:
        failures.append(f"Blessing balance spread {report['blessing_spread']:.2f} > 0.28 (imbalanced card detected!)")

    if failures:
        print("\n[BALANCE CI FAILED]")
        for fmsg in failures:
            print("  FAIL:", fmsg)
        sys.exit(1)
    print("\n[BALANCE CI PASSED] All Roguelike difficulty, TTK, sustain, and blessing fairness invariants verified!")


if __name__ == "__main__":
    main()
