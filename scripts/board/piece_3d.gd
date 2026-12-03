class_name Piece3D
extends Node3D
## 3D visual representation and smooth 60+ FPS tween animator for a Match-3 piece.

var piece_type: int = 0
var theme_id: String = "fruits"
var grid_pos: Vector2i = Vector2i.ZERO
var is_selected: bool = false
var is_hinted: bool = false

var _visual_root: Node3D
var _selection_ring: MeshInstance3D
var _hint_ring: MeshInstance3D
var _active_tween: Tween
var _spin_speed: float = 0.85
var _hint_time: float = 0.0


## Advances idle spin & high-visibility smart hint pulse from BoardView3D._process.
func step_idle(delta: float) -> void:
	if _visual_root != null:
		var speed: float = _spin_speed * (2.6 if (is_selected or is_hinted) else 1.0)
		_visual_root.rotate_y(speed * delta)
	if is_hinted:
		_hint_time += delta
		var pulse: float = sin(_hint_time * 7.5)
		scale = Vector3.ONE * (1.06 + pulse * 0.09)
		if _hint_ring != null:
			_hint_ring.scale = Vector3.ONE * (1.05 + pulse * 0.14)


## Builds or replaces the composite 3D candy model using the shared CandyMeshFactory.
func setup(
	factory: CandyMeshFactory,
	p_theme_id: String,
	p_piece_type: int,
	p_grid_pos: Vector2i
) -> void:
	theme_id = p_theme_id
	piece_type = p_piece_type
	grid_pos = p_grid_pos
	is_hinted = false
	_hint_time = 0.0
	scale = Vector3.ONE

	if _visual_root != null:
		_visual_root.queue_free()
		_visual_root = null

	_visual_root = factory.build_candy_visual(theme_id, piece_type)
	add_child(_visual_root)

	if _selection_ring == null:
		_selection_ring = factory.build_selection_ring()
		_selection_ring.visible = false
		add_child(_selection_ring)

	if _hint_ring == null:
		_hint_ring = factory.build_hint_ring()
		_hint_ring.visible = false
		add_child(_hint_ring)
	else:
		_hint_ring.visible = false


## Toggles smart idle hint blink/pulse highlight on this piece.
func set_hint_active(active: bool) -> void:
	is_hinted = active
	_hint_time = 0.0
	if _hint_ring != null:
		_hint_ring.visible = active
		_hint_ring.scale = Vector3.ONE
	if not active and not is_selected:
		scale = Vector3.ONE


## Toggles selection ring visibility and elastic focus scale without mutating shared materials.
func set_selected(selected: bool) -> void:
	is_selected = selected
	if _selection_ring != null:
		_selection_ring.visible = selected

	var target_scale: Vector3 = Vector3.ONE * (1.15 if selected else 1.0)
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "scale", target_scale, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Smoothly swaps pieces using cubic XY easing and a subtle Z hop so meshes never clip.
func animate_swap_to(target_pos: Vector3, arc_z: float = 0.25, duration: float = 0.15) -> Tween:
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(self, "position:x", target_pos.x, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_active_tween.tween_property(self, "position:y", target_pos.y, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	var z_seq := create_tween()
	z_seq.tween_property(self, "position:z", arc_z, duration * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	z_seq.tween_property(self, "position:z", target_pos.z, duration * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	return _active_tween


## Smooth gravity fall followed by a crisp single squash-and-stretch landing settle.
func animate_fall_to(target_pos: Vector3, cells_fallen: float = 1.0) -> Tween:
	_kill_active_tween()
	var fall_dur: float = clampf(0.13 + sqrt(maxf(cells_fallen, 1.0)) * 0.075, 0.15, 0.34)
	_active_tween = create_tween()
	_active_tween.tween_property(self, "position", target_pos, fall_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_active_tween.tween_property(self, "scale", Vector3(1.14, 0.86, 1.14), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "scale", Vector3.ONE, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return _active_tween


## Smoothly animates match pop/disappear before freeing the node.
func animate_pop(duration: float = 0.16) -> Tween:
	_kill_active_tween()
	if _selection_ring != null:
		_selection_ring.visible = false
	_active_tween = create_tween()
	_active_tween.tween_property(self, "scale", Vector3.ONE * 1.24, duration * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "scale", Vector3.ZERO, duration * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	return _active_tween


func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
