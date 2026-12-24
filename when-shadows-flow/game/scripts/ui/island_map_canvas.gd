class_name IslandMapCanvas
extends Control

## Faithful High-DPI Godot Recreation of demo.html's Iconic Floating Island Adventure Map Level Picker!
## Features:
## - Distinct sculpted floating landmass per island (using demo.html's exact coastLine + cliff extrusion + river & waterfall + trees/crystals!)
## - Iconic island Monument perched at the northern peak (all 10 unique monuments!)
## - Winding curved stepping-stone trail (routesAtSea) connecting stages 01..08 with glowing cleared paths
## - Tactile numbered stage medallions with 3 golden stars & animated SpringBud sprout mascot perched above the active stage!
## - Returning Island Resident Guardian pixel-art spirit resting/awakening in the island clearing!
## - Bottom 10-Island Archipelago Miniature Navigation Strip connected by dotted ocean routes!
## - Full Mouse hover/click + Keyboard + Gamepad interaction!

signal stage_clicked(level_idx: int)
signal island_clicked(island_idx: int)
signal sail_requested(delta: int)

const COAST_LINE: Array = [
	[48,249],[75,193],[141,166],[184,105],[258,75],[326,84],[374,110],[424,102],[463,72],
	[542,64],[620,110],[662,101],[706,64],[787,73],[856,110],[890,147],[944,173],[949,235],
	[896,282],[863,324],[792,359],[694,350],[644,381],[557,398],[494,386],[419,410],[305,389],
	[256,352],[163,342],[106,306]
]

const ROUTES_AT_SEA: Array = [
	[[142,251],[254,145],[391,187],[356,316],[515,326],[604,215],[739,138],[850,246]],
	[[144,211],[241,310],[386,261],[331,136],[542,192],[622,311],[778,286],[854,163]],
	[[163,270],[220,148],[362,158],[427,295],[574,307],[659,168],[816,169],[839,281]],
	[[148,227],[301,153],[316,286],[473,337],[526,208],[679,138],[692,280],[849,237]],
	[[135,239],[229,132],[346,213],[286,338],[460,330],[607,221],[746,137],[855,250]],
	[[141,219],[267,298],[302,145],[422,236],[521,330],[627,213],[756,139],[851,258]]
]

const RESIDENTS: Array = [
	["..a.....a..","a..a...a..a",".abbbbbba..","aabbbbbbb.a",".bwbbbbwbb.","aa.bbdbb.aa","..ccccccc..","..bcbbbcb..",".aa.ccc.aa."],
	["a.......a..","aa.....aa..","aba...aba..","aabbbbbaa..",".bbbbbbb..w",".bdbbbdb..w",".wwbdwww.bb","..wwwww.bba","..bbwbbaaa.","..cc.cc...."],
	[".....a.....","....aba....","..aabbbaa..","aabbbbbbbaa","abbwbbbwbba",".acbbcbbca.","...accca...",".....b.....",".....c.....","....c......"],
	["...aabb.....","..abbbaa....",".abbcbbbb.aa",".bcbbbcbbbbb","abbbbcbbbdab","caccaaccbbbb",".wawawawacc.","..cc...cc..."],
	["...aa......","..abbbb....","..bdbbb....","aaawwwbb...","..wwbbbb..a","..wwbbbaaa.","...wwbbaa..","....cca....","....c.c...."],
	["...ab..ba..","...ab..ba..","...aa..aa..","..bbbbbbb..",".bbbbbbbbb.",".bwbbbbbwb.",".bcbbdbbcb.","..bbbbbbb..","..abbbbba..",".aaa...aaa."],
	["....aaa....","..aabbaa...",".abbbbbba..","abbwbbbwba.","abbbbbbbba.","acbcbcbcba.",".cccccccc..","..a.b.a.b..",".a..b..a.b.","....b..a..."],
	["a....a....a","aa...a...aa","abba...abba","abawbdbwaba","cabbwcwbbac",".ccbbabbcc.","..cbcacbc..",".baababaab.",".ba..c..ab.","..a.....a.."],
	["a.a.......a.a","bbb.......bbb",".bb..a.a..bb.","..cbbbbbbbc..","...bwbbbwb...",".cbbbbbbbbbc.","..bbbaaaaab..",".ccaaaaaaacc.","c..cc...cc..c"],
	["....bbb....","...bbbbb...","..bbbbbbb..","..baabaab..","..bwaaawb..","..baadaab..",".bbaaaaabb.","bcaaaaaaacb","bcaaaaaaacb",".caaaaaaac.","..ccccccc..","..ddd.ddd.."]
]

const RIVER_X: Array[float] = [435.0, 468.0, 491.0, 416.0, 430.0, 532.0, 507.0, 559.0, 521.0, 593.0]
const RIVER_BEND: Array[float] = [-48.0, 34.0, 45.0, 44.0, 66.0, -69.0, -25.0, 25.0, -28.0, -92.0]
const RIVER_JEWEL: Array[String] = ["#61e8ed","#f8dac3","#c4adff","#ffea98","#98efff","#ffe7fc","#89fcff","#ffe4b4","#ffbd55","#d8fdff"]
const RIVER_WATER: Array[String] = ["#389bbc","#db8466","#7c56d4","#5ba795","#3989bb","#a65fa1","#449aba","#7859b9","#d6492f","#3e7ec6"]

var island_id: int = 0
var selected_level: int = 0
var hover_stage: int = -1
var hover_strip: int = -1
var hover_arrow: int = 0 # -1 left, +1 right

var _clock: float = 0.0
var _sail_offset: float = 0.0
var _stage_rects: Dictionary = {} # level_idx -> Vector3(cx, cy, radius)
var _strip_rects: Dictionary = {} # isl_idx -> Rect2
var _arrow_rects: Dictionary = {} # -1/+1 -> Rect2
var _font_bold: Font
var _font_reg: Font


func _ready() -> void:
	_font_bold = UITheme.get_font(true)
	_font_reg = UITheme.get_font(false)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_state(isl_id: int, sel_level: int, sail_dir: int = 0) -> void:
	if isl_id != island_id and sail_dir != 0 and not bool(GameData.prefs["reduced"]):
		_sail_offset = float(sail_dir) * 260.0
	island_id = clampi(isl_id, 0, 9)
	selected_level = clampi(sel_level, 0, GameData.levels.size() - 1)
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	if not bool(GameData.prefs["reduced"]):
		_clock += delta
		_sail_offset = lerpf(_sail_offset, 0.0, clampf(delta * 10.5, 0.0, 1.0))
		if absf(_sail_offset) < 0.5:
			_sail_offset = 0.0
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var pos: Vector2 = (event as InputEventMouseMotion).position
		hover_stage = -1
		hover_strip = -1
		hover_arrow = 0
		for lvl_k in _stage_rects.keys():
			var v: Vector3 = _stage_rects[lvl_k]
			if pos.distance_to(Vector2(v.x, v.y)) <= v.z:
				hover_stage = int(lvl_k)
				break
		if hover_stage < 0:
			for isl_k in _strip_rects.keys():
				if (_strip_rects[isl_k] as Rect2).has_point(pos):
					hover_strip = int(isl_k)
					break
		if hover_stage < 0 and hover_strip < 0:
			for ak in _arrow_rects.keys():
				if (_arrow_rects[ak] as Rect2).has_point(pos):
					hover_arrow = int(ak)
					break
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (hover_stage >= 0 or hover_strip >= 0 or hover_arrow != 0) else Control.CURSOR_ARROW
		queue_redraw()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var pos: Vector2 = mb.position
			for lvl_k in _stage_rects.keys():
				var v: Vector3 = _stage_rects[lvl_k]
				if pos.distance_to(Vector2(v.x, v.y)) <= v.z:
					stage_clicked.emit(int(lvl_k))
					return
			for isl_k in _strip_rects.keys():
				if (_strip_rects[isl_k] as Rect2).has_point(pos):
					island_clicked.emit(int(isl_k))
					return
			for ak in _arrow_rects.keys():
				if (_arrow_rects[ak] as Rect2).has_point(pos):
					sail_requested.emit(int(ak))
					return


func _chart_data(id: int) -> Dictionary:
	var route_idx: int = (id - 4) if id >= 8 else (id % 4)
	var flipped: bool = (id >= 4 and id < 8)
	var pts: Array = ROUTES_AT_SEA[route_idx]
	var path: Array[Vector2] = []
	for p in pts:
		var u: float = float(p[0])
		var v: float = float(p[1])
		path.append(Vector2(1000.0 - u if flipped else u, v))
	var edge: PackedVector2Array = PackedVector2Array()
	for i in range(COAST_LINE.size()):
		var cp: Array = COAST_LINE[i]
		var s: float = sin(float(i) * 7.15 + float(id) * 2.43) if id > 0 else 0.0
		var x: float = float(cp[0]) + 13.0 * s
		var y: float = float(cp[1]) + 15.0 * s
		edge.append(Vector2(1000.0 - x if flipped else x, y))
	if flipped:
		edge.reverse()
	return {"edge": edge, "path": path, "flipped": flipped}


func _draw() -> void:
	_stage_rects.clear()
	_strip_rects.clear()
	_arrow_rects.clear()

	var W: float = size.x
	var H: float = size.y
	if W < 100.0 or H < 100.0:
		return

	var isl: Dictionary = GameData.get_island(island_id)
	var grotto: Array = isl.get("grotto", ["#091028", "#154459", "#36d7c0", "#8affd0", "#edbb6f"])
	var c_top: Color = Color(String(isl.get("turf", "#8ed7ae"))).lerp(Color(String(grotto[1])), 0.24)
	var c_shade: Color = Color(String(isl.get("shade", "#459e8b"))).lerp(Color(String(grotto[0])), 0.36)
	var c_cliff: Color = Color(String(isl.get("cliff", "#24516a"))).lerp(Color(String(grotto[0])), 0.30)
	var c_dark: Color = c_cliff.lerp(Color("#090f28"), 0.56)
	var c_hi: Color = Color(String(isl.get("highlight", "#96ffe5")))
	var c_leaf: Color = Color(String(isl.get("foliage", "#216c65")))

	# Layout bounds scaled cleanly for 640x360 pixel SubViewport (upscaled 2x NEAREST -> 1280x720!)
	var k_ui: float = clampf(W / 1280.0, 0.45, 1.25)
	var header_y: float = 98.0 * k_ui
	var strip_y: float = H - 56.0 * k_ui
	var footer_name_y: float = strip_y - 46.0 * k_ui
	var avail_h: float = footer_name_y - header_y - 16.0 * k_ui
	var avail_w: float = W - 130.0 * k_ui
	var unit: float = minf(avail_w / 1000.0, avail_h / 510.0)
	var bob: float = sin(_clock * 1.35) * 3.0 * k_ui if not bool(GameData.prefs["reduced"]) else 0.0
	var ox: float = (W - 1000.0 * unit) * 0.5 + _sail_offset * k_ui
	var oy: float = header_y + (avail_h - 505.0 * unit) * 0.50 + bob

	var map_pt := func(p: Vector2) -> Vector2:
		return Vector2(ox + p.x * unit, oy + p.y * unit)

	var chart: Dictionary = _chart_data(island_id)
	var edge: PackedVector2Array = chart["edge"]
	var path: Array[Vector2] = chart["path"]

	# 1. Flanking mini sea-stack islets around the main island
	for mini_cfg in [[60.0, 125.0, 26.0], [96.0, 366.0, 15.0], [916.0, 352.0, 34.0], [653.0, 54.0, 16.0]]:
		_draw_mini_islet(map_pt.call(Vector2(mini_cfg[0], mini_cfg[1])), float(mini_cfg[2]) * unit, c_top, c_cliff, c_dark, c_leaf)

	# 2. Main Sculpted Floating Island Cliff & Top Deck!
	var screen_edge: PackedVector2Array = PackedVector2Array()
	var cliff_bottom: PackedVector2Array = PackedVector2Array()
	var thick: float = 64.0 * unit
	var center_pt: Vector2 = map_pt.call(Vector2(500.0, 235.0))
	for i in range(edge.size()):
		var sp: Vector2 = map_pt.call(edge[i])
		screen_edge.append(sp)
		var inset_x: float = sp.x + (center_pt.x - sp.x) * 0.04
		var wobble: float = 0.86 + 0.24 * absf(sin(float(i) * 2.1 + float(island_id)))
		cliff_bottom.append(Vector2(inset_x, sp.y + thick * wobble))

	# Drop shadow ellipse on sea below island
	_draw_ellipse(center_pt + Vector2(0.0, 215.0 * unit), 460.0 * unit, 68.0 * unit, Color(0.02, 0.04, 0.12, 0.42))

	# Faceted cliff wall faces (only front-facing edges where next.x < cur.x in CW winding)
	var n_pts: int = screen_edge.size()
	for i in range(n_pts):
		var j: int = (i + 1) % n_pts
		var a: Vector2 = screen_edge[i]
		var b: Vector2 = screen_edge[j]
		if b.x >= a.x:
			continue
		var l_pt: Vector2 = cliff_bottom[i]
		var r_pt: Vector2 = cliff_bottom[j]
		var slope_lit: float = clampf(0.38 + (a.y - b.y) / maxf(1.0, a.x - b.x) * 0.25, 0.08, 0.78)
		var face_col: Color = c_dark.lerp(c_cliff, slope_lit)
		draw_colored_polygon(PackedVector2Array([a, b, r_pt, l_pt]), face_col)
		# Upper turf lip strip
		var lip_a: Vector2 = a + Vector2(0, thick * 0.18)
		var lip_b: Vector2 = b + Vector2(0, thick * 0.18)
		draw_colored_polygon(PackedVector2Array([a, b, lip_b, lip_a]), c_shade.lerp(c_dark, 0.25))

	# Island top surface + crisp rim highlight
	draw_colored_polygon(screen_edge, c_top)
	var rim_loop: PackedVector2Array = screen_edge.duplicate()
	rim_loop.append(screen_edge[0])
	draw_polyline(rim_loop, c_hi.lerp(Color.WHITE, 0.35), maxf(2.0, 3.0 * unit), true)

	# 3. Winding River & Cascading Waterfall spilling over front cliff!
	var r_x: float = RIVER_X[island_id]
	var r_b: float = RIVER_BEND[island_id]
	var r_water: Color = Color(RIVER_WATER[island_id])
	var r_jewel: Color = Color(RIVER_JEWEL[island_id])
	var river_pts: PackedVector2Array = PackedVector2Array()
	for k in range(25):
		var u: float = float(k) / 24.0
		var rx: float = r_x + r_b * (1.0 - u) + sin(u * TAU) * (36.0 if island_id % 2 == 1 else -34.0)
		var ry: float = lerpf(85.0, 378.0, u)
		river_pts.append(map_pt.call(Vector2(rx, ry)))
	draw_polyline(river_pts, c_hi * Color(1, 1, 1, 0.45), 34.0 * unit, true)
	draw_polyline(river_pts, r_water, 26.0 * unit, true)
	draw_polyline(river_pts, r_jewel * Color(1, 1, 1, 0.78), 16.0 * unit, true)
	# Waterfall cascade off the front edge
	var wf_top: Vector2 = map_pt.call(Vector2(r_x, 378.0))
	var wf_poly: PackedVector2Array = PackedVector2Array([
		wf_top + Vector2(-13.0 * unit, 0.0),
		wf_top + Vector2(13.0 * unit, 0.0),
		wf_top + Vector2(16.0 * unit, 92.0 * unit),
		wf_top + Vector2(-16.0 * unit, 92.0 * unit)
	])
	draw_colored_polygon(wf_poly, Color(r_jewel.r, r_jewel.g, r_jewel.b, 0.52))
	draw_line(wf_top + Vector2(-13.0 * unit, 0.0), wf_top + Vector2(13.0 * unit, 0.0), Color("#f4ffff"), 3.0 * unit)

	# 4. Decorative Stylized Trees & Rocks around the perimeter (clear of the trail & monument)
	var watch_pt: Vector2 = map_pt.call(Vector2(499.0, 128.0))
	for tr in [[126,198,0.88],[222,111,0.75],[320,121,0.72],[420,134,0.76],[562,122,0.58],[697,104,0.80],[810,130,0.86],[907,218,0.74],[192,300,0.68],[668,320,0.82]]:
		var tp: Vector2 = map_pt.call(Vector2(float(tr[0]), float(tr[1])))
		var clear_ok: bool = tp.distance_to(watch_pt) > 74.0 * unit
		if clear_ok:
			for pp in path:
				if tp.distance_to(map_pt.call(pp)) < 56.0 * unit:
					clear_ok = false
					break
		if clear_ok:
			_draw_stylized_tree(tp, float(tr[2]) * unit, island_id, c_top, c_leaf, c_dark)

	# 5. Iconic Island Monument at northern peak!
	_draw_monument(island_id, watch_pt, unit * 0.88, false)

	# 6. Winding Curved Dotted Adventure Trail connecting Stages 01..08!
	var base: int = island_id * 8
	for j in range(7):
		var a: Vector2 = map_pt.call(path[j])
		var b: Vector2 = map_pt.call(path[j + 1])
		var diff: Vector2 = b - a
		var bend_s: float = -0.11 if j % 2 == 1 else 0.11
		var cleared_seg: bool = GameData.is_cleared(base + j)
		var seg_pts: PackedVector2Array = PackedVector2Array()
		for k in range(17):
			var f: float = float(k) / 16.0
			var curve_p: Vector2 = a + diff * f + Vector2(diff.y, -diff.x) * bend_s * sin(PI * f)
			seg_pts.append(curve_p)
		draw_polyline(seg_pts, Color(0.06, 0.16, 0.25, 0.34), 15.0 * unit, true)
		draw_polyline(seg_pts, Color("#57cbb9b5") if cleared_seg else Color("#fff5c86e"), 9.5 * unit, true)
		var dot_count: int = maxi(3, int(round(diff.length() / (20.0 * unit))))
		for k in range(1, dot_count):
			var f2: float = float(k) / float(dot_count)
			var dp: Vector2 = a + diff * f2 + Vector2(diff.y, -diff.x) * bend_s * sin(PI * f2)
			draw_circle(dp, (4.4 if cleared_seg else 3.2) * unit, Color("#b8fff3") if cleared_seg else Color("#fffcdb"))

	# 7. Returning Island Resident Guardian Critter in clearing!
	var res_pos: Vector2 = map_pt.call(Vector2(716.0, 288.0) if island_id == 9 else (Vector2(705.0, 291.0) if island_id == 8 else Vector2(248.0, 276.0)))
	var life_n: int = GameData.island_cleared_count(island_id)
	_draw_ellipse(res_pos + Vector2(0, 17.0 * unit), 22.0 * unit, 7.0 * unit, Color(0.07, 0.10, 0.24, 0.44))
	_draw_resident(island_id, res_pos, 3.6 * unit, life_n > 0, life_n >= 8)

	# 8. 8 Numbered Tactile Stepping-Stone Stage Medallions + Bouncing SpringBud Mascot!
	var node_r: float = clampf(32.0 * unit, 13.0, 36.0)
	for j in range(8):
		var lvl_i: int = base + j
		var pos: Vector2 = map_pt.call(path[j])
		var is_sel: bool = (lvl_i == selected_level)
		var is_hov: bool = (lvl_i == hover_stage)
		var is_clr: bool = GameData.is_cleared(lvl_i)
		var stars: int = GameData.stars_at(lvl_i)
		_stage_rects[lvl_i] = Vector3(pos.x, pos.y, node_r * 1.30)

		var sc: float = 1.12 if is_sel else (1.05 if is_hov else 1.0)
		var r: float = node_r * sc
		if is_sel:
			draw_circle(pos, r * 1.55, Color(1.0, 0.93, 0.56, 0.24))
			_draw_rounded_box(pos, r * 2.25, r * 2.25, Color.TRANSPARENT, Color("#fffbcc"), maxf(1.0, 2.0 * k_ui))
		_draw_rounded_box(pos + Vector2(0, 4.0 * sc * k_ui), r * 1.92, r * 1.92, Color("#182545"), Color.TRANSPARENT, 0.0)
		var fill_c: Color = Color("#ffdc79") if is_sel else (Color("#5ee3c9") if is_clr else Color("#2f3c66"))
		var rim_c: Color = Color("#fffad0") if is_sel else (Color("#98fff2") if is_clr else Color("#d8e6ff"))
		_draw_rounded_box(pos, r * 1.92, r * 1.92, fill_c, rim_c, maxf(1.0, 2.0 * k_ui))

		# Stage Number ("01".."80") — crisp 12px native Ark Pixel!
		var num_str: String = "%02d" % (lvl_i + 1)
		var txt_col: Color = Color("#182a47") if (is_sel or is_clr) else Color("#ffffff")
		var fsize: int = 12
		var tw: float = _font_bold.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		draw_string(_font_bold, (pos + Vector2(-tw * 0.5, fsize * 0.36)).round(), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, txt_col)

		if stars > 0:
			var pill_pos: Vector2 = pos + Vector2(0, r * 1.02)
			_draw_rounded_box(pill_pos, r * 1.86, r * 0.66, Color("#1a2744"), Color(1.0, 0.88, 0.50, 0.55), 1.0)
			for s_i in range(3):
				var sx: float = pill_pos.x + float(s_i - 1) * r * 0.52
				_draw_star(Vector2(sx, pill_pos.y), r * 0.25, Color("#ffda73") if s_i < stars else Color("#4b5875"))

		if is_sel:
			var pawn_bob: float = sin(_clock * 3.0) * 2.2 * k_ui if not bool(GameData.prefs["reduced"]) else 0.0
			_draw_springbud_pawn(pos + Vector2(0, -r * 1.48 + pawn_bob), clampf(r * 0.052, 0.62, 1.35))

	# 9. Left & Right Sailing Arrows flanking the Island (with live Q/E or LB/RB glyph!)
	for sgn in [-1, 1]:
		var ax: float = 34.0 * k_ui if sgn < 0 else W - 34.0 * k_ui
		var ay: float = (header_y + footer_name_y) * 0.5
		var ar: Rect2 = Rect2(ax - 24.0 * k_ui, ay - 34.0 * k_ui, 48.0 * k_ui, 68.0 * k_ui)
		_arrow_rects[sgn] = ar
		var hot: bool = (hover_arrow == sgn)
		if hot:
			draw_circle(Vector2(ax, ay - 6.0 * k_ui), 18.0 * k_ui, Color(0.55, 0.96, 0.88, 0.22))
		var arr_col: Color = Color("#89f5db") if hot else Color("#d8e8fa")
		var tip: Vector2 = Vector2(ax + float(sgn) * 7.0 * k_ui, ay - 6.0 * k_ui)
		draw_polyline(PackedVector2Array([
			tip + Vector2(-float(sgn) * 10.0 * k_ui, -10.0 * k_ui),
			tip,
			tip + Vector2(-float(sgn) * 10.0 * k_ui, 10.0 * k_ui)
		]), arr_col, maxf(1.5, 2.5 * k_ui), false)
		var g_txt: String = InputGlyphs.glyph("turn_l") if sgn < 0 else InputGlyphs.glyph("turn_r")
		var gw: float = _font_bold.get_string_size(g_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		_draw_rounded_box(Vector2(ax, ay + 20.0 * k_ui), maxf(24.0, gw + 8.0), 16.0, Color(0.10, 0.14, 0.28, 0.88), arr_col * Color(1, 1, 1, 0.60), 1.0)
		draw_string(_font_bold, Vector2(ax - gw * 0.5, ay + 20.0 * k_ui + 4.0).round(), g_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, arr_col)

	# 10. Selected Stage Title + Best Moves Banner above the 10-Island Strip
	var sel_best: int = GameData.best_steps(selected_level)
	var sel_par: Vector2i = GameData.par_thresholds(selected_level)
	var sel_info: String = "%02d  %s" % [selected_level + 1, GameData.level_name(selected_level)]
	if sel_best > 0:
		sel_info += GameData.loc("  ·  最佳 %d 步 (三星≤%d)" % [sel_best, sel_par.x], "  ·  Best %d (3★≤%d)" % [sel_best, sel_par.x])
	else:
		sel_info += GameData.loc("  ·  三星标准 ≤ %d 步" % sel_par.x, "  ·  3★ Par ≤ %d" % sel_par.x)
	var iw: float = _font_bold.get_string_size(sel_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(_font_bold, Vector2((W - iw) * 0.5, footer_name_y).round(), sel_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f2f8ff"))

	# 11. Bottom 10-Island Miniature Archipelago Navigation Strip!
	var step_x: float = minf((W - 80.0 * k_ui) / 10.0, 96.0 * k_ui)
	var start_x: float = (W - 9.0 * step_x) * 0.5
	for k in range(9):
		for d_i in range(1, 4):
			var f: float = float(d_i) / 4.0
			var dx_p: float = start_x + (float(k) + f) * step_x
			var dy_p: float = strip_y + 1.0 - 2.5 * sin(PI * f)
			draw_circle(Vector2(dx_p, dy_p), maxf(1.0, 1.4 * k_ui), Color(0.84, 0.92, 1.0, 0.42))

	for k in range(10):
		var ix: float = start_x + float(k) * step_x
		var is_cur: bool = (k == island_id)
		var is_hov: bool = (k == hover_strip)
		var iy: float = strip_y + (-3.0 if is_cur else 0.0)
		_strip_rects[k] = Rect2(ix - step_x * 0.48, strip_y - 26.0 * k_ui, step_x * 0.96, 52.0 * k_ui)

		var k_isl: Dictionary = GameData.get_island(k)
		var k_turf: Color = Color(String(k_isl.get("turf", "#8ed7ae")))
		var k_cliff: Color = Color(String(k_isl.get("cliff", "#24516a")))
		var k_hi: Color = Color(String(k_isl.get("highlight", "#96ffe5")))
		var alpha_k: float = 1.0 if (is_cur or is_hov) else 0.74
		var sk: float = k_ui

		if is_cur or is_hov:
			draw_circle(Vector2(ix, iy), 26.0 * sk, Color(k_hi.r, k_hi.g, k_hi.b, 0.22))

		var base_p: PackedVector2Array = PackedVector2Array([
			Vector2(ix - 24 * sk, iy + 3 * sk), Vector2(ix + 23 * sk, iy + 3 * sk), Vector2(ix + 15 * sk, iy + 14 * sk), Vector2(ix - 1 * sk, iy + 18 * sk), Vector2(ix - 17 * sk, iy + 13 * sk)
		])
		var deck_p: PackedVector2Array = PackedVector2Array([
			Vector2(ix - 24 * sk, iy + 3 * sk), Vector2(ix - 10 * sk, iy - 4 * sk), Vector2(ix + 15 * sk, iy - 4 * sk), Vector2(ix + 24 * sk, iy + 3 * sk), Vector2(ix, iy + 9 * sk)
		])
		draw_colored_polygon(base_p, k_cliff * Color(1, 1, 1, alpha_k))
		draw_colored_polygon(deck_p, k_turf * Color(1, 1, 1, alpha_k))
		_draw_monument(k, Vector2(ix, iy + 1.0 * sk), 0.23 * sk, true)

		if is_cur:
			_draw_rounded_box(Vector2(ix, iy + 1.0 * sk), 62.0 * sk, 50.0 * sk, Color.TRANSPARENT, Color(0.96, 1.0, 0.98, 0.65), 1.5)
			draw_rect(Rect2(ix - 12.0 * sk, iy + 29.0 * sk, 24.0 * sk, 2.5), k_hi, true)


# ==============================================================================
# HELPER VECTOR ART PRIMITIVES (Faithful to demo.html's Storybook Craft!)
# ==============================================================================
func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(20):
		var a: float = float(i) * TAU / 20.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _draw_rounded_box(center: Vector2, w: float, h: float, bg: Color, border: Color, bw: float) -> void:
	var r: float = minf(10.0, minf(w, h) * 0.25)
	var x0: float = center.x - w * 0.5
	var y0: float = center.y - h * 0.5
	var x1: float = center.x + w * 0.5
	var y1: float = center.y + h * 0.5
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(x0 + r, y0), Vector2(x1 - r, y0), Vector2(x1, y0 + r),
		Vector2(x1, y1 - r), Vector2(x1 - r, y1), Vector2(x0 + r, y1),
		Vector2(x0, y1 - r), Vector2(x0, y0 + r)
	])
	if bg.a > 0.001:
		draw_colored_polygon(pts, bg)
	if bw > 0.0 and border.a > 0.001:
		var loop: PackedVector2Array = pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, border, bw, true)


func _draw_star(center: Vector2, rad: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(10):
		var a: float = float(i) * TAU / 10.0 - PI * 0.5
		var rr: float = rad if i % 2 == 0 else rad * 0.48
		pts.append(center + Vector2(cos(a) * rr, sin(a) * rr))
	draw_colored_polygon(pts, col)


func _draw_mini_islet(pos: Vector2, r: float, top_c: Color, cliff_c: Color, dark_c: Color, leaf_c: Color) -> void:
	var deck: PackedVector2Array = PackedVector2Array([
		pos + Vector2(r, 0), pos + Vector2(r * 0.47, r * 0.52), pos + Vector2(-r * 0.48, r * 0.50),
		pos + Vector2(-r, 0), pos + Vector2(-r * 0.47, -r * 0.46), pos + Vector2(r * 0.49, -r * 0.46)
	])
	var base: PackedVector2Array = PackedVector2Array([
		pos + Vector2(-r, 0), pos + Vector2(-r * 0.48, r * 0.50), pos + Vector2(r * 0.47, r * 0.52),
		pos + Vector2(r, 0), pos + Vector2(r * 0.65, r * 1.15), pos + Vector2(-r * 0.65, r * 1.12)
	])
	draw_colored_polygon(base, cliff_c.lerp(dark_c, 0.35))
	draw_colored_polygon(deck, top_c)
	if r > 18.0:
		draw_colored_polygon(PackedVector2Array([pos + Vector2(-r * 0.35, -r * 0.1), pos + Vector2(0, -r * 0.95), pos + Vector2(r * 0.35, -r * 0.1)]), leaf_c)


func _draw_stylized_tree(pos: Vector2, s: float, id: int, top_c: Color, leaf_c: Color, dark_c: Color) -> void:
	_draw_ellipse(pos + Vector2(4 * s, 0), 18 * s, 7 * s, Color(0.07, 0.14, 0.25, 0.28))
	draw_line(pos, pos + Vector2(0, -28 * s), Color("#443855"), maxf(2.0, 6.0 * s))
	if id == 8:
		# Volcanic basalt columns
		draw_rect(Rect2(pos.x - 10 * s, pos.y - 36 * s, 20 * s, 36 * s), Color("#6e3545"), true)
		draw_rect(Rect2(pos.x - 10 * s, pos.y - 40 * s, 20 * s, 6 * s), Color("#ffbe6b"), true)
	elif id == 3 or id == 5:
		var c1: Color = Color("#ffc146") if id == 3 else Color("#ffb5d6")
		var c2: Color = Color("#ffde75") if id == 3 else Color("#ffdcf0")
		draw_circle(pos + Vector2(-10 * s, -32 * s), 16 * s, c1)
		draw_circle(pos + Vector2(12 * s, -30 * s), 14 * s, c1)
		draw_circle(pos + Vector2(1 * s, -44 * s), 17 * s, c2)
	else:
		for tier in range(3):
			var ty: float = -12.0 * s - float(tier) * 15.0 * s
			var rr: float = (21.0 - float(tier) * 4.0) * s
			var tip_y: float = ty - 30.0 * s
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-rr, ty), pos + Vector2(0, tip_y), pos + Vector2(0, ty + 6 * s)]), leaf_c.lerp(top_c, float(tier) * 0.2))
			draw_colored_polygon(PackedVector2Array([pos + Vector2(rr, ty), pos + Vector2(0, tip_y), pos + Vector2(0, ty + 6 * s)]), leaf_c.lerp(dark_c, 0.35))
			if id == 4 or id == 6 or id == 9:
				draw_colored_polygon(PackedVector2Array([pos + Vector2(-rr * 0.65, ty - 8 * s), pos + Vector2(0, tip_y), pos + Vector2(rr * 0.65, ty - 8 * s)]), Color("#e2f9ff"))


func _draw_prism(origin: Vector2, s: float, x: float, y: float, w: float, h: float, d: float, col_l: Color, col_r: Color, cap: Color) -> void:
	var P := func(px: float, py: float) -> Vector2: return origin + Vector2(px, py) * s
	draw_colored_polygon(PackedVector2Array([P.call(x - w, y - h), P.call(x, y - h + d), P.call(x, y + d), P.call(x - w, y)]), col_l)
	draw_colored_polygon(PackedVector2Array([P.call(x + w, y - h), P.call(x, y - h + d), P.call(x, y + d), P.call(x + w, y)]), col_r)
	draw_colored_polygon(PackedVector2Array([P.call(x - w, y - h), P.call(x, y - h - d), P.call(x + w, y - h), P.call(x, y - h + d)]), cap)


func _draw_monument(id: int, origin: Vector2, s: float, small: bool) -> void:
	var P := func(px: float, py: float) -> Vector2: return origin + Vector2(px, py) * s
	var gold: Color = Color("#ffce68")
	var cream: Color = Color("#fff2ca")
	var ink_c: Color = Color("#323361")
	_draw_ellipse(P.call(6, 4), 52 * s, 14 * s, Color(0.07, 0.14, 0.31, 0.28))

	match id:
		0: # 晴潮岛 Lighthouse
			_draw_prism(origin, s, 0, -2, 34, 9, 13, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			for j in range(4):
				var y: float = -9.0 - float(j) * 18.0
				var red_band: bool = (j % 2 == 1)
				_draw_prism(origin, s, 0, y, 22.0 - float(j) * 1.6, 20.0, 8.0, Color("#ff8661") if red_band else Color("#fff3d7"), Color("#cd4f54") if red_band else Color("#a0b8ca"), Color("#ffda98"))
			_draw_prism(origin, s, 0, -82, 18, 22, 7, Color("#fff9b4"), Color("#ffd166"), cream)
			draw_colored_polygon(PackedVector2Array([P.call(-26, -104), P.call(0, -130), P.call(0, -96)]), Color("#ff8c5b"))
			draw_colored_polygon(PackedVector2Array([P.call(0, -130), P.call(26, -104), P.call(0, -96)]), Color("#c1464f"))
			if not small:
				draw_circle(P.call(-4, -94), 38 * s, Color(1.0, 0.92, 0.52, 0.28))
		1: # 暮照岭 Stepped Obelisks + Jewel
			for cfg in [[-26.0, 0.0, 16.0, 34.0], [0.0, -6.0, 21.0, 48.0], [26.0, 0.0, 16.0, 64.0]]:
				_draw_prism(origin, s, cfg[0], cfg[1], cfg[2], cfg[3], cfg[2] * 0.38, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			var bob: float = sin(_clock * 1.7) * 3.0 if not small else 0.0
			draw_colored_polygon(PackedVector2Array([P.call(26, -118 + bob), P.call(42, -96 + bob), P.call(26, -74 + bob), P.call(10, -96 + bob)]), Color("#6df0da"))
		2: # 星洄湾 Portal Arch
			_draw_prism(origin, s, 0, -1, 48, 8, 16, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			draw_circle(P.call(0, -56), 40 * s, Color("#553d9b"))
			draw_arc(P.call(0, -56), 40 * s, 0.0, TAU, 24, Color("#c6b5ff"), maxf(2.0, 6.0 * s))
			draw_circle(P.call(0, -56), 14 * s, Color("#fffbef"))
		3: # 金叶庭 Gilded Pagoda
			_draw_prism(origin, s, 0, 0, 48, 8, 16, Color("#ffda7d"), Color("#ce813d"), Color("#fff1aa"))
			for x_p in [-24.0, 0.0, 24.0]:
				_draw_prism(origin, s, x_p, -12, 6, 40, 3, Color("#b7503c"), Color("#833849"), gold)
			for j in range(2):
				var w_r: float = 56.0 - float(j) * 18.0
				var y_r: float = -52.0 - float(j) * 28.0
				draw_colored_polygon(PackedVector2Array([P.call(-w_r, y_r - 10), P.call(0, y_r - 32), P.call(w_r, y_r - 10), P.call(0, y_r + 8)]), Color("#397773"))
				draw_polyline(PackedVector2Array([P.call(-w_r, y_r - 10), P.call(0, y_r + 8), P.call(w_r, y_r - 10)]), gold, maxf(1.5, 3.5 * s))
		4: # 流云港 Windmill
			_draw_prism(origin, s, 0, -2, 34, 9, 13, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			for j in range(4):
				_draw_prism(origin, s, 0, -9 - j * 18, 22 - j * 1.5, 20, 8, Color("#fff3d7"), Color("#a0b8ca"), Color("#ffda98"))
			draw_colored_polygon(PackedVector2Array([P.call(-28, -76), P.call(0, -108), P.call(28, -76)]), Color("#25517a"))
			var hub: Vector2 = P.call(-4, -76)
			var rot: float = (_clock * 0.55 if not small else 0.52)
			for b_i in range(4):
				var a: float = rot + float(b_i) * PI * 0.5
				var dir_v: Vector2 = Vector2(cos(a), sin(a))
				var perp: Vector2 = Vector2(-dir_v.y, dir_v.x)
				draw_line(hub, hub + dir_v * 52.0 * s, ink_c, maxf(1.8, 3.5 * s))
				draw_colored_polygon(PackedVector2Array([
					hub + dir_v * 18.0 * s, hub + dir_v * 50.0 * s,
					hub + dir_v * 50.0 * s + perp * 14.0 * s, hub + dir_v * 18.0 * s + perp * 14.0 * s
				]), Color("#fff8d9"))
			draw_circle(hub, 6.0 * s, gold)
		5: # 镜花洲 Mirror Lozenge
			_draw_prism(origin, s, 0, -1, 48, 8, 16, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			draw_colored_polygon(PackedVector2Array([P.call(0, -108), P.call(40, -64), P.call(-40, -64)]), Color("#bc84fc"))
			draw_colored_polygon(PackedVector2Array([P.call(-40, -64), P.call(40, -64), P.call(0, -20)]), Color("#5cffe6"))
			draw_polyline(PackedVector2Array([P.call(0, -108), P.call(40, -64), P.call(0, -20), P.call(-40, -64), P.call(0, -108)]), cream, maxf(1.5, 3.5 * s))
		6: # 极光礁 Aurora Crystal Spires
			for cfg in [[-30.0, -22.0, 0.9], [6.0, -52.0, 1.45], [34.0, -16.0, 0.72]]:
				var cx: float = cfg[0]
				var cy: float = cfg[1]
				var ks: float = cfg[2]
				draw_colored_polygon(PackedVector2Array([P.call(cx, cy - 38 * ks), P.call(cx + 18 * ks, cy), P.call(cx, cy + 26 * ks), P.call(cx - 18 * ks, cy)]), Color("#85ffdc"))
		7: # 星落海 Star Orrery
			_draw_prism(origin, s, 0, 0, 46, 10, 14, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			var oc: Vector2 = P.call(0, -72)
			draw_arc(oc, 44 * s, 0.0, TAU, 24, gold, maxf(1.5, 2.5 * s))
			draw_colored_polygon(PackedVector2Array([oc + Vector2(0, -28 * s), oc + Vector2(18 * s, 0), oc + Vector2(0, 28 * s), oc + Vector2(-18 * s, 0)]), Color("#74ffeb"))
		8: # 烬石岛 Ember Volcano
			draw_colored_polygon(PackedVector2Array([P.call(-52, -12), P.call(-22, -82), P.call(24, -80), P.call(52, -12), P.call(0, 4)]), Color("#412b49"))
			draw_colored_polygon(PackedVector2Array([P.call(-22, -82), P.call(0, -90), P.call(24, -80), P.call(2, -72)]), Color("#ff8a38"))
			draw_polyline(PackedVector2Array([P.call(-4, -76), P.call(-10, -52), P.call(0, -40), P.call(-4, -12)]), Color("#ffbb54"), maxf(2.0, 5.0 * s))
		9: # 霜镜岛 Faceted Ice Vault
			_draw_prism(origin, s, 0, -4, 48, 9, 14, Color("#52acd9"), Color("#34529b"), Color("#edfeff"))
			draw_colored_polygon(PackedVector2Array([P.call(-42, -8), P.call(-38, -74), P.call(0, -104), P.call(40, -74), P.call(44, -8), P.call(22, -4), P.call(20, -58), P.call(0, -74), P.call(-18, -58), P.call(-20, -4)]), Color("#73c5f0"))
			draw_circle(P.call(0, -42), 20 * s, Color(0.50, 0.98, 1.0, 0.45))
			_draw_star(P.call(0, -42), 16 * s, Color("#ffffff"))


func _draw_resident(id: int, pos: Vector2, px: float, awake: bool, full: bool) -> void:
	var rows: Array = RESIDENTS[clampi(id, 0, 9)]
	var w_col: Color = Color(String(GameData.get_island(id).get("wildlife_color", "#74f4cb")))
	var bob: float = sin(_clock * 2.6 + float(id)) * 2.0 if (awake and not bool(GameData.prefs["reduced"])) else 0.0
	var center: Vector2 = pos + Vector2(0, bob)
	if awake:
		draw_circle(center, 14.0 * px * 0.32, Color(w_col.r, w_col.g, w_col.b, 0.28))

	var palette: Dictionary = {
		"a": Color("#fff1bc"),
		"b": w_col,
		"c": w_col.lerp(Color("#10103b"), 0.54),
		"d": Color("#3d2147"),
		"w": w_col if not awake else Color("#14203b")
	}
	if id == 9:
		palette["a"] = Color("#e7faff")
		palette["c"] = Color("#242e66")
		palette["d"] = Color("#ffad51")
		palette["w"] = Color("#e7faff") if not awake else Color("#111f43")

	var rh: int = rows.size()
	var rw: int = String(rows[0]).length()
	var ox: float = center.x - float(rw) * px * 0.5
	var oy: float = center.y - float(rh) * px * 0.5
	for r in range(rh):
		var line: String = String(rows[r])
		for c_i in range(rw):
			var ch: String = line.substr(c_i, 1)
			if ch == ".":
				continue
			draw_rect(Rect2(ox + float(c_i) * px, oy + float(r) * px + px * 0.5, px, px), Color("#182038"), true)
	for r in range(rh):
		var line: String = String(rows[r])
		for c_i in range(rw):
			var ch: String = line.substr(c_i, 1)
			if palette.has(ch):
				draw_rect(Rect2(ox + float(c_i) * px, oy + float(r) * px, px, px), palette[ch], true)
	if full:
		for k in range(3):
			_draw_star(center + Vector2(float(k - 1) * 9.0 * px * 0.65, -float(rh) * px * 0.65), 4.5, Color("#ffdf7e"))


func _draw_springbud_pawn(pos: Vector2, s: float) -> void:
	# Cute pearl-shelled water-sprout spirit icon (directly echoing demo.html's drawPawn!)
	_draw_ellipse(pos + Vector2(0, 14 * s), 13 * s, 5 * s, Color(0.05, 0.09, 0.22, 0.42))
	# Cyan feet
	draw_circle(pos + Vector2(-6 * s, 11 * s), 4.5 * s, Color("#49e2cf"))
	draw_circle(pos + Vector2(6 * s, 11 * s), 4.5 * s, Color("#49e2cf"))
	# Pearl shell body with ink outline
	draw_circle(pos, 14.5 * s, Color("#142941"))
	draw_circle(pos, 12.6 * s, Color("#f4f8ff"))
	# Cute eyes & rosy blush
	draw_circle(pos + Vector2(-4.5 * s, -0.5 * s), 2.3 * s, Color("#13203d"))
	draw_circle(pos + Vector2(4.5 * s, -0.5 * s), 2.3 * s, Color("#13203d"))
	draw_circle(pos + Vector2(-3.8 * s, -1.4 * s), 0.9 * s, Color("#ffffff"))
	draw_circle(pos + Vector2(5.2 * s, -1.4 * s), 0.9 * s, Color("#ffffff"))
	draw_circle(pos + Vector2(-8.2 * s, 2.5 * s), 2.0 * s, Color("#ff9fb2"))
	draw_circle(pos + Vector2(8.2 * s, 2.5 * s), 2.0 * s, Color("#ff9fb2"))
	# Twin emerald sprout leaves on head
	draw_line(pos + Vector2(0, -12 * s), pos + Vector2(0, -18 * s), Color("#2d9468"), 2.4 * s)
	_draw_ellipse(pos + Vector2(-6.5 * s, -19.5 * s), 6.5 * s, 3.2 * s, Color("#54ec9a"))
	_draw_ellipse(pos + Vector2(6.0 * s, -18.5 * s), 5.8 * s, 3.0 * s, Color("#28b97c"))
