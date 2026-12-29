"""Check Godot shader symbol collisions offline with python3 tools/check_shaders.py.

Godot 4.8's headless uniform query can miss a helper local that shadows a
uniform declared *after* its include. The Metal fragment compiler can then
read the uniform instead. Check both declaration orders per expanded shader.
This lint reads source text only. A rendered build still needs a GPU check.
"""
from pathlib import Path
import re
import sys

GAME = Path(__file__).resolve().parents[1] / "game"
COMMENTS = re.compile(r'"[^"\n]*"|//[^\n]*|/\*.*?\*/', re.S)
INCLUDE = re.compile(r'\s*#\s*include\s+"([^"]+)"\s*$')
TOKEN = re.compile(r"\w+|[^\s]")
TYPE = re.compile(r"bool|u?int|float|[biu]?vec[234]|mat[234]|[iu]?sampler\w+")


def expanded(path, stack=()):
    """Yield tokens with original file and line, following nested includes."""
    path = path.resolve()
    source = path.relative_to(GAME).as_posix()
    if path in stack:
        raise ValueError(f"{source}: recursive shader include")
    text = path.read_text(encoding="utf-8")
    # Preserve res:// in quoted paths and the line count of block comments.
    text = COMMENTS.sub(lambda m: m[0] if m[0].startswith('"') else " " + "\n" * m[0].count("\n"), text)
    for line, row in enumerate(text.splitlines(), 1):
        include = INCLUDE.fullmatch(row)
        if include:
            name = include[1]
            child = GAME / name[6:] if name.startswith("res://") else path.parent / name
            yield from expanded(child, stack + (path,))
        elif not row.lstrip().startswith("#"):
            for token in TOKEN.findall(row):
                yield token, f"{source}:{line}"


def collisions(path):
    parts = list(expanded(path))
    tokens = [word for word, _ in parts]
    structs = {tokens[i + 1] for i, word in enumerate(tokens[:-1]) if word == "struct"}
    interface = {}
    names = []
    for i, word in enumerate(tokens[:-2]):
        if not (TYPE.fullmatch(word) or word in structs):
            continue
        j = i + 1
        # Godot accepts both float x[2] and float[2] x.
        if tokens[j] == "[":
            j = tokens.index("]", j) + 1
        if j + 1 >= len(tokens) or not tokens[j].isidentifier() or tokens[j + 1] == "(":
            continue  # Constructor expression or function name.
        k = i - 1
        while k >= 0 and tokens[k] in ("lowp", "mediump", "highp", "flat", "smooth"):
            k -= 1
        if k >= 0 and tokens[k] in ("uniform", "varying"):
            interface[tokens[j]] = parts[j][1]
            continue
        names.append(parts[j])
        # Also catch "float a = mix(...), b". Parameters each have a type,
        # hence the next parameter is picked up by the outer loop.
        depth = 0
        for n in range(j + 1, len(tokens) - 2):
            symbol = tokens[n]
            if depth == 0 and symbol in (";", ")", "{", "}"):
                break
            if symbol in ("(", "[", "{"):
                depth += 1
            elif symbol in (")", "]", "}"):
                depth -= 1
            elif depth == 0 and symbol == ",":
                if tokens[n + 2] not in ("=", "[", ",", ";"):
                    break
                names.append(parts[n + 1])
    for name, where in names:
        if name in interface:
            yield f"{where}: {name!r} shadows {interface[name]} in {path.name}"


def main():
    shaders = sorted((GAME / "shaders").rglob("*.gdshader"))
    if not shaders:
        raise ValueError("No game shaders found")
    issues = [error for path in shaders for error in collisions(path)]
    for issue in issues:
        print(issue, file=sys.stderr)
    print(f"{len(shaders)} shaders checked, {len(issues)} symbol collisions")
    return int(bool(issues))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError) as exc:
        sys.exit(str(exc))
