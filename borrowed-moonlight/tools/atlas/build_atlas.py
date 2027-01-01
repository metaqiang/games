"""Build the offline level atlas in a clean copy of the Godot puzzle module."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GAME = ROOT / "game"
sys.path.insert(0, str(HERE.parent))
from campaign_order import in_play_order, with_voyage


def godot(project, *args):
    env = dict(os.environ, HOME=str(project), XDG_DATA_HOME=str(project), XDG_CONFIG_HOME=str(project))
    output = subprocess.run(["godot", "--path", str(project), "--headless", "--audio-driver", "Dummy",
                             "--log-file", str(project / ("run" + args[-1] + ".log")), *args],
                            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
    print(output.stdout.strip(), flush=True)
    # As in studio/native_check.py: the sandbox has no access to macOS
    # trust stores. Keep the log visible; the solver makes no network calls.
    checked = output.stdout.replace('ERROR: Condition "ret != noErr" is true. Returning: ""\n   at: get_system_ca_certificates (platform/macos/os_macos.mm:1015)', "")
    if output.returncode or any(msg in checked for msg in ("SCRIPT ERROR", "ERROR:")):
        raise RuntimeError("Godot rejected the atlas script")


def build(cache, jobs):
    with tempfile.TemporaryDirectory(prefix="moon-atlas-") as temp:
        project = Path(temp)
        (project / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Atlas QA"\n')
        engine = Path("scripts/core/puzzle_engine.gd")
        (project / engine).parent.mkdir(parents=True)
        shutil.copyfile(GAME / engine, project / engine)
        book = with_voyage(json.loads((GAME / "data/levels.json").read_text()))
        (project / "data").mkdir()
        (project / "data/levels.json").write_text(json.dumps(book, ensure_ascii=False))
        for script in HERE.glob("*.gd"):
            shutil.copyfile(script, project / script.name)
            godot(project, "--check-only", "--script", script.name)
        prefix = (project / engine).read_bytes() + (project / "shortest.gd").read_bytes()
        signatures = [hashlib.sha256(prefix + json.dumps(level, sort_keys=True).encode()).hexdigest()
                      for level in book["levels"]]
        cache.mkdir(exist_ok=True, parents=True)
        todo = [str(i) for i, key in enumerate(signatures, 1) if not (cache / (key + ".json")).is_file()]
        def solve(indices):
            if indices:
                godot(project, "--script", "shortest.gd", "--", *indices)
                for number in indices:
                    target = cache / (signatures[int(number) - 1] + ".json")
                    shutil.copyfile(project / ("proof_" + number + ".json"), target)
        with ThreadPoolExecutor(max_workers=jobs) as pool:
            list(pool.map(solve, [todo[j:j+4] for j in range(0, len(todo), 4)]))
        solved = [json.loads((cache / (key + ".json")).read_text()) for key in signatures]
        print("Expanded", sum(r["expanded"] for r in solved), "positions across", len(solved), "levels")
        (project / "results.json").write_text(json.dumps(solved))
        for i, (level, result) in enumerate(zip(book["levels"], solved), 1):
            if level["solution"] != result["route"]:
                print(i, "old", level["solution"], "optimal", result["route"])

        godot(project, "--script", "lesson_proof.gd")
        lessons = json.loads((project / "lessons.json").read_text())
        godot(project, "--script", "frames.gd")
        records = json.loads((project / "frames.json").read_text())
        for idx, check in lessons.items():
            records[int(idx)]["proof"] = check
        profiles = json.loads((project / "profiles.json").read_text())
        assert len(profiles) == 40
        render(book, solved, records, profiles)


NAMES = {"player":"白猫", "blue":"水晶", "red":"火块", "gold":"金院", "bomb":"炸弹"}


def annotate(record):
    """Describe effects actually used on the chosen path, not scenery alone."""
    tags = {}
    outer = record["boards"][0]
    for tick, frame in enumerate(record["states"]):
        world = frame["rooms"][0]
        if tick == 0:
            continue
        events = []
        prev = record["states"][tick-1]
        action = frame["type"]
        if action in ("enter", "leave"):
            tags["进出金院"] = True
            events.append("进入金院" if action == "enter" else "离开金院")
        if action == "drive":
            tags["院内推墙"] = True
            events.append("从院内推墙")
        if action == "orbit":
            events.append("顺时针转 90°" if record["keys"][tick-1] == "E" else "逆时针转 90°")
        moves = frame.pop("moves", [])
        if moves and action != "drive":
            if len(moves) > 1:
                tags["成排推动"] = True
            cargo = list(dict.fromkeys(NAMES[m["kind"]] for m in moves))
            events.append("推" + ("一排" if len(moves) > 1 and len(cargo) == 1 else "") + "和".join(cargo))
            if "金院" in cargo:
                tags["外推金院"] = True
        for move in moves:
            if move["tl"] != move["l"]:
                tags["跨门运送"] = True
                events.append(NAMES[move["kind"]] + ("进院" if move["tl"] else "出院"))
            if move.get("glide"):
                tags["冰面滑行"] = True
                events.append("沿冰滑行")
            if move["tl"] == 0 and move["to"] in outer["moon"] and frame["view"] % 2:
                tags["月冰"] = True
                events.append("在暗月冰停下")
        if frame.get("drop"):
            tags["降层"] = True
            events.append("落到低处")
        if frame.get("ride"):
            tags["金边影桥"] = True
            events.append("乘桥换岸")
        elif world["p"] in outer["gaps"] and prev["rooms"][0]["p"] != world["p"]:
            tags["金边影桥" if record["trait"] == "ferry" else "普通影桥"] = True
            events.append("踏上影桥")
        if frame.get("warp"):
            tags["紫环传送"] = True
            events.append(NAMES[frame["warp"]] + "穿环")
        if frame.get("echo_warp"):
            tags["紫环传送"] = True
            events.append("水滴穿环")
        blast = frame.get("blast")
        if blast:
            tags["爆破"] = True
            frame["rooms"][blast["layer"]].setdefault("cleared", []).extend(blast["fires"])
            events.append("引爆" + (f" · {len(blast['lowered'])} 格降层" if blast["lowered"] else ""))
        waves = frame.pop("waves", [])
        for w in waves:
            if w["to"] < 0:
                continue
            frame["rooms"][w["layer"]].setdefault("cleared", []).append(w["to"])
            if w.get("echo"):
                tags["回声水滴"] = True
                events.append("水滴碰火")
            elif w.get("mirror"):
                tags["菱镜"] = True
                events.append("镜像灭火")
            elif w.get("special") == "memory":
                tags["残影"] = True
                if w["from"] != w["to"]:
                    tags["影子相逢"] = True
                    events.append("火影落到水影印记上")
                else:
                    events.append("残影接火")
            elif w.get("special") == "window":
                tags["院心接光"] = True
                events.append("院心接光")
            elif w.get("via"):
                tags["影子穿环"] = True
                events.append("投影穿环")
            elif w.get("shadow"):
                tags["投影灭火"] = True
                events.append("光落在顶面" if w.get("top_hit") else "投影灭火")
            elif w.get("stack"):
                tags["落块相撞"] = True
                events.append("落块相撞")
            elif w["from"] == frame["rooms"][w["layer"]]["b"] and w["from"] >= 0:
                tags["同层接触"] = True
            elif w["from"] >= 0 or len(frame["rooms"]) > 1:
                tags["连锁灭火"] = True
        count = prev["remaining"] - frame["remaining"]
        if count != sum(len(m.get("cleared", [])) for m in frame["rooms"]):
            raise ValueError("Quench markers do not cover all consumed flames")
        if count:
            events.append(f"熄灭 {count} 块火")
        frame["event"] = " · ".join(dict.fromkeys(events)) or "白猫移动"
    if outer["moon"]:
        tags["月冰"] = True

    record["tags"] = list(tags)


def verify_projections(record):
    """Reject phantom receivers, including pre-quench states invisible on the next tick."""
    board = record["boards"][0]
    for state in record["states"]:
        for snapshot in [state] + ([state["contact"]] if "contact" in state else []):
            room = snapshot["rooms"][0]
            heights = room.get("z", board["z"])
            sources = [ray["i"] for ray in snapshot["rays"] + snapshot["blocked"]]
            sources += [win["src"] for win in snapshot["windows"]]
            assert len(sources) == len(set(sources)), "One source emitted multiple hits"
            assert all(heights[i] > 0 for i in sources), "Unexpected ground projection"
            for ray in snapshot["rays"]:
                target = ray["via"]["entrance"] if ray["via"] else ray["j"]
                assert heights[ray["i"]] - ray["span"] == heights[target] + int(ray.get("top_hit", False))
                assert ray["j"] not in board["holes"]
                assert ray["blue"] or ray["j"] not in board["gaps"]


def island_charts(chapters):
    """Keep the play order used by the game and read the actual walkable paths."""
    source = (GAME / "scripts/core/game_data.gd").read_text()
    trails = []
    for name in ("ISLAND_TRAILS", "OUTER_TRAILS"):
        block = re.search(rf"^const {name} := \[(.*?)^\]", source, re.M | re.S)
        if not block:
            raise ValueError(f"Missing {name} in game_data.gd")
        trails.extend(json.loads("[" + block[1].rstrip().removesuffix(",") + "]"))
    if len(trails) != len(chapters):
        raise ValueError("The atlas needs one trail per island")
    charts = []
    for chapter in chapters:
        rows = trails[chapter["id"]]
        if (len(rows) != 5 or not all(re.fullmatch(r"[.#1-9]{13}", row) for row in rows)
                or sorted(c for row in rows for c in row if c.isdigit()) != list("123456789")):
            raise ValueError(f"Invalid steps or lanterns for {chapter['name_zh']}")
        charts.append(dict(name=chapter["name_zh"], motif=chapter["motif_zh"], trail=rows))
    return charts


def render(book, solved, records, profiles):
    notes = [row.split("|") for row in (HERE / "notes.txt").read_text().splitlines()]
    assert len(notes) == len(records) == len(solved) == 108
    for i, (level, proof, record, note) in enumerate(zip(book["levels"], solved, records, notes), 1):
        assert i == int(note[0]) == level["id"] + 1
        assert len(proof["route"]) == len(level["solution"]), f"Nonoptimal demo for board {i}"
        assert proof["turns"] == record["keys"].count("Q") + record["keys"].count("E")
        assert len(record["keys"]) == len(record["states"]) - 1 and not record["states"][-1]["remaining"]
        record.update(id=i, name=level["name_zh"], island=level["island"], turns=proof["turns"],
                      expanded=proof["expanded"], purpose=note[1], idea=note[2])
        if proof["route"] != level["solution"]:
            record["demo"] = [len(level["solution"]), sum(level["solution"].count(k) for k in "QE")]
        verify_projections(record)
        annotate(record)
        assert record["tags"], f"Missing mechanism for level {i}"
    chapters, levels = in_play_order(book)
    islands = island_charts(chapters)
    records = [records[l["id"]] for l in levels]
    for idx, record in enumerate(records):
        assert chapters[idx // 9]["id"] == record["island"]
        record.update(id=idx + 1, island=idx // 9)
    assert all(len(record["boards"]) == 1 for record in records[:18])
    assert "普通影桥" in records[9]["tags"] and len(records[18]["boards"]) == 2
    data = json.dumps({"islands": islands, "levels": records, "profiles": profiles},
                      ensure_ascii=False, separators=(",", ":"))
    template = (HERE / "atlas.html").read_text()
    assert template.count("__DATA__") == 1
    html = template.replace("__DATA__", data.replace("<", r"\u003c"))
    destination = ROOT / "docs/level_atlas.html"
    destination.parent.mkdir(exist_ok=True)
    destination.write_text(html)
    print(f"Built {destination} ({len(html.encode())} bytes)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path)
    parser.add_argument("--jobs", type=int, default=3)
    opts = parser.parse_args()
    with tempfile.TemporaryDirectory() as scratch:
        build(opts.cache or Path(scratch), opts.jobs)
