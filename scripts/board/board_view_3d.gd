class_name BoardView3D
extends Node3D
## 3D board renderer, input controller, and finite-state-machine orchestrator.

enum State {
	IDLE,
	SWAPPING,
	RESOLVING,
	FALLING,
	REFILLING,
	GAME_OVER,
}

const CELL_SIZE: float = 1.08
const SWIPE_THRESHOLD_PX: float = 28.0

var model: BoardModel = BoardModel.new()
var state: State = State.IDLE

var _piece_nodes: Array = []
var _tiles_root: Node3D
var _pieces_root: Node3D
var _selected_cell: Vector2i = Vector2i(-1, -1)
var _drag_start_cell: Vector2i = Vector2i(-1, -1)
var _drag_start_screen: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _current_level_path: String = "res://data/levels/level_001.json"


func _ready() -> void:
	_tiles_root = Node3D.new()
	_tiles_root.name = "TilesRoot"
	add_child(_tiles_root)

	_pieces_root = Node3D.new()
	_pieces_root.name = "PiecesRoot"
	add_child(_pieces_root)


## Loads a JSON level file, resets GameState, and spawns the 3D board.
func load_level_from_path(level_path: String) -> bool:
	if not FileAccess.file_exists(level_path):
		push_error("Level file not found: %s" % level_path)
		return false

	var json_text: String = FileAccess.get_file_as_string(level_path)
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		push_error("Invalid JSON in level file: %s" % level_path)
		return false

	_current_level_path = level_path
	var data: Dictionary = parsed as Dictionary

	var level_id: int = int(data.get("id", 1))
	var level_name: String = str(data.get("name", "Level %d" % level_id))
	var p_rows: int = int(data.get("rows", 8))
	var p_cols: int = int(data.get("cols", 8))
	var p_types: int = int(data.get("piece_types", 5))
	var max_moves: int = int(data.get("max_moves", 25))
	var target_score: int = int(data.get("target_score", 1500))
	var blocked_cells: Array = data.get("blocked_cells", [])

	model.initialize(p_rows, p_cols, p_types, blocked_cells)
	GameState.start_level(level_id, level_name, max_moves, target_score)

	_clear_visuals()
	_build_board_tiles()
	_spawn_all_pieces()
	_selected_cell = Vector2i(-1, -1)
	_is_dragging = false
	state = State.IDLE
	return true


## Reloads the current level from disk.
func restart_current_level() -> void:
	load_level_from_path(_current_level_path)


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
	if state != State.IDLE or GameState.is_game_over:
		return

	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if touch_event.pressed:
			var cell: Vector2i = _screen_to_grid(touch_event.position)
			if model.is_in_bounds(cell) and model.get_cell(cell) >= 0:
				_is_dragging = true
				_drag_start_cell = cell
				_drag_start_screen = touch_event.position
				_handle_cell_press(cell)
		else:
			_is_dragging = false
			_drag_start_cell = Vector2i(-1, -1)
	elif event is InputEventScreenDrag:
		if not _is_dragging or _drag_start_cell == Vector2i(-1, -1):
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


func _clear_selection() -> void:
	if _selected_cell != Vector2i(-1, -1):
		var prev: Piece3D = _get_piece_node(_selected_cell)
		if prev != null:
			prev.set_selected(false)
		_selected_cell = Vector2i(-1, -1)


func _attempt_swap(a: Vector2i, b: Vector2i) -> void:
	if state != State.IDLE or not model.can_swap(a, b):
		return

	var piece_a: Piece3D = _get_piece_node(a)
	var piece_b: Piece3D = _get_piece_node(b)
	if piece_a == null or piece_b == null:
		return

	state = State.SWAPPING
	GameState.reset_combo()

	var pos_a: Vector3 = grid_to_world(a)
	var pos_b: Vector3 = grid_to_world(b)

	piece_a.animate_move_to(pos_b, 0.16)
	var swap_tween: Tween = piece_b.animate_move_to(pos_a, 0.16)
	await swap_tween.finished

	var result: Dictionary = model.try_swap(a, b)
	if not result["valid"]:
		piece_a.animate_move_to(pos_a, 0.16)
		var revert_tween: Tween = piece_b.animate_move_to(pos_b, 0.16)
		await revert_tween.finished
		state = State.IDLE
		return

	# Commit swapped Piece3D grid positions
	_set_piece_node(a, piece_b)
	_set_piece_node(b, piece_a)
	piece_b.grid_pos = a
	piece_a.grid_pos = b

	GameState.consume_move()

	var initial_groups: Array[Dictionary] = result["groups"]
	await _resolve_cascades(initial_groups)

	if not model.has_valid_moves():
		await _perform_reshuffle()

	var status: String = GameState.check_end_condition()
	state = State.IDLE if status == "PLAYING" else State.GAME_OVER


func _resolve_cascades(initial_groups: Array[Dictionary]) -> void:
	var groups: Array[Dictionary] = initial_groups

	while not groups.is_empty():
		state = State.RESOLVING
		GameState.increment_combo()

		var seen: Dictionary = {}
		var matched_cells: Array[Vector2i] = []
		for g: Dictionary in groups:
			var g_cells: Array[Vector2i] = g["cells"]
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
				last_pop_tween = piece.animate_pop(0.18)
				popping_nodes.append(piece)
				_set_piece_node(cell, null)

		if last_pop_tween != null:
			await last_pop_tween.finished

		for p: Piece3D in popping_nodes:
			p.queue_free()

		model.clear_cells(matched_cells)

		state = State.FALLING
		var last_motion_tween: Tween = null
		var fall_moves: Array[Dictionary] = model.apply_gravity()
		for mv: Dictionary in fall_moves:
			var from_pos: Vector2i = mv["from"]
			var to_pos: Vector2i = mv["to"]
			var falling_piece: Piece3D = _get_piece_node(from_pos)
			if falling_piece != null:
				_set_piece_node(from_pos, null)
				_set_piece_node(to_pos, falling_piece)
				falling_piece.grid_pos = to_pos
				last_motion_tween = falling_piece.animate_fall_to(grid_to_world(to_pos), 0.22)

		state = State.REFILLING
		var spawns: Array[Dictionary] = model.refill_empty_cells()
		for sp: Dictionary in spawns:
			var pos: Vector2i = sp["pos"]
			var p_type: int = int(sp["piece_type"])
			var drop_idx: int = int(sp["drop_index"])
			var new_piece: Piece3D = _create_piece_node(p_type, pos)
			var start_pos: Vector3 = grid_to_world(Vector2i(pos.x, -drop_idx))
			new_piece.position = start_pos
			last_motion_tween = new_piece.animate_fall_to(grid_to_world(pos), 0.26)

		if last_motion_tween != null:
			await last_motion_tween.finished

		groups = model.find_match_groups()


func _perform_reshuffle() -> void:
	state = State.RESOLVING
	model.reshuffle()
	var last_tween: Tween = null
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos: Vector2i = Vector2i(c, r)
			var val: int = model.get_cell(pos)
			var existing: Piece3D = _get_piece_node(pos)
			if val >= 0:
				if existing == null:
					existing = _create_piece_node(val, pos)
				else:
					existing.setup(val, pos)
				existing.scale = Vector3.ONE * 0.2
				var tw: Tween = existing.create_tween()
				tw.tween_property(existing, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				last_tween = tw
	if last_tween != null:
		await last_tween.finished


func _clear_visuals() -> void:
	for child in _tiles_root.get_children():
		child.queue_free()
	for child in _pieces_root.get_children():
		child.queue_free()
	_piece_nodes.clear()
	for _r: int in range(model.rows):
		var row_arr: Array = []
		row_arr.resize(model.cols)
		row_arr.fill(null)
		_piece_nodes.append(row_arr)


func _build_board_tiles() -> void:
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(float(model.cols) * CELL_SIZE + 0.45, float(model.rows) * CELL_SIZE + 0.45, 0.28)
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.11, 0.09, 0.22, 1.0)
	frame_mat.roughness = 0.45
	frame_mat.metallic = 0.2

	var frame := MeshInstance3D.new()
	frame.mesh = frame_mesh
	frame.material_override = frame_mat
	frame.position = Vector3(0.0, 0.0, -0.62)
	_tiles_root.add_child(frame)

	var tile_mesh := BoxMesh.new()
	tile_mesh.size = Vector3(CELL_SIZE * 0.90, CELL_SIZE * 0.90, 0.14)

	var mat_even := StandardMaterial3D.new()
	mat_even.albedo_color = Color(0.19, 0.16, 0.36, 1.0)
	mat_even.roughness = 0.4

	var mat_odd := StandardMaterial3D.new()
	mat_odd.albedo_color = Color(0.15, 0.12, 0.30, 1.0)
	mat_odd.roughness = 0.4

	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos: Vector2i = Vector2i(c, r)
			if model.get_cell(pos) == BoardModel.BLOCKED:
				continue
			var tile := MeshInstance3D.new()
			tile.mesh = tile_mesh
			tile.material_override = mat_even if ((r + c) % 2 == 0) else mat_odd
			tile.position = grid_to_world(pos) + Vector3(0.0, 0.0, -0.44)
			_tiles_root.add_child(tile)


func _spawn_all_pieces() -> void:
	for r: int in range(model.rows):
		for c: int in range(model.cols):
			var pos: Vector2i = Vector2i(c, r)
			var val: int = model.get_cell(pos)
			if val >= 0:
				var piece: Piece3D = _create_piece_node(val, pos)
				piece.position = grid_to_world(pos)


func _create_piece_node(p_type: int, pos: Vector2i) -> Piece3D:
	var piece := Piece3D.new()
	_pieces_root.add_child(piece)
	piece.setup(p_type, pos)
	_set_piece_node(pos, piece)
	return piece


func _get_piece_node(pos: Vector2i) -> Piece3D:
	if not model.is_in_bounds(pos):
		return null
	return _piece_nodes[pos.y][pos.x] as Piece3D


func _set_piece_node(pos: Vector2i, piece: Piece3D) -> void:
	if model.is_in_bounds(pos):
		_piece_nodes[pos.y][pos.x] = piece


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
