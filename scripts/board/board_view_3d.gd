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
var _selected_cell: Vector2i = Vector2i(-1, -1)
var _drag_start_cell: Vector2i = Vector2i(-1, -1)
var _drag_start_screen: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _pending_booster: String = ""
var _current_level_data: Dictionary = {}
var _current_world_data: Dictionary = {}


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


func _exit_tree() -> void:
	_mesh_factory.clear_cache()


func _process(delta: float) -> void:
	for row_arr in _piece_nodes:
		for node in (row_arr as Array):
			if node != null:
				(node as Piece3D).step_idle(delta)

	_living_time += delta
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
	var difficulty: String = str(level_data.get("difficulty", "normal"))

	current_theme_id = str(world_data.get("theme_id", "fruits"))
	var world_name: String = str(world_data.get("name", "Frutalandia"))
	var world_index: int = int(world_data.get("world_index", 0))

	model.initialize(p_rows, p_cols, p_types, blocked_cells, -1, blocker_cells)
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
	_selected_cell = Vector2i(-1, -1)
	_is_dragging = false
	state = State.IDLE
	board_geometry_changed.emit()
	return true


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

		"hammer", "color_blast":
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
		# Color Blast targets unlocked candies only; Hammer can break blockers directly.
		if booster_id == "color_blast" and model.get_blocker(cell) > 0:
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
		target_cells = model.find_cells_of_type(p_type)
		shape_tag = "LINE_5_PLUS"
	else:
		target_cells = [cell]
		shape_tag = "LINE_3"

	GameState.reset_combo()
	var synthetic_groups: Array[Dictionary] = [{
		"piece_type": p_type,
		"cells": target_cells,
		"shape": shape_tag,
	}]

	await _resolve_cascades(synthetic_groups)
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

	if not tutorial_mode:
		GameState.consume_move()

	var initial_groups: Array[Dictionary] = result["groups"]
	await _resolve_cascades(initial_groups)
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
	if not model.has_valid_moves():
		await _perform_reshuffle()

	var status: String = GameState.check_end_condition()
	if status == "WON":
		AudioManager.play_sfx("win")
	elif status == "LOST":
		AudioManager.play_sfx("lose")
	state = State.IDLE if status == "PLAYING" else State.GAME_OVER


func _resolve_cascades(initial_groups: Array[Dictionary]) -> void:
	var groups: Array[Dictionary] = initial_groups

	while not groups.is_empty():
		state = State.RESOLVING
		GameState.increment_combo()
		var pop_pitch: float = 1.0 + minf(float(GameState.combo - 1) * 0.12, 0.85)
		AudioManager.play_sfx("pop", pop_pitch)

		var seen: Dictionary = {}
		var matched_cells: Array[Vector2i] = []
		for g: Dictionary in groups:
			var g_cells: Array[Vector2i] = g["cells"]
			if not tutorial_mode:
				GameState.add_match_score(g_cells.size(), str(g["shape"]))
			for cell: Vector2i in g_cells:
				if not seen.has(cell):
					seen[cell] = true
					matched_cells.append(cell)

		var last_pop_tween: Tween = null
		var popping_nodes: Array[Piece3D] = []
		for cell: Vector2i in matched_cells:
			var piece: Piece3D = _get_piece_node(cell)
			if piece != null:
				last_pop_tween = piece.animate_pop(0.16)
				popping_nodes.append(piece)
				_set_piece_node(cell, null)

		# Damage adjacent destructible blockers immediately as candies burst
		var dmg_events: Array[Dictionary] = model.damage_adjacent_blockers(matched_cells)
		if not dmg_events.is_empty():
			_handle_blocker_damage_events(dmg_events)

		if last_pop_tween != null:
			await last_pop_tween.finished

		for p: Piece3D in popping_nodes:
			p.queue_free()

		model.clear_cells(matched_cells)

		state = State.FALLING
		var longest_tween: Tween = null
		var max_dist: float = 0.0

		var fall_moves: Array[Dictionary] = model.apply_gravity()
		for mv: Dictionary in fall_moves:
			var from_pos: Vector2i = mv["from"]
			var to_pos: Vector2i = mv["to"]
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
			var new_piece: Piece3D = _create_piece_node(p_type, pos)
			var start_row: int = -drop_idx
			new_piece.position = grid_to_world(Vector2i(pos.x, start_row))
			var dist: float = float(pos.y - start_row)
			var tw: Tween = new_piece.animate_fall_to(grid_to_world(pos), dist)
			if dist >= max_dist:
				max_dist = dist
				longest_tween = tw

		if longest_tween != null:
			await longest_tween.finished

		groups = model.find_match_groups()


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
			var existing: Piece3D = _get_piece_node(pos)
			if val >= 0:
				if existing == null:
					existing = _create_piece_node(val, pos)
				else:
					existing.setup(_mesh_factory, current_theme_id, val, pos)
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
				var piece: Piece3D = _create_piece_node(val, pos)
				piece.position = grid_to_world(pos)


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


func _create_piece_node(p_type: int, pos: Vector2i) -> Piece3D:
	var piece := Piece3D.new()
	_pieces_root.add_child(piece)
	piece.setup(_mesh_factory, current_theme_id, p_type, pos)
	_set_piece_node(pos, piece)
	return piece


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
