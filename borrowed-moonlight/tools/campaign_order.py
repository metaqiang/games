"""Read the in-game chapter order. Board IDs remain stable in saved games."""
import json
import re
from pathlib import Path


def in_play_order(book):
    source = Path(__file__).resolve().parents[1] / "game/scripts/core/game_data.gd"
    match = re.search(r"^const CHAPTERS := (\[.*\])$", source.read_text(), re.M)
    order = json.loads(match[1])
    assert sorted(order) == list(range(len(book["islands"])))
    chapters = [book["islands"][i] for i in order]
    levels = [level for i in order for level in book["levels"] if level["island"] == i]
    assert len(levels) == len(book["levels"]) == 9 * len(chapters)
    return chapters, levels
