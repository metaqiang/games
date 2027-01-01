extends RefCounted
## Coordinates in the office use the upper surface of the desk as y = 0.
static func part(n: Node3D, p: Vector3, label := "") -> Node3D:
	var child:=Node3D.new()
	if label!="": child.name=label
	child.position=p
	n.add_child(child)
	return child

static func paint(hex: String, lit := false) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color(hex)
	m.roughness=.67
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	if lit: m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

static func mesh(n: Node3D, p: Vector3, shape: Mesh, m: Material) -> MeshInstance3D:
	var v:=MeshInstance3D.new()
	v.position=p
	v.mesh=shape
	v.material_override=m
	n.add_child(v)
	return v

static func box(n: Node3D,p:Vector3,s:Vector3,m:Material) -> MeshInstance3D:
	var b:=BoxMesh.new()
	b.size=s
	return mesh(n,p,b,m)

# Loft concentric rounded rectangles. Normals follow each quadrant so light
# travels over the polished edge continuously during a camera move.
static func ring(r:Vector4)->PackedVector3Array:
	var pts:=PackedVector3Array()
	for i in 4:
		var center:=Vector2(r.x*.5-r.w,r.y*.5-r.w)*Vector2(1 if i<2 else -1,1 if i in [0,3] else -1)
		for k in 13:
			var v:=center+Vector2.from_angle(PI*.5*(1.-i-k/12.))*r.w
			pts.append(Vector3(v.x,v.y,r.z))
	return pts

static func bevel(n:Node3D,a:Vector4,b:Vector4,m:Material)->MeshInstance3D:
	var front:=ring(b)
	var back:=ring(a)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normals:=PackedVector3Array()
	for i in back.size():
		var j:=(i+1)%back.size()
		normals.append((front[i]-back[i]).cross(back[j]-back[i]).normalized())
	for i in back.size():
		var j:=(i+1)%back.size()
		var corners:=[i,j,j,i,j,i]
		for v in 6:
			var idx:int=corners[v]
			st.set_normal((normals[idx-1]+normals[idx]).normalized())
			st.add_vertex((front if v in [2,4,5] else back)[idx])
	return mesh(n,Vector3.ZERO,st.commit(),m)

static func disc(n:Node3D,p:Vector3,r:float,h:float,m:Material)->MeshInstance3D:
	var cyl:=CylinderMesh.new()
	cyl.top_radius=r
	cyl.bottom_radius=r
	cyl.height=h
	return mesh(n,p,cyl,m)

static func panel(n: Node3D, at: Vector3, size: Vector2, material: Material) -> MeshInstance3D:
	var quad:=QuadMesh.new()
	quad.size=size
	return mesh(n,at,quad,material)

static func print_surface(n:Node3D,at:Vector3,size:Vector2,view:SubViewport) -> MeshInstance3D:
	var m:=paint("ffffff",true)
	m.albedo_texture=view.get_texture()
	m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.cull_mode=BaseMaterial3D.CULL_BACK
	return panel(n,at,size,m)
