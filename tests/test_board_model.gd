extends SceneTree
## Automated headless unit & smoke test suite for CandyMatch 3D.
##
## Run with:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_board_model.gd

const BoardModelScript = preload("res://scripts/core/board_model.gd")
const WorldCatalogScript = preload("res://scripts/core/world_catalog.gd")
const CandyMeshFactoryScript = preload("res://scripts/board/candy_mesh_factory.gd")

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
	_test_world_catalog_loads_3_worlds_and_30_levels()
	_test_candy_mesh_factory_builds_18_themed_models()
	_test_level_json_and_main_scene_smoke()
	_test_admin_console_command_parser()
	_test_economy_manager_rewards_and_boosters()
	_test_all_30_rectangular_levels_initialize_playably()
	_test_destructible_blockers_lock_damage_and_gravity()
	_test_progressive_move_budgets_and_blocker_levels()
	_test_smart_hint_prioritizes_blocker_matches()
	_test_tutorial_custom_grid_match_and_blocker_break()
	_test_progress_tutorial_flag_and_overlay_smoke()
	_test_responsive_layout_multi_resolution()
	_test_fantasy_hud_assets_and_styleboxes()
	_test_candy_font_theme_and_frame_clearances()
	_test_audio_manager_safe_wav_buffers_and_looping()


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
	model.blockers.clear()
	for r: int in range(model.rows):
		var row_arr: Array[int] = []
		var blocker_arr: Array[int] = []
		var src: Array = layout[r]
		for c: int in range(model.cols):
			row_arr.append(int(src[c]))
			blocker_arr.append(0)
		model.grid.append(row_arr)
		model.blockers.append(blocker_arr)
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


func _test_world_catalog_loads_3_worlds_and_30_levels() -> void:
	var catalog: WorldCatalog = WorldCatalogScript.new()
	var loaded: bool = catalog.load_all()
	var worlds: Array[Dictionary] = catalog.get_worlds()
	var themes_ok: bool = (
		worlds.size() == 3
		and str(worlds[0].get("theme_id", "")) == "fruits"
		and str(worlds[1].get("theme_id", "")) == "choco_soda"
		and str(worlds[2].get("theme_id", "")) == "cotton_clouds"
	)
	var bgs_ok: bool = true
	for w: Dictionary in worlds:
		var bgs: Array = w.get("backgrounds", [])
		if bgs.size() != 3:
			bgs_ok = false
			break
		for p in bgs:
			if not FileAccess.file_exists(str(p)):
				bgs_ok = false
				break

	var levels_ok: bool = catalog.get_total_level_count() == 30
	var has_rectangular: bool = false
	for lv_id: int in range(1, 31):
		var lv: Dictionary = catalog.get_level_by_id(lv_id)
		var w: Dictionary = catalog.get_world_for_level(lv_id)
		if lv.is_empty() or w.is_empty():
			levels_ok = false
			break
		var r_cnt: int = int(lv.get("rows", 0))
		var c_cnt: int = int(lv.get("cols", 0))
		if r_cnt != c_cnt:
			has_rectangular = true
		var diff: String = str(lv.get("difficulty", ""))
		var bg_for_lv: String = catalog.get_background_for_level(lv_id)
		if r_cnt < 6 or c_cnt < 6 or int(lv.get("max_moves", 0)) <= 0 or diff == "" or bg_for_lv == "":
			levels_ok = false
			break
	_assert(
		loaded and themes_ok and bgs_ok and levels_ok and has_rectangular,
		"7. WorldCatalog loads 3 worlds, 9 backgrounds, and 30 varied levels"
	)


func _test_candy_mesh_factory_builds_18_themed_models() -> void:
	var factory: CandyMeshFactory = CandyMeshFactoryScript.new()
	var all_built: bool = true
	var shared_mat_ok: bool = true
	var decor_ok: bool = true
	for theme_id: String in ["fruits", "choco_soda", "cotton_clouds"]:
		for p_type: int in range(6):
			var node_a: Node3D = factory.build_candy_visual(theme_id, p_type)
			var node_b: Node3D = factory.build_candy_visual(theme_id, p_type)
			if node_a == null or node_b == null or node_a.get_child_count() == 0:
				all_built = false
			else:
				var mi_a: MeshInstance3D = node_a.get_child(0) as MeshInstance3D
				var mi_b: MeshInstance3D = node_b.get_child(0) as MeshInstance3D
				if mi_a == null or mi_b == null or mi_a.material_override != mi_b.material_override:
					shared_mat_ok = false
			if node_a != null:
				node_a.free()
			if node_b != null:
				node_b.free()

		var obs: Node3D = factory.build_obstacle_sculpture(theme_id, 1)
		var cluster_cells: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 1)]
		var cluster_pos: Array[Vector3] = [Vector3(-0.54, 0.0, 0.0), Vector3(0.54, 0.0, 0.0)]
		var cluster_res: Dictionary = factory.build_obstacle_cluster(theme_id, cluster_cells, cluster_pos, 1.08)
		var cluster_root: Node3D = cluster_res.get("root") as Node3D
		var border_res: Dictionary = factory.build_board_border_decor(theme_id, 7, 9, 1.08)
		var border: Node3D = border_res.get("root") as Node3D
		var blk_2: Node3D = factory.build_blocker_overlay(theme_id, 2)
		var blk_1: Node3D = factory.build_blocker_overlay(theme_id, 1)
		var vfx: Dictionary = factory.get_vfx_shard_mesh_and_mat(theme_id)
		if (
			obs == null or obs.get_child_count() == 0
			or cluster_root == null or cluster_root.get_child_count() == 0
			or border == null or border.get_child_count() == 0
			or blk_2 == null or blk_2.get_child_count() == 0
			or blk_1 == null or blk_1.get_child_count() == 0
			or vfx.get("mesh") == null or vfx.get("mat") == null
		):
			decor_ok = false
		for n: Node in [obs, cluster_root, border, blk_2, blk_1]:
			if n != null:
				n.free()

	var ring: MeshInstance3D = factory.build_selection_ring()
	var hint_ring: MeshInstance3D = factory.build_hint_ring()
	var ring_ok: bool = ring != null and ring.mesh != null and hint_ring != null and hint_ring.mesh != null
	if ring != null:
		ring.free()
	if hint_ring != null:
		hint_ring.free()
	factory.clear_cache()
	_assert(
		all_built and shared_mat_ok and decor_ok and ring_ok,
		"8. CandyMeshFactory builds 18 themed candies, sculpted clusters, frames, hints, and blockers"
	)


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

	_assert(json_ok and scene_ok, "9. level_001.json parses cleanly and main.tscn instantiates")


func _test_admin_console_command_parser() -> void:
	var admin_script: GDScript = load("res://scripts/ui/admin_console.gd") as GDScript
	if admin_script == null:
		_assert(false, "10. AdminConsole parses valid/invalid commands and emits signals", "Failed to load admin_console.gd")
		return
	var admin: Node = admin_script.new()
	var captured: Dictionary = {"lv": 0, "world": 0, "win": 0, "moves": 0, "score": 0, "unlock": 0}
	admin.connect("command_goto_level", func(v: int) -> void: captured["lv"] = v)
	admin.connect("command_goto_world", func(v: int) -> void: captured["world"] = v)
	admin.connect("command_force_win", func(v: int) -> void: captured["win"] = v)
	admin.connect("command_add_moves", func(v: int) -> void: captured["moves"] = v)
	admin.connect("command_add_score", func(v: int) -> void: captured["score"] = v)
	admin.connect("command_unlock_levels", func(v: int) -> void: captured["unlock"] = v)

	var r1: Dictionary = admin.call("execute_command", "help")
	var r2: Dictionary = admin.call("execute_command", "goto 15")
	var r3: Dictionary = admin.call("execute_command", "world 3")
	var r4: Dictionary = admin.call("execute_command", "win 3")
	var r5: Dictionary = admin.call("execute_command", "moves 10")
	var r6: Dictionary = admin.call("execute_command", "score 500")
	var r7: Dictionary = admin.call("execute_command", "unlock all")
	var r8: Dictionary = admin.call("execute_command", "coins 250")
	var valid_ok: bool = (
		bool(r1["ok"]) and bool(r2["ok"]) and bool(r3["ok"])
		and bool(r4["ok"]) and bool(r5["ok"]) and bool(r6["ok"]) and bool(r7["ok"]) and bool(r8["ok"])
	)
	var signals_ok: bool = (
		captured["lv"] == 15
		and captured["world"] == 3
		and captured["win"] == 3
		and captured["moves"] == 10
		and captured["score"] == 500
		and captured["unlock"] == 30
	)
	var b1: Dictionary = admin.call("execute_command", "goto 99")
	var b2: Dictionary = admin.call("execute_command", "unknown_cmd")
	var invalid_ok: bool = (not bool(b1["ok"])) and (not bool(b2["ok"]))
	admin.free()
	_assert(valid_ok and signals_ok and invalid_ok, "10. AdminConsole parses valid/invalid commands and emits signals")


func _test_economy_manager_rewards_and_boosters() -> void:
	var econ_script: GDScript = load("res://scripts/autoload/economy_manager.gd") as GDScript
	if econ_script == null:
		_assert(false, "11. EconomyManager rewards, farming, and booster purchases work", "Failed to load economy_manager.gd")
		return

	var econ_path: String = "user://economy.json"
	var had_saved: bool = FileAccess.file_exists(econ_path)
	var prior_text: String = FileAccess.get_file_as_string(econ_path) if had_saved else ""

	var econ: Node = econ_script.new()
	var w1_norm_first: int = int(econ.call("calculate_level_coins", 0, "normal", 3, true, 0))
	var w3_hard_first: int = int(econ.call("calculate_level_coins", 2, "hard", 3, true, 0))
	var w1_farm: int = int(econ.call("calculate_level_coins", 0, "normal", 3, false, 3))
	var scaling_ok: bool = w1_norm_first == 80 and w3_hard_first == 190 and w1_farm == 32

	econ.set("candy_coins", 100)
	var buy_ok: bool = bool(econ.call("buy_booster", "hammer")) # cost 60 -> 40 left
	var too_poor: bool = bool(econ.call("buy_booster", "color_blast")) # cost 120 -> false
	var consume_ok: bool = bool(econ.call("consume_booster", "hammer"))
	var ops_ok: bool = buy_ok and (not too_poor) and consume_ok and int(econ.call("get_coins")) == 40
	econ.free()

	if had_saved:
		var f: FileAccess = FileAccess.open(econ_path, FileAccess.WRITE)
		if f != null:
			f.store_string(prior_text)
	elif FileAccess.file_exists(econ_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(econ_path))

	_assert(scaling_ok and ops_ok, "11. EconomyManager rewards, farming, and booster purchases work")


func _test_all_30_rectangular_levels_initialize_playably() -> void:
	var catalog: WorldCatalog = WorldCatalogScript.new()
	catalog.load_all()
	var model: BoardModel = BoardModelScript.new()

	var all_playable: bool = true
	for lv_id: int in range(1, 31):
		var lv: Dictionary = catalog.get_level_by_id(lv_id)
		model.initialize(
			int(lv.get("rows", 8)),
			int(lv.get("cols", 8)),
			int(lv.get("piece_types", 5)),
			lv.get("blocked_cells", []),
			1000 + lv_id,
			lv.get("blocker_cells", [])
		)
		if not model.find_match_groups().is_empty() or not model.has_valid_moves():
			all_playable = false
			break

	# Also verify find_cells_of_type and rectangular 9x6 gravity
	var rect_model: BoardModel = _make_custom_board([
		[0, 1, 2, 0, 3, 4],
		[1, 0, 3, 2, 0, 1],
		[2, 3, 0, 4, 1, 2],
		[3, 4, 1, 0, 2, 3],
		[4, 2, 0, 1, 3, 0],
		[0, 1, 2, 3, 4, 1],
		[1, 2, 3, 4, 0, 2],
		[2, 3, 4, 0, 1, 3],
		[3, 4, 0, 1, 2, 4],
	], 5)
	var zeros: Array[Vector2i] = rect_model.find_cells_of_type(0)
	var blast_ok: bool = zeros.size() == 12 and rect_model.clear_cells(zeros) == 12
	rect_model.apply_gravity()
	rect_model.refill_empty_cells()
	var full_ok: bool = true
	for r: int in range(rect_model.rows):
		for c: int in range(rect_model.cols):
			if rect_model.get_cell(Vector2i(c, r)) < 0:
				full_ok = false

	_assert(
		all_playable and blast_ok and full_ok,
		"12. All 30 rectangular/square levels and Color Blast gravity are valid",
		"playable=%s zeros=%d full=%s" % [str(all_playable), zeros.size(), str(full_ok)]
	)


func _test_destructible_blockers_lock_damage_and_gravity() -> void:
	var model: BoardModel = _make_custom_board([
		[1, 3, 0, 4],
		[0, 0, 0, 2],
		[2, 3, 2, 4],
		[4, 2, 1, 3],
	], 5)
	var target_pos := Vector2i(1, 1)
	model.set_blocker(target_pos, 2)

	var init_ok: bool = (
		model.get_blocker(target_pos) == 2
		and model.get_remaining_blockers() == 1
		and model.get_total_blocker_hp() == 2
	)
	var locked_no_match: bool = model.find_match_groups().is_empty()
	var locked_no_swap: bool = (
		not model.can_swap(target_pos, Vector2i(0, 1))
		and not model.can_swap(Vector2i(0, 1), target_pos)
	)

	model.clear_cells([Vector2i(1, 2)])
	model.apply_gravity()
	var gravity_pinned_ok: bool = (
		model.get_cell(target_pos) == 0
		and model.get_cell(Vector2i(1, 2)) == BoardModel.EMPTY
	)

	model.set_cell(Vector2i(1, 2), 3)
	var adj_events: Array[Dictionary] = model.damage_adjacent_blockers([Vector2i(1, 2), Vector2i(0, 1)])
	var adj_dmg_ok: bool = (
		adj_events.size() == 1
		and int(adj_events[0]["old_hp"]) == 2
		and int(adj_events[0]["new_hp"]) == 1
		and model.get_blocker(target_pos) == 1
	)

	var direct_ev: Dictionary = model.damage_blocker_at(target_pos, 1)
	var direct_ok: bool = (
		bool(direct_ev.get("damaged", false))
		and int(direct_ev.get("new_hp", -1)) == 0
		and model.get_blocker(target_pos) == 0
		and model.get_remaining_blockers() == 0
	)

	var unlocked_ok: bool = (
		model.can_swap(target_pos, Vector2i(0, 1))
		and model.find_match_groups().size() == 1
	)

	_assert(
		init_ok and locked_no_match and locked_no_swap and gravity_pinned_ok and adj_dmg_ok and direct_ok and unlocked_ok,
		"13. Destructible blockers lock swaps/matches/gravity and unlock cleanly on damage"
	)


func _test_progressive_move_budgets_and_blocker_levels() -> void:
	var catalog: WorldCatalog = WorldCatalogScript.new()
	catalog.load_all()

	var norm_sum: int = 0
	var norm_cnt: int = 0
	var med_sum: int = 0
	var med_cnt: int = 0
	var hard_sum: int = 0
	var hard_cnt: int = 0
	var hard_cap_ok: bool = true
	var blocker_counts_per_world: Array[int] = [0, 0, 0]
	var blocker_data_ok: bool = true

	for lv_id: int in range(1, 31):
		var lv: Dictionary = catalog.get_level_by_id(lv_id)
		var diff: String = str(lv.get("difficulty", "normal"))
		var moves: int = int(lv.get("max_moves", 0))
		var r_cnt: int = int(lv.get("rows", 8))
		var c_cnt: int = int(lv.get("cols", 8))
		if diff == "normal":
			norm_sum += moves
			norm_cnt += 1
		elif diff == "medium":
			med_sum += moves
			med_cnt += 1
		elif diff == "hard":
			hard_sum += moves
			hard_cnt += 1
			if moves > 14 or moves <= 0:
				hard_cap_ok = false

		var bcells: Array = lv.get("blocker_cells", [])
		if not bcells.is_empty():
			var w_idx: int = (lv_id - 1) / 10
			blocker_counts_per_world[w_idx] += 1
			for item in bcells:
				if not (item is Array) or (item as Array).size() < 2:
					blocker_data_ok = false
					continue
				var pair: Array = item as Array
				var bx: int = int(pair[0])
				var by: int = int(pair[1])
				var bhp: int = int(pair[2]) if pair.size() >= 3 else 1
				if bx < 0 or bx >= c_cnt or by < 0 or by >= r_cnt or bhp < 1 or bhp > 2:
					blocker_data_ok = false

	var avg_norm: float = float(norm_sum) / maxf(float(norm_cnt), 1.0)
	var avg_med: float = float(med_sum) / maxf(float(med_cnt), 1.0)
	var avg_hard: float = float(hard_sum) / maxf(float(hard_cnt), 1.0)
	var progression_ok: bool = avg_norm > avg_med and avg_med > avg_hard
	var worlds_have_blockers: bool = (
		blocker_counts_per_world[0] >= 4
		and blocker_counts_per_world[1] >= 4
		and blocker_counts_per_world[2] >= 4
	)

	_assert(
		progression_ok and hard_cap_ok and worlds_have_blockers and blocker_data_ok,
		"14. Move budgets tighten progressively and every world has valid blocker levels",
		"avg=%.1f/%.1f/%.1f hard_ok=%s blockers=%s" % [avg_norm, avg_med, avg_hard, str(hard_cap_ok), str(blocker_counts_per_world)]
	)


func _test_smart_hint_prioritizes_blocker_matches() -> void:
	# Row 0 has an ordinary match swap (1,0)<->(1,1)? No, place ordinary swap at (0,0)<->(0,1)
	# and blocker-adjacent swap at (1,2)<->(1,3) right next to blocker at (2,3).
	var model: BoardModel = _make_custom_board([
		[1, 0, 0, 4], # swap (0,0)=1 down with (0,1)=0? Wait:
		[0, 2, 3, 2], # make (0,0)=0->no: put match at row0 (2,0)=4,(3,0)=4,(1,1)=4? Better:
		[3, 4, 2, 1],
		[2, 2, 4, 2],
	], 5)
	# Explicitly set 2 clean swaps:
	# Swap 1 (ordinary): (0,0)<->(0,1) creates horizontal 3x0 on row 0: [0,0,0,4]
	# Swap 2 (blocker): (2,2)<->(2,3) creates horizontal 3x2 on row 3: [2,2,2,1]?! No, keep blocker at (3,3)=3!
	model.load_custom_grid([
		[1, 0, 0, 4],
		[0, 3, 1, 3],
		[4, 1, 2, 4],
		[2, 2, 4, 3],
	], [[3, 3, 1]], 5)
	# Swap (0,0)<->(0,1): row 0 -> [0,0,0,4] (ordinary)
	# Swap (2,2)<->(2,3): row 3 -> [2,2,2,3] adjacent to blocker at (3,3)!
	var grid_before: String = str(model.grid)
	var hint: Array[Vector2i] = model.find_smart_hint_move()
	var grid_unchanged: bool = str(model.grid) == grid_before
	var picked_blocker_swap: bool = (
		hint.size() == 2
		and ((hint[0] == Vector2i(2, 2) and hint[1] == Vector2i(2, 3)) or (hint[0] == Vector2i(2, 3) and hint[1] == Vector2i(2, 2)))
	)
	_assert(
		picked_blocker_swap and grid_unchanged,
		"15. Smart hint prioritizes matches adjacent to destructible blockers without mutating grid",
		"hint=%s" % str(hint)
	)


func _test_tutorial_custom_grid_match_and_blocker_break() -> void:
	var model: BoardModel = BoardModelScript.new()
	var layout: Array = [
		[1, 2, 3, 4, 2],
		[3, 4, 0, 1, 3],
		[2, 0, 1, 0, 4],
		[4, 3, 2, 4, 1],
		[1, 2, 4, 3, 2],
	]
	model.load_custom_grid(layout, [[2, 3, 1]], 5)
	var no_init_match: bool = model.find_match_groups().is_empty() and model.get_remaining_blockers() == 1
	var swap_res: Dictionary = model.try_swap(Vector2i(2, 1), Vector2i(2, 2))
	var match_ok: bool = bool(swap_res.get("valid", false)) and (swap_res.get("groups", []) as Array).size() == 1
	var cleared: Array[Vector2i] = []
	if match_ok:
		var g0: Dictionary = (swap_res["groups"] as Array)[0] as Dictionary
		cleared = g0["cells"] as Array[Vector2i]
	var dmg_evs: Array[Dictionary] = model.damage_adjacent_blockers(cleared)
	var blocker_broken: bool = dmg_evs.size() == 1 and model.get_remaining_blockers() == 0

	_assert(
		no_init_match and match_ok and blocker_broken,
		"16. Deterministic 5x5 tutorial board swaps into a match and shatters adjacent blocker"
	)


func _test_progress_tutorial_flag_and_overlay_smoke() -> void:
	var prog_path: String = "user://progress.json"
	var had_saved: bool = FileAccess.file_exists(prog_path)
	var prior_text: String = FileAccess.get_file_as_string(prog_path) if had_saved else ""

	var prog_script: GDScript = load("res://scripts/autoload/progress_manager.gd") as GDScript
	var prog: Node = prog_script.new()
	prog.call("reset_progress")
	var initial_false: bool = not bool(prog.get("tutorial_completed"))
	prog.call("mark_tutorial_completed")
	var marked_true: bool = bool(prog.get("tutorial_completed"))

	var prog2: Node = prog_script.new()
	prog2.call("load_progress")
	var persisted_true: bool = bool(prog2.get("tutorial_completed"))
	prog.free()
	prog2.free()

	if had_saved:
		var f: FileAccess = FileAccess.open(prog_path, FileAccess.WRITE)
		if f != null:
			f.store_string(prior_text)
	elif FileAccess.file_exists(prog_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(prog_path))

	var tut_script: GDScript = load("res://scripts/ui/tutorial_overlay.gd") as GDScript
	var tut_ok: bool = tut_script != null
	if tut_ok:
		var tut: Node = tut_script.new()
		tut_ok = tut != null
		if tut != null:
			tut.free()

	_assert(
		initial_false and marked_true and persisted_true and tut_ok,
		"17. ProgressManager persists tutorial_completed and TutorialOverlay compiles cleanly"
	)


func _test_responsive_layout_multi_resolution() -> void:
	var resp_script: GDScript = load("res://scripts/ui/responsive_layout.gd") as GDScript
	if resp_script == null:
		_assert(false, "18. ResponsiveLayout script failed to load")
		return

	var viewports: Array[Vector2] = [
		Vector2(1080.0, 2400.0),
		Vector2(1080.0, 1920.0),
		Vector2(1536.0, 2048.0),
		Vector2(1920.0, 1080.0),
		Vector2(2560.0, 1080.0),
	]
	var all_ok: bool = true
	for vp: Vector2 in viewports:
		var layout: Dictionary = resp_script.call("compute", vp) as Dictionary
		var bar_w: float = float(layout.get("hud_bar_width", 0.0))
		var dock_w: float = float(layout.get("dock_btn_w", 0.0))
		var dock_h: float = float(layout.get("dock_btn_h", 0.0))
		var modal_w: float = float(layout.get("modal_w", 0.0))
		var modal_max_h: float = float(layout.get("modal_max_h", 0.0))
		var tut_w: float = float(layout.get("tutorial_card_w", 0.0))
		var cols: int = int(layout.get("map_cols", 0))
		if bar_w <= 0.0 or bar_w > vp.x or bar_w > 1200.0:
			all_ok = false
		if dock_w <= 0.0 or dock_h <= 0.0 or (5.0 * dock_w) >= (bar_w - 100.0):
			all_ok = false
		if modal_w <= 0.0 or (vp.x >= 720.0 and (modal_w + 130.0) > vp.x) or modal_max_h <= 0.0 or modal_max_h > vp.y:
			all_ok = false
		if tut_w <= 0.0 or tut_w > vp.x:
			all_ok = false
		var expected_cols: int = 3 if vp.x >= 1320.0 else 2
		if cols != expected_cols:
			all_ok = false

	_assert(
		all_ok,
		"18. ResponsiveLayout computes bounded bars, 5-button dock fit, and 2/3 map columns across resolutions"
	)


func _test_fantasy_hud_assets_and_styleboxes() -> void:
	var styler_script: GDScript = load("res://scripts/ui/theme_styler.gd") as GDScript
	if styler_script == null:
		_assert(false, "19. ThemeStyler script failed to load")
		return

	var paths: Array[String] = [
		"res://assets/ui/hud_bar_fruits.png",
		"res://assets/ui/hud_bar_choco.png",
		"res://assets/ui/hud_bar_clouds.png",
		"res://assets/ui/hud_modal_fruits.png",
		"res://assets/ui/hud_modal_choco.png",
		"res://assets/ui/hud_modal_clouds.png",
	]
	var assets_ok: bool = true
	for res_path: String in paths:
		if not FileAccess.file_exists(res_path):
			assets_ok = false
			continue
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(res_path))
		if img == null or img.get_width() < 200 or img.get_height() < 100:
			assets_ok = false
			continue
		var corner: Color = img.get_pixel(0, 0)
		var center: Color = img.get_pixel(img.get_width() / 2, img.get_height() / 2)
		if corner.a > 0.05 or center.a < 0.8:
			assets_ok = false

	var themes: Array[String] = ["fruits", "choco_soda", "cotton_clouds"]
	var boxes_ok: bool = true
	for tid: String in themes:
		var bar_box: StyleBox = styler_script.call("make_fantasy_bar_box", tid, Color(0.2, 0.2, 0.2), Color(0.8, 0.7, 0.4), false) as StyleBox
		var dock_box: StyleBox = styler_script.call("make_fantasy_bar_box", tid, Color(0.2, 0.2, 0.2), Color(0.8, 0.7, 0.4), true) as StyleBox
		var modal_box: StyleBox = styler_script.call("make_fantasy_modal_box", tid, Color(0.2, 0.2, 0.2), Color(0.8, 0.7, 0.4)) as StyleBox
		if not (bar_box is StyleBoxTexture) or not (dock_box is StyleBoxTexture) or not (modal_box is StyleBoxTexture):
			boxes_ok = false

	_assert(
		assets_ok and boxes_ok,
		"19. Fantasy 3D HUD PNGs load with RGBA transparency and ThemeStyler builds StyleBoxTexture frames"
	)


func _test_candy_font_theme_and_frame_clearances() -> void:
	var font_path: String = "res://assets/fonts/Fredoka-Bold.ttf"
	var theme_path: String = "res://assets/ui/candy_theme.tres"
	var font_res: Font = ResourceLoader.load(font_path) as Font
	var theme_res: Theme = ResourceLoader.load(theme_path) as Theme
	var font_ok: bool = font_res != null and theme_res != null and theme_res.default_font != null

	var glyph_ok: bool = false
	if font_ok:
		var df: Font = theme_res.default_font
		var sz_es: Vector2 = df.get_string_size("¡Frutalandia · Nv.1 — ★☆ ✓ → !", HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
		glyph_ok = sz_es.x > 80.0 and sz_es.y > 16.0

	var styler_script: GDScript = load("res://scripts/ui/theme_styler.gd") as GDScript
	var clear_ok: bool = styler_script != null
	if clear_ok:
		# Exact inner tray boundaries measured on resized 1:1 PNGs
		var bar_bounds: Dictionary = {
			"fruits": [71.0, 79.0, 75.0, 37.0],
			"choco_soda": [34.0, 34.0, 107.0, 34.0],
			"cotton_clouds": [87.0, 85.0, 78.0, 57.0],
		}
		var modal_bounds: Dictionary = {
			"fruits": [101.0, 100.0, 106.0, 81.0],
			"choco_soda": [55.0, 54.0, 167.0, 52.0],
			"cotton_clouds": [120.0, 119.0, 97.0, 70.0],
		}
		for tid: String in bar_bounds.keys():
			var req_b: Array = bar_bounds[tid]
			var bar_sb: StyleBoxTexture = styler_script.call("make_fantasy_bar_box", tid, Color.BLACK, Color.WHITE, false) as StyleBoxTexture
			var dock_sb: StyleBoxTexture = styler_script.call("make_fantasy_bar_box", tid, Color.BLACK, Color.WHITE, true) as StyleBoxTexture
			var mod_sb: StyleBoxTexture = styler_script.call("make_fantasy_modal_box", tid, Color.BLACK, Color.WHITE) as StyleBoxTexture
			var req_m: Array = modal_bounds[tid]
			if bar_sb == null or dock_sb == null or mod_sb == null:
				clear_ok = false
				break
			if (bar_sb.content_margin_left + bar_sb.expand_margin_left) < float(req_b[0]) \
				or (bar_sb.content_margin_right + bar_sb.expand_margin_right) < float(req_b[1]) \
				or (bar_sb.content_margin_top + bar_sb.expand_margin_top) < float(req_b[2]) \
				or (bar_sb.content_margin_bottom + bar_sb.expand_margin_bottom) < float(req_b[3]):
				clear_ok = false
			if (bar_sb.texture_margin_top + bar_sb.texture_margin_bottom) > 165.0:
				clear_ok = false
			if (dock_sb.content_margin_left + dock_sb.expand_margin_left) < float(req_b[0]) \
				or (dock_sb.content_margin_right + dock_sb.expand_margin_right) < float(req_b[1]) \
				or (dock_sb.content_margin_top + dock_sb.expand_margin_top) < float(req_b[2]) \
				or (dock_sb.content_margin_bottom + dock_sb.expand_margin_bottom) < float(req_b[3]):
				clear_ok = false
			if (mod_sb.content_margin_left + mod_sb.expand_margin_left) < float(req_m[0]) \
				or (mod_sb.content_margin_right + mod_sb.expand_margin_right) < float(req_m[1]) \
				or (mod_sb.content_margin_top + mod_sb.expand_margin_top) < float(req_m[2]) \
				or (mod_sb.content_margin_bottom + mod_sb.expand_margin_bottom) < float(req_m[3]):
				clear_ok = false
			if (mod_sb.texture_margin_top + mod_sb.texture_margin_bottom) > 245.0:
				clear_ok = false

	_assert(
		font_ok and glyph_ok and clear_ok,
		"20. Bold Candy font/theme load cleanly and 9-slice HUD/Modal margins strictly clear 3D borders"
	)


func _test_audio_manager_safe_wav_buffers_and_looping() -> void:
	var am_script: GDScript = load("res://scripts/autoload/audio_manager.gd") as GDScript
	if am_script == null:
		_assert(false, "21. AudioManager script failed to load")
		return

	var am: Node = am_script.new()
	var samples := PackedFloat32Array()
	samples.resize(2048)
	samples.fill(0.5)
	var wav: AudioStreamWAV = am.call("_pack_wav", samples, true) as AudioStreamWAV
	var pack_ok: bool = wav != null \
		and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED \
		and wav.loop_end == 0 \
		and wav.data.size() >= (samples.size() + 64) * 2
	if pack_ok:
		for g: int in range(samples.size(), samples.size() + 64):
			if wav.data.decode_s16(g * 2) != 0:
				pack_ok = false
				break

	var bgm_ok: bool = true
	for w: int in range(3):
		var bgm: AudioStreamWAV = am.call("_get_or_build_bgm", w) as AudioStreamWAV
		if bgm == null or bgm.data.size() <= 100000 \
			or bgm.loop_mode != AudioStreamWAV.LOOP_DISABLED \
			or bgm.loop_end != 0:
			bgm_ok = false
			break

	am.free()
	_assert(
		pack_ok and bgm_ok,
		"21. AudioManager uses LOOP_DISABLED with 64-frame silent guards on all synthesized BGM/WAV clips"
	)
