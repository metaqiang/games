"""Stage the pinned, MIT-licensed editor addon locally, without enabling it."""
import argparse
import io
from pathlib import Path
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
TREE = "2ec5d0651f31793306e897057daf455692f52145"  # Godot AI 4.6.2
GAME = ROOT / "borrowed-moonlight/game"
TARGET = GAME / "addons/godot_ai"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


def load_addon():
    # Read the pinned tree from Git history, independent of the current checkout.
    try:
        data = git("archive", "--format=tar", TREE)
    except subprocess.CalledProcessError as exc:
        raise SystemExit(f"Cannot read the pinned Godot AI tree {TREE}. "
                         "For a shallow clone, fetch the full repository history first.") from exc
    files = {}
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        for member in archive:
            if member.isdir():
                continue
            rel = Path(member.name)
            if not member.isfile() or rel.is_absolute() or ".." in rel.parts:
                raise SystemExit(f"Unsafe addon path: {rel}")
            files[rel] = archive.extractfile(member).read()
    if b'version="4.6.2"' not in files[Path("plugin.cfg")] or not files[Path("LICENSE")].startswith(b"MIT License"):
        raise SystemExit("Unexpected addon metadata")
    return files


def verify(directory, files):
    for path in directory.rglob("*"):
        rel = path.relative_to(directory)
        if path.is_symlink() or not (path.is_dir() or (path.is_file() and rel in files)):
            raise SystemExit(f"Unexpected local addon entry: {path}. Nothing overwritten.")
    for rel, data in files.items():
        path = directory / rel
        if not path.is_file() or path.read_bytes() != data:
            raise SystemExit(f"Missing or modified: {path}. Nothing overwritten.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["check", "install"], nargs="?", default="check")
    args = parser.parse_args()
    if TARGET.resolve() != TARGET or not (GAME / "project.godot").is_file():
        raise SystemExit("Missing or redirected game/addon directory")
    rel = str(TARGET.relative_to(ROOT))
    if git("ls-files", "--", rel) or not git("check-ignore", "--", rel + "/plugin.cfg"):
        raise SystemExit("Expected a local, gitignored addon directory")
    files = load_addon()
    uids = {data.strip() for name, data in files.items() if name.suffix == ".uid"}
    for path in GAME.rglob("*.uid"):
        if ".godot" not in path.parts and TARGET not in path.parents and path.read_bytes().strip() in uids:
            raise SystemExit(f"Conflicting resource UID: {path}")
    if not TARGET.exists():
        if args.action == "check":
            raise SystemExit("Not staged. Run provision_editor.py install to add the local copy.")
        TARGET.parent.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=TARGET.parent, prefix=".stage-") as scratch:
            staged = Path(scratch) / TARGET.name
            for name, data in files.items():
                path = staged / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
            verify(staged, files)
            staged.rename(TARGET)
    verify(TARGET, files)
    enabled = b"res://addons/godot_ai/plugin.cfg" in (GAME / "project.godot").read_bytes()
    print(f"Godot AI 4.6.2: {len(files)} files verified, {len(uids)} UIDs checked, "
          f"project references plugin: {enabled}")


if __name__ == "__main__":
    main()
