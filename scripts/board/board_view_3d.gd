class_name BoardView3D
extends Node3D
## 3D board renderer, organic obstacle/border animator, blocker VFX controller, and FSM.

enum State {
	IDLE,
	SWAPPING,
	RESOLVING,
	FALLING,
	REFILLING,
	GAME_OVER,
}

signal booster_mode_changed(booster_id: String)
signal tutorial_swap_completed
signal tutorial_blocker_broken
signal tutorial_booster_used(booster_id: String)
signal board_geometry_changed
signal special_discovered(category: String, cell: Vector2i)
signal screen_shake_requested(intensity: float, duration: float)

const CELL_SIZE: float = 1.08
const SWIPE_THRESHOLD_PX: float = 28.0

var model: BoardModel = BoardModel.new()
var state: State = State.IDLE
var current_theme_id: String = "fruits"
var tutorial_mode: bool = false
var hints_paused: bool = false

var _mesh_factory: CandyMeshFactory = CandyMeshFactory.new()
var _piece_nodes: Array = []
var _blocker_nodes: Array = []
var _living_nodes: Array[Node3D] = []
var _living_base_y: Array[float] = []
var _living_base_rot: Array[Vector3] = []
var _living_time: float = 0.0
var _vfx_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _idle_timer: float = 0.0
var _hints_shown_this_level: int = 0
var _hint_active_timer: float = 0.0
var _hint_cells: Array[Vector2i] = []

var _tutorial_stage: int = -1
var _tutorial_allowed_a: Vector2i = Vector2i(-1, -1)
var _tutorial_allowed_b: Vector2i = Vector2i(-1, -1)
var _tutorial_allowed_tap: Vector2i = Vector2i(-1, -1)

var _tiles_root: Node3D
var _pieces_root: Node3D
var _blockers_root: Node3D
var _vfx_root: Node3D
var _vfx_pool_root: Node3D
var _particle_pool: Array[MeshInstance3D] = []
var _active_particles: Array[Dictionary] = []
var _rain_pool: Dictionary = {}
var _active_rain: Array[Dictionary] = []
var _selected_cell: Vector2i = Vector2i(-1, -1)
var _drag_start_cell: Vector2i = Vector2i(-1, -1)
var _drag_start_screen: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _pending_booster: String = ""
var _current_level_data: Dictionary = {}
var _current_world_data: Dictionary = {}
var _idle_anim_accum: float = 0.0


func _ready() -> void:
	_vfx_rng.randomize()

	_tiles_root = Node3D.new()
	_tiles_root.name = "TilesRoot"
	add_child(_tiles_root)

	_pieces_root = Node3D.new()
	_pieces_root.name = "PiecesRoot"
	add_child(_pieces_root)

	_blockers_root = Node3D.new()
	_blockers_root.name = "BlockersRoot"
	add_child(_blockers_root)

	_vfx_root = Node3D.new()
	_vfx_root.name = "VfxRoot"
	add_child(_vfx_root)

	_vfx_pool_root = Node3D.new()
	_vfx_pool_root.name = "VfxPoolRoot"
	add_child(_vfx_pool_root)
	for _pi: int in range(64):
		var pm := MeshInstance3D.new()
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pm.visible = false
		_vfx_pool_root.add_child(pm)
		_particle_pool.append(pm)


func _exit_tree() -> void:
	_mesh_factory.clear_cache()


func _process(delta: float) -> void:
	for row_arr in _piece_nodes:
		for node in (row_arr as Array):
			if node != null:
				(node as Piece3D).step_idle(delta)

	_living_time += delta
	_step_pooled_vfx(delta)
	_idle_anim_accum += delta
	if _idle_anim_accum >= 0.032:
		_idle_anim_accum = 0.0
		for i: int in range(_living_nodes.size()):
			var ln: Node3D = _living_nodes[i]
			if ln != null:
				ln.position.y = _living_base_y[i] + sin(_living_time * 1.45 + float(i) * 0.65) * 0.032
				ln.rotation_degrees = _living_base_rot[i] + Vector3(0.0, 0.0, sin(_living_time * 1.15 + float(i) * 0.70) * 3.2)

		# Subtle interactive shimmer / living micro-breath on destructible blocker coatings
		for r: int in range(_blocker_nodes.size()):
			var b_row: Array = _blocker_nodes[r] as Array
			for c: int in range(b_row.size()):
				var bn: Node3D = b_row[c] as Node3D
				if bn != null and not bool(bn.get_meta("_tweening", false)):
					var ph: float = float(r * 7 + c * 3) * 0.65
					var breath: float = 1.0 + sin(_living_time * 2.1 + ph) * 0.022
					bn.scale = Vector3.ONE * breath
					bn.rotation_degrees = Vector3(sin(_living_time * 1.6 + ph) * 1.4, cos(_living_time * 1.4 + ph) * 1.8, 0.0)

	# Adaptive smart hint when player stalls on hard/tricky boards
	if state == State.IDLE and not GameState.is_game_over and not hints_paused and not tutorial_mode:
		if _hint_active_timer > 0.0:
			_hint_active_timer -= delta
			if _hint_active_timer <= 0.0:
				clear_active_hint()
		else:
			var diff: String = GameState.current_difficulty
			var is_stressed: bool = (diff == "hard" or GameState.moves_left <= 5)
			var max_hints: int = 3 if is_stressed else 2
			if _hints_shown_this_level < max_hints:
				var threshold: float = 6.0 if is_stressed else (7.5 if (diff == "medium" or GameState.blockers_remaining > 0) else 10.0)
				_idle_timer += delta
				if _idle_timer >= threshold:
					_trigger_smart_hint()


## Pauses or resumes idle hint tracking (used when modals/tutorial overlay are open).
func set_hints_paused(paused: bool) -> void:
	hints_paused = paused
	if paused:
		clear_active_hint()
		_idle_timer = 0.0


## Clears any currently blinking smart-hint pieces.
func clear_active_hint() -> void:
	_hint_active_timer = 0.0
	for c: Vector2i in _hint_cells:
		var p: Piece3D = _get_piece_node(c)
		if p != null:
			p.set_hint_active(false)
	_hint_cells.clear()


func _trigger_smart_hint() -> void:
	_idle_timer = 0.0
	var pair: Array[Vector2i] = model.find_smart_hint_move()
	if pair.size() < 2:
		return
	clear_active_hint()
	for pos: Vector2i in pair:
		var p: Piece3D = _get_piece_node(pos)
		if p != null:
			p.set_hint_active(true)
			_hint_cells.append(pos)
	if not _hint_cells.is_empty():
		_hints_shown_this_level += 1
		_hint_active_timer = 3.8


## Loads a lightweight deterministic 5x5 interactive board stage for the onboarding tutorial.
func load_tutorial_stage(stage_idx: int) -> void:
	tutorial_mode = true
	_tutorial_stage = stage_idx
	current_theme_id = "fruits"
	_pending_booster = ""
	booster_mode_changed.emit("")
	clear_active_hint()
	_idle_timer = 0.0

	var layout: Array = [
		[1, 2, 3, 4, 2],
		[3, 4, 0, 1, 3],
		[2, 0, 1, 0, 4],
		[4, 3, 2, 4, 1],
		[1, 2, 4, 3, 2],
	]
	var blockers: Array = []
	_tutorial_allowed_a = Vector2i(-1, -1)
	_tutorial_allowed_b = Vector2i(-1, -1)
	_tutorial_allowed_tap = Vector2i(-1, -1)

	if stage_idx == 0:
		_tutorial_allowed_a = Vector2i(2, 1)
		_tutorial_allowed_b = Vector2i(2, 2)
	elif stage_idx == 1:
		blockers = [[2, 3, 1]]
		_tutorial_allowed_a = Vector2i(2, 1)
		_tutorial_allowed_b = Vector2i(2, 2)
	else:
		blockers = [[2, 2, 1]]
		_tutorial_allowed_tap = Vector2i(2, 2)

	model.load_custom_grid(layout, blockers, 5)
	_clear_visuals()
	_build_board_tiles({})
	_spawn_all_pieces()
	_spawn_all_blockers()
	_prewarm_vfx_materials(5)
	_selected_cell = Vector2i(-1, -1)
	_is_dragging = false
	state = State.IDLE
	board_geometry_changed.emit()

	# Highlight scripted interactive cells visibly on the live 3D board
	var hilite: Array[Vector2i] = []
	if _tutorial_allowed_a != Vector2i(-1, -1):
		hilite.append(_tutorial_allowed_a)
	if _tutorial_allowed_b != Vector2i(-1, -1):
		hilite.append(_tutorial_allowed_b)
	if _tutorial_allowed_tap != Vector2i(-1, -1):
		hilite.append(_tutorial_allowed_tap)
	for hp: Vector2i in hilite:
		var pn: Piece3D = _get_piece_node(hp)
		if pn != null:
			pn.set_hint_active(true)
			_hint_cells.append(hp)


## Leaves interactive tutorial mode and clears scripted constraints.
func exit_tutorial_mode() -> void:
	tutorial_mode = false
	_tutorial_stage = -1
	_tutorial_allowed_a = Vector2i(-1, -1)
	_tutorial_allowed_b = Vector2i(-1, -1)
	_tutorial_allowed_tap = Vector2i(-1, -1)
	_pending_booster = ""
	booster_mode_changed.emit("")
	clear_active_hint()


## Projects a board cell center to 2D screen coordinates for animated tutorial pointers.
func world_cell_to_screen(cell: Vector2i) -> Vector2:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return Vector2.ZERO
	return cam.unproject_position(to_global(grid_to_world(cell)))


## Loads a level and world theme dictionary, resets GameState, and spawns 3D visuals.
func load_level_data(level_data: Dictionary, world_data: Dictionary) -> bool:
	if level_data.is_empty():
		return false

	_current_level_data = level_data
	_current_world_data = world_data

	var level_id: int = int(level_data.get("id", 1))
	var level_name: String = str(level_data.get("name", "Level %d" % level_id))
	var p_rows: int = int(level_data.get("rows", 8))
	var p_cols: int = int(level_data.get("cols", 8))
	var p_types: int = int(level_data.get("piece_types", 5))
	var max_moves: int = int(level_data.get("max_moves", 25))
	var target_score: int = int(level_data.get("target_score", 1500))
	var blocked_cells: Array = level_data.get("blocked_cells", [])
	var blocker_cells: Array = level_data.get("blocker_cells", [])
	var init_specials: Array = level_data.get("initial_specials", [])
	var difficulty: String = str(level_data.get("difficulty", "normal"))

	current_theme_id = str(world_data.get("theme_id", "fruits"))
	var world_name: String = str(world_data.get("name", "Frutalandia"))
	var world_index: int = int(world_data.get("world_index", 0))

	model.initialize(p_rows, p_cols, p_types, blocked_cells, -1, blocker_cells, init_specials)
	GameState.start_level(
		level_id,
		level_name,
		max_moves,
		target_score,
		world_name,
		current_theme_id,
		world_index,
		difficulty
	)
	GameState.set_initial_blockers(model.get_remaining_blockers())

	_pending_booster = ""
	booster_mode_changed.emit("")
	tutorial_mode = false
	_tutorial_stage = -1
	_idle_timer = 0.0
	_hints_shown_this_level = 0
	clear_active_hint()
	_clear_visuals()
	_build_board_tiles(world_data.get("board", {}) as Dictionary)
	_spawn_all_pieces()
	_spawn_all_blockers()
	_prewarm_vfx_materials(p_types)
	_selected_cell = Vector2i(-1, -1)
	_is_dragging = false
	state = State.IDLE
	board_geometry_changed.emit()
	call_deferred("_check_special_discoveries")
	return true


func _prewarm_vfx_materials(p_types: int) -> void:
	if _mesh_factory == null:
		return
	var tn: int = clampi(p_types, 4, 6)
	for pt: int in range(tn):
		_mesh_factory.get_candy_shatter_pack(current_theme_id, pt)
		var col: Color = _mesh_factory.get_candy_palette_color(current_theme_id, pt)
		_mesh_factory.get_blast_vfx_pack(col, "cryst_" + col.to_html(false))
		if _vfx_pool_root != null:
			var rkey: String = "%s_%d" % [current_theme_id, pt]
			if not _rain_pool.has(rkey):
				var arr: Array[Node3D] = []
				for _ri: int in range(2):
					var c: Node3D = _mesh_factory.build_candy_visual(current_theme_id, pt)
					c.visible = false
					_vfx_pool_root.add_child(c)
					arr.append(c)
				_rain_pool[rkey] = arr
	_mesh_factory.get_blast_vfx_pack(Color(0.88, 0.97, 1.0), "zap_ice")
	var rainbow: Array[Color] = [
		Color(1.0, 0.28, 0.46), Color(0.28, 0.88, 1.0), Color(0.44, 0.96, 0.54),
		Color(0.76, 0.40, 1.0), Color(1.0, 0.62, 0.22), Color(1.0, 0.88, 0.34),
	]
	for i: int in range(rainbow.size()):
		_mesh_factory.get_blast_vfx_pack(rainbow[i], "mandala_%d" % i)


## Backward-compatible loader from a standalone JSON level path.
func load_level_from_path(level_path: String) -> bool:
	if not FileAccess.file_exists(level_path):
		push_error("Level file not found: %s" % level_path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(level_path))
	if not (parsed is Dictionary):
		push_error("Invalid JSON in level file: %s" % level_path)
		return false
	return load_level_data(parsed as Dictionary, {
		"name": "Frutalandia",
		"world_index": 0,
		"theme_id": "fruits",
		"board": {},
	})


## Reloads the current level from cached data.
func restart_current_level() -> void:
	if not _current_level_data.is_empty():
		load_level_data(_current_level_data, _current_world_data)


## Triggers a board reshuffle from admin tools while IDLE.
func force_reshuffle() -> void:
	if state == State.IDLE:
		await _perform_reshuffle()
		state = State.IDLE


## Synchronizes BoardView3D state when GameState ends externally (e.g., Admin Console).
func sync_end_state() -> void:
	if GameState.is_game_over:
		_pending_booster = ""
		booster_mode_changed.emit("")
		state = State.GAME_OVER


## Activates an instant booster or toggles targeting mode for hammer / color_blast.
func activate_booster(booster_id: String) -> bool:
	if state != State.IDLE or (GameState.is_game_over and not tutorial_mode):
		return false

	if tutorial_mode:
		if _tutorial_stage == 2 and booster_id == "hammer":
			if _pending_booster == "hammer":
				_clear_booster_target()
			else:
				_clear_selection()
				_pending_booster = "hammer"
				booster_mode_changed.emit(_pending_booster)
			return true
		AudioManager.play_sfx("invalid")
		return false

	_idle_timer = 0.0
	clear_active_hint()
	if EconomyManager.get_booster_count(booster_id) <= 0:
		return false

	match booster_id:
		"extra_moves":
			if not EconomyManager.consume_booster("extra_moves"):
				return false
			_clear_booster_target()
			GameState.add_moves(5)
			AudioManager.play_sfx("win")
			_spawn_prismatic_mandala(Vector2i(model.cols / 2, model.rows / 2), 2.4)
			return true

		"shuffle":
			if not EconomyManager.consume_booster("shuffle"):
				return false
			_clear_booster_target()
			_clear_selection()
			await _perform_reshuffle()
			AudioManager.play_sfx("swap")
			state = State.IDLE
			return true

		"hammer", "color_blast", "spawn_striped", "spawn_wrapped", "spawn_color_bomb":
			if _pending_booster == booster_id:
				_clear_booster_target()
			else:
				_clear_selection()
				_pending_booster = booster_id
				booster_mode_changed.emit(_pending_booster)
			return true

		_:
			return false


## Converts board coordinates Vector2i(col, row) to local 3D world space.
func grid_to_world(pos: Vector2i) -> Vector3:
	var origin_x: float = -((model.cols - 1) * CELL_SIZE) * 0.5
	var origin_y: float = ((model.rows - 1) * CELL_SIZE) * 0.5
	return Vector3(origin_x + float(pos.x) * CELL_SIZE, origin_y - float(pos.y) * CELL_SIZE, 0.0)


## Converts local 3D world coordinates back to the nearest grid cell.
func world_to_grid(world_pos: Vector3) -> Vector2i:
	var origin_x: float = -((model.cols - 1) * CELL_SIZE) * 0.5
	var origin_y: float = ((model.rows - 1) * CELL_SIZE) * 0.5
	var col: int = roundi((world_pos.x - origin_x) / CELL_SIZE)
	var row: int = roundi((origin_y - world_pos.y) / CELL_SIZE)
	return Vector2i(col, row)


func _unhandled_input(event: InputEvent) -> void:
	if state != State.IDLE or (GameState.is_game_over and not tutorial_mode):
		return

	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if touch_event.pressed:
			if not tutorial_mode:
				_idle_timer = 0.0
				clear_active_hint()
			var cell: Vector2i = _screen_to_grid(touch_event.position)
			if _pending_booster != "":
				if model.is_in_bounds(cell) and model.get_cell(cell) >= 0:
					_execute_targeted_booster(cell)
				return

			if tutorial_mode and _tutorial_stage == 2:
				return

			if model.is_in_bounds(cell) and model.get_cell(cell) >= 0 and model.get_blocker(cell) == 0:
				_is_dragging = true
				_drag_start_cell = cell
				_drag_start_screen = touch_event.position
				_handle_cell_press(cell)
		else:
			_is_dragging = false
			_drag_start_cell = Vector2i(-1, -1)
	elif event is InputEventScreenDrag:
		if _pending_booster != "" or not _is_dragging or _drag_start_cell == Vector2i(-1, -1):
			return
		var drag_event: InputEventScreenDrag = event as InputEventScreenDrag
		var delta: Vector2 = drag_event.position - _drag_start_screen
		if delta.length() >= SWIPE_THRESHOLD_PX:
			_is_dragging = false
			var dir: Vector2i = Vector2i.ZERO
			if absf(delta.x) >= absf(delta.y):
				dir = Vector2i(1 if delta.x > 0.0 else -1, 0)
			else:
				dir = Vector2i(0, 1 if delta.y > 0.0 else -1)
			var target: Vector2i = _drag_start_cell + dir
			var origin: Vector2i = _drag_start_cell
			_drag_start_cell = Vector2i(-1, -1)
			_clear_selection()
			_attempt_swap(origin, target)


func _clear_booster_target() -> void:
	if _pending_booster != "":
		_pending_booster = ""
		booster_mode_changed.emit("")


func _execute_targeted_booster(cell: Vector2i) -> void:
	var booster_id: String = _pending_booster
	var p_type: int = model.get_cell(cell)
	if p_type < 0:
		return

	if tutorial_mode:
		if _tutorial_allowed_tap != Vector2i(-1, -1) and cell != _tutorial_allowed_tap:
			AudioManager.play_sfx("invalid")
			return
	else:
		if booster_id != "hammer" and model.get_blocker(cell) > 0:
			AudioManager.play_sfx("invalid")
			return
		if not EconomyManager.consume_booster(booster_id):
			_clear_booster_target()
			return

	_clear_booster_target()
	_is_dragging = false
	_drag_start_cell = Vector2i(-1, -1)
	_clear_selection()
	if tutorial_mode:
		clear_active_hint()

	if booster_id in ["spawn_striped", "spawn_wrapped", "spawn_color_bomb"]:
		state = State.RESOLVING
		var sp_new: int = BoardModel.SpecialType.COLOR_BOMB
		if booster_id == "spawn_striped":
			sp_new = BoardModel.SpecialType.STRIPED_H if (cell.y % 2 == 0) else BoardModel.SpecialType.STRIPED_V
		elif booster_id == "spawn_wrapped":
			sp_new = BoardModel.SpecialType.WRAPPED
		model.set_special(cell, sp_new)
		var existing_p: Piece3D = _get_piece_node(cell)
		var p_val: int = model.get_cell(cell)
		if existing_p == null:
			existing_p = _create_piece_node(p_val, cell, sp_new)
		else:
			existing_p.setup(_mesh_factory, current_theme_id, p_val, cell, sp_new)
		existing_p.set_rest_position(grid_to_world(cell))
		AudioManager.play_sfx("special_spawn")
		_spawn_ring_burst(cell, Color(1.0, 0.88, 0.34), 1.35)
		_vibrate_neighbors_around(cell, 1.8, 0.45)
		var forge_tw: Tween = existing_p.animate_forge_special()
		await forge_tw.finished
		state = State.IDLE
		call_deferred("_check_special_discoveries")
		return

	if booster_id == "hammer" and model.get_blocker(cell) > 0:
		state = State.RESOLVING
		var dmg_ev: Dictionary = model.damage_blocker_at(cell, 1)
		if bool(dmg_ev.get("damaged", false)):
			_handle_blocker_damage_events([dmg_ev])
		await _finish_board_resolution()
		if tutorial_mode:
			tutorial_booster_used.emit(booster_id)
		return

	var target_cells: Array[Vector2i] = []
	var shape_tag: String = "LINE_3"
	if booster_id == "color_blast":
		var target_t: int = model._pick_most_common_color() if model.get_special(cell) == BoardModel.SpecialType.COLOR_BOMB else p_type
		target_cells = model.find_cells_of_type(target_t)
		shape_tag = "LINE_3"
		var zap_col: Color = _mesh_factory.get_candy_palette_color(current_theme_id, target_t).lightened(0.25)
		_spawn_prismatic_mandala(cell, 2.5)
		for tc: Vector2i in target_cells:
			if tc != cell:
				_spawn_zap_beam(cell, tc, zap_col)
		AudioManager.play_sfx("color_zap")
	else:
		target_cells = [cell]
		shape_tag = "LINE_3"

	GameState.reset_combo()
	var synthetic_groups: Array[Dictionary] = [{
		"piece_type": p_type,
		"cells": target_cells,
		"shape": shape_tag,
		"is_horizontal": true,
	}]

	await _resolve_cascades(synthetic_groups, Vector2i(-1, -1), Vector2i(-1, -1), {})
	await _finish_board_resolution()


func _handle_cell_press(cell: Vector2i) -> void:
	if _selected_cell == Vector2i(-1, -1):
		_select_cell(cell)
		return

	if _selected_cell == cell:
		_clear_selection()
		return

	if model.are_adjacent(_selected_cell, cell):
		var origin: Vector2i = _selected_cell
		_is_dragging = false
		_drag_start_cell = Vector2i(-1, -1)
		_clear_selection()
		_attempt_swap(origin, cell)
		return

	_select_cell(cell)


func _select_cell(cell: Vector2i) -> void:
	_clear_selection()
	var piece: Piece3D = _get_piece_node(cell)
	if piece != null:
		_selected_cell = cell
		piece.set_selected(true)
		AudioManager.play_sfx("click", 1.1)


func _clear_selection() -> void:
	if _selected_cell != Vector2i(-1, -1):
		var prev: Piece3D = _get_piece_node(_selected_cell)
		if prev != null:
			prev.set_selected(false)
		_selected_cell = Vector2i(-1, -1)


func _attempt_swap(a: Vector2i, b: Vector2i) -> void:
	if state != State.IDLE or not model.can_swap(a, b):
		return

	if tutorial_mode:
		var matches_scripted: bool = (
			(a == _tutorial_allowed_a and b == _tutorial_allowed_b)
			or (a == _tutorial_allowed_b and b == _tutorial_allowed_a)
		)
		if not matches_scripted:
			AudioManager.play_sfx("invalid")
			return
		clear_active_hint()

	var piece_a: Piece3D = _get_piece_node(a)
	var piece_b: Piece3D = _get_piece_node(b)
	if piece_a == null or piece_b == null:
		return

	state = State.SWAPPING
	if not tutorial_mode:
		GameState.reset_combo()
	AudioManager.play_sfx("swap")

	var pos_a: Vector3 = grid_to_world(a)
	var pos_b: Vector3 = grid_to_world(b)

	piece_a.animate_swap_to(pos_b, 0.30, 0.15)
	var swap_tween: Tween = piece_b.animate_swap_to(pos_a, -0.22, 0.15)
	await swap_tween.finished

	var result: Dictionary = model.try_swap(a, b)
	if not result["valid"]:
		AudioManager.play_sfx("invalid")
		piece_a.animate_swap_to(pos_a, -0.20, 0.15)
		var revert_tween: Tween = piece_b.animate_swap_to(pos_b, 0.25, 0.15)
		await revert_tween.finished
		state = State.IDLE
		return

	_set_piece_node(a, piece_b)
	_set_piece_node(b, piece_a)
	piece_b.grid_pos = a
	piece_a.grid_pos = b
	piece_b.set_rest_position(pos_a)
	piece_a.set_rest_position(pos_b)

	if not tutorial_mode:
		GameState.consume_move()

	var initial_groups: Array[Dictionary] = result["groups"]
	var combo_info: Dictionary = result.get("combo_info", {}) as Dictionary
	await _resolve_cascades(initial_groups, a, b, combo_info)
	await _finish_board_resolution()
	if tutorial_mode:
		if _tutorial_stage == 0:
			tutorial_swap_completed.emit()
		elif _tutorial_stage == 1 and model.get_remaining_blockers() == 0:
			tutorial_blocker_broken.emit()


func _finish_board_resolution() -> void:
	if tutorial_mode:
		state = State.IDLE
		return
	if GameState.is_win_ready():
		await _play_victory_special_finale()
	elif not model.has_valid_moves():
		await _perform_reshuffle()

	var status: String = GameState.check_end_condition()
	if status == "WON":
		AudioManager.play_sfx("win")
	elif status == "LOST":
		AudioManager.play_sfx("lose")
	state = State.IDLE if status == "PLAYING" else State.GAME_OVER
	if status == "PLAYING":
		call_deferred("_check_special_discoveries")


func _play_victory_special_finale() -> void:
	state = State.RESOLVING
	var rem: Array[Vector2i] = model.find_remaining_specials()
	var burst_limit: int = mini(rem.size(), 4)
	for i: int in range(burst_limit):
		var sp_pos: Vector2i = rem[i]
		if model.get_special(sp_pos) == BoardModel.SpecialType.NONE:
			continue
		_spawn_candy_rain_shower(8)
		var finale_combo: Dictionary = {
			"type": "single_special",
			"origin": sp_pos,
			"a": sp_pos,
			"b": sp_pos,
			"color_type": model.get_cell(sp_pos),
		}
		await _resolve_cascades([], sp_pos, sp_pos, finale_combo, true)
		await get_tree().create_timer(0.12).timeout
	_spawn_candy_rain_shower(12)
	await get_tree().create_timer(0.28).timeout


func _resolve_cascades(
	initial_groups: Array[Dictionary],
	swap_a: Vector2i = Vector2i(-1, -1),
	swap_b: Vector2i = Vector2i(-1, -1),
	initial_combo_info: Dictionary = {},
	is_finale: bool = false
) -> void:
	var groups: Array[Dictionary] = initial_groups
	var combo_info: Dictionary = initial_combo_info
	var cur_swap_a: Vector2i = swap_a
	var cur_swap_b: Vector2i = swap_b
	var cascade_steps: int = 0

	while not groups.is_empty() or not combo_info.is_empty():
		cascade_steps += 1
		state = State.RESOLVING
		GameState.increment_combo()

		var forge_plans: Array[Dictionary] = []
		var exempt_forged: Dictionary = {}
		var seed_cells: Array[Vector2i] = []

		if not groups.is_empty():
			if not is_finale:
				forge_plans = model.plan_match_forges(groups, cur_swap_a, cur_swap_b)
				for fp: Dictionary in forge_plans:
					exempt_forged[fp["pos"] as Vector2i] = fp
			var seen_seed: Dictionary = {}
			for g: Dictionary in groups:
				var g_cells: Array[Vector2i] = g["cells"]
				if not tutorial_mode:
					GameState.add_match_score(g_cells.size(), str(g["shape"]))
				for cell: Vector2i in g_cells:
					if not seen_seed.has(cell):
						seen_seed[cell] = true
						seed_cells.append(cell)

		var wave: Dictionary = model.collect_blast_wave(seed_cells, combo_info, exempt_forged)
		var matched_cells: Array[Vector2i] = wave["clear_cells"] as Array[Vector2i]
		var direct_blockers: Array[Vector2i] = wave["direct_blocker_hits"] as Array[Vector2i]
		var blast_events: Array[Dictionary] = wave["blast_events"] as Array[Dictionary]
		var transformed: Array[Dictionary] = wave["transformed_cells"] as Array[Dictionary]

		if not transformed.is_empty():
			var origin_pos: Vector2i = combo_info.get("origin", Vector2i.ZERO) as Vector2i
			for tr: Dictionary in transformed:
				var tpos: Vector2i = tr["pos"] as Vector2i
				var tsp: int = int(tr["special_type"])
				var tpt: int = int(tr["piece_type"])
				var tp: Piece3D = _get_piece_node(tpos)
				if tp != null:
					tp.setup(_mesh_factory, current_theme_id, tpt, tpos, tsp)
					tp.set_rest_position(grid_to_world(tpos))
					tp.animate_forge_special()
				_spawn_zap_beam(origin_pos, tpos, Color(0.95, 0.72, 1.0))
			AudioManager.play_sfx("color_zap")
			await get_tree().create_timer(0.20).timeout

		# Play blast audio, explosions/lasers, camera shake, haptics & neighbor vibration!
		var has_blast: bool = not blast_events.is_empty()
		var had_mega_combo: bool = not combo_info.is_empty() and str(combo_info.get("type", "")) != "single_special"
		if not has_blast:
			var pop_pitch: float = 1.0 + minf(float(GameState.combo - 1) * 0.12, 0.85)
			AudioManager.play_sfx("pop", pop_pitch)
		else:
			_trigger_blast_wave_fx(blast_events, combo_info)

		if not tutorial_mode and not blast_events.is_empty():
			var extra_pts: int = maxi(matched_cells.size() - seed_cells.size(), 0) * 45
			if not combo_info.is_empty():
				extra_pts += 320
			if extra_pts > 0:
				GameState.add_raw_score(extra_pts)

		cur_swap_a = Vector2i(-1, -1)
		cur_swap_b = Vector2i(-1, -1)
		combo_info = {}

		var last_pop_tween: Tween = null
		var popping_nodes: Array[Piece3D] = []
		var blast_origin_cell := Vector2i(-1, -1)
		if not blast_events.is_empty():
			blast_origin_cell = blast_events[0].get("origin", Vector2i(-1, -1)) as Vector2i
		for cell: Vector2i in matched_cells:
			var piece: Piece3D = _get_piece_node(cell)
			if piece != null:
				_spawn_candy_shatter_fx(cell, piece.piece_type, piece.special_type, blast_origin_cell)
				last_pop_tween = piece.animate_pop(0.32 if not has_blast else 0.38)
				popping_nodes.append(piece)
				_set_piece_node(cell, null)

		# Damage BOTH blockers adjacent to clears AND blockers directly struck by special blasts
		var adj_dmg: Array[Dictionary] = model.damage_adjacent_blockers(matched_cells)
		var dir_dmg: Array[Dictionary] = model.damage_blockers_direct(direct_blockers, 1)
		var all_dmg: Array[Dictionary] = []
		var seen_dmg: Dictionary = {}
		for ev: Dictionary in dir_dmg + adj_dmg:
			var dpos: Vector2i = ev["pos"] as Vector2i
			if not seen_dmg.has(dpos):
				seen_dmg[dpos] = true
				all_dmg.append(ev)
		if not all_dmg.is_empty():
			_handle_blocker_damage_events(all_dmg)

		if last_pop_tween != null:
			await last_pop_tween.finished

		for p: Piece3D in popping_nodes:
			p.queue_free()

		if has_blast:
			await get_tree().create_timer(0.46 if had_mega_combo else 0.30).timeout

		model.clear_cells(matched_cells)

		# Forge new special pieces at their chosen match cells cleanly
		if not forge_plans.is_empty():
			AudioManager.play_sfx("special_spawn")
			for fp: Dictionary in forge_plans:
				var fpos: Vector2i = fp["pos"] as Vector2i
				var fsp: int = int(fp["special_type"])
				var fpt: int = int(fp["piece_type"])
				model.set_cell(fpos, fpt)
				model.set_special(fpos, fsp)
				var fpiece: Piece3D = _get_piece_node(fpos)
				if fpiece == null:
					fpiece = _create_piece_node(fpt, fpos, fsp)
				else:
					fpiece.setup(_mesh_factory, current_theme_id, fpt, fpos, fsp)
				fpiece.set_rest_position(grid_to_world(fpos))
				fpiece.animate_forge_special()
				_spawn_ring_burst(fpos, Color(1.0, 0.90, 0.40), 1.3)

		state = State.FALLING
		var longest_tween: Tween = null
		var max_dist: float = 0.0

		var fall_moves: Array[Dictionary] = model.apply_gravity()
		var moved_dests: Array[Vector2i] = []
		for mv: Dictionary in fall_moves:
			var from_pos: Vector2i = mv["from"]
			var to_pos: Vector2i = mv["to"]
			moved_dests.append(to_pos)
			var falling_piece: Piece3D = _get_piece_node(from_pos)
			if falling_piece != null:
				_set_piece_node(from_pos, null)
				_set_piece_node(to_pos, falling_piece)
				falling_piece.grid_pos = to_pos
				var dist: float = float(to_pos.y - from_pos.y)
				var tw: Tween = falling_piece.animate_fall_to(grid_to_world(to_pos), dist)
				if dist >= max_dist:
					max_dist = dist
					longest_tween = tw

		state = State.REFILLING
		var spawns: Array[Dictionary] = model.refill_empty_cells()
		for sp: Dictionary in spawns:
			var pos: Vector2i = sp["pos"]
			var p_type: int = int(sp["piece_type"])
			var drop_idx: int = int(sp["drop_index"])
			var new_piece: Piece3D = _create_piece_node(p_type, pos, 0)
			var start_row: int = -drop_idx
			new_piece.position = grid_to_world(Vector2i(pos.x, start_row))
			var dist: float = float(pos.y - start_row)
			var tw: Tween = new_piece.animate_fall_to(grid_to_world(pos), dist)
			if dist >= max_dist:
				max_dist = dist
				longest_tween = tw

		if longest_tween != null:
			await longest_tween.finished

		if is_finale and cascade_steps >= 2:
			break
		groups = model.find_match_groups()
		if not is_finale and groups.is_empty() and not moved_dests.is_empty():
			var grav_combo: Dictionary = model.find_gravity_special_collision(moved_dests)
			if not grav_combo.is_empty():
				var pa: Piece3D = _get_piece_node(grav_combo["a"] as Vector2i)
				var pb: Piece3D = _get_piece_node(grav_combo["b"] as Vector2i)
				if pa != null:
					pa.animate_forge_special()
				if pb != null:
					pb.animate_forge_special()
				await get_tree().create_timer(0.26).timeout
				combo_info = grav_combo


func _handle_blocker_damage_events(events: Array[Dictionary]) -> void:
	if events.is_empty():
		return

	var sfx_name: String = "ice_break"
	if current_theme_id == "choco_soda":
		sfx_name = "choco_melt"
	elif current_theme_id == "cotton_clouds":
		sfx_name = "cloud_poof"
	AudioManager.play_sfx(sfx_name)

	for ev: Dictionary in events:
		var pos: Vector2i = ev["pos"]
		var old_hp: int = int(ev["old_hp"])
		var new_hp: int = int(ev["new_hp"])
		if not tutorial_mode:
			GameState.add_raw_score(150 if new_hp == 0 else 80)
		_play_blocker_fx(pos, old_hp, new_hp)

	if not tutorial_mode:
		GameState.update_blockers_remaining(model.get_remaining_blockers())


func _play_blocker_fx(pos: Vector2i, _old_hp: int, new_hp: int) -> void:
	var existing: Node3D = _get_blocker_node(pos)
	var world_pos: Vector3 = grid_to_world(pos)

	# 1. Animate existing coating either melting/shattering away or dropping down to HP 1
	if existing != null:
		if new_hp == 0:
			_set_blocker_node(pos, null)
			var tw: Tween = existing.create_tween()
			tw.set_parallel(true)
			if current_theme_id == "choco_soda":
				# Chocolate melts downward and thins off the candy
				tw.tween_property(existing, "position:y", existing.position.y - 0.58, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw.tween_property(existing, "scale", Vector3(0.45, 1.35, 0.45), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.chain().tween_property(existing, "scale", Vector3.ZERO, 0.20)
			elif current_theme_id == "cotton_clouds":
				# Cloud cocoon puffs outward gently and dissipates
				tw.tween_property(existing, "scale", Vector3.ONE * 1.45, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.tween_property(existing, "position:y", existing.position.y + 0.22, 0.34)
				tw.chain().tween_property(existing, "scale", Vector3.ZERO, 0.18)
			else:
				# Crystal ice expands sharply and bursts into shards
				tw.tween_property(existing, "scale", Vector3.ONE * 1.24, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.chain().tween_property(existing, "scale", Vector3.ZERO, 0.12)
			tw.finished.connect(existing.queue_free)
		else:
			existing.queue_free()
			var replacement: Node3D = _mesh_factory.build_blocker_overlay(current_theme_id, new_hp)
			replacement.position = world_pos
			replacement.scale = Vector3.ONE * 1.18
			replacement.set_meta("_tweening", true)
			_blockers_root.add_child(replacement)
			_set_blocker_node(pos, replacement)
			var pop_tw: Tween = replacement.create_tween()
			pop_tw.tween_property(replacement, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pop_tw.finished.connect(func() -> void:
				if is_instance_valid(replacement):
					replacement.set_meta("_tweening", false)
			)

	# 2. Spawn themed 3D shards / chocolate drips / cloud puffs
	var shard_info: Dictionary = _mesh_factory.get_vfx_shard_mesh_and_mat(current_theme_id)
	var shard_mesh: Mesh = shard_info["mesh"] as Mesh
	var shard_mat: Material = shard_info["mat"] as Material

	for i: int in range(7):
		var particle := MeshInstance3D.new()
		particle.mesh = shard_mesh
		particle.material_override = shard_mat
		particle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particle.position = world_pos + Vector3(
			_vfx_rng.randf_range(-0.22, 0.22),
			_vfx_rng.randf_range(-0.18, 0.22),
			_vfx_rng.randf_range(0.10, 0.35)
		)
		_vfx_root.add_child(particle)

		var p_tw: Tween = particle.create_tween()
		p_tw.set_parallel(true)

		if current_theme_id == "choco_soda":
			# Glossy melted chocolate droplets pouring downward
			var dx: float = _vfx_rng.randf_range(-0.48, 0.48)
			var dy: float = _vfx_rng.randf_range(-0.95, -1.45)
			p_tw.tween_property(particle, "position", particle.position + Vector3(dx, dy, 0.18), 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			p_tw.tween_property(particle, "scale", Vector3(0.75, 1.35, 0.75), 0.16)
			p_tw.chain().tween_property(particle, "scale", Vector3.ZERO, 0.24)
		elif current_theme_id == "cotton_clouds":
			# Soft cotton puffs rising & floating away
			var angle: float = _vfx_rng.randf_range(0.0, TAU)
			var spread: float = _vfx_rng.randf_range(0.42, 0.85)
			var drift := Vector3(cos(angle) * spread, _vfx_rng.randf_range(0.35, 0.85), _vfx_rng.randf_range(0.2, 0.5))
			p_tw.tween_property(particle, "position", particle.position + drift, 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			p_tw.tween_property(particle, "scale", Vector3.ZERO, 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		else:
			# Crystalline ice shards tumbling outward in all directions
			var angle: float = (TAU / 7.0) * float(i) + _vfx_rng.randf_range(-0.25, 0.25)
			var speed_dist: float = _vfx_rng.randf_range(0.60, 1.05)
			var burst := Vector3(cos(angle) * speed_dist, sin(angle) * speed_dist - 0.18, _vfx_rng.randf_range(0.25, 0.60))
			p_tw.tween_property(particle, "position", particle.position + burst, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			p_tw.tween_property(particle, "rotation_degrees", Vector3(_vfx_rng.randf_range(-360, 360), _vfx_rng.randf_range(-360, 360), _vfx_rng.randf_range(-360, 360)), 0.38)
			p_tw.tween_property(particle, "scale", Vector3.ZERO, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

		p_tw.finished.connect(particle.queue_free)


func _perform_reshuffle() -> void:
	state = State.RESOLVING
	model.reshuffle()
	var last_tween: Tween = null
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos: Vector2i = Vector2i(c, r)
			if model.get_blocker(pos) > 0:
				continue
			var val: int = model.get_cell(pos)
			var sp_v: int = model.get_special(pos)
			var existing: Piece3D = _get_piece_node(pos)
			if val >= 0:
				if existing == null:
					existing = _create_piece_node(val, pos, sp_v)
				else:
					existing.setup(_mesh_factory, current_theme_id, val, pos, sp_v)
				existing.set_rest_position(grid_to_world(pos))
				existing.scale = Vector3.ONE * 0.2
				var tw: Tween = existing.create_tween()
				tw.tween_property(existing, "scale", Vector3.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				last_tween = tw
	if last_tween != null:
		await last_tween.finished


func _clear_visuals() -> void:
	for child in _tiles_root.get_children():
		child.queue_free()
	for child in _pieces_root.get_children():
		child.queue_free()
	for child in _blockers_root.get_children():
		child.queue_free()
	for child in _vfx_root.get_children():
		child.queue_free()

	for pd: Dictionary in _active_particles:
		var pn: MeshInstance3D = pd["node"] as MeshInstance3D
		if is_instance_valid(pn):
			pn.visible = false
			_particle_pool.append(pn)
	_active_particles.clear()

	for rd: Dictionary in _active_rain:
		var rn: Node3D = rd["node"] as Node3D
		var rkey: String = str(rd["key"])
		if is_instance_valid(rn):
			rn.visible = false
			var arr: Array = _rain_pool.get(rkey, []) as Array
			arr.append(rn)
			_rain_pool[rkey] = arr
	_active_rain.clear()

	_living_nodes.clear()
	_living_base_y.clear()
	_living_base_rot.clear()
	_living_time = 0.0

	_piece_nodes.clear()
	_blocker_nodes.clear()
	for _r: int in range(model.rows):
		var row_arr: Array = []
		row_arr.resize(model.cols)
		row_arr.fill(null)
		_piece_nodes.append(row_arr)

		var blk_arr: Array = []
		blk_arr.resize(model.cols)
		blk_arr.fill(null)
		_blocker_nodes.append(blk_arr)


func _register_living_nodes(nodes: Array) -> void:
	for n in nodes:
		if n is Node3D:
			var n3: Node3D = n as Node3D
			_living_nodes.append(n3)
			_living_base_y.append(n3.position.y)
			_living_base_rot.append(n3.rotation_degrees)


func _build_board_tiles(board_palette: Dictionary) -> void:
	var frame_color: Color = Color.from_string(str(board_palette.get("frame", "#543928")), Color(0.24, 0.16, 0.14))
	var col_a: Color = Color.from_string(str(board_palette.get("tile_a", "#3e5b46")), Color(0.22, 0.20, 0.40))
	var col_b: Color = Color.from_string(str(board_palette.get("tile_b", "#314a38")), Color(0.16, 0.14, 0.33))

	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(float(model.cols) * CELL_SIZE + 0.46, float(model.rows) * CELL_SIZE + 0.46, 0.28)
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = frame_color
	frame_mat.roughness = 0.48
	frame_mat.metallic = 0.12

	var frame := MeshInstance3D.new()
	frame.mesh = frame_mesh
	frame.material_override = frame_mat
	frame.position = Vector3(0.0, 0.0, -0.62)
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tiles_root.add_child(frame)

	var border_res: Dictionary = _mesh_factory.build_board_border_decor(current_theme_id, model.cols, model.rows, CELL_SIZE)
	_tiles_root.add_child(border_res["root"] as Node3D)
	_register_living_nodes(border_res["animated_nodes"] as Array)

	var tile_mesh := BoxMesh.new()
	tile_mesh.size = Vector3(CELL_SIZE * 0.90, CELL_SIZE * 0.90, 0.14)

	var mat_even := StandardMaterial3D.new()
	mat_even.albedo_color = col_a
	mat_even.roughness = 0.45

	var mat_odd := StandardMaterial3D.new()
	mat_odd.albedo_color = col_b
	mat_odd.roughness = 0.45

	var mat_obstacle_pad := StandardMaterial3D.new()
	mat_obstacle_pad.albedo_color = frame_color.darkened(0.32)
	mat_obstacle_pad.roughness = 0.68

	var blocked_set: Dictionary = {}
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos: Vector2i = Vector2i(c, r)
			var tile := MeshInstance3D.new()
			tile.mesh = tile_mesh
			tile.position = grid_to_world(pos) + Vector3(0.0, 0.0, -0.44)
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

			if model.get_cell(pos) == BoardModel.BLOCKED:
				tile.material_override = mat_obstacle_pad
				_tiles_root.add_child(tile)
				blocked_set[pos] = true
			else:
				tile.material_override = mat_even if ((r + c) % 2 == 0) else mat_odd
				_tiles_root.add_child(tile)

	# Group adjacent BLOCKED cells via 4-connected BFS into continuous organic 3D clusters
	var visited: Dictionary = {}
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for key in blocked_set.keys():
		var start_pos: Vector2i = key as Vector2i
		if visited.has(start_pos):
			continue
		var queue: Array[Vector2i] = [start_pos]
		visited[start_pos] = true
		var cluster_cells: Array[Vector2i] = []
		var cluster_positions: Array[Vector3] = []
		while not queue.is_empty():
			var curr: Vector2i = queue.pop_front()
			cluster_cells.append(curr)
			cluster_positions.append(grid_to_world(curr) + Vector3(0.0, 0.0, -0.14))
			for d: Vector2i in dirs:
				var nb: Vector2i = curr + d
				if blocked_set.has(nb) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)

		var obs_res: Dictionary = _mesh_factory.build_obstacle_cluster(
			current_theme_id,
			cluster_cells,
			cluster_positions,
			CELL_SIZE
		)
		_tiles_root.add_child(obs_res["root"] as Node3D)
		_register_living_nodes(obs_res["animated_nodes"] as Array)


func _spawn_all_pieces() -> void:
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos: Vector2i = Vector2i(c, r)
			var val: int = model.get_cell(pos)
			if val >= 0:
				var sp_t: int = model.get_special(pos)
				var piece: Piece3D = _create_piece_node(val, pos, sp_t)
				piece.set_rest_position(grid_to_world(pos))


func _spawn_all_blockers() -> void:
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos: Vector2i = Vector2i(c, r)
			var hp: int = model.get_blocker(pos)
			if hp > 0:
				var overlay: Node3D = _mesh_factory.build_blocker_overlay(current_theme_id, hp)
				overlay.position = grid_to_world(pos)
				_blockers_root.add_child(overlay)
				_set_blocker_node(pos, overlay)


func _create_piece_node(p_type: int, pos: Vector2i, sp_type: int = 0) -> Piece3D:
	var piece := Piece3D.new()
	_pieces_root.add_child(piece)
	piece.setup(_mesh_factory, current_theme_id, p_type, pos, sp_type)
	_set_piece_node(pos, piece)
	return piece


func _check_special_discoveries() -> void:
	if tutorial_mode or GameState.is_game_over or state != State.IDLE:
		return
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos := Vector2i(c, r)
			var sp: int = model.get_special(pos)
			if sp != BoardModel.SpecialType.NONE:
				var cat: String = BoardModel.special_category(sp)
				if cat != "" and not ProgressManager.has_seen_special(cat):
					special_discovered.emit(cat, pos)
					return


func _trigger_blast_wave_fx(blast_events: Array[Dictionary], combo_info: Dictionary) -> void:
	var has_combo: bool = not combo_info.is_empty() and str(combo_info.get("type", "")) != "color_single"
	var max_shake: float = 0.0
	var played_sfx: bool = false

	for ev: Dictionary in blast_events:
		var etype: String = str(ev.get("type", ""))
		var origin: Vector2i = ev.get("origin", Vector2i.ZERO) as Vector2i
		var rad: float = float(ev.get("radius", 2.2))

		if not played_sfx:
			played_sfx = true
			if has_combo or etype == "double_color_bomb" or etype == "double_wrapped":
				AudioManager.play_sfx("mega_combo")
			elif etype == "wrapped":
				AudioManager.play_sfx("wrapped_boom")
			elif etype in ["color_single", "color_striped", "color_wrapped"]:
				AudioManager.play_sfx("color_zap")
			else:
				AudioManager.play_sfx("striped_blast")

		var pt: int = int(ev.get("piece_type", 0))
		var candy_col: Color = _mesh_factory.get_candy_palette_color(current_theme_id, pt).lightened(0.12)
		match etype:
			"striped_h":
				_spawn_laser_beam(origin, true, candy_col, 1.05, true)
				_spawn_ring_burst(origin, candy_col.lightened(0.25), 1.75)
				_vibrate_neighbors_around(origin, 2.2, 0.75)
				max_shake = maxf(max_shake, 0.08)
			"striped_v":
				_spawn_laser_beam(origin, false, candy_col, 1.05, true)
				_spawn_ring_burst(origin, candy_col.lightened(0.25), 1.75)
				_vibrate_neighbors_around(origin, 2.2, 0.75)
				max_shake = maxf(max_shake, 0.08)
			"double_striped":
				_spawn_laser_beam(origin, true, Color(0.26, 0.92, 1.0), 1.38, true)
				_spawn_laser_beam(origin, false, Color(1.0, 0.36, 0.68), 1.38, true)
				_spawn_prismatic_mandala(origin, 2.2)
				_spawn_candy_rain_shower(8)
				_vibrate_neighbors_around(origin, 3.0, 1.05)
				max_shake = maxf(max_shake, 0.14)
			"wrapped":
				var wrap_col: Color = candy_col if pt >= 0 else Color(0.98, 0.34, 0.62)
				_spawn_explosion_sphere(origin, wrap_col, 2.25)
				_spawn_ring_burst(origin, wrap_col.lightened(0.32), 2.7)
				_spawn_ring_burst(origin, Color(0.45, 0.96, 1.0), 1.85)
				_vibrate_neighbors_around(origin, 2.8, 1.05)
				max_shake = maxf(max_shake, 0.13)
			"double_wrapped":
				_spawn_explosion_sphere(origin, Color(0.98, 0.28, 0.56), 3.6)
				_spawn_ring_burst(origin, Color(0.42, 0.94, 1.0), 4.1)
				_spawn_ring_burst(origin, Color(1.0, 0.56, 0.88), 3.0)
				_spawn_prismatic_mandala(origin, 2.8)
				_spawn_candy_rain_shower(10)
				_vibrate_neighbors_around(origin, 4.2, 1.35)
				max_shake = maxf(max_shake, 0.22)
			"striped_wrapped":
				var lane_cols: Array[Color] = [Color(0.30, 0.92, 1.0), Color(1.0, 0.42, 0.74), Color(0.68, 0.98, 0.44)]
				var li: int = 0
				for d: int in [-1, 0, 1]:
					var lc: Color = lane_cols[li % lane_cols.size()]
					li += 1
					_spawn_laser_beam(Vector2i(origin.x, clampi(origin.y + d, 0, model.rows - 1)), true, lc, 1.38, d == 0)
					_spawn_laser_beam(Vector2i(clampi(origin.x + d, 0, model.cols - 1), origin.y), false, lc, 1.38, d == 0)
				_spawn_explosion_sphere(origin, Color(0.96, 0.36, 0.72), 2.9)
				_spawn_candy_rain_shower(10)
				_vibrate_neighbors_around(origin, 3.6, 1.25)
				max_shake = maxf(max_shake, 0.19)
			"color_single", "color_striped", "color_wrapped":
				var targets: Array = ev.get("cells", []) as Array
				var ct: int = int(ev.get("color_type", 0))
				var zap_col: Color = _mesh_factory.get_candy_palette_color(current_theme_id, ct).lightened(0.25)
				for tp: Variant in targets:
					if tp is Vector2i:
						_spawn_zap_beam(origin, tp as Vector2i, zap_col)
				_spawn_prismatic_mandala(origin, rad * 1.15)
				_spawn_ring_burst(origin, zap_col, rad * 1.25)
				if etype != "color_single":
					_spawn_candy_rain_shower(10)
				_vibrate_neighbors_around(origin, 4.0, 1.05)
				max_shake = maxf(max_shake, 0.16)
			"double_color_bomb":
				_spawn_explosion_sphere(origin, Color(0.84, 0.56, 1.0), 5.0)
				_spawn_prismatic_mandala(origin, 4.4)
				_spawn_ring_burst(origin, Color(0.45, 0.95, 1.0), 5.6)
				_spawn_ring_burst(origin, Color(1.0, 0.42, 0.76), 4.4)
				_spawn_candy_rain_shower(14)
				_vibrate_neighbors_around(origin, 10.0, 1.55)
				max_shake = maxf(max_shake, 0.28)

	if max_shake > 0.01:
		screen_shake_requested.emit(max_shake, 0.28)
		if OS.has_feature("mobile") and max_shake >= 0.11:
			Input.vibrate_handheld(35)


func _vibrate_neighbors_around(origin: Vector2i, max_cell_dist: float, strength: float) -> void:
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos := Vector2i(c, r)
			if pos == origin:
				continue
			var p: Piece3D = _get_piece_node(pos)
			if p == null:
				continue
			var diff := Vector2(float(pos.x - origin.x), float(origin.y - pos.y))
			var d: float = diff.length()
			if d <= max_cell_dist:
				var falloff: float = clampf(1.0 - (d / (max_cell_dist + 0.5)), 0.28, 1.0)
				p.animate_shockwave_shake(diff, strength * falloff)


func _spawn_ring_burst(origin: Vector2i, col: Color, max_scale: float) -> void:
	var pack: Dictionary = _mesh_factory.get_blast_vfx_pack(col, "ring_" + col.to_html(false))
	var ring := MeshInstance3D.new()
	ring.mesh = pack["ring"] as Mesh
	ring.material_override = pack["mat"] as Material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = grid_to_world(origin) + Vector3(0.0, 0.0, 0.30)
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring.scale = Vector3.ONE * 0.25
	_vfx_root.add_child(ring)
	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * max_scale, 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(ring, "scale", Vector3.ZERO, 0.18)
	tw.finished.connect(ring.queue_free)


func _spawn_pooled_particle(
	mesh: Mesh,
	mat: Material,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	s0: Vector3,
	rot0: Vector3,
	rot_vel: Vector3,
	t_peak: float,
	dur: float,
	pop_in: bool = false
) -> void:
	if _vfx_pool_root == null:
		return
	var node: MeshInstance3D
	if _particle_pool.is_empty():
		node = MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vfx_pool_root.add_child(node)
	else:
		node = _particle_pool.pop_back() as MeshInstance3D
	node.mesh = mesh
	node.material_override = mat
	node.position = p0
	node.rotation_degrees = rot0
	node.scale = s0 * (0.25 if pop_in else 1.0)
	node.visible = true
	_active_particles.append({
		"node": node,
		"p0": p0,
		"p1": p1,
		"p2": p2,
		"s0": s0,
		"rot_vel": rot_vel,
		"t": 0.0,
		"t_peak": t_peak,
		"dur": dur,
		"pop_in": pop_in,
	})


func _step_pooled_vfx(delta: float) -> void:
	var pi: int = _active_particles.size() - 1
	while pi >= 0:
		var pd: Dictionary = _active_particles[pi]
		var node: MeshInstance3D = pd["node"] as MeshInstance3D
		var t: float = float(pd["t"]) + delta
		var dur: float = float(pd["dur"])
		if not is_instance_valid(node) or t >= dur:
			if is_instance_valid(node):
				node.visible = false
				_particle_pool.append(node)
			_active_particles.remove_at(pi)
			pi -= 1
			continue
		pd["t"] = t
		var t_peak: float = float(pd["t_peak"])
		var p0: Vector3 = pd["p0"] as Vector3
		var p1: Vector3 = pd["p1"] as Vector3
		var p2: Vector3 = pd["p2"] as Vector3
		var s0: Vector3 = pd["s0"] as Vector3
		if t_peak > 0.0:
			if t <= t_peak:
				var u: float = t / t_peak
				var e: float = 1.0 - (1.0 - u) * (1.0 - u)
				node.position = p0.lerp(p1, e)
				node.scale = s0
			else:
				var u2: float = (t - t_peak) / maxf(dur - t_peak, 0.01)
				var e2: float = u2 * u2
				node.position = p1.lerp(p2, e2)
				node.scale = s0 * (1.0 - u2)
		else:
			var u: float = t / dur
			var inv: float = 1.0 - u
			var e: float = 1.0 - inv * inv * inv
			node.position = p0.lerp(p2, e)
			if u > 0.75:
				node.scale = s0 * ((1.0 - u) / 0.25)
			elif bool(pd["pop_in"]) and u < 0.18:
				node.scale = s0 * lerpf(0.25, 1.0, u / 0.18)
			else:
				node.scale = s0
		node.rotation_degrees += (pd["rot_vel"] as Vector3) * delta
		pi -= 1

	var ri: int = _active_rain.size() - 1
	while ri >= 0:
		var rd: Dictionary = _active_rain[ri]
		var rn: Node3D = rd["node"] as Node3D
		var rt: float = float(rd["t"]) + delta
		var rdur: float = float(rd["dur"])
		if not is_instance_valid(rn) or rt >= rdur:
			if is_instance_valid(rn):
				rn.visible = false
				var rkey: String = str(rd["key"])
				var arr: Array = _rain_pool.get(rkey, []) as Array
				arr.append(rn)
				_rain_pool[rkey] = arr
			_active_rain.remove_at(ri)
			ri -= 1
			continue
		rd["t"] = rt
		var u: float = rt / rdur
		rn.position = (rd["p0"] as Vector3).lerp(rd["p1"] as Vector3, u * u)
		rn.rotation_degrees += (rd["rot_vel"] as Vector3) * delta
		ri -= 1


func _spawn_candy_shatter_fx(cell: Vector2i, piece_type: int, special_type: int, blast_origin: Vector2i = Vector2i(-1, -1)) -> void:
	var pack: Dictionary = _mesh_factory.get_candy_shatter_pack(current_theme_id, piece_type)
	var chunk_mesh: Mesh = pack["chunk"] as Mesh
	var spark_mesh: Mesh = pack["spark"] as Mesh
	var chunk_mat: Material = pack["mat"] as Material
	var spark_mat: Material = pack["spark_mat"] as Material
	var center_w: Vector3 = grid_to_world(cell) + Vector3(0.0, 0.0, 0.36)
	var push_dir := Vector2.ZERO
	if blast_origin.x >= 0 and cell != blast_origin:
		push_dir = Vector2(float(cell.x - blast_origin.x), float(blast_origin.y - cell.y)).normalized() * 0.55

	var is_mob: bool = OS.has_feature("mobile")
	var shard_count: int = (6 if special_type > 0 else 4) if is_mob else (9 if special_type > 0 else 7)
	for i: int in range(shard_count):
		var is_spark: bool = (i >= shard_count - 2)
		var p0: Vector3 = center_w + Vector3(randf_range(-0.18, 0.18), randf_range(-0.18, 0.18), randf_range(0.05, 0.28))
		var rot0 := Vector3(randf_range(0.0, 360.0), randf_range(0.0, 360.0), randf_range(0.0, 360.0))
		var s0 := Vector3(randf_range(0.85, 1.35), randf_range(0.75, 1.25), randf_range(0.85, 1.30))
		var angle: float = (TAU * float(i) / float(shard_count)) + randf_range(-0.32, 0.32)
		var spd: float = randf_range(0.72, 1.38) * (1.25 if special_type > 0 else 1.0)
		var vx: float = cos(angle) * spd + push_dir.x * 0.90
		var vy: float = sin(angle) * spd * 0.85 + 0.55 + push_dir.y * 0.65
		var vz: float = randf_range(0.45, 1.10)
		var peak_pos: Vector3 = p0 + Vector3(vx * 0.55, vy * 0.62, vz * 0.72)
		var fall_pos: Vector3 = p0 + Vector3(vx * 1.10, vy * 0.40 - 1.15, vz)
		var rot_vel := Vector3(randf_range(-460.0, 460.0), randf_range(-460.0, 460.0), randf_range(-510.0, 510.0))
		_spawn_pooled_particle(
			spark_mesh if is_spark else chunk_mesh,
			spark_mat if is_spark else chunk_mat,
			p0, peak_pos, fall_pos, s0, rot0, rot_vel, 0.30, 0.74
		)


func _spawn_explosion_sphere(origin: Vector2i, col: Color, max_scale: float) -> void:
	var pack: Dictionary = _mesh_factory.get_blast_vfx_pack(col, "cryst_" + col.to_html(false))
	var sph := MeshInstance3D.new()
	sph.mesh = pack["sphere"] as Mesh
	sph.material_override = pack["soft_mat"] as Material
	sph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var base_w: Vector3 = grid_to_world(origin) + Vector3(0.0, 0.0, 0.24)
	sph.position = base_w
	sph.scale = Vector3.ONE * 0.30
	_vfx_root.add_child(sph)
	var tw: Tween = sph.create_tween()
	tw.tween_property(sph, "scale", Vector3.ONE * (max_scale * 0.85), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sph, "scale", Vector3.ZERO, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.finished.connect(sph.queue_free)

	# Rich multi-particle fountain: 3D crystal stars & glowing sugar droplets (pooled, zero Tweens!)
	var star_mesh: Mesh = pack["star"] as Mesh
	var spark_mesh: Mesh = pack["spark"] as Mesh
	var core_mat: Material = pack["core_mat"] as Material
	var p_mat: Material = pack["mat"] as Material
	var cnt: int = 10 if OS.has_feature("mobile") else 16
	for k: int in range(cnt):
		var p0: Vector3 = base_w + Vector3(randf_range(-0.12, 0.12), randf_range(-0.12, 0.12), 0.22)
		var rot0 := Vector3(randf_range(0.0, 180.0), randf_range(0.0, 180.0), randf_range(0.0, 360.0))
		var s0: Vector3 = Vector3.ONE * randf_range(0.95, 1.55)
		var ang: float = TAU * float(k) / float(cnt) + randf_range(-0.16, 0.16)
		var dist: float = max_scale * randf_range(0.45, 1.05)
		var p2: Vector3 = base_w + Vector3(cos(ang) * dist, sin(ang) * dist, randf_range(0.35, 0.85))
		_spawn_pooled_particle(
			star_mesh if (k % 2 == 0) else spark_mesh,
			core_mat if (k % 3 == 0) else p_mat,
			p0, p0, p2, s0, rot0, Vector3(310.0, 360.0, 440.0), 0.0, 0.72
		)


func _spawn_laser_beam(origin: Vector2i, horizontal: bool, col: Color, thickness: float = 1.0, spawn_helix: bool = true) -> void:
	var prism_cols: Array[Color] = [
		col,
		Color.from_hsv(fmod(col.h + 0.13, 1.0), clampf(col.s * 0.85, 0.35, 0.95), 1.0),
		Color.from_hsv(fmod(col.h + 0.87, 1.0), clampf(col.s * 0.80, 0.35, 0.95), 1.0),
		Color(0.88, 0.97, 1.0),
	]
	var packs: Array[Dictionary] = []
	for pc: Color in prism_cols:
		packs.append(_mesh_factory.get_blast_vfx_pack(pc, "cryst_" + pc.to_html(false)))
	var main_pack: Dictionary = packs[0]

	var span: float = (float(model.cols) if horizontal else float(model.rows)) * CELL_SIZE + 0.8
	var center_w: Vector3 = grid_to_world(origin) + Vector3(0.0, 0.0, 0.28)
	if horizontal:
		center_w.x = 0.0
	else:
		center_w.y = 0.0

	var glint := MeshInstance3D.new()
	glint.mesh = main_pack["beam"] as Mesh
	glint.material_override = main_pack["soft_mat"] as Material
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.position = center_w
	if horizontal:
		glint.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	var g_th: float = thickness * 0.09
	glint.scale = Vector3(g_th, 0.1, g_th)
	_vfx_root.add_child(glint)
	var gtw: Tween = glint.create_tween()
	gtw.tween_property(glint, "scale", Vector3(g_th * 1.4, span, g_th * 1.4), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	gtw.tween_property(glint, "scale", Vector3(0.005, span, 0.005), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	gtw.finished.connect(glint.queue_free)

	var is_mob_l: bool = OS.has_feature("mobile")
	var prism_cnt: int = (6 if is_mob_l else 10) if spawn_helix else (4 if is_mob_l else 6)
	for p_idx: int in range(prism_cnt):
		var pk: Dictionary = packs[p_idx % packs.size()]
		var frac_p: float = (float(p_idx) + 0.5) / float(prism_cnt) - 0.5
		var base_p: Vector3 = center_w + (Vector3(frac_p * span * 0.86, randf_range(-0.10, 0.10), 0.06) if horizontal else Vector3(randf_range(-0.10, 0.10), frac_p * span * 0.86, 0.06))
		var rot0 := Vector3(randf_range(-25.0, 25.0), randf_range(0.0, 90.0), (90.0 if horizontal else 0.0) + randf_range(-18.0, 18.0))
		var p_off: float = randf_range(-0.42, 0.42)
		var p_end: Vector3 = base_p + (Vector3(0.0, p_off, randf_range(0.20, 0.48)) if horizontal else Vector3(p_off, 0.0, randf_range(0.20, 0.48)))
		_spawn_pooled_particle(
			pk["crystal"] as Mesh, pk["crystal_mat"] as Material,
			base_p, base_p, p_end, Vector3.ONE * (1.25 * thickness), rot0, Vector3(240.0, 340.0, 260.0), 0.0, 0.68, true
		)

	var origin_w: Vector3 = grid_to_world(origin) + Vector3(0.0, 0.0, 0.44)
	for dir_s: float in [-1.0, 1.0]:
		var end_pos: Vector3 = origin_w + (Vector3(dir_s * span * 0.55, 0.0, 0.0) if horizontal else Vector3(0.0, dir_s * span * 0.55, 0.0))
		_spawn_pooled_particle(
			main_pack["star"] as Mesh, packs[3]["crystal_mat"] as Material,
			origin_w, origin_w, end_pos, Vector3.ONE * (1.55 * thickness), Vector3.ZERO, Vector3(75.0, 100.0, dir_s * 720.0), 0.0, 0.60
		)

	var particle_cnt: int = (14 if is_mob_l else 28) if spawn_helix else (8 if is_mob_l else 14)
	for h: int in range(particle_cnt):
		var pk: Dictionary = packs[h % packs.size()]
		var frac: float = (float(h) + 0.5) / float(particle_cnt) - 0.5
		var off_perp: float = randf_range(-0.78, 0.78)
		var mod3: int = h % 3
		var start_p: Vector3 = center_w + (Vector3(frac * span * 0.90, randf_range(-0.22, 0.22), 0.30) if horizontal else Vector3(randf_range(-0.22, 0.22), frac * span * 0.90, 0.30))
		var end_p: Vector3 = start_p + (Vector3(randf_range(-0.28, 0.28), off_perp, randf_range(0.28, 0.75)) if horizontal else Vector3(off_perp, randf_range(-0.28, 0.28), randf_range(0.28, 0.75)))
		var rot0 := Vector3(randf_range(0.0, 180.0), randf_range(0.0, 180.0), randf_range(0.0, 360.0))
		_spawn_pooled_particle(
			(pk["crystal"] if mod3 == 0 else (pk["star"] if mod3 == 1 else pk["spark"])) as Mesh,
			(pk["crystal_mat"] if mod3 != 2 else pk["core_mat"]) as Material,
			start_p, start_p, end_p, Vector3.ONE * randf_range(0.82, 1.38), rot0, Vector3(330.0, 400.0, 470.0), 0.0, 0.70
		)


func _spawn_prismatic_mandala(origin: Vector2i, max_scale: float) -> void:
	var rainbow: Array[Color] = [
		Color(1.0, 0.28, 0.46),
		Color(0.28, 0.88, 1.0),
		Color(0.44, 0.96, 0.54),
		Color(0.76, 0.40, 1.0),
		Color(1.0, 0.62, 0.22),
		Color(1.0, 0.88, 0.34),
	]
	var center_w: Vector3 = grid_to_world(origin) + Vector3(0.0, 0.0, 0.32)
	for i: int in range(6):
		var col: Color = rainbow[i]
		var pack: Dictionary = _mesh_factory.get_blast_vfx_pack(col, "mandala_%d" % i)
		var ang: float = TAU * float(i) / 6.0
		var dest: Vector3 = center_w + Vector3(cos(ang) * max_scale * 0.82, sin(ang) * max_scale * 0.82, 0.28)
		_spawn_pooled_particle(
			pack["spark"] as Mesh, pack["mat"] as Material,
			center_w, center_w, dest, Vector3(1.2, 2.2, 1.2), Vector3(0.0, 0.0, rad_to_deg(ang)), Vector3(320.0, 420.0, 370.0), 0.0, 0.56
		)


func _spawn_candy_rain_shower(count: int = 12) -> void:
	if _vfx_pool_root == null or _mesh_factory == null:
		return
	var types_n: int = clampi(model.piece_types, 4, 6)
	var cap: int = mini(count, 6 if OS.has_feature("mobile") else 10)
	for i: int in range(cap):
		var pt: int = i % types_n
		var rkey: String = "%s_%d" % [current_theme_id, pt]
		var arr: Array = _rain_pool.get(rkey, []) as Array
		var candy: Node3D
		if arr.is_empty():
			candy = _mesh_factory.build_candy_visual(current_theme_id, pt)
			_vfx_pool_root.add_child(candy)
		else:
			candy = arr.pop_back() as Node3D
		candy.scale = Vector3.ONE * randf_range(0.45, 0.72)
		var sx: float = randf_range(-4.2, 4.2)
		var sy: float = randf_range(5.4, 8.2) + float(i) * 0.16
		var sz: float = randf_range(0.9, 2.6)
		var p0 := Vector3(sx, sy, sz)
		var p1 := Vector3(sx + randf_range(-1.9, 1.9), randf_range(-8.4, -7.2), sz)
		candy.position = p0
		candy.rotation_degrees = Vector3(randf_range(0.0, 360.0), randf_range(0.0, 360.0), randf_range(0.0, 360.0))
		candy.visible = true
		var dur: float = randf_range(0.85, 1.35)
		var rot_vel := Vector3(randf_range(-340.0, 340.0), randf_range(-360.0, 360.0), randf_range(-340.0, 340.0)) / dur
		_active_rain.append({
			"node": candy,
			"key": rkey,
			"p0": p0,
			"p1": p1,
			"rot_vel": rot_vel,
			"t": 0.0,
			"dur": dur,
		})


func _spawn_zap_beam(from_cell: Vector2i, to_cell: Vector2i, col: Color) -> void:
	var pack: Dictionary = _mesh_factory.get_blast_vfx_pack(col, "cryst_" + col.to_html(false))
	var ice_pack: Dictionary = _mesh_factory.get_blast_vfx_pack(Color(0.86, 0.96, 1.0), "zap_ice")
	var p0: Vector3 = grid_to_world(from_cell) + Vector3(0.0, 0.0, 0.28)
	var p1: Vector3 = grid_to_world(to_cell) + Vector3(0.0, 0.0, 0.28)
	var diff: Vector3 = p1 - p0
	var length: float = maxf(diff.length(), 0.2)

	# Delicate crystalline filament + spinning crystal shards along the arc (pooled!)
	var beam := MeshInstance3D.new()
	beam.mesh = pack["beam"] as Mesh
	beam.material_override = pack["soft_mat"] as Material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = (p0 + p1) * 0.5
	var angle: float = atan2(diff.y, diff.x) - PI * 0.5
	beam.rotation = Vector3(0.0, 0.0, angle)
	beam.scale = Vector3(0.14, length, 0.14)
	_vfx_root.add_child(beam)
	var tw: Tween = beam.create_tween()
	tw.tween_property(beam, "scale", Vector3(0.24, length, 0.24), 0.22)
	tw.tween_property(beam, "scale", Vector3(0.005, length, 0.005), 0.30)
	tw.finished.connect(beam.queue_free)

	var shard_n: int = 4 if OS.has_feature("mobile") else 6
	for s_idx: int in range(shard_n):
		var t: float = float(s_idx + 1) / float(shard_n + 1)
		var pk: Dictionary = pack if (s_idx % 2 == 0) else ice_pack
		var sp_pos: Vector3 = p0.lerp(p1, t) + Vector3(randf_range(-0.14, 0.14), randf_range(-0.14, 0.14), 0.08)
		var sp_end: Vector3 = sp_pos + Vector3(randf_range(-0.22, 0.22), randf_range(-0.22, 0.22), 0.25)
		_spawn_pooled_particle(
			(pk["crystal"] if s_idx % 2 == 0 else pk["star"]) as Mesh,
			pk["crystal_mat"] as Material,
			sp_pos, sp_pos, sp_end, Vector3.ONE * randf_range(0.75, 1.15), Vector3.ZERO, Vector3(360.0, 460.0, 520.0), 0.0, 0.52
		)

	_spawn_ring_burst(to_cell, col, 1.05)


func _get_piece_node(pos: Vector2i) -> Piece3D:
	if not model.is_in_bounds(pos):
		return null
	return _piece_nodes[pos.y][pos.x] as Piece3D


func _set_piece_node(pos: Vector2i, piece: Piece3D) -> void:
	if model.is_in_bounds(pos):
		_piece_nodes[pos.y][pos.x] = piece


func _get_blocker_node(pos: Vector2i) -> Node3D:
	if not model.is_in_bounds(pos):
		return null
	return _blocker_nodes[pos.y][pos.x] as Node3D


func _set_blocker_node(pos: Vector2i, node: Node3D) -> void:
	if model.is_in_bounds(pos):
		_blocker_nodes[pos.y][pos.x] = node


func _screen_to_grid(screen_pos: Vector2) -> Vector2i:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return Vector2i(-1, -1)

	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)
	var board_plane := Plane(Vector3.BACK, 0.0)
	var hit: Variant = board_plane.intersects_ray(ray_origin, ray_dir)
	if hit == null:
		return Vector2i(-1, -1)

	var local_hit: Vector3 = to_local(hit as Vector3)
	return world_to_grid(local_hit)
