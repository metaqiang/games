extends SceneTree

const SPANS: Array[int] = [110, 104, 118, 132, 112, 144]

func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var story: Control = load("res://scripts/ui/film_ink.gd").new()
	root.add_child(story)
	await process_frame
	story.size = Vector2(1280, 720)
	var data: Node = root.get_node("GameData")
	# This tool exports the five-page Demo edit, even in an editor copy.
	data._public_demo = true
	data.prefs.lang = "zh"
	data.prefs.reduced = false
	var sink: FileAccess = FileAccess.open("res://frames.jsonl", FileAccess.WRITE)
	var index: int = 0
	for page: int in SPANS.size():
		if page == 0 or page == 5:
			story.begin(page == 5)
		else:
			story.next_page()
		assert(story.page == page)
		for _tick: int in SPANS[page]:
			story.advance(1.0 / 24.0)
			story.film_rects.clear()
			story.film_words.clear()
			story.film_matrix = Transform2D.IDENTITY
			story.film_controls = false
			story._draw()
			for label: Label in [story._outgoing, story._narration]:
				if label.visible and label.modulate.a > 0.0:
					var centre: Vector2 = label.get_rect().get_center()
					var px: int = label.get_theme_font_size("font_size")
					var baseline: float = roundf(centre.y + px / 3.0)
					for shadow: bool in [true,false]:
						var col: Color = label.get_theme_color("font_shadow_color" if shadow else "font_color")
						col.a *= label.modulate.a
						var offset: float = label.get_theme_constant("shadow_offset_y") if shadow else 0.0
						story.film_words.append([centre.x, baseline + offset, label.text, px, col.to_html()])
			var edge: int = mini(index, 575 - index) if page < 5 else mini(index - 576, 719 - index)
			sink.store_line(JSON.stringify({"frame":index,"page":page,"rects":story.film_rects,"words":story.film_words,"fade":minf(1.0,edge/8.0)}))
			index += 1
	sink.close()
	print("CAPTURED ", index)
	story.queue_free()
	quit()
