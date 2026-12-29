"""The playable tide bridge. Run from project root.

blender -b --factory-startup --python-exit-code 1 -P tools/build_moonwalk.py -- --preview /tmp/bridge.png

Blender Y is depth, Z is height. The playable paving runs from X=-4 to
X=8 in whole tiles. Bake light into individual stone faces for pixel clarity.
"""
from math import pi, cos, sin, exp, radians
from pathlib import Path
import sys

import bpy

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
from build_title_quay import Pier, shade, between, choice, rand


class Causeway(Pier):
    def leaves(self, x, y, z, scale, light):
        # Triads of two-tone ivy. Keep the bridge a single static mesh.
        for i in range(3):
            green = shade(choice(('508980','3d778a','5e9977')),light*between(.78,1.17))
            self.box(x+.075*scale*(i-1),y+.058*scale*(i%2),z+.026*i,
                     .1*scale,.10*scale,.087*scale,shade(green,.68),green)


    def trail(self, x, y, z, length, light=0.9):
        for i in range(length):
            x += between(-.053, .054)
            self.box(x, y, z, .036, .024, .16, '163848')
            self.leaves(x + .062*(-1)**i, y, z, between(.55, 1.23), light*(1-.45*i/length))
            z -= .13

    def bloom(self, x, y, z):
        h = between(.09, .29)
        self.box(x, y, z, .025, .02, h, '548688')
        self.leaves(x, y, z+.03, .85, 1.)
        shade1, shade2 = choice([('afddf2','fff8df'), ('368cbc','5eebe6'), ('ffc783','fff5c7')])
        self.box(x, y, z+h, .116, .08, .056, shade1)
        self.box(x, y-.018, z+h-.03, .05, .074, .113, shade2)

    def lantern(self, x, y, z):
        self.shaft(x, y, [
            (z-.43, .035, '296687'), (z-.37, .061, '977053'), (z-.30, .05, '644545'),
            (z-.27,.156,'baa065'), (z-.225,.205,'ead082'), (z-.18,.18,'ffae47'),
            (z-.115,.18,'fff1ae'),(z+.14,.18,'ffcb74'),(z+.175,.179,'e28947'),
            (z+.193,.21,'483438'),(z+.24,.29,'cc9561'),(z+.27,.297,'26455b'),
            (z+.39,.12,'5093a1'),(z+.435,.07,'c29858'),(z+.464,.07,'173250')])
        for i in range(6):
            a = i*pi/3
            self.box(x+.19*cos(a), y+.19*sin(a), z-.22, .03, .03, .425,'935338')

    def arch(self, x, y, z, radius, thickness, depth):
        # Individually cut voussoirs with a blue intrados, slightly inset joints.
        for i in range(19):
            key = i == 9
            a, b = (i+.012)*pi/19, (i+.992)*pi/19
            outer, inner = radius+thickness, radius-.05*key
            ring = [(x+r*cos(t), z+r*sin(t)) for r, t in
                    [(outer,a),(outer,b),(inner,b),(inner,a)]]
            front = [(u,y-key*.025,v) for u,v in ring]
            back = [(u,y+depth,v) for u,v in ring]
            self.face(front, 'ad8654' if key else shade('142946',between(.78,1.05)))
            self.face([front[2],back[2],back[3],front[3]], '295778')
            for k in range(2):
                self.face([front[k],back[k],back[k+1],front[k+1]],'132640')
            self.face([(x+r*cos(t), y-.006,z+r*sin(t)) for r,t in
                       [(outer,a),(outer,b),(outer-.035,b),(outer-.035,a)]], '365471')
            self.face([(x+outer*cos(t),y+.07,v) for v,t in
                       [(.96,a),(.96,b),(z+inner*sin(b),b),(z+inner*sin(a),a)]], '0b1a36')
        self.box(x,y-.05,z+radius+.02,.08,.03,.1,'ffdf86')

    def road(self):
        for x in range(-11,16,3):
            self.box(x,10.8,-3,.82,.78,3.9,'0a192d')
            self.box(x,10.79,-.437,.98,.86,.146,'1c3150')
            self.arch(x+1.5,10.29,-.338,1.06,.25,1.7)
        self.box(2,11.42,.87,23,2.2,.19,'08152c')
        self.box(2,11.42,.94,23,2.29,.062,'254765','467792')
        self.box(2,11.42,1.,23,2.28,.08,'071630')
        for x in range(-9,14):
            warmth = exp(-((x+5.8)/1.4)**2)+exp(-((x-9.35)/1.5)**2)
            day = .54 + .6*exp(-((x-5.)/2.85)**2)+.21*exp(-((x+4.)/1.64)**2)
            for j in [-1,0,1]:
                y = 11.4+j*.825
                f = between(.9,1.08)*day
                stone = shade("5994b2", f, (138*warmth,62*warmth,30*warmth))
                pale = shade(stone,1.46)
                self.box(x,y,1.08,.987,.81,.242, shade('22405f',f), stone)
                self.box(x,y-.402,1.294,.982,.053,.064,shade(stone,.75),pale)
                self.box(x,y+.01,1.322,.982,.77,.038,stone)
                for _ in range(8):
                    xx, yy = x+between(-.36,.36),y+between(-.25,.25)
                    self.box(xx,yy,1.36,between(.047,.23),.078,.002,shade(stone,between(.72,1.24)))
            for _ in range(4):
                self.box(x+between(-.37,.37),10.158,between(1.09,1.225),between(.04,.19),.04,.037,'152d49')
            if x%3==1:
                self.box(x,10.137,1.165,.13,.03,.09,'a87d4d','ffd483')
            if x in [-6,-5,-2,1,2,6,10,11,12]:
                for _ in range(12):
                    self.leaves(x+between(-.52,.52),10.19+between(-.08,.13),1.345,between(.75,1.45),.38+day*.51)
                for j in range(2):
                    self.trail(x+between(-.48,.47),10.04,1.25,rand.randrange(3,10))
                for _ in range(3):
                    self.bloom(x+between(-.48,.47),10.23,1.36)
            for _ in range(4):
                self.leaves(x+between(-.5,.5),12.42,1.36,between(.65,1.4),.62)
        for x in range(-8,14,3):
            self.box(x,12.32,1.36,.27,.32,.42,'16314d')
            self.box(x,12.32,1.7,.34,.35,.09,'997552','fad282')
            self.box(x,12.32,1.79,.295,.325,.07,'285876','80c0cc')
            self.box(x,12.32,1.86,.13,.16,.07,'f5ce88','fffadc')
            for i in range(32):
                self.box(x+(i+.5)*3/32,12.32,1.68-.226*sin((i+.5)*pi/32),.097,.035,.036,'183650','4a7988')
            for _ in range(6):
                self.leaves(x+between(-.37,.37),12.,1.36,between(1.,1.7),.75)

    def gate(self,x,side):
        y = 11.4
        for z, w, h, col in [(1.36,1.06,.18,'183253'),(1.54,.94,.22,'244869'),(1.76,.89,.09,'bd8b4c'),
                             (1.85,.85,.18,'193653'),(2.03,.885,.13,'477288'),(2.16,.716,2.95,'122440'),
                             (5.11,.89,.1,'a77544'),(5.21,.85,.16,'274667'),(5.37,1.,.67,'1b3151'),
                             (6.04,1.21,.15,'42637b'),(6.19,1.26,.11,'ad8954'),(6.3,1.37,.28,'204767'),
                             (6.58,.86,3.,'102037')]:
            self.box(x,y,z,w,w,h,col)
        for dx in [-.272,.272]:
            self.box(x+dx,y-.352,2.16,.099,.099,2.95,'203e5d')
            self.box(x+dx,y-.409,2.16,.027,.025,2.95,'415b74')
        for j in range(19):
            self.box(x+side*.31,y-.383,2.16+.154*j,.08,.042,.155,shade('efa86e',.24+.59*exp(-((j-8)/3.6)**2)))
        for i in range(9):
            self.box(x+.1*i*side,y,3.76+.067*i,.125,.15,.092,'254568','497594')
        self.box(x+.61*side,y,4.27,1.21,.16,.081,'142e4a','5e8996')
        self.box(x+1.19*side,y,4.26,.107,.18,.153,'b38757','fdd07f')
        self.box(x+.998*side,y,3.81,.026,.055,.48,'a67352')
        self.lantern(x+.998*side,y,3.388)
        for j in range(6):
            self.trail(x+between(-.54,.54),y-.68,6.636,rand.randrange(3,11),.55)
            self.leaves(x+between(-.44,.44),y-.59,1.544,2.,.47)
        for i in range(13):
            self.trail(x-side*.37+side*i*.155,10.17,7.55,rand.randrange(2,12),.59)
        for j in range(10):
            self.bloom(x+between(-.78,.78),10.58,1.36)

    def build(self):
        self.road()
        self.gate(-6.29,1)
        self.gate(10.05,-1)
        asset = self.finish()
        asset.name = asset.data.name = "TideBridge"
        asset.data.materials[0].name = "BlueHour"
        return asset


def archive(asset):
    # A view through the game's opening camera with only baked pigment.
    mat = asset.data.materials[0]
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    pigment = next(n for n in nodes if n.type == "VERTEX_COLOR")
    emit = nodes.new("ShaderNodeEmission")
    links.new(pigment.outputs["Color"], emit.inputs["Color"])
    links.new(emit.outputs[0], nodes.get("Material Output").inputs[0])
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    scene.cycles.max_bounces = 0
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.resolution_percentage = 100
    scene.render.filter_size = 0.05
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    bpy.ops.object.camera_add(location=(.59, 0, 3.2), rotation=(pi / 2, 0, 0))
    scene.camera = bpy.context.object
    scene.camera.data.sensor_fit = "VERTICAL"
    scene.camera.data.angle = radians(42)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "art/moonwalk.blend"), compress=True)
    if "--preview" in sys.argv:
        scene.render.filepath = str(Path(sys.argv[sys.argv.index("--preview") + 1]).resolve())
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("Run with blender -b")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    model = Causeway().build()
    bpy.ops.export_scene.gltf(
        filepath=str(ROOT / "game/assets/models/moonwalk.glb"),
        export_format="GLB",
        export_vertex_color="ACTIVE",
        export_yup=True,
        export_animations=False,
        export_texcoords=False,
    )
    archive(model)
