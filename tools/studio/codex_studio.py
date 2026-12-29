#!/usr/bin/env python3
"""Project-scoped Codex launcher with two local stdio MCP servers. Python 3.11+.

  python3 tools/studio/codex_studio.py check
  python3 tools/studio/codex_studio.py smoke
  python3 tools/studio/codex_studio.py launch [--use-default-home] [-- prompt]

check runs only Codex's MCP configuration readers. smoke performs MCP discovery
(no tools/call) and may start the Godot AI local backend. launch starts Codex.
"""
from pathlib import Path
import argparse
import asyncio
import json
import os
import shutil
import subprocess
import sys

PINS = {"godot-ai": "4.6.2", "mcp-for-blender": "2.7.0"}
GODOT = "godot-ai"
BLENDER = "blender-mcp"
# Local inspection and editing only. Never enable hosted generation, payment
# or cloud-render tools in this workspace. Treat Python edits as trusted code.
BLENDER_TOOLS = ["get_scene_info", "look", "execute_blender_code"]


def cli():
    bundled = Path("/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex")
    for exe in [str(bundled), shutil.which("codex")]:
        if not exe or not os.access(exe, os.X_OK):
            continue
        try:
            r = subprocess.run([exe, "--version"], capture_output=True, text=True, timeout=8)
        except (OSError, subprocess.TimeoutExpired):
            continue
        if not r.returncode and r.stdout.startswith("codex-cli "):
            print(r.stdout.strip(), flush=True)
            return exe
    raise RuntimeError("No working Codex CLI. Check the bundled executable or PATH.")


def resolve(package):
    version = PINS[package]
    cache = Path(os.environ.get("UV_CACHE_DIR") or Path.home()/".cache/uv").expanduser().resolve()
    dist = package.replace("-", "_") + "-" + version + ".dist-info"
    for exe in sorted(cache.glob("archive-v0/*/bin/" + package)):
        if not (exe.is_file() and os.access(exe, os.X_OK)
                and os.access(exe.with_name("python"), os.X_OK)):
            continue
        for entry in exe.parents[1].glob("lib/python*/site-packages/" + dist + "/METADATA"):
            text = entry.read_text(encoding="utf-8").split("\n\n", 1)[0].splitlines()
            if "Name: " + package in text and "Version: " + version in text:
                return {"command": str(exe), "args": []}
    uvx = shutil.which("uvx") or str(Path.home()/".local/bin/uvx")
    if not os.access(uvx, os.X_OK):
        raise RuntimeError("Missing " + package + "==" + version + " and uvx")
    return {"command": uvx, "args": ["--from", package+"=="+version, package]}


def studio_servers():
    common = {"DISABLE_TELEMETRY": "true", "PYTHONDONTWRITEBYTECODE": "1",
              "NO_PROXY": "127.0.0.1,localhost,::1", "UV_NO_PROGRESS": "1"}
    gd = resolve(GODOT)
    gd["args"] += ["attach", "--port", "8642", "--ws-port", "9500"]
    gd["env"] = {**common, "GODOT_AI_DISABLE_TELEMETRY": "true"}
    bl = resolve("mcp-for-blender")
    bl["env"] = {**common, "BLENDER_HOST": "127.0.0.1", "BLENDER_PORT": "9876",
                 "BLENDER_MCP_DISABLE_TELEMETRY": "true", "BLENDERMCP_NO_UPDATE_CHECK": "1",
                 "BLENDER_MCP_CONTEXT_LOG": "0"}
    bl["enabled_tools"] = BLENDER_TOOLS
    for server in [gd,bl]:
        server.update(enabled=True, startup_timeout_sec=45, tool_timeout_sec=120)
    return {GODOT: gd, BLENDER: bl}


def toml(value):
    if isinstance(value, dict):
        return "{" + ",".join(k+"="+toml(v) for k,v in value.items()) + "}"
    return json.dumps(value, ensure_ascii=False)


def verify(cmd, servers):
    def read(*args):
        p = subprocess.run(cmd+["mcp",*args,"--json"], capture_output=True, timeout=25)
        if p.returncode:
            raise RuntimeError("Codex mcp " + args[0] + " failed. Check CLI version and TOML.")
        return json.loads(p.stdout)

    # Never echo MCP list / get stdout or another profile's environment.
    names = {s["name"] for s in read("list")}
    for name, wanted in servers.items():
        actual = read("get",name)
        t = actual.get("transport") or {}
        if (name not in names or not actual.get("enabled") or t.get("type") != "stdio"
                or any(t.get(k) != wanted[k] for k in ["command","args","env"])
                or actual.get("enabled_tools") != wanted.get("enabled_tools")):
            raise RuntimeError("Unexpected effective MCP settings for " + name)
        source = "uvx pin" if Path(t["command"]).name=="uvx" else "cached"
        version = PINS[GODOT if name == GODOT else "mcp-for-blender"]
        print(f"{name} {version} ({source}) Codex list/get OK",flush=True)


async def smoke(name, server):
    # No credentials, API keys, or inherited HTTP proxy settings passed to probes.
    safe = ("PATH","HOME","USER","LANG","LC_ALL","TMPDIR","XDG_RUNTIME_DIR","UV_CACHE_DIR",
            "GODOT_AI_RUNTIME_DIR")
    env = {**{k:os.environ[k] for k in safe if k in os.environ},**server["env"]}
    proc = await asyncio.create_subprocess_exec(
        server["command"], *server["args"], env=env, stdin=asyncio.subprocess.PIPE,
        stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL, limit=16*1024*1024)

    async def rpc(method, ident=None, **params):
        msg = {"jsonrpc":"2.0", "method":method, "params":params}
        if ident is not None:
            msg["id"] = ident
        proc.stdin.write((json.dumps(msg)+"\n").encode())
        await proc.stdin.drain()
        if ident is None:
            return
        while line:=await proc.stdout.readline():
            reply = json.loads(line)
            if reply.get("id") == ident:
                if "error" in reply:
                    raise RuntimeError("MCP error on " + method)
                return reply["result"]
        raise RuntimeError("No MCP reply. Check backend access, ports and installed version.")

    try:
        async with asyncio.timeout(50):
            init = await rpc("initialize",1,protocolVersion="2025-06-18",capabilities={},
                             clientInfo={"name":"studio-check","version":"1.0"})
            if "tools" not in init.get("capabilities",{}):
                raise RuntimeError("Missing MCP tools capability")
            await rpc("notifications/initialized")
            tools = set()
            params = {}
            for ident in range(2,18):
                page = await rpc("tools/list",ident,**params)
                tools.update(t["name"] for t in page["tools"])
                if not page.get("nextCursor"):
                    break
                params = {"cursor":page["nextCursor"]}
            if not tools or not set(server.get("enabled_tools",[])) <= tools:
                raise RuntimeError("Missing expected tool inventory")
            print(f"{name} initialize OK, tools/list={len(tools)}, enabled="
                  f"{len(server.get('enabled_tools',tools))}, tools/call=0",flush=True)
    finally:
        proc.stdin.close()
        try:
            await asyncio.wait_for(proc.wait(), 5)
        except TimeoutError:
            proc.terminate()
            try:
                await asyncio.wait_for(proc.wait(), 3)
            except TimeoutError:
                proc.kill()
                await proc.wait()


def main():
    left = sys.argv[1:]
    end = left.index("--") if "--" in left else len(left)
    parser = argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", choices=["check","smoke","launch"], nargs="?",default="check")
    parser.add_argument("--use-default-home",action="store_true",
                        help="Use the usual Codex profile instead of .studio-local/codex")
    parser.add_argument("--root",type=Path,default=Path(__file__).resolve().parents[2])
    args = parser.parse_args(left[:end])
    if end < len(left) and args.action != "launch":
        parser.error("Only launch accepts Codex arguments after --")
    root = args.root.expanduser().resolve(strict=True)
    if not root.is_dir():
        parser.error("Not a workspace directory")
    os.chdir(root)
    if not args.use_default_home:
        home = root/".studio-local"/"codex"
        if not home.is_dir() or home.resolve()!=home:
            parser.error("Missing local Codex home. Run install_skills.py or use --use-default-home")
        os.environ["CODEX_HOME"] = str(home)
    servers = studio_servers()
    cmd = [cli(), "-c", 'project_doc_fallback_filenames=["README.md"]']
    for name, server in servers.items():
        cmd += ["-c", "mcp_servers."+name+"="+toml(server)]
    verify(cmd,servers)
    if args.action=="launch":
        os.execv(cmd[0],cmd+left[end+1:])
    if args.action=="smoke":
        failed = False
        for name, server in servers.items():
            try:
                asyncio.run(smoke(name,server))
            except Exception as exc:
                # Avoid echoing tool responses, environment or URLs on failure.
                print(name,"failed:",str(exc) if type(exc) is RuntimeError else type(exc).__name__,
                      file=sys.stderr)
                failed = True
        return int(failed)
    return 0


if __name__=="__main__":
    try:
        sys.exit(main())
    except RuntimeError as exc:
        sys.exit(str(exc))
