class_name StageMapPreview
extends Control

## Draws a crisp, color-coded miniature puzzle layout preview directly inside each Atlas Stage Card!

var level_idx: int = 0
var accent_color: Color = Color("#89f5db")


func _draw() -> void:
	var lv: Dictionary = GameData.get_level(level_idx)
	if lv.is_empty():
		return
	var rows: Array = lv["map"]
	var h: int = rows.size()
	var w: int = String(rows[0]).length()
	var relief: Array = lv.get("relief", [])
	var ice_ids: Array = lv.get("ice", [])
	var rings_ids: Array = lv.get("rings", [])

	var pad: float = 8.0
	var avail_w: float = maxf(10.0, size.x - pad * 2.0)
	var avail_h: float = maxf(10.0, size.y - pad * 2.0)
	var cell: float = minf(avail_w / float(w), avail_h / float(h))
	var ox: float = (size.x - cell * float(w)) * 0.5
	var oy: float = (size.y - cell * float(h)) * 0.5
	var gap: float = maxf(1.2, cell * 0.08)

	for r in range(h):
		var row_s: String = String(rows[r])
		var rel_s: String = String(relief[r]) if r < relief.size() else ""
		for c in range(w):
			var ch: String = row_s.substr(c, 1)
			if ch == "#":
				continue
			var idx: int = r * w + c
			var z: int = int(rel_s.substr(c, 1)) if c < rel_s.length() else 0
			var rect: Rect2 = Rect2(ox + float(c) * cell + gap * 0.5, oy + float(r) * cell + gap * 0.5, cell - gap, cell - gap)

			var is_ice: bool = (ch == "I") or ice_ids.has(idx)
			var floor_c: Color = Color("#63a8e8") if is_ice else (Color("#374670") if z == 0 else (Color("#647ca6") if z == 1 else Color("#9ab4d9")))
			if ch == "~" or ch == "&":
				floor_c = Color("#34a8a0")
			draw_rect(rect, floor_c, true)

			var center: Vector2 = rect.position + rect.size * 0.5
			var rad: float = rect.size.x * 0.34
			if ch == "O" or rings_ids.has(idx):
				draw_arc(center, rad * 1.05, 0.0, TAU, 16, Color("#a58cff"), maxf(2.0, cell * 0.14))
			if ch == "M":
				draw_circle(center, rad * 0.72, Color("#d0b5ff"))
			if ch == "1":
				draw_rect(rect.grow(-cell * 0.14), Color("#e64b3c"), true)
				draw_rect(rect.grow(-cell * 0.28), Color("#ffcf75"), true)
			elif ch == "B":
				draw_rect(rect.grow(-cell * 0.14), Color("#26e0d4"), true)
				draw_circle(center, rad * 0.45, Color("#e8ffff"))
			elif ch == "G":
				draw_rect(rect.grow(-cell * 0.10), Color("#e3a33d"), false, maxf(2.0, cell * 0.16))
			elif ch == "X":
				draw_rect(rect.grow(-cell * 0.14), Color("#594360"), true)
				draw_line(rect.position + Vector2(3, 3), rect.end - Vector2(3, 3), Color("#ff9f43"), 1.6)
			elif ch == "!":
				draw_circle(center, rad * 0.95, Color("#241e36"))
				draw_circle(center + Vector2(rad * 0.3, -rad * 0.3), rad * 0.35, Color("#ffbe45"))
			elif ch == "@" or ch == "&":
				draw_circle(center, rad * 0.85, Color("#f2f8ff"))
				draw_circle(center + Vector2(0, -rad * 0.65), rad * 0.36, Color("#49e695"))
