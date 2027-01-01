"""Read the in-game chapter order. Board IDs remain stable in saved games."""
import json
import re
from pathlib import Path


def in_play_order(book):
    source = Path(__file__).resolve().parents[1] / "game/scripts/core/game_data.gd"
    match = re.search(r"^const CHAPTERS := (\[.*\])$", source.read_text(), re.M)
    order = json.loads(match[1])
    if len(book["islands"]) > len(order):
        order.extend(range(len(order), len(book["islands"])))
    assert sorted(order) == list(range(len(book["islands"])))
    chapters = [book["islands"][i] for i in order]
    levels = [level for i in order for level in book["levels"] if level["island"] == i]
    assert len(levels) == len(book["levels"]) == 9 * len(chapters)
    return chapters, levels


def with_voyage(book):
    """Assign unique IDs in a reporting copy only. Saves use the original IDs."""
    data = Path(__file__).resolve().parents[1] / "game/data"
    voyage = json.loads((data / "voyage.json").read_text())
    offshore = json.loads((data / "moonrise.json").read_text())
    islands, levels = list(book["islands"]), list(book["levels"])
    for name, motif in zip(voyage["islands"]["zh"], ("冰道与院门", "穿环与回声", "搭桥与爆破")):
        islands.append(dict(id=len(islands), name_zh=name, motif_zh=motif))
    for idx, title in zip(voyage["ids"], voyage["titles"]["zh"]):
        levels.append(dict(offshore[str(idx)], id=len(levels), island=len(levels) // 9, name_zh=title))
    assert len(levels) == len(islands) * 9 == 108
    return dict(book, islands=islands, levels=levels)


def progression_table():
    """Report the same three metrics as test_campaign.gd, in chart order."""
    data = Path(__file__).resolve().parents[1] / "game/data"
    chapters, levels = in_play_order(with_voyage(json.loads((data / "levels.json").read_text())))

    def spread(values):
        return f"{sum(values) / 9:.1f} ({min(values)}–{max(values)})"

    def groups(values, totals=False):
        sums = [sum(values[i:i+3]) for i in (0, 3, 6)]
        return " / ".join(str(v) if totals else f"{v / 3:.1f}" for v in sums)

    yield "| 岛屿 | 关号 | 棋盘面积 | 可走格 | 最短步数 | 三组步数和 | 三组面积均值 | 三组可走格均值 |"
    yield "| --- | --- | --- | --- | --- | --- | --- | --- |"
    for n, chapter in enumerate(chapters):
        start = n * 9
        boards = levels[start:start+9]
        area = [len(b["map"]) * len(b["map"][0]) for b in boards]
        cells = [len("".join(b["map"] + b.get("inside", [])).replace("#", "")) for b in boards]
        steps = [len(b["solution"]) for b in boards]
        row = [chapter["name_zh"], f"{start+1:02d}–{start+9:02d}", spread(area), spread(cells), spread(steps),
               groups(steps, totals=True), groups(area), groups(cells)]
        yield "| " + " | ".join(row) + " |"


if __name__ == "__main__":
    print(*progression_table(), sep="\n")
