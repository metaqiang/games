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

GAME = Path(__file__).resolve().parents[1] / "game"
KEYS = "URDLQE"
# Explore all valid inputs in screen space. Keep the cat's exact cell since
# walking counts as a move. An edge of -1 wins, -2 is an invalid input.
SEARCH = """extends SceneTree
const Rules = preload("res://puzzle_engine.gd")

func identity(board: Dictionary) -> String:
	return Rules.layout_key(board) + "/" + str(Rules.part_id(board)) + "/" + str(board.worlds[0].bridge)

func _initialize() -> void:
	var puzzles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://cases.json"))
	for item: Dictionary in puzzles:
		var board := Rules.initial(item.level)
		var queue: Array[Dictionary] = [board]
		var seen := {identity(board): 0}
		var rows := []
		while rows.size() < queue.size() and rows.size() < int(item.limit):
			board = queue[rows.size()]
			queue[rows.size()] = {}
			var row := [Rules.remaining(board)]
			for key in Rules.GAME_KEYS:
				var op := Rules.command_for(board, Rules.screen_to_world_key(board, key))
				if op.has("error"):
					row.append(-2)
				elif Rules.remaining(op.state) == 0:
					row.append(-1)
				else:
					var sig := identity(op.state)
					if not seen.has(sig):
						seen[sig] = queue.size()
						queue.append(op.state)
					row.append(seen[sig])
			rows.append(row)
		print("BOARD ", JSON.stringify(rows))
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


def review(rows):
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
        for key, target in zip(KEYS, rows[i][1:]):
            if target in dead:
                losses.append((paths[i] + key, rows[i][0], rows[target][0]))
    return dict(shortest=shortest, complete=not boundary, expanded=len(rows), dead=len(dead),
                trap=next(iter(losses), None), misleading=next((x for x in losses if x[1] > x[2]), None))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("numbers", type=int, nargs="*", help="one-based chart numbers, 1 to 81")
    args = parser.parse_args()
    levels = json.loads((GAME / "data/levels.json").read_text(encoding="utf-8"))["levels"]
    chart = [level for port in (0, 2, 1, 3, 4, 5, 6, 7, 8) for level in levels if level["island"] == port]
    cases = []
    for n in args.numbers or range(1, len(chart) + 1):
        if not 1 <= n <= len(chart):
            parser.error(f"Unknown puzzle {n}")
        cap = 95000 if n in (44, 45) else 83000 if n in (80, 81) else 24000
        cases.append(dict(number=n, level=chart[n - 1], limit=cap))
    with tempfile.TemporaryDirectory(prefix="moon-review-") as tmp:
        folder = Path(tmp)
        (folder / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Moon review"\n')
        shutil.copyfile(GAME / "scripts/core/puzzle_engine.gd", folder / "puzzle_engine.gd")
        (folder / "review.gd").write_text(SEARCH)
        (folder / "cases.json").write_text(json.dumps(cases, ensure_ascii=False), encoding="utf-8")
        cmd = [os.environ.get("GODOT", "godot"), "--headless", "--path", tmp, "--script", "review.gd"]
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=tmp, XDG_CACHE_HOME=tmp, XDG_CONFIG_HOME=tmp)
        with subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, env=env, cwd=tmp) as process:
            count = 0
            for line in process.stdout:
                if not line.startswith("BOARD "):
                    continue
                case = cases[count]
                result = review(json.loads(line[6:]))
                n, level = case["number"], case["level"]
                print(json.dumps(dict(n=n, name=level["name_zh"], **result), ensure_ascii=False), flush=True)
                count += 1
            if process.wait() or count != len(cases):
                raise SystemExit("Incomplete Godot search")


if __name__ == "__main__":
    main()
