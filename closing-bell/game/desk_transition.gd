extends TextureRect
## Blend from the last composited frame, including any half-finished dissolve.
## The room, camera, CRT and game clock continue to run behind the outgoing page.
var page := ""
var age := 0.
var span := 0.
var presented := false

func install(d:Node2D) -> void:
	name = "PageDissolve"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	z_index = 100
	hide()
	d.add_child(self)
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.connect(_presented, CONNECT_ONE_SHOT)

func _presented() -> void:
	presented = true

func _page(d:Node2D) -> String:
	if d.preparing and not d.calm and d.overlay=="": return "trade"
	match d.overlay:
		"help": return str("help/",d.guidebook.page,"/",d.guidebook.keys)
		"archive": return str("archive/",d.archive.page)
		"study": return str("study/",d.studies.page)
		"":
			if d.screen == "reward":
				if d.game.needs_route(): return "fork"
				if d.game.upgrading(): return "upgrade"
				if d.game.exchanging(): return "exchange"
				return "offer"
			# The title lettering reappears only once the camera is home.
			if d.screen=="title" and d.office.travel>0.: return "return"
			if d.screen in ["title","won","lost"] and d.office.push>0.: return "return"
			return d.screen
	return d.overlay

func resize_to(d:Node2D) -> void:
	position = -d.position
	size = d.viewport_size()

func shielded() -> bool:
	return visible and age < span*.52

func _is_2d_codex(tag: String) -> bool:
	var head := tag.get_slice("/", 0)
	return head in ["archive", "help", "study", "stars", "details"]

func advance(d:Node2D, dt:float) -> void:
	var next := _page(d)
	if next != page:
		var previous := page
		page = next
		# Only crossfade standalone 2D codex sheets; in-room 3D views
		# (desk, CRT, unfolding map, 3D reward cards) transition smoothly via Camera3D.
		if not previous.is_empty() and (_is_2d_codex(next) or _is_2d_codex(previous)) and presented and dt < .3:
			# One transfer per page turn, never per frame or on card hover.
			var frame:Image = d.get_viewport().get_texture().get_image()
			if frame and not frame.is_empty():
				texture = ImageTexture.create_from_image(frame)
				resize_to(d)
				age = 0.
				span = .12 if d.calm else .18
				show()
	if not visible: return
	age += dt
	self_modulate.a = 1. - smoothstep(0.,span,age)
	if age >= span:
		hide()
		texture = null
