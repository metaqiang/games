"""Install audited skills and standalone Codex roles using Python 3.11+."""
import argparse
from pathlib import Path
import re
import shutil
import tomllib

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PROFILE = ROOT / ".studio-local" / "codex"


def install(source: Path, dst: Path, roles: bool) -> None:
    if dst.resolve() != dst or dst.is_symlink():
        raise SystemExit(f"Refusing a redirected destination: {dst}")
    pending = []
    items = sorted(source.glob("*.toml")) if roles else sorted(p for p in source.iterdir() if p.is_dir())
    if not items:
        raise SystemExit(f"No installable files found in {source}")
    for item in items:
        if item.is_symlink():
            raise SystemExit(f"Refusing a symlink in the audited source: {item}")
        if roles:
            role = tomllib.loads(item.read_text(encoding="utf-8"))
            fields = {"name", "description", "developer_instructions"}
            if (set(role) != fields or role["name"] != item.stem
                    or not re.fullmatch(r"[a-z][a-z0-9_]+", item.stem)
                    or any(not isinstance(v, str) or not v.strip() for v in role.values())):
                raise SystemExit(f"Invalid standalone role or unexpected override: {item}")
        target = dst / item.name
        if target.is_symlink():
            raise SystemExit(f"Refusing a symlink in the destination: {target}")
        if target.exists():
            if roles:
                matches = target.is_file() and item.read_bytes() == target.read_bytes()
            else:
                matches = target.is_dir() and all(
                    (target / p.relative_to(item)).is_file()
                    and (target / p.relative_to(item)).read_bytes() == p.read_bytes()
                    for p in item.rglob("*") if p.is_file()
                )
            if not matches:
                raise SystemExit(f"Existing files differ; review before updating: {target}")
        else:
            pending.append((item, target))
    dst.mkdir(exist_ok=True, parents=True)
    for item, target in pending:
        if roles:
            with target.open("xb") as stream:
                stream.write(item.read_bytes())
        else:
            shutil.copytree(item, target)
    count = len(items) if roles else sum((p / "SKILL.md").is_file() for p in items)
    print("Codex agents" if roles else "Codex skills", count, "verified in", dst)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", action="store_true", help="Install skills under .agents/skills")
    parser.add_argument("--repo-agents", action="store_true", help="Install roles under .codex/agents")
    opts = parser.parse_args()
    if opts.repo or opts.repo_agents:
        if opts.repo:
            install(HERE/"skills", ROOT/".agents"/"skills", False)
        if opts.repo_agents:
            install(HERE/"agents", ROOT/".codex"/"agents", True)
    else:
        install(HERE/"skills", PROFILE/"skills", False)
        install(HERE/"agents", PROFILE/"agents", True)
