---
name: game-balance-designer
description: >-
  Data-driven numerical game balance design, formula modeling, headless Monte Carlo simulation,
  curve visualization, and CI/CD balance regression testing (inspired by Headless Game Balance,
  Mechflow, and Game Balance Check). Use whenever tuning combat, progression, roguelike upgrades,
  loot tables, boss HP, or validating balance after adding content.
---

# Game Balance Designer & Headless CI/CD Skill

## Core Principles
1. **Single Source of Truth**: Keep ALL combat, growth, difficulty, loot, blessing, and scoring parameters in `game/data/balance_config.json`. Never hardcode magic balance numbers inside GDScript or simulation code.
2. **Reverse-Engineer from Player Experience**: Define target TTK (Time-To-Kill), clear times, survivability, and skill-expression multipliers first, then derive scaling curves (linear, power-law, diminishing returns, discrete stage overrides).
3. **Headless Monte Carlo Verification (CI/CD)**:
   - Run `python3 tools/balance/simulate_balance.py` after EVERY change to enemies, weapons, blessings, floor scaling, or drop tables.
   - Always seed simulations deterministically (`--seed 2026`) so regressions are reproducible.
   - Assert invariants: Novice clear rate in `[30%, 75%]`, Skilled clear rate in `[70%, 98%]`, Master clear rate `>= 90%`, Boss TTK in `[8s, 30s]`, no Roguelike Blessing deviating more than `±22%` win-rate lift from the mean (no trap cards, no auto-win cards), and Healing-to-Damage sustainability ratio in `[0.45, 1.35]` (prevents infinite sustain or unfair attrition).
4. **Visual Curve Inspection**: Inspect `tools/balance/balance_curves.png` via `read_file` to catch progression cliffs, attribute inflation, or dead upgrades visually.
