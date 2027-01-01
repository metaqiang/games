extends SceneTree

## Cloud slot transactions. Test only with the disposable studio user directory.
const Store := preload("res://scripts/core/save_store.gd")
var checks: int = 0
var failures: int = 0
var store: Store = Store.new()
var path: String


class BackupDouble:
	extends Store
	var writable: bool = true

	func _backup(source: String, destination: String) -> bool:
		return writable and super._backup(source, destination)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Slot failure: ", message)


func _fixture(data: Dictionary) -> void:
	var fields: Dictionary = JSON.parse_string(JSON.stringify(data))
	fields["checksum"] = JSON.stringify(fields).sha256_text()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(fields))
	file.close()


func _blank() -> Dictionary:
	return {"started": false, "level": 0, "record": {}, "retired": {}, "session": {},
			"progression_version": Store.PROGRESSION_VERSION, "passage": 0, "seen": 0, "reopen": {}, "achievements": {}}


func _init() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use the isolated native check runner.")
		quit(1)
		return
	store.directory = "user://profiles/slots-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(store.directory)
	path = store.directory.path_join(Store.PROGRESS)
	_test_empty()
	_test_hundred_format()
	_test_migration()
	_test_level_upgrades()
	_test_transactions()
	_test_interrupted()
	_test_damage()
	print("Slot checks %d, failures %d" % [checks, failures])
	if failures == 0:
		print("SLOT CHECK PASSED")
	quit(1 if failures else 0)


func _test_empty() -> void:
	var current: Dictionary = _blank()
	check(store.read(Store.PROGRESS).is_empty(), "unexpected profile")
	for i: int in Store.SLOT_COUNT:
		check(store.slot_data(i, current).is_empty(), "blank slot shown as occupied")
		check(store.switch_slot(i, current).is_empty(), "empty slot loaded as a save")
	check(not FileAccess.file_exists(path), "inspection created a save")
	var fresh: Dictionary = store.switch_slot(2, current, true)
	check(fresh.get("started", false) and store.active_slot == 2, "start in third slot")
	current.merge(fresh, true)
	check(store.slot_data(0, current).is_empty(), "settings-only slot counts as started")
	check(store.slot_data(2, current).get("level") == 0, "new game not at first stage")


func _test_hundred_format() -> void:
	var profile := _blank()
	profile.merge({"format": 6, "progression_version": 4, "level": 99, "started": true,
			"passage": 11, "active_slot": 2, "other_slots": {}}, true)
	var dormant := store._snapshot(profile)
	profile.erase("reopen")
	dormant.erase("reopen")
	profile.erase("seen")
	dormant.erase("seen")
	profile.other_slots["0"] = dormant
	_fixture(profile)
	check(store.read(Store.PROGRESS) == JSON.parse_string(JSON.stringify(profile)) and store.active_slot == 2, "100-level save not readable")
	dormant.passage = 12
	check(not store._valid_progress(profile), "new passage range accepted in legacy slot")
	dormant.passage = 11
	profile.format = Store.VERSION
	check(not store._valid_progress(profile), "new format accepted old positions")
	profile.progression_version = Store.PROGRESSION_VERSION
	profile["seen"] = 0
	profile["reopen"] = {}
	check(not store._valid_progress(profile), "accepted mixed slot revisions")
	dormant.progression_version = Store.PROGRESSION_VERSION
	dormant.passage = Store.ISLAND_AND_FINALE_MASK
	check(not store._valid_progress(profile), "missing dormant story flags")
	dormant["seen"] = Store.ISLAND_AND_FINALE_MASK
	check(not store._valid_progress(profile), "missing dormant trail access")
	dormant["reopen"] = {"48": 1}
	check(not store._valid_progress(profile), "malformed dormant trail access")
	dormant["reopen"] = {"48": true}
	check(store._valid_progress(profile), "all transferred passage flags rejected")
	dormant.seen = Store.STORY_MASK + 1
	check(not store._valid_progress(profile), "unknown story flags accepted")
	dormant.seen = Store.STORY_MASK
	check(store._valid_progress(profile), "valid island scenes rejected")
	check(not store._valid_campaign_flags(dormant, 7), "unknown flags in legacy save accepted")
	profile.passage = Store.ISLAND_AND_FINALE_MASK + 1
	check(not store._valid_progress(profile), "unknown passage flags accepted")


func _test_migration() -> void:
	var old: Dictionary = _blank()
	old.erase("reopen")
	old.erase("passage")
	old.erase("seen")
	old.progression_version = 3
	old.merge({"format": 4, "started": true, "level": 12, "record": {"2": true, "9": true},
		"retired": {"58": true}, "session": {"level": 12, "moves": "RQ", "layout": "legacy"},
		"achievements": {"FIRST_CLEAR": true}}, true)
	old = JSON.parse_string(JSON.stringify(old))
	_fixture(old)
	var current: Dictionary = store.read(Store.PROGRESS)
	check(current == old and store.active_slot == 0, "single-slot upgrade")
	check(store.slot_data(2, current).is_empty(), "old account inherited dormant slots")
	current["reopen"] = {"48": true}
	current["passage"] = 0
	current["seen"] = 1
	current.progression_version = Store.PROGRESSION_VERSION
	current["lang"] = "en"
	var fresh: Dictionary = store.switch_slot(1, current, true)
	check(fresh.get("level") == 0 and fresh["record"].is_empty() and fresh["session"] == {"arrival": true} and fresh["seen"] == 0, "inherited checkpoint or story")
	check(fresh.get("reopen") == {}, "new game inherited a trail")
	check(not fresh.has("achievements") and not fresh.has("lang"), "account data in slot")
	current.merge(fresh, true)
	current["achievements"]["SHADOW"] = true
	current["level"] = 3
	current["record"]["1"] = true
	current["session"] = {"level": 3, "moves": "E", "layout": "slot2"}
	check(store.write(Store.PROGRESS, current), "failed to update second slot")
	var raw: Dictionary = store.read(Store.PROGRESS)
	check(raw["format"] == Store.VERSION and not raw.has("lang"), "format or preferences")
	check(raw["achievements"] == {"FIRST_CLEAR": true, "SHADOW": true}, "lost achievements")
	var snapshot: Dictionary = store.slot_data(0, raw)
	check(snapshot["seen"] == 1 and snapshot["reopen"] == {"48": true} and snapshot["retired"] == old["retired"] and snapshot["session"] == old["session"], "lost old checkpoint")
	snapshot["record"].clear()
	raw["other_slots"]["0"]["session"].clear()
	snapshot = store.slot_data(0, current)
	check(snapshot["record"] == old["record"] and snapshot["session"] == old["session"], "leaked snapshot reference")


func _check_layout(current: Dictionary, former: Dictionary, moves: String, expected: String = "") -> void:
	var index := int(current.id)
	if expected.is_empty():
		expected = moves
	var session := {"level": index, "layout": Store.signature(former), "moves": moves}
	var upgrade: Dictionary = Store.CHECKPOINT_UPGRADES[int(current.previous_id)]
	check(session.layout in upgrade.old and Store.signature(current) == upgrade.current, "unexpected layouts L%d" % (index + 1))
	var restored := Store.restore(index, current, session)
	check(restored.get("state") == PuzzleEngine.replay(current, expected).state and not restored.has("truncated"),
			"compatible replay discarded L%d" % (index + 1))
	if not restored.is_empty():
		var updated := Store.checkpoint(index, current, restored.history)
		check(updated.layout == upgrade.current and updated.moves == expected
				and Store.restore(index, current, updated) == restored, "migration round trip L%d" % (index + 1))
	session.layout = "unknown".sha256_text()
	check(Store.restore(index, current, session).is_empty(), "unknown layout accepted L%d" % (index + 1))


# The last saved move on earlier boards. New starts may require
# a different first step to rejoin the exact board-local path.
func _test_surface_upgrades(levels: Dictionary) -> void:
	var retained := {
		3: ["RQQ"],
		15: ["UULDRDLL"],
		17: ["UQRURRRDL"],
		18: ["RDDRRRURURRULDDLLDDRULLLLUUR"],
		50: ["LLLLURQ", "RRDLLLLURQ"],
		55: ["URRRRULLQQ", "LLLDURRRRULLQQ"],
		54: ["RRULDLULUQQRE"],
		20: ["UURDLDQ"],
		12: ["RUUU", "ULLUUU"],
		30: ["URRULDLUUU"],
		7: ["URDDRRRURUUUL"],
		47: ["QRLLDRREQRLLLURUUURRRL"],
		44: ["UUULULRURRDLDR"],
		48: ["LUURLLDQQRDDUULLLURR"],
		60: ["URRQURULL"],
		61: ["LLRDDLLEURR", "DLLRDDLLEURR"],
		65: ["RDEDQDRDDDL", "DEDQDRDDDL"],
		63: ["UURRQUDEEULUR"],
		67: ["ULLLQQLDUULDD", "UURLLLQQLDUULDD"],
		68: ["DLQQLQLLLDDRRRLR", "LQQLQLLLDDRRRLR"],
		69: ["UUUERQQURLLRDRULL", "LUUUERQQURLLRDRULL"],
		79: ["RDRRURQUUURRULLULDULD"],
	}
	check(retained.size() == Store.SURFACE_UPGRADES.size(), "missing compatible checkpoint case")
	for key: int in retained:
		var level: Dictionary = levels[key]
		var idx := int(level.id)
		var revision: Dictionary = Store.SURFACE_UPGRADES[key]
		var expected: String = retained[key].back()
		var prior := {"level": idx, "layout": revision.from, "moves": retained[key][0]}
		var restored := Store.restore(idx, level, prior)
		var where := "previous layout slot %d" % idx
		check(not restored.has("truncated") and restored.get("state") == PuzzleEngine.replay(level, expected).state,
				where + " failed to rejoin the saved path")
		if not restored.is_empty():
			if idx == 3:
				check(restored.state.worlds[0].c[22] <= 0 and restored.state.worlds[0].z[22] == 1,
						"old RQQ restored a retired fire")
			var saved := Store.checkpoint(idx, level, restored.history)
			check(saved.layout == revision.current and saved.moves == expected and Store.restore(idx, level, saved) == restored,
					where + " verification or undo failed")
		check(prior.moves == retained[key][0] and prior.layout == revision.from,
				where + " modified the old session")
		prior.moves = ""
		check(Store.restore(idx, level, prior).get("state") == PuzzleEngine.initial(level),
				where + " inserted a move before the first input")
	# The old return walk would now push a fire from the wrong height.
	# Preserve all valid inputs and expose the existing partial-restore notice.
	var on_ice: Dictionary = Store.restore(25, levels[17], {
		"level": 25, "layout": Store.SURFACE_UPGRADES[17].from, "moves": "UQRURRRDLDLLU"
	})
	check(on_ice.get("truncated", false) and on_ice.history.size() == 9
			and on_ice.state == PuzzleEngine.replay(levels[17], "UQRURRRDL").state,
			"Return Line lost the replayable part of a previous save")
	# The later Return Line has a different start layout. Players who
	# committed to the north bank can continue via the new west platform.
	var north := Store.restore(25, levels[17], {"level": 25, "moves": "REEU",
			"layout": "8a0bdd4ac7c37f903d89563a0d9c3c1d07f051debae3e463c2141a3f1f2aa1ce"})
	check(north.get("state") == PuzzleEngine.replay(levels[17], "REEU").state
			and north.history.size() == 4 and north.history.back()._command == "U"
			and north.history.back().worlds == PuzzleEngine.replay(levels[17], "REE").state.worlds,
			"Return Line lost the north-bank position or undo stack")
	# The old penultimate move on Pressure Drop now clears the board.
	# Loading that save must leave the final input and the award to the player.
	var near_clear: Dictionary = Store.restore(3, levels[3], {
		"level": 3, "layout": Store.SURFACE_UPGRADES[3].from, "moves": "RRQDRUQ"
	})
	check(near_clear.get("truncated", false) and near_clear.history.size() == 6
			and near_clear.state == PuzzleEngine.replay(levels[3], "RRQDRU").state
			and PuzzleEngine.remaining(near_clear.state) > 0, "L04 auto-cleared on load or lost a valid move")
	# The former eastern flame was moved, but the player must still be
	# able to walk across its original tile after the long shadow hits.
	var eastern_walk := Store.restore(3, levels[3], {"level": 3, "moves": "RRURRQR",
			"layout": "0457e44baad1489985892753aa5d4695292a6bd64b2f098ef8351d0f224de701"})
	check(eastern_walk.get("state") == PuzzleEngine.replay(levels[3], "RRURRQR").state
			and eastern_walk.history.size() == 7 and eastern_walk.state.worlds[0].p == 25
			and eastern_walk.history.back().worlds[0].p == 24, "L04 lost the east bank or its undo step")
	# Changed geometry. An old move may still appear valid on a new board.
	# Even a former single-landing memory cannot carry a mark into L05.
	var replaced := {
		41: ["e791bbf4d080718606df0690b9fa16ec49271e005202ccbc2311c30266db3418", "UURDRRRRR"],
		76: ["00c279da615e20a44e82d4182e80a6ba68c8c0d920e8e9b19ae5cb642c0c9f80", "LURRRDDRUULDL"],
		53: ["86b6384902a5c710b1a062c60fdf731f13bd06fba83886b816076078552a8dae", "URDLLURRLDDU"],
		5: ["f7a67506aa58d074e732176eee31211bd3ba794dd6199db14037bf070d4ff321", "URRRRU"],
		42: ["525983c563cc19baa13b3dfd481d97e425465e50467ffacd1f07955a2a3b69f7", "RURRUULLU"],
		43: ["f57ebf447bc9e2d3e42e7d0af82e2ae8fdef6b06ea5e5581f796f2f1b6cc1d0a", "UURUUULDD"],
		38: ["d386f990aa78b1a65eb163053fde104ff2c37725afbe721e14584a1bfc5b0119", "UUURURRRDL"],
		39: ["41c9a030e529b4a053ba9e9c1c80c14c9596136e7453999419f5ca2655da0caa", "RRUUULLULLLLDLRRR"],
		49: ["19e1bd9308276df48747bf5abc1243a7ce03a64bc214f76062afe470491cc314", "DDDLLDUUEQURUURDRRRDDDLU"],
		4: ["d4b3beccf98a1ba136e8c07739d54312f9786a35c22917a872e1e05dec1cbfc2", "LLLLDDRR"],
		62: ["fc698d5dbbab0a04c7f004a5833038586c5f0f63830a60774663201a3ca52c47", "UULLDEUULUR"],
		11: ["1299bffa64b95e9a6e9dbebffb42b1709b960479313597349ec327a94005279b", "DRURRR"],
		12: ["25673d441197714a66e65db9c9ac662a598543ed89ab85d28ecfbdcc92c1dd69", "RUUULUR"],
	}
	var old_scan := {"level": 37, "layout": "4408ed5cc2968e799651aee1d3594786e960c7aae13b341b201da62c6467fcb6", "moves": "ULUUULRRRRR"}
	check(Store.restore(37, levels[43], old_scan).is_empty(), "obsolete scanner restored at its new chart position")
	for key: int in replaced:
		var level: Dictionary = levels[key]
		var idx := int(level.id)
		var session := {"level": idx, "layout": replaced[key][0], "moves": replaced[key][1], "single_landing": true}
		check(Store.restore(idx, level, session).is_empty(), "unrelated checkpoint reached slot %d" % idx)
		session.layout = Store.signature(level)
		session.moves = String(level.solution).left(-1)
		var fresh := Store.restore(idx, level, session)
		check(fresh.get("state") == PuzzleEngine.replay(level, session.moves).state,
				"new board lost its own progress in slot %d" % idx)
		if idx == 4:
			check(fresh.state.worlds[0].trace.is_empty() and PuzzleEngine.remaining(fresh.state) == 1,
					"L05 resumed with a retained shadow")


func _check_resized_deck(before: Dictionary, board: Dictionary) -> void:
	var idx := int(before.id)
	var label := ("main" if before.has("previous_id") else "outer") + " %d" % idx
	check(board.id == idx and board.island == before.island and board.get("previous_id") == before.get("previous_id"),
			label + " moved between save slots")
	var old_layout := Store.signature(before)
	var changed := Store.signature(board) != old_layout
	var pending := {"level": idx, "layout": old_layout, "moves": "", "single_landing": true, "overflight": true}
	if changed and not board.has("prior_layout"):
		check(Store.restore(idx, board, pending).is_empty(), label + " accepted a replaced board")
		return
	check(board.get("prior_layout", old_layout) == old_layout, label + " obsolete migration fingerprint")
	check(Store.restore(idx, board, pending).get("state") == PuzzleEngine.initial(board),
			label + " empty save inserted a move")
	# The old penultimate turn is a real checkpoint. Predict the last legal
	# pre-win position independently, then check that undo survives a resave.
	pending.moves = String(before.solution).left(-1)
	var expected: String = board.get("prior_approach", "") + pending.moves
	if changed and before.get("previous_id") == 79:
		expected = "UUDR" + pending.moves.substr(2)
	var full_length := expected.length()
	var end := PuzzleEngine.replay(board, expected)
	# The new starts on outer boards 91, 100, 101 and 106 can walk to
	# their previous launch cells without pushing or changing the light.
	if not before.has("previous_id") and idx in [28, 54, 58, 77]:
		var walk: String = board.get("prior_approach", "")
		var entry := PuzzleEngine.replay(board, walk)
		check(not walk.is_empty() and not entry.has("error") and entry.state.pushes == 0
				and PuzzleEngine.layout_key(entry.state) == PuzzleEngine.layout_key(PuzzleEngine.initial(board))
				and not end.has("error") and PuzzleEngine.remaining(end.state) > 0,
				label + " approach changed cargo or lost the old walk")
	while not expected.is_empty() and (end.has("error") or PuzzleEngine.remaining(end.state) == 0):
		expected = expected.left(-1)
		end = PuzzleEngine.replay(board, expected)
	var result := Store.restore(idx, board, pending)
	if expected.is_empty():
		check(result.is_empty(), label + " skipped an invalid first step")
		return
	var shortened := expected.length() < full_length
	check(result.get("state") == end.state and result.get("truncated", false) == shortened,
			label + " wrong legal prefix")
	if not result.is_empty():
		var saved := Store.checkpoint(idx, board, result.history)
		result.erase("truncated")
		check(saved.moves == expected and saved.layout == Store.signature(board)
				and Store.restore(idx, board, saved) == result, label + " lost undo on resave")
	pending.layout = "unknown".sha256_text()
	check(Store.restore(idx, board, pending).is_empty(), label + " accepted an unrelated checkpoint")


func _test_level_upgrades() -> void:
	# Historical migration cases below edit specific rows and tile indices.
	# Pin their destinations and test the transition to today's decks separately.
	var prior_book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/checkpoints_1_6_22.json"))
	var current_main: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	var current_outer: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/moonrise.json"))
	check(prior_book.main.size() == current_main.size() and prior_book.outer.size() == current_outer.size(),
			"missing checkpoint fixtures")
	var levels := {}
	for entry: Dictionary in prior_book.main:
		_check_resized_deck(entry, current_main[int(entry.id)])
		levels[int(entry.previous_id)] = entry
	for entry: Dictionary in prior_book.outer:
		_check_resized_deck(entry, current_outer[str(int(entry.id))])
	# The itinerary is unchanged, but these five layouts were reauthored.
	# Test both sides of the boundary before replaying older migrations.
	var demo_167 := {
		1: {
			"map": ["#...B..", "11#....", "##.1..#", "##.@..#", "##....#"],
			"relief": ["0111111", "0000000", "0010000", "0010000", "0010000"], "solution": "URRUULLL", "id": 1, "island": 0, "has_relief": true, "previous_id": 1},
		4: {
			"map": ["...####", "...####", "...1.#B", "..@.###", "...11..", "...####"],
			"relief": ["0000000", "0000000", "0000002", "0000000", "0000000", "0000000"], "solution": "URDLDRRE", "id": 4, "island": 0, "has_relief": true, "previous_id": 4},
		41: {"id": 12, "island": 1, "previous_id": 41,
			"map": ["#..#111#", "..@.####", "...#####", "..B.G###", "#..#.##1", "#..#..11", "#####.##"], "solution": "DLDRRRURDDDE",
			"relief": ["00003330", "00000000", "00000000", "00000000", "00000002", "00000022", "00000000"], "inside": ["...", "...", "#.#"], "door": "LD", "drive": true, "has_relief": true, "light": "window"},
		45: {"id": 13, "island": 1, "previous_id": 45,
			"map": ["###..###", "11..####", "1#..##11", "##.G...1", "##.@...#", "##...###"], "solution": "ULUUUDDLRRQRDRQQ",
			"relief": ["00022000", "33220000", "30110033", "00110003", "00110220", "00000000"], "inside": [".##", "..#", ".B."], "door": "D", "drive": true, "has_relief": true, "light": "window"},
		67: {"id": 59, "island": 6, "previous_id": 67,
			"map": ["...####", ".1.=###", "..1####", "...B#=#", "..#####", "###=...", "####...", "####.@.", "####..."], "solution": "UULLQQLDUULDDQ",
			"relief": ["0100000", "0110000", "0110000", "0112000", "0000000", "0000000", "0000000", "0000000", "0000000"], "has_relief": true, "light": "ferry"},
	}
	for key: int in demo_167:
		var prior: Dictionary = demo_167[key]
		var current: Dictionary = levels[key]
		var old := {"level": prior.id, "layout": Store.signature(prior), "moves": prior.solution.left(-1)}
		check(current.id == prior.id and current.island == prior.island, "Lamp moved between editions")
		check(not Store.restore(prior.id, prior, old).is_empty() and Store.restore(current.id, current, old).is_empty(),
				"Unrelated move log carried forward at %d" % prior.id)
		var route: String = current.solution.left(-1)
		var session := {"level": current.id, "layout": Store.signature(current), "moves": route}
		var resume := Store.restore(current.id, current, session)
		check(resume.get("state") == PuzzleEngine.replay(current, route).state and resume.history.size() == route.length(),
				"New checkpoint failed at %d" % current.id)
		levels[key] = prior
	# An old command sequence must never run against a new shape. Restore
	# the v1.6.6 boards locally for migration tests that target that version.
	var prior_boards := {
		45: {"id": 13, "island": 1, "previous_id": 45,
			"map": ["11####", "1#..##", "#.G.##", "#.@#1#", "##.#11"], "solution": "URDULLUUUEUUQQ",
			"relief": ["220000", "200100", "010100", "010020", "000022"], "inside": ["..#", ".#.", ".B.", "...", "#.."], "door": "LRD", "drive": true, "has_relief": true, "light": "window"},
		37: {"id": 14, "island": 1, "previous_id": 37,
			"map": ["##.##", "#..#B", "#..##", ".@G##", "#..##"], "solution": "RRUUUUDRRRDE",
			"relief": ["00000", "00002", "00000", "00000", "00000"], "inside": ["#.###", "#....", "1...1", "#.11.", "##11#"], "door": "LR", "has_relief": true, "light": "window", "drive": true},
		46: {"id": 15, "island": 1, "previous_id": 46,
			"map": ["###1##", "#...1#", "#.#..1", "##.G@.", "###..#"], "solution": "LDRDLLUUURULDLU",
			"relief": ["000000", "000030", "000000", "000000", "000000"], "inside": ["#..##", "#.B..", "...1."], "door": "RUL", "drive": true, "has_relief": true, "light": "window"},
		33: {"id": 16, "island": 1, "previous_id": 33,
			"map": ["#1111#", "..1###", ".1G1#1", "#.@#11", "#..###"], "solution": "UUULUURDRRDEELL",
			"relief": ["000220", "000000", "020002", "000022", "000000"], "inside": ["..#", ".B.", "..1", "1.#", "#.#"], "door": "RDL", "has_relief": true, "light": "window"},
		34: {"id": 17, "island": 1, "previous_id": 34,
			"map": ["###1.", "###G.", "##.@.", "###..", "###..", "###..", "#B#.."], "solution": "URULLRDDDRDDDDLQ",
			"relief": ["00011", "00012", "00010", "00000", "00000", "00000", "03000"], "inside": ["...1.", "...1.", "11.1."], "door": "ULR", "has_relief": true, "light": "window", "drive": true},
		16: {"id": 24, "island": 2, "previous_id": 16,
			"map": ["###....", "###..1.", "####...", "###B#=#", "...#...", ".@.=...", "#..#..#"], "solution": "RRRURQUURULLQ",
			"relief": ["0000000", "0000000", "0000000", "0002000", "0000000", "0000000", "0000000"], "has_relief": true},
		21: {"id": 28, "island": 3, "previous_id": 21,
			"map": ["##..####..#", "#B..###.1..", ".O..###....", ".@..###.O##", "#..####..##"], "solution": "UURUULDD",
			"relief": ["00000000000", "01000000000", "00000000000", "00000000000", "00000000000"], "has_relief": true},
		42: {"id": 36, "island": 4, "previous_id": 42,
			"map": ["##1####", "#.....#", "#....1#", "#.G..##", "#.@..##", "##..###"], "solution": "URRULUURRE",
			"relief": ["0020000", "0000000", "0000020", "0000000", "0000000", "0000000"], "inside": ["..#..", "...B.", "....."], "door": "D", "has_relief": true, "light": "window"},
		43: {"id": 37, "island": 4, "previous_id": 43,
			"map": ["####.B##", "###..###", "#.1...##", "#.G..###", "##@..###", "#...####"], "solution": "ULURRURDLDRR",
			"relief": ["00000200", "00000000", "00000000", "01000000", "00000000", "00000000"], "inside": ["..#", "...", "..#"], "door": "UR", "has_relief": true, "light": "window"},
		38: {"id": 38, "island": 4, "previous_id": 38,
			"map": ["##.B###", "#..#..#", "#.G...#", "#..#1.#", "#.@...#", "##..###"], "solution": "ULURRLDDRRUULL",
			"relief": ["0002000", "0000000", "0000000", "0000000", "0000000", "0000000"], "inside": ["#..", "1..", "..."], "door": "D", "has_relief": true, "light": "window"},
		47: {"id": 39, "island": 4, "previous_id": 47,
			"map": ["#..1O#", "#..1..", "#..1#.", ".@B.##", "..G...", "###.1O", "###1..", "###..#"], "solution": "RUUURRLULLDRD",
			"relief": ["022320", "022322", "022302", "122200", "000000", "000000", "000000", "000000"], "inside": ["...", ".1.", "..."], "door": "R", "has_relief": true, "light": "window"},
		39: {"id": 40, "island": 4, "previous_id": 39,
			"map": ["##.B..#", "#..#..#", "#.G...#", "#.....#", "#..@..#", "##...##"], "solution": "UULULLLLDRRRR",
			"relief": ["0002000", "0000000", "0000000", "0000000", "0000000", "0000000"], "inside": [".....", ".1I..", "#.#.."], "door": "R", "has_relief": true, "light": "window"},
		76: {"door": "ULR", "has_relief": true, "id": 41, "inside": ["...", "1.1", ".1.", "#.#", "#.#"], "island": 4, "light": "window",
			"map": ["###B###", "#1###1#", "#11.11#", "#.#.###", ".@#.###", "..#.###", "#G..###"], "previous_id": 76,
			"relief": ["0002000", "0000000", "0000000", "0000000", "0000000", "0000000", "0000000"], "solution": "DDLDURRDURRUUUU"},
		44: {"id": 42, "island": 4, "previous_id": 44,
			"map": ["###11##", "###1###", "#######", "#O..#11", "#####11", "OG..###", ".@..###"], "solution": "UUULULRURRDLDRE",
			"relief": ["0002200", "0002000", "0000000", "0000022", "0000022", "0000000", "0000000"], "inside": ["..1", ".B.", "...", "#..", "#.#"], "door": "DR", "drive": true, "has_relief": true, "light": "window"},
		48: {"id": 43, "island": 4, "previous_id": 48,
			"map": ["##..11", "##O.##", "######", "#..1##", "OG@1..", "#...##"], "solution": "LURLLEUDRDDUULLLURRR",
			"relief": ["000000", "000000", "000000", "000000", "000100", "000000"], "inside": ["...", ".B.", "#.."], "door": "RUL", "drive": true, "has_relief": true, "light": "window"},
		49: {"id": 44, "island": 4, "previous_id": 49,
			"map": ["#...##", "#.@...", "#.G##.", "...111", "I###.O", "I###.#", "1#####", ".O####"], "solution": "DRRDLULDDUUURRRDEDDLU",
			"relief": ["022200", "022222", "022002", "002333", "000022", "100020", "200000", "220000"], "inside": [".....", "...B.", "....."], "door": "UD", "drive": true, "has_relief": true, "light": "window"},
		61: {"id": 55, "island": 6, "previous_id": 61,
			"map": ["..##...", "...#.@.", "=#.B...", "##.#.1.", "##=....", "###...#"], "solution": "DLLRDDLLEURRD",
			"relief": ["1100211", "1220211", "0022221", "0000131", "0000000", "0000000"], "has_relief": true, "light": "ferry"},
		80: {"id": 63, "island": 7, "previous_id": 80,
			"map": ["#.###111#", "...1...1#", ".@!.B..##", "...1...##", "#.##1..##"], "solution": "RRURDLDRDRUUE",
			"relief": ["000000000", "000010020", "000010000", "000010000", "000000000"], "has_relief": true},
		81: {"id": 64, "island": 7, "previous_id": 81,
			"map": ["#.1##111", "...B#...", "...##.1.", ".!.=....", ".@.#..##", "...#..##"], "solution": "UULURRDDRRRRURULQ",
			"relief": ["00000000", "00030000", "00000000", "00000000", "00000000", "00000000"], "has_relief": true},
		82: {"id": 65, "island": 7, "previous_id": 82,
			"map": ["#######11", "#####1##1", "#.O.O.B.1", "....!###1", "...@..###", "#....####"], "solution": "RULLLURLRRLRRE",
			"relief": ["000000011", "000000001", "000001001", "000000001", "000000000", "000000000"], "has_relief": true},
		85: {"id": 66, "island": 7, "previous_id": 85,
			"map": ["##..##11#", "#.!.###11", ".II@.##O1", "....O###1", "#.1...###", "#..B#####", "##..#####"], "solution": "UULDDDLDDRDRUQULUR",
			"relief": ["000000000", "000000000", "000000000", "001100000", "001000000", "000000000", "000000000"], "has_relief": true},
		83: {"id": 68, "island": 7, "previous_id": 83,
			"map": [".B#######", "...###..#", "#.###...#", "####M..!.", "###......", "###.@1.1.", "###..#1.#"], "solution": "UURURRDDDULLLDRRURQD",
			"relief": ["000000000", "000000000", "000000000", "000000000", "000000202", "000000111", "000000100"], "has_relief": true},
		88: {"id": 70, "island": 7, "previous_id": 88,
			"map": ["#1###", "1O###", "1####", "#####", "#.O..", ".!.I.", "#.B.1", "##@..", "##.##"], "solution": "URUUQQLUDLDURUDDLDRDRQUURUL",
			"relief": ["00000", "00000", "00000", "00000", "00000", "00100", "01101", "00100", "00000"], "has_relief": true},
		89: {"id": 71, "island": 7, "previous_id": 89,
			"map": ["##..#1#", "#..II.1", "...##..", "##..B..", "##.@!1#"], "solution": "RLURLLUURRRDRDQQLLLDLUULURQ",
			"relief": ["0000000", "0000001", "0000000", "0001000", "0000020"], "has_relief": true},
		90: {"id": 72, "island": 8, "previous_id": 90,
			"map": ["#...##1..", "..I.#...1", "....#.@#.", ".II.M#I1.", ".##.#.B..", "#1..#1I.#", "##..#..##"], "solution": "DQDLDDRUUUULURQ",
			"relief": ["000000000", "000000000", "000000000", "000000020", "000000000", "000000000", "000000000"], "has_relief": true, "moon": [51.0]},
		95: {"id": 75, "island": 8, "previous_id": 95,
			"map": ["##..#..##", "1..III..1", "#.I...I.#", "#...B...#", "#.I.@.I.#", "#..III..1", "##..#..##"], "solution": "UURULDLLLUQRRRRURQQDDD",
			"relief": ["000000000", "200000002", "000000000", "000000000", "000000000", "000000002", "000000000"], "has_relief": true},
		93: {"id": 76, "island": 8, "previous_id": 93,
			"map": ["###..1#", "#..II..", "11IB#@.", ".#.III.", "..I..I1", "#..#..#"], "solution": "ULLDDLDRERDRUUQURULLLQL",
			"relief": ["0000020", "0000000", "1000000", "0000000", "0000002", "0000000"], "has_relief": true, "moon": [10.0, 11.0, 16.0, 24.0, 25.0, 26.0, 30.0, 33.0]},
		96: {"id": 77, "island": 8, "previous_id": 96,
			"map": ["#..######", "..1.#####", "..II#O###", "#..##I#.#", "#..##I#OB", "..1II.##.", "#..@..###"], "solution": "LLURRRDRULLLUUURULULDLDRQ",
			"relief": ["022000000", "222200000", "222200000", "022000000", "011000000", "000000000", "000000000"], "has_relief": true},
	}
	for key: int in prior_boards:
		var board: Dictionary = levels[key]
		var former: Dictionary = prior_boards[key]
		check(board.id == former.id and board.island == former.island,
				"changed the progress index or island for L%d" % (former.id + 1))
		var saved := {"level": former.id, "layout": Store.signature(former), "moves": "Q"}
		check(Store.restore(board.id, board, saved).is_empty(), "accepted an old board at L%d" % (board.id + 1))
		saved.moves = String(former.solution).left(-1)
		check(not Store.restore(former.id, former, saved).is_empty() and Store.restore(board.id, board, saved).is_empty(),
				"misidentified the previous checkpoint at L%d" % (board.id + 1))
		saved.layout = Store.signature(board)
		saved.moves = String(board.solution).left(-1)
		var resume := Store.restore(board.id, board, saved)
		check(resume.get("state") == PuzzleEngine.replay(board, saved.moves).state
				and resume.history.size() == saved.moves.length(), "lost the new undo log at L%d" % (board.id + 1))
		levels[key] = prior_boards[key]
	var low_court: Dictionary = levels[32]
	var old_court := {"level": low_court.id, "layout": Store.signature(low_court), "moves": "URUUUUURRLDD"}
	var playable := Store.restore(low_court.id, low_court, old_court)
	check(playable.get("truncated", false) and playable.history.size() == old_court.moves.length() - 1
			and PuzzleEngine.remaining(playable.state) > 0, "L12 old court light lost the playable prefix")
	var updated := Store.checkpoint(low_court.id, low_court, playable.history)
	check(not Store.restore(low_court.id, low_court, updated).has("truncated"), "court save cannot resume")
	updated.moves = old_court.moves
	check(Store.restore(low_court.id, low_court, updated).is_empty(), "completed current court save accepted")
	var moon: Dictionary = levels[50]
	var snapshot := {"level": moon.id, "layout": Store.signature(moon), "moves": "ULLDRQ"}
	var held := Store.restore(moon.id, moon, snapshot)
	check(held.state.worlds[0].trace == [31] and held.history.back().worlds[0].trace.is_empty(),
			"L46 loading retained light under a beam or changed the prior step")
	var trace_checkpoint := Store.checkpoint(moon.id, moon, held.history)
	check(Store.restore(moon.id, moon, trace_checkpoint) == held, "L46 single footprint did not round trip")
	# A pre-update checkpoint with the old two-cell rule is re-simulated.
	snapshot.full_footprint = true
	check(Store.restore(moon.id, moon, snapshot) == held, "L46 old two-tile footprint returned")
	var tides: Dictionary = levels[57]
	var old_walk: Dictionary = {"level": tides.id, "layout": Store.signature(tides), "moves": tides.solution, "full_footprint": true}
	var safe: Dictionary = Store.restore(tides.id, tides, old_walk)
	check(safe.get("truncated", false) and safe.history.size() == old_walk.moves.length() - 1
			and PuzzleEngine.remaining(safe.state) > 0, "L52 old save auto-won or lost the valid prefix")
	old_walk.single_landing = true
	check(Store.restore(tides.id, tides, old_walk).is_empty(), "L52 accepted a completed current save")
	# The new L53 has no shared geometry with either version of Parting Tides.
	for layout: String in ["59380c47cdbcc3f8e29f2353fbeb51057f81e3df6031eaa5e798fd770f3e0af3",
			"8ea687efb6f2ffc2cbe82e7644905d8fbd61b357b1fbbbdaabc98260d0a34b18"]:
		var old := {"level": levels[58].id, "layout": layout, "moves": "RRRDRDRURLDDDULL"}
		check(Store.restore(old.level, levels[58], old).is_empty(), "unrelated move log replayed on L53")
	# L54 and L75 add the delayed drop to the previous board. Replaying
	# restores its queued direction as well as the cat and any undo history.
	var echo_walks := {
		59: ["88ec388a5b808e78a8cc0413f80be3d873b60edd020f9c681fdf0ba708426455", "LLUUDRRULLDRRDDDDURQ"],
		92: ["13649c4c1702c17c9f8adb304bb6466eca04e2d0cd3b1480a85f88cee830007d", "UQRRDRDDLLDLUUEULU"]
	}
	for previous: int in echo_walks:
		var level: Dictionary = levels[previous]
		var saved := {"level": level.id, "layout": echo_walks[previous][0], "moves": echo_walks[previous][1]}
		var resumed := Store.restore(level.id, level, saved)
		check(resumed.get("state") == PuzzleEngine.replay(level, saved.moves).state
				and resumed.state.worlds[0].echo >= 0 and resumed.history.size() == saved.moves.length(),
				"echo upgrade lost move history L%d" % (level.id + 1))
	_test_surface_upgrades(levels)
	# Pin the older compatibility tests to their actual 1.6.3 destinations.
	# Keep these fixtures separate from the current levels above.
	var new_starts := {50: levels[50].duplicate(true), 55: levels[55].duplicate(true)}
	levels[50].map = ["###..##", "#.....#", "#.B...#", "#....@#", "#...1.#", "##...##"]
	levels[50].solution = "LLLLURE"
	levels[55].map = ["##1...##", "##..IB.#", "##.....#", "#1@....#", "##....##", "###1####"]
	levels[55].solution = "URRRRULLQQL"
	# The cat can rejoin the old start before any move, even a turn.
	# Check the full old undo stack, including the tile holding the drop.
	for key: int in new_starts:
		var before: Dictionary = levels[key]
		for path: String in ["Q", String(before.solution).left(-1)]:
			var session := {"level": before.id, "layout": Store.signature(before), "moves": path, "single_landing": true}
			var prior := Store.restore(before.id, before, session)
			var resumed := Store.restore(before.id, new_starts[key], session)
			var tag := "L%d %s" % [int(before.id) + 1, path]
			check(not prior.is_empty() and not resumed.is_empty() and not resumed.has("truncated")
					and prior.turn == resumed.turn and PuzzleEngine.position_key(prior.state) == PuzzleEngine.position_key(resumed.state),
					"memory board diverged after moving the start " + tag)
			for n in range(-path.length(), 0):
				check(prior.history[n]._command == resumed.history[n]._command
						and PuzzleEngine.position_key(prior.history[n]) == PuzzleEngine.position_key(resumed.history[n]),
						"migrated undo stack " + tag)
	# The previous first-step substitution must run before the approach.
	var oldest := Store.restore(47, new_starts[55], {"level": 47, "moves": "UURRRULLQQ",
			"layout": Store.CHECKPOINT_UPGRADES[55].old.back()})
	check(oldest.get("state") == PuzzleEngine.replay(new_starts[55], "LLLDRURRRULLQQ").state,
			"L48 migrated earlier moves in the wrong order")
	levels[20] = {
		"id": 27, "previous_id": 20, "island": 3, "has_relief": true,
		"map": ["#####111#", "####11111", "....#1O1#", "...B#1#1#", "..@.O####", "....#####", "#...#####"],
		"relief": ["000002220", "000022222", "222202220", "222202000", "222220000", "122100000", "011000000"],
		"solution": "UURDLDQR",
	}
	levels[3] = {
		"id": 3, "previous_id": 3,
		"map": ["###111###", "##...1.##", "##..1..11", "#.@B..#11", "#......#1", "#......##", "##.....##"],
		"relief": ["000000000", "000110000", "001101000", "002222000", "001112000", "000000000", "000000000"],
		"solution": "RRQDRUQQ",
	}
	levels[41] = {
		"id": 12, "previous_id": 41,
		"map": ["#11##11", "##11#11", "..#####", ".G....#", "@....##", "...####"],
		"relief": ["0220022", "0022022", "0000000", "0000000", "0000000", "0000000"],
		"inside": ["..B..", ".#.#.", "..#.."],
		"drive": true,
		"door": "U",
		"light": "window",
		"solution": "UURDRRRRRR",
	}
	levels[76] = {
		"id": 41, "previous_id": 76,
		"map": ["###B###", "#.G...#", "#.@..1#", "#..#..#", "##...##"],
		"relief": ["0002000", "0000000", "0000000", "0000000", "0000000"],
		"inside": ["#.1", "..1", "..."],
		"door": "UD",
		"light": "window",
		"solution": "LURRRDDRUULDLL",
	}
	levels[47] = {
		"id": 39, "previous_id": 47,
		"map": ["#..1O#", "#..1..", "#..1#.", ".@B.##", "..G...", "###1#.", "###.1O", "###1#."],
		"relief": ["022320", "022322", "022302", "122200", "000000", "000000", "000000", "000000"],
		"inside": ["...", "...", "..."],
		"door": "R",
		"light": "shade",
		"solution": "QRLLDRREQRLLLURUUURRRLE",
	}
	levels[39] = {
		"id": 40, "previous_id": 39,
		"map": ["##.B.##", "#..G..#", "#..1#.#", "#.#.#.#", "##.@..#", "##...##"],
		"relief": ["0002000", "0000000", "0000000", "0000000", "0000000", "0000000"],
		"inside": [".....", ".1I..", "...##"],
		"door": "R",
		"light": "shade",
		"solution": "RRUUULLULLLLDLRRRR",
	}
	levels[49] = {
		"id": 44, "previous_id": 49,
		"map": ["#..###", "#.@...", "#.G##.", "1..111", ".###.O", "I###..", "1#..##", ".O..##"],
		"relief": ["012000", "002222", "002002", "002333", "000022", "100022", "202200", "222200"],
		"inside": ["...", ".B.", "..."],
		"drive": true,
		"door": "UD",
		"light": "shade",
		"solution": "DDDLLDUUEQURUURDRRRDDDLUE",
	}
	levels[67] = {
		"id": 59, "previous_id": 67,
		"map": ["...#####", ".1.=####", "..1#####", "...B#=##", "..######", "###=....", "####..@."],
		"relief": ["01000000", "01100000", "01100000", "01120000", "00000000", "00000000", "00000000"],
		"light": "ferry",
		"solution": "ULLLQQLDUULDDQ",
	}
	levels[79] = {
		"id": 62, "previous_id": 79,
		"map": ["##.....#", "##....1.", "##...I..", "####.1.#", "###B#=##", ".@.#...#", "...=...#"],
		"relief": ["00000000", "00000000", "00000000", "00000000", "00020000", "00000000", "00000000"],
		"solution": "RDRRURQUUURRULLULDULDQ",
	}
	_test_top_contact_upgrades(levels)
	_test_reoriented_layouts(levels)
	_test_first_surface_upgrades(levels)
	# New ice lessons keep the save slot and completion identity, but never
	# replay an old route on a different board. Chasing Light moved to L8.
	var ice: Dictionary = levels[11]
	var chase: Dictionary = levels[15]
	var ridge := {"id": chase.id, "previous_id": 15,
		"map": ["##.11#", "#....#", "#.B..1", "...@..", "...1.#", "#...##"],
		"relief": ["000000", "001110", "022210", "011120", "010220", "000000"]}
	check(Store.restore(ice.id, ice, {"level": ice.id, "layout": Store.signature(chase), "moves": "EUL"}).is_empty(),
			"L6 ice accepted a former Chasing Light checkpoint")
	check(Store.restore(chase.id, chase, {"level": chase.id, "layout": Store.signature(ridge), "moves": "RUQQL"}).is_empty(),
			"L8 accepted a former Ridge Lanterns checkpoint")
	for current: Dictionary in [ice, levels[12], chase]:
		var step := String(current.solution).left(2)
		var session := {"level": current.id, "layout": Store.signature(current), "moves": step}
		var restored := Store.restore(current.id, current, session)
		check(restored.get("state") == PuzzleEngine.replay(current, step).state, "new L%d restore" % (current.id + 1))
	# Keep the old layouts as fixtures for the earlier, compatible upgrades.
	levels[11] = chase.duplicate(true)
	levels[11].map[5] = "##..#..#"
	levels[11].relief = ["00022000", "02222220", "00122222", "00022222", "00001110", "00000000"]
	levels[11].previous_id = 11
	levels[11].id = ice.id
	levels[15] = ridge
	# Keep the completion slot for a redesigned puzzle, without replaying
	# unrelated moves on it. Use the former layouts for historical fixtures.
	var replaced := {
		4: {"id": 4, "previous_id": 4,
			"map": ["#....##", "..@..1#", ".B..#11", ".##1111", "....###", "#..####"],
			"relief": ["0111000", "2221010", "2222011", "1001111", "0000000", "0000000"]},
		14: {"id": 8, "previous_id": 14,
			"map": ["##1111.#", "#11..1..", "###1#...", "..B..#1#", ".@.....#", "#..#..##"],
			"relief": ["00222220", "02222221", "00020111", "12220020", "11111110", "01101100"]},
		35: {"id": 20, "previous_id": 35,
			"map": ["###B##.", "######I", "..####I", "...=1I.", ".@.##..", "...####"],
			"relief": ["0003000", "0000000", "0000000", "0000000", "0000000", "0000000"]},
		8: {"id": 22, "previous_id": 8,
			"map": ["##.@.##", "11.I1.#", "..III..", ".I1..I.", "#..B..#", "##..###"],
			"relief": ["0000000", "2000000", "0000000", "0000000", "0000000", "0000000"]},
		18: {"id": 26, "previous_id": 18,
			"map": ["####....", "..##1.1.", ".B.#.I..", "@.##....", "..=....#", "..##..##"],
			"relief": ["00000000", "22000000", "22200000", "11000000", "00000000", "00000000"]},
		23: {"id": 32, "previous_id": 23,
			"map": ["111.###", "1##1#11", "###O#11", "11..##1", "1#B.###", "11...##", "##O@.##"],
			"relief": ["0000000", "0002000", "0002000", "0012000", "0011000", "1111100", "0011100"]},
		61: {"id": 55, "previous_id": 61,
			"map": ["#....#", "..1...", ".....#", "##=#B#", "....##", ".@..##"],
			"relief": ["000000", "000000", "000000", "000020", "000000", "000000"]},
		68: {"id": 60, "previous_id": 68,
			"map": ["####....", "..##1.1.", ".B.#.I..", "@.##....", "..=....#", "..##..##"],
			"relief": ["00000000", "22000000", "22200000", "11000000", "00000000", "00000000"]},
		81: {"id": 64, "previous_id": 81,
			"map": ["####1111", "#####11#", "##..11B#", "#....###", "......##", ".!.@..##", "#....###"],
			"relief": ["00001111", "00000110", "00012130", "00000000", "00000000", "00000000", "00000000"]},
	}
	for previous: int in replaced:
		var current: Dictionary = levels[previous]
		var stale := {"level": current.id, "layout": Store.signature(replaced[previous]), "moves": "Q"}
		check(Store.restore(current.id, current, stale).is_empty(), "reused replaced layout L%d" % (current.id + 1))
		var prefix := String(current.solution).left(3)
		var fresh := {"level": current.id, "layout": Store.signature(current), "moves": prefix}
		check(Store.restore(current.id, current, fresh).get("state") == PuzzleEngine.replay(current, prefix).state,
				"new crossing checkpoint L%d" % (current.id + 1))
		levels[previous] = replaced[previous]
	# L11 changed both interiors and routes. A former exterior push
	# must never become a move inside the new court.
	var window: Dictionary = levels[40]
	var legacy_window: Dictionary = {"level": window.id, "layout": Store.CHECKPOINT_UPGRADES[40].current, "moves": "DRRUUL"}
	check(Store.restore(window.id, window, legacy_window).is_empty(), "L11 reused an unrelated exterior walk")
	var inner: Dictionary = {"level": window.id, "layout": Store.signature(window), "moves": "U"}
	check(Store.restore(window.id, window, inner).state.layer == 1, "L11 inner checkpoint")
	# Other expanded courts still accept their earlier solution prefixes.
	for previous: int in [30, 32, 41, 45, 37]:
		var court: Dictionary = levels[previous]
		var upgrade: Dictionary = Store.CHECKPOINT_UPGRADES[previous]
		var moves := String(court.solution).left(-1)
		var session := {"level": court.id, "layout": upgrade.old.back(), "moves": moves}
		var result := Store.restore(court.id, court, session)
		check(result.get("state") == PuzzleEngine.replay(court, moves).state and result.history.size() == moves.length(),
				"campaign court checkpoint L%d" % (court.id + 1))
	_test_shadow_upgrades(levels)
	# The previous meeting puzzle, followed by its earlier revisions.
	var prior := levels.duplicate(true)
	prior[4].map = ["##..111", "#...111", "#.1.1..", ".B..#..", ".@.....", "#.....#", "##..###"]
	prior[4].relief = ["0011111", "0000111", "0012100", "2222000", "1112000", "0100000", "0000000"]
	_check_layout(levels[4], prior[4], "LURRDRUE")
	# Reconstruct the layouts shipped before fixed-distance shadow landings.
	prior[4].map[2] = "##1.1.."
	_check_layout(levels[4], prior[4], "LURRDRUE")
	prior[4].map[3] = "..B.#.."
	prior[4].map[4] = "..@...."
	prior[4].relief[3] = "1222000"
	prior[4].map[0] = "##11111"
	prior[4].map[1] = "#...1.#"
	prior[4].relief[1] = "0000100"
	prior[11].map[1] = "...111.#"
	prior[11].map[3] = ".1.1..@."
	prior[11].map[4] = "#......#"
	prior[11].relief[1] = "00222220"
	prior[14].relief[2] = "00010111"
	prior[14].relief[3] = "11110020"
	prior[15].map[2] = "#..B.1"
	prior[15].relief[2] = "002220"
	prior[15].relief[3] = "011120"
	prior[15].relief[4] = "010110"
	prior[20].relief = ["000001110", "000011111", "222201110", "222201010", "222220000", "122100000", "011000000"]
	var saves := {4: "LUQQR", 11: "UULDRDLL", 14: "URRDR", 15: "RUQQL", 20: "UURDLD"}
	for index: int in saves:
		_check_layout(levels[index], prior[index], saves[index])

	# Include the earlier layouts and a bomb detonation in former level 82.
	var previous := {
		4: ["#.1.1..", "0112100", "LUQQR"],
		11: ["..B..1..", "01122222", "UULDRDLL"],
		81: ["##...1B#", "00011120", "ULLLDRRDRUUU"]
	}
	for index: int in previous:
		prior[index].map[2] = previous[index][0]
		prior[index].relief[2] = previous[index][1]
		_check_layout(levels[index], prior[index], previous[index][2])
	var level: Dictionary = levels[4]
	var old: Dictionary = prior[4]
	var legacy := {"level": 4, "layout": Store.signature(old), "moves": "LUUQ"}
	# The third step used to land on the removed tile. Preserve LU and its undo.
	check(PuzzleEngine.replay(old, legacy.moves).state.worlds[0].p == 15, "old save never reached removed step")
	var partial := Store.restore(4, level, legacy)
	check(partial.get("truncated", false) and partial.state == PuzzleEngine.replay(level, "LU").state
			and partial.history.size() == 2 and partial.turn == 0 and legacy.moves == "LUUQ", "lost valid prefix")
	check(Store.restore(4, level, {"level": 4, "layout": Store.signature(level), "moves": "LUUQ"}).is_empty(),
			"invalid current save restored as a legacy checkpoint")
	legacy.moves += "X"
	check(Store.restore(4, level, legacy).is_empty(), "invalid command in truncated suffix")
	legacy.moves = "LU"
	legacy.level = 3
	check(Store.restore(3, levels[3], legacy).is_empty(), "step migration leaked into another level")
	var new_index := int(levels[11].id)
	var crossing := Store.restore(new_index, levels[11],
			{"level": new_index, "layout": Store.signature(prior[11]), "moves": "DLLLLULU"})
	check(crossing.get("truncated", false) and crossing.history.size() == 7
			and crossing.state.worlds[0].p == 25, "returned a player on the missing tile in former L12")


func _test_top_contact_upgrades(levels: Dictionary) -> void:
	# v1.4.3 opened on the central crest. Keep a complete legal replay,
	# or stop before the old path would step into the sea from the new start.
	var ridge: Dictionary = levels[3]
	var prior: Dictionary = ridge.duplicate(true)
	prior.map[1] = "##.@.1.##"
	prior.map[3] = "#...B..11"
	prior.relief[2] = "000101000"
	prior.relief[3] = "000222000"
	_check_layout(ridge, prior, "DDRQDRUQ")
	var moves := "DDDLQQ" + "QE".repeat(28)
	var session := {"level": ridge.id, "layout": Store.signature(prior), "moves": moves}
	var restored := Store.restore(ridge.id, ridge, session)
	check(restored.get("truncated", false) and restored.state == PuzzleEngine.replay(ridge, "DDD").state
			and restored.history.size() == 3 and restored.turn == 0, "L4 lost the legal part of the former route")
	# The taller fire column moved to the far side of L70. Check both a
	# complete pre-win history and a shorter session with camera changes.
	var fuse: Dictionary = levels[87]
	var old_fuse: Dictionary = fuse.duplicate(true)
	old_fuse.map.reverse()
	old_fuse.relief.reverse()
	old_fuse.relief[4] = "000020"
	_check_layout(fuse, old_fuse, "UULURRRRDDLRUULLLDD", "DDLDRRRRUULRDDLLLUU")
	_check_layout(fuse, old_fuse, "UQLERD", "DQLERU")


# v1.4.3 board-local histories. These are the actual layouts before the
# rotation, initial-position change, and height repair.
func _test_reoriented_layouts(levels: Dictionary) -> void:
	var court: Dictionary = levels[33].duplicate(true)
	court.map = ["#11###", "..1#1#", ".1G111", "#.@#11", "#..###"]
	court.door = "URDL"
	court.relief = ["000000", "000010", "020002", "000000", "000000"]
	_check_layout(levels[33], court, "UUULUURDRRDEEL")
	var walk := {"level": court.id, "layout": Store.signature(court), "moves": "UUULUURDRRRDLLEEL"}
	var pre_wall := Store.restore(court.id, levels[33], walk)
	check(pre_wall.get("truncated", false) and pre_wall.state == PuzzleEngine.replay(levels[33], "UUULUURDRR").state,
			"L17 last valid step lost after courtyard revision")
	court.relief[2] = "020000"
	_check_layout(levels[33], court, "UUULUURDRRDQL")

	var shade: Dictionary = levels[47].duplicate(true)
	shade.map = ["#..#..O.", "O.##.#1#", "111..1.1", "...BG###", "...@.###", "###..###"]
	shade.relief = ["02200000", "22000000", "33320000", "22220000", "22220000", "00010000"]
	shade.door = "U"
	_check_layout(levels[47], shade, "UDDRUUQQUDDDLUULLLUUD", "ERLLDRRQQRLLLURRUUURRL")
	_check_layout(levels[47], shade, "")

	var water: Dictionary = levels[49].duplicate(true)
	water.relief[5] = "000022"
	_check_layout(levels[49], water, "DDDLLDUUEQURUURDRRRDDDLU")

	var memory: Dictionary = levels[50].duplicate(true)
	memory.relief[2] = "0222000"
	_check_layout(levels[50], memory, "LLLLUR")

	var pool: Dictionary = levels[55].duplicate(true)
	pool.map[3] = "#1.....#"
	pool.map[4] = "##.@..##"
	_check_layout(levels[55], pool, "UURRRULLQQ", "RURRRULLQQ")
	_check_layout(levels[55], pool, "QL", "QD")
	_check_layout(levels[55], pool, "ER", "EDRR")
	_check_layout(levels[55], pool, "QE")

	var star: Dictionary = levels[88].duplicate(true)
	star.map = ["###.##11#", "##.!.##O1", ".@B.O####", "#..I.####", "#.1..####"]
	star.relief = ["000000000", "001000000", "011100000", "000000000", "001000000"]
	_check_layout(levels[88], star, "RDRRQURLULRDRLLULDLDQRRDR", "QURUUQLUDLDURUDDLDRDRQUURU")
	var complete := {"level": star.id, "layout": Store.signature(star), "moves": "RDRRQURLULRDRLLULDLDQRRDRU"}
	var partial := Store.restore(star.id, levels[88], complete)
	check(partial.get("truncated", false) and PuzzleEngine.remaining(partial.state) > 0
			and partial.history.size() == 26, "L71 migration awarded a completion or lost its undo stack")

	var moon: Dictionary = levels[90].duplicate(true)
	moon.map[3] = ".II.M.I1."
	_check_layout(levels[90], moon, "DQDLDDRUUUULUR")
	var detour := {"level": moon.id, "layout": Store.signature(moon), "moves": "DLDD"}
	partial = Store.restore(moon.id, levels[90], detour)
	check(partial.get("truncated", false) and partial.state == PuzzleEngine.replay(levels[90], "D").state
			and partial.history.size() == 1, "L73 migration lost the undo before the removed tile")


# Penultimate v1.4.0 saves for retained boards revised for first-surface light.
# Inputs must stop at the first illegal move, including an illegal first step.
func _test_first_surface_upgrades(levels: Dictionary) -> void:
	var prior := {
		2: ["URQUR", "URQ"],
		3: ["DDRQDRUQ", "DDRQDRUQ"],
		41: ["UURRQQRR", "UUR"],
		45: ["RRDDDDUUUURRRQUURR", ""],
		37: ["RRRDDRULURUUU", "RRR"],
		34: ["URULULLLLDRRURRDLLL", "URULULL"],
		20: ["UURDLDQ", "UURDLDQ"],
		26: ["DLQQLDLUU", "DLQQLDLUU"],
		27: ["DLDLUUURDLDLU", "DLDLUUURDLDLU"],
		47: ["UDRUQQUDLLLLUUD", "ERL"],
		76: ["LURRRDDRUULDL", "LURRRDDRUULDL"],
		49: ["DDDLLDUUEQURURRRRDDDLU", "DDDLLDUUEQURU"],
		55: ["UURRRULLQQ", "RURRRULLQQ", false],
		57: ["LLLURRQQQRLLDRRR", "LLLURRQQQRLLDRRR"],
		67: ["ULLLQQLDUULDD", "ULLLQQLDUULDD"]
	}
	for key: int in prior:
		var level: Dictionary = levels[key]
		var index := int(level.id)
		var prefix: String = prior[key][1]
		var layout: String = Store.CHECKPOINT_UPGRADES[key].old.front()
		var session := {"level": index, "layout": layout, "moves": prior[key][0]}
		var restored := Store.restore(index, level, session)
		var label := "v1.4.0 L%d" % (index + 1)
		if prefix.is_empty():
			check(restored.is_empty(), label + " skipped invalid first input")
			continue
		var truncated: bool = prior[key][2] if prior[key].size() > 2 else prefix != session.moves
		check(restored.get("state") == PuzzleEngine.replay(level, prefix).state
				and restored.get("truncated", false) == truncated, label + " invalid replay")
		if not restored.is_empty():
			var saved := Store.checkpoint(index, level, restored.history)
			check(saved.moves == prefix and saved.layout == Store.signature(level), label + " invalid undo history")


func _test_shadow_upgrades(levels: Dictionary) -> void:
	# Penultimate checkpoints from the previous demo. Each pair gives the
	# original input and the longest legal, still-unsolved prefix today.
	var saves := {
		2: ["QQQUUUQ", "QQQUUUQ"], 3: ["EDDRQR", "EDDRQR"], 4: ["LUQQRDRU", "LUQQRDRU"],
		15: ["RUQQLRDDLQ", "RUQQLRDDLQ"], 22: ["UUURDLDRR", "UUURDLDRR"],
		23: ["LUDURUULQQDD", "LUDURUULQQDD"],
		39: ["RRUUULLDLLLDUR", "RRUUULL"],
		55: ["LUREERDRU", "DUREERDRU", false],
		61: ["URRRDRUU", "URR"],
		68: ["ULURDDRRDDRUUUDRU", "U"],
		79: ["ULURDDRRDDRURUUDLU", ""],
		82: ["RULLLURLRRLRR", "RULLLURLRRLRR"],
		85: ["UULDDDQDDRULU", "UULDDDQ"], 86: ["LLLDURRDDLLLULUUR", "LLLDURRDDLLLULUUR"],
		88: ["QURLULRDRLLULDLDQRRDR", "QQ"]
	}
	# The former descent route hits a wall on the new level platform. The
	# alternative two-turn finish must also stop before awarding a win.
	var orbit: Dictionary = levels[2]
	var old_orbit := "4921f9433146ae209542481fb0e90fe881a05798ff7b4134e696e0a9122fb26d"
	for moves: String in ["URQUR", "URQQ"]:
		var prior := {"level": orbit.id, "layout": old_orbit, "moves": moves}
		var result := Store.restore(orbit.id, orbit, prior)
		check(result.get("truncated", false) and result.history.size() == 3
				and result.state == PuzzleEngine.replay(orbit, "URQ").state, "L3 lost the last legal pre-win input")
	# The bridge rooms replaced two wholly different portal puzzles.
	for previous: int in [60, 61]:
		var changed: Dictionary = levels[previous]
		var prior := {"level": changed.id, "layout": "efb2d7809754b0ef21688aff2f8998274c38d4cb4d2e2b4b66a49727c3d67cf8" if previous == 60 else "7607b9cb1e38be0f95a78f22c968eedd8951372b68e3b780656601729c4077c5", "moves": "R"}
		check(Store.restore(changed.id, changed, prior).is_empty(), "restored an obsolete bridge layout")
	for previous: int in saves:
		var level: Dictionary = levels[previous]
		var id := int(level.id)
		var prefix: String = saves[previous][1]
		var upgrade: Dictionary = Store.CHECKPOINT_UPGRADES[previous]
		# Keep these historical cases pinned to the fixtures before v1.4.3.
		var layout: String = upgrade.old[-2] if previous in [2, 3, 55, 88] else upgrade.old.back()
		var session := {"level": id, "layout": layout, "moves": saves[previous][0]}
		var result := Store.restore(id, level, session)
		var tag := "Shadow upgrade L%d " % (id + 1)
		check(upgrade.current == Store.signature(level), tag + "wrong target")
		check(Store.restore(id + 1, level, session).is_empty(), tag + "wrong level")
		if prefix.is_empty():
			check(result.is_empty(), tag + "skipped an illegal first step")
			continue
		var truncated: bool = saves[previous][2] if saves[previous].size() > 2 else prefix != session.moves
		check(result.get("state") == PuzzleEngine.replay(level, prefix).state
				and result.get("truncated", false) == truncated, tag + "wrong prefix")
		if result.is_empty():
			continue
		var saved := Store.checkpoint(id, level, result.history)
		check(saved.level == id and saved.moves == prefix and saved.layout == upgrade.current, tag + "wrong checkpoint")
		result.erase("truncated")
		check(Store.restore(id, level, saved) == result, tag + "changed replay or undo stack")
	# The previous Chasing Light kept its geometry. Replaying the reported key sequence
	# must recalculate the obstructed shadow without awarding a win.
	var chase: Dictionary = levels[11]
	var loaded := Store.restore(chase.id, chase, {"level": chase.id, "layout": Store.signature(chase), "moves": "EUL"})
	check(not loaded.is_empty() and loaded.history.size() == 3 and loaded.state.worlds[0].c[20] == 1
			and PuzzleEngine.remaining(loaded.state) == PuzzleEngine.remaining(PuzzleEngine.initial(chase)),
			"Resuming L6 restored the old through-wall hit")


func _test_transactions() -> void:
	# Simulate a clean machine with only the cloud JSON.
	var folder: String = store.directory + "cloud/"
	DirAccess.make_dir_recursive_absolute(folder)
	var source: String = path
	path = folder.path_join(Store.PROGRESS)
	DirAccess.copy_absolute(source, path)
	store = Store.new()
	store.directory = folder
	var current: Dictionary = store.read(Store.PROGRESS)
	check(store.active_slot == 1 and current["level"] == 3, "cold resume")
	for index: int in [-1, Store.SLOT_COUNT]:
		check(store.switch_slot(index, current, true).is_empty(), "invalid selection")
	var before: String = FileAccess.get_file_as_string(path)
	store.blocked[Store.PROGRESS] = true
	check(store.switch_slot(0, current, true).is_empty(), "write error applied overwrite")
	check(store.active_slot == 1 and FileAccess.get_file_as_string(path) == before, "failed switch changed disk or active slot")
	store.blocked.clear()
	current["session"]["moves"] = "EQ"
	current.merge(store.switch_slot(2, current, true), true)
	check(store.read(Store.PROGRESS)["other_slots"].size() == 2, "could not fill all slots")
	current.merge(store.switch_slot(0, current), true)
	check(current["session"]["moves"] == "RQ" and current["level"] == 12, "lost legacy checkpoint")
	check(store.slot_data(1, current)["session"]["moves"] == "EQ", "outgoing session not saved")
	current.merge(store.switch_slot(0, current, true), true)
	check(current["record"].is_empty() and current["session"] == {"arrival": true} and current["retired"].is_empty() and current["seen"] == 0, "reset current slot")
	check(store.slot_data(1, current)["level"] == 3, "reset affected other slot")
	current.merge(store.switch_slot(1, current, true), true)
	check(store.active_slot == 1 and current["record"].is_empty() and current["session"] == {"arrival": true}, "overwrite different slot")
	check(store.read(Store.PROGRESS)["achievements"].size() == 2, "reset revoked awards")


func _test_damage() -> void:
	var valid: Dictionary = store.read(Store.PROGRESS)
	var fallback: Dictionary = store._read(path + ".bak", Store.PROGRESS)
	var malformed: Dictionary = valid.duplicate(true)
	malformed["other_slots"]["0"]["achievements"] = {"FIRST_CLEAR": true}
	_fixture(malformed)
	check(store.read(Store.PROGRESS) == fallback and store.recovered and store.active_slot == 0, "invalid dormant slot ignored")
	malformed = valid.duplicate(true)
	malformed["active_slot"] = 0
	_fixture(malformed)
	check(store.read(Store.PROGRESS) == fallback, "duplicate active slot")
	malformed["active_slot"] = -1
	_fixture(malformed)
	check(store.read(Store.PROGRESS) == fallback, "invalid active slot")
	malformed["format"] = Store.VERSION + 1
	_fixture(malformed)
	var future: String = FileAccess.get_file_as_string(path)
	check(store.read(Store.PROGRESS).is_empty() and store.blocked.has(Store.PROGRESS), "future save downgraded")
	check(store.switch_slot(0, valid, true).is_empty() and FileAccess.get_file_as_string(path) == future, "future file overwritten")
	store.select_account(2001)
	check(store.active_slot == 0 and store.slot_data(1, _blank()).is_empty(), "slots leaked across accounts")


func _test_interrupted() -> void:
	var recovery: BackupDouble = BackupDouble.new()
	recovery.directory = store.directory + "interrupted/"
	DirAccess.make_dir_recursive_absolute(recovery.directory)
	var broken: String = recovery.directory.path_join(Store.PROGRESS)
	DirAccess.copy_absolute(path + ".bak", broken + ".tmp")
	var before: Dictionary = recovery.read(Store.PROGRESS)
	check(recovery.recovered and before["other_slots"].size() == 2, "could not recover interrupted transaction")
	check(not recovery.switch_slot(1, before, true).is_empty(), "recovered switch failed")
	check(recovery._read(broken + ".bak", Store.PROGRESS) == before, "lost only good save while recovering")
	var cloud: String = FileAccess.get_file_as_string(broken)
	var active: Dictionary = recovery.read(Store.PROGRESS)
	# A read-only destination must not change the in-memory selection or leak
	# an uncommitted replacement to the next launch.
	recovery.writable = false
	check(recovery.switch_slot(0, active, true).is_empty(), "switch committed without a backup")
	check(recovery.active_slot == 1 and FileAccess.get_file_as_string(broken) == cloud, "uncommitted selection")
	check(not FileAccess.file_exists(broken + ".tmp"), "rejected switch left recoverable data")
