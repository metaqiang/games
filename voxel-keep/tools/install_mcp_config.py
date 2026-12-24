import json
import os
import shutil

SRC = "/Users/metaqiang/code/games/voxel-keep/tools/mcp_config.json"
DST = os.path.expanduser("~/.gemini/config/mcp_config.json")

with open(SRC, "r", encoding="utf-8") as f:
    desired = json.load(f)

os.makedirs(os.path.dirname(DST), exist_ok=True)
existing = {}
if os.path.exists(DST):
    shutil.copy2(DST, DST + ".bak")
    with open(DST, "r", encoding="utf-8") as f:
        raw = f.read().strip()
        if raw:
            existing = json.loads(raw)

servers = existing.get("mcpServers", {})
servers.update(desired["mcpServers"])
existing["mcpServers"] = servers

with open(DST, "w", encoding="utf-8") as f:
    json.dump(existing, f, indent=2, ensure_ascii=False)
    f.write("\n")

print(f"[mcp_config] Updated {DST} with servers: {list(servers.keys())}")
