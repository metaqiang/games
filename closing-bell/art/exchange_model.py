"""Closing Bell • five-lane mechanical quotation board.

Regenerate with Blender 5:
    blender -b --factory-startup -P closing-bell/art/exchange_model.py
Optional contact render: add "-- --proof /tmp/board.png".
Coordinates below match the game's display: X right, Y up, Z toward the
player.  The axes are converted just once when the mesh enters Blender.
"""
import argparse
from math import pi, cos, sin, radians, hypot
from pathlib import Path
import sys
import bpy
import numpy as np
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

DIR = Path(__file__).resolve().parent
OUT = DIR.parent / "game" / "models"
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
shop = bpy.data.collections.new("The exchange")
scene.collection.children.link(shop)
rng = np.random.default_rng(4716)

def color(hex_code):
    return tuple((int(hex_code[i:i+2],16)/255.0)**2.2 for i in (0,2,4))+(1.0,)

def texture(name, base, kind):
    """Generate baked pigment and wear maps. No external image links."""
    w, h = 1024, 448
    y, x = np.mgrid[0:h,0:w]
    def clouds(sx,sy):
        # Bilinearly interpolate a low-resolution random field.
        a,b = x/sx, y/sy
        i,j = a.astype(int),b.astype(int)
        f,g = a-i,b-j
        f,g = f*f*(3-2*f),g*g*(3-2*g)
        values = rng.normal(size=(int(h/sy)+3,int(w/sx)+3))
        return ((1-f)*(values[j,i]*(1-g)+values[j+1,i]*g) +
                f*(values[j,i+1]*(1-g)+values[j+1,i+1]*g))
    dust = rng.normal(size=x.shape)
    if kind=='grain':
        p = y*0.48+0.6*np.sin(x*0.024)+2.8*clouds(200,74)+.39*clouds(74,18)
        flecks = np.exp(-np.square(np.sin(p)*4))
        pigment = 1.0 + .075*dust+.15*clouds(75,10)+.12*clouds(27,1.2)+.24*np.sin(p)-.23*flecks
    elif kind=='brushed':
        pigment = 1.0+.05*dust+.09*clouds(50,48)+.10*clouds(14,.96)+.07*clouds(6,6)
        pigment += .15*np.sin(x*.017+y*.006)
    else:
        # Darken the edges of each enamel cell below the machined dividers.
        u = x/1024*10.4-5.2
        v = y/448*4.4-2.2
        shade = np.exp(-np.square((np.abs(u)%2-1)*7.0))
        rim = np.exp(-np.square((np.abs(v)-1.68)*6))
        pigment = .94+.065*dust+.078*clouds(66,30)+.044*clouds(5,6)-.28*shade-.31*rim
        pigment += .085*np.cos(2*pi*u)*(.5+.5*np.sin(v*2.5))
    data = np.ones((h,w,4),dtype=np.float32)
    data[:,:,:3] = np.clip(pigment[:,:,None]**.5*np.array([int(base[i:i+2],16)/255 for i in (0,2,4)]),0,1)
    image = bpy.data.images.new(name,width=w,height=h,alpha=False,float_buffer=False)
    image.pixels.foreach_set(data.ravel())
    image.pack()
    return image

materials={}
def mat(name,h,m=0,r=.5,pattern='',light=None):
    a = bpy.data.materials.new(name)
    a.diffuse_color = color(h)
    a.use_nodes = True
    shader=a.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=color(h)
    shader.inputs['Metallic'].default_value=m
    shader.inputs['Roughness'].default_value=r
    if light:
        shader.inputs["Emission Color"].default_value=color(light[0])
        shader.inputs["Emission Strength"].default_value=light[1]
    if pattern:
        node = a.node_tree.nodes.new('ShaderNodeTexImage')
        node.location=(-360,260)
        node.image=texture(name+' pigment',h,pattern)
        a.node_tree.links.new(node.outputs['Color'],shader.inputs['Base Color'])
    materials[name]=a
    return name

WOOD=mat('Oiled walnut','9B4426',.05,.37,'grain')
LIP=mat('Stained end grain','411C18',.07,.43)
METAL=mat('Machined brass','CA8642',.52,.31,'brushed')
GILT=mat('Polished edges','FFCF78',.53,.24)
OXIDE=mat('Antique bronze','684128',.58,.41)
INK=mat('Ebonite','101820',.16,.46)
FIELD=mat('Huntsman enamel','164048',.17,.48,'enamel')
SLOT=mat('Shutter recess','06161D',.08,.61)
TRACK=mat('Gunmetal','30515A',.50,.34)
SCALE=mat('Patinated scale','799288',.35,.56)
AMBER=mat('Hearth glass','FFAC33',.15,.25,light=('FF8608',1.4))
CREAM=mat('Filament','FFF1BD',.15,.24,light=('FFD26A',2.0))

def space(x,y,z): return (x,-z,y)

# Group by finish, rather than emit hundreds of objects into the game's scene.
class Batch:
    def __init__(self,name,material,pivot=(0,0,0)):
        self.name,self.material,self.pivot=name,material,pivot
        self.vertices,self.faces=[],[]
    def ring(self,path,z):
        n=len(self.vertices)
        self.vertices.extend((x,y,z) for x,y in path)
        return list(range(n,n+len(path)))
    def wall(self,p,q):
        for i in range(len(p)):
            j=(i+1)%len(p)
            self.faces.append((p[i],p[j],q[j],q[i]))
    def face(self,path,indices,reverse=False):
        if len(path)==4:
            self.faces.append(indices[::-1] if reverse else indices)
            return
        for tri in tessellate_polygon([[Vector((x,y)) for x,y in path]]):
            face=[indices[k] for k in tri]
            a,b,c=[self.vertices[i] for i in face]
            if ((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])<0)!=reverse:
                face.reverse()
            self.faces.append(face)
    def solid(self,rings,back=False):
        previous=None
        for path,z in rings:
            indices=self.ring(path,z)
            if previous is not None: self.wall(previous,indices)
            elif back: self.face(path,indices,True)
            previous=indices
        self.face(path,indices)
    def band(self,rings):
        previous=None
        for path,z in rings:
            indices=self.ring(path,z)
            if previous is not None: self.wall(previous,indices)
            previous=indices
    def build(self):
        if not self.faces: return
        mesh=bpy.data.meshes.new(self.name)
        p,q,r=self.pivot
        mesh.from_pydata([space(x-p,y-q,z-r) for x,y,z in self.vertices],[],self.faces)
        mesh.update()
        if self.material in (METAL,WOOD,FIELD):
            coords=mesh.uv_layers.new(name='Finish')
            for corner in mesh.loops:
                x,y,z=self.vertices[corner.vertex_index]
                coords.data[corner.index].uv=(.5+(x+z*.35)/10.4,.5+(y+z*.4)/4.4)
        obj=bpy.data.objects.new(self.name,mesh)
        obj.location=space(*self.pivot)
        mesh.materials.append(materials[self.material])
        shop.objects.link(obj)
        obj.select_set(True)

batches={k:Batch(k,k) for k in materials}
def batch(m): return m if isinstance(m,Batch) else batches[m]

def cut(x,y,w,h,c):
    a,b=w/2,h/2
    c=min(c,a*.95,b*.95)
    if c==0:return [(x-a,y-b),(x+a,y-b),(x+a,y+b),(x-a,y+b)]
    return [(x+u,y+v) for u,v in ((-a+c,-b),(a-c,-b),(a,-b+c),(a,b-c),
            (a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c))]

def block(m,x,y,w,h,front,depth=.015,c=.0,bev=.0,back=False):
    path=cut(x,y,w,h,c)
    rings=[(path,front-depth)]
    if bev>0:
        rings.extend([(path,front-bev),(cut(x,y,w-2*bev,h-2*bev,max(.0001,c-.59*bev) if c else 0),front)])
    else:rings.append((path,front))
    batch(m).solid(rings,back)

def frame(m,w,h,c,z,width,depth,bev):
    def edge(b): return cut(0,0,w-b*2,h-b*2,c-.59*b)
    batch(m).band([(edge(0),z-depth),(edge(0),z-bev),(edge(bev),z),
                   (edge(width-bev),z),(edge(width),z-bev),(edge(width),z-depth)])

def cap(m,path,z,t=.01):
    area=sum(b[1]*a[0]-b[0]*a[1] for a,b in zip(path,path[1:]+path[:1]))
    if area<0:path=path[::-1]
    batch(m).solid([(path,z-t),(path,z)])

def line(m,x1,y1,x2,y2,width,z):
    a,b=x2-x1,y2-y1
    k=width*.5/hypot(a,b)
    dx,dy=-b*k,a*k
    path=[(x1-dx,y1-dy),(x2-dx,y2-dy),(x2+dx,y2+dy),(x1+dx,y1+dy)]
    ix=batch(m).ring(path,z)
    batch(m).face(path,ix)

def disc(m,x,y,section,n=16):
    circles=[([(x+r*cos(i*2*pi/n),y+r*sin(i*2*pi/n)) for i in range(n)],z) for r,z in section]
    batch(m).solid(circles)

def screw(x,y,z,r,angle):
    disc(INK,x,y,[(r*1.25,z),(r*1.25,z+.008)],12)
    disc(METAL,x,y,[(r,z+.005),(r,z+.02),(.77*r,z+.034)],12)
    a,b=.62*r*cos(angle),.62*r*sin(angle)
    line(INK,x-a,y-b,x+a,y+b,r*.31,z+.035)

# Laminated case. The veneers project just far enough to catch the key light.
block(INK,0,0,9.84,3.87,-.26,.102,.22,.03,True)
block(LIP,0,0,10,4,-.205,.117,.19,.039,True)
block(METAL,0,0,9.99,3.99,-.19,.045,.185,.012)
block(WOOD,0,0,9.98,3.98,.065,.267,.19,.04)
frame(OXIDE,9.94,3.94,.174,.077,.049,.024,.008)
frame(GILT,9.91,3.91,.165,.084,.013,.017,.003)
block(INK,0,0,9.62,3.56,.069,.025,.138,.009)
frame(METAL,9.64,3.58,.142,.109,.058,.052,.014)
frame(GILT,9.555,3.495,.116,.107,.016,.026,.004)
frame(OXIDE,9.53,3.47,.120,.084,.065,.098,.014)
frame(INK,9.432,3.374,.094,.059,.042,.070,.012)
# Cut away the timber face inside the bezel. The black liner is a ring too.
for m in [WOOD,INK]:
    section=batches[m]
    # Remove only coplanar triangles of the positive-Z face.
    z=.065 if m==WOOD else .069
    section.faces=[face for face in section.faces if not all(abs(section.vertices[i][2]-z)<.0001 for i in face)]
    outer=cut(0,0,9.90,3.90,.1664) if m==WOOD else cut(0,0,9.602,3.542,.13269)
    section.band([(outer,z),(cut(0,0,9.50,3.44,.105),z)])
block(FIELD,0,0,9.44,3.38,0,.05,.09,.01)
# A steel guide and its deep return slit for each live candle.
for index,x in enumerate((-4,-2,0,2,4)):
    block(TRACK,x,0,.227,3.212,.007,.012,.068,.005)
    block(INK,x,0,.193,3.192,.010,.011,.062,.003)
    block(SLOT,x,0,.123,3.165,.014,.011,.051,.003)
    for sign in [-1,1]:
        line(TRACK,x+.066*sign,-1.516,x+.066*sign,1.516,.013,.017)
        for s in [-1,1]:
            line(TRACK,x+.45*sign,1.556*s,x+.30*sign,1.556*s,.013,.008)
            line(TRACK,x+.30*sign,1.556*s,x+.235*sign,1.492*s,.013,.008)
    for y in [-1.524,1.524]:
        disc(OXIDE,x,y,[(.044,.017),(.036,.024)],12)
        disc(METAL,x,y,[(.017,.025)],10)

# Mechanically graduated seams along the edges between cells.
for x in [-3,-1,1,3]:
    block(SLOT,x,0,.065,3.345,.007,.011,.015,.003)
    line(TRACK,x-.031,-1.623,x-.031,1.622,.017,.013)
    for i in range(-15,16):
        y=i*.1
        if i==0:
            cap(METAL,[(x-.077,0),(x,-.064),(x+.077,0),(x,.064)],.016)
            continue
        w=.100 if not i%5 else .151
        m=TRACK if i%5 else SCALE
        line(m,x-w,y,x-.046,y,.011 if i%5 else .018,.014)
        line(m,x+.046,y,x+w,y,.011 if i%5 else .018,.014)
    for sign in (-1,1):
        cap(OXIDE,[(x-.077,1.68*sign),(x+.077,1.68*sign),(x,1.53*sign)],.026,.022)
        cap(METAL,[(x-.067,1.68*sign),(x+.067,1.68*sign),(x,1.555*sign)],.029)
        screw(x,1.855*sign,.068,.05,rng.uniform(.1,3.1))

# Slotted corner guards trimmed in raised gilded lines.
for sx in (-1,1):
    for sy in (-1,1):
        def mirror(a):return [(sx*x,sy*y) for x,y in a]
        guard=[(4.427,1.986),(4.808,1.986),(4.985,1.806),(4.985,1.431),
               (4.90,1.371),(4.827,1.442),(4.826,1.638),(4.678,1.79),(4.447,1.79),(4.38,1.887)]
        cap(OXIDE,mirror(guard),.104,.066)
        cap(METAL,mirror(guard),.125,.026)
        for a,b in zip(guard[:3],guard[1:4]):
            (x1,y1),(x2,y2)=mirror([a,b])
            line(GILT,x1,y1,x2,y2,.016,.127)
        for u,v in [(.13,0),(.18,.048),(.23,.096)]:
            line(OXIDE,sx*(4.81-u),sy*(1.854+v*.52),sx*(4.81-u-.04),sy*(1.946+v*.16),.016,.129)
        screw(sx*4.835,sy*1.825,.129,.075,rng.uniform(.1,3.1))
        line(METAL,sx*4.873,sy*.184,sx*4.873,sy*1.382,.018,.072)
        line(OXIDE,sx*4.913,sy*.236,sx*4.913,sy*1.37,.018,.072)
    cap(METAL,[(sx*4.89,.18),(sx*4.76,0),(sx*4.89,-.18),(sx*4.982,0)],.123,.06)
    cap(INK,[(sx*4.89,.103),(sx*4.817,0),(sx*4.89,-.103),(sx*4.94,0)],.128)
    screw(sx*4.885,0,.13,.04,.87)

# Individual amber indicators can be animated by the game by name.
for i,x in enumerate([-4,-2,0,2,4]):
    y=1.857
    disc(INK,x,y,[(.121,.06),(.121,.078),(.107,.094)],24)
    disc(METAL,x,y,[(.101,.092),(.101,.11),(.084,.132)],24)
    disc(OXIDE,x,y,[(.074,.132),(.074,.135)],24)
    lamp=Batch('Amber%d'%(i+1),AMBER,(x,y,.135))
    disc(lamp,x,y,[(.065,.132),(.059,.156),(.047,.169),(.029,.175)],24)
    lamp.build()
    for s in [-1,1]:
        length=.305 if abs(x)==4 else .73
        for sy in [-1,1]:
            line(METAL,x+.10*s,sy*1.856,x+length*s,sy*1.856,.027,.074)
            line(OXIDE,x+.20*s,sy*1.905,x+(length-.05)*s,sy*1.905,.016,.071)
        line(METAL,x+.20*s,-1.856,x+.131*s,-1.916,.022,.075)
    cap(METAL,[(x-.13,-1.853),(x,-1.916),(x+.13,-1.853),(x,-1.79)],.085,.024)
    cap(GILT,[(x-.062,-1.853),(x,-1.885),(x+.062,-1.853),(x,-1.82)],.089)

for item in batches.values():item.build()

# Only meshes go into GLB. The editable scene also keeps a product camera.
bpy.ops.export_scene.gltf(filepath=str(OUT/'exchange.glb'),export_format='GLB',
                         use_selection=True, export_yup=True, export_animations=False,
                         export_cameras=False, export_lights=False, export_image_format='AUTO')
def point(obj):
    obj.rotation_euler=(-obj.location).to_track_quat('-Z','Y').to_euler()
def lamp(name,position,size,energy,tone):
    light=bpy.data.lights.new(name,'AREA')
    light.energy,light.shape,light.size,light.color=energy,'DISK',size,tone
    obj=bpy.data.objects.new(name,light)
    obj.location=space(*position)
    point(obj)
    scene.collection.objects.link(obj)
lamp('Avenue',(-4,6,6),6,930,(1,.85,.64))
lamp('Skylight',(5,1,5),5,500,(.58,.88,1))
lamp('Top edge',(1,4,-2),4,840,(1,.67,.33))
world=bpy.data.worlds.new('The midnight hour')
world.color=(.04,.042,.057)
scene.world=world
cam=bpy.data.cameras.new('Trading view')
obj=bpy.data.objects.new('Trading view',cam)
scene.collection.objects.link(obj)
cam.type='ORTHO'
cam.ortho_scale=10.68
obj.location=space(0,15*sin(radians(26)),15*cos(radians(26)))
point(obj)
scene.camera=obj
scene.render.engine='CYCLES'
scene.render.resolution_x=1472
scene.render.resolution_y=630
scene.render.resolution_percentage=100
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.threads_mode='FIXED'
scene.render.threads=4
scene.render.image_settings.file_format='PNG'
scene.view_settings.view_transform='AgX'
scene.render.filepath='//'
bpy.ops.object.select_all(action='DESELECT')
for area in bpy.context.screen.areas if bpy.context.screen else []:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.overlay.show_overlays=False
        area.spaces.active.shading.color_type='MATERIAL'
bpy.ops.wm.save_as_mainfile(filepath=str(DIR/'exchange.blend'),compress=True)
parser=argparse.ArgumentParser()
parser.add_argument('--proof')
opt=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
if opt.proof:
    scene.render.filepath=opt.proof
    bpy.ops.render.render(write_still=True)
