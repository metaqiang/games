"""Check the shipped text catalogues offline. Run python3 tools/check_localizations.py.

Read keys from the same calls and tables as the game, including indexed directions,
story text, gameplay errors and achievements. Never import or execute game code.
Array counts and field widths come from levels.json and GameData. Character
maxima are reported separately because actual pixel widths depend on Godot.
"""
import ast
from io import StringIO
import json
from pathlib import Path
import re
import sys
import tokenize

GAME = Path(__file__).resolve().parents[1] / "game"
FIELDS = {"levels": ("name", "cue", "nudge", "hint"), "islands": ("name", "motif", "resident")}
# Preserve order, padding (%02d), escaped percents and line breaks even in short labels.
FORMAT = re.compile(r"%[-+0-9.*]*[a-zA-Z%]|%|\n")


def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"duplicate JSON key {key!r}")
        obj[key] = value
    return obj


def read_json(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_object)
    except ValueError as exc:
        raise ValueError(f"{path.name} {exc}") from exc


def tokens(path):
    # The string literals, comments and balanced delimiters in these GDScript
    # tables use Python-compatible syntax. Keep the original source line numbers.
    lines = StringIO(path.read_text(encoding="utf-8"))
    return [t for t in tokenize.generate_tokens(lines.readline)
            if t.type in (tokenize.NAME, tokenize.STRING, tokenize.NUMBER, tokenize.OP)]


def balanced(parts, start):
    depth = 0
    for i in range(start, len(parts)):
        if parts[i] in ("(", "[", "{"):
            depth += 1
        elif parts[i] in (")", "]", "}"):
            depth -= 1
            if not depth:
                return " ".join(parts[start:i + 1])
    raise ValueError(f"unclosed expression near {parts[start:start + 5]}")


def table(game, filename, name):
    parts = [t.string for t in tokens(game / "scripts" / filename)]
    for i, part in enumerate(parts):
        if part == name and parts[i - 1] == "const":
            start = next(j for j in range(i, len(parts)) if parts[j] in ("=", ":="))
            return ast.literal_eval(balanced(parts, start + 1))
    raise ValueError(f"{filename} missing table {name}")


def strings(expr):
    if isinstance(expr, ast.IfExp):
        return strings(expr.body) + strings(expr.orelse)
    if isinstance(expr, ast.Subscript) and isinstance(expr.value, ast.List):
        return ast.literal_eval(expr.value)
    return [ast.literal_eval(expr)]


def check_text(where, source, value, errors):
    if not isinstance(value, str) or not value.strip():
        errors.append(f"{where} expected nonempty text")
    elif "\r" in value or "\x00" in value or "\ufffd" in value or "\\n" in value:
        errors.append(f"{where} invalid character or escaped newline")
    elif FORMAT.findall(source) != FORMAT.findall(value) or (
            source.startswith("\n") != value.startswith("\n") or source.endswith("\n") != value.endswith("\n")):
        errors.append(f"{where} expected {FORMAT.findall(source)!r} with matching line breaks, got {value!r}")


def reference_keys(game, errors):
    messages = table(game, "core/game_data.gd", "MESSAGES_EN")
    pairs = list(messages.items())
    pairs.extend(table(game, "ui/keeper_story.gd", "DIALOGUE"))
    for row in table(game, "core/achievements.gd", "BOOK").values():
        title, name, goal, description = row
        pairs.extend([(title, name), (goal, description)])

    # Only skip indirect calls whose backing tables are already included above.
    indirect = {("game_data.gd", "zh_msg"), ("keeper_story.gd", "DIALOGUE"),
                ("modal_manager.gd", "entry")}
    for path in sorted((game / "scripts").rglob("*.gd")):
        script = tokens(path)
        parts = [t.string for t in script]
        for i, token in enumerate(script[:-1]):
            if token.string not in ("loc", "translate_msg") or parts[i + 1] != "(" or parts[i - 1] == "func":
                continue
            if (path.name, parts[i + 2]) in indirect:
                continue
            where = f"{path.name}:{token.start[0]}"
            try:
                call = ast.parse("f" + balanced(parts, i + 1), mode="eval").body
                if token.string == "translate_msg":
                    if isinstance(call.args[0], (ast.Call, ast.Attribute)):
                        continue  # Engine errors are verified below.
                    for key in strings(call.args[0]):
                        if key not in messages:
                            errors.append(f"{where} missing MESSAGES_EN entry {key!r}")
                    continue
                zh, en = map(strings, call.args)
                if len(zh) == 1:
                    pairs.extend((zh[0], text) for text in en)
                elif len(zh) == len(en):
                    pairs.extend(zip(zh, en))
                else:
                    errors.append(f"{where} mismatched bilingual arrays")
            except (SyntaxError, ValueError, TypeError) as exc:
                errors.append(f"{where} unrecognized localization expression ({exc})")
        if path.name == "puzzle_engine.gd":
            for i, part in enumerate(parts):
                if part == '"error"' and parts[i + 1] == ":":
                    for t in script[i + 2:]:
                        if t.string in (",", "}"):
                            break
                        if t.type == tokenize.STRING and re.search(r"[一-鿿]", t.string):
                            key = ast.literal_eval(t.string)
                            if key not in messages:
                                errors.append(f"{path.name}:{t.start[0]} missing MESSAGES_EN entry {key!r}")
    for zh, en in pairs:
        check_text(f"English UI {zh!r}", zh, en, errors)
    return {zh for zh, _ in pairs}


def check_rows(lang, section, rows, source, errors):
    name = f"{lang}.{section}"
    if not isinstance(rows, list):
        errors.append(f"{name} expected an array")
        return
    if len(rows) != len(source):
        errors.append(f"{name} expected {len(source)} rows, got {len(rows)}")
    fields = FIELDS[section]
    maxima = [0] * len(fields)
    names = set()
    for index, (row, original) in enumerate(zip(rows, source), 1):
        if not isinstance(row, list) or len(row) != len(fields):
            errors.append(f"{name}[{index}] expected {len(fields)} fields")
            continue
        for column, (field, value) in enumerate(zip(fields, row)):
            location = f"{name}[{index}].{field}"
            check_text(location, original[field + "_zh"], value, errors)
            if isinstance(value, str):
                maxima[column] = max(maxima[column], len(value))
                if field == "name":
                    if value in names:
                        errors.append(f"{location} duplicate name {value!r}")
                    names.add(value)
    return "/".join(map(str, maxima))


def check(game):
    errors = []
    data = game / "data"
    languages = table(game, "core/save_store.gd", "LANGUAGE_NAMES")
    touch = table(game, "core/game_data.gd", "TOUCH_LABELS")
    for code in {"zh", "en"} - languages.keys():
        errors.append(f"built-in language {code} is not registered")
    for code, label in languages.items():
        check_text(f"{code} language name", "", label, errors)
    for code in sorted(touch.keys() ^ languages.keys()):
        errors.append(f"language registration and touch labels disagree for {code}")
    for code, words in touch.items():
        if not isinstance(words, list) or len(words) != len(touch["en"]):
            errors.append(f"{code} incomplete touch labels")
            continue
        for i, word in enumerate(words):
            check_text(f"{code} touch label {i}", touch["en"][i], word, errors)
    campaign = read_json(data / "levels.json")
    keys = reference_keys(game, errors)
    external = set(languages) - {"zh", "en"}
    for code in sorted({p.stem[5:] for p in data.glob("lang_*.json")} - external):
        errors.append(f"lang_{code}.json is not registered")
    print(f"{len(external)} catalogues, {len(keys)} UI keys, {len(campaign['levels'])} levels, "
          f"{len(campaign['islands'])} islands")
    print("Max characters     name/cue/nudge/hint     island/motif/resident     UI")
    for code in languages:
        if code in ("zh", "en"):
            pack = {s: [[row[key + "_" + code] for key in fields] for row in campaign[s]]
                    for s, fields in FIELDS.items()}
        else:
            try:
                pack = read_json(data / f"lang_{code}.json")
            except (ValueError, OSError) as exc:
                errors.append(str(exc))
                continue
            if not isinstance(pack, dict) or not isinstance(pack.get("ui"), dict):
                errors.append(f"{code} expected a catalogue with a UI dictionary")
                continue
            ui = pack["ui"]
            for key in sorted(keys - ui.keys()):
                errors.append(f"{code} missing UI key {key!r}")
            for key in sorted(ui.keys() - keys):
                errors.append(f"{code} unknown UI key {key!r}")
            for key, text in ui.items():
                check_text(f"{code}.ui[{key!r}]", key, text, errors)
        lengths = [check_rows(code, s, pack.get(s), campaign[s], errors) for s in FIELDS]
        longest = max((len(v) for v in pack.get("ui", {}).values() if isinstance(v, str)), default="-")
        print(f"{code:19}{str(lengths[0]):24}{str(lengths[1]):26}{longest}")
    return errors


if __name__ == "__main__":
    try:
        for stream in (sys.stdout, sys.stderr):
            if hasattr(stream, "reconfigure"):
                stream.reconfigure(errors="backslashreplace")
        problems = check(GAME)
    except (ValueError, OSError, KeyError, TypeError, SyntaxError, StopIteration, tokenize.TokenError) as exc:
        sys.exit(f"Could not read localization sources: {exc}")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        sys.exit(f"{len(problems)} localization errors")
    print("Localization coverage passed.")
