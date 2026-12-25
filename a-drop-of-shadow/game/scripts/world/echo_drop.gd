class_name EchoDrop
extends Node3D

## The spirit always faces the camera. Its sign lies parallel to the board
## and follows the pending move through an orbit. Both reuse pixel atlases.
const WATER := Color("#26e0d4")
const PALETTE := {
	"k": Color("#063447f5"), "b": Color("#087c94d5"), "p": Color("#0cb8bbc0"),
	"l": Color(WATER, 0.61), "i": Color("#43ffe6a8"), "g": Color("#93fff6bc"),
	"c": Color("#cafffaf6"), "w": Color("#fffdfaff"), "r": Color("#ffb0c9ff"),
	"h": Color("#ffdfa4ff"), "s": Color("#ff9675ff")
}
const DROP := [
	".............kkk........",
	"............kcwk........",
	"...........kcglk........",
	"..........kcgilk........",
	".........kcgiilk........",
	"........kcgiillpk.......",
	".......kcgiillllpk......",
	"..c...kcggiilllllpk.....",
	".cwc.kcwgiihhhhhllpk....",
	"..c.kcwggiiphphplllpk...",
	"....kwggiillphpllllpk...",
	"...kcwggiilphphpllllpk..",
	"...kwggiillhhhhhllllpk..",
	"..kcggiillllllllllllppk.",
	"..kggiikkkilllllkkklppk.",
	"..kgiikwkkillllkwkklppk.",
	"..kgiikkkkiilllkkkklppk.",
	"..kgiikkkkiilllkkkklppk.",
	"..kgiirrrillkkllrrrlppk.",
	"...kgiillllkllkllllppk..",
	"...kgiilllllllllllppbk..",
	"....kliilllllllllppbk.c.",
	".....kpllllllllpppbk.cwc",
	"......kbppppppppbbk...c.",
	"........kbbbbbbbk.......",
	".........kkkkkkk........"
]
const GO := [
	"....kkk....",
	"...kwwwk...",
	"..kwwcwwk..",
	".kwwcgcwwk.",
	"kwwcglgcwwk",
	"kcggpkpggck",
	".kppk.kppk.",
	"..kk...kk..",
	"....kgk....",
	"....kpk....",
	".....k....."
]
const STOP := [
	".kkkkkkkkk.",
	"ksssssssssk",
	"ksssssssssk",
	".kkkkkkkkk.",
	"....kkk....",
	"...khhhk...",
	"..khhshhk..",
	".khhskshhk.",
	".kskk.kksk.",
	"..k.....k..",
	"..........."
]

static var _faces: Texture2D
static var _signs: Texture2D
var _drop := Sprite3D.new()
var _sign := Sprite3D.new()
var _direction := Vector3.ZERO
var _blocked := false
var _clock := 0.0
var _quiet := false


# Bake the expression variations once. The hourglass remains legible while
# blinking, and a frown plus a bar indicate a wall even without colour.
static func _atlas(body: bool) -> Image:
	var cols := 24 if body else 11
	var rows := 26 if body else 11
	var frames := 3 if body else 2
	var result := Image.create(cols * frames, rows, false, Image.FORMAT_RGBA8)
	for pose in frames:
		var art: Array = DROP if body else (GO if pose == 0 else STOP)
		for y in rows:
			for x in cols:
				var key: String = art[y][x]
				if body and y >= 14 and y <= 17 and (x in range(6, 10) or x in range(15, 19)):
					if pose == 1:
						key = "k" if y == 16 else "l"
					elif pose == 2:
						var local := x - (6 if x < 10 else 15)
						key = "k" if y == (14 + (local >> 1) if x < 10 else 15 - (local >> 1)) else "l"
				if body and y in [18, 19] and x >= 11 and x <= 14:
					key = "l"
					if pose == 2:
						if x in [12, 13] and y == 18:
							key = "k"
					elif (x in [11, 14]) == (y == 18):
						key = "k"
				if key != ".":
					# The water is translucent, the intent glyph is solid.
					var ink: Color = PALETTE[key]
					result.set_pixel(x + cols * pose, y, ink if body else Color(ink, 1.0))
	return result


func _init() -> void:
	name = "EchoDrop"
	if _faces == null:
		_faces = ImageTexture.create_from_image(_atlas(true))
		_signs = ImageTexture.create_from_image(_atlas(false))
	for sprite: Sprite3D in [_drop, _sign]:
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sprite.shaded = false
		sprite.pixel_size = 0.033
		add_child(sprite)
	_drop.name = "Spirit"
	_drop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_drop.texture = _faces
	_drop.hframes = 3
	_sign.name = "Intention"
	_sign.texture = _signs
	_sign.hframes = 2
	_sign.visible = false
	# The short stop mark must still be visible at a raised wall.
	_sign.no_depth_test = true
	_sign.render_priority = 4
	_pose()


func sync_pose(at: Vector3, target: Vector3, queued: bool, blocked: bool, reduced: bool, warp_scale: float = 1.0) -> void:
	position = at
	scale = Vector3.ONE * clampf(warp_scale, 0.001, 1.0)
	_direction = (target - at).slide(Vector3.UP).normalized() if queued else Vector3.ZERO
	_blocked = queued and blocked
	_quiet = reduced
	_drop.visible = warp_scale > 0.001
	_sign.visible = _drop.visible and not _direction.is_zero_approx()
	if _sign.visible:
		# Local +Y on the sprite points towards the intended tile.
		_sign.basis = Basis(_direction.cross(Vector3.UP), _direction, Vector3.UP)
		_sign.frame = 1 if _blocked else 0
	set_process(not _quiet and _drop.visible)
	_pose()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock = fposmod(_clock + delta, 1000.0)
		_pose()


func _pose() -> void:
	var bob := 0.0 if _quiet else sin(_clock * 3.3)
	var blink := not _quiet and fposmod(_clock, 4.1) > 3.96
	_drop.frame = 2 if _blocked else (1 if blink else 0)
	_drop.position = Vector3.UP * (0.53 + 0.046 * bob)
	if _sign.visible:
		var advance := 0.0 if _quiet or _blocked else 0.024 * sin(_clock * 4.6)
		_sign.position = _drop.position + _direction * (0.57 + advance)
