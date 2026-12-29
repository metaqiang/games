"""Rebuild the harbour's tide relay. Run blender -b --factory-startup -P tools/build_tide_relay.py."""
from math import pi, sin, cos
from pathlib import Path
import sys

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_quay_lantern as kit

# The slim blue traces and amber glass serve as vertex paint masks.
# The harbour mesh builder remaps them in the same pass as the case.
INK = "152837"
HULL = "455c76"
RIM = "7085a2"
TRACE = "40f6ff"
OPAL = "ffdb8a"
TRIM = "cf8c51"


class Relay(kit.Lantern):
    def model(self):
        # Chamfered cast-iron housing and the light guide beneath the rim.
        self.turn([
            (.00, .433, .147, INK), (.053, .5, .183, HULL),
            (.116, .5, .183, HULL), (.159, .466, .165, RIM),
            (.159, .391, .133, INK), (.218, .391, .133, TRACE),
            (.231, .458, .14, INK), (.338, .458, .14, HULL),
            (.364, .418, .136, RIM), (.364, .334, .125, INK),
            (.397, .334, .125, TRIM), (.397, .289, .122, INK),
            (.572, .289, .122, OPAL), (.643, .201, .084, OPAL),
        ])
        # Broken guard bands expose the four corners of the lens.
        for i in range(4):
            a = pi * .5 * i
            x, y = cos(a), sin(a)
            self.beam(.385*x, .385*y, .345, .108, .312, .133, INK, HULL, a)
            self.beam(.385*x, .385*y, .478, .074, .166, .021, TRIM, TRIM, a)
            self.beam(.47*x, .47*y, .125, .081, .194, .187, INK, RIM, a)
        return self


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("Run in Blender background mode")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lamp = Relay().model().finish()
    lamp.name = lamp.data.name = "TideRelay"
    bpy.ops.export_scene.gltf(filepath=str(kit.MODEL.with_name("tide_relay.glb")),
                              export_format="GLB", export_vertex_color="ACTIVE",
                              export_yup=True, export_animations=False, export_texcoords=False)
    kit.EDITABLE = kit.EDITABLE.with_name("tide_relay.blend")
    kit.archive(lamp)
    if "--preview" in sys.argv:
        kit.preview(lamp, Path(sys.argv[sys.argv.index("--preview")+1]).resolve())
