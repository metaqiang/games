"""Offline blind playtest worksheet. One file per tester, no access to saves."""
import argparse
from collections import defaultdict
import csv
import json
from pathlib import Path
from statistics import median

from campaign_order import in_play_order

DATA = Path(__file__).resolve().parents[1] / "game/data"
HEAD = ["岛名", "关号", "关名", "用时秒", "已解开", "查看提示次数", "撤销次数", "卡在哪里或发现了什么"]


def puzzles():
    islands, levels = in_play_order(json.loads((DATA / "levels.json").read_text()))
    voyage = json.loads((DATA / "voyage.json").read_text())
    for i, level in enumerate(levels, 1):
        yield islands[(i - 1) // 9]["name_zh"], f"{i:02d}", level["name_zh"]
    for offset, title in enumerate(voyage["titles"]["zh"]):
        yield voyage["islands"]["zh"][offset // 9], str(len(levels) + 1 + offset), title


def report(paths, boards):
    samples, complete = defaultdict(list), []
    for path in paths:
        values, seen = [], set()
        with path.open(encoding="utf-8-sig", newline="") as f:
            rows = csv.DictReader(f)
            if rows.fieldnames != HEAD:
                raise ValueError(f"{path} 请使用当前版本的记录表")
            for row in rows:
                label = row[HEAD[1]].strip()
                key = f"{int(label):02d}"
                if key in seen or key not in boards or boards[key] != (row[HEAD[0]], row[HEAD[2]]):
                    raise ValueError(f"{path} 关号或关名有误 {label}")
                seen.add(key)
                if not row[HEAD[3]] and not row[HEAD[4]]:
                    continue
                seconds = int(row[HEAD[3]])
                if seconds <= 0 or row[HEAD[4]] not in ("0", "1"):
                    raise ValueError(f"{path} {key} 请填正整数秒，已解开填 0 或 1")
                if row[HEAD[4]] == "1":
                    samples[key].append(seconds)
                    values.append(seconds)
        print(f"{path.name}  解开 {len(values)}/{len(boards)}  已解题累计 {sum(values)/60:.1f} 分钟")
        if len(values) == len(boards):
            complete.append(sum(values) / 60)
    if complete:
        print(f"全解 {len(complete)} 人，解谜用时中位数 {median(complete):.1f} 分钟")
    else:
        print("没有全解样本，暂不推算整局用时。")
    for key, times in sorted(samples.items(), key=lambda x: -median(x[1]))[:10]:
        print(f"{key:3} {boards[key][1]}  中位数 {median(times):.0f} 秒，{len(times)} 人解开")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--template", type=Path, help="Write a new CSV, never overwrite player notes")
    parser.add_argument("paths", nargs="*", type=Path)
    args = parser.parse_args()
    boards = {n: (place, name) for place, n, name in puzzles()}
    if args.template:
        with args.template.open("x", encoding="utf-8-sig", newline="") as out:
            writer = csv.writer(out, lineterminator="\n")
            writer.writerow(HEAD)
            for n, (place, name) in boards.items():
                writer.writerow([place, n, name, "", "", "", "", ""])
    if args.paths:
        report(args.paths, boards)
    if not args.paths and not args.template:
        parser.print_help()
