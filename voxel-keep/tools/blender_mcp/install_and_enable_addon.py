import os
import sys
import shutil
import bpy

SRC = "/Users/metaqiang/code/games/voxel-keep/tools/blender_mcp/blender_mcp.py"
ADDONS_DIR = bpy.utils.user_resource("SCRIPTS", path="addons", create=True)
os.makedirs(ADDONS_DIR, exist_ok=True)
DST = os.path.join(ADDONS_DIR, "blender_mcp.py")
shutil.copy2(SRC, DST)
if ADDONS_DIR not in sys.path:
    sys.path.insert(0, ADDONS_DIR)
print(f"[blender_mcp] Copied addon to: {DST}")

# Ensure Blender refreshes addon list and enables blender_mcp
bpy.ops.preferences.addon_refresh()
bpy.ops.preferences.addon_enable(module="blender_mcp")
bpy.ops.wm.save_userpref()

enabled = "blender_mcp" in bpy.context.preferences.addons
print(f"[blender_mcp] Enabled in preferences: {enabled}")
if not enabled:
    raise RuntimeError("Failed to enable blender_mcp addon")
