extends Node2D
## Live 1440x810 parchment itinerary texture projected onto the unfolding 3D desk map.
const Itinerary = preload("res://itinerary.gd")
var desk: Node2D
var peek := false
var last := ""
var map_zones: Dictionary = {}
var map_caps: Dictionary = {}

func invalidate(is_peek: bool) -> void:
	peek = is_peek
	var d := desk
	var g = d.game
	if not g.has_routes(): return
	var pulse_step := floori(d.clock * 8.0) % 16 if (not d.calm and not peek) else 0
	var state := str([d.locale, peek, g.day, g.act, g.capital, g.target, g.phase,
		g.route_log, g.route_cursor, g.districts, g.last.get("pnl", 0),
		d.hover, d.holding_key, d.press_key, d.controls.pad, d.calm, pulse_step])
	if last == state: return
	last = state
	get_viewport().render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _draw() -> void:
	map_zones.clear()
	map_caps.clear()
	if not desk or not desk.game.has_routes(): return
	Itinerary.paint_to(desk, self, peek, map_zones, map_caps)
