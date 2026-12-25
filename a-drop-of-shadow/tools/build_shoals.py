"""Generate ten single-surface tidepool vignettes, one per island.

blender -b --factory-startup --python-exit-code 1 -P tools/build_shoals.py -- --study /tmp/shoals.png

Artist coordinates are metres with +Z up. Exported GLBs use Godot's +Y up,
linear vertex pigments and a seabed origin. No material slots or collision.
"""
import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[1] / 'game/assets/models/shoals'
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
paint = bpy.data.materials.new('Tidepool pigments')
tree = paint.node_tree
node = tree.nodes.new('ShaderNodeVertexColor')
node.layer_name = 'Pigment'
tree.links.new(node.outputs['Color'], tree.nodes.get('Principled BSDF').inputs['Base Color'])
cos, sin, tau = math.cos, math.sin, math.tau
ink, slate, stone, marine = '192949', '284165', '395979', '215967'
bronze, gold = '885949', 'C08D55'
vertices, faces, colors = [], [], []


def dye(hex_code, light):
    return tuple(((b / 255 + .055) / 1.055) ** 2.4 * light for b in bytes.fromhex(hex_code)) + (1.,)


def loft(rings, pigment):
    """Stitch counterclockwise cross sections. Dark roots read below water."""
    start, n = len(vertices), len(rings[0])
    faces.append(tuple(reversed(range(start, start + n))))
    for j, ring in enumerate(rings):
        offset = len(vertices)
        vertices.extend(ring)
        colors.extend(dye(pigment, .48 + .52 * j / (len(rings) - 1)) * n)
        if j:
            for i in range(n):
                a, b = offset+i, offset+(i+1) % n
                faces.append((a-n, b-n, b, a))
    faces.append(tuple(range(offset, offset+n)))


def cut(x, y, z, w, d, h, c, angle=0., n=4, lean=(0., 0.), tip=1., bevel=False):
    """Angular blocks, tumbled stones and bent crystal prisms."""
    xy = [(-1,-1), (1,-1), (1,1), (-1,1)] if n == 4 else [
        (cos(i*tau/n), sin(i*tau/n)) for i in range(n)]
    ca, sa = cos(angle), sin(angle)
    outline = [((a*w*ca-b*d*sa)*.5, (a*w*sa+b*d*ca)*.5) for a, b in xy]
    profile = [(0., .86), (.68, 1.), (1., tip)] if bevel else [(0., 1.), (1., tip)]
    loft([[(x+a*s+lean[0]*f, y+b*s+lean[1]*f, z+h*f) for a, b in outline]
          for f, s in profile], c)


def rock(x, y, width, h, c=slate, angle=0.):
    cut(x, y, 0, width, width*.76, h, c, angle, 7, (width*.075, width*.04), .69, True)


def stick(a, b, width, c, taper=1.):
    a, b = Vector(a), Vector(b)
    axis = (b-a).normalized()
    cross = Vector((0,0,1)) if abs(axis.z) < .96 else Vector((1,0,0))
    u = axis.cross(cross).normalized() * width * .5
    v = axis.cross(u)
    loft([[p + s*offset for offset in (u+v, v-u, -u-v, u-v)]
          for p, s in [(a, 1.), (b, taper)]], c)


def frond(x, y, height, c, bud):
    for i, bend in enumerate([-.83, -.35, .14, .67]):
        h = height*(1.-abs(bend)*.5)
        a = (x+bend*.04, y+.055*(i%2), .02)
        b = (x+bend*.15, y+.045*(i%2), h*.59)
        t = (x+bend*.23-.05, y-.073*(i%2), h)
        stick(a, b, .061, c)
        stick(b, t, .058, bud, .55)


def scallop():
    # A nacre fan grows from the hinge behind a single pearl.
    rock(-.22, .12, .89, .16)
    rock(.33, .18, .61, .12, marine)
    rock(.64, .04, .34, .09, stone)
    for i in range(-4, 5):
        a = i*.29
        tip = (.08+.43*sin(a), -.17+.38*cos(a), .23+.15*cos(a))
        stick((.08, -.23, .07), tip, .046, ['357D88', '57A7A3'][i%2], 2.4)
    cut(.08, -.19, .04, .54, .34, .09, '347684', n=9, tip=.86)
    cut(.08, -.23, .11, .178, .178, .16, 'A5DCCD', n=8, tip=.51, bevel=True)
    frond(-.48, .09, .48, '266971', '4BB8A2')
    frond(.48, .2, .27, '266971', '58AAA6')
    rock(-.55, -.24, .23, .06, marine)


def antlers():
    # Broken ochre stair curling around a staghorn coral.
    rock(-.24, .13, .81, .17)
    rock(.37, .07, .59, .17, ink)
    rock(.55, -.13, .42, .12, slate)
    for i in range(4):
        cut(-.58+i*.132, -.09+i*.09, 0, .19, .51-i*.041, .09+i*.061,
            ['595064', '745669'][i%2], -.26+.045*i)
    def twig(a,b,c=bronze):
        stick(a,b,.061,c,.88)
    twig((.34,.04,.07),(.2,.04,.36))
    twig((.22,.04,.32),(.24,.04,.47),'C67152')
    twig((.21,.04,.3),(.08,.03,.34))
    twig((.08,.03,.32),(.04,.03,.44),'B96550')
    twig((.29,.04,.19),(.49,.1,.29))
    twig((.47,.1,.26),(.45,.1,.42),'D38156')
    twig((.47,.1,.26),(.61,.14,.34),'B96550')
    twig((.59,.14,.32),(.64,.14,.42),'D38156')
    frond(.03, -.26, .23, marine, '627884')


def ammonite():
    rock(-.19, .11, .91, .134, ink)
    rock(.48, .13, .51, .23, slate)
    rock(-.51, -.19, .54, .103, stone)
    cut(-.07, .045, .033, .73, .66, .15, '3B3963', n=12, tip=.87, bevel=True)
    for i in range(20):
        a = i*.55
        r = .425-.019*i
        cut(-.07+r*cos(a), .045+r*sin(a), .126, .18-.005*i, r*.56+.01,
            .111+i*.007, ['65598C','816EAE','574D88'][i%3], a, tip=.85)
    cut(-.07, .045, .176, .142, .142, .212, 'B49ADB', n=6, tip=.44, bevel=True)
    frond(-.57, .11, .47, '3F477B', '887BB2')
    frond(.53, .015, .32, '3B456D', '697AAD')


def arch():
    rock(-.39, .02, .77, .119, ink)
    rock(.06, .27, .66, .15)
    rock(.54, -.17, .53, .085, marine)
    for x in [-.46,.072]:
        cut(x, .04, 0, .22, .24, .16, stone, -.08)
        cut(x, .04, .12, .137, .15, .253, slate, lean=(.054,.05))
        cut(x+.048, .08, .292, .162, .185, .044, bronze)
        cut(x+.05, .09, .33, .192, .214, .041, gold)
    cut(-.145,.09,.367,.87,.242,.086,'526074',tip=.89)
    cut(-.145,.09,.452,.65,.198,.032,bronze)
    cut(-.145,-.035,.364,.084,.06,.09,gold)
    cut(-.145,.09,.482,.122,.122,.015,gold,.785)
    for x in [-.422,.132]:
        cut(x,.09,.481,.038,.188,.013,gold)
    cut(.37,-.17,.047,.51,.151,.09,'546877',-.59)
    cut(.54,-.29,.134,.087,.159,.027,gold,-.59)
    frond(.39,.12,.34,'6D6353','BF9250')
    frond(-.61,-.21,.26,marine,'B68646')


def harbor():
    # Anchor flukes, a bronze eye and the last two bollards of the pier.
    rock(.32,.14,.81,.135)
    rock(-.23,-.04,.78,.16,ink)
    rock(-.49,.21,.48,.095,marine)
    for x,y,h in [(.4,.19,.46),(.59,.03,.285)]:
        cut(x,y,0,.178,.178,h,'605365',n=8)
        cut(x,y,h-.111,.192,.192,.047,'7798A1',n=8)
        cut(x,y,h,.135,.135,.011,'806B67',n=8)
    a=(-.46,-.24,.14)
    b=(.108,.163,.258)
    stick(a,b,.085,'598197')
    stick((-.147,.31,.222),(.186,-.151,.222),.071,'85ADB0')
    for p,q in [((-.635,.043,.127),(-.56,.183,.165)),((-.128,-.342,.127),(.019,-.288,.165))]:
        stick(a,p,.085,'427287')
        stick(p,q,.105,'79A7AD',.17)
    for i in range(8):
        t = i*tau/8
        cut(.174+.089*cos(t),.212+.089*sin(t),.235,.042,.081,.056,'81A6B6',t)
    frond(-.46,.23,.28,marine,'438C9F')


def lilies():
    rock(-.26,.1,.78,.125,'33355C')
    rock(.37,.025,.77,.143,ink)
    def flower(x,y,s):
        cut(x,y,.06,.75*s,.61*s,.097,'36626E',n=9,tip=1.06)
        for i in range(8):
            a = i*tau/8
            stick((x,y,.138),(x+.26*s*cos(a),y+.26*s*sin(a),.136+.135*s),.071*s,
                  ['945782','AC6698'][i%2],1.58)
        for i in range(5):
            a = (i+.15)*tau/5
            stick((x,y,.155),(x+.133*s*cos(a),y+.133*s*sin(a),.155+.224*s),
                  .102*s, 'C786AB',.59)
        cut(x,y,.13,.114*s,.114*s,.195*s,'F0B578',n=6)
    flower(-.26,.12,1.15)
    flower(.37,-.095,.82)
    frond(.6,.185,.35,'574371','985C91')
    rock(.07,-.296,.29,.072,marine)
    rock(-.645,-.176,.308,.089,stone)


def sponges():
    rock(.21,.02,.89,.17,'303865')
    rock(-.46,.13,.62,.12,ink)
    rock(-.342,-.321,.342,.106,'4D6D93')
    for i,(x,y,w,h) in enumerate([(-.42,.1,.252,.406),(-.237,.21,.21,.32),(-.162,-.078,.26,.48),
                                   (.075,.09,.196,.405),(.142,-.118,.158,.302),(.444,-.131,.214,.258)]):
        cut(x,y,0,w*.71,w*.71,h,'3A577C' if i%2 else '575B9D',n=8,tip=1.22)
        cut(x,y,h-.052,w,w,.052,'68C7CF' if i%2 else '9584BF',n=8)
        cut(x,y,h,w*.64,w*.64,.003,ink,n=8)
    frond(.482,.183,.46,'31607E','62C5C6')
    frond(-.545,-.175,.32,'4F4E89','788BCA')


def compass():
    rock(-.29,-.024,.81,.13)
    rock(.32,.16,.79,.185,'3A395C')
    rock(-.565,.226,.45,.12,ink)
    cut(.046,.041,.07,.83,.83,.139,'2E385E',n=16,tip=.93,bevel=True)
    for i in range(16):
        a = i*tau/16
        if i not in [1,2,7,13]:
            cut(.046+.36*cos(a),.041+.36*sin(a),.185,.049,.139,.063,bronze,a)
        if i%2==0:
            r = .331 if i%4 else .192
            stick((.046,.041,.256),(.046+r*cos(a),.041+r*sin(a),.226),.106,
                  'B58355' if i%4 else '75656E',.075)
    cut(.046,.041,.274,.121,.121,.079,'F2C27C',.78,tip=.59)
    frond(-.547,.067,.44,'474572','9679AA')
    frond(.565,-.096,.29,'73565B','B88852')
    rock(-.405,-.32,.234,.077,'484C75')


def crag():
    for i,(x,y,w,h) in enumerate([(-.61,.028,.339,.24),(-.39,.234,.43,.398),(-.201,-.096,.407,.19),
                                   (-.042,.214,.34,.489),(.252,.128,.456,.296),(.585,.048,.374,.182)]):
        cut(x,y,0,w,w,h-.095,ink,n=6)
        cut(x,y,h-.095,w,w,.031,'B05343' if i%2 else '8E4341',n=6)
        cut(x,y,h-.064,w,w,.064,'493D54',n=6,tip=.88)
    rock(.14,-.208,.649,.091,slate)
    cut(.16,-.243,.072,.243,.18,.123,'A6514A',n=8,tip=.77,bevel=True)
    for s in [-1,1]:
        x = .16+s*.179
        stick((.16+s*.073,-.243,.165),(x,-.32,.207),.039,bronze)
        cut(x,-.321,.186,.114,.111,.088,'CE6847',n=6,tip=.65)
        for i in range(3):
            stick((.16,-.306+i*.044,.112),(.16+s*.154,-.349+i*.061,.079),.026,'984B4A')
    rock(-.505,-.237,.317,.077,'633B50')


def frost():
    rock(-.289,.118,.951,.131,slate)
    rock(.391,.037,.832,.155,'343B6B')
    rock(-.466,-.211,.499,.081,stone)
    for i,(x,y,h,s) in enumerate([(-.499,.053,.312,-.19),(-.304,.153,.468,-.124),(-.103,-.147,.29,-.092),
                                   (.034,.205,.487,.035),(.221,.052,.416,.152),(.401,.059,.319,.257),(.338,-.172,.201,.173)]):
        c = ['446C95','6686B3','6CA4B9'][i%3]
        cut(x,y,.04,.238,.186,h-.04,c,i*.41,5,(s,0.),.164,True)
        cut(x+s*.815,y,h*.824,.166,.133,h*.187,'98C5D8',i*.41,5,(s*.185,0.),.244)
    frond(-.094,-.282,.219,'515183','809BC9')
    frond(.55,.197,.3,'44507C','7D8BBC')


for index, build in enumerate([scallop, antlers, ammonite, arch, harbor,
                               lilies, sponges, compass, crag, frost]):
    vertices.clear()
    faces.clear()
    colors.clear()
    build()
    name = f'shore_{index:02d}'
    # Fit the placement envelope without stretching the reef's silhouettes.
    left, back, floor = map(min, zip(*vertices))
    right, front, peak = map(max, zip(*vertices))
    scale = min(1., 1.96/(right-left), 1.15/(front-back), .5/(peak-floor))
    points = [((x-(left+right)/2)*scale, (y-(back+front)/2)*scale,
               (z-floor)*scale) for x,y,z in vertices]
    mesh = bpy.data.meshes.new(build.__name__)
    mesh.from_pydata(points, [], faces)
    assert not mesh.validate()
    tint = mesh.color_attributes.new(name='Pigment', type='FLOAT_COLOR', domain='POINT')
    tint.data.foreach_set('color', colors)
    mesh.materials.append(paint)
    model = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(model)
    bpy.ops.object.select_all(action='DESELECT')
    model.select_set(True)
    bpy.context.view_layer.objects.active = model
    bpy.context.view_layer.update()
    assert model.dimensions.x >= 1.3 and model.dimensions.y >= .8 and model.dimensions.z <= .501
    print(name, tuple(model.dimensions), len(mesh.loop_triangles))
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + '.glb')), export_format='GLB',
                              use_selection=True, export_yup=True, export_materials='NONE',
                              export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True)
    model.location = (2.05*(index%5-2), .92-1.84*(index//5), 0)

if '--study' in sys.argv:
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 6
    scene.cycles.use_denoising = False
    scene.render.threads_mode = 'FIXED'
    scene.render.threads = 4
    scene.render.resolution_x = 1800
    scene.render.resolution_y = 590
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Tide")
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.015,.042,.084,1.)
    bpy.ops.object.camera_add(location=(0,-6,8))
    camera = scene.camera = bpy.context.object
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = 10.3
    camera.rotation_euler = (-camera.location).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.light_add(type='SUN', location=(-2,-3,5))
    sun = bpy.context.object
    sun.data.energy = 5
    sun.rotation_euler = (-sun.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath = sys.argv[sys.argv.index('--study')+1]
    bpy.ops.render.render(write_still=True)
