extends Node

## Run in the disposable profile created by tools/studio/native_check.py.
const FINAL := 80
const TRIAL_START := 72
var failed := 0
var game: Node


func check(ok: bool, why: String) -> void:
	if not ok:
		failed += 1
		if failed <= 10:
			printerr("Campaign failure: ", why)


func button(id: String) -> Button:
	return game.modals.content_vb.find_child(id, true, false) as Button


func press(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	get_viewport().push_input(ev, true)
	ev.pressed = false
	get_viewport().push_input(ev, true)


func press_pad(code: JoyButton) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = code
		ev.pressed = down
		get_viewport().push_input(ev, true)


func check_landings(slide: StageTransition) -> void:
	# Complete in numerical order. A later introduction can be the last
	# missing requirement for both islands at the same lantern threshold.
	var openings := {5: [2], 9: [1], 15: [3], 28: [4, 5], 46: [6, 7], 64: [8]}
	GameData.prefs.record = {}
	for slot in FINAL:
		var idx: int = GameData.CHAPTERS[floori(float(slot) / GameData.PER_ISLAND)] * GameData.PER_ISLAND + slot % GameData.PER_ISLAND
		var total := slot + 1
		check(GameData.level_number(idx) == total and GameData.is_level_unlocked(idx), "unreachable display level %d" % total)
		GameData.record_win(idx, 3)
		check(GameData.cleared_count() == total and GameData.resume_level() == idx, "first landing L%d" % total)
		var opened: Array = openings.get(total, [])
		for island in GameData.islands.size():
			check(GameData.just_opened_island(island, idx) == (island in opened), "unexpected unlock at L%d" % total)
		if not opened.is_empty():
			for locale in ["zh", "en"]:
				GameData.prefs.lang = locale
				slide.celebrate(idx, false, true)
				for island: int in opened:
					check(slide.caption.contains(GameData.island_name(island)), "missing island in announcement")
				check(slide._width(slide.caption, 24, 1) < 1200, "branch announcement too wide")
			GameData.prefs.lang = "zh"
		GameData.load_save()
		check(GameData.resume_level() == idx, "first win moved after reload L%d" % total)
		check(GameData.prefs.session.is_empty(), "Win left a pending scene L%d" % total)
	GameData.record_win(FINAL, 3)
	check(GameData.resume_level() == FINAL and GameData.ending_pending(), "missing final landing")
	check(GameData.prefs.session == {"pending_ending": true}, "Only the return voyage should be pending")
	GameData.mark_story_seen("ending")
	for idx in GameData.levels.size():
		GameData.record_win(idx, 3)
		GameData.load_save()
		check(GameData.resume_level() == idx, "replay destination L%d" % (idx + 1))
		check(GameData.cleared_count() == 81 and GameData.prefs.session.is_empty(), "replay altered lanterns or checkpoint")


func check_trails() -> void:
	var forks := 0
	var signatures := {}
	for island: int in GameData.CHAPTERS:
		var first := island * GameData.PER_ISLAND
		GameData.prefs.record = {}
		for earlier in GameData.levels.size():
			if GameData.level_number(earlier) < GameData.level_number(first):
				GameData.prefs.record[str(earlier)] = true
		var children := {}
		var signature: Array = []
		for stop in GameData.PER_ISLAND:
			var idx := first + stop
			var parents := GameData.route_parents(idx)
			if stop == 0:
				check(parents.is_empty() and GameData.is_level_unlocked(idx), "first lamp locked")
				continue
			if stop <= 4 and island in [0, 1, 5]:
				check(parents == [idx - 1], "lesson order L%d" % (idx + 1))
			check(parents.size() in [1, 2], "disconnected lamp or overcrowded join")
			check(not GameData.is_level_unlocked(idx), "bypassed route L%d" % (idx + 1))
			var reason := GameData.level_lock_reason(idx)
			var local: Array[int] = []
			for parent in parents:
				check(parent >= first and parent < idx, "trail reversed or left the island")
				local.append(parent - first)
				children[parent] = children.get(parent, 0) + 1
				if idx != FINAL:
					check(reason.contains("%02d" % GameData.level_number(parent)), "branch lock text")
					GameData.prefs.record[str(parent)] = true
					check(GameData.is_level_unlocked(idx), "either branch must open a join")
					GameData.prefs.record.erase(str(parent))
			signature.append(local)
		for parent in range(first, first + GameData.PER_ISLAND - 1):
			check(children.get(parent, 0) in [1, 2], "dead end or ambiguous fork")
			if children.get(parent, 0) == 2:
				forks += 1
		var key := JSON.stringify(signature)
		check(not signatures.has(key), "islands repeat a connection pattern")
		signatures[key] = true
	check(forks == 15, "unexpected number of forks")
	GameData.prefs.record = {}


# Synthesise test records with all introductions, then fill the requested
# number of lanterns. Final-island trials are tested separately.
func seed_lights(total: int, required: Array) -> void:
	GameData.prefs.record = {}
	GameData.prefs.level = 0
	for idx: int in required:
		GameData.prefs.record[str(idx)] = true
	for idx in TRIAL_START:
		if GameData.prefs.record.size() >= total:
			break
		GameData.prefs.record[str(idx)] = true


func check_island_gates() -> void:
	for idx in GameData.levels.size():
		var lesson: int = idx if GameData.get_level(idx).get("teach", false) else -1
		check(GameData.lesson_for(idx) == lesson, "lesson moved to another island")
	check(GameData.level_number(54) == 55 and GameData.level_number(62) == 63, "Aurora Reef numbering")
	check(GameData.CHAPTERS == [0, 2, 1, 3, 4, 5, 6, 7, 8], "bridge island must precede courtyard")
	check(GameData.INTRODUCTIONS == [18, 9, 10, 27], "incorrect teaching sequence")
	for chapter in GameData.CHAPTERS.size():
		var id: int = GameData.CHAPTERS[chapter]
		check(GameData.island_number(id) == chapter + 1, "chapter label")
		for offset in GameData.PER_ISLAND:
			check(GameData.level_number(id * GameData.PER_ISLAND + offset) == chapter * GameData.PER_ISLAND + offset + 1, "lamp number")
	check(GameData.LANTERNS == [0, 9, 5, 15, 22, 22, 34, 34, 48], "island progression changed")
	for island in range(1, 9):
		var lessons: Array = []
		if island >= 4:
			lessons.append_array([18, 9, 10, 27])
		if island >= 6:
			lessons.append(45)
		if island >= 7:
			lessons.append(36)
		if island == 8:
			lessons.append_array([48, 54, 63])
		var gate := GameData.lights_required(island)
		seed_lights(gate - 1, lessons)
		check(not GameData.is_island_unlocked(island), "early island opening %d" % island)
		seed_lights(gate, lessons)
		check(GameData.is_island_unlocked(island) and GameData.island_lock_reason(island).is_empty(), "island threshold")
		seed_lights(gate + 1, lessons)
		for lesson: int in lessons:
			GameData.prefs.record.erase(str(lesson))
			check(not GameData.is_island_unlocked(island), "skipped lesson L%d" % (lesson + 1))
			for locale in GameData.Store.LANGUAGE_NAMES:
				GameData.prefs.lang = locale
				check(GameData.level_lock_reason(island * 9).contains("%02d" % GameData.level_number(lesson)), "missing lesson in lock text")
			GameData.prefs.lang = "zh"
			GameData.prefs.record[str(lesson)] = true


	seed_lights(34, [18, 9, 10, 27, 45])
	check(GameData.is_island_unlocked(6) and not GameData.is_island_unlocked(7),
			"mirror lesson must gate only the foundry at 34 lanterns")
	check(GameData.island_lock_reason(7).contains("37"), "missing mirror introduction on chart")
	GameData.prefs.record["36"] = true
	check(GameData.just_opened_island(7, 36) and not GameData.just_opened_island(6, 36),
			"first mirror clear must announce only the newly opened foundry")


func check_finale(slide: StageTransition) -> void:
	var lessons := [18, 9, 10, 27, 36, 45, 48, 54, 63]
	seed_lights(48, lessons)
	check(GameData.is_level_unlocked(TRIAL_START) and not GameData.is_level_unlocked(FINAL), "first trial gate")
	GameData.record_win(FINAL, 0)
	check(not GameData.is_cleared(FINAL), "locked final bypass")
	seed_lights(53, lessons)
	for idx in range(TRIAL_START, TRIAL_START + 4):
		GameData.record_win(idx, 1)
	check(GameData.cleared_count() == 57 and not GameData.is_level_unlocked(FINAL), "57 lights")
	GameData.record_win(51, 1)
	check(GameData.is_level_unlocked(FINAL) and GameData.just_opened_finale(51), "global condition last")
	for earlier in range(48, 61):
		for mask in 256:
			seed_lights(earlier, lessons)
			var local := 0
			for k in 8:
				if mask & (1 << k):
					GameData.prefs.record[str(TRIAL_START + k)] = true
					local += 1
			check(GameData.is_level_unlocked(FINAL) == (earlier + local >= 58 and local >= 4), "final truth table")
	seed_lights(55, lessons)
	for idx in range(TRIAL_START, TRIAL_START + 3):
		GameData.record_win(idx, 1)
	check(not GameData.is_level_unlocked(FINAL), "58 lights but only three local clears")
	GameData.record_win(75, 1)
	check(GameData.just_opened_finale(75), "local condition last")
	slide.celebrate(75, false, true)
	check(slide.caption.contains("81"), "no final unlock notice")
	GameData.record_win(76, 1)
	check(not GameData.just_opened_finale(76), "double final notice")
	GameData.load_save()
	check(GameData.is_level_unlocked(FINAL) and GameData.resume_level() == 76, "final unlock moved cat")


func check_hundred_migration() -> void:
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(GameData.store.directory)
	var level := GameData.get_level(48)
	var old := {"format": 6, "progression_version": 4, "level": 51, "started": true, "passage": 4,
		"active_slot": 1, "record": {"0": true, "10": true, "37": true}, "retired": {"10": true},
		"achievements": {"SHADOW": true}, "session": {"level": 51, "layout": GameData.Store.signature(level), "moves": "URQ"},
		"other_slots": {
			"0": {"progression_version": 4, "level": 99, "started": true, "record": {"99": true}, "passage": 11,
				"session": {"pending_ending": true}, "retired": {}},
			"2": {"progression_version": 4, "level": 0, "started": true, "record": {}, "passage": 0,
				"session": {"arrival": true}, "retired": {}}}}
	old = JSON.parse_string(JSON.stringify(old))
	old.checksum = JSON.stringify(old).sha256_text()
	var file := FileAccess.open(GameData.store.directory.path_join(GameData.Store.PROGRESS), FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	for attempt in 2:
		GameData.load_save()
		check(not GameData.save_failed and GameData.store.active_slot == 1, "100-level migration failed")
		check(GameData.cleared_count() == 2 and GameData.is_cleared(0) and GameData.is_cleared(14), "misidentified retained wins")
		check(GameData.prefs.retired == {"10": true, "110": true}, "retired wins collided")
		check(GameData.is_island_unlocked(3) and not GameData.is_island_unlocked(4), "island access not remapped")
		check(GameData.resume_level() == 48 and GameData.restore_session(48).get("history", []).size() == 3, "lost live echo")
		check(GameData.story_seen("prologue") and not GameData.story_seen("ending"), "legacy playback status lost")
		check(GameData.switch_slot(0, false) and GameData.ending_pending() and GameData.is_cleared(FINAL), "lost dormant finale")
		check(GameData.story_seen("prologue") and not GameData.story_seen("ending"), "pending story marked complete")
		check(GameData.is_island_unlocked(7) and GameData.prefs.achievements.has("SHADOW"), "lost passage or award")
		check(GameData.switch_slot(2, false) and GameData.is_new_journey() and not GameData.is_island_unlocked(1), "fresh slot inherited passage")
		check(not GameData.story_seen("prologue"), "fresh legacy slot inherited prologue")
		check(GameData.switch_slot(1, false), "failed to resume migrated slot")
	GameData.change_board(0)
	GameData.save_session(0, [])
	GameData.load_save()
	check(GameData.is_level_unlocked(48) and not GameData.has_parked_game(48) and not GameData.island_story_due(5),
			"legacy stop locked again or kept stale parked state")
	check(GameData.change_board(48).is_empty(), "entering legacy stop should start fresh")
	GameData.save_session(48, [])
	GameData.prefs.reopen.erase("48")
	GameData.change_board(0)
	GameData.save_session(0, [])
	GameData.load_save()
	check(GameData.is_level_unlocked(48) and not GameData.has_parked_game(48), "zero-step legacy detour")
	check(not GameData.is_level_unlocked(49) and not GameData.is_cleared(48), "detour opened a successor")


func check_mirrorbloom_migration() -> void:
	# Three v1.4.5 slots: a live echo with all late-island prerequisites,
	# a player between lessons, and a solved replacement with a stale walk.
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(GameData.store.directory)
	var old := {"format": 7, "progression_version": 5, "level": 46, "started": true, "passage": 0,
		"active_slot": 0, "record": {}, "retired": {"115": true}, "seen": 35,
		"achievements": {"SHADOW": true}, "session": {"level": 46, "moves": "URQ",
			"layout": "a7fc9972e6dcf4c1cedacd6f5ba7c21dfd1b81fbadaf1e03daba26b7049c4923",
			"chart": {"level": 0, "home": 46, "zoom": false, "x": -4, "y": 0}},
		"other_slots": {
			"1": {"progression_version": 5, "level": 47, "started": true, "record": {"45": true, "46": true},
				"passage": 32, "seen": 32, "retired": {}, "session": {"level": 47, "moves": "QD",
					"layout": "3ce63f2cc86248dabf830be67bfc4b566fe7591769d096ec7afcd395cd8d7f74",
					"chart": {"level": 47, "zoom": true, "x": -4, "y": 2}}},
			"2": {"progression_version": 5, "level": 52, "started": true, "record": {"48": true, "49": true, "52": true},
				"passage": 32, "seen": 0, "retired": {}, "session": {"level": 52, "moves": "RR",
					"layout": "8ea687efb6f2ffc2cbe82e7644905d8fbd61b357b1fbbbdaabc98260d0a34b18"}}}}
	for i in 47:
		old.record[str(i)] = true
	for i in [54, 63]:
		old.record[str(i)] = true
	old = JSON.parse_string(JSON.stringify(old))
	old.checksum = JSON.stringify(old).sha256_text()
	var file := FileAccess.open(GameData.store.directory.path_join(GameData.Store.PROGRESS), FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	for attempt in 2:
		GameData.load_save()
		check(not GameData.save_failed and GameData.store.active_slot == 0, "mirrorbloom migration failed")
		check(GameData.cleared_count() == 49 and GameData.is_cleared(48) and not GameData.is_cleared(46)
				and GameData.is_island_unlocked(8), "earned final island locked by moved echo")
		check(GameData.prefs.seen == 35 and GameData.prefs.retired == {"115": true}
				and GameData.prefs.achievements.has("SHADOW"), "lost story or awards")
		check(GameData.resume_level() == 48 and GameData.restore_session(48).get("history", []).size() == 3,
				"moved echo lost undo history")
		var chart := GameData.saved_chart(GameData.prefs)
		check(chart.level == 0 and chart.home == 48 and Vector2i(chart.x, chart.y) == GameData.trail_stops[48], "moved home lamp lost")
		check(GameData.switch_slot(1, false) and GameData.resume_level() == 46
				and GameData.restore_session(46).get("history", []).size() == 2, "moved bridge lost history")
		chart = GameData.saved_chart(GameData.prefs)
		check(chart.level == 46 and Vector2i(chart.x, chart.y) == GameData.trail_stops[46] and chart.zoom, "moved chart lamp lost")
		check(GameData.is_level_unlocked(49) and not GameData.is_cleared(49) and GameData.cleared_count() == 2,
				"earned gate should not count as a win")
		check(GameData.switch_slot(2, false) and GameData.resume_level() == 52
				and GameData.is_cleared(47) and GameData.is_cleared(49) and GameData.is_cleared(52)
				and GameData.cleared_count() == 3 and GameData.restore_session(52).is_empty(), "replacement migration")
		check(GameData.is_level_unlocked(50) and GameData.is_level_unlocked(51)
				and GameData.prefs.passage == 32 and GameData.prefs.seen == 0, "lost original fork access")
		check(GameData.switch_slot(0, false), "cannot return to original slot")
	check(GameData.switch_slot(1, true) and GameData.prefs.reopen.is_empty(), "fresh slot inherited a gate")
	GameData.prefs.passage = 32
	GameData.prefs.record = {"45": true}
	check(GameData.is_level_unlocked(46) and not GameData.is_level_unlocked(48), "fresh slot bypassed L47–48")


func check_chapter_migration() -> void:
	# The previous release opened the court at five lights. A live puzzle
	# and an inactive slot must retain that permission independently.
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(GameData.store.directory)
	var court := GameData.get_level(9)
	var moves := String(court.solution).left(2)
	var old := {"format": 8, "progression_version": 6, "level": 9, "started": true,
		"active_slot": 0, "record": {"0": true, "1": true, "2": true, "3": true, "4": true},
		"retired": {}, "seen": 3, "passage": 0, "reopen": {}, "achievements": {"SHADOW": true},
		"session": {"level": 9, "moves": moves, "layout": GameData.Store.signature(court)},
		"other_slots": {
			"1": {"progression_version": 6, "level": 4, "started": true, "retired": {}, "session": {},
				"passage": 0, "seen": 1, "reopen": {}, "record": {"0": true, "1": true, "2": true, "3": true}},
			"2": {"progression_version": 6, "level": 9, "started": true, "retired": {}, "session": {},
				"passage": 0, "seen": 3, "reopen": {}, "record": {"0": true, "1": true, "2": true, "3": true, "9": true}}}}
	old = JSON.parse_string(JSON.stringify(old))
	old.checksum = JSON.stringify(old).sha256_text()
	var file := FileAccess.open(GameData.store.directory.path_join(GameData.Store.PROGRESS), FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	for attempt in 2:
		GameData.load_save()
		check(not GameData.save_failed and GameData.resume_level() == 9 and GameData.level_number(9) == 19,
				"previous court checkpoint changed island")
		check(GameData.restore_session(9).get("state") == PuzzleEngine.replay(court, moves).state
				and GameData.cleared_count() == 5 and GameData.is_level_unlocked(9) and GameData.is_level_unlocked(18),
				"previous five-light passage or live board lost")
		check(GameData.story_seen("prologue") and not GameData.story_seen("ending"), "old opening lost")
		var saved := GameData.store.read(GameData.Store.PROGRESS)
		check(saved.get("format") == GameData.Store.VERSION and saved.get("progression_version") == 8, "new save version missing")
		check(GameData.switch_slot(1, false) and not GameData.is_island_unlocked(1)
				and not GameData.is_island_unlocked(2), "passage leaked into a four-light slot")
		check(GameData.switch_slot(2, false) and GameData.is_level_unlocked(10)
				and GameData.is_cleared(9) and not GameData.is_cleared(18), "dormant court win moved to bridge")
		check(GameData.switch_slot(0, false), "could not resume the original court")


func check_trail_migration() -> void:
	# Old L37 opened L38 and L39 together. The new shipyard splits at L38.
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(GameData.store.directory)
	var old := {"format": 9, "progression_version": 7, "level": 36, "started": true, "active_slot": 0,
		"record": {"36": true}, "retired": {}, "seen": 0, "passage": 16, "reopen": {}, "achievements": {},
		"session": {"chart": {"level": 37, "x": -4, "y": 0, "zoom": true}},
		"other_slots": {"1": {"progression_version": 7, "level": 13, "started": true,
			"record": {"13": true}, "retired": {}, "seen": 0, "passage": 2, "reopen": {},
			"session": {"chart": {"level": 0, "home": 15, "x": 2, "y": 4, "zoom": false}}}}}
	var earlier: Dictionary = old.other_slots["1"].record
	for idx in 33:
		earlier[str(idx)] = true
	earlier["45"] = true
	old = JSON.parse_string(JSON.stringify(old))
	old.checksum = JSON.stringify(old).sha256_text()
	var file := FileAccess.open(GameData.store.directory.path_join(GameData.Store.PROGRESS), FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	for attempt in 2:
		GameData.load_save()
		var chart := GameData.saved_chart(GameData.prefs)
		check(chart.get("level") == 37 and Vector2i(chart.x, chart.y) == GameData.trail_stops[37], "old lamp lost")
		check(GameData.cleared_count() == 1 and GameData.is_level_unlocked(38)
				and not GameData.is_level_unlocked(40), "lost fork or unearned unlock")
		check(GameData.switch_slot(1, false) and GameData.is_level_unlocked(15), "dormant fork lost")
		check(GameData.is_island_unlocked(7) and not GameData.is_cleared(36)
				and GameData.cleared_count() == 34, "earned foundry access revoked or converted to a clear")
		chart = GameData.saved_chart(GameData.prefs)
		check(chart.get("home") == 15 and chart.level == 0 and Vector2i(chart.x, chart.y) == GameData.trail_stops[15],
				"overview and home lamp desynchronised")
		check(GameData.switch_slot(0, false), "old chart slot lost")


func check_story_slots() -> void:
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	GameData.mark_story_seen("prologue")
	GameData.load_save()
	check(GameData.story_seen("prologue") and GameData.is_new_journey() and not GameData.prefs.started,
			"opening did not survive a restart before the first puzzle")
	check(GameData.switch_slot(1, true) and not GameData.story_seen("prologue"), "prologue leaked to a new slot")
	GameData.developer_mode = true
	GameData.mark_story_seen("prologue")
	GameData.developer_mode = false
	GameData.load_save()
	check(not GameData.story_seen("prologue"), "developer preview consumed a story")
	GameData.mark_story_seen("prologue")
	var history: Array[Dictionary] = [{"_command": "R"}]
	GameData.save_session(0, history)
	# A suspended 1.6.3 slot can have a retired interlude alongside a real
	# board. Reading either the active or a dormant slot must keep the board.
	GameData.prefs.session["postcard"] = 0
	GameData.save_progress()
	GameData.load_save()
	check(not GameData.prefs.session.has("postcard") and GameData.restore_session(0).get("history", []).size() == 1,
			"retired scene replaced a checkpoint")
	check(not GameData.story_seen("ending"), "loading an old checkpoint consumed the ending")
	GameData.prefs.session["postcard"] = 0
	check(GameData.switch_slot(0, false) and GameData.story_seen("prologue") and GameData.is_new_journey(),
			"slot selection replaced opening history")
	check(GameData.switch_slot(1, false) and not GameData.prefs.session.has("postcard")
			and GameData.restore_session(0).get("history", []).size() == 1, "lost dormant checkpoint")
	check(GameData.switch_slot(1, true) and GameData.prefs.seen == 0, "overwrite retained story history")
	# Old optional interludes and the ending must never be reused as new
	# island chapters. Verify both active and dormant slots on disk.
	GameData.prefs.seen = GameData.Store.ISLAND_AND_FINALE_MASK
	for id: int in GameData.CHAPTERS:
		var name_key := "island_%d" % id
		check(not GameData.story_seen(name_key), "retired interlude hid " + name_key)
		GameData.mark_story_seen(name_key)
		check(GameData.story_seen(name_key) and GameData.story_seen("ending"), "lost chapter " + name_key)
	check(GameData.prefs.seen == GameData.Store.STORY_MASK, "chapter bits overlap")
	check(GameData.switch_slot(2, true) and GameData.prefs.seen == 0, "landfalls leaked into a new slot")
	GameData.load_save()
	check(GameData.switch_slot(1, false) and GameData.prefs.seen == GameData.Store.STORY_MASK, "lost dormant story bits")
	check(GameData.switch_slot(1, true) and GameData.prefs.seen == 0, "overwrite retained landfalls")


# The last unlit lantern can be any station. Leave via L just before
# the final pulse, or undo during the celebration and then change island.
func check_last_lamp() -> void:
	for mode: String in ["pulse", "undo", "retry", "close_push", "close_win", "close_sailing"]:
		GameData.store.directory = "user://qa-last-lamp-%d/" % Time.get_ticks_usec()
		GameData.load_save()
		GameData.prefs.started = true
		GameData.prefs.reduced = mode != "close_sailing"
		var id: int = 4
		var level: Dictionary = GameData.get_level(id)
		for slot: int in GameData.PER_ISLAND:
			if slot != id:
				GameData.prefs.record[str(slot)] = true
		var route: String = level.solution
		GameData.prefs.level = id
		GameData.prefs.session = {"level": id, "layout": GameData.Store.signature(level), "moves": route.left(-1)}
		game = preload("res://scenes/main.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		game.start_level(id, true)
		game.execute_world_key(route[-1])
		if mode.begins_with("close_"):
			if mode != "close_push":
				for tick in 80:
					if not game._busy:
						break
					game._process(0.05)
				check(game.is_win and not game.picker.visible, "missed the victory animation")
			if mode == "close_sailing":
				press(KEY_ENTER)
				for tick in 60:
					if not game.transition.visible:
						break
					game._process(0.05)
				check(game.picker.sailing() and not game.story.visible, "confirmation skipped the voyage")
				if game.picker.sailing():
					game.picker._crossing.custom_step(1.35)
					check(game.picker.island_canvas.voyage_progress > 0.0 and game.picker.station_level() == id,
							"expected to quit at sea before landing")
			game._save_before_quit()
			GameData.load_save()
			game._resume_journey()
			game._process(0.05)
			check(game.story.visible and game.story.story_key() == "island_2", "missing interrupted voyage story")
			game.story.skip()
			check(game.picker.station_level() == 18 and GameData.resume_level() == id and not game.transition.visible,
					"interrupted voyage lost the new island " + mode)
			if mode == "close_sailing":
				press_pad(JOY_BUTTON_A)
				for tick in 40:
					game._process(0.05)
				check(game.level_idx == 18 and game.hud.visible and not game.story.visible, "could not play after landfall")
			game.free()
			continue
		if mode == "pulse":
			press(KEY_L)
			check(not game.picker.visible, "map covered a final drop")
		else:
			for tick in 80:
				if not game._busy:
					break
				game._process(0.05)
			check(game.is_win and GameData.prefs.session.is_empty(), "last lamp saved a pending scene")
			press(KEY_Z if mode == "undo" else KEY_R)
			for tick in 30:
				game._process(0.05)
			check(not game.is_win, "last-lamp interrupt was lost")
			press(KEY_L)
		for tick in 90:
			game._process(0.05)
		var lamp := 18 if mode == "pulse" else id
		if mode == "pulse":
			check(game.story.visible and game.story.story_key() == "island_2", "missing first automatic arrival")
			game.story.skip()
		check(game.picker.visible and not game.story.visible and game.picker.station_level() == lamp,
				"unexpected landfall after the last lamp " + mode)
		if mode == "pulse":
			check(GameData.saved_chart(GameData.prefs).level == lamp and GameData.resume_level() == id,
					"new island replaced the solved puzzle")
			game._save_before_quit()
			GameData.load_save()
			game._resume_journey()
			game._process(0.05)
			check(game.picker.station_level() == lamp and not game.transition.visible and not game.story.visible,
					"loading the last light entered a puzzle or restored a stale island")
		else:
			var checkpoint: Dictionary = GameData.restore_session(id)
			check(not checkpoint.is_empty() and checkpoint.history.size() == (route.length() - 1 if mode == "undo" else 0),
					"last lamp overwrote the last move " + mode)
		game.free()


func check_interrupted_ending() -> void:
	var level := GameData.get_level(FINAL)
	var solution := String(level.solution)
	for interruption in ["undo", "retry", "quit", "film"]:
		GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
		GameData.load_save()
		GameData.prefs.reduced = true
		GameData.prefs.started = true
		GameData.prefs.level = FINAL
		for i in FINAL:
			GameData.prefs.record[str(i)] = true
		GameData.prefs.session = {"level": FINAL, "layout": GameData.Store.signature(level), "moves": solution.left(-1)}
		game = preload("res://scenes/main.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		game.start_level(FINAL, true)
		var prior: Dictionary = game.state.duplicate(true)
		game.execute_world_key(solution[-1])
		if interruption != "quit":
			for tick in 60:
				if not game._busy:
					break
				game._process(0.1)
			check(game.is_win and game.transition.visible, "missing first finale clear")
			match interruption:
				"undo": press(KEY_Z)
				"retry": press(KEY_R)
				"film":
					for tick in 35:
						game._process(0.1)
					check(game.story.visible and game.story.ending, "first ending missing")
		game._save_before_quit()
		game.free()
		GameData.load_save()
		check(GameData.is_cleared(FINAL) and GameData.ending_pending(), interruption + " lost ending")
		check(GameData.switch_slot(1, true) and not GameData.ending_pending(), "ending leaked into new slot")
		GameData.load_save()
		check(GameData.switch_slot(0, false), "could not reload finale")
		game = preload("res://scenes/main.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		check(game.story.visible and game.story.ending and not game.picker.visible, "Continue missed ending")
		if interruption == "film":
			for page: int in range(game.story.PROLOGUE_PAGES, game.story.DIALOGUE.size() - 1):
				check(game.story.visible and game.story.page == page and not game.story.is_last_page(), "ending skipped a page")
				game.story.next_page()
			for tick in 120:
				game.story.advance(0.1)
			check(game.story.visible and game.story.is_last_page() and GameData.ending_pending(), "ending auto-advanced")
			game.story.next_page()
		else:
			game.story.skip()
		GameData.load_save()
		check(not GameData.ending_pending() and GameData.story_seen("ending"), "finished ending still pending")
		if interruption == "undo":
			check(game.state == prior and game.history.size() == solution.length() - 1, "ending lost undo checkpoint")
			game.execute_world_key(solution[-1])
			for tick in 60:
				game._process(0.1)
			check(game.picker.visible and not game.story.visible and game.picker.station_level() == FINAL,
						"ending replayed or sent the cat away after acknowledgement")
		elif interruption == "retry":
			check(game.hud.visible and game.state == PuzzleEngine.initial(level) and game.level_idx == FINAL,
					"ending lost a restart at step zero")
		else:
			check(game.picker.visible and game.picker.station_level() == 81, "first ending missed L82")
		game.free()


func check_suspended_boards() -> void:
	GameData.store.directory = "user://qa-voyage-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	for idx in GameData.levels.size():
		if GameData.level_number(idx) < 18:
			GameData.prefs.record[str(idx)] = true
	const BRIDGE := 26  # 18 in chart order
	var bridge_initial := PuzzleEngine.initial(GameData.get_level(BRIDGE))
	game.start_level(BRIDGE)
	for command: String in String(GameData.get_level(BRIDGE).solution).left(20):
		game.execute_world_key(command)
		for tick in 40:
			if not game._busy:
				break
			game._process(0.1)
	check(game.history.size() == 20, "bridge setup")
	# Re-entering the same level from the map must start from its initial state.
	game._handle_action("levels")
	game._request_level(BRIDGE)
	for tick in 30:
		game._process(0.1)
	check(game.level_idx == BRIDGE and game.state == bridge_initial and game.history.is_empty(),
			"re-entering same level from map did not start fresh")
	for command: String in String(GameData.get_level(BRIDGE).solution).left(20):
		game.execute_world_key(command)
		for tick in 40:
			if not game._busy:
				break
			game._process(0.1)
	game._handle_action("levels")
	game._request_level(0)
	for tick in 30:
		game._process(0.1)
	check(game.level_idx == 0 and game.history.is_empty() and not GameData.has_parked_game(BRIDGE)
			and not GameData.prefs.session.has("parked"), "detour parked old bridge moves")
	for command: String in String(GameData.get_level(0).solution):
		game.execute_world_key(command)
		for tick in 40:
			if not game._busy:
				break
			game._process(0.1)
	check(game.is_win and not GameData.has_parked_game(BRIDGE), "detour win left stale parked state")
	# Walking away on the map after a clear must stop Z from jumping back into the old board.
	_settle_board()
	check(game.picker.visible and game.picker.is_zoomed(), "detour clear did not open map")
	press(KEY_RIGHT)
	press(KEY_Z)
	check(game.picker.visible and not game.picker.is_zoomed(), "Z after browsing map jumped back into cleared board")
	GameData.load_save()
	game._resume_journey()
	game._request_level(BRIDGE)
	for tick in 30:
		game._process(0.1)
	check(game.state == bridge_initial and game.history.is_empty(), "round trip did not start from initial state")
	check(not GameData.prefs.session.has("parked"), "stale suspended copy")


func _settle_board() -> void:
	for tick in 45:
		if not game.transition.visible and not game._busy:
			return
		game._process(0.1)
	check(false, "transition did not finish")


# Compare equal-sized groups, so a short discovery on one branch is fine.
func check_rise(before: Vector3i, after: Vector3i, where: String) -> void:
	check(after.x > before.x, "board area stalled " + where)
	check(after.y > before.y, "playable terrain stalled " + where)
	check(after.z > before.z, "solution length stalled " + where)


func check_progression_curve() -> void:
	var chart: Array[Dictionary] = []
	for island: int in GameData.CHAPTERS:
		for local in GameData.PER_ISLAND:
			chart.append(GameData.get_level(island * GameData.PER_ISLAND + local))
	for idx in GameData.voyage_ids:
		chart.append(GameData.moonrise[str(idx)])

	var previous_island := Vector3i.ZERO
	for start in range(0, chart.size(), GameData.PER_ISLAND):
		var island_total := Vector3i.ZERO
		var previous_group := Vector3i.ZERO
		var longest := 0
		for offset in range(start, start + GameData.PER_ISLAND, 3):
			var group := Vector3i.ZERO
			for i in range(offset, offset + 3):
				var level := chart[i]
				var area: int = String(level.map[0]).length() * level.map.size()
				var terrain := "".join(level.map) + "".join(level.get("inside", []))
				var steps := String(level.solution).length()
				check(area < 128, "board exceeds cell encoding L%d" % (i + 1))
				group += Vector3i(area, terrain.replace("#", "").length(), steps)
				longest = maxi(longest, steps)
			check_rise(previous_group, group, "at L%d–%d" % [offset + 1, offset + 3])
			previous_group = group
			island_total += group
		var last := start + GameData.PER_ISLAND
		check(String(chart[last - 1].solution).length() == longest, "short finale L%d" % last)
		check_rise(previous_island, island_total, "on island starting at L%d" % (start + 1))
		previous_island = island_total


# Public map IDs are consecutive. Save keys continue to use the internal
# board ID, including the two main-story chapters whose order was swapped.
func check_voyage_data() -> void:
	GameData.prepare_rescues()
	check(GameData.CHART_ORDER == GameData.CHAPTERS + [9, 10, 11], "locked islands hidden on a fresh chart")
	check(GameData.moonrise.size() == 27 and GameData.voyage_ids.size() == 27, "voyage size")
	check(GameData.trail_stops.size() == 108 and GameData.trail_cells.size() == 12, "missing island trails")
	check(not GameData.is_valid_stop(-1) and not GameData.is_valid_stop(108), "out-of-bounds chart stop")
	var sources := [5, 6, 21, 16, 20, 24, 17, 18, 7, 29, 34, 47, 42, 37, 50, 38, 35, 52,
			55, 59, 75, 66, 70, 76, 78, 61, 65]
	var crossings := 0
	for offset in GameData.voyage_ids.size():
		var idx := GameData.voyage_ids[offset]
		var key := str(idx)
		var stop := 81 + offset
		var island := floori(float(stop) / GameData.PER_ISLAND)
		check(GameData.level_number(idx) == sources[offset] and GameData.chart_index(idx, false) == idx,
				"board ID moved at L%d" % (stop + 1))
		check(GameData.chart_index(idx, true) == stop and GameData.level_number(stop) == stop + 1
				and GameData.island_for(stop) == island and GameData.island_number(island) == island + 1, "voyage numbering " + key)
		check(GameData.trail_cells[island].get(GameData.trail_stops[stop]) == stop, "missing voyage lamp " + key)
		check(not GameData.is_valid_level(stop) and not GameData.is_level_unlocked(stop)
				and not GameData.can_play(idx, true), "early voyage access " + key)
		var side: Dictionary = GameData.moonrise[key]
		check(side.id == idx and side.island == GameData.get_level(idx).island, "incompatible legacy board " + key)
		var rescue: Dictionary = GameData._rescues.get("+" + key, {})
		check(rescue.get("layout") == GameData.Store.signature(side), "stale voyage rescue " + key)
		var board := PuzzleEngine.initial(side)
		var spin := board
		for turn in 4:
			spin = PuzzleEngine.command_for(spin, "E").state
			check(PuzzleEngine.remaining(spin) == PuzzleEngine.remaining(board), "free opening quench L%d" % (stop + 1))
		var old := board
		var crossed := false
		for command in String(GameData.get_level(idx).solution):
			var try_old := PuzzleEngine.command_for(old, command)
			if try_old.has("state"):
				old = try_old.state
			check(PuzzleEngine.remaining(old) > 0, "main route still wins " + key)
		for command in String(side.solution):
			check(PuzzleEngine.remaining(board) > 0, "extra input after win " + key)
			check(command not in String(rescue.get("moves", {}).get(PuzzleEngine.position_key(board), "")), "false rescue " + key)
			var action := PuzzleEngine.command_for(board, command)
			if not action.has("state"):
				check(false, "illegal voyage solution " + key)
				break
			board = action.state
			crossed = crossed or board.worlds[0].p in board.worlds[0].gaps
		check(PuzzleEngine.remaining(board) == 0, "unsolved voyage " + key)
		if crossed:
			crossings += 1
	var original_lang: String = GameData.prefs.lang
	for lang: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = lang
		var names := {}
		for island in range(9, 12):
			var name_text := GameData.island_name(island)
			check(not name_text.is_empty() and not names.has(name_text), "missing island name " + lang)
			names[name_text] = true
			var reason := GameData.island_lock_reason(island)
			check(not reason.is_empty() and reason == GameData.level_lock_reason(island * 9), "missing island lock " + lang)
			check(reason.contains("81" if island == 9 else GameData.island_name(island - 1)), "wrong island lock " + lang)
		for idx in GameData.voyage_ids:
			var title := GameData.level_name(GameData.chart_index(idx, true))
			check(not title.is_empty() and not names.has(title) and title != GameData.level_name(idx), "duplicate voyage title " + lang)
			names[title] = true
			check(GameData.moonrise[str(idx)].get("nudge_" + lang, "").length() > 4, "missing question %d %s" % [idx, lang])
	GameData.prefs.lang = original_lang
	print("VOYAGE: ", GameData.moonrise.size(), " routes, ", crossings, " use a bridge")


func check_voyage_gates() -> void:
	GameData.store.directory = "user://qa-crossing-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	# The ending is available before every main-story lantern is collected.
	seed_lights(54, [18, 9, 10, 27, 36, 45, 48, 54, 63])
	for trial in range(TRIAL_START, TRIAL_START + 4):
		GameData.prefs.record[str(trial)] = true
	check(GameData.is_level_unlocked(FINAL) and not GameData.is_island_unlocked(9), "opening the finale started a voyage")
	GameData.record_win(FINAL, 1)
	GameData.mark_story_seen("ending")
	check(GameData.cleared_count() == 59 and GameData.is_island_unlocked(9), "first island requires a perfect campaign")
	for origin: int in [9, 10]:
		for stop in range(81, 108):
			var accessible := stop < (origin + 1) * GameData.PER_ISLAND
			check(GameData.is_level_unlocked(stop) == accessible, "incorrect opening access L%d" % (stop + 1))
		var prior: Dictionary = GameData.prefs.session.get("moons", {}).duplicate()
		for mask in 512:
			var wins := prior.duplicate()
			for local in 9:
				if mask & (1 << local):
					wins[str(GameData.voyage_ids[(origin - 9) * 9 + local])] = true
			GameData.prefs.session["moons"] = wins
			var count := wins.size() - prior.size()
			check(GameData.island_cleared_count(origin) == count and GameData.is_island_unlocked(origin + 1) == (count >= 3),
					"three-light crossing after island %d, mask %d" % [origin + 1, mask])
		# Start the next check with only three non-adjacent wins.
		for local in [2, 4, 7]:
			prior[str(GameData.voyage_ids[(origin - 9) * 9 + local])] = true
		GameData.prefs.session["moons"] = prior
	for stop in range(81, 108):
		var idx := GameData.voyage_ids[stop - 81]
		check(GameData.is_level_unlocked(stop) and GameData.can_play(idx, true), "unfinished shore blocked L%d" % (stop + 1))
	# L104 has an inaccessible main-story counterpart. An offshore win must
	# count on this shore alone, even when the player has skipped that fork.
	check(not GameData.is_level_unlocked(69), "skipped main fork setup")
	GameData.change_board(69, true)
	GameData.save_session(69, [])
	GameData.load_save()
	check(GameData.moon_idx == 69 and GameData.resume_level() == 69 and not GameData.is_level_unlocked(69), "offshore stop opened main fork")
	GameData.record_win(69, 1)
	GameData.load_save()
	check(GameData.is_cleared(103) and GameData.moon_total() == 7 and not GameData.is_level_unlocked(69)
			and GameData.cleared_count() == 59, "offshore victory lost or awarded main access")


func check_replay(stop: int) -> void:
	var snapshot: Dictionary = game.state.duplicate(true)
	var records: Dictionary = GameData.prefs.duplicate(true)
	check(game.hud.btn_hint.is_visible_in_tree() and not game.hud.btn_hint.disabled, "hidden developer replay %d" % stop)
	if stop % 2 == 0:
		press(KEY_H)
	else:
		press_pad(JOY_BUTTON_Y)
	check(game._demo_active and not game.modals.is_open(), "missing replay %d" % stop)
	check(game._demo_keys == GameData.play_board(game.level_idx).solution, "wrong replay %d" % stop)
	check(not game.hud.btn_hint.visible, "replay prompt during playback %d" % stop)
	if stop == 0:
		press(KEY_SPACE)
		game._process(1.0)
		check(game._demo_paused and not game._busy, "pause")
		press(KEY_SPACE)
		game._process(1.0)
		press(KEY_R)
		check(game._demo_active and game.state == snapshot and not game._busy, "rewind")
	var complete := false
	for tick in 1200:
		game._process(0.11)
		game.camera_rig._process(0.11)
		complete = complete or (game.is_win and PuzzleEngine.remaining(game.state) == 0)
		if not game._demo_active:
			break
	check(complete and not game._demo_active and not game.is_win, "incomplete replay %d" % (stop + 1))
	check(game.state == snapshot and game.history.is_empty() and GameData.prefs == records, "replay side effects %d" % stop)


func check_developer_voyage() -> void:
	var lamps := GameData.cleared_count()
	for idx in GameData.levels.size():
		check(GameData.moon_open(idx) == GameData.moonrise.has(str(idx)), "developer voyage access %d" % idx)
	for stop in range(81, 108):
		var idx := GameData.voyage_ids[stop - 81]
		var side: Dictionary = GameData.moonrise[str(idx)]
		game._open_chart(stop, true)
		var chart: IslandMapCanvas = game.picker.island_canvas
		chart._process(1.0)
		check(chart.station_level() == stop and chart.station_title().contains(GameData.level_name(stop)), "wrong station %d" % stop)
		var landing: Dictionary = game.picker.snapshot()
		game.picker.go_back()
		game.picker.restore_position(game.picker.snapshot())
		game.picker.return_to_island()
		chart._process(1.0)
		check(game.picker.snapshot() == landing, "lost voyage stop on chart round trip %d" % stop)
		if stop % 2 == 0:
			press(KEY_ENTER)
		else:
			press_pad(JOY_BUTTON_A)
		_settle_board()
		if game.picker.visible or GameData.moon_idx != idx or game.state != PuzzleEngine.initial(side):
			check(false, "developer opened wrong board %d" % stop)
			return
		check(GameData.puzzle_label(idx) == str(stop + 1) and GameData.level_nudge(idx) == side["nudge_" + GameData.prefs.lang],
				"main label or clue on voyage %d" % stop)
		check_replay(stop)
		if stop == 81:
			for command in String(side.solution):
				game.execute_world_key(command)
				_settle_board()
			check(GameData.moon_solved(idx) and not GameData.is_cleared(idx), "developer victory lit main lantern")
			check(game.picker.visible and game.picker.station_level() == stop, "developer lost solved stop")
		await get_tree().process_frame
	check(GameData.moon_total() == 1 and GameData.cleared_count() == lamps, "developer voyage changed lanterns")


# Legacy saves use +id for a parked log, far=true for the active log and
# chart.moon for an old islet. Exercise each source of passage independently.
func check_voyage_migration() -> void:
	var idx := 69
	var side: Dictionary = GameData.moonrise[str(idx)]
	var moves := String(side.solution).left(3)
	var logbook := {"level": idx, "layout": GameData.Store.signature(side), "moves": moves}
	var expected: Dictionary = PuzzleEngine.replay(side, moves).state
	var active := logbook.duplicate()
	active["far"] = true
	var cases := [
		[active, idx, 11],
		[{"parked": {"+69": logbook}}, 0, 11],
		[{"moons": {"28": true}}, 0, 10],
		[{"chart": {"level": 5, "x": 1, "y": 2, "zoom": true, "moon": true}}, 5, 9],
		[{"chart": {"level": 0, "home": 28, "x": -2, "y": 1, "zoom": false, "moon": true}}, 0, 10],
	]
	for fixture: Array in cases:
		GameData.store.directory = "user://qa-old-voyage-%d/" % Time.get_ticks_usec()
		GameData.load_save()
		var session: Dictionary = fixture[0]
		var last: int = fixture[2]
		GameData.prefs.started = true
		GameData.prefs.level = fixture[1]
		GameData.prefs.session = session.duplicate(true)
		GameData.save_progress()
		for attempt in 2:
			GameData.load_save()
			for island in range(9, 12):
				check(GameData.is_island_unlocked(island) == (island <= last), "lost or excessive old passage %d" % last)
			check(not GameData.save_failed and GameData.cleared_count() == 0 and not GameData.is_cleared(FINAL),
					"migration fabricated a main win")
			if session.has("far"):
				var restored := GameData.restore_session(idx)
				check(GameData.moon_idx == idx and GameData.resume_level() == idx and GameData.prefs.session.get("far") == true
						and restored.get("state") == expected and restored.get("history", []).size() == 3, "lost live voyage")
			elif session.has("parked"):
				check(GameData.change_board(idx, true).is_empty(), "legacy parked voyage should start fresh")
				GameData.change_board(0)
			elif session.has("moons"):
				check(GameData.moon_solved(28) and GameData.is_cleared(90) and GameData.moon_total() == 1, "lost legacy win")
			else:
				var chart := GameData.saved_chart(GameData.prefs)
				var home := 82 if session.chart.zoom else 90
				check(chart.get("level") == (home if session.chart.zoom else 0) and chart.get("home", home) == home
						and not chart.has("moon") and Vector2i(chart.x, chart.y) == GameData.trail_stops[home],
						"old chart lost its selected island or home")
			check(GameData.switch_slot(1, true) and not GameData.is_island_unlocked(9) and GameData.moon_total() == 0,
					"old passage copied to a new slot")
			check(GameData.switch_slot(0, false) and GameData.is_island_unlocked(last), "lost dormant voyage")
		GameData.change_board(0)
		GameData.save_session(0, [])
		GameData.load_save()
		check(GameData.is_island_unlocked(last), "passage lost after visiting another puzzle")


func check_voyage_sessions() -> void:
	GameData.store.directory = "user://qa-voyage-boards-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	game.start_level(0)
	game._open_chart(0, false)
	var chart: IslandMapCanvas = game.picker.island_canvas
	chart._process(1.0)
	for island in range(1, 12):
		chart.island_clicked.emit(island)
		var reason := GameData.island_lock_reason(island)
		check(not reason.is_empty() and game.picker.island_id == island and chart.accessibility_name.contains(reason)
				and not game.picker.is_zoomed() and not game.transition.visible, "locked island preview %d" % island)
	game._request_level(5, true)
	check(not game.transition.visible and GameData.moon_idx == -1, "locked voyage shortcut")
	# Two boards with internal ID 5 keep independent layouts and undo logs.
	for idx in 81:
		GameData.prefs.record[str(idx)] = true
	GameData.mark_story_seen("ending")
	game.start_level(5)
	game.execute_world_key("Q")
	_settle_board()
	var original: Dictionary = game.state.duplicate(true)
	game._open_chart(82, true)
	chart._process(1.0)
	press(KEY_ENTER)
	_settle_board()
	check(GameData.moon_idx == 5 and game.state == PuzzleEngine.initial(GameData.moonrise["5"]), "wrong L83 layout")
	for command in "DRUU":
		game.execute_world_key(command)
		_settle_board()
	check(GameData.rescue_distance(5, game.history) == 1, "missing rewind across a proved loss")
	var side_state: Dictionary = game.state.duplicate(true)
	GameData.load_save()
	game._resume_journey()
	var summary: Dictionary = GameData.slot_summaries()[0]
	check(GameData.moon_idx == 5 and summary.far and summary.level == 5 and GameData.prefs.session.get("far") == true,
			"lost offshore identity on reload")
	check(game.state == side_state and game.history.size() == 4, "lost offshore checkpoint")
	game._handle_action("levels")
	check(game.picker.station_level() == 82, "L from L83 missed its island")
	game._request_level(5)
	_settle_board()
	check(game.state == PuzzleEngine.initial(GameData.get_level(5)) and game.history.is_empty()
			and not GameData.has_parked_game(5, true), "entering main board after offshore did not start fresh")
	game._handle_action("levels")
	check(game.picker.station_level() == 5, "L from L06 missed its island")
	game._request_level(5, true)
	_settle_board()
	check(game.state == PuzzleEngine.initial(GameData.moonrise["5"]) and game.history.is_empty()
			and not GameData.has_parked_game(5), "entering offshore board after detour did not start fresh")
	game._restart_level()
	_settle_board()
	for command in String(GameData.play_board(5).solution):
		game.execute_world_key(command)
		_settle_board()
	check(GameData.moon_total() == 1 and GameData.is_cleared(82) and GameData.cleared_count() == 81,
			"voyage changed main progression")
	game._save_before_quit()
	GameData.load_save()
	game._resume_journey()
	check(game.picker.visible and game.picker.station_level() == 82, "lost solved L83 landing")
	summary = GameData.slot_summaries()[0]
	check(summary.far and summary.level == 5, "L83 landing lost its slot label")
	check(GameData.switch_slot(1, true) and GameData.moon_total() == 0, "voyage copied into a fresh slot")
	check(GameData.switch_slot(0, false) and GameData.moon_total() == 1, "voyage lost on return")
	check(not GameData.has_parked_game(5), "stale parked main board remained")


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		get_tree().quit(1)
		return
	var store := GameData.store
	var previous := GameData.prefs
	GameData.store = GameData.Store.new()
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	check(not GameData.developer_mode, "developer mode on at launch")
	check(GameData.levels.size() == 81 and GameData.islands.size() == 9, "campaign size")
	for i in GameData.levels.size():
		check(GameData.is_level_unlocked(i) == (i == 0), "new profile access %d" % i)
	var slide := StageTransition.new()
	add_child(slide)
	check_voyage_data()
	check_progression_curve()
	check_trails()
	check_island_gates()
	check_landings(slide)
	check_finale(slide)
	check_hundred_migration()
	check_mirrorbloom_migration()
	check_chapter_migration()
	check_trail_migration()
	check_voyage_gates()
	check_voyage_migration()
	check_story_slots()
	check_last_lamp()
	check_interrupted_ending()
	slide.queue_free()
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	GameData.record_win(19, 4)
	check(GameData.resume_level() == 0 and not GameData.is_cleared(19), "locked destination")
	game = preload("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	game._request_level(FINAL)
	game.start_level(FINAL)
	check(not game.transition.visible and game.state.is_empty(), "locked scene shortcut")
	game.start_level(0)
	game.execute_world_key("R")
	for tick in 80:
		game._process(0.05)
	var prior: Dictionary = game.state.duplicate(true)
	var profile := GameData.store.read(GameData.Store.PROGRESS)
	check(not game.hud.btn_hint.visible and game.hud.btn_hint.disabled, "replay available in normal HUD")
	press(KEY_H)
	check(not game._demo_active and not game.modals.is_open(), "H opened a hint in normal play")
	press_pad(JOY_BUTTON_Y)
	check(not game._demo_active and not game.modals.is_open(), "Y opened a hint in normal play")
	check(game.state == prior and game.history.size() == 1, "disabled replay changed the board")
	press(KEY_ESCAPE)
	check(button("developer") == null, "developer button exposed")
	for k: Key in [KEY_M, KEY_O, KEY_O, KEY_N]:
		press(k)
	check(game.modals.current_modal == "pause" and game.modals._focused_name() == "close", "developer toggle left pause")
	check(GameData.developer_mode and GameData.is_level_unlocked(FINAL), "developer switch")
	game.modals.close_modal()
	check(game.hud.btn_hint.is_visible_in_tree() and not game.hud.btn_hint.disabled, "developer HUD did not refresh")
	press(KEY_H)
	check(game._demo_active and not game._demo_paused and not game.modals.is_open(), "H did not autoplay")
	press(KEY_SPACE)
	check(game._demo_paused, "Space did not pause playback")
	press(KEY_ESCAPE)
	check(not game._demo_active and not game.modals.is_open(), "Escape did not return to play")
	check(game.state == prior and game.history.size() == 1 and game.hud.btn_hint.visible, "Escape lost progress or HUD")
	game.start_level(0)
	for command: String in String(GameData.get_level(0).solution):
		game.execute_world_key(command)
		for tick: int in 60:
			if not game._busy:
				break
			game._process(0.10)
		check(not game._busy, "first tutorial action did not settle")
	press(KEY_H)
	check(not game.modals.visible and not game._demo_active, "win interrupted by replay")
	check(game.is_win and GameData.store.read(GameData.Store.PROGRESS) == profile, "test play leaked a win")
	for i in GameData.levels.size():
		game.start_level(i)
		check_replay(i)
		await get_tree().process_frame
	await check_developer_voyage()
	press(KEY_ESCAPE)
	check(button("developer") == null, "developer button exposed")
	for b: JoyButton in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]:
		press_pad(b)
	check(game.modals.current_modal == "pause" and game.modals._focused_name() == "close", "developer toggle left pause")
	check(not GameData.developer_mode and not GameData.is_level_unlocked(FINAL), "lock restoration")
	check(GameData.moon_idx == -1 and GameData.moon_total() == 0 and not GameData.moon_open(4), "developer voyage leaked into normal play")
	check(not game.title_screen.active and game.hud.visible, "normal board not restored")
	game.modals.close_modal()
	check(game.state == prior and game.history.size() == 1, "normal game restoration")
	press(KEY_H)
	check(not game.hud.btn_hint.visible and not game._demo_active and not game.modals.is_open(), "replay after developer exit")
	check(GameData.store.read(GameData.Store.PROGRESS) == profile, "normal checkpoint overwritten")
	GameData.developer_mode = true
	GameData.save_progress()
	GameData.load_save()
	check(not GameData.developer_mode, "sticky developer preference")
	ProjectSettings.set_setting("wsf/steam/app_id", 1234)
	press(KEY_ESCAPE)
	check(button("developer") == null, "Steam developer menu exposed")
	game._handle_action("developer")
	check(game.modals.current_modal == "pause", "Steam developer menu reachable by action")
	for k: Key in [KEY_M, KEY_O, KEY_O, KEY_N]:
		press(k)
	check(GameData.developer_mode and button("developer") == null, "Steam hidden toggle failed")
	GameData.developer_mode = false
	ProjectSettings.set_setting("wsf/steam/app_id", null)
	game.modals.close_modal()
	for lang in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = lang
		for i in GameData.levels.size():
			var first := GameData.level_nudge(i)
			var second := GameData.level_hint(i)
			check(first != second and first.length() > 5 and second.length() > 5, "duplicate or missing clue")
	check_suspended_boards()
	check_voyage_sessions()
	GameData.prefs.record = {}
	for pair: Array in [[20, 5], [21, 7], [23, 6], [30, 9], [38, 11], [50, 31]]:
		check(GameData.missed_lesson(pair[0]) == GameData.level_cue(pair[1]), "skipped a lesson")
		GameData.prefs.record[str(pair[1])] = true
		check(GameData.missed_lesson(pair[0]).is_empty(), "repeated a learned rule")
	game.queue_free()
	GameData.store = store
	GameData.prefs = previous
	print("Checked island branches, 3328 finale and 1024 crossing combinations, 108 replays, localized level data and saved progress.")
	if failed == 0:
		print("CAMPAIGN CHECK PASSED")
	get_tree().quit(1 if failed else 0)
