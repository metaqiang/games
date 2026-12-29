"""Rebuild the bronze rain gauge on the sluice in Borrowed Moonlight.
blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_moon_dial.py
"""
import bpy
from pathlib import Path
from math import cos, sin, radians
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
import build_quay_lantern as bronze
from build_quay_lantern import DEEP, SLATE, JADE, LICHEN, OXIDE, RIM, BRASS, WICK, BRONZE

def dial():
    # Water-stained lotus pedestal. The outer feet align with the gate's voussoirs.
    m = bronze.Lantern()
    m.turn([(0,.418,.118,DEEP),(.046,.432,.115,SLATE),(.093,.432,.115,BRASS),
            (.110,.398,.117,RIM),(.124,.356,.125,SLATE),(.225,.296,.107,(JADE,OXIDE)),
            (.244,.32,.093,BRONZE),(.289,.34,.12,BRASS),(.295,.323,.11,RIM)])
    for i in range(8):
        a = i * radians(45)
        m.beam(.324*cos(a),.324*sin(a),.138,.031,.049,.064,BRASS,RIM,a)
    for side in [-1,1]:
        m.beam(.215*side,.02,.277,.097,.226,.132,OXIDE,LICHEN)
        m.beam(.201*side,-.079,.302,.045,.071,.064,RIM,WICK)
    # The flat face leans back to catch both the high game camera and a low inspection view.
    start = len(m.vertices)
    def plate(x,z,w,h,y,depth,paint,top):
        m.beam(x,y,z,w,depth,h,paint,top)
    # Hollow crescent built as nested columns of enamel and gilt, both faces finished.
    arc = [(-3,3),(-6,3),(-7,4),(-8,4),(-9,4),(-9,4),(-10,5),(-10,5),(-10,6),
           (-10,7),(-9,7),(-9,9),(-8,11),(-7,13),(-6,13),(-5,11),(-3,8),(0,3)]
    u=.053
    for j,(left,span) in enumerate(arc):
        center=(left+span/2+.75)*u
        bottom=.345+(len(arc)-1-j)*u
        plate(center,bottom,span*u,u,0,.155,BRONZE if j<10 else OXIDE,RIM)
        for side in [-1,1]:
            plate(center,bottom+.002,(span-.54)*u,u-.003,side*.082,.018,
                  ('f8da87' if j>5 else 'fff0af') if side==-1 else RIM, WICK)
    # A turquoise drop in the open half, suspended by a filigree hook.
    for j,w in enumerate([1,1,3,3,5,5,3]):
        plate(.154,.76+(6-j)*u,w*u,u,0,.146,('aaeade','66c9c7','3e9fb2')[j//3], 'bcf6eb')
    plate(.115,.876,.043,.057,-.076,.027,'fffeda',WICK)
    plate(.154,1.122,.025,.101,0,.046,BRASS,RIM)
    plate(.154,1.211,.076,.061,0,.078,BRASS,WICK)
    a=radians(31)
    for i in range(start,len(m.vertices)):
        x,y,z=m.vertices[i]
        m.vertices[i]=(x,y*cos(a)+(z-.33)*sin(a)-.031,(z-.33)*cos(a)-y*sin(a)+.33)
    obj=m.finish()
    obj.name=obj.data.name='MoonDial'
    return obj

if __name__=="__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    asset=dial()
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "game/assets/models/moon_dial.glb"),
        export_format="GLB", export_vertex_color="ACTIVE", export_yup=True,
        export_animations=False, export_texcoords=False)
    bronze.EDITABLE=ROOT / "art/moon_dial.blend"
    bronze.archive(asset)
    if "--preview" in sys.argv:
        bronze.preview(asset,Path(sys.argv[sys.argv.index("--preview")+1]).resolve())
