extends Node3D
## One set, one continuous camera. Screen and ticket text are viewport textures.
## 2D controls are anchored by the same projection as their physical counterparts.
const M = preload("res://office_mesh.gd")
const City = preload("res://rain_city.gd")
const Props = preload("res://trader_props.gd")
const Surface = preload("res://quote_surface.gd")
const Logo = preload("res://gilt.png")
const Marquee = preload("res://marquee.gd")
const Pix = preload("res://pixel_ui.gd")
const GLASS := Vector2(1.70,.974)
const CARD := Vector2(.34,.523)
const KEYS := ["long","short","one","two","four"]
const LABELS := {"resume":"继续游戏","deal":"开始游戏","new":"开局设置","archive":"收藏图鉴","menu":"设置","help":"玩法练习"}
var city := City.new()
var props := Props.new()
var camera := Camera3D.new()
var view: SubViewport
var transition:=preload("res://desk_transition.gd").new()
var backdrop: TextureRect
var defocus:=ColorRect.new()
var effect := ShaderMaterial.new()
var panel: Node3D
var pad: Node3D
const MOON := City.MOON
var folio:Node3D
var stand:Node3D
var brass_index:Node3D
var legend:Node2D
var legends_atlas:Node2D
const TRAY_KEYS := ["draw_stack","discard_stack"]
const TRAY_FACE := Vector2(.444,.098)
var trays:Array[Node3D]=[]
var tray_labels:Array[Node2D]=[]
var tray_pages:Array[Node3D]=[]
const PLATE:=Vector2(.628,.134)
var contact_shadows:Array[MeshInstance3D]=[]
var gold:=ShaderMaterial.new()
var iron:=ShaderMaterial.new()
var tickets: Array[Node3D]=[]
var caps: Array[Node3D]=[]
var printheads: Array[Node2D]=[]
var reverse: SubViewport
var recall: SubViewport
var backs: Array[MeshInstance3D]=[]
var light := OmniLight3D.new()
var warm := SpotLight3D.new()
var window := OmniLight3D.new()
var rim := DirectionalLight3D.new()
var bulb := OmniLight3D.new()
var air := ShaderMaterial.new()
var dust := GPUParticles3D.new()
var lean := Vector2.ZERO
var push := 0.
var commands := {}
var tension := 0.
var stack: Node3D
var strut: Node3D
var contract_page: Node3D
var carbon: Node2D
var seal: Node3D
var signed_at := -10.
var was_signed := false
var hover_lift := 0.
var played_from := Transform3D.IDENTITY
var last_turn := -10.
const SLIP := Vector2(.688,.466)
const TUBE := Vector2(840,480)
const LAMP_POWER := 2.9
var key_faces: Array[ShaderMaterial]=[]
var travel := 0.
var fast_track := false
var last_day := -1
var dealt_at := 0.
var slate:=M.paint("283043")
var black:=M.paint("0a0806")
var ivory:=M.paint("c1b9a3")

func install(d:Node2D)->void:
	view=SubViewport.new()
	view.own_world_3d=true
	view.positional_shadow_atlas_size=2048
	view.msaa_3d=Viewport.MSAA_DISABLED
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	d.add_child(view)
	view.add_child(self)
	backdrop=TextureRect.new()
	backdrop.name="Rain"
	backdrop.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.texture=view.get_texture()
	backdrop.stretch_mode=TextureRect.STRETCH_SCALE
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	backdrop.z_index=-3
	effect.shader=preload("res://desk_finish.gdshader")
	backdrop.material=effect
	d.add_child(backdrop)
	defocus.z_index=-2
	defocus.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var lens:=ShaderMaterial.new()
	lens.shader=preload("res://desk_focus.gdshader")
	defocus.material=lens
	d.add_child(defocus)
	transition.install(d)
	add_child(city)
	city.build()
	add_child(props)
	props.build()
	add_child(camera)
	camera.far=144.
	camera.current=true
	_lights()
	_room(d)
	_air()
	_crt(d)
	_trays(d)
	_keys(d)
	_slips(d)
	resize(d)
	advance(d,0.)

# Never supersample the room. Keep an area cap on very large displays
# and rasterise the text independently at print resolution in _paper().
static func render_extent(native:Vector2i)->Vector2i:
	var size:=Vector2(native.max(Vector2i(2,2)))
	var density:=minf(1.,sqrt(3840.*2160./(size.x*size.y)))
	return Vector2i((size*density).round())

func resize(d:Node2D)->void:
	transition.resize_to(d)
	backdrop.position=-d.position
	backdrop.size=d.viewport_size()
	defocus.position=backdrop.position
	defocus.size=backdrop.size
	view.size=render_extent(d.get_viewport().size)
	_track(d)

func _lights()->void:
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.background_color=Color("040a11")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("1b2733")
	env.ambient_light_energy=.052
	var reflection:=ShaderMaterial.new()
	reflection.shader=preload("res://office_reflections.gdshader")
	env.sky=Sky.new()
	env.sky.radiance_size=Sky.RADIANCE_SIZE_256
	env.sky.sky_material=reflection
	# Compatibility multiplies sky specular by the ambient energy as well.
	# Calibrate the cubemap independently of the dark, constant ambient.
	env.background_energy_multiplier=.68/env.ambient_light_energy
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	# The canvas pass handles the film curve once, after the glass and paper.
	world.environment=env
	add_child(world)
	rim.rotation_degrees=Vector3(-45,129,0)
	rim.light_color=Color("85a4bf")
	rim.light_energy=.31
	rim.shadow_enabled=false
	add_child(rim)
	# Bias the virtual source above the lip and towards the player to graze
	# the upward-facing stock. The much smaller bulb only catches the socket.
	warm.position=Vector3(1.36,1.64,.68)
	warm.light_color=Color("ffdbb8")
	warm.light_energy=LAMP_POWER
	warm.shadow_enabled=true
	warm.shadow_bias=.024
	warm.shadow_normal_bias=.48
	warm.spot_range=4.
	warm.spot_angle=58.
	warm.spot_attenuation=1.85
	warm.spot_angle_attenuation=2.1
	add_child(warm)
	warm.look_at(Vector3(.48,.04,.44))
	bulb.position=Vector3(1.584,1.08,-.322)
	bulb.light_color=Color("ffb355")
	bulb.light_energy=.07
	bulb.omni_range=.47
	add_child(bulb)
	window.position=Vector3(-1.65,1.23,.72)
	window.omni_attenuation=.49
	window.light_color=Color("779bbb")
	window.light_energy=.31
	window.omni_range=3.
	add_child(window)
	light.position=Vector3(0,.78,.10)
	light.omni_range=1.68
	add_child(light)

func _air()->void:
	var cone:=CylinderMesh.new()
	cone.top_radius=.22
	cone.bottom_radius=.83
	cone.height=1.
	cone.cap_top=false
	cone.cap_bottom=false
	air.shader=preload("res://lamp_air.gdshader")
	var beam:=M.mesh(props.lamp,Vector3(-.28,.53,.28),cone,air)
	beam.basis=Basis(Vector3.RIGHT,Vector3(.56,1.,-.49),Vector3.BACK)
	beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drift:=ParticleProcessMaterial.new()
	drift.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents=Vector3(.58,.32,.42)
	drift.gravity=Vector3.ZERO
	drift.direction=Vector3(-.6,.52,.31)
	drift.spread=55.
	drift.initial_velocity_min=.018
	drift.initial_velocity_max=.057
	drift.scale_min=.42
	drift.scale_max=1.
	var fade:=Gradient.new()
	fade.offsets=PackedFloat32Array([0.,.23,.68,1.])
	fade.colors=PackedColorArray([Color("ffce8200"),Color("ffce827d"),Color("ffdc9a54"),Color("ffce8200")])
	drift.color_ramp=GradientTexture1D.new()
	drift.color_ramp.gradient=fade
	var speck:=QuadMesh.new()
	speck.size=Vector2.ONE*.005
	var mote:=M.paint("ffffff",true)
	mote.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mote.vertex_color_use_as_albedo=true
	mote.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mote.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	speck.material=mote
	dust.draw_pass_1=speck
	dust.process_material=drift
	dust.position=Vector3(1.23,.54,-.03)
	dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.amount=47
	dust.lifetime=6.
	dust.preprocess=3.
	dust.fixed_fps=24
	add_child(dust)

func _room(d:Node2D)->void:
	gold.shader=preload("res://night_metal.gdshader")
	gold.set_shader_parameter("gilded",true)
	iron.shader=gold.shader
	var mahogany:=ShaderMaterial.new()
	mahogany.shader=preload("res://desk_veneer.gdshader")
	M.box(self,Vector3(0,-.087,-.06),Vector3(4.98,.142,3.22),mahogany)
	var felt:=ShaderMaterial.new()
	felt.shader=preload("res://night_felt.gdshader")
	M.box(self,Vector3(0,-.009,.152),Vector3(4.53,.018,2.52),felt)
	for s in [-1.,1.]:
		M.box(self,Vector3(s*2.24,.001,.15),Vector3(.004,.002,2.48),gold)
		M.box(self,Vector3(0,.001,.15+1.24*s),Vector3(4.48,.002,.004),gold)
		M.box(self,Vector3(1.8*s,-.8,0),Vector3(.96,1.34,2.75),mahogany)
		for j in 3:
			M.box(self,Vector3(1.8*s,-.36-.41*j,1.39),Vector3(.92,.385,.06),mahogany)
			M.box(self,Vector3(1.8*s,-.31-.41*j,1.45),Vector3(.26,.048,.05),gold)
	M.box(self,Vector3(0,-1.47,1),Vector3(13,.12,9),slate)
	M.box(self,Vector3(5.54,1.58,-2.16),Vector3(5.59,6.7,.15),M.paint("060906",true))
	for j in 16:
		M.box(self,Vector3(4.83,.96+.14*j,-2.07),Vector3(4.1,.05,.025),M.paint("0a110f",true))
	# Leave the receiver and dial visible above the standing index.
	props.phone.position=Vector3(-1.674,.313,-.863)
	props.phone.rotation.y=.325
	props.bell.position=Vector3(1.308,.004,.586)
	props.bell.scale=Vector3.ONE*.738
	props.bell.rotation.y=-.38
	props.lamp.position=Vector3(1.584,0,-.392)
	props.lamp.scale.y=1.057
	props.chair.visible=false
	M.box(self,Vector3(-1.67,.156,-.853),Vector3(.874,.312,.715),iron)
	var occlusion:=ShaderMaterial.new()
	occlusion.shader=preload("res://contact.gdshader")
	for patch:Vector4 in [Vector4(0,-.5,2.55,1.75),Vector4(-1.54,-.6,1.28,1.36),
			Vector4(1.31,.59,.94,.95),Vector4(1.58,-.39,.91,.91),Vector4(-1.25,.78,.94,.83),
			Vector4(0,.9,2.,.77)]:
		var contact:=M.panel(self,Vector3(patch.x,.003,patch.y),Vector2(patch.z,patch.w),occlusion)
		contact.rotation.x=-PI*.5
	# A folded district chart is also the way to inspect the next branches.
	folio=M.part(self,Vector3(-1.521,.39,.066))
	folio.rotation=Vector3(-.459,.39,-.025)
	folio.scale=Vector3(.975,.917,1.)
	# Lacquered stand, brass foot and rolled leather lip behind the folded map.
	var binder:=Props.Batch.new()
	var forward:=Basis(Vector3.RIGHT,PI*.5)
	binder.box(Vector3(0,0,-.048),Vector3(.749,.048,.423),.028,Color("51270e"),Props.WOOD,forward)
	binder.box(Vector3(0,0,-.026),Vector3(.736,.012,.416),.017,Props.GOLD,Props.BRASS,forward)
	binder.box(Vector3(0,-.2,.004),Vector3(.746,.06,.033),.012,Props.BLACK,Props.BAKELITE,forward)
	binder.box(Vector3(0,-.193,.034),Vector3(.722,.005,.004),.001,Props.GOLD,Props.BRASS,forward)
	for signum in [-1.,1.]:
		binder.box(Vector3(.331*signum,.124,0),Vector3(.028,.053,.187),.009,Props.GOLD,Props.BRASS,forward)
		binder.box(Vector3(.331*signum,.083,.026),Vector3(.014,.006,.072),.005,Props.BLACK,Props.BAKELITE,forward)
	binder.commit(folio,"Register clip",props._surface)
	var leg:=Props.Batch.new()
	for signum in [-1.,1.]:
		leg.turn([[.061,0],[.067,.018],[.051,.033],[.026,.046],[.026,.244],[.042,.254],[.042,.282]],16,Props.GOLD,Props.BRASS,Vector3(.24*signum,0,0))
	leg.box(Vector3(0,.02,0),Vector3(.722,.04,.188),.025,Props.BLACK,Props.BAKELITE)
	stand=leg.commit(self,"Folio stand",props._surface)
	stand.position=Vector3(-1.553,0,-.064)
	stand.rotation.y=.39
	var chart:=M.paint("917041")
	chart.albedo_texture=preload("res://financial_district.png")
	chart.emission_enabled=true
	chart.emission_texture=chart.albedo_texture
	chart.emission=Color("593816")
	chart.emission_energy_multiplier=.31
	chart.uv1_scale=Vector3(.61,.82,1)
	chart.uv1_offset=Vector3(.19,.09,0)
	for i in 3:
		M.box(folio,Vector3(.007*i,-.006*i,-.02+.006*i),Vector3(.694,.384,.006),M.paint("a7834e"))
	M.panel(folio,Vector3.ZERO,Vector2(.693,.383),chart)
	# Leave the actual junction clear below the brass binding.
	var origin:=Vector3(0,-.127,.008)
	for point in [Vector3(-.157,-.004,.008),Vector3(.157,-.004,.008),origin]:
		if point!=origin:
			var link:=M.box(folio,(origin+point)*.5,Vector3(.0075,origin.distance_to(point),.004),black)
			link.rotation.z=-atan2(point.x,point.y-origin.y)
		M.disc(folio,point,.025,.007,black).rotation.x=PI*.5
		M.disc(folio,point+Vector3.BACK*.008,.021,.011,gold).rotation.x=PI*.5
		M.disc(folio,point+Vector3.BACK*.016,.013,.009,M.paint("761708" if point==origin else "18291a",true)).rotation.x=PI*.5
	brass_index=M.part(folio,Vector3(0,.111,.021),"Binding")
	M.box(brass_index,Vector3.ZERO,Vector3(PLATE.x+.013,PLATE.y+.01,.019),iron)
	var vp:=SubViewport.new()
	vp.disable_3d=true
	vp.size=Vector2i(792,162)
	vp.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(vp)
	legend=preload("res://folio_tabs.gd").new()
	legend.desk=d
	vp.add_child(legend)
	_print(brass_index,Vector3(0,0,.011),PLATE,vp)
	_contract(d)

func _contract(d:Node2D)->void:
	# Hinge the carbon copies on a slanted metal rest. The top leaf can
	# tilt independently while the clip and the other leaves stay put.
	stack=M.part(self,Vector3(1.416,.557,.015),"Contracts")
	stack.rotation=Vector3(-.56,-.41,.018)
	M.box(stack,Vector3(0,0,-.043),Vector3(.694,.473,.044),iron)
	strut=M.part(stack,Vector3(0,0,-.076),"Strut")
	M.disc(strut,Vector3(0,-.284,0),.028,.546,gold)
	M.box(strut,Vector3(0,-.535,0),Vector3(.56,.038,.26),iron)
	for j in 4:
		var copy:=M.part(stack,Vector3(0,0,-.017+j*.004))
		copy.rotation.z=sin(1.94*j)*.042
		M.box(copy,Vector3.ZERO,Vector3(.683,.45,.004),M.paint("b89b69" if j%2==0 else "8e6944"))
	contract_page=M.part(stack,Vector3.ZERO,"Original")
	var vp:=SubViewport.new()
	vp.disable_3d=true
	vp.size=Vector2i(840,568)
	vp.size_2d_override=Vector2i(420,284)
	vp.size_2d_override_stretch=true
	vp.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(vp)
	carbon=preload("res://contract_slip.gd").new()
	carbon.desk=d
	vp.add_child(carbon)
	_print(contract_page,Vector3.ZERO,SLIP,vp)
	M.box(stack,Vector3(0,.22,.007),Vector3(.163,.046,.018),gold)
	M.box(stack,Vector3(0,.226,.019),Vector3(.11,.009,.01),iron)
	seal=M.part(contract_page,Vector3(.222,-.14,.004),"Wax")
	var wax:=M.paint("871f12")
	wax.roughness=.35
	var die:=M.paint("bd5632")
	die.roughness=.54
	for i in 12:
		var p:=Vector2.from_angle(i*TAU/12.)*.044
		M.disc(seal,Vector3(p.x,p.y,0),.021+.005*sin(i*2.6),.006,wax).rotation.x=PI*.5
	M.disc(seal,Vector3.ZERO,.054,.016,wax).rotation.x=PI*.5
	M.disc(seal,Vector3.BACK*.009,.045,.004,die).rotation.x=PI*.5
	M.disc(seal,Vector3.BACK*.012,.041,.004,wax).rotation.x=PI*.5
	for s in [-1,1]:
		M.box(seal,Vector3(.012*s,0,.016),Vector3(.007,.047,.005),die).rotation.z=-s*.5

func _print(host:Node3D,at:Vector3,size:Vector2,source:SubViewport)->MeshInstance3D:
	var stock:=ShaderMaterial.new()
	stock.shader=preload("res://security_paper.gdshader")
	stock.set_shader_parameter("face",source.get_texture())
	return M.panel(host,at,size,stock)

func _paper(d:Node2D,i:int)->SubViewport:
	var vp:=SubViewport.new()
	vp.disable_3d=true
	# The tube occupies about 45% of UHD width. Oversample the print
	# separately from the room and only redraw an impression on change.
	vp.size=Vector2i(2100,1200) if i==-1 else Vector2i(640,832)
	vp.size_2d_override=Vector2i(840,480) if i==-1 else Vector2i(320,416)
	vp.size_2d_override_stretch=true
	vp.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(vp)
	var surface:=Surface.new()
	surface.desk=d
	surface.index=i
	vp.add_child(surface)
	printheads.append(surface)
	return vp

func _crt(d:Node2D)->void:
	M.box(self,Vector3(0,.145,-.56),Vector3(1.58,.286,.89),iron)
	# Ticker printer housed under the cathode tube.
	M.box(self,Vector3(0,.146,-.101),Vector3(1.548,.184,.042),black)
	for signum in [-1.,1.]:
		for i in 7:
			M.box(self,Vector3(signum*(.444+i*.044),.149,-.077),Vector3(.014,.11,.009),iron)
		M.box(self,Vector3(0,.145+signum*.052,-.079),Vector3(.667,.004,.01),gold)
	M.box(self,Vector3(0,.145,-.075),Vector3(.64,.055,.011),iron)
	M.box(self,Vector3(0,.145,-.067),Vector3(.605,.032,.009),black)
	var crt:=M.part(self,Vector3(0,.935,-.18),"Terminal")
	crt.rotation.x=-.119
	# Rolled lip, narrow brass inlay, bevelled inner gasket and deep glass.
	var sections:=[Vector4(1.47,1.02,-1.01,.154),Vector4(2.11,1.24,-.53,.136),
		Vector4(2.11,1.24,-.088,.136),Vector4(2.095,1.223,-.040,.134),
		Vector4(2.053,1.19,-.011,.132),Vector4(1.998,1.154,0,.126),
		Vector4(1.837,1.108,0,.12),Vector4(1.814,1.084,.009,.115),
		Vector4(1.786,1.062,.008,.109),Vector4(1.754,1.029,-.024,.098),
		Vector4(1.71,.992,-.043,.094),Vector4(1.692,.967,-.047,.087)]
	for i in sections.size()-1:
		M.bevel(crt,sections[i],sections[i+1],gold if i in [6,7,8] else (black if i>=9 else iron))
	M.panel(crt,Vector3(0,0,-1.008),Vector2(1.37,.92),iron)
	panel=M.part(crt,Vector3(0,0,-.048),"Phosphor")
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://phosphor_glass.gdshader")
	glass.set_shader_parameter("quote",_paper(d,-1).get_texture())
	printheads[0].glass=glass
	M.panel(panel,Vector3.ZERO,GLASS,glass)
	for signum:int in [-1,1]:
		for i in 12:
			M.box(crt,Vector3(1.056*signum,-.33+.062*i,-.288),Vector3(.004,.027,.297),black)
		for i in 7:
			M.box(crt,Vector3(.96*signum,.048+.044*i,.003),Vector3(.083,.021,.007),black)
		for j in 2:
			var knob:=M.part(crt,Vector3(.954*signum,-.125-j*.179,.004))
			knob.rotation.x=PI*.5
			M.disc(knob,Vector3.ZERO,.068,.02,black)
			M.disc(knob,Vector3.UP*.016,.061,.023,gold)
			M.disc(knob,Vector3.UP*.04,.052,.044,iron)
			M.box(knob,Vector3(.001,.063,-.03),Vector3(.006,.002,.026),gold)
		M.disc(crt,Vector3(signum*.956,-.453,.004),.027,.015,M.paint("cbf789" if signum>0 else "ffaa40",true)).rotation.x=PI*.5

func _trays(d:Node2D)->void:
	for slot in 2:
		var tray:=M.part(self,Vector3((slot*2-1)*.508,.308,.023),TRAY_KEYS[slot])
		tray.rotation.x=-.37
		trays.append(tray)
		M.box(tray,Vector3(0,-.062,-.089),Vector3(.477,.029,.217),iron)
		M.box(tray,Vector3(0,0,-.008),Vector3(.465,.112,.015),gold)
		var pile:=M.part(tray,Vector3.ZERO)
		tray_pages.append(pile)
		for j in 6:
			var sheet:=M.box(pile,Vector3(0,.054+j*.005,-.089),Vector3(.414,.004,.156),M.paint("b68d5d" if j%2==0 else "71512e"))
			sheet.rotation.y=sin(j*1.8)*.036
		var vp:=SubViewport.new()
		vp.disable_3d=true
		vp.size=Vector2i(440,96)
		vp.render_target_update_mode=SubViewport.UPDATE_ONCE
		add_child(vp)
		var label:=preload("res://pile_label.gd").new()
		label.desk=d
		label.slot=slot
		vp.add_child(label)
		tray_labels.append(label)
		_print(tray,Vector3.ZERO,TRAY_FACE,vp)

func _feed(d:Node2D)->void:
	for i in 2:
		var tray:=trays[i]
		tray.visible=d.game.has_piles() and travel>.35
		if not tray.visible: continue
		tray.position.y=.308-.51*(1.-smoothstep(.35,.87,travel))
		var count:int=d.game.draw_pile.size() if i==0 else d.game.discard_pile.size()
		tray_labels[i].refresh(count,d.hover==TRAY_KEYS[i] and d.overlay=="")
		var leaves:=tray_pages[i]
		for j in leaves.get_child_count():
			leaves.get_child(j).visible=j<count

func _keys(d:Node2D)->void:
	# A single ink mask for all keys. Perspective and key travel
	# apply to the inscriptions during the entire move from the window.
	var ink:=SubViewport.new()
	ink.disable_3d=true
	ink.size=Vector2i(864,480)
	ink.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(ink)
	legends_atlas=preload("res://folio_tabs.gd").new()
	legends_atlas.desk=d
	legends_atlas.keys=true
	ink.add_child(legends_atlas)
	# The base and the independently sprung key tops are rigid assemblies.
	pad=M.part(self,Vector3(-1.25,.195,.742),"OrderPad")
	pad.rotation=Vector3(-.785,.357,.01)
	pad.scale=Vector3(.82,.966,1.)
	var base:=Props.Batch.new()
	var forward:=Basis(Vector3.RIGHT,PI*.5)
	base.box(Vector3(0,0,-.04),Vector3(.63,.132,.541),.056,Props.BLACK,Props.BAKELITE,forward)
	base.box(Vector3(0,0,.022),Vector3(.623,.009,.533),.043,Props.GOLD,Props.BRASS,forward)
	base.box(Vector3(0,0,.032),Vector3(.618,.026,.529),.041,Color("231d14"),Props.BAKELITE,forward)
	base.box(Vector3(0,0,.047),Vector3(.583,.014,.465),.03,Color("070905"),0,forward)
	for sx in [-1.,1.]:
		for sy in [-1.,1.]:
			base.turn([[.012,0],[.011,.005],[.009,.007]],12,Props.GOLD,Props.BRASS,Vector3(.265*sx,.242*sy,.045),forward)
	for i in KEYS.size():
		var x:float=(i-.5)*.287 if i<2 else (i-3)*.191
		var y:=.114 if i<2 else -.114
		base.box(Vector3(x,y,.054),Vector3(.278 if i<2 else .183,.009,.222),.03,Color("180e08"),Props.BAKELITE,forward)
		var k:=M.part(pad,Vector3(x,y,.101))
		if i>=2: k.scale.x=.66
		caps.append(k)
		var cap:=Props.Batch.new()
		cap.turn([[.016,-.064],[.022,-.058],[.022,-.049],[.016,.011],[.015,.021],[.012,.027],[.008,.032]],
				24,Color("221f1c"),Props.BAKELITE,Vector3.ZERO,forward,Vector2(.112,.082))
		cap.turn([[.015,.018],[.015,.022],[.014,.023]],24,Props.GOLD,Props.BRASS,Vector3.ZERO,forward,Vector2(.112,.082),false)
		cap.commit(k,"Moulded resin",props._surface)
		var face:=ShaderMaterial.new()
		face.shader=preload("res://order_glaze.gdshader")
		face.set_shader_parameter("letters",ink.get_texture())
		face.set_shader_parameter("tile",Vector2(i if i<2 else i-2,0 if i<2 else 1))
		key_faces.append(face)
		M.panel(k,Vector3(0,0,.033),Vector2(.235,.169),face)
	base.commit(pad,"Desk register",props._surface)

func _slips(d:Node2D)->void:
	reverse=_paper(d,-2)
	recall=_paper(d,-3)
	for i in 5:
		var ticket:=M.part(self,Vector3.ZERO,"Ticket%d"%i)
		ticket.rotation_order=EULER_ORDER_XYZ
		tickets.append(ticket)
		M.box(ticket,Vector3.ZERO,Vector3(CARD.x,CARD.y,.008),M.paint("ceaa6c"))
		_print(ticket,Vector3(0,0,.0045),CARD,_paper(d,i))
		var back:=_print(ticket,Vector3(0,0,-.0045),CARD,reverse)
		back.rotation.y=PI
		backs.append(back)
		var shade:=ShaderMaterial.new()
		shade.shader=preload("res://contact.gdshader")
		var contact:=M.panel(self,Vector3.ZERO,Vector2(.52,.51),shade)
		contact.rotation.x=-PI*.5
		contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		contact_shadows.append(contact)


func _at_window(d:Node2D)->bool:
	return d.screen in ["title","won","lost"]

func moving(d:Node2D)->bool:
	return not d.calm and (travel!=(0. if _at_window(d) else 1.) or (push>0. and d.overlay==""))

func skip()->void:
	fast_track=true

func _track(d:Node2D)->void:
	var t:=smoother(travel)
	var zoom:=smoother(push)
	var eye:=Vector3(2.975,1.479,3.958).lerp(Vector3(0,1.545,2.735),t)
	eye+=Vector3(-.29,.236,.37)*sin(t*PI)
	var aim:=Vector3(-.443,.44,-.105).lerp(Vector3(0,.56,0),t)
	if not d.calm:
		var sway:=Vector3(lean.x,lean.y+.008*sin(.92*d.clock),0.)
		eye+=sway+Vector3(.022*sin(.38*d.clock),.009*sin(.58*d.clock),0.)*(1.-t)
		aim+=sway*.21
		var hit:float=d.clock-d.turning_at-.133
		if d.turned_card>=0 and hit>=0. and hit<.22:
			eye.y-=.011*exp(-19.*hit)*sin(71.*hit)
		var bell:float=d.title_ring if _at_window(d) else d.reel
		if bell>=0. and bell<.49:
			eye+=(aim-eye).normalized()*.064*sin(PI*bell/.49)*exp(-3.7*bell)
	# The glass is tilted. Approach along its actual normal so even the
	# bottom row of the terminal remains visible on narrow viewports.
	var close:=panel.global_position+panel.global_basis.z*1.37
	camera.position=eye.lerp(close,zoom)
	camera.look_at(aim.lerp(panel.global_position,zoom))
	var half:=deg_to_rad(lerpf(lerpf(16.3,22.,t),22.,zoom))
	camera.fov=rad_to_deg(2.*atan(tan(half)*maxf(1.,(16./9.)/backdrop.size.aspect())))
	effect.set_shader_parameter("terminal",zoom)
	effect.set_shader_parameter("near_desk",maxf(zoom,smoothstep(0.,.54,travel)))
	effect.set_shader_parameter("lamp",camera.unproject_position(props.lamp.to_global(Vector3(0,1.065,.018)))/Vector2(view.size))
	props.bell.rotation.y=lerpf(.48,-.42,t)
	props.bell.scale=Vector3.ONE*lerpf(1.055,.71,t)
	folio.rotation.x=lerpf(-1.48,-.459,t)
	folio.position.y=lerpf(.08,.39,t)
	stand.scale.y=maxf(.001,t)
	pad.position.y=.195-.46*(1.-smoothstep(.10,.61,travel))
	pad.visible=travel>.16

func smoother(t:float)->float:
	return t*t*t*(t*(6.*t-15.)+10.)

func _cards(d:Node2D,dt:float)->void:
	var g=d.game
	var title:=_at_window(d)
	if last_day!=g.day or title:
		last_day=g.day
		dealt_at=d.clock-d.elapsed
	var opening:=smoothstep(.25,.78,travel)
	for i in tickets.size():
		var ticket:=tickets[i]
		var in_hand:bool=i<g.hand.size() and not title
		ticket.visible=(travel<.55 and i<=1) or in_hand
		contact_shadows[i].visible=ticket.visible
		if not ticket.visible: continue
		var used:bool=i in g.used and in_hand
		var latest:bool=used and g.used.back()==i and d.selected<0 and d.reel<0
		var ink:ShaderMaterial=backs[i].material_override
		var texture:ViewportTexture=(recall if latest else reverse).get_texture()
		if ink.get_shader_parameter("face")!=texture: ink.set_shader_parameter("face",texture)
		var focus:bool=d.selected==i and not used
		var over:bool=d.hover=="card%d"%i and not used and g.used.size()<g.play_limit() and d.overlay==""
		var fresh:bool=i==g.fresh_slot and d.new_prize in ["card","upgrade"]
		# Clear the printed samples first. The other three enter from the
		# near edge in separate lanes. This choreography never picks a card.
		var slot_time:float=[.24,.32,.50,.54,.47][i]
		var entry:=smoothstep(slot_time,slot_time+.37,travel)
		var redraw:bool=g.day>1 and g.has_piles() and not fresh and travel>=1.
		var hand_age:float=d.clock-dealt_at
		# The tray is on the left. Give the longest throw a head start,
		# so consecutive slips spread apart before they turn face up.
		var t:=minf(smoothstep(.04,.45,hand_age-(4-i)*.049),entry)
		if fresh: t=smoothstep(.042,.60,hand_age)
		if title or d.calm: t=0. if title else 1.
		var offset:float=i-(g.hand.size()-1.)*.5
		var height:=.218 if used else .358-offset*offset*.009+.006*sin(i*4.)
		height+=maxf(-offset,0.)*.009
		height+=.086 if focus else (.046 if over else 0.)
		var target:=Vector3(offset*.365,height,.863+.008*offset*offset if not used else .81)
		var tilt:=-.845 if not used else -.996
		var yaw:=PI+.10 if used else -.074*offset+.066
		if focus or over:
			tilt-=.065
			yaw+=.098
			target.z+=.049
		if latest and d.hover=="undo": target.y+=.032
		var pose:=Vector3(tilt,yaw,-offset*(.035 if used else .095)+.018*sin(7.*i))
		var weight:=1. if d.calm or dt>.3 else 1.-exp(-dt*19.)
		var age:float=d.clock-d.turning_at
		if used and d.turned_card==i and age<.29 and not d.calm:
			if last_turn!=d.turning_at:
				played_from=ticket.transform
				last_turn=d.turning_at
			# Accelerate into the desk and hold the contact pose for 42 ms.
			# This local hit-stop never stalls input, the tape or the ledger.
			var fall:=clampf(age/.133,0.,1.)
			var release:=clampf((age-.175)/.115,0.,1.)
			ticket.position=played_from.origin.lerp(target,fall*fall)
			ticket.position.y+=.064*sin(PI*fall)+.014*sin(PI*release)
			var start:=played_from.basis.orthonormalized().get_euler(EULER_ORDER_XYZ)
			ticket.rotation=start.lerp(pose,smoothstep(0.,1.,fall))
		elif t<1. and (not used or d.turned_card!=i):
			var flip:=fresh or i>1 or redraw
			var rest:=Vector3(target.x*1.12,.05,2.14) if flip else Vector3(.196+i*.32,.032+.021*i,1.011)
			if redraw: rest=Vector3(-.508,.286,.19)
			var turn:=Vector3(-PI*.48,PI+pose.y if flip and not used else .34-i*.3,0.)
			var lift:=.16 if fresh else .075
			ticket.position=rest.lerp(target,t)+Vector3.UP*(lift*sin(t*PI))
			ticket.rotation=turn.lerp(pose,t)
			if flip:
				ticket.position.x=lerpf(rest.x,target.x,smoothstep(0.,.76,t))
				ticket.rotation.y=lerpf(turn.y,pose.y,smoothstep(.37,.94,t))
				ticket.position.z+=.035*offset*sin(PI*t)
		else:
			ticket.rotation=ticket.rotation.lerp(pose,weight)
			ticket.position=ticket.position.lerp(target,weight)
		var enlarge:=1.+(.058 if focus else .033 if over else 0.)
		var sample_size:=1.536 if i<2 else 1.
		ticket.scale=ticket.scale.lerp(Vector3.ONE*lerpf(sample_size,enlarge,opening),weight)
		var foot:=ticket.to_global(Vector3(0,-CARD.y*.5,0))
		var contact:=contact_shadows[i]
		contact.position=Vector3(foot.x-.023,.004,foot.z-.049)
		contact.rotation.y=ticket.rotation.y
		contact.scale=Vector3(1.,.76 if used else .52,1.)

func _copies(d:Node2D,q:Dictionary,dt:float)->bool:
	var g=d.game
	var offer:bool=d.screen=="trade" and not g.contract.is_empty() and (g.used.is_empty() or g.signed_contract)
	var lift:bool=offer and d.hover=="contract" and d.overlay==""
	hover_lift=lerpf(hover_lift,1. if lift else 0.,1. if d.calm else 1.-exp(-16.*dt))
	var rise:=smoothstep(.1,.83,travel) if offer else 0.
	stack.position=Vector3(1.421,.089,-.003).lerp(Vector3(1.416,.557,.015),rise)
	stack.rotation.x=lerpf(-1.35,-.56,rise)
	stack.scale=Vector3.ONE*lerpf(.75,1.,rise)
	strut.rotation.x=-stack.rotation.x
	strut.scale.y=maxf(.001,(stack.position.y+.076*sin(stack.rotation.x))/(.554*stack.scale.y))
	contract_page.rotation.x=-.124*hover_lift
	contract_page.position.z=.028*hover_lift
	carbon.invalidate(offer,q.get("contract_met",false))
	seal.visible=offer and g.signed_contract
	if seal.visible and not was_signed: signed_at=d.clock-dt
	was_signed=seal.visible
	if seal.visible:
		var age:float=1. if d.calm else d.clock-signed_at
		var size:=.16+.84*smoothstep(0.,.105,age)+.16*sin(PI*smoothstep(.058,.22,age))
		seal.scale=Vector3.ONE*size
		seal.rotation.z=-.17+.32*(1.-smoothstep(0.,.19,age))
	return offer

func advance(d:Node2D,dt:float)->void:
	var g=d.game
	var settings:bool=d.overlay in d.Preferences.PAGES
	defocus.visible=not settings and (d.screen=="reward" or d.overlay!="")
	var goal:=0. if _at_window(d) else 1.
	# At full zoom both paths have the same eye, lens and target. Choose
	# the destination before pulling back instead of looping via the window.
	if push>=.97 and not settings and not d.opened_from_menu:
		travel=goal
	elif d.preparing and not d.calm and not settings:
		# The opening search normally finishes in the first third of the arc.
		# Ease into a hold on slower devices without exposing an empty desk.
		travel=move_toward(travel,.35,dt*minf(1.,absf(.35-travel)*6.)/1.5)
	else:
		travel=goal if d.calm else move_toward(travel,goal,dt/(.32 if fast_track else 1.5))
	var zoom:=1. if settings or d.opened_from_menu else 0.
	push=zoom if d.calm else move_toward(push,zoom,dt/(.18 if fast_track else .34))
	if travel==goal and push==zoom: fast_track=false
	var pointer:=Vector2.ZERO
	if not d.calm and d.pointer!=Vector2.ZERO and not d.controls.pad and d.overlay=="":
		pointer=((d.pointer-backdrop.position)/backdrop.size*2.-Vector2.ONE).limit_length()
	lean=lean.lerp(pointer*Vector2(.04,-.031),1. if d.calm else 1.-exp(-5.5*dt))
	_track(d)
	transition.advance(d,dt)
	city.animate(d.clock,d.calm)
	var ending:bool=d.screen in ["won","lost"]
	city.daybreak(1.-smoother(travel) if d.screen=="won" else 0.)
	effect.set_shader_parameter("ledger",1.-smoother(push) if ending else 0.)
	var strike:float=d.title_ring if d.screen=="title" else d.reel
	if d.holding_key and d.press_key=="settle": strike=.09
	var impulse:=sin(PI*clampf(strike/.22,0.,1.)) if not d.calm else 0.
	var q:Dictionary={}
	var risk:=0.
	var audit:bool=d.screen=="trade" and g.day in [4,8,12]
	var color:=Color("84bec6")
	if d.screen=="trade" and not g.deltas.is_empty():
		q=g.preview(d.side,d.stake) if d.reel<0 else g.last
		risk=maxf(.58 if audit else .0,{1:.0,2:.43,4:.78}[d.stake])
		if q.liquidated: risk=1.
		var change:int=g.deltas[d.tick] if d.tick>=0 and d.reel>=0 else q.path[q.exit]*d.side
		color=d.up_color if change>=0 else d.down_color
	var offer:=_copies(d,q,dt)
	props.animate(d.clock,d.calm,audit or offer)
	props.plunger.position.y=-impulse*.052
	props.strike(strike,d.calm)
	tension=lerpf(tension,risk*(1.-smoother(push)),1. if d.calm else 1.-exp(-6.*dt))
	var now:float=d._now()
	var pulse:=0.
	var thunder:=0.
	if not d.calm:
		# Irregular, short dips with no independent random draws from the deck.
		var surge:=smoothstep(.87,.975,cos(1.61*now+.6*sin(now*2.1)))
		pulse=tension*surge*(.042+.034*sin(now*63.))
		var age:=fposmod(now+9.,37.7)
		thunder=smoothstep(0.,.10,age)*(1.-smoothstep(.10,.57,age))
	var voltage:=1.-.13*tension-pulse-.086*impulse
	warm.light_energy=LAMP_POWER*voltage
	bulb.light_energy=.07*voltage
	window.light_energy=.31+.4*thunder
	rim.light_energy=.31+.34*thunder
	light.light_color=light.light_color.lerp(color,1. if d.calm else 1.-exp(-7.*dt))
	light.light_energy=.21+.29*impulse+(.0 if d.calm else .19*maxf(0.,1.-(d.clock-d.impact_at)*3.))
	effect.set_shader_parameter("pressure",tension)
	effect.set_shader_parameter("quiet",1. if d.calm else 0.)
	effect.set_shader_parameter("seconds",now)
	air.set_shader_parameter("seconds",now)
	air.set_shader_parameter("power",voltage)
	props._surface.set_shader_parameter("voltage",voltage)
	dust.visible=not d.calm
	dust.emitting=not d.calm
	var flash:=maxf(0.,1.-(d.clock-d.coins_at)*1.8) if not d.calm else 0.
	effect.set_shader_parameter("strike",impulse+flash)
	_feed(d)
	_cards(d,dt)
	for i in KEYS.size():
		var active:bool=[d.side==1,d.side==-1,d.stake==1,d.stake==2,d.stake==4][i]
		var pressed:bool=d.press_key==KEYS[i] and (d.holding_key or d.clock-d.key_at<.12)
		var depth:=.102-(.036 if pressed else (.014 if active else .0))
		caps[i].position.z=lerpf(caps[i].position.z,depth,1. if d.calm else 1.-exp(-dt*(43. if pressed else 22.)))
		var pigment:Color=[d.up_color,d.down_color,Color("e8a849"),Color("e8a849"),Color("de4c28")][i]
		key_faces[i].set_shader_parameter("gem",pigment)
		key_faces[i].set_shader_parameter("lit",1. if active else 0.)
		key_faces[i].set_shader_parameter("touch",1. if d.hover==KEYS[i] or pressed else .0)
	legend.invalidate()
	legends_atlas.invalidate()
	for surface in printheads: surface.invalidate()

func _point(n:Node3D,at:Vector3)->Vector2:
	return camera.unproject_position(n.to_global(at))*backdrop.size/Vector2(view.size)+backdrop.position

func _project(n:Node3D,w:float,h:float,z:=0.)->Rect2:
	var rect:=Rect2(_point(n,Vector3(-w*.5,h*.5,z)),Vector2.ZERO)
	for a:int in [-1,1]:
		for b:int in [-1,1]:
			rect=rect.expand(_point(n,Vector3(a*w*.5,b*h*.5,z)))
	return rect

func entries(running:bool)->Array[String]:
	var result:Array[String]=["resume" if running else "deal","new","archive","menu"]
	return result

func stamp(d:Node2D)->void:
	if travel>=1. or push>0. or d.overlay!="": return
	var tag:=_point(props.bell,Vector3(0,.093,.403))
	var tangent:=_point(props.bell,Vector3(.12,.093,.403))-tag
	d.draw_set_transform(tag,tangent.angle())
	if travel<.5:
		var opacity:=1.-smoothstep(.28,.5,travel)
		d.engrave("1989",-65,8,130,26,Color("f4ca83",opacity),d.mono)
		for a in [-1,1]: _lozenge(d,Vector2(49*a,0),3.8,Color("d8af73",opacity))
	else:
		d.engrave("Y  "+d.tr_text("敲钟收盘") if d.controls.pad else "敲钟收盘",-68,6,136,22,Color("f4ca83",smoothstep(.5,.79,travel)),d.face)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)

func _lozenge(d:Node2D,c:Vector2,r:float,color:Color)->void:
	var u:=Vector2(r,0)
	var v:=Vector2(0,r*1.22)
	var points:=PackedVector2Array([c-u,c-v,c+u,c+v,c-u])
	d.draw_polyline(points,color,1.4,true)
	d.draw_colored_polygon(PackedVector2Array([c-u*.56,c-v*.56,c+u*.56,c+v*.56]),color)

func title(d:Node2D)->void:
	if travel>0.: return
	var x:=300.
	var entries_now:=entries(d._running())
	var accent:=Color("e7bb78")
	var mark:=Rect2(x-235,22.,470,290)
	# A press mark with less foil along the outside edge.
	for row in 2:
		for col in 2:
			var quad:=PackedVector2Array()
			var uv:=PackedVector2Array()
			var foils:=PackedColorArray()
			for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
				var fraction:Vector2=(Vector2(col,row)+corner)*.5
				uv.append(fraction)
				quad.append(mark.position+mark.size*fraction)
				foils.append(Color("c7c5c9").darkened(.50*fraction.distance_squared_to(Vector2(.5,.5))))
			d.draw_polygon(quad,foils,uv,Logo)
	d.zones["ring_logo"]=mark
	var eastern:bool=d.locale in ["zh_CN","zh_TW","ja","ko"]
	if eastern:
		var name:String=d.tr_text("收盘之前")
		var spaced:="  ".join(name.split(""))
		d._mid(spaced,x-148,342,296,35,Color("c9ad7d"),d.face)
	for i in entries_now.size():
		var id:=entries_now[i]
		var lit:bool=d.title_index==i
		var r:=Rect2(x-185,384+i*67,370,60)
		d.zones[id]=r
		d.key_caps[id]=true
		var centre:=r.get_center()
		var label:String=d.tr_text(LABELS[id])
		if d.locale in ["zh_CN","zh_TW"]: label=("  " if lit else " ").join(label.split(""))
		var size:=31 if i==0 else 27
		var font:Font=d.face if lit else d.bold
		var width:=r.size.x-84
		var span:=minf(width,font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x)
		if lit:
			_lozenge(d,centre-Vector2(span*.5+25.,0),5.5,accent)
		var press:=2. if d.press_key==id and d.holding_key else 0.
		d._mid(label,centre.x-width*.5,centre.y+size*.35+press,width,size,accent if lit else Color("cebea0"),font)
	Marquee._language(d,Vector2(x,744))
	d.Preferences.credit(d)
	var bell:=_point(props.bell,Vector3(0,.31,0))
	d.zones["ring"]=Rect2(bell-Vector2(128,132),Vector2(256,264))
	var moon_at:=_point(city,MOON)
	d.zones["moon"]=Rect2(moon_at-Vector2(33,33),Vector2(66,66))
	if d.moon_link>=0: d.draw_arc(bell,84,0,TAU,64,accent,1.8,true)
	if not d.stars.is_empty():
		d.zones["stars"]=Rect2(31,18,100,55)
		d._mid("★  %d"%d.stars.size(),31,53,100,20,accent,d.bold)


# Invert the barrel warp on the faceplate before projecting printed
# coordinates. Keep both menus and candles on the glass during camera travel.
func _tube_point(pixel:Vector2)->Vector2:
	var p:=pixel/TUBE*2.-Vector2.ONE
	var q:=p
	for i in 3:
		q=p/(Vector2.ONE+.046*Vector2(q.y*q.y,q.x*q.x))
	return _point(panel,Vector3(q.x*GLASS.x,-q.y*GLASS.y,0)*.5)

func _tube_rect(box:Rect2)->Rect2:
	var r:=Rect2(_tube_point(box.position),Vector2.ZERO)
	for i in range(1,4):
		r=r.expand(_tube_point(box.position+box.size*Vector2(i if i<2 else i-2,0 if i<2 else 1)))
	return r

# Measure the pointer on the glass itself. The bounding rectangles above
# are useful for navigation, but their corners overlap on an angled screen.
func tube_pixel(point:Vector2)->Vector2:
	var viewport_point:=(point-backdrop.position)*Vector2(view.size)/backdrop.size
	var local:=panel.global_transform.affine_inverse()
	var origin:=local*camera.global_position
	var dir:=local.basis*camera.project_ray_normal(viewport_point)
	if dir.z>=-.001: return Vector2.INF
	var hit:=origin-dir*(origin.z/dir.z)
	var p:=Vector2(hit.x,-hit.y)*2./GLASS
	return (Vector2.ONE+p*(Vector2.ONE+.046*Vector2(p.y*p.y,p.x*p.x)))*TUBE*.5

func terminal_at(d:Node2D,point:Vector2)->String:
	var px:=tube_pixel(point)
	for id:String in commands:
		if id in d.zones and commands[id].has_point(px): return id
	return ""

func terminal(d:Node2D)->void:
	commands=d.Preferences.terminal_zones(d)
	for id:String in commands:
		d.zones[id]=_tube_rect(commands[id])
		d.key_caps[id]=true
	printheads[0].invalidate()

func trade(d:Node2D)->void:
	if travel<1.: return
	var g=d.game
	var step:float=714./g.candles
	for i in g.candles:
		d.zones["bar%d"%i]=_tube_rect(Rect2(87.+i*step,72,step,254))
	for i in g.hand.size():
		var rect:=_project(tickets[i],CARD.x,CARD.y)
		var id:="card%d"%i
		if i in g.used or g.used.size()>=g.play_limit(): continue
		d.zones[id]=rect
		if d.selected==i:
			# Below the lifted edge so the hint on the CRT cannot hide it.
			_lozenge(d,Vector2(rect.get_center().x,minf(rect.end.y+13,797)),6.,d.GOLD)
		elif d.cue_target==id:
			var mark:=rect.get_center().x
			var y:=rect.position.y-10.
			d.draw_colored_polygon(PackedVector2Array([Vector2(mark-11,y-8),Vector2(mark+11,y-8),Vector2(mark,y+5)]),d.GOLD)
	if d.reel>=0:
		d.zones.clear()
		return
	if not g.contract.is_empty() and g.used.is_empty():
		d.zones["contract"]=_project(contract_page,SLIP.x,SLIP.y)
		d.key_caps["contract"]=true
	_controls(d)
	if d.dragging and d.selected>=0:
		var start:=_point(tickets[d.selected],Vector3(0,CARD.y*.43,0))
		d.draw_line(start,d.pointer,Color(d.GOLD,.75),1.8,true)
		d.draw_circle(d.pointer,9,d.GOLD,false,2.,true)
	d._table_menu()
	printheads[0].invalidate()
	if printheads[0].show_lesson: d.cue_area=_tube_rect(Rect2(30,411,780,49))

func _controls(d:Node2D)->void:
	for i in KEYS.size():
		if i==4 and not d.game.has_piles(): continue
		var id:String=KEYS[i]
		# The hit area stays on the socket while the labelled key travels.
		var face:=_project(caps[i],.243,.182,.135-caps[i].position.z)
		var r:=face.grow(3)
		d.zones[id]=r
		d.key_caps[id]=r
		if d.cue_target==id:
			var guide:=_point(caps[i],Vector3(0,-.072,.033))
			Pix.diamond(d,guide.x,guide.y,3,d.GOLD)
	var bell:=_point(props.bell,Vector3(0,.29,0))
	var top:=_point(props.bell,Vector3(0,.70,0))
	var foot:=_point(props.bell,Vector3(0,0,.39))
	d.zones["settle"]=Rect2(bell.x-122,top.y-6,256,foot.y-top.y+17).intersection(d.ALL)
	d.key_caps["settle"]=d.zones.settle
	var tag:=_point(props.bell,Vector3(0,.093,.403))
	var lit:bool=d.hover=="settle" or d.cue_target=="settle"
	var right:=_point(props.bell,Vector3(.12,.093,.403))
	d.draw_set_transform(tag,(right-tag).angle())
	d.engrave("取消" if d.selected>=0 else ("Y  "+d.tr_text("敲钟收盘") if d.controls.pad else "敲钟收盘"),-68,6,136,22,Color("ffdb98") if lit else Color("f4ca83"),d.face)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	var plate:=_project(brass_index,PLATE.x,PLATE.y,.011).grow(1.)
	var paper:=_project(folio,.694,.384)
	paper=Rect2(paper.position.x,plate.end.y,paper.size.x,maxf(0.,paper.end.y-plate.end.y-8.))
	if d.game.has_routes():
		plate.size.x*=.5
		d.zones["map"]=plate
		d.key_caps["map"]=true
		plate.position.x+=plate.size.x
		d.zones["sheet"]=paper
		d.key_caps["sheet"]=true
	d.zones["deck"]=plate
	d.key_caps["deck"]=true
	if d.selected<0 and not d.game.used.is_empty():
		var last:Node3D=tickets[d.game.used.back()]
		d.zones["undo"]=_project(last,CARD.x,CARD.y,-.0045)
		d.key_caps["undo"]=true
	if d.game.has_piles():
		for i in 2:
			d.zones[TRAY_KEYS[i]]=_project(trays[i],TRAY_FACE.x,TRAY_FACE.y).grow(3.)
			d.key_caps[TRAY_KEYS[i]]=true
