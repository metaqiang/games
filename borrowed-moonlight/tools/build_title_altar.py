"""Blender model of the two-cell tidal lock in the opening shot.
blender --background --factory-startup --python-exit-code 1 -P tools/build_title_altar.py
"""
from math import pi, cos, sin
from pathlib import Path
import sys
import bpy

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
from build_quay_lantern import Lantern, octagon

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
angle = -pi / 4
stair = .59
stone = ("1c3555","283e58","354f63","294663","173356","162646","0f213d","172d4d")
edge = ("627f88","82a195","9bbda8","749d9c","486781","385976","436885","446981")
water = ("339aae","54dfdd","37bdc1","2c949d","357e96","6de2de","338d9b","8de5e0")
coral = ("c64b39","ff8262","f37653","b53a31","da503a","e65a37","b13634","f99249")
rim = "ffe1a0"
moon = "e1ffff"

def place(m, name, y=0, z=0):
    obj=m.finish()
    obj.name=obj.data.name=name
    obj.location=(-sin(angle)*y, cos(angle)*y, z)
    obj.rotation_euler[2]=angle
    return obj

def quay(y, h, title):
    m=Lantern()
    m.turn([(-.10,.49,.08,stone[0]),(.1,.53,.07,stone),(.14,.53,.07,'246281'),(.16,.49,.06,'467280'),
            (h-.2,.49,.06,stone),(h-.19,.525,.06,'162842'),(h-.16,.525,.06,'98714a'),
            (h-.14,.525,.06,'cc9964'),(h-.11,.555,.06,'233450'),(h-.035,.555,.06,stone),
            (h,.52,.05,edge),(h,.50,.04,'547393'),(h,.43,.035,'3a526f')])
    for side in range(4):
        a=side*pi*.5
        for sign in [-1,1]:
            m.beam(.494*cos(a)-sign*.315*sin(a),.494*sin(a)+sign*.315*cos(a),h-.31,.025,.086,.13,'946945','cdab6b',a)
        if h>1.0:
            m.beam(.49*cos(a),.49*sin(a),.28,.03,.58,.72,'142339','2b3650',a)
            for j in range(4):
                w=.49-j*.074
                m.beam(.508*cos(a),.508*sin(a),.31+j*.148,.025,w,.141,'203751','455e77',a)
            m.beam(.525*cos(a),.525*sin(a),.63,.038,.065,.26,'bba071',rim,a)
    place(m,title,y)

# One higher stone, one adjacent receiver. The seals repeat the game glyphs.
quay(stair,1.32,'HighPier')
quay(-stair,.52,'LowPier')
def jewel(is_water):
    m=Lantern()
    tones=water if is_water else coral
    lip,cap,light,clip=('a3fdfa','41d2d4',moon,.124) if is_water else ('ffb46b','fe6950',rim,.042)
    m.turn([(0,.35,clip,'204561' if is_water else '882738'),(.072,.422,clip,tones),
            (.096,.422,clip,lip),(.12,.424,clip,tones),(.64,.424,clip,tones),(.66,.424,clip,lip),
            (.69,.424,clip,tones),(.75,.369,clip,lip),(.756,.341,clip,cap)])
    glyph=['....#....','...###...','...###...','..#####..','.#######.','.#######.','.#.#####.','..#.###..','...###...'] if is_water else [
        '....#....','....##...','..#.##...','..####.#.','.#######.','.#######.','.###o###.','..#ooo#..','...ooo...']
    for side in [3]:
        a=side*pi/2
        for j,line in enumerate(glyph):
            for i,ch in enumerate(line):
                if ch=='.':continue
                u=(i-4)*.048
                m.beam(.424*cos(a)-u*sin(a),.424*sin(a)+u*cos(a),.118+(8-j)*.055,.009,.048,.055,
                    ('ffffff' if is_water else 'fff7c6') if ch=='#' else 'ffba48',light,a)
    # A second seal is cut into the top, just as in the game camera.
    for j,line in enumerate(glyph):
        for i,ch in enumerate(line):
            if ch!='.':
                m.beam(.047*(i-4),.047*(4-j),.756,.047,.047,.004,light,moon if ch=='#' else 'ffb958')
    if is_water:
        for face, ink in [(0,'54aaa9'),(4,'275a79')]:
            a=octagon(.124,.425,clip)
            b=octagon(.638,.425,clip)
            m.face([a[face],a[(face+1)%8],b[face]],ink)
            m.face([b[face],a[(face+1)%8],b[(face+1)%8]], '379cb2' if face==0 else '417687')
        for side in range(4):
            a=side*pi/2
            for j in range(4):
                m.beam(.424*cos(a)-.255*sin(a),.424*sin(a)+.255*cos(a),.42+j*.05,.012,.023,.046,'7bf7ef',moon,a)
    place(m,'Crystal' if is_water else 'Ember',stair if is_water else -stair,1.32 if is_water else .52)

jewel(True)
jewel(False)
# Short bronze turntable with an inset brass tide scale beneath both towers.
m=Lantern()
m.turn([(-.009,1.25,.72,stone[0]),(.075,1.29,.72,stone),(.105,1.29,.72,'805839'),(.128,1.27,.71,'c09861'),(.188,1.24,.70,stone),(.20,1.20,.70,'36536a'),(.20,1.15,.70,'192d48')])
for j in range(8):
    a=j*pi/4
    m.beam(1.252*cos(a),1.252*sin(a),.126,.052,.064,.078,'9a693e',rim,a)
place(m,'Tidewheel')
bpy.ops.export_scene.gltf(filepath=str(ROOT/'game/assets/models/title_altar.glb'),export_format='GLB',
    export_vertex_color='ACTIVE',export_yup=True,export_animations=False,export_texcoords=False)
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'art/title_altar.blend'),compress=True)
