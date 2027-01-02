extends Node3D
## Manhattan from the trading floor. Static solids and translucent glass each
## share one mesh, keeping the cost of additional buildings off the scene tree.
const SKYLINE := preload("res://rain_skyline.gdshader")
const RAIN := preload("res://rain_glass.gdshader")
const FRAME := 0
const TOWER := 1
const CROWN := 2
const MASONRY := 3
const SKY := 4
const MOON := Vector3(-18.5,3.07,-28.6)
const Z_GLASS := -2.10
const IRON := Color("070c10")
const SLATE := Color("0c141b")
const RIM := Color("34434d")

var _solid := SurfaceTool.new()
var _wet := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
var _glass: ShaderMaterial
var _city: ShaderMaterial
var _static := false


func build() -> void:
	if _glass != null:
		return
	_rng.seed = 18980414
	_solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	_wet.begin(Mesh.PRIMITIVE_TRIANGLES)
	_panel(_solid, Vector3(0., 0., -86.), 260., 125., Color.WHITE, Vector2(SKY, 0.))
	# The panel resolves the opaque view. Draw the soft beacon sprites last
	# in this same surface so the transmission pass doesn't cover them.
	_panel(_wet, Vector3(-1.625,2.19,Z_GLASS),8.75,5.22,Color.WHITE,Vector2.ZERO)
	_midtown()
	_spire()
	_water_tower()
	_window()
	_city = _mesh("Midtown", _solid, SKYLINE)
	_city.set_shader_parameter("luna", MOON)
	_glass = _mesh("Storm", _wet, RAIN)
	_solid.clear()
	_wet.clear()


func daybreak(amount:float) -> void:
	_city.set_shader_parameter("morning", amount)
	_glass.set_shader_parameter("morning", amount)

func set_forward(enabled: bool) -> void:
	if _glass: _glass.set_shader_parameter("forward_plus", enabled)

func set_weather(storm_amt: float, dawn_hint: float) -> void:
	if _glass: _glass.set_shader_parameter("storm", storm_amt)
	if _city:
		_city.set_shader_parameter("storm", storm_amt)
		_city.set_shader_parameter("pre_dawn", dawn_hint)

func animate(t: float, calm: bool, thunder: float, voltage: float) -> void:
	if _glass == null: return
	_glass.set_shader_parameter("voltage", voltage)
	if _static and calm: return
	_static = calm
	var seconds := 1.7 if calm else t
	_glass.set_shader_parameter("seconds", seconds)
	_city.set_shader_parameter("seconds", seconds)
	_city.set_shader_parameter("lightning", thunder)


func _mesh(label: String, source: SurfaceTool, shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = source.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return material


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, data: Vector2, uv := Vector2.ONE) -> void:
	st.set_color(color)
	st.set_uv2(data)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(a)
	st.set_uv(Vector2(uv.x,0.))
	st.add_vertex(b)
	st.set_uv(uv)
	st.add_vertex(c)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(a)
	st.set_uv(uv)
	st.add_vertex(c)
	st.set_uv(Vector2(0.,uv.y))
	st.add_vertex(d)


func _panel(st: SurfaceTool, pos: Vector3, w: float, h: float, color: Color, data: Vector2) -> void:
	var x := Vector3.RIGHT*w*.5
	var y := Vector3.UP*h*.5
	_quad(st, pos-x+y, pos+x+y, pos+x-y, pos-x-y, color, data)


func _block(pos: Vector3, size: Vector3, color: Color, kind := MASONRY, basis := Basis.IDENTITY) -> void:
	# Roof centre, clockwise corners. Underground and interior-facing bottom
	# faces of the buildings are never seen. Signed size.y extrudes downward.
	var x: Vector3 = basis.x * (size.x*.5)
	var z: Vector3 = basis.z * (size.z*.5)
	var y: Vector3 = basis.y * size.y
	var ring := [pos-x+z, pos+x+z, pos+x-z, pos-x-z]
	var solid := Vector2(FRAME if kind == FRAME else MASONRY, 0.)
	# Horizontal stone ledges use the plain masonry shader branch.
	var roof := color * 1.42 * (.65 if kind == CROWN else 1.)
	_quad(_solid, ring[0], ring[1], ring[2], ring[3], roof, solid)
	if kind == FRAME:
		_quad(_solid, ring[0]-y, ring[1]-y, ring[2]-y, ring[3]-y, color*.52, solid)
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i+1)%4]
		var shade: float = [1., .56, .31, .74][i]
		var tex := Vector2.ONE
		if kind == TOWER:
			tex = Vector2(roundf(a.distance_to(b)/.24), roundf(size.y/.394))
		elif kind == CROWN:
			tex.x = roundf(a.distance_to(b)/.122)
		_quad(_solid, a, b, b-y, a-y, color * shade, Vector2(kind, _rng.randf_range(0.,382.)), tex)


func _lamp(pos: Vector3, radius: float) -> void:
	_panel(_wet, pos, radius, radius, Color.WHITE, Vector2(1.,_rng.randf()*TAU))


func _midtown() -> void:
	# Depth separates the streets, making the near roofs move across the
	# skyline as the player approaches the desk from the right.
	for row in 4:
		var z: float = [-71.,-55.,-40.,-22.][row]
		var x := z*1.39
		while x < -z*.95:
			var w := _rng.randf_range(1.62,4.8)
			var h := _rng.randf_range(-.29,-.037)*-z
			var pos := Vector3(x+w*.5, h, z+_rng.randf_range(-1.,1.))
			if row == 3:
				if pos.x < -6. and pos.x > -17.:
					pos.y = minf(pos.y,-5.6)
			var stone := Color("0b1118") * _rng.randf_range(.76,1.42)
			_block(pos,Vector3(w,39.,w*.7),stone,TOWER)
			if _rng.randf() > .57:
				var ac := pos+Vector3(0.,.36,0.)
				_block(ac,Vector3(w*.46,.39,w*.46),stone)
				if row < 3 and _rng.randf() > .5:
					_lamp(ac+Vector3.UP*.068,.82)
			x += w + _rng.randf_range(.31,1.48)
	# Near silhouettes deliberately placed to frame the spire and phone.
	for dimensions: Vector3 in [Vector3(-23., -.25, -26.), Vector3(-19., -2.5, -21.),
			Vector3(-7.4,-.83,-25.8),Vector3(-4.7,-2.,-24.),Vector3(-1.25,-1.63,-20.),
			Vector3(-10.,-4.5,-18.),Vector3(-7.4,-5.9,-14.),Vector3(-2.,-4.9,-12.),
			Vector3(4.,-1.21,-15.7),Vector3(9.,.07,-18.2),Vector3(11.,-2.2,-15.3)]:
		var shape := Vector3(2.3,25.,2.07)
		var stone := SLATE*_rng.randf_range(.72,1.23)
		_block(dimensions, shape, stone, TOWER)
		_block(dimensions+Vector3(0.,.39,0.), Vector3(1.5,.43,1.3),stone)
		_lamp(dimensions+Vector3(.39,.48,.36),.51)


func _spire() -> void:
	var o := Vector3(-11.85,-2.55,-28.6)
	var turning := Basis(Vector3.UP,-.18)
	_block(o,Vector3(2.26,32.,2.3),Color("131b21"),TOWER,turning)
	_block(o+Vector3.DOWN*4.,Vector3(2.84,32.,2.94),SLATE,TOWER,turning)
	# Stone setbacks and dark metal bands below the radio antenna.
	var step_height := 0.
	for tier: Vector3 in [Vector3(2.18,1.08,1.),Vector3(1.53,.51,.94),
			Vector3(1.17,.24,.85),Vector3(.77,.31,.76)]:
		var slab := o+Vector3.UP*step_height
		_block(slab+Vector3.UP*.05, Vector3(tier.x+.09,.06,tier.x+.09),SLATE,MASONRY,turning)
		step_height += tier.y
		_block(o+Vector3.UP*step_height, Vector3(tier.x,tier.y-.05,tier.x),Color("78878f") * tier.z,CROWN,turning)
	for mast: Vector3 in [Vector3(.47,.55,.77), Vector3(.33,.49,.97),Vector3(.2,.23,.92),
			Vector3(.08,.94,.93),Vector3(.04,.22,.96)]:
		step_height += mast.y
		_block(o+Vector3.UP*step_height,Vector3(mast.x,mast.y,mast.x),Color("80919a")*mast.z,CROWN,turning)
	_lamp(o+Vector3.UP*(step_height+.017),1.16)


func _water_tower() -> void:
	var roof := Vector3(-12.,-.99,-9.1)
	_block(roof, Vector3(2.83,15.,2.14),SLATE,TOWER)
	for i in [-1.,1.]:
		for j in [-1.,1.]:
			var foot := roof+Vector3(.41*i,.68,.41*j)
			_block(foot,Vector3(.056,.7,.056),IRON)
			_block(foot,Vector3(.04,1.07,.04),IRON,MASONRY,Basis(Vector3.BACK,-i*.877))
	var base := roof+Vector3.UP*.72
	_block(base,Vector3(1.27,.09,1.27),IRON)
	for i in 10:
		var p := Vector3.RIGHT.rotated(Vector3.UP, TAU*i/10.)
		var q := Vector3.RIGHT.rotated(Vector3.UP, TAU*(i+1)/10.)
		var lift := Vector3.UP*.91
		var shade := IRON*(.86+.7*maxf(p.z,0.))
		_quad(_solid, base+p*.54,base+q*.54,base+q*.54+lift,base+p*.54+lift,shade,Vector2(MASONRY,0.))
		var tip := base+Vector3.UP*1.28
		_quad(_solid, base+p*.65+lift,base+q*.65+lift,tip,tip,shade*(1.6+1.35*p.z),Vector2(MASONRY,0.))


func _window() -> void:
	_block(Vector3(-1.625,-.42,Z_GLASS),Vector3(8.75,5.,.17),IRON,FRAME)
	_block(Vector3(-1.625,-.36,Z_GLASS+.04),Vector3(8.75,.11,.25),SLATE,FRAME)
	# Wet specular window sill bead and cast-iron sill trim beneath the panes.
	_block(Vector3(-1.625,-.355,Z_GLASS+.162),Vector3(8.75,.018,.018),RIM,FRAME)
	_block(Vector3(-1.625,-.54,Z_GLASS+.11),Vector3(8.75,.07,.12),Color("101920"),FRAME)
	_block(Vector3(-1.625,4.8,Z_GLASS),Vector3(8.75,.19,.21),IRON,FRAME)
	for x: float in [-6., -2.94, .13, 2.75]:
		_block(Vector3(x,4.8,Z_GLASS+.02),Vector3(.108,5.16,.21),Color("060a0d"),FRAME)
		_block(Vector3(x-.054,4.8,Z_GLASS+.111),Vector3(.011,5.16,.026),Color("202b34"),FRAME)
	# Horizontal muntin transoms for classic 1930s Manhattan tower mullions.
	for y: float in [2.35, 3.68]:
		_block(Vector3(-1.625,y,Z_GLASS+.03),Vector3(8.75,.058,.14),Color("080d12"),FRAME)
		_block(Vector3(-1.625,y-.03,Z_GLASS+.095),Vector3(8.75,.009,.014),Color("25333f"),FRAME)
