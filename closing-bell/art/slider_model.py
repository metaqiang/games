"""Export the quotation machine's movable price key from Blender 5.

blender -b --factory-startup -P closing-bell/art/slider_model.py
The game scales the complete assembly along Y, and dyes only Enamel.
"""
import bpy
from pathlib import Path

bpy.ops.wm.read_factory_settings(use_empty=True)
OUT = Path(__file__).resolve().parents[1] / 'game' / 'models'
OUT.mkdir(parents=True, exist_ok=True)


class Part:
    """Profiles in game units. Each layer transitions through eight facets."""
    def __init__(self, name, rgb, metallic, roughness):
        self.name = name
        self.verts = []
        self.faces = []
        self.mat = bpy.data.materials.new(name)
        self.mat.use_nodes = True
        bsdf = self.mat.node_tree.nodes.get('Principled BSDF')
        bsdf.inputs['Base Color'].default_value = (*rgb, 1)
        bsdf.inputs['Metallic'].default_value = metallic
        bsdf.inputs['Roughness'].default_value = roughness

    def lathe(self, rings, center=(0,0), sealed=True):
        ix = len(self.verts)
        for i, (w,h,c,z) in enumerate(rings):
            a, b = w*.5, h*.5
            path = [(-a+c,-b),(a-c,-b),(a,-b+c),(a,b-c),
                    (a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c)]
            j = ix+i*8
            for u,(x,y) in enumerate(path):
                self.verts.append((x+center[0], -z, y+center[1]))
                if i:
                    v = (u+1)%8
                    self.faces.append((j-8+u,j-8+v,j+v,j+u))
        if sealed:
            self.faces += [tuple(reversed(range(ix,ix+8))),tuple(range(j,j+8))]

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        mesh.materials.append(self.mat)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)


# Low back plate with a thin dark line separating the slider from its shadow.
skirt = Part("Skirt", (.035,.034,.026), .37,.45)
skirt.lathe([(.78,.92,.066,.0),(.856,.992,.081,.022),
             (.856,.992,.081,.055),(.802,.950,.059,.084)])

# The perimeter is rolled brass with two short inset edge trims and
# three polished ridges at each end. The center stays clear for the game.
rim = Part("Binding", (1,.63,.26), .54,.26)
rim.lathe([(.846,.986,.077,.033),(.86,1,.083,.046),
           (.86,1,.083,.057),(.828,.974,.072,.069),(.797,.942,.05,.069)], sealed=False)
for s in [-1,1]:
    for x in [-.084,0,.084]:
        rim.lathe([(.065,.016,.006,.190),(.058,.012,.005,.197)],(x,s*.417))
    rim.lathe([(.014,.608,.006,.182),(.014,.608,.006,.191),(.01,.604,.004,.194)],(s*.348,0))

face = Part("Enamel", (.961,.125,.064), .10,.30)
face.lathe([(.793,.934,.058,.068),(.813,.95,.064,.080),
            (.813,.95,.064,.129),(.794,.934,.06,.162),
            (.740,.886,.049,.189),(.661,.804,.038,.2)])
for piece in (skirt,rim,face):
    piece.build()
bpy.ops.export_scene.gltf(filepath=str(OUT/'slider.glb'),export_format='GLB',
                         export_yup=True, export_animations=False,
                         export_cameras=False, export_lights=False)
