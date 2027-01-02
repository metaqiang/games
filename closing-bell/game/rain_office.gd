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
const GLASS := Vector2(2.02,1.156)
const CRT_SCALE := 1.188
const CARD := Vector2(.34,.523)
const KEYS := ["long","short","one","two","four"]
const LABELS := {"resume":"继续游戏","deal":"快速开始","new":"新开局","archive":"收藏图鉴","menu":"设置","help":"玩法练习"}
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
const CHART:=Vector2(.66,.371)
const MAP_BOARD:=Vector2(1.22,.68625)
const MAP_RASTER:=Vector2(1440.,810.)
const MAP_FOLD_POS:=Vector3(-1.76,.135,-.26)
const MAP_OPEN_POS:=Vector3(-1.90,.21,-.02)
const MAP_ROT:=Vector3(-1.02,.32,0.)
var chart:Node3D
var map_corner:Node3D
var map_print:Node2D
var map_stock:=M.paint("ffffff")
var map_lift:=0.
var map_board:Node3D
var map_shadow:MeshInstance3D
var map_surface:Node2D
var map_t:=0.
var map_commands:={}
var bell_lift:=0.
var legends_atlas:Node2D
const TRAY_KEYS := ["draw_stack","discard_stack"]
const TRAY_FACE := Vector2(.444,.098)
var trays:Array[Node3D]=[]
var tray_labels:Array[Node2D]=[]
var tray_lift:=[0.,0.]
var tray_pages:Array[Node3D]=[]
var tray_shown:=[-1,-1]
var tray_pulse:=[0.,0.]
var tray_dir:=[0,0]
var shuffle_cards:Array[MeshInstance3D]=[]
var shuffle_at:=-10.
var prev_draw_count:=-1
var undo_from:=Transform3D.IDENTITY
var last_undo:=-10.
var pilots:Array[StandardMaterial3D]=[]
var contact_shadows:Array[MeshInstance3D]=[]
var gold:=ShaderMaterial.new()
var iron:=ShaderMaterial.new()
var tickets: Array[Node3D]=[]
var spent_fly: Node3D
var offer_cards: Array[Node3D]=[]
var offer_shadows: Array[MeshInstance3D]=[]
var offer_inks: Array[ShaderMaterial]=[]
var offer_t := 0.
var offer_shown_at := -10.
var was_offer := false
var caps: Array[Node3D]=[]
var printheads: Array[Node2D]=[]
var reverse: SubViewport
var recall: SubViewport
var card_inks: Array[ShaderMaterial]=[]
var light := OmniLight3D.new()
var warm := SpotLight3D.new()
var window := OmniLight3D.new()
var rim := DirectionalLight3D.new()
var bulb := OmniLight3D.new()
var blind_light := SpotLight3D.new()
var audit_spot := SpotLight3D.new()
var map_light := SpotLight3D.new()
var shelf_fill := OmniLight3D.new()
var _forward := false
var _cam_attr: CameraAttributesPractical
var _world_env: Environment
var air := ShaderMaterial.new()
var dust := GPUParticles3D.new()
var lean := Vector2.ZERO
var push := 0.
var commands := {}
var tension := 0.
var sync_wait := 4.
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
	_forward=RenderingServer.get_current_rendering_method()!="gl_compatibility"
	view=SubViewport.new()
	view.own_world_3d=true
	view.positional_shadow_atlas_size=4096 if _forward else 2048
	view.msaa_3d=Viewport.MSAA_4X if _forward else Viewport.MSAA_DISABLED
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
	effect.set_shader_parameter("forward_plus",_forward)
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
	city.set_forward(_forward)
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

static func _blind_projector()->ImageTexture:
	# Soft Venetian blind slat gobo for moody neo-noir moonlight bands.
	var img:=Image.create_empty(64,128,false,Image.FORMAT_RGBA8)
	for y in 128:
		var band:float=fposmod(float(y)/10.0,1.0)
		var slit:float=smoothstep(0.14,0.30,band)*(1.0-smoothstep(0.68,0.84,band))
		var v_fade:float=sin(PI*float(y)/127.0)
		for x in 64:
			var h_fade:float=smoothstep(0.0,0.18,float(x)/63.0)*(1.0-smoothstep(0.82,1.0,float(x)/63.0))
			var val:float=slit*v_fade*h_fade
			img.set_pixel(x,y,Color(val,val,val,1.0))
	return ImageTexture.create_from_image(img)

func _lights()->void:
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	_world_env=env
	env.background_mode=Environment.BG_SKY
	env.background_color=Color("040a11")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("1b2733")
	env.ambient_light_energy=.058 if _forward else .052
	var reflection:=ShaderMaterial.new()
	reflection.shader=preload("res://office_reflections.gdshader")
	env.sky=Sky.new()
	env.sky.radiance_size=Sky.RADIANCE_SIZE_256
	env.sky.sky_material=reflection
	# Compatibility multiplies sky specular by the ambient energy as well.
	# Forward+ samples the cubemap directly at calibrated PBR radiance.
	env.background_energy_multiplier=.76 if _forward else (.68/env.ambient_light_energy)
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	if _forward:
		env.tonemap_mode=Environment.TONE_MAPPER_AGX
		env.tonemap_exposure=1.08
		env.ssao_enabled=true
		env.ssao_radius=.24
		env.ssao_intensity=1.45
		env.ssao_power=1.35
		env.ssao_detail=.45
		env.ssil_enabled=true
		env.ssil_radius=1.45
		env.ssil_intensity=.68
		env.ssil_sharpness=.84
		env.glow_enabled=true
		env.glow_normalized=false
		env.glow_intensity=.34
		env.glow_strength=.72
		env.glow_bloom=.04
		env.glow_blend_mode=Environment.GLOW_BLEND_MODE_SOFTLIGHT
		env.glow_hdr_threshold=.98
		env.glow_hdr_scale=1.65
		env.volumetric_fog_enabled=true
		env.volumetric_fog_density=.0065
		env.volumetric_fog_albedo=Color("6b879e")
		env.volumetric_fog_emission=Color("060c14")
		env.volumetric_fog_emission_energy=.08
		env.volumetric_fog_anisotropy=.62
		env.volumetric_fog_length=14.0
		env.adjustment_enabled=true
		env.adjustment_contrast=1.04
		env.adjustment_saturation=1.06
		_cam_attr=CameraAttributesPractical.new()
		_cam_attr.dof_blur_far_enabled=true
		_cam_attr.dof_blur_far_distance=4.2
		_cam_attr.dof_blur_far_transition=5.5
		_cam_attr.dof_blur_amount=.068
		camera.attributes=_cam_attr
	world.environment=env
	add_child(world)
	rim.rotation_degrees=Vector3(-45,129,0)
	rim.light_color=Color("85a4bf")
	rim.light_energy=.34 if _forward else .31
	rim.shadow_enabled=false
	add_child(rim)
	# Bias the virtual source above the lip and towards the player to graze
	# the upward-facing stock. The much smaller bulb only catches the socket.
	warm.position=Vector3(1.50,1.66,.56)
	warm.light_color=Color("ffd9b3")
	warm.light_energy=LAMP_POWER
	warm.shadow_enabled=true
	warm.shadow_bias=.020 if _forward else .024
	warm.shadow_normal_bias=.36 if _forward else .48
	if _forward:
		warm.shadow_blur=1.65
		warm.light_volumetric_fog_energy=1.35
	warm.spot_range=4.4
	warm.spot_angle=58.
	warm.spot_attenuation=1.80
	warm.spot_angle_attenuation=2.05
	add_child(warm)
	warm.look_at(Vector3(.42,.04,.40))
	bulb.position=Vector3(1.74,1.08,-.29)
	bulb.light_color=Color("ffb355")
	bulb.light_energy=.09 if _forward else .07
	bulb.omni_range=.52
	add_child(bulb)
	window.position=Vector3(-1.75,1.26,.72)
	window.omni_attenuation=.49
	window.light_color=Color("779bbb")
	window.light_energy=.31
	window.omni_range=3.2
	add_child(window)
	light.position=Vector3(0,.84,.18)
	light.omni_range=1.95
	if _forward: light.light_volumetric_fog_energy=.55
	add_child(light)
	# Cool steel-blue Venetian blind gobo light sweeping across the right wall & bookcase.
	blind_light.position=Vector3(-2.35,2.45,-1.35)
	blind_light.light_color=Color("74a4d4")
	blind_light.light_energy=4.2 if _forward else 1.5
	blind_light.spot_range=11.5
	blind_light.spot_angle=52.
	blind_light.spot_attenuation=1.05
	blind_light.shadow_enabled=false
	if _forward:
		blind_light.light_projector=_blind_projector()
		blind_light.light_volumetric_fog_energy=.95
	add_child(blind_light)
	blind_light.look_at(Vector3(3.15,1.42,-1.96))
	# Warm shelf accent catching the gold-banded ledger spines behind the lamp.
	shelf_fill.position=Vector3(2.85,1.88,-1.32)
	shelf_fill.light_color=Color("ffbe74")
	shelf_fill.light_energy=.85 if _forward else .45
	shelf_fill.omni_range=3.2
	shelf_fill.omni_attenuation=1.2
	add_child(shelf_fill)
	# Focused warm reading beam over the left itinerary folio when open.
	map_light.position=MAP_OPEN_POS+Vector3(.25,1.15,.55)
	map_light.light_color=Color("ffe2ba")
	map_light.light_energy=0.
	map_light.spot_range=2.8
	map_light.spot_angle=52.
	map_light.spot_attenuation=1.1
	map_light.shadow_enabled=false
	add_child(map_light)
	map_light.look_at(MAP_OPEN_POS)
	# Cool overhead audit interrogation light (fades in on Audit Nights 4 / 8 / 12).
	audit_spot.position=Vector3(0.,3.2,.38)
	audit_spot.light_color=Color("8db8d9")
	audit_spot.light_energy=0.
	audit_spot.spot_range=5.5
	audit_spot.spot_angle=42.
	audit_spot.spot_attenuation=1.6
	audit_spot.shadow_enabled=false
	if _forward: audit_spot.light_volumetric_fog_energy=1.15
	add_child(audit_spot)
	audit_spot.look_at(Vector3(0.,.05,.18))

func _air()->void:
	var cone:=CylinderMesh.new()
	cone.top_radius=.22
	cone.bottom_radius=.83
	cone.height=1.
	cone.cap_top=false
	cone.cap_bottom=false
	air.shader=preload("res://lamp_air.gdshader")
	air.set_shader_parameter("forward_plus",_forward)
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
	# Executive mahogany desk with stepped bullnose molding lip and wide wings.
	M.box(self,Vector3(0,-.087,-.06),Vector3(5.56,.142,3.30),mahogany)
	M.box(self,Vector3(0,-.024,-.06),Vector3(5.64,.028,3.38),mahogany)
	M.box(self,Vector3(0,-.152,-.06),Vector3(5.48,.024,3.22),gold)
	var felt:=ShaderMaterial.new()
	felt.shader=preload("res://night_felt.gdshader")
	M.box(self,Vector3(0,-.009,.152),Vector3(4.96,.018,2.66),felt)
	# Double gold-leaf pinstripe and 4 brass corner protectors around the blotter.
	for s in [-1.,1.]:
		for inset in [0.,.036]:
			M.box(self,Vector3(s*(2.46-inset),.001,.152),Vector3(.004,.002,2.62-inset*2.),gold)
			M.box(self,Vector3(0,.001,.152+(1.31-inset)*s),Vector3(4.92-inset*2.,.002,.004),gold)
		for sz in [-1.,1.]:
			M.box(self,Vector3(s*2.44,.002,.152+sz*1.29),Vector3(.11,.005,.026),gold)
			M.box(self,Vector3(s*2.48,.002,.152+sz*1.25),Vector3(.026,.005,.11),gold)
		M.box(self,Vector3(2.04*s,-.8,0),Vector3(1.06,1.34,2.82),mahogany)
		for j in 3:
			M.box(self,Vector3(2.04*s,-.36-.41*j,1.42),Vector3(1.00,.385,.06),mahogany)
			M.box(self,Vector3(2.04*s,-.31-.41*j,1.47),Vector3(.32,.074,.016),iron)
			M.box(self,Vector3(2.04*s,-.31-.41*j,1.49),Vector3(.24,.034,.042),gold)
	M.box(self,Vector3(0,-1.47,1),Vector3(14,.12,10),slate)
	# Right architectural walnut-paneled wall, wainscoting, bookcase, and ceiling beam.
	var wall_wood:=M.paint("17100c")
	wall_wood.roughness=.64
	var wainscot:=M.paint("21150e")
	wainscot.roughness=.52
	M.box(self,Vector3(5.48,1.62,-2.16),Vector3(5.65,6.8,.16),wall_wood)
	M.box(self,Vector3(5.48,.06,-2.06),Vector3(5.60,1.42,.06),wainscot)
	M.box(self,Vector3(5.48,.79,-2.03),Vector3(5.62,.075,.09),mahogany)
	M.box(self,Vector3(5.48,.835,-2.00),Vector3(5.62,.018,.04),gold)
	M.box(self,Vector3(2.74,1.62,-2.03),Vector3(.16,6.8,.18),wainscot)
	M.box(self,Vector3(0.,4.18,-2.00),Vector3(16.,.38,.36),wall_wood)
	M.box(self,Vector3(-5.95,1.62,-2.03),Vector3(.36,6.8,.28),wall_wood)
	# Built-in mahogany financial ledger bookcase along the right-rear wall.
	var shelf_x:=3.38
	M.box(self,Vector3(shelf_x,1.76,-1.96),Vector3(2.14,2.10,.34),wainscot)
	var spines:=[Color("5c1e1a"),Color("173c2a"),Color("1d2d4a"),Color("4a2e1a"),Color("6a2820"),Color("244634")]
	var book_rng:=RandomNumberGenerator.new()
	book_rng.seed=19891019
	for row in 4:
		var sy:float=.86+row*.46
		M.box(self,Vector3(shelf_x,sy,-1.84),Vector3(2.06,.042,.36),mahogany)
		if row<3:
			var bx:=shelf_x-.92
			while bx<shelf_x+.86:
				var bw:=book_rng.randf_range(.055,.105)
				var bh:=book_rng.randf_range(.27,.37)
				var col:Color=spines[book_rng.randi()%spines.size()]
				var bmat:=M.paint(col.to_html(false))
				bmat.roughness=.78
				var book:=M.box(self,Vector3(bx+bw*.5,sy+.02+bh*.5,-1.84+book_rng.randf_range(-.03,.03)),Vector3(bw-.006,bh,.24),bmat)
				if book_rng.randf()>.86: book.rotation.z=book_rng.randf_range(-.09,.09)
				# Gold-foil ledger spine band catching the warm desk lamp.
				M.box(book,Vector3(0,bh*.24,.121),Vector3(bw-.012,.018,.004),gold)
				M.box(book,Vector3(0,-bh*.22,.121),Vector3(bw-.012,.012,.004),gold)
				bx+=bw+book_rng.randf_range(.004,.022)
	# Metallic Venetian blinds header & angled slats flanking the right window bay.
	M.box(self,Vector3(2.42,3.26,-1.98),Vector3(1.12,.09,.09),iron)
	for j in 18:
		var slat:=M.box(self,Vector3(2.42,1.02+.12*j,-1.98),Vector3(1.06,.038,.018),iron)
		slat.rotation.x=.42
	# Position hero & immersion trader props cleanly across the executive desk.
	props.phone.position=Vector3(-2.02,.313,-.96)
	props.phone.rotation.y=.34
	props.desk_clock.position=Vector3(1.66,0.,-.82)
	props.desk_clock.rotation.y=-.34
	props.bell.position=Vector3(1.36,.004,.62)
	props.bell.scale=Vector3.ONE*.738
	props.bell.rotation.y=-.38
	props.lamp.position=Vector3(1.74,0.,-.36)
	props.lamp.scale.y=1.07
	props.pen_set.position=Vector3(.98,0.,.66)
	props.pen_set.rotation.y=-.38
	props.coffee_mug.position=Vector3(1.86,0.,.18)
	props.coffee_mug.rotation.y=-.45
	props.ticker_tape.position=Vector3(0.,0.,-.067)
	props.token_insurance.position=Vector3(1.12,0.,.18)
	props.token_wire.position=Vector3(1.12,.008,.18)
	props.token_clearing.position=Vector3(1.12,.008,.18)
	props.token_audit.position=Vector3(-1.26,0.,.14)
	props.chair.visible=false
	M.box(self,Vector3(-2.01,.156,-.95),Vector3(.88,.312,.72),iron)
	var occlusion:=ShaderMaterial.new()
	occlusion.shader=preload("res://contact.gdshader")
	for patch:Vector4 in [Vector4(0,-.52,2.75,1.82),Vector4(-1.82,-.58,1.52,1.42),
			Vector4(1.36,.62,.94,.95),Vector4(1.74,-.36,.92,.92),Vector4(-1.32,.75,.94,.83),
			Vector4(0,.85,2.05,.77),Vector4(1.86,.18,.46,.46),Vector4(.98,.66,.52,.26),
			Vector4(1.66,-.82,.44,.32)]:
		var contact:=M.panel(self,Vector3(patch.x,.003,patch.y),Vector2(patch.z,patch.w),occlusion)
		contact.rotation.x=-PI*.5
	_chart(d)
	_contract(d)

func _chart(d:Node2D)->void:
	chart=M.part(self,MAP_FOLD_POS,"Folded district map")
	chart.rotation_order=EULER_ORDER_YXZ
	chart.rotation=MAP_ROT
	var folio_leather:=M.paint("2b180e")
	folio_leather.roughness=.78
	var folio_brass:=gold
	M.box(chart,Vector3(0,0,-.022),Vector3(CHART.x+.046,CHART.y+.042,.012),folio_leather)
	for sx in [-1.,1.]:
		for sy in [-1.,1.]:
			M.box(chart,Vector3(sx*(CHART.x*.5+.008),sy*(CHART.y*.5+.006),-.013),Vector3(.042,.042,.008),folio_brass)
	var paper:=M.paint("b78e55")
	paper.emission_enabled=true
	paper.emission=Color("8a5624")
	paper.emission_energy_multiplier=.23
	for i in 3:
		var leaf:=M.box(chart,Vector3(-.003*i,-.006*i,-.014+.006*i),Vector3(CHART.x,CHART.y,.006),paper)
		leaf.rotation.z=.019*(1-i)
	var vp:=SubViewport.new()
	vp.disable_3d=true
	vp.size=Vector2i(720,390)
	vp.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(vp)
	map_print=preload("res://folio_tabs.gd").new()
	map_print.desk=d
	vp.add_child(map_print)
	map_stock.roughness=.94
	map_stock.albedo_texture=vp.get_texture()
	map_stock.emission_enabled=true
	map_stock.emission_texture=map_stock.albedo_texture
	map_stock.emission=Color("ffc884")
	# Cut the printed sheet at the diagonal hinge. The underside turns up
	# separately, leaving the edges of the next leaf visible underneath.
	var h:=CHART*.5
	var fold:=.052
	var outline:=[-h,Vector2(-h.x,h.y),h-Vector2(2.*fold,0),h-Vector2(0,2.*fold),Vector2(h.x,-h.y)]
	var sheet:=SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0,1,2,0,2,3,0,3,4]:
		var xy:Vector2=outline[i]
		sheet.set_uv(Vector2(.5,.5)+xy/CHART*Vector2(1,-1))
		sheet.set_normal(Vector3.BACK)
		sheet.add_vertex(Vector3(xy.x,xy.y,.003))
	M.mesh(chart,Vector3.ZERO,sheet.commit(),map_stock)
	map_corner=M.part(chart,Vector3(h.x-fold,h.y-fold,.005),"Dog-ear")
	var flap:=SurfaceTool.new()
	flap.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end in [Vector3(-1,1,0),Vector3(1,-1,0),Vector3(-1,-1,0)]:
		flap.set_normal(Vector3.BACK)
		flap.add_vertex(end*fold)
	var corner:=M.paint("ffe0a6")
	corner.emission_enabled=true
	corner.emission=Color("ad7532")
	corner.emission_energy_multiplier=.68
	M.mesh(map_corner,Vector3.ZERO,flap.commit(),corner)
	# Full unfolded leather-bound itinerary folio resting directly on the left
	# wing of the desk so the camera pivots to aim straight along its normal.
	var mvp:=SubViewport.new()
	mvp.disable_3d=true
	mvp.size=Vector2i(1440,810)
	mvp.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(mvp)
	map_surface=preload("res://map_surface.gd").new()
	map_surface.desk=d
	mvp.add_child(map_surface)
	map_board=M.part(self,MAP_OPEN_POS,"UnfoldedMap")
	map_board.rotation_order=EULER_ORDER_YXZ
	map_board.rotation=MAP_ROT
	map_board.visible=false
	var mmat:=StandardMaterial3D.new()
	mmat.albedo_color=Color("e6d7bd")
	mmat.albedo_texture=mvp.get_texture()
	mmat.roughness=.95
	mmat.metallic_specular=.02
	mmat.emission_enabled=true
	mmat.emission_texture=mvp.get_texture()
	mmat.emission=Color("c9b18a")
	mmat.emission_energy_multiplier=.14 if _forward else .32
	var map_sheet:=M.panel(map_board,Vector3.ZERO,MAP_BOARD,mmat)
	map_sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var map_back:=M.box(map_board,Vector3(0,0,-.009),Vector3(MAP_BOARD.x+.046,MAP_BOARD.y+.042,.014),folio_leather)
	map_back.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.,1.]:
		for sy in [-1.,1.]:
			var clasp:=M.box(map_board,Vector3(sx*(MAP_BOARD.x*.5+.012),sy*(MAP_BOARD.y*.5+.010),-.004),Vector3(.048,.048,.010),folio_brass)
			clasp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mshade:=ShaderMaterial.new()
	mshade.shader=preload("res://contact.gdshader")
	map_shadow=M.panel(self,Vector3(MAP_OPEN_POS.x,.004,MAP_OPEN_POS.z+.06),Vector2(MAP_BOARD.x*1.08,MAP_BOARD.y*.78),mshade)
	map_shadow.rotation=Vector3(-PI*.5,MAP_ROT.y,0.)
	map_shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map_shadow.visible=false

func _contract(d:Node2D)->void:
	# Hinge the carbon copies on a slanted metal rest. The top leaf can
	# tilt independently while the clip and the other leaves stay put.
	stack=M.part(self,Vector3(1.54,.557,.04),"Contracts")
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

func _print(host:Node3D,at:Vector3,size:Vector2,source:SubViewport,sheet:BoxMesh=null)->MeshInstance3D:
	var stock:=ShaderMaterial.new()
	stock.shader=preload("res://security_paper.gdshader")
	stock.set_shader_parameter("face",source.get_texture())
	if sheet:
		stock.set_shader_parameter("card_size",size)
		stock.set_shader_parameter("reverse_face",reverse.get_texture())
		return M.mesh(host,at,sheet,stock)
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
	M.box(self,Vector3(0,.145,-.58),Vector3(1.86,.286,.94),iron)
	# Ticker printer housed under the cathode tube.
	M.box(self,Vector3(0,.146,-.101),Vector3(1.80,.184,.042),black)
	for signum in [-1.,1.]:
		for i in 8:
			M.box(self,Vector3(signum*(.47+i*.048),.149,-.077),Vector3(.014,.11,.009),iron)
		M.box(self,Vector3(0,.145+signum*.052,-.079),Vector3(.72,.004,.01),gold)
	M.box(self,Vector3(0,.145,-.075),Vector3(.69,.055,.011),iron)
	M.box(self,Vector3(0,.145,-.067),Vector3(.64,.032,.009),black)
	var crt:=M.part(self,Vector3(0,1.02,-.20),"Terminal")
	crt.rotation.x=-.115
	# Rolled lip, narrow brass inlay, bevelled inner gasket and deep glass.
	var raw_sections:=[Vector4(1.47,1.02,-1.01,.154),Vector4(2.11,1.24,-.53,.136),
		Vector4(2.11,1.24,-.088,.136),Vector4(2.095,1.223,-.040,.134),
		Vector4(2.053,1.19,-.011,.132),Vector4(1.998,1.154,0,.126),
		Vector4(1.837,1.108,0,.12),Vector4(1.814,1.084,.009,.115),
		Vector4(1.786,1.062,.008,.109),Vector4(1.754,1.029,-.024,.098),
		Vector4(1.71,.992,-.043,.094),Vector4(1.692,.967,-.047,.087)]
	var sections:Array[Vector4]=[]
	for s:Vector4 in raw_sections:
		sections.append(Vector4(s.x*CRT_SCALE,s.y*CRT_SCALE,s.z,s.w*CRT_SCALE))
	for i in sections.size()-1:
		M.bevel(crt,sections[i],sections[i+1],gold if i in [6,7,8] else (black if i>=9 else iron))
	M.panel(crt,Vector3(0,0,-1.008),Vector2(1.37,.92)*CRT_SCALE,iron)
	panel=M.part(crt,Vector3(0,0,-.048),"Phosphor")
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://phosphor_glass.gdshader")
	glass.set_shader_parameter("quote",_paper(d,-1).get_texture())
	glass.set_shader_parameter("forward_plus",_forward)
	printheads[0].glass=glass
	M.panel(panel,Vector3.ZERO,GLASS,glass)
	for signum:int in [-1,1]:
		for i in 12:
			M.box(crt,Vector3(1.056*CRT_SCALE*signum,(-.33+.062*i)*CRT_SCALE,-.288),Vector3(.004,.029,.31),black)
		for i in 7:
			M.box(crt,Vector3(.96*CRT_SCALE*signum,(.048+.044*i)*CRT_SCALE,.003),Vector3(.092,.022,.007),black)
		for j in 2:
			var knob:=M.part(crt,Vector3(.954*CRT_SCALE*signum,(-.125-j*.179)*CRT_SCALE,.004))
			knob.rotation.x=PI*.5
			M.disc(knob,Vector3.ZERO,.074,.02,black)
			M.disc(knob,Vector3.UP*.016,.066,.023,gold)
			M.disc(knob,Vector3.UP*.04,.056,.044,iron)
			M.box(knob,Vector3(.001,.063,-.03),Vector3(.006,.002,.028),gold)
		M.disc(crt,Vector3(signum*.956*CRT_SCALE,-.453*CRT_SCALE,.004),.029,.015,M.paint("cbf789" if signum>0 else "ffaa40",true)).rotation.x=PI*.5

func _trays(d:Node2D)->void:
	for slot in 2:
		var tray:=M.part(self,Vector3((slot*2-1)*.64,.315,.035),TRAY_KEYS[slot])
		tray.rotation.x=-.37
		trays.append(tray)
		M.box(tray,Vector3(0,-.062,-.089),Vector3(.477,.029,.217),iron)
		M.box(tray,Vector3(0,0,-.008),Vector3(.465,.112,.015),gold)
		var pile:=M.part(tray,Vector3.ZERO)
		tray_pages.append(pile)
		for j in 8:
			var sheet:=M.box(pile,Vector3(0,.052+j*.0045,-.089),Vector3(.414,.004,.156),M.paint("b68d5d" if j%2==0 else "71512e"))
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
	# Small physical slip silhouettes that arc from discard to draw on reshuffle.
	var slip_mat:=M.paint("8f6e45")
	slip_mat.roughness=.86
	for k in 3:
		var fly:=M.box(self,Vector3.ZERO,Vector3(.21,.005,.31),slip_mat)
		fly.visible=false
		fly.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shuffle_cards.append(fly)

func _feed(d:Node2D,dt:float,follow:float)->void:
	var g=d.game
	var hand_age:float=d.clock-dealt_at
	var dealing:bool=d.screen=="trade" and g.has_piles() and travel>=.98 and not d.calm and g.day>1 and hand_age<.52
	var undealt:=0
	if dealing:
		for i in g.hand.size():
			if smoothstep(.04,.45,hand_age-(4-i)*.049)<.12: undealt+=1
	if d.drawn_slot>=0 and not d.calm and (d.clock-d.drawn_at)<.10:
		undealt+=1
	var closing_sweep:=0
	if d.reel>=0 and not d.calm and not d.counting() and g.has_piles():
		closing_sweep=g.hand.size()-g.used.size()
	if d.played_reshuffled and d.drawn_at>shuffle_at and not d.calm:
		shuffle_at=d.drawn_at
	var shuffle_age:float=d.clock-shuffle_at
	var shuffling:bool=not d.calm and g.has_piles() and travel>=.95 and shuffle_age>=0. and shuffle_age<.34
	for k in shuffle_cards.size():
		var fly:=shuffle_cards[k]
		fly.visible=shuffling
		if not shuffling: continue
		var u:=clampf((shuffle_age-k*.045)/.24,0.,1.)
		fly.visible=u>0. and u<1.
		if not fly.visible: continue
		var src:=Vector3(.58,.33,.04)
		var dst:=Vector3(-.58,.33,.04)
		fly.position=src.lerp(dst,smoother(u))+Vector3.UP*(.10*sin(PI*u))+Vector3.BACK*(.09*sin(PI*u))
		fly.rotation=Vector3(-.35*sin(PI*u),PI*u,.18*sin(PI*u*2.))
	for i in 2:
		var tray:=trays[i]
		tray.visible=g.has_piles() and travel>.35
		if not tray.visible: continue
		var over:bool=d.hover==TRAY_KEYS[i] and d.overlay==""
		var count:int=(g.draw_pile.size()+undealt) if i==0 else (g.discard_pile.size()+g.used.size()+closing_sweep)
		if tray_shown[i]>=0 and tray_shown[i]!=count:
			tray_dir[i]=signi(count-tray_shown[i])
			tray_pulse[i]=0. if d.calm else 1.
		tray_shown[i]=count
		tray_pulse[i]=0. if d.calm else maxf(0.,tray_pulse[i]-dt/.28)
		tray.position.y=.315-.51*(1.-smoothstep(.35,.87,travel))
		tray_lift[i]=lerpf(tray_lift[i],.009 if over else 0.,follow)
		tray.position.y+=tray_lift[i]+.016*sin(PI*tray_pulse[i])
		tray_labels[i].refresh(count,over,tray_pulse[i],tray_dir[i])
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
	pad=M.part(self,Vector3(-1.32,.195,.75),"OrderPad")
	pad.rotation=Vector3(-.785,.357,.01)
	pad.scale=Vector3(.82,.966,1.)
	# Short throw bounce from the lamp on the operator's side of the keys.
	var bounce:=OmniLight3D.new()
	bounce.position=Vector3(.01,-.135,.75)
	bounce.light_color=Color("ffe3bf")
	bounce.light_energy=.65
	bounce.omni_range=1.04
	bounce.omni_attenuation=.64
	bounce.light_specular=.24
	bounce.light_cull_mask=2
	pad.add_child(bounce)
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
		# The pilot and bezel move with the latched key, above the engraving.
		var seat:=Vector3(0,.061,.033)
		cap.turn([[.015,0],[.014,.003],[.011,.004]],16,Props.GOLD,Props.BRASS,seat,forward,Vector2(.005 if i>=2 else 0.,0.),false)
		cap.commit(k,"Moulded resin",props._surface)
		var pilot:=M.paint("241c13")
		pilot.emission_enabled=true
		pilot.roughness=.2
		pilots.append(pilot)
		var lens:=SphereMesh.new()
		lens.radius=.010
		lens.height=.020
		lens.rings=5
		lens.radial_segments=16
		M.mesh(k,seat+Vector3.BACK*.003,lens,pilot).scale=Vector3(1./k.scale.x,1.,.72)
		var face:=ShaderMaterial.new()
		face.shader=preload("res://order_glaze.gdshader")
		face.set_shader_parameter("letters",ink.get_texture())
		face.set_shader_parameter("tile",Vector2(i if i<2 else i-2,0 if i<2 else 1))
		key_faces.append(face)
		M.panel(k,Vector3(0,0,.033),Vector2(.235,.169),face)
	base.commit(pad,"Desk register",props._surface)
	for part:MeshInstance3D in pad.find_children("*","MeshInstance3D",true,false):
		part.set_layer_mask_value(2,true)

func _slips(d:Node2D)->void:
	reverse=_paper(d,-2)
	recall=_paper(d,-3)
	# One continuous sheet per card keeps the cut edges closed as the corners curl.
	var sheet:=BoxMesh.new()
	sheet.size=Vector3(CARD.x,CARD.y,.009)
	sheet.subdivide_width=11
	sheet.subdivide_height=15
	for i in 5:
		var ticket:=M.part(self,Vector3.ZERO,"Ticket%d"%i)
		ticket.rotation_order=EULER_ORDER_XYZ
		tickets.append(ticket)
		var card:=_print(ticket,Vector3.ZERO,CARD,_paper(d,i),sheet)
		card_inks.append(card.material_override)
		var shade:=ShaderMaterial.new()
		shade.shader=preload("res://contact.gdshader")
		var contact:=M.panel(self,Vector3.ZERO,Vector2(.52,.51),shade)
		contact.rotation.x=-PI*.5
		contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		contact_shadows.append(contact)
	spent_fly=M.part(self,Vector3.ZERO,"SpentFly")
	spent_fly.rotation_order=EULER_ORDER_XYZ
	spent_fly.visible=false
	var spent_mesh:=_print(spent_fly,Vector3.ZERO,CARD,reverse,sheet)
	spent_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		var card_node:=M.part(self,Vector3.ZERO,"Offer%d"%i)
		card_node.rotation_order=EULER_ORDER_XYZ
		card_node.visible=false
		offer_cards.append(card_node)
		var mesh_inst:=_print(card_node,Vector3.ZERO,CARD,_paper(d,10+i),sheet)
		offer_inks.append(mesh_inst.material_override)
		var shade:=ShaderMaterial.new()
		shade.shader=preload("res://contact.gdshader")
		var contact:=M.panel(self,Vector3.ZERO,Vector2(.64,.62),shade)
		contact.rotation.x=-PI*.5
		contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		contact.visible=false
		offer_shadows.append(contact)


func _at_window(d:Node2D)->bool:
	return d.screen in ["title","won","lost"]

func moving(d:Node2D)->bool:
	return not d.calm and (travel!=(0. if _at_window(d) else 1.) or (push>0. and d.overlay==""))

func skip()->void:
	fast_track=true

func _track(d:Node2D)->void:
	var t:=smoother(travel)
	var zoom:=smoother(push)
	var offer_blend:=smoother(offer_t)
	var map_blend:=smoother(map_t)
	var eye:=Vector3(2.975,1.479,3.958).lerp(Vector3(0,1.57,2.76),t)
	eye+=Vector3(-.29,.236,.37)*sin(t*PI)
	var aim:=Vector3(-.443,.44,-.105).lerp(Vector3(0,.62,0),t)
	eye=eye.lerp(Vector3(0,1.52,2.58),offer_blend)
	aim=aim.lerp(Vector3(0,.66,.04),offer_blend)
	if not d.calm:
		var sway:=Vector3(lean.x,lean.y+.008*sin(.92*d.clock),0.)*(1.-.80*map_blend)
		eye+=sway+Vector3(.022*sin(.38*d.clock),.009*sin(.58*d.clock),0.)*(1.-t)
		aim+=sway*.21
		var hit:float=d.clock-d.turning_at-.06
		if d.turned_card>=0 and hit>=0. and hit<.26:
			var weight_mul:float=clampf(.75+.16*d.vfx_targets.size(),.85,1.45)
			var recoil:float=.011*weight_mul*exp(-15.*hit)*sin(58.*hit)
			eye.y-=recoil
			eye.z-=absf(recoil)*.45
		var wax_hit:float=d.clock-signed_at-.03
		if was_signed and wax_hit>=0. and wax_hit<.18:
			eye.y-=.009*exp(-22.*wax_hit)*sin(68.*wax_hit)
		if d.reel>=0:
			var tick_age:float=d.clock-d.tick_at
			if tick_age>=0. and tick_age<.24 and d.game.last.liquidated and d.tick==d.game.last.exit:
				var jolt:=exp(-14.*tick_age)
				eye.x+=.022*jolt*sin(92.*tick_age)
				eye.y-=.014*jolt*sin(68.*tick_age)
			if d.reel_verdict:
				var vage:float=d.clock-d.verdict_at
				if vage>=0. and vage<.26:
					var kick:=exp(-15.*vage)
					if d.verdict_pnl<0:
						eye.x+=.016*kick*sin(78.*vage)
					elif d.verdict_pnl>=20 or d.game.day%4==0:
						eye+=(aim-eye).normalized()*.032*sin(PI*vage/.26)*kick
		var bell:float=d.title_ring if _at_window(d) else d.reel
		if bell>=0. and bell<.49:
			eye+=(aim-eye).normalized()*.064*sin(PI*bell/.49)*exp(-3.7*bell)
	# Swing smoothly over the left wing of the desk to align directly along the
	# unfolded itinerary folio's true surface normal.
	var base_basis:=Transform3D().looking_at(aim-eye,Vector3.UP).basis
	var map_basis_world:=Basis.from_euler(MAP_ROT,EULER_ORDER_YXZ)
	var map_eye:=MAP_OPEN_POS+map_basis_world.z*.955
	var map_cam_basis:=Transform3D().looking_at(MAP_OPEN_POS-map_eye,map_basis_world.y).basis
	var view_eye:=eye.lerp(map_eye,map_blend)
	var view_basis:=Basis(Quaternion(base_basis).slerp(Quaternion(map_cam_basis),map_blend))
	# The glass is tilted. Approach along its actual normal so even the
	# bottom row of the terminal remains visible on narrow viewports.
	var close:=panel.global_position+panel.global_basis.z*1.62
	var close_basis:=Transform3D().looking_at(panel.global_position-close,panel.global_basis.y).basis
	camera.position=view_eye.lerp(close,zoom)
	camera.basis=Basis(Quaternion(view_basis).slerp(Quaternion(close_basis),zoom))
	var half:=deg_to_rad(lerpf(lerpf(16.3,22.,t),22.,maxf(zoom,map_blend)))
	camera.fov=rad_to_deg(2.*atan(tan(half)*maxf(1.,(16./9.)/backdrop.size.aspect())))
	if _cam_attr:
		var focus_dist:float=lerpf(4.8,3.9,t)
		focus_dist=lerpf(focus_dist,1.75,map_blend)
		focus_dist=lerpf(focus_dist,2.35,zoom)
		_cam_attr.dof_blur_far_distance=focus_dist
		_cam_attr.dof_blur_amount=lerpf(.064,.088,maxf(zoom,map_blend))
	effect.set_shader_parameter("terminal",zoom)
	effect.set_shader_parameter("near_desk",maxf(zoom,smoothstep(0.,.54,travel)))
	effect.set_shader_parameter("lamp",camera.unproject_position(props.lamp.to_global(Vector3(0,1.065,.018)))/Vector2(view.size))
	props.bell.rotation.y=lerpf(.48,-.42,t)
	props.bell.scale=Vector3.ONE*lerpf(1.055,.71,t)
	chart.visible=d.game.has_routes() and travel>.16 and map_t<.14
	pad.position.y=.195-.46*(1.-smoothstep(.10,.61,travel))
	pad.visible=travel>.16

func smoother(t:float)->float:
	return t*t*t*(t*(6.*t-15.)+10.)

func _cards(d:Node2D,dt:float)->void:
	var g=d.game
	var title:=_at_window(d)
	if last_day!=g.day or title:
		if not title and last_day>0 and g.day>last_day and g.has_piles() and prev_draw_count>=0 and prev_draw_count<g.hand.size() and not d.calm:
			shuffle_at=d.clock
		last_day=g.day
		prev_draw_count=g.draw_pile.size() if not title else -1
		dealt_at=d.clock-d.elapsed
	var opening:=smoothstep(.25,.78,travel)
	var live_slots:Array[int]=[]
	for idx in g.hand.size():
		if not (idx in g.used): live_slots.append(idx)
	var closing_fly:bool=d.reel>=0 and not d.counting() and not d.calm and g.has_piles()
	var turn_age:float=d.clock-d.turning_at
	var turn_flying:bool=not title and d.turned_card>=0 and d.turned_card<tickets.size() and turn_age>=0. and turn_age<.24 and not d.calm and map_t<.22
	if turn_flying:
		if last_turn!=d.turning_at:
			played_from=tickets[d.turned_card].transform
			last_turn=d.turning_at
		var fall:=smoothstep(0.,1.,clampf(turn_age/.24,0.,1.))
		var tray_well:=Vector3(.64,.34,-.04) if g.has_piles() else Vector3(played_from.origin.x,.14,.80)
		var end_pose:=Vector3(-PI*.48,PI,0.)
		spent_fly.visible=true
		spent_fly.position=played_from.origin.lerp(tray_well,fall)+Vector3.UP*(.15*sin(PI*fall))
		var start_rot:=played_from.basis.orthonormalized().get_euler(EULER_ORDER_XYZ)
		spent_fly.rotation=start_rot.lerp(end_pose,fall)
		spent_fly.scale=Vector3.ONE*lerpf(1.,.34,fall*fall)
	else:
		spent_fly.visible=false
	for i in tickets.size():
		var ticket:=tickets[i]
		var in_hand:bool=i<g.hand.size() and not title and not (d.screen=="reward" and not g.needs_route()) and map_t<.22
		var used:bool=i in g.used and in_hand
		var draw_age:float=d.clock-d.drawn_at
		var mid_draw:bool=not title and in_hand and not used and d.drawn_slot==i and draw_age>=0. and draw_age<.34 and not d.calm
		var hide_spent:bool=used and not closing_fly
		var waiting_draw:bool=mid_draw and draw_age<.06
		ticket.visible=((travel<.55 and i<=1) or (in_hand and not hide_spent)) and not waiting_draw
		contact_shadows[i].visible=ticket.visible
		if not ticket.visible: continue
		var ink:=card_inks[i]
		var texture:ViewportTexture=reverse.get_texture()
		if ink.get_shader_parameter("reverse_face")!=texture: ink.set_shader_parameter("reverse_face",texture)
		var focus:bool=d.selected==i and not used
		var over:bool=d.hover=="card%d"%i and not used and g.plays()<g.play_limit() and d.overlay==""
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
		if not used and not live_slots.is_empty() and g.used.size()>0:
			var live_pos:float=live_slots.find(i)-(live_slots.size()-1.)*.5
			offset=lerpf(offset,live_pos,.45)
		var height:=.344-offset*offset*.004+.005*sin(i*4.)+maxf(-offset,0.)*.006
		height+=.056 if focus else (.036 if over else 0.)
		var target:=Vector3(offset*.365,height,.815+.008*offset*offset)
		var tilt:=-.845
		var yaw:=-.074*offset+.066
		var roll:=-offset*.095+.018*sin(7.*i)
		var card_scale:=1.+(.052 if focus else .030 if over else 0.)
		if closing_fly:
			var rank:int=maxi(0,live_slots.find(i))
			target=Vector3(.64,.33,-.04)
			tilt=-PI*.48
			yaw=PI
			roll=0.
			card_scale=.36
		elif focus or over:
			tilt-=.058
			yaw+=.095
			target.z+=.045
		var pose:=Vector3(tilt,yaw,roll)
		var weight:=1. if d.calm or dt>.3 else 1.-exp(-dt*19.)
		var undo_age:float=d.clock-d.rewound_at
		if mid_draw:
			var u:=smoothstep(.06,.34,draw_age)
			var src:=Vector3(-.64,.34,-.03)
			var start_rot:=Vector3(-PI*.48,PI+pose.y,0.)
			ticket.position=src.lerp(target,smoother(u))+Vector3.UP*(.14*sin(PI*u))
			ticket.rotation=start_rot.lerp(pose,smoothstep(.15,.95,u))
			ticket.scale=Vector3.ONE*lerpf(.42,card_scale,u)
		elif not used and d.rewound_card==i and undo_age>=0. and undo_age<.27 and not d.calm:
			if last_undo!=d.rewound_at:
				undo_from=Transform3D(Basis.from_euler(Vector3(-PI*.48,PI,0.)),Vector3(.64,.34,-.04))
				last_undo=d.rewound_at
			var u:=smoothstep(0.,.27,undo_age)
			ticket.position=undo_from.origin.lerp(target,u)+Vector3.UP*(.15*sin(PI*u))
			var start:=undo_from.basis.orthonormalized().get_euler(EULER_ORDER_XYZ)
			ticket.rotation=start.lerp(pose,u)
			ticket.scale=Vector3.ONE*lerpf(.45,card_scale,u)
		elif t<1.:
			var flip:=fresh or i>1 or redraw
			var rest:=Vector3(target.x*1.12,.05,2.14) if flip else Vector3(.196+i*.32,.032+.021*i,1.011)
			if redraw: rest=Vector3(-.58,.31,.09)
			var turn:=Vector3(-PI*.48,PI+pose.y if flip else .34-i*.3,0.)
			var lift:=.16 if fresh else .075
			ticket.position=rest.lerp(target,t)+Vector3.UP*(lift*sin(t*PI))
			ticket.rotation=turn.lerp(pose,t)
			if flip:
				ticket.position.x=lerpf(rest.x,target.x,smoothstep(0.,.76,t))
				ticket.rotation.y=lerpf(turn.y,pose.y,smoothstep(.37,.94,t))
				ticket.position.z+=.035*offset*sin(PI*t)
			var sample_size:=1.536 if i<2 else 1.
			ticket.scale=ticket.scale.lerp(Vector3.ONE*lerpf(sample_size,card_scale,opening),weight)
		else:
			ticket.rotation=ticket.rotation.lerp(pose,weight)
			ticket.position=ticket.position.lerp(target,weight)
			var sample_size:=1.536 if i<2 else 1.
			ticket.scale=ticket.scale.lerp(Vector3.ONE*lerpf(sample_size,card_scale,opening),weight)
		var foot:=ticket.to_global(Vector3(0,-CARD.y*.5,0))
		var contact:=contact_shadows[i]
		contact.position=Vector3(foot.x-.023,.004,foot.z-.049)
		contact.rotation.y=ticket.rotation.y
		contact.scale=Vector3(card_scale,.52*card_scale,1.)

func _offer_cards(d:Node2D,dt:float,active:bool)->void:
	var g=d.game
	if active and not was_offer:
		offer_shown_at=d.clock-dt
	was_offer=active
	var weight:=1. if d.calm or dt>.3 else 1.-exp(-dt*17.)
	var age:float=d.clock-offer_shown_at
	for i in offer_cards.size():
		var card_node:=offer_cards[i]
		var contact:=offer_shadows[i]
		var visible_card:bool=active and i<g.rewards.size()
		card_node.visible=visible_card
		contact.visible=visible_card
		if not visible_card: continue
		var ink:=offer_inks[i]
		if ink.get_shader_parameter("reverse_face")!=reverse.get_texture():
			ink.set_shader_parameter("reverse_face",reverse.get_texture())
		var over:bool=d.hover=="pick%d"%i and d.pending_spend=="" and d.overlay==""
		var dim_pending:bool=d.pending_spend!=""
		var offset:float=i-(g.rewards.size()-1.)*.5
		var base_y:float=.392-absf(offset)*.008
		if over: base_y+=.042
		elif dim_pending: base_y-=.030
		var target:=Vector3(offset*.47,base_y,.74+absf(offset)*.012+(0.035 if over else 0.))
		var tilt:=-.76-(.055 if over else 0.)
		var yaw:=-offset*.095+(.065 if over else 0.)
		var roll:=-offset*.028
		var scale_goal:=1.08+(.06 if over else (-.05 if dim_pending else 0.))
		var u:=1. if d.calm else smoothstep(.0+i*.045,.28+i*.045,age)
		var flip_yaw:=0.
		if g.rerolled and not d.calm:
			var rev:=clampf((d.elapsed-i*.055)/.30,0.,1.)
			flip_yaw=PI*(1.-smoothstep(0.,1.,rev))
			target.y+=.07*sin(PI*rev)
		var pose:=Vector3(tilt,yaw+flip_yaw,roll)
		if u<1.:
			# Slide forward out of the dark under the terminal onto the felt pool.
			var rest:=Vector3(offset*.34,.31,.38)
			var start_rot:=Vector3(-PI*.46,yaw,0.)
			card_node.position=rest.lerp(target,smoother(u))+Vector3.UP*(.06*sin(PI*u))
			card_node.rotation=start_rot.lerp(pose,smoothstep(.12,.92,u))
			card_node.scale=Vector3.ONE*lerpf(.86,scale_goal,u)
		else:
			card_node.position=card_node.position.lerp(target,weight)
			card_node.rotation=card_node.rotation.lerp(pose,weight)
			card_node.scale=card_node.scale.lerp(Vector3.ONE*scale_goal,weight)
		var foot:=card_node.to_global(Vector3(0,-CARD.y*.5,0))
		contact.position=Vector3(foot.x-.02,.004,foot.z-.045)
		contact.rotation.y=card_node.rotation.y
		contact.scale=Vector3(scale_goal,.56*scale_goal,1.)

func _copies(d:Node2D,q:Dictionary,dt:float)->bool:
	var g=d.game
	var offer:bool=d.screen=="trade" and not g.contract.is_empty() and (not g.has_played() or g.signed_contract)
	var lift:bool=offer and d.hover=="contract" and d.overlay==""
	hover_lift=lerpf(hover_lift,1. if lift else 0.,1. if d.calm else 1.-exp(-16.*dt))
	var rise:=smoothstep(.1,.83,travel) if offer else 0.
	stack.position=Vector3(1.545,.089,.02).lerp(Vector3(1.54,.557,.04),rise)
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
		var land:=smoothstep(0.,.11,age)
		var size:=.18+.82*land+.15*sin(PI*smoothstep(.06,.24,age))
		seal.scale=Vector3.ONE*size
		seal.position.z=.004+.052*(1.-land)*(1.-land)
		seal.rotation.z=-.17+.34*(1.-smoothstep(0.,.20,age))
		if not d.calm and age<.22:
			var press:=sin(PI*clampf((age-.03)/.15,0.,1.))
			contract_page.position.z-=.016*press
	else:
		seal.position.z=.004
	return offer

# A single 150 ms flash per 35 s slot. Vary its start by up to five
# seconds either way without consuming any of the run's random draws.
static func _lightning(now:float)->float:
	var slot:=floorf(now/35.)
	var age:=fposmod(now,35.)-30.-4.8*sin(slot*2.41)
	return smoothstep(0.,.035,age)*(1.-smoothstep(.035,.15,age))

func _tube_current(now:float,dt:float,pressure:float)->void:
	# Trigger once in advance(), not in invalidate(), which can run twice
	# per frame. A one-frame slip stays one frame even on a 120 Hz display.
	var slip:=false
	if pressure>0.:
		sync_wait-=dt*pressure
		if sync_wait<=0.:
			slip=true
			sync_wait=5.5+1.7*sin(now*2.3)
	var glass:ShaderMaterial=printheads[0].glass
	glass.set_shader_parameter("seconds",now)
	glass.set_shader_parameter("pressure",pressure)
	glass.set_shader_parameter("line_slip",slip)

func advance(d:Node2D,dt:float)->void:
	var g=d.game
	var settings:bool=d.overlay in d.Preferences.PAGES
	var map_stage:bool=(d.overlay=="itinerary" or (d.screen=="reward" and g.needs_route() and d.overlay in ["","details"])) and not settings and g.has_routes()
	var offer_stage:bool=d.screen=="reward" and not g.needs_route() and d.overlay in ["","details"]
	defocus.visible=not settings and (d.overlay=="details" or (not offer_stage and not map_stage and (d.screen=="reward" or d.overlay!="")))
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
	var offer_goal:=1. if offer_stage else 0.
	offer_t=offer_goal if d.calm else move_toward(offer_t,offer_goal,dt/.32)
	var map_goal:=1. if map_stage else 0.
	map_t=map_goal if d.calm else move_toward(map_t,map_goal,dt/.36)
	var mb:=smoother(map_t)
	map_board.visible=map_stage or map_t>.08
	map_shadow.visible=map_board.visible
	if map_board.visible:
		map_board.position=MAP_FOLD_POS.lerp(MAP_OPEN_POS,mb)
		map_board.rotation=MAP_ROT
		map_board.scale=Vector3(lerpf(.54,1.,mb),lerpf(.54,1.,mb),1.)
		map_shadow.position=Vector3(map_board.position.x,.004,map_board.position.z+.06)
		map_shadow.scale=Vector3(lerpf(.54,1.,mb),lerpf(.54,1.,mb),1.)
		map_surface.invalidate(d.overlay=="itinerary")
	if travel==goal and push==zoom: fast_track=false
	var pointer:=Vector2.ZERO
	if not d.calm and d.pointer!=Vector2.ZERO and not d.controls.pad and d.overlay=="":
		pointer=((d.pointer-backdrop.position)/backdrop.size*2.-Vector2.ONE).limit_length()
	lean=lean.lerp(pointer*Vector2(.04,-.031),1. if d.calm else 1.-exp(-5.5*dt))
	_track(d)
	transition.advance(d,dt)
	var ending:bool=d.screen in ["won","lost"]
	var dawn:=1.-smoother(travel) if d.screen=="won" else 0.
	city.daybreak(dawn)
	var storm_amt:float=0.15 if _at_window(d) else clampf(float(maxi(1,g.day)-1)/10.0,0.08,1.0)
	var pre_dawn:float=.62 if d.screen=="trade" and g.day==12 else 0.0
	city.set_weather(storm_amt*(1.-dawn),pre_dawn*(1.-dawn))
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
	var tape_feed:float=clampf((float(maxi(0,g.day-1))*.065+float(g.plays())*.14),0.,1.) if not _at_window(d) else .18
	props.set_session(g.day,d.screen=="won",g.service() if d.screen=="trade" else "",audit,tape_feed)
	props.animate(d.clock,d.calm,audit or offer)
	var follow:=1. if d.calm else 1.-exp(-17.*dt)
	var bell_over:bool=d.hover in ["settle","ring"] and d.overlay==""
	bell_lift=lerpf(bell_lift,.012 if bell_over else 0.,follow)
	props.plunger.position.y=bell_lift-impulse*.052
	map_lift=lerpf(map_lift,1. if d.hover=="map" and d.overlay=="" else 0.,follow)
	chart.position=MAP_FOLD_POS+Vector3(0.,.012*map_lift,0.)
	chart.rotation=MAP_ROT+Vector3(.05*map_lift,0.,0.)
	map_corner.basis=Basis(Vector3(1,-1,0).normalized(),-.24-.67*map_lift)
	map_stock.emission_energy_multiplier=.205+.11*map_lift
	props.strike(strike,d.calm)
	tension=lerpf(tension,risk*(1.-smoother(push)),1. if d.calm else 1.-exp(-6.*dt))
	var now:float=d._now()
	var live:bool=not d.calm and risk>0. and d.overlay=="" and d.reel<0.
	_tube_current(now,dt,tension if live else 0.)
	var pulse:=0.
	var thunder:=_lightning(now)*(1.-dawn) if not d.calm else 0.
	if not d.calm:
		# Irregular, short dips with no independent random draws from the deck.
		var surge:=smoothstep(.87,.975,cos(1.61*now+.6*sin(now*2.1)))
		pulse=surge*(.012+tension*(.042+.034*sin(now*63.)))
	var voltage:=1.-.13*tension-pulse-.086*impulse
	var mood_flash:=Vector3.ZERO
	var mood_vignette:=0.
	if not d.calm and d.reel>=0:
		if q.get("liquidated",false) and d.tick==q.exit:
			var lage:float=clampf((d.clock-d.tick_at)/.32,0.,1.)
			var lfade:float=(1.-lage)*(1.-lage)
			voltage-=.32*lfade
			mood_flash=Vector3(.19,.018,.012)*lfade
			mood_vignette=.65*lfade
		elif d.reel_verdict:
			var vage:float=clampf((d.clock-d.verdict_at)/.42,0.,1.)
			var vfade:float=sin(PI*vage)*(1.-.35*vage)
			if d.verdict_pnl<0:
				mood_flash=Vector3(.14,.012,.008)*vfade
				mood_vignette=.55*vfade
				voltage-=.14*vfade
			elif d.verdict_pnl>=20 or g.day%4==0:
				mood_flash=Vector3(.16,.11,.045)*vfade
				voltage+=.28*vfade
	city.animate(d.clock,d.calm,thunder,voltage)
	warm.light_energy=LAMP_POWER*voltage*(.88 if audit else 1.0)
	bulb.light_energy=(.09 if _forward else .07)*voltage
	window.light_energy=.31+.091*thunder
	rim.light_energy=(.34 if _forward else .31)+.053*thunder
	blind_light.light_energy=(4.2 if _forward else 1.5)*(1.0-dawn*.65)+thunder*2.2
	shelf_fill.light_energy=(.85 if _forward else .45)*voltage
	map_light.light_energy=(2.4 if _forward else 1.4)*smoother(map_t)*voltage
	var audit_goal:float=(1.15 if _forward else .55) if audit else 0.0
	audit_spot.light_energy=audit_goal if d.calm else lerpf(audit_spot.light_energy,audit_goal,1.-exp(-4.5*dt))
	var card_burst:=0.
	if not d.calm and d.vfx_at>=0. and d.clock-d.vfx_at>=0. and d.clock-d.vfx_at<.40:
		var cb_u:float=clampf((d.clock-d.vfx_at)/.40,0.,1.)
		card_burst=(1.-cb_u)*(1.-cb_u)*clampf(.72+.18*d.vfx_targets.size(),.76,1.42)
		mood_flash+=Vector3(.105,.078,.030)*card_burst
	light.light_color=light.light_color.lerp(Color("ffd98c") if card_burst>.35 else color,1. if d.calm else 1.-exp(-9.*dt))
	light.light_energy=(.26 if _forward else .21)+.29*impulse+(.0 if d.calm else (.19*maxf(0.,1.-(d.clock-d.impact_at)*3.)+.78*card_burst))
	effect.set_shader_parameter("pressure",tension)
	effect.set_shader_parameter("quiet",1. if d.calm else 0.)
	effect.set_shader_parameter("seconds",now)
	effect.set_shader_parameter("mood_flash",mood_flash)
	effect.set_shader_parameter("mood_vignette",mood_vignette)
	air.set_shader_parameter("seconds",now)
	# The lens passes through the cone on its way to the terminal. Let
	# the foreground haze clear before the near plane cuts into it.
	air.set_shader_parameter("power",voltage*(1.-smoother(push)))
	props._surface.set_shader_parameter("voltage",voltage)
	dust.visible=not d.calm and push<.95
	dust.emitting=not d.calm
	var flash:=maxf(0.,1.-(d.clock-d.coins_at)*1.8) if not d.calm else 0.
	effect.set_shader_parameter("strike",impulse+flash)
	_feed(d,dt,follow)
	_cards(d,dt)
	_offer_cards(d,dt,offer_stage)
	var short_cue:bool=false
	if d.screen=="trade" and d.side==1 and d.reel<0 and d.overlay=="" and not g.deltas.is_empty():
		var q_short:Dictionary=g.preview(-1,d.stake)
		short_cue=(q.get("liquidated",false) and not q_short.get("liquidated",false)) or (q_short.get("pnl",0)>=q.get("pnl",0)+6 and q_short.get("pnl",0)>0)
	for i in KEYS.size():
		var active:bool=[d.side==1,d.side==-1,d.stake==1,d.stake==2,d.stake==4][i]
		var pressed:bool=d.press_key==KEYS[i] and (d.holding_key or d.clock-d.key_at<.12)
		var over:bool=d.hover==KEYS[i] and d.overlay==""
		var depth:=.055 if pressed else (.072 if active else (.111 if over else .104))
		caps[i].position.z=lerpf(caps[i].position.z,depth,1. if d.calm else 1.-exp(-dt*(43. if pressed else 22.)))
		var pigment:Color=[d.up_color,d.down_color,Color("e8a849"),Color("e8a849"),Color("de4c28")][i]
		var nudge:=short_cue and i==1 and not active
		var cue_glow:=.38 if d.calm else .18+.46*(.5+.5*sin(d.clock*4.4))
		pilots[i].albedo_color=pigment.darkened(.55 if active else (.72 if nudge else .9))
		pilots[i].emission=pigment*pigment
		pilots[i].emission_energy_multiplier=1.95 if active else (cue_glow if nudge else .018)
		key_faces[i].set_shader_parameter("touch",1. if over or pressed else .0)
	map_print.invalidate()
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
		if id=="archive" and not d.stars.is_empty():
			var star_x:=centre.x+span*.5+16.
			var star_box:=Rect2(star_x,r.position.y+8.,78.,44.)
			d.zones["archive"]=Rect2(r.position,Vector2(maxf(80.,star_x-r.position.x-4.),r.size.y))
			d.zones["stars"]=star_box
			d.key_caps["stars"]=true
			var hot:bool=d.hover=="stars"
			var star_press:=2. if d.press_key=="stars" and d.holding_key else 0.
			var star_col:=Color("fff1cc") if hot else accent
			if hot:
				Pix.rounded(d,star_box,Color("e7bb781e"),6.,Color("e7bb7888"),1.)
			Pix.star(d,star_x+18.,centre.y+star_press,7.5,7.5,star_col)
			d._text("%d/%d"%[d.stars.size(),d.Epiphany.ORDER.size()],star_x+32.,centre.y+6.+star_press,17,star_col,d.mono,44.)
	Marquee._language(d,Vector2(x,744))
	d.Preferences.credit(d)
	var bell:=_point(props.bell,Vector3(0,.31,0))
	d.zones["ring"]=Rect2(bell-Vector2(128,132),Vector2(256,264))
	var moon_at:=_point(city,MOON)
	d.zones["moon"]=Rect2(moon_at-Vector2(33,33),Vector2(66,66))
	if d.moon_link>=0: d.draw_arc(bell,84,0,TAU,64,accent,1.8,true)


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

func offer(d:Node2D)->void:
	var g=d.game
	commands=Surface.offer_zones(d)
	for id:String in commands:
		d.zones[id]=_tube_rect(commands[id])
		d.key_caps[id]=true
	if d.pending_spend=="":
		for i in mini(offer_cards.size(),g.rewards.size()):
			var rect:=_project(offer_cards[i],CARD.x,CARD.y)
			var id:="pick%d"%i
			d.zones[id]=rect
			if d.hover==id:
				_lozenge(d,Vector2(rect.get_center().x,minf(rect.end.y+12.,797.)),6.,d.GOLD)
	d._table_menu()
	printheads[0].invalidate()
	for surface in printheads:
		if surface.index>=10: surface.invalidate()

func _map_point(pixel:Vector2)->Vector2:
	var p:=pixel/MAP_RASTER*2.-Vector2.ONE
	return _point(map_board,Vector3(p.x*MAP_BOARD.x,-p.y*MAP_BOARD.y,0)*.5)

func _map_rect(box:Rect2)->Rect2:
	var r:=Rect2(_map_point(box.position),Vector2.ZERO)
	for i in range(1,4):
		r=r.expand(_map_point(box.position+box.size*Vector2(i if i<2 else i-2,0 if i<2 else 1)))
	return r

func map_pixel(point:Vector2)->Vector2:
	var viewport_point:=(point-backdrop.position)*Vector2(view.size)/backdrop.size
	var local:=map_board.global_transform.affine_inverse()
	var origin:=local*camera.global_position
	var dir:=local.basis*camera.project_ray_normal(viewport_point)
	if dir.z>=-.001: return Vector2.INF
	var hit:=origin-dir*(origin.z/dir.z)
	var p:=Vector2(hit.x,-hit.y)*2./MAP_BOARD
	return (Vector2.ONE+p)*MAP_RASTER*.5

func map_at(d:Node2D,point:Vector2)->String:
	var px:=map_pixel(point)
	if not Rect2(Vector2.ZERO,MAP_RASTER).has_point(px): return ""
	for id:String in map_commands:
		if id in d.zones and map_commands[id].has_point(px): return id
	return ""

func map_view(d:Node2D,peek:bool)->void:
	map_surface.invalidate(peek)
	var layout:Dictionary=d.Itinerary.layout_zones(d,peek,Rect2(Vector2.ZERO,MAP_RASTER))
	var zones_src:Dictionary=layout.zones
	var caps_src:Dictionary=layout.caps
	map_commands=zones_src.duplicate()
	for id:String in map_commands:
		d.zones[id]=_map_rect(map_commands[id])
		if caps_src.has(id): d.key_caps[id]=true
	if not peek:
		d._table_menu()

func card_at(d:Node2D,point:Vector2)->String:
	var viewport_point:=(point-backdrop.position)*Vector2(view.size)/backdrop.size
	var ray_o:=camera.global_position
	var ray_d:=camera.project_ray_normal(viewport_point)
	var best_id:=""
	var best_dist:=INF
	var list:Array[Node3D]=offer_cards if d._offer_in_room() else tickets
	var prefix:String="pick" if d._offer_in_room() else "card"
	for i in list.size():
		var id:="%s%d"%[prefix,i]
		if not d.zones.has(id) or not list[i].visible: continue
		var inv:=list[i].global_transform.affine_inverse()
		var o:=inv*ray_o
		var dir:=inv.basis*ray_d
		if absf(dir.z)<.001: continue
		var dist:=-o.z/dir.z
		if dist<=0. or dist>=best_dist: continue
		var hit:=o+dir*dist
		if absf(hit.x)<=CARD.x*.52 and absf(hit.y)<=CARD.y*.52:
			best_dist=dist
			best_id=id
	return best_id

func trade(d:Node2D)->void:
	if travel<1.: return
	var g=d.game
	var step:float=730./g.candles
	for i in g.candles:
		d.zones["bar%d"%i]=_tube_rect(Rect2(80.+i*step,58,step,300))
	for i in g.hand.size():
		var rect:=_project(tickets[i],CARD.x,CARD.y)
		var id:="card%d"%i
		if i in g.used or g.plays()>=g.play_limit(): continue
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
	if not g.contract.is_empty() and not g.has_played():
		d.zones["contract"]=_project(contract_page,SLIP.x,SLIP.y)
		d.key_caps["contract"]=true
	_controls(d)
	if d.dragging and d.selected>=0:
		var start:=_point(tickets[d.selected],Vector3(0,CARD.y*.43,0))
		d.draw_line(start,d.pointer,Color(d.GOLD,.75),1.8,true)
		d.draw_circle(d.pointer,9,d.GOLD,false,2.,true)
	d._table_menu()
	printheads[0].invalidate()
	if printheads[0].show_lesson: d.cue_area=_tube_rect(Rect2(30,440,780,38))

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
	if map_t<.05:
		var tag:=_point(props.bell,Vector3(0,.093,.403))
		var lit:bool=d.hover=="settle" or d.cue_target=="settle"
		var right:=_point(props.bell,Vector3(.12,.093,.403))
		d.draw_set_transform(tag,(right-tag).angle())
		d.engrave("取消" if d.selected>=0 else ("Y  "+d.tr_text("敲钟收盘") if d.controls.pad else "敲钟收盘"),-68,6,136,22,Color("ffdb98") if lit else Color("f4ca83"),d.face)
		d.draw_set_transform_matrix(Transform2D.IDENTITY)
	if chart.visible:
		d.zones["map"]=_project(chart,CHART.x,CHART.y,.005).grow(4.).intersection(d.ALL)
		d.key_caps["map"]=true
	if d.game.allows_undo() and d.selected<0 and d.game.has_played():
		if d.game.has_piles():
			d.zones["undo"]=_project(trays[1],TRAY_FACE.x,TRAY_FACE.y).grow(3.)
		else:
			var last:Node3D=tickets[d.game.used.back()]
			d.zones["undo"]=_project(last,CARD.x,CARD.y,-.0045)
		d.key_caps["undo"]=true
	if d.game.has_piles():
		for i in 2:
			if i==1 and d.zones.has("undo"): continue
			d.zones[TRAY_KEYS[i]]=_project(trays[i],TRAY_FACE.x,TRAY_FACE.y).grow(3.)
			d.key_caps[TRAY_KEYS[i]]=true
