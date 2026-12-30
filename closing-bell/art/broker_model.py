"""Rebuild the pocket automaton. Run with blender -b -t 4 -P broker_model.py
Add -- --preview /tmp/portrait.png to render a product photograph as well.
All construction coordinates are in the game's Y-up system. The named pivots
are the only moving parts, with identity rotations in the neutral pose.
"""
import bpy
import bmesh
from math import sin, cos, pi, tau, radians
from mathutils import Vector, Matrix
from pathlib import Path
import sys

folder = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.context.preferences.filepaths.save_version = 0

def to_blender(v,scale_y=.93):
    x,y,z = v
    return Vector((x,-z,y*scale_y))

def color(h):
    v = [int(h[i:i+2],16)/255 for i in (0,2,4)]
    return [x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in v] + [1]

def mat(name,h,metal=0.0,rough=.38):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs['Base Color'].default_value=m.diffuse_color=color(h)
    p.inputs['Roughness'].default_value=m.roughness=rough
    p.inputs['Metallic'].default_value=m.metallic=metal
    return m

ink=mat("Obsidian lacquer","141927",.12,.24)
jet=mat("Onyx","080e18",.1,.23)
tail=mat("Blueblack plumage","182c38",.17,.4)
indigo=mat("Petrol-blue wool","182737",.04,.47)
slate=mat("Silk facing","2e4757",.14,.31)
sheen=mat("Kingfisher blue","436577",.23,.33)
linen=mat("Ivory","ffebb4",.05,.38)
vermilion=mat("Scarlet braid","dc3726",.04,.33)
claret=mat("Garnet","871928",.12,.33)
gold=mat("Gilt brass","ffb437",.54,.26)
light=mat("Burnished rims","ffe08a",.38,.24)
bronze=mat("Bronzed brass","b05b20",.55,.33)
white=mat("Pearl","fff7db",.02,.26)
black=mat("Pupil","050915",.04,.5)

def group(name,p,parent=None):
    o=bpy.data.objects.new(name,None)
    scene.collection.objects.link(o)
    o.empty_display_size=.07
    o.parent=parent
    o.location=to_blender(p)-(origins.get(parent,Vector((0,0,0))))
    origins[o]=to_blender(p)
    return o

origins={}
def mesh(label,vs,fs,m,smooth=True,bevel=None):
    me=bpy.data.meshes.new(label)
    vs=[to_blender(transform@Vector(v))-origins[current] for v in vs]
    me.from_pydata(vs,[],fs)
    o=bpy.data.objects.new(label,me)
    o.parent=current
    scene.collection.objects.link(o)
    o.data.materials.append(m)
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:])
    if bevel:
        bmesh.ops.bevel(bm,geom=bm.edges[:],offset=bevel,segments=2,affect="EDGES",
                        clamp_overlap=True)
    bm.to_mesh(me)
    bm.free()
    me.update()
    for f in me.polygons:
        f.use_smooth=smooth and len(f.vertices)<=4
    return o

def joined(label,rings,m,smooth=True):
    n=len(rings[0])
    l=n*(len(rings)-1)
    fs=[tuple(range(n)),tuple(range(l,l+n))]
    for i in range(0,l,n):
        for j in range(n):
            a=i+j
            b=i+(j+1)%n
            fs.append((a,b,b+n,a+n))
    return mesh(label,[v for ring in rings for v in ring],fs,m,smooth)

def vessel(name,rows,m,n=32):
    rings=[]
    for x,y,z,w,d in rows:
        rings.append([(x+w*cos(i*tau/n),y,z+d*sin(i*tau/n)) for i in range(n)])
    return joined(name,rings,m)

def turn(name,x,z,rows,m,d=1,n=40):
    return vessel(name,[(x,y,z,w,w*d) for y,w in rows],m,n)

def oval(name,p,s,m,n=20,l=10):
    x,y,z=p
    a,b,c=s
    return vessel(name,[(x,y+b*sin(t),z,a*cos(t),c*cos(t))
             for t in [-pi*.497+i*.994*pi/l for i in range(l+1)]],m,n)

def loft(name,path,m,n=16,flat=False):
    """Carve a tapered limb along an arbitrary curve, broad face towards viewer."""
    rings=[]
    pts=[Vector(p[:3]) for p in path]
    for i,pt in enumerate(pts):
        tangent=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
        if flat: tangent=Vector((1,0,0))
        u=Vector((0,0,1)).cross(tangent).normalized()
        v=tangent.cross(u)
        w=path[i][3]
        h=path[i][-1]
        rings.append([pt+w*cos(tau*i/n)*u+h*sin(tau*i/n)*v for i in range(n)])
    return joined(name,rings,m)

def line(points,w,m,n=7):
    return loft('Inlay',[(*p,w) for p in points],m,n)

def plaque(name,path,m,depth=.04,b=.006):
    n=len(path)
    fs=[tuple(range(n)),tuple(range(n,2*n))]
    for j in range(n):
        k=(j+1)%n
        fs.append((j,k,k+n,j+n))
    return mesh(name,path+[(x,y,z-depth) for x,y,z in path],fs,m,False,b)

def brooch(x,y,z,r,m):
    oval("Stud",(x,y,z),(r,r,r*.47),m,14,6)

def rim(label,x,y,z,r,tube,material,n=36,l=8):
    rings=[]
    for i in range(n):
        a=i*tau/n
        rings.append([(x+cos(a)*(r+tube*cos(tau*j/l)),y+sin(a)*(r+tube*cos(tau*j/l)),z+
                      tube*sin(tau*j/l)) for j in range(l)])
    vs=[v for ring in rings for v in ring]
    fs=[]
    for i in range(n):
        for j in range(l):
            a=i*l+j
            b=i*l+(j+1)%l
            fs.append((a,b,(b+l)%len(vs),(a+l)%len(vs)))
    mesh(label,vs,fs,material)

transform=Matrix.Identity(4)
# The bell is turned in three separate sections so the dome can keep
# vibrating after the brass button has returned to its raised position.
bell=group("Bell",(-1.33,0,.04))
current=bell
def spun(name,rows,m):
    return turn(name,-1.33,.04,rows,m,.9,44)
spun("Lacquered foot",[(0,.51),(.015,.54),(.074,.53),(.105,.48),(.119,.36),
        (.136,.33),(.159,.26),(.205,.24),(.23,.19),(.265,.19),(.31,.22),
        (.345,.29),(.36,.41)],ink)
spun("Gold foot",[(.018,.544),(.034,.546),(.046,.54)],gold)
spun("Fine turning",[(.098,.489),(.105,.49),(.114,.45)],light)
spun("Stem",[(.164,.272),(.182,.265),(.22,.2),(.262,.197),(.29,.22),(.31,.223)],bronze)
spun("Rib",[(.177,.27),(.186,.282),(.197,.269)],gold)
spun("Tray",[(.304,.39),(.325,.577),(.345,.635),(.38,.682),(.445,.682),
        (.481,.656),(.505,.62),(.515,.45)],jet)
spun("Gilt",[(.365,.67),(.381,.691),(.392,.69)],bronze)
spun("Brass",[(.442,.685),(.456,.682),(.472,.67)],light)
for i in range(22):
    a=i*tau/22
    oval("Rivet",(-1.33+.681*cos(a),.414,.04+.615*sin(a)),(.016,.016,.016),gold,8,4)
dome=group("Dome",(-1.33,.51,.04),bell)
current=dome
spun("Bowl",[(.522,.585),(.547,.624),(.577,.624),(.599,.586),(.64,.561),
        (.70,.55),(.766,.523),(.83,.48),(.897,.41),(.943,.33),(.976,.243),
        (.998,.15),(1,.074)],gold)
spun("Hammered edge",[(.535,.623),(.552,.642),(.58,.636),(.592,.624)],light)
spun("Milled edge",[(.62,.58),(.633,.578),(.642,.568)],bronze)
spun("Neck",[(.968,.248),(.988,.233),(1.011,.182),(1.018,.124)],bronze)
spun("Neck trim",[(.98,.251),(.991,.25),(1.001,.21)],light)
spun("Bush",[(1,.152),(1.028,.149),(1.046,.126)],ink)
plunger=group("Plunger",(-1.33,1.15,.04),bell)
current=plunger
spun("Valve",[(.957,.062),(1.12,.062)],bronze)
spun("Striker",[(1.104,.127),(1.119,.167),(1.154,.166),(1.174,.143),(1.181,.065)],light)
spun("Striker band",[(1.12,.168),(1.144,.172),(1.147,.168)],ink)

# Thin sprung legs, welted shoes and a bent stance.
current=group("Feet",(.87,0,0))
for x,z in [(.44,.18),(1.25,-.14)]:
    vessel('Brogue',[(x-.13,.023,z,.281,.119),(x-.14,.06,z,.282,.125),
           (x-.14,.097,z,.265,.11),(x-.09,.121,z,.205,.098),
           (x-.018,.165,z,.114,.086),(x,.18,z,.088,.076)],ink,22)
    turn("Welt",x-.14,z,[(.008,.264),(.024,.292),(.045,.29),(.051,.28)],bronze,.455,22)
    turn("Heel",x,z,[(.13,.104),(.159,.1),(.174,.086)],gold,.83,18)
    loft('Knee',[(x,.15,z,.061),(x-.1,.392,z,.055),(x-.1,.446,z,.059),
            (x+.03,.59,z-.025,.062),(x+.103,.787,z-.051,.081)],tail,13)
    turn('Spat',x-.019,z,[(.161,.075),(.223,.062)],linen,1,16)
    brooch(x-.096,.419,z+.041,.034,gold)
    for j in range(2):
        line([(x-.136-j*.05,.139-j*.019,z-.053),(x-.119-j*.05,.145-j*.017,z),
              (x-.136-j*.05,.126-j*.019,z+.056)],.008,light)

body=group('Body',(.967,.69,0))
current=body
# The back sweeps into two pointed tails.
loft("Tail",[(.97,1.07,-.16,.242,.302),(1.46,.88,-.22,.217,.22),
    (1.724,.72,-.258,.175,.169),(2.027,.424,-.293,.013,.013)],tail,14)
loft("Tail",[(1,.95,.036,.222,.15),(1.477,.719,.044,.183,.157),
    (1.747,.382,.061,.008,.008)],indigo,14)
vessel('Cutaway coat',[(.996,.56,0,.462,.234),(.979,.578,0,.552,.303),
    (.94,.68,0,.61,.367),(.89,.818,0,.697,.405),(.86,1.03,0,.855,.493),
    (.85,1.29,-.025,.996,.511),(.84,1.48,-.024,1.016,.496),
    (.813,1.66,0,.922,.453),(.759,1.782,0,.771,.39),
    (.685,1.862,0,.582,.347),(.587,1.899,0,.33,.28)],indigo,32)
# Facings and tie follow the convex front of the tailcoat.
plaque("Shirt",[(.006,1.705,.361),(.266,1.807,.45),(.613,1.842,.464),
    (.626,1.56,.52),(.615,1.178,.569),(.532,.936,.498),(.252,1.27,.476)],linen,.09)
plaque("Shirt collar",[(.071,1.768,.438),(.275,1.818,.51),(.427,1.671,.537),
    (.266,1.543,.53)],white,.05)
plaque("Shirt collar",[(.426,1.68,.549),(.564,1.841,.57),(.719,1.786,.561),
    (.635,1.534,.599)],white,.051)
plaque("Cravat",[(.33,1.693,.562),(.463,1.721,.584),(.508,1.623,.6),(.43,1.559,.598),
    (.371,1.589,.58)],claret,.042)
plaque("Tie",[(.397,1.601,.574),(.463,1.613,.576),(.579,1.26,.603),(.541,1.106,.593),
    (.449,1.266,.594)],vermilion,.061)
plaque("Right lapel",[(.529,.898,.482),(.659,1.433,.576),(.588,1.866,.499),
    (.774,1.818,.455),(.981,1.624,.482),(.825,1.57,.548),(.973,1.512,.494)],slate,.061)
line([(.585,1.858,.519),(.776,1.814,.476),(.973,1.627,.498),(.814,1.573,.559),
      (.964,1.51,.517),(.539,.92,.498)],.01,gold)
plaque("Left lapel",[(.017,1.755,.433),(.266,1.291,.506),(.538,.924,.513),
    (.075,1.303,.407),(.129,1.391,.416),(-.09,1.439,.292)],slate,.067)
line([(.009,1.753,.44),(-.081,1.448,.31),(.143,1.394,.437),(.081,1.302,.428),
       (.525,.929,.518)],.008,gold)
vessel("Collar",[(.388,1.757,.056,.272,.265),(.358,1.855,.035,.307,.309),
         (.339,1.96,.019,.263,.245)],jet)
for j in range(2):
    brooch(.621+j*.24,.753,.371+j*.05,.044,gold)
    brooch(.624+j*.24,.753,.386+j*.05,.024,ink)
line([(1.092,.768,.398),(1.329,.817,.349)],.015,bronze)

# Layered sleeve with carved flights, and a cuff clasp.
wing=group("Wing",(1.22,1.414,.262),body)
current=wing
oval("Upper wing",(1.32,1.265,.25),(.503,.492,.353),tail,22,12)
loft("Forearm",[(-.565,1.417,.272,.149,.124),(-.369,1.355,.381,.144,.172),
      (.17,1.22,.527,.161,.154),(.644,1.131,.56,.189,.161),
      (.978,1.122,.532,.242,.169),(1.23,1.176,.477,.326,.18),
      (1.429,1.19,.427,.292,.18),(1.6,1.222,.339,.183,.151),
      (1.716,1.243,.286,.056,.08)],indigo,22,True)
for i in range(3):
    h=1.442-i*.124
    z=.595+i*.025
    loft("Pinion",[(.888-i*.038,h-.189,z,.024,.012),(1.164,h-.07,z,.083,.043),
        (1.391,h+.033,z-.038,.08,.044),(1.604,h+.042,z-.147,.051,.033),
        (1.743,h+.012,z-.267,.006,.007)],slate if i==0 else tail,12,True)
    line([(1.06,h-.11,z+.047),(1.247,h-.014,z+.05),(1.415,h+.045,z+.004),
         (1.548,h+.064,z-.072)],.006,sheen)
loft("Sleeve trim",[(-.501,1.411,.296,.162,.147),(-.449,1.391,.32,.164,.159)],gold,18)
loft("Fold", [(-.676,1.461,.227,.144,.119),(-.606,1.445,.254,.146,.139),
      (-.491,1.398,.308,.146,.144)],white,18)
brooch(-.588,1.441,.395,.047,gold)
brooch(-.588,1.441,.409,.027,ink)
for j in range(3):
    brooch(-.351+j*.124,1.345-j*.032,.553+j*.039,.033,light)
# Leading flight touches the striker; the second and third fingers tuck underneath.
loft("Strike finger",[(-1.348,1.335,.039,.009,.014),(-1.302,1.437,.039,.051,.068),
    (-1.192,1.524,.068,.062,.086),(-1.013,1.55,.093,.071,.112),
    (-.789,1.506,.148,.096,.116),(-.602,1.43,.263,.09,.083)],tail,14,True)
line([(-1.338,1.359,.054),(-1.273,1.482,.101),(-1.093,1.594,.133),
      (-.888,1.578,.188),(-.729,1.535,.234)],.009,light)
for k in range(2):
    x=-1.206+k*.14
    y=1.367-k*.046
    z=.139+k*.092
    loft("Digit",[(x,y,z,.008,.009),(x+.068,y+.084,z,.052,.047),
       (x+.18,y+.111,z+.013,.071,.055),(x+.31,y+.119,z+.037,.088,.075),
       (-.643,1.434,.26,.079,.065)],indigo if k==0 else slate,14,True)
loft("Red ring",[(-.971,1.532,.12,.083,.128),(-.917,1.522,.133,.09,.131)],vermilion,16,True)

head=group("Head",(.374,1.81,.07),body)
current=head
oval("Cheeks",(.285,2.039,.03),(.516,.379,.392),tail,28,16)
for k in range(3):
    y=2.211-k*.154
    loft("Hackle",[(.378,y-.01,.114,.151,.185),(.655,y,.102,.14,.136),
         (.784,y-.032,.084,.084,.091),(.944-.014*k,y-.168,.061,.008,.009)],indigo if k!=1 else tail,14,True)
    loft("Temple",[(.344,y,.337,.01,.012),(.522,y-.013,.332,.067,.039),
          (.712,y-.063,.262,.046,.04),(.85,y-.129,.181,.009,.009)],slate,12,True)
# Two mandibles and their curved cutting edge.
loft("Bill",[(-1.068,1.811,.047,.003,.004),(-1.013,1.901,.045,.043,.041),
       (-.896,2,.038,.066,.087),(-.713,2.063,.04,.093,.129),
       (-.54,2.096,.046,.12,.157),(-.371,2.108,.048,.134,.19),
       (-.205,2.101,.063,.14,.218),(-.069,2.083,.061,.115,.182)],ink,20,True)
line([(-1.055,1.831,.064),(-.977,1.933,.101),(-.854,2.009,.147),
      (-.664,2.063,.186),(-.421,2.081,.235),(-.235,2.066,.285),(-.14,2.063,.283)],.012,light)
line([(-1.01,1.917,.041),(-.891,2.042,.053),(-.744,2.132,.054),
      (-.56,2.19,.068),(-.377,2.233,.079),(-.25,2.238,.071)],.014,sheen)
oval("Nostril",(-.326,2.164,.219),(.057,.024,.017),black,16,7)
beak=group("Beak",(-.084,1.981,.056),head)
current=beak
loft("Mandible",[(-.88,1.97,.037,.007,.016),(-.606,1.956,.032,.039,.104),
      (-.389,1.939,.055,.07,.138),(-.248,1.935,.061,.078,.154),
      (-.078,2.001,.058,.062,.114)],jet,18,True)
line([(-.645,1.961,.143),(-.475,1.979,.182),(-.288,1.984,.216),(-.196,2.006,.23)],.012,vermilion)
current=head
# Bespoke monocle, including a raised rim, chain, inset onyx and brow.
ex,ey=.089,2.059
brooch(ex,ey,.334,.236,jet)
rim("Brass monocle",ex,ey,.442,.213,.026,gold)
rim("Bright cut",ex,ey,.46,.201,.0075,light)
rim("Bezel",ex,ey,.417,.19,.018,bronze)
brooch(.306,2.02,.43,.043,light)
chain=[(.305,2.004,.447),(.351,1.923,.432),(.418,1.895,.439),
      (.49,1.882,.419),(.573,1.881,.391),(.64,1.909,.33),(.706,1.985,.289)]
line(chain,.011,gold)
for t in chain:
    oval('Chain link',t,(.021,.021,.021),light,8,5)
eye=group("Eye",(ex,ey,.45),head)
current=eye
oval("Eyeball",(ex,ey,.423),(.167,.157,.058),white,26,13)
brooch(.049,2.045,.472,.106,vermilion)
brooch(.034,2.043,.51,.069,black)
brooch(.013,2.078,.537,.023,white)
brooch(.072,2.015,.541,.011,light)
# Cocked eyebrow gives the broker a watchful expression at card-table size.
loft('Brow',[(-.116,2.127,.466,.011,.006),(-.015,2.137,.485,.042,.044),
    (.088,2.165,.492,.055,.038),(.202,2.215,.46,.045,.04),
    (.27,2.268,.418,.007,.011)],indigo,16,True)

hat=group("Hat",(.311,2.304,.018),head)
current=hat
transform=Matrix.Translation((.311,2.304,.018)) @ Matrix.Rotation(-.158,4,'Z') @ Matrix.Rotation(-.09,4,'X')
turn("Brim",0,0,[(-.035,.568),(-.024,.642),(-.012,.667),(.016,.656),(.029,.52)],jet,.78)
turn("Brim piping",0,0,[(-.015,.66),(-.009,.669),(.003,.666)],light,.78)
turn("Crown",0,0,[(0,.399),(.062,.398),(.138,.392),(.268,.414),(.371,.454),
      (.395,.444),(.401,.388),(.397,.344)],ink,.85)
turn("Grosgrain",0,0,[(.037,.407),(.049,.413),(.128,.407),(.144,.401)],vermilion,.85)
turn("Satin",0,0,[(.136,.41),(.145,.409),(.15,.4)],claret,.85)
turn("Top edge",0,0,[(.363,.455),(.379,.456),(.386,.454)],gold,.85)
turn("Top satin",0,0,[(.396,.412),(.405,.396),(.408,.286),(.407,.008)],tail,.85)
brooch(.203,.092,.301,.063,gold)
brooch(.204,.092,.321,.046,bronze)
brooch(.205,.101,.336,.028,light)
transform=Matrix.Identity(4)

# Studio lights & camera are kept in the editable scene, never exported.
world=bpy.data.worlds.new("Studio")
scene.world=world
world.use_nodes=True
world.node_tree.nodes['Background'].inputs[0].default_value=(.055,.115,.136,1)
world.node_tree.nodes['Background'].inputs[1].default_value=.8
def aim(o,p,target=(0,1.28,0)):
    o.location=to_blender(p,1.0)
    o.rotation_euler=(to_blender(target,1.0)-o.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=bpy.context.object
cam.data.type='ORTHO'
cam.data.ortho_scale=4.56
aim(cam,(0,1.205+9*sin(radians(14)),9*cos(radians(14))),target=(0,1.205,0))
scene.camera=cam
def lamp(p,power,size,col):
    bpy.ops.object.light_add(type='AREA')
    o=bpy.context.object
    o.data.energy=power
    o.data.shape='DISK'
    o.data.size=size
    o.data.color=col
    aim(o,p)
lamp((-3.5,6,3.2),600,3.3,(1,.871,.71))
lamp((3.5,2,2.5),268,2.5,(.58,.84,1))
lamp((1,4.5,-3),635,2.9,(1,.659,.38))
lamp((-4,1.4,-2),314,2.2,(.59,.82,1))
scene.render.engine='CYCLES'
scene.cycles.device='CPU'
scene.cycles.samples=7
scene.cycles.use_denoising=True
scene.view_settings.view_transform='AgX'
scene.render.resolution_x=990
scene.render.resolution_y=660
scene.render.resolution_percentage=100

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='MATERIAL'
            space.shading.light='STUDIO'
            space.overlay.show_overlays=False
            space.region_3d.view_perspective='CAMERA'
            space.region_3d.view_camera_zoom=15
            space.region_3d.view_distance=5
            space.region_3d.view_location=(0,0,1.22)
bpy.ops.object.select_all(action='DESELECT')

# Join rigid parts by pivot for a compact GLB while keeping the editable source.
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=str(folder/"broker.blend"),compress=True)
for g in origins:
    parts=[o for o in g.children if o.type=="MESH"]
    if not parts: continue
    bpy.ops.object.select_all(action='DESELECT')
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active=parts[0]
    bpy.ops.object.join()
    o=bpy.context.object
    o.name=g.name+"Carving"
    o.data.name=o.name
bpy.context.view_layer.update()
pts=[]
for o in scene.objects:
    if o.type!="MESH": continue
    for v in o.data.vertices:
        x,y,z=o.matrix_world@v.co
        pts.append((x,z,-y,z*cos(radians(14))+y*sin(radians(14))))
print("xyz and projected y extents:",[(round(min(xs),3),round(max(xs),3)) for xs in zip(*pts)])
dest=folder.parent/'game/models/broker.glb'
dest.parent.mkdir(exist_ok=True,parents=True)
bpy.ops.export_scene.gltf(filepath=str(dest),export_format='GLB',export_yup=True,export_animations=False,
                           export_materials='EXPORT',export_cameras=False,export_lights=False)

if '--preview' in sys.argv:
    if '--angle' in sys.argv:
        yaw=radians(float(sys.argv[sys.argv.index('--angle')+1]))
        aim(cam,(9*sin(yaw),1.205+9*sin(radians(14)),9*cos(yaw)*cos(radians(14))),target=(0,1.205,0))
    if '--strike' in sys.argv:
        wing.rotation_euler.y=-.078
        plunger.location.z-=.047
    scene.render.filepath=sys.argv[sys.argv.index('--preview')+1]
    bpy.ops.render.render(write_still=True)
