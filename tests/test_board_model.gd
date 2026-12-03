extends SceneTree
## Automated headless unit & smoke test suite for CandyMatch 3D.
##
## Run with:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_board_model.gd

const BoardModelScript = preload("res://scripts/core/board_model.gd")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run_all_tests()
	print("\n=== TEST SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_all_tests() -> void:
	_test_initial_board_has_no_matches_and_has_valid_moves()
	_test_horizontal_and_vertical_match_detection()
	_test_l_and_t_shape_classification()
	_test_try_swap_valid_and_invalid_rollback()
	_test_gravity_with_blocked_cells_and_refill()
	_test_deadlock_detection_and_reshuffle_recovery()
	_test_level_json_and_main_scene_smoke()


func _assert(condition: bool, name: String, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("[PASS] %s" % name)
	else:
		_failed += 1
		printerr("[FAIL] %s%s" % [name, (": " + detail) if detail != "" else ""])


func _make_custom_board(layout: Array, piece_types: int = 5) -> BoardModel:
	var model: BoardModel = BoardModelScript.new()
	model.rows = layout.size()
	model.cols = (layout[0] as Array).size()
	model.piece_types = piece_types
	model.grid.clear()
	for r: int in range(model.rows):
		var row_arr: Array[int] = []
		var src: Array = layout[r]
		for c: int in range(model.cols):
			row_arr.append(int(src[c]))
		model.grid.append(row_arr)
	return model


func _test_initial_board_has_no_matches_and_has_valid_moves() -> void:
	var model: BoardModel = BoardModelScript.new()
	var all_ok: bool = true
	for seed_val: int in [1, 42, 1337, 2026]:
		model.initialize(8, 8, 5, [], seed_val)
		if not model.find_match_groups().is_empty() or not model.has_valid_moves():
			all_ok = false
			break
	_assert(all_ok, "1. Initial board has zero matches and at least one valid move")


func _test_horizontal_and_vertical_match_detection() -> void:
	var model: BoardModel = _make_custom_board([
		[0, 0, 0, 1],
		[2, 3, 4, 1],
		[3, 4, 2, 1],
		[4, 2, 3, 4],
	])
	var groups: Array[Dictionary] = model.find_match_groups()
	var matched: Array[Vector2i] = model.find_matches()
	var ok: bool = groups.size() == 2 and matched.size() == 6
	_assert(ok, "2. Horizontal and vertical 3-in-a-row detection", "groups=%d matched=%d" % [groups.size(), matched.size()])


func _test_l_and_t_shape_classification() -> void:
	var model: BoardModel = _make_custom_board([
		[2, 2, 2, 0],
		[2, 1, 3, 4],
		[2, 4, 1, 3],
		[3, 0, 4, 1],
	])
	var groups: Array[Dictionary] = model.find_match_groups()
	var ok: bool = (
		groups.size() == 1
		and str(groups[0]["shape"]) == "L_OR_T"
		and (groups[0]["cells"] as Array).size() == 5
	)
	_assert(ok, "3. L/T-shape merged group classification (L_OR_T)")


func _test_try_swap_valid_and_invalid_rollback() -> void:
	var model: BoardModel = _make_custom_board([
		[0, 0, 1, 0],
		[1, 2, 0, 3],
		[3, 4, 2, 1],
		[4, 1, 3, 2],
	])
	var invalid_res: Dictionary = model.try_swap(Vector2i(0, 0), Vector2i(0, 1))
	var rollback_ok: bool = (
		not bool(invalid_res["valid"])
		and model.get_cell(Vector2i(0, 0)) == 0
		and model.get_cell(Vector2i(0, 1)) == 1
	)

	var valid_res: Dictionary = model.try_swap(Vector2i(2, 0), Vector2i(2, 1))
	var valid_ok: bool = (
		bool(valid_res["valid"])
		and model.get_cell(Vector2i(2, 0)) == 0
		and model.get_cell(Vector2i(2, 1)) == 1
		and (valid_res["matched_cells"] as Array).size() == 4
	)
	_assert(rollback_ok and valid_ok, "4. Invalid swap rollback and valid swap commit")


func _test_gravity_with_blocked_cells_and_refill() -> void:
	var B: int = BoardModelScript.BLOCKED
	var E: int = BoardModelScript.EMPTY
	var model: BoardModel = _make_custom_board([
		[1, 2, 3],
		[E, 4, E],
		[B, E, 2],
		[E, E, E],
	])
	var moves: Array[Dictionary] = model.apply_gravity()
	# Col 0: piece at (0,0) falls to (0,1) stopping above BLOCKED at (0,2); (0,3) stays EMPTY.
	# Col 1: (1,1)=4 falls to (1,3), (1,0)=2 falls to (1,2).
	# Col 2: (2,2)=2 falls to (2,3), (2,0)=3 falls to (2,2).
	var gravity_ok: bool = (
		moves.size() == 5
		and model.get_cell(Vector2i(0, 1)) == 1
		and model.get_cell(Vector2i(0, 2)) == B
		and model.get_cell(Vector2i(0, 3)) == E
		and model.get_cell(Vector2i(1, 3)) == 4
		and model.get_cell(Vector2i(1, 2)) == 2
		and model.get_cell(Vector2i(2, 3)) == 2
		and model.get_cell(Vector2i(2, 2)) == 3
	)

	var spawns: Array[Dictionary] = model.refill_empty_cells()
	var no_empty_left: bool = true
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			if model.get_cell(Vector2i(c, r)) == E:
				no_empty_left = false
	var refill_ok: bool = spawns.size() == 6 and no_empty_left and model.get_cell(Vector2i(0, 2)) == B
	_assert(gravity_ok and refill_ok, "5. Gravity respects BLOCKED cells and refill fills EMPTY cells")


func _test_deadlock_detection_and_reshuffle_recovery() -> void:
	# Every 2x2 block alternates cleanly with zero 3-in-a-row and zero legal swaps.
	var model: BoardModel = _make_custom_board([
		[0, 1, 2, 3],
		[2, 3, 0, 1],
		[4, 0, 1, 2],
		[1, 2, 3, 4],
	], 5)
	var was_deadlocked: bool = not model.has_valid_moves()
	var reshuffled: bool = model.reshuffle()
	var recovered: bool = model.has_valid_moves() and model.find_match_groups().is_empty()
	_assert(was_deadlocked and reshuffled and recovered, "6. Deadlock detection and reshuffle recovery")


func _test_level_json_and_main_scene_smoke() -> void:
	var level_path: String = "res://data/levels/level_001.json"
	var json_ok: bool = false
	if FileAccess.file_exists(level_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(level_path))
		if parsed is Dictionary:
			var d: Dictionary = parsed as Dictionary
			json_ok = int(d.get("rows", 0)) == 8 and int(d.get("cols", 0)) == 8 and int(d.get("max_moves", 0)) > 0

	var packed: PackedScene = load("res://scenes/main/main.tscn") as PackedScene
	var scene_ok: bool = false
	if packed != null:
		var inst: Node = packed.instantiate()
		if inst != null:
			var bv: Node = inst.get_node_or_null("BoardView3D")
			var hud: Node = inst.get_node_or_null("HUD")
			scene_ok = (
				inst.get_script() != null
				and bv != null and bv.get_script() != null
				and hud != null and hud.get_script() != null
				and inst.get_node_or_null("Camera3D") != null
			)
			inst.free()

	_assert(json_ok and scene_ok, "7. level_001.json parses cleanly and main.tscn instantiates")
