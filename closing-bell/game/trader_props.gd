extends Node3D
## One indexed surface per rigid assembly. +Y up, +Z towards the player.
## The handles, domes and rolled rims use turned profiles rather than facets.
const FINISH = preload("res://prop_finish.gdshader")
const HALO = preload("res://prop_halation.gdshader")
const STEAM = preload("res://prop_steam.gdshader")
const BRASS := 1
const PLATE := 2
const BULB := 3
const GLASS := 4
const WOOD := 5
const BAKELITE := 6
const NEON := 7
const GOLD := Color.WHITE
const BLACK := Color("19150f")
const WALNUT := Color("913c1a")

var bell: Node3D
var plunger: Node3D
var phone: Node3D
var handset: Node3D
var lamp: Node3D
var chair: Node3D
var desk_clock: Node3D
var clock_hour: Node3D
var clock_minute: Node3D
var pen_set: Node3D
var coffee_mug: Node3D
var mug_steam: Node3D
var ticker_tape: Node3D
var token_insurance: Node3D
var token_wire: Node3D
var token_clearing: Node3D
var token_audit: Node3D
var _shell: Node3D
var _pull: Node3D
var _surface := ShaderMaterial.new()
var _steam_mat := ShaderMaterial.new()


class Batch:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var pigments := PackedColorArray()
	var channels := PackedVector2Array()
	var indices := PackedInt32Array()

	func add(p: Vector3, n: Vector3, tint: Color, finish: int) -> void:
		positions.append(p)
		normals.append(n)
		pigments.append(tint)
		channels.append(Vector2(finish,0))

	func bridge(start: int, count: int) -> void:
		var prev := start - count
		for i in count:
			var j := (i + 1) % count
			indices.append(prev+i)
			indices.append(start+j)
			indices.append(prev+j)
			indices.append(prev+i)
			indices.append(start+i)
			indices.append(start+j)

	func cap(start: int, count: int, up: bool) -> void:
		var base := positions.size()
		for i in count:
			add(positions[start+i], normals[start], pigments[start], int(channels[start].x))
		var normal := (positions[base+1]-positions[base]).cross(positions[base+2]-positions[base]).normalized()
		for i in count:
			normals[base+i] = normal if up else -normal
		for i in range(1,count-1):
			indices.append(base)
			indices.append(base+i+int(up))
			indices.append(base+i+int(not up))

	# The optional flat spans turn a round profile into an extruded rounded
	# rectangle. Duplicate cardinal normals let light cross long faces smoothly.
	func turn(profile: Array, sides: int, tint: Color, finish: int, at := Vector3.ZERO,
			frame := Basis.IDENTITY, span := Vector2.ZERO, caps := true) -> void:
		var first := positions.size()
		var normal_frame := frame.inverse().transposed()
		var count := sides + (4 if span != Vector2.ZERO else 0)
		var steps := sides >> 2
		var radial := PackedVector3Array()
		var offset := PackedVector3Array()
		for j in count:
			@warning_ignore("integer_division")
			var quadrant := j / (steps + 1)
			var a := TAU * (j - (quadrant if count > sides else 0)) / sides
			radial.append(Vector3(sin(a),0,cos(a)))
			offset.append(Vector3(span.x if quadrant < 2 else -span.x, 0,
				span.y if quadrant == 0 or quadrant == 3 else -span.y))
		var points := PackedVector2Array()
		for pair: Array in profile:
			points.append(Vector2(pair[0],pair[1]))
		for i in points.size():
			var slope := (points[i]-points[maxi(0,i-1)]).normalized() + (points[mini(points.size()-1,i+1)]-points[i]).normalized()
			var axis := (points[i].y * Vector3.UP)
			var start := positions.size()
			for j in count:
				var n := radial[j]*slope.y - Vector3.UP*slope.x
				add(at+frame*(offset[j]+axis+radial[j]*points[i].x), (normal_frame*n).normalized(), tint, finish)
			if i > 0: bridge(start,count)
		if caps:
			cap(first,count,false)
			cap(positions.size()-count*2,count,true)

	func box(center: Vector3, size: Vector3, corner: float, tint: Color, finish: int,
			frame := Basis.IDENTITY, steps := 16) -> void:
		var d := size*.5
		var r := minf(corner,minf(d.x,d.z)*.98)
		var k := minf(r*.84,d.y*.78)
		turn([[r-k,-d.y],[r-.25*k,-d.y+.18*k],[r,-d.y+k],
			[r,d.y-k],[r-.25*k,d.y-.18*k],[r-k,d.y]], steps,tint,finish,
			center,frame,Vector2(d.x-r,d.z-r))

	func ribbon(x_half: float, height: float, z: float, tint: Color, finish: int) -> void:
		for j in 41:
			var x := x_half * (j/20. - 1.)
			var bevel := maxf(0.,absf(x)-x_half+.023)
			var half := height*.5-bevel*.76
			var i := positions.size()
			add(Vector3(x,.093-half,z),Vector3.BACK,tint,finish)
			add(Vector3(x,.093+half,z),Vector3.BACK,tint,finish)
			if j > 0:
				indices.append_array(PackedInt32Array([i-2,i+1,i, i-2,i-1,i+1]))

	# Parallel transport of the cross-section avoids discontinuities at bends.
	func tube(path: PackedVector3Array, radius: float, tint: Color, finish: int, sides: int) -> void:
		var axis := Vector3.UP
		for i in path.size():
			var tangent := (path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)]).normalized()
			axis = axis.slide(tangent).normalized()
			if axis.length_squared() < .1:
				axis = Vector3.RIGHT.slide(tangent).normalized()
			var other := tangent.cross(axis)
			var start := positions.size()
			for j in sides:
				var a := TAU*j/sides
				var n := axis*cos(a) + other*sin(a)
				add(path[i]+n*radius,n,tint,finish)
			if i > 0: bridge(start,sides)

	func commit(host: Node3D, label: String, mat: Material) -> MeshInstance3D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = pigments
		arrays[Mesh.ARRAY_TEX_UV] = channels
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var model := MeshInstance3D.new()
		model.name = label
		model.mesh = mesh
		model.material_override = mat
		host.add_child(model)
		return model


func _part(host: Node3D, label: String) -> Node3D:
	var part := Node3D.new()
	part.name = label
	host.add_child(part)
	return part


func build() -> void:
	if bell: return
	_surface.shader = FINISH
	_steam_mat.shader = STEAM
	bell = _part(self,"Bell")
	plunger = _part(bell,"Striker")
	_shell = _part(bell,"Resonator")
	phone = _part(self,"Broker phone")
	lamp = _part(self,"Banker lamp")
	_pull = _part(lamp,"Pull chain")
	chair = _part(self,"Desk chair")
	desk_clock = _part(self,"Desk clock")
	pen_set = _part(self,"Fountain pen")
	coffee_mug = _part(self,"Night coffee")
	ticker_tape = _part(self,"Ticker tape")
	token_insurance = _part(self,"Insurance token")
	token_wire = _part(self,"Wire token")
	token_clearing = _part(self,"Clearing token")
	token_audit = _part(self,"Audit dossier")
	_build_bell()
	_build_lamp()
	_build_phone()
	_build_chair()
	_build_clock()
	_build_pen()
	_build_mug()
	_build_ticker_tape()
	_build_tokens()


func animate(t: float, calm: bool, calling := false) -> void:
	var pulse := .83 if calm else .665+.335*cos(t*2.26)
	_surface.set_shader_parameter("indicator",pulse if calling else .085)
	var chatter := pow(maxf(0.,cos(t*2.26)),8.) if calling and not calm else 0.
	handset.position=Vector3(.004*sin(75.*t),.006*absf(sin(57.*t)),0.)*chatter
	handset.rotation.z=.012*sin(74.*t)*chatter
	_surface.set_shader_parameter("lamp_position",lamp.to_global(Vector3(0,1.065,.018)))
	_pull.rotation.z = 0. if calm else .012*sin(4.7*t)
	if mug_steam:
		mug_steam.visible = not calm
		_steam_mat.set_shader_parameter("clock", 0.0 if calm else t)


func set_session(day: int, won: bool, service: String, audit: bool, tape_feed: float) -> void:
	# Advance the physical desk chronometer from 11:00 PM (Night 1) to 12:00 (Closing Bell).
	if clock_hour and clock_minute:
		var minutes: float = 60.0 if won else clampf(float(maxi(1, day) - 1) * 5.0, 0.0, 55.0)
		clock_minute.rotation.z = -minutes / 60.0 * TAU
		clock_hour.rotation.z = -(11.0 + minutes / 60.0) / 12.0 * TAU
	if ticker_tape:
		ticker_tape.scale = Vector3(1.0, 1.0, clampf(0.42 + tape_feed * 0.58, 0.42, 1.08))
	if token_insurance: token_insurance.visible = service == "insurance"
	if token_wire: token_wire.visible = service == "wire"
	if token_clearing: token_clearing.visible = service == "clearing"
	if token_audit: token_audit.visible = audit


func strike(seconds: float, calm: bool) -> void:
	var active := seconds >= .07 and seconds < .8 and not calm
	var t := maxf(0.,seconds-.07)
	_shell.rotation.z = .032*exp(-7.*t)*sin(71.*t) if active else 0.
	_shell.rotation.x = .018*exp(-8.*t)*sin(67.*t) if active else 0.
	if active: _pull.rotation.z += .084*exp(-3.6*t)*sin(12.*t)


func _build_bell() -> void:
	var foot := Batch.new()
	foot.turn([[.34,.001],[.372,.002],[.385,.01],[.389,.024],[.386,.035],[.37,.04]],80,BLACK,BAKELITE)
	foot.turn([[.378,.025],[.391,.031],[.391,.042],[.387,.048],[.379,.049],
		[.378,.058],[.37,.139],[.367,.151],[.361,.162],[.349,.168],
		[.343,.167],[.337,.17],[.334,.178],[.325,.182],[.304,.182]],96,WALNUT,WOOD)
	foot.turn([[.383,.023],[.389,.025],[.39,.03],[.386,.032]],80,GOLD,BRASS)
	foot.turn([[.29,.178],[.314,.181],[.315,.19],[.305,.194],[.287,.195]],72,BLACK,BAKELITE)
	foot.turn([[.071,.19],[.071,.22],[.04,.26]],32,BLACK,BAKELITE)
	# Curved chamfered escutcheon with rolled lip. Keep its center clear for
	# the localized label, projected by the desk at (0, .092, .403).
	var plaque := Batch.new()
	var front := Basis(Vector3.RIGHT,PI*.5)
	plaque.ribbon(.245,.131,.393,BLACK,BAKELITE)
	plaque.ribbon(.241,.126,.396,GOLD,BRASS)
	plaque.ribbon(.234,.113,.399,BLACK,BAKELITE)
	plaque.ribbon(.23,.106,.402,Color("fbb450"),PLATE)
	for x: float in [-.21,.21]:
		plaque.turn([[.016,0],[.017,.003],[.014,.009],[.008,.014],[.004,.014]],
			16,GOLD,BRASS,Vector3(x,.093,.401),front)
		plaque.box(Vector3(x,.093,.415),Vector3(.019,.002,.003),.001,BLACK,0,
			Basis(Vector3.BACK,.41)*front,8)
	for i in plaque.positions.size():
		var p := plaque.positions[i]
		var n := plaque.normals[i]
		var angle := p.x/.393
		var tilt := p.y-.093
		var basis := Basis(Vector3.UP,angle)
		foot.add(basis*Vector3(0,p.y,p.z-tilt*.21),basis*n,plaque.pigments[i],int(plaque.channels[i].x))
	var offset := foot.positions.size()-plaque.positions.size()
	for i in plaque.indices: foot.indices.append(i+offset)
	foot.commit(bell,"Mahogany and nameplate",_surface)

	var dome := Batch.new()
	_shell.position.y = .202
	dome.turn([[.297,0],[.322,.003],[.327,.007],[.328,.016],[.327,.021],[.322,.026],
		[.318,.027],[.307,.041],[.304,.048],[.307,.051],[.307,.055],[.304,.058],
		[.301,.064],[.296,.095],[.288,.131],[.278,.161],[.265,.19],[.247,.218],
		[.225,.246],[.202,.268],[.177,.287],[.148,.304],[.118,.316],[.085,.324],
		[.061,.328],[.043,.329]],96,GOLD,BRASS)
	dome.turn([[.06,.322],[.072,.327],[.073,.335],[.065,.34],[.055,.342],
		[.051,.348],[.051,.355],[.046,.359]],48,GOLD,BRASS)
	dome.turn([[.042,.356],[.042,.361],[.036,.362]],32,BLACK,BAKELITE)
	dome.commit(_shell,"Spun brass",_surface)
	var top := Batch.new()
	top.turn([[.03,.48],[.031,.617],[.033,.628],[.039,.632],[.04,.637],[.067,.639],
		[.076,.642],[.084,.647],[.089,.655],[.09,.669],[.087,.678],[.08,.683],
		[.069,.687],[.05,.691],[.028,.693],[.006,.694]],64,GOLD,BRASS)
	top.commit(plunger,"Spring button",_surface)



func _build_lamp() -> void:
	var base := Batch.new()
	base.turn([[.23,0],[.27,.003],[.272,.016],[.26,.025]],60,BLACK,BAKELITE)
	base.turn([[.253,.017],[.272,.019],[.276,.026],[.276,.044],[.271,.055],
		[.257,.058],[.253,.063],[.253,.073],[.247,.08],[.225,.082],[.207,.086],
		[.188,.093],[.144,.105],[.121,.117],[.111,.128],[.11,.143],[.102,.152],
		[.089,.155],[.08,.162],[.062,.191],[.057,.216],[.056,.23]],64,GOLD,BRASS)
	base.turn([[.06,.194],[.067,.201],[.069,.212],[.065,.22],[.05,.225],
		[.047,.24],[.041,.269],[.037,.761],[.042,.78],[.053,.782],[.055,.791],
		[.053,.798],[.045,.802],[.041,.806],[.039,.841],[.056,.853],[.074,.858],
		[.076,.869],[.075,.879],[.061,.885],[.044,.89]],36,GOLD,BRASS)
	for i in 10:
		var angle := TAU*i/10.
		var rad := Vector3(cos(angle),0,sin(angle))
		base.tube(PackedVector3Array([rad*.043+Vector3.UP*.238,rad*.039+Vector3.UP*.776]),.004,GOLD,BRASS,6)
	for s: int in [-1,1]:
		var arm := PackedVector3Array()
		for v: Vector2 in [Vector2(.025,.872),Vector2(.307,.875),Vector2(.378,.886),
				Vector2(.419,.906),Vector2(.445,.939),Vector2(.456,.976),
				Vector2(.46,1.037),Vector2(.46,1.13)]:
			arm.append(Vector3(s*v.x,v.y,0))
		base.tube(arm,.021,GOLD,BRASS,16)
		var axle := Basis(Vector3.BACK,-s*PI*.5)
		base.turn([[.066,0],[.072,.022],[.068,.029],[.056,.032],[.05,.038],
			[.044,.062],[.053,.069],[.055,.079],[.049,.083],[.042,.087],
			[.038,.093],[.032,.094],[.028,.102],[.016,.108]],32,GOLD,BRASS,
			Vector3(s*.39,1.123,0),axle)
	base.commit(lamp,"Fluted stem and cradle",_surface)

	# Two separate layers of cased glass. The open lower edge is rolled
	# brass and the underside is warm opal, lit by a horizontal bulb.
	var hood := Batch.new()
	var at := Vector3(0,1.036,.016)
	var axis := Basis(Vector3.RIGHT,-.085)
	var span := Vector2(.195,.013)
	hood.turn([[.235,.012],[.239,.021],[.239,.034],[.235,.056],[.221,.112],
		[.21,.151],[.195,.191],[.173,.224],[.145,.25],[.11,.268],
		[.073,.277],[.037,.281],[.012,.282]],60,GOLD,GLASS,at,axis,span,false)
	hood.turn([[.022,.28],[.021,.282],[.011,.283]],40,GOLD,GLASS,at,axis,span)
	hood.turn([[.012,.261],[.10,.245],[.164,.195],[.208,.10],[.225,.026],
		[.225,.009]],48,Color("ffd07b"),BULB,at,axis,span,false)
	hood.turn([[.225,.021],[.224,.008],[.226,.001],[.235,0],[.242,.004],
		[.244,.014],[.242,.025],[.237,.030],[.234,.03]],52,GOLD,BRASS,at,axis,span,false)
	hood.turn([[.017,-.285],[.046,-.27],[.054,-.24],[.066,-.152],[.072,0],[.066,.152],
		[.054,.24],[.046,.27],[.017,.285]],32,Color("fff4c6"),BULB,
		Vector3(0,1.076,.021),Basis(Vector3.BACK,PI*.5))
	var shade := hood.commit(lamp,"Jade shade and opal liner",_surface)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Faint forward scattering at the lower lip of the glass.
	var flare := MeshInstance3D.new()
	var glow := ShaderMaterial.new()
	glow.shader = HALO
	var quad := QuadMesh.new()
	quad.size = Vector2(1.55,.94)
	flare.mesh = quad
	flare.material_override = glow
	flare.position = Vector3(0,1.018,.13)
	flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.add_child(flare)

	_pull.position = Vector3(-.137,1.068,.151)
	var string := Batch.new()
	string.turn([[.004,-.329],[.004,0]],6,GOLD,BRASS)
	for i in 17:
		string.turn([[.005,-.008],[.009,0],[.005,.008]],8,GOLD,BRASS,Vector3(0,-.018*i,0))
	string.turn([[.007,-.372],[.021,-.366],[.029,-.354],[.03,-.339],[.025,-.328],
		[.013,-.319],[.012,-.308],[.01,-.303]],20,GOLD,BRASS)
	string.commit(_pull,"Ball chain",_surface)


func _build_phone() -> void:
	var p := Batch.new()
	var slope := .365
	var frame := Basis(Vector3.RIGHT,slope)
	var base := Vector3(0,.184,0)
	p.box(Vector3(0,.032,0),Vector3(.705,.06,.564),.071,BLACK,BAKELITE, Basis.IDENTITY,24)
	p.box(Vector3(0,.08,0),Vector3(.717,.10,.58),.076,BLACK,BAKELITE,Basis.IDENTITY,28)
	var wedge := Basis(Vector3.RIGHT,Vector3.UP,Vector3(0,-tan(slope),1))
	p.box(Vector3(0,.157,0),Vector3(.657,.106,.48),.042,BLACK,BAKELITE,wedge,28)
	p.box(Vector3(0,.148,-.177),Vector3(.647,.198,.198),.06,BLACK,BAKELITE)
	p.box(Vector3(0,.109,.178),Vector3(.659,.096,.202),.045,BLACK,BAKELITE)
	p.box(base+frame*Vector3(0,.024,.097),Vector3(.472,.022,.343),.041,GOLD,BRASS,frame)
	p.box(base+frame*Vector3(0,.026,.097),Vector3(.458,.024,.328),.04,BLACK,BAKELITE,frame)
	for col in 3:
		for row in 4:
			var key := base+frame*Vector3((col-1)*.107,.049,-.004+.065*row)
			var active := col == 2 and row == 3
			p.box(key,Vector3(.09,.03,.054),.013,Color("654d39"),BAKELITE,frame,8)
			p.box(key+frame*Vector3(0,.014,0),Vector3(.075,.006,.041),.006,
				Color("d72819") if active else Color("ffdfa8"),NEON if active else 0,frame,8)
			if not active:
				_dial_stamp(p,key,frame,row*3+col)
	# Bakelite receiver, seated in two sets of moulded forks.
	var receiver := Batch.new()
	for s: int in [-1,1]:
		for z: float in [-.222,-.078]:
			p.box(Vector3(.173*s,.326,z),Vector3(.044,.139,.038),.018,BLACK,BAKELITE)
		var axis := Basis(Vector3.BACK,-.33*s)
		# A narrow turned ferrule catches the banker lamp under each earpiece.
		receiver.turn([[.116,-.057],[.121,-.055],[.121,-.047],[.117,-.045]],
			40,GOLD,BRASS,Vector3(.303*s,.355,-.154),axis)
		receiver.turn([[.098,-.089],[.118,-.085],[.123,-.078],[.124,-.063],[.122,-.056],
			[.116,-.054],[.115,-.046],[.119,-.043],[.118,-.009],[.111,.042],
			[.101,.078],[.091,.09],[.077,.096],[.035,.103],[.01,.104]],
			40,BLACK,BAKELITE,Vector3(.303*s,.355,-.154),axis)
	receiver.turn([[.036,-.318],[.067,-.27],[.069,-.232],[.054,-.186],[.047,-.132],
		[.044,-.073],[.044,.073],[.047,.132],[.054,.186],[.069,.232],
		[.067,.27],[.036,.318]],28,BLACK,BAKELITE,Vector3(0,.414,-.154),
		Basis(Vector3.BACK,PI*.5),Vector2(.004,.016))
	handset=receiver.commit(phone,"Bakelite receiver",_surface)
	var coil := PackedVector3Array([Vector3(-.361,.339,-.075),Vector3(-.387,.341,-.056),
		Vector3(-.406,.34,-.054),Vector3(-.423,.334,-.073)])
	for i in 225:
		var a := TAU*i/14.
		var t := i/224.
		var tangent := Vector3(-.145*PI*cos(t*PI),-.78*pow(1.-t,1.8),.322).normalized()
		var sideways := tangent.cross(Vector3.UP).normalized()
		var rise := sideways.cross(tangent)
		var center := Vector3(-.422-.145*sin(PI*t),.038+.278*pow(1.-t,2.8),-.105+.322*t)
		coil.append(center+.023*(sideways*sin(a)+rise*cos(a)))
	coil.append(Vector3(-.433,.062,.239))
	coil.append(Vector3(-.43,.058,.261))
	coil.append(Vector3(-.409,.048,.276))
	coil.append(Vector3(-.38,.044,.269))
	coil.append(Vector3(-.334,.046,.224))
	p.tube(coil,.010,BLACK,BAKELITE,8)
	p.commit(phone,"Line selector and cord",_surface)


func _dial_stamp(p: Batch, key: Vector3, frame: Basis, digit: int) -> void:
	# Small ink stamps on the phone's ivory keys, in reading order.
	const STROKES := ["134149", "13215162641969", "1161355566685919", "6656165159",
		"61111454666919", "61311418295968665515", "116129", "25556462512112142516182959686655",
		"65151412215162665919", "1555", "2162685929181221"]
	var line: String = STROKES[digit]
	for j in range(0,line.length()-2,2):
		var a := Vector3((float(line[j])-3.5)*.003,.0175,(float(line[j+1])-5.)*.003)
		var b := Vector3((float(line[j+2])-3.5)*.003,.0175,(float(line[j+3])-5.)*.003)
		var d := (b-a).normalized()*.0016
		var side := d.cross(Vector3.UP)
		var i := p.positions.size()
		for v: Vector3 in [a-d-side,b+d-side,b+d+side,a-d+side]:
			p.add(key+frame*v,frame.y,BLACK,0)
		p.indices.append_array(PackedInt32Array([i,i+1,i+2,i,i+2,i+3]))


func _build_chair() -> void:
	var seat := Batch.new()
	var leather := Color("342119")
	seat.box(Vector3(0,.758,0),Vector3(1.07,.204,.94),.157,leather,0)
	seat.box(Vector3(0,1.36,.52),Vector3(1.09,1.05,.244),.19,leather,0,Basis(Vector3.RIGHT,.152))
	for side: int in [-1,1]:
		seat.tube(PackedVector3Array([Vector3(side*.548,.699,-.31),Vector3(side*.548,1.02,-.31),
			Vector3(side*.548,1.112,-.225),Vector3(side*.548,1.112,.239),
			Vector3(side*.548,1.032,.339),Vector3(side*.548,.698,.339)]),.064,BLACK,BAKELITE,12)
	seat.turn([[.145,.096],[.083,.319],[.07,.342],[.07,.70]],16,BLACK,BAKELITE)
	for i in 5:
		var a := i*TAU/5
		var foot := Vector3(.505*sin(a),.06,.505*cos(a))
		seat.tube(PackedVector3Array([Vector3(0,.163,0),foot]),.054,BLACK,0,8)
		seat.turn([[.07,.001],[.07,.08]],12,BLACK,0,Vector3(foot.x,0,foot.z))
	seat.commit(chair,"Upholstery and pedestal",_surface)


func _build_clock() -> void:
	# Brass & walnut mantle chronometer that ticks toward midnight across the 12 nights.
	var body := Batch.new()
	var face_frame := Basis(Vector3.RIGHT, PI * .5)
	body.box(Vector3(0, .022, 0), Vector3(.30, .044, .165), .016, WALNUT, WOOD)
	body.box(Vector3(0, .048, 0), Vector3(.27, .012, .14), .010, GOLD, BRASS)
	body.box(Vector3(0, .178, -.005), Vector3(.235, .25, .125), .028, WALNUT, WOOD)
	# Turned brass bezel and recessed cream enamel dial.
	var dial_at := Vector3(0, .182, .058)
	body.turn([[.098, -.016], [.104, -.006], [.104, .012], [.094, .020], [.086, .018], [.084, .004]],
		40, GOLD, BRASS, dial_at, face_frame, Vector2.ZERO, false)
	body.turn([[.085, 0], [.085, .004]], 36, Color("f0deb5"), PLATE, dial_at, face_frame)
	# 12 engraved brass hour ticks around the dial perimeter.
	for i in 12:
		var a := float(i) / 12.0 * TAU
		var tick_len := .016 if i % 3 == 0 else .009
		var r_mid := .072 - tick_len * .5
		var pos := dial_at + Vector3(sin(a) * r_mid, cos(a) * r_mid, .006)
		body.box(pos, Vector3(.004 if i % 3 == 0 else .0025, tick_len, .003), .001, BLACK, BAKELITE, Basis(Vector3.BACK, -a), 8)
	body.turn([[.009, 0], [.008, .012], [.004, .016]], 16, GOLD, BRASS, dial_at + Vector3(0, 0, .005), face_frame)
	body.commit(desk_clock, "Chronometer case", _surface)
	clock_hour = _part(desk_clock, "HourHand")
	clock_hour.position = dial_at + Vector3(0, 0, .009)
	var hb := Batch.new()
	hb.box(Vector3(0, .022, 0), Vector3(.006, .048, .003), .001, BLACK, BAKELITE, Basis.IDENTITY, 8)
	hb.commit(clock_hour, "Hour", _surface)
	clock_minute = _part(desk_clock, "MinuteHand")
	clock_minute.position = dial_at + Vector3(0, 0, .013)
	var mb := Batch.new()
	mb.box(Vector3(0, .031, 0), Vector3(.004, .068, .0025), .001, GOLD, BRASS, Basis.IDENTITY, 8)
	mb.commit(clock_minute, "Minute", _surface)


func _build_pen() -> void:
	# Fluted brass pen tray + black lacquer & gold-nibbed fountain pen.
	var tray := Batch.new()
	tray.box(Vector3(0, .010, 0), Vector3(.42, .018, .125), .024, WALNUT, WOOD)
	tray.box(Vector3(0, .020, 0), Vector3(.385, .006, .092), .016, GOLD, BRASS)
	# Tapered fountain pen barrel resting diagonally across the tray.
	var axis := Basis(Vector3.UP, .14) * Basis(Vector3.BACK, PI * .5)
	var at := Vector3(.01, .036, .004)
	tray.turn([[.006, -.155], [.012, -.12], [.015, -.05], [.0155, .04], [.014, .08], [.010, .105]],
		20, BLACK, BAKELITE, at, axis)
	tray.turn([[.016, .034], [.016, .046]], 20, GOLD, BRASS, at, axis, Vector2.ZERO, false)
	tray.turn([[.010, .105], [.008, .125], [.002, .155]], 16, GOLD, BRASS, at, axis)
	tray.box(at + Basis(Vector3.UP, .14) * Vector3(-.055, .017, 0), Vector3(.105, .004, .006), .002, GOLD, BRASS, Basis(Vector3.UP, .14), 8)
	tray.commit(pen_set, "Pen and brass rest", _surface)


func _build_mug() -> void:
	# Late-night glazed porcelain coffee mug on a turned brass saucer.
	var b := Batch.new()
	b.turn([[.135, 0], [.148, .004], [.145, .012], [.118, .016], [.095, .012]], 36, GOLD, BRASS)
	b.turn([[.088, .013], [.096, .024], [.104, .11], [.108, .185], [.104, .196], [.096, .196], [.091, .185], [.084, .155]],
		36, Color("1a2d24"), BAKELITE)
	# Dark glossy coffee meniscus inside the rim.
	b.turn([[.090, .162], [.090, .166]], 28, Color("120905"), BAKELITE)
	# Brass lip band & curved handle.
	b.turn([[.108, .186], [.109, .194]], 36, GOLD, BRASS, Vector3.ZERO, Basis.IDENTITY, Vector2.ZERO, false)
	var handle := PackedVector3Array()
	for i in 13:
		var a := lerpf(-1.05, 1.05, float(i) / 12.0)
		handle.append(Vector3(.102 + cos(a) * .058, .108 + sin(a) * .056, 0))
	b.tube(handle, .011, Color("1a2d24"), BAKELITE, 10)
	b.commit(coffee_mug, "Espresso cup", _surface)
	# Two delicate crossed steam planes driven by prop_steam.gdshader.
	mug_steam = _part(coffee_mug, "Steam")
	mug_steam.position = Vector3(0, .20, 0)
	for angle in [0.25, 1.82]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 10
		var w := .052
		var h := .22
		for r in segs:
			var v0 := float(r) / segs
			var v1 := float(r + 1) / segs
			var y0 := v0 * h
			var y1 := v1 * h
			var w0 := w * (0.55 + 0.55 * v0)
			var w1 := w * (0.55 + 0.55 * v1)
			st.set_uv(Vector2(0, v0)); st.add_vertex(Vector3(-w0, y0, 0))
			st.set_uv(Vector2(1, v0)); st.add_vertex(Vector3(w0, y0, 0))
			st.set_uv(Vector2(1, v1)); st.add_vertex(Vector3(w1, y1, 0))
			st.set_uv(Vector2(0, v0)); st.add_vertex(Vector3(-w0, y0, 0))
			st.set_uv(Vector2(1, v1)); st.add_vertex(Vector3(w1, y1, 0))
			st.set_uv(Vector2(0, v1)); st.add_vertex(Vector3(-w1, y1, 0))
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = st.commit()
		mesh_inst.material_override = _steam_mat
		mesh_inst.rotation.y = angle
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mug_steam.add_child(mesh_inst)


func _build_ticker_tape() -> void:
	# Undulating cream ticker tape curling out of the CRT printer slot onto the felt.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 24
	var half_w := .078
	for i in steps:
		var u0 := float(i) / steps
		var u1 := float(i + 1) / steps
		var p0 := _tape_point(u0)
		var p1 := _tape_point(u1)
		var n0 := Vector3(0, 1, 0.35 * (1.0 - u0)).normalized()
		var n1 := Vector3(0, 1, 0.35 * (1.0 - u1)).normalized()
		var col0 := Color("e2cfa6") if i % 2 == 0 else Color("d6bf92")
		var col1 := Color("d6bf92") if i % 2 == 0 else Color("e2cfa6")
		st.set_normal(n0); st.set_color(col0); st.set_uv(Vector2(0, u0)); st.add_vertex(p0 + Vector3(-half_w, 0, 0))
		st.set_normal(n0); st.set_color(col0); st.set_uv(Vector2(1, u0)); st.add_vertex(p0 + Vector3(half_w, 0, 0))
		st.set_normal(n1); st.set_color(col1); st.set_uv(Vector2(1, u1)); st.add_vertex(p1 + Vector3(half_w, 0, 0))
		st.set_normal(n0); st.set_color(col0); st.set_uv(Vector2(0, u0)); st.add_vertex(p0 + Vector3(-half_w, 0, 0))
		st.set_normal(n1); st.set_color(col1); st.set_uv(Vector2(1, u1)); st.add_vertex(p1 + Vector3(half_w, 0, 0))
		st.set_normal(n1); st.set_color(col1); st.set_uv(Vector2(0, u1)); st.add_vertex(p1 + Vector3(-half_w, 0, 0))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "PaperTape"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ticker_tape.add_child(mi)


static func _tape_point(u: float) -> Vector3:
	var z := u * .36
	var y := lerpf(.138, .006, smoothstep(0.0, 0.55, u)) + .012 * sin(u * PI * 2.5) * smoothstep(0.35, 1.0, u)
	var x := .026 * sin(u * PI * 1.4)
	return Vector3(x, y, z)


func _build_tokens() -> void:
	# 1. Insurance brass shield paperweight.
	var ins := Batch.new()
	ins.turn([[.075, 0], [.082, .008], [.076, .036], [.058, .048], [.030, .052]], 8, GOLD, BRASS)
	ins.turn([[.052, .048], [.046, .056], [.018, .062]], 16, Color("143828"), PLATE)
	ins.commit(token_insurance, "Brass shield weight", _surface)
	token_insurance.visible = false
	# 2. Telegraph slip (yellow Western Union style strip).
	var wire := Batch.new()
	wire.box(Vector3(0, .004, 0), Vector3(.30, .005, .17), .004, Color("e6c86e"), PLATE, Basis(Vector3.UP, .22), 8)
	wire.box(Vector3(0, .008, -.055), Vector3(.27, .003, .024), .002, Color("6d2415"), 0, Basis(Vector3.UP, .22), 8)
	wire.commit(token_wire, "Telegraph slip", _surface)
	token_wire.visible = false
	# 3. Clearing house green receipt voucher.
	var clr := Batch.new()
	clr.box(Vector3(0, .004, 0), Vector3(.28, .005, .16), .004, Color("a9cfa9"), PLATE, Basis(Vector3.UP, -.18), 8)
	clr.box(Vector3(0, .008, -.048), Vector3(.24, .003, .022), .002, Color("18422b"), 0, Basis(Vector3.UP, -.18), 8)
	clr.commit(token_clearing, "Clearing voucher", _surface)
	token_clearing.visible = false
	# 4. Audit night crimson leather dossier with brass corners & wax seal.
	var aud := Batch.new()
	var arot := Basis(Vector3.UP, .24)
	aud.box(Vector3(0, .014, 0), Vector3(.34, .024, .44), .010, Color("5a1614"), BAKELITE, arot, 12)
	aud.box(Vector3(0, .027, 0), Vector3(.295, .004, .395), .005, GOLD, BRASS, arot, 12)
	aud.box(Vector3(0, .029, 0), Vector3(.280, .004, .380), .004, Color("6c1d18"), BAKELITE, arot, 12)
	aud.turn([[.042, .029], [.044, .038], [.035, .042]], 20, Color("b82216"), PLATE, arot * Vector3(.055, 0, .105), Basis.IDENTITY)
	aud.commit(token_audit, "Audit folder", _surface)
	token_audit.visible = false
