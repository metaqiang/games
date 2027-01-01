"""Recheck shortest paths and irreversible moves with the shipped Godot rules.

Pass chart numbers (for example 4 17 18 51), or omit them for the campaign.
A partial graph certifies a loss only if the player cannot reach its frontier.
This is an offline review. It never reads or writes a player's save.
"""
import argparse
from collections import deque
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from campaign_order import in_play_order

GAME = Path(__file__).resolve().parents[1] / "game"
KEYS = "URDLQE"
SEARCH_LIMITS = {17: 32000, 44: 95000, 45: 95000, 80: 83000, 81: 83000}
# The wider outer boards need enough search to witness a win before
# certifying an irreversible move. L83 alone has 22,920 reachable states.
OUTER_SEARCH_LIMIT = 80000
# Explore all valid inputs in screen space. Keep the cat's exact cell since
# walking counts as a move. An edge of -1 wins, -2 is an invalid input.
SEARCH = """extends SceneTree
const Rules = preload("res://puzzle_engine.gd")
const Store = preload("res://save_store.gd")

func _initialize() -> void:
	var puzzles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://cases.json"))
	for item: Dictionary in puzzles:
		var board := Rules.initial(item.level)
		var queue: Array[Dictionary] = [board]
		var seen := {Rules.position_key(board): 0}
		var labels := []
		var rows := []
		while rows.size() < queue.size() and rows.size() < int(item.limit):
			board = queue[rows.size()]
			queue[rows.size()] = {}
			var row := [Rules.remaining(board)]
			if item.rescues:
				# Store commands in board space, including reversed Q and E.
				var inputs := ""
				for key in Rules.GAME_KEYS:
					inputs += Rules.screen_to_world_key(board, key)
				labels.append([Rules.position_key(board), inputs])
			for key in Rules.GAME_KEYS:
				var op := Rules.command_for(board, Rules.screen_to_world_key(board, key))
				if op.has("error"):
					row.append(-2)
				elif Rules.remaining(op.state) == 0:
					row.append(-1)
				else:
					var sig := Rules.position_key(op.state)
					if not seen.has(sig):
						seen[sig] = queue.size()
						queue.append(op.state)
					row.append(seen[sig])
			rows.append(row)
		print("BOARD ", JSON.stringify([rows, Store.signature(item.level), labels], "", false))
	quit()
"""


def predecessors(edges, seeds):
    reached = set(seeds)
    queue = deque(reached)
    while queue:
        for before in edges[queue.popleft()]:
            if before not in reached:
                reached.add(before)
                queue.append(before)
    return reached


def review(rows, labels=None, rescues=None):
    paths = {0: ""}
    reverse = [[] for _ in rows]
    wins, boundary = set(), set()
    shortest = None
    for i, row in enumerate(rows):
        for key, target in zip(KEYS, row[1:]):
            if target == -1:
                wins.add(i)
                if shortest is None:
                    shortest = paths[i] + key
            elif target >= len(rows):
                boundary.add(i)
            elif target >= 0:
                reverse[target].append(i)
                paths.setdefault(target, paths[i] + key)
    live = predecessors(reverse, wins)
    dead = set(range(len(rows))) - live - predecessors(reverse, boundary)
    losses = []
    for i in sorted(live):
        # Only store crossings from a state with a witnessed win to a closed
        # losing component. Unexplored branches never count as evidence.
        if labels:
            name, inputs = labels[i]
            blocked = "".join(key for key, target in zip(inputs, rows[i][1:]) if target in dead)
            if blocked:
                rescues[name] = blocked
        for key, target in zip(KEYS, rows[i][1:]):
            if target in dead:
                losses.append((paths[i] + key, rows[i][0], rows[target][0]))
    return dict(shortest=shortest, complete=not boundary, expanded=len(rows), dead=len(dead),
                trap=next(iter(losses), None), misleading=next((x for x in losses if x[1] > x[2]), None))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("numbers", type=int, nargs="*", help="one-based chart numbers, 1 to 108")
    parser.add_argument("--write-rescues", action="store_true",
                        help="Update optional rewind entries in data/rescues.json for the selected puzzles")
    args = parser.parse_args()
    output = GAME / "data/rescues.json"
    book = json.loads(output.read_text()) if args.write_rescues and output.exists() else {}
    sides = json.loads((GAME / "data/moonrise.json").read_text())
    _, main_levels = in_play_order(json.loads((GAME / "data/levels.json").read_text()))
    voyage = json.loads((GAME / "data/voyage.json").read_text())
    chart = list(main_levels)
    for offset, stable_id in enumerate(voyage["ids"]):
        level = dict(sides[str(stable_id)], name_zh=voyage["titles"]["zh"][offset])
        chart.append(level)
    cases = []
    for n in args.numbers or range(1, len(chart) + 1):
        if not 1 <= n <= len(chart):
            parser.error(f"Unknown puzzle {n}")
        level = chart[n - 1]
        cap = OUTER_SEARCH_LIMIT if n > len(main_levels) else SEARCH_LIMITS.get(n, 24000)
        cases.append(dict(number=n, level=level, limit=cap, rescues=args.write_rescues))
    with tempfile.TemporaryDirectory(prefix="moon-review-") as tmp:
        folder = Path(tmp)
        (folder / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Moon review"\n')
        shutil.copyfile(GAME / "scripts/core/puzzle_engine.gd", folder / "puzzle_engine.gd")
        shutil.copyfile(GAME / "scripts/core/save_store.gd", folder / "save_store.gd")
        (folder / "review.gd").write_text(SEARCH)
        (folder / "cases.json").write_text(json.dumps(cases, ensure_ascii=False), encoding="utf-8")
        cmd = [os.environ.get("GODOT", "godot"), "--headless", "--path", tmp, "--script", "review.gd"]
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=tmp, XDG_CACHE_HOME=tmp, XDG_CONFIG_HOME=tmp)
        subprocess.run(cmd[:4] + ["--import"], cwd=tmp, env=env, stdout=subprocess.DEVNULL, check=True)
        with subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, env=env, cwd=tmp) as process:
            count = 0
            for line in process.stdout:
                if not line.startswith("BOARD "):
                    continue
                case = cases[count]
                rows, signature, labels = json.loads(line[6:])
                rescues = {}
                result = review(rows, labels, rescues)
                if args.write_rescues:
                    key = ("+" if case["number"] > len(main_levels) else "") + str(case["level"]["id"])
                    book[key] = {"layout": signature, "moves": rescues}
                    result["crossings"] = len(rescues)
                n, level = case["number"], case["level"]
                print(json.dumps(dict(n=n, name=level["name_zh"], **result), ensure_ascii=False), flush=True)
                count += 1
            if process.wait() or count != len(cases):
                raise SystemExit("Incomplete Godot search")
    if args.write_rescues:
        output.write_text(json.dumps(book, sort_keys=True, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
