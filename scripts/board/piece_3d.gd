class_name Piece3D
extends Node3D
## 3D visual representation and smooth 60+ FPS tween animator for regular and special pieces.

var piece_type: int = 0
var special_type: int = 0
var theme_id: String = "fruits"
var grid_pos: Vector2i = Vector2i.ZERO
var is_selected: bool = false
var is_hinted: bool = false

var _visual_root: Node3D
var _special_overlay: Node3D
var _selection_ring: MeshInstance3D
var _hint_ring: MeshInstance3D
var _active_tween: Tween
var _shake_tween: Tween
var _spin_speed: float = 0.85
var _idle_time: float = 0.0
var _idle_phase: float = 0.0
var _hint_time: float = 0.0
var _rest_pos: Vector3 = Vector3.ZERO
var _is_falling_or_swapping: bool = false
var _factory_ref: CandyMeshFactory


## Advances expressive front-facing Pixar sway, Color Bomb rotation, and subtle special trembles.
func step_idle(delta: float) -> void:
	_idle_time += delta
	var t: float = _idle_time + _idle_phase
	if _visual_root != null:
		if special_type == 4:
			var sp_mult: float = 2.6 if (is_selected or is_hinted) else 1.45
			_visual_root.rotate_y(_spin_speed * sp_mult * delta)
			_visual_root.position.y = sin(t * 3.0) * 0.036
			_visual_root.rotation_degrees.z = sin(t * 14.0) * 2.5
		elif special_type == 1:
			# Subtle horizontal tremble + axis glide so Striped_H stands out immediately
			_visual_root.position.x = sin(t * 4.5) * 0.032 + sin(t * 22.0) * 0.011
			_visual_root.position.y = sin(t * 2.6) * 0.016
			_visual_root.rotation_degrees.y = sin(t * 2.4) * 10.0
			_visual_root.rotation_degrees.z = sin(t * 18.0) * 2.2
		elif special_type == 2:
			# Subtle vertical tremble + axis glide so Striped_V stands out immediately
			_visual_root.position.x = sin(t * 20.0) * 0.011
			_visual_root.position.y = sin(t * 4.5) * 0.034 + cos(t * 22.0) * 0.011
			_visual_root.rotation_degrees.y = sin(t * 2.4) * 10.0
			_visual_root.rotation_degrees.z = cos(t * 18.0) * 2.2
		elif special_type == 3:
			# Subtle bomb heartbeat pulse + crisp micro-tremble
			var beat: float = 1.0 + sin(t * 5.6) * 0.055
			_visual_root.scale = Vector3.ONE * beat
			_visual_root.rotation_degrees.y = sin(t * 3.2) * 14.0
			_visual_root.rotation_degrees.z = sin(t * 24.0) * 2.8
			_visual_root.position.y = sin(t * 3.0) * 0.025
		elif is_selected:
			_visual_root.rotation_degrees.y = sin(t * 3.8) * 14.0
			_visual_root.rotation_degrees.z = cos(t * 3.2) * 4.5
			_visual_root.position.y = sin(t * 2.4) * 0.022

	if is_hinted:
		_hint_time += delta
		var pulse: float = sin(_hint_time * 7.5)
		scale = Vector3.ONE * (1.06 + pulse * 0.09)
		if _hint_ring != null:
			_hint_ring.scale = Vector3.ONE * (1.05 + pulse * 0.14)


## Builds or replaces the composite 3D candy model and special overlay.
func setup(
	factory: CandyMeshFactory,
	p_theme_id: String,
	p_piece_type: int,
	p_grid_pos: Vector2i,
	p_special_type: int = 0
) -> void:
	theme_id = p_theme_id
	piece_type = p_piece_type
	special_type = p_special_type
	grid_pos = p_grid_pos
	_factory_ref = factory
	is_hinted = false
	_hint_time = 0.0
	_idle_phase = float(p_grid_pos.x * 7 + p_grid_pos.y * 13) * 0.42
	_is_falling_or_swapping = false
	scale = Vector3.ONE

	if _visual_root != null:
		_visual_root.queue_free()
		_visual_root = null
	if _special_overlay != null:
		_special_overlay.queue_free()
		_special_overlay = null

	if special_type == 4:
		_visual_root = factory.build_color_bomb_visual()
	elif special_type == 1 or special_type == 2:
		_visual_root = factory.build_striped_candy_visual(theme_id, piece_type, special_type == 1)
	elif special_type == 3:
		_visual_root = factory.build_wrapped_candy_visual(theme_id, piece_type)
	else:
		_visual_root = factory.build_candy_visual(theme_id, piece_type)
	add_child(_visual_root)

	if _selection_ring != null:
		_selection_ring.visible = false
	if _hint_ring != null:
		_hint_ring.visible = false


## Stores exact resting board coordinate so shockwave vibrations always return cleanly.
func set_rest_position(pos: Vector3) -> void:
	_rest_pos = pos
	position = pos


## Toggles smart idle hint blink/pulse highlight on this piece.
func set_hint_active(active: bool) -> void:
	is_hinted = active
	_hint_time = 0.0
	if active and _hint_ring == null and _factory_ref != null:
		_hint_ring = _factory_ref.build_hint_ring()
		add_child(_hint_ring)
	if _hint_ring != null:
		_hint_ring.visible = active
		_hint_ring.scale = Vector3.ONE
	if not active and not is_selected:
		scale = Vector3.ONE


## Toggles selection ring visibility and elastic focus scale without mutating shared materials.
func set_selected(selected: bool) -> void:
	is_selected = selected
	if selected and _selection_ring == null and _factory_ref != null:
		_selection_ring = _factory_ref.build_selection_ring()
		add_child(_selection_ring)
	if _selection_ring != null:
		_selection_ring.visible = selected

	var target_scale: Vector3 = Vector3.ONE * (1.15 if selected else 1.0)
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "scale", target_scale, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Elastic pop + celebratory flash when forged into a Striped, Wrapped, or Color Bomb piece.
func animate_forge_special() -> Tween:
	_kill_active_tween()
	scale = Vector3.ONE * 0.45
	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(self, "scale", Vector3.ONE * 1.28, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.chain().tween_property(self, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	return _active_tween


## Interactive shockwave rattle & directional kick when a nearby bomb/laser detonates.
func animate_shockwave_shake(impulse_dir: Vector2, strength: float = 1.0) -> void:
	if _is_falling_or_swapping:
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
		position = _rest_pos
		rotation_degrees = Vector3.ZERO
	else:
		_rest_pos = position

	var dir3 := Vector3(impulse_dir.x, impulse_dir.y, 0.0)
	if dir3.length_squared() < 0.001:
		dir3 = Vector3(0.0, 1.0, 0.0)
	else:
		dir3 = dir3.normalized()

	var amp: float = clampf(0.11 * strength, 0.03, 0.24)
	var rot_amp: float = clampf(14.0 * strength, 4.0, 26.0)
	var perp := Vector3(-dir3.y, dir3.x, 0.0)

	_shake_tween = create_tween()
	_shake_tween.set_parallel(true)
	_shake_tween.tween_property(self, "position", _rest_pos + dir3 * amp + Vector3(0.0, 0.0, 0.14 * strength), 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(self, "scale", Vector3(1.16, 0.86, 1.12), 0.055)
	_shake_tween.tween_property(self, "rotation_degrees:z", rot_amp, 0.055)

	_shake_tween.chain().set_parallel(true)
	_shake_tween.tween_property(self, "position", _rest_pos - dir3 * (amp * 0.55) + perp * (amp * 0.45), 0.065).set_trans(Tween.TRANS_SINE)
	_shake_tween.tween_property(self, "scale", Vector3(0.90, 1.12, 0.94), 0.065)
	_shake_tween.tween_property(self, "rotation_degrees:z", -rot_amp * 0.72, 0.065)

	_shake_tween.chain().set_parallel(true)
	_shake_tween.tween_property(self, "position", _rest_pos + perp * (-amp * 0.28), 0.06).set_trans(Tween.TRANS_SINE)
	_shake_tween.tween_property(self, "rotation_degrees:z", rot_amp * 0.35, 0.06)
	_shake_tween.tween_property(self, "scale", Vector3.ONE * 1.04, 0.06)

	_shake_tween.chain().set_parallel(true)
	_shake_tween.tween_property(self, "position", _rest_pos, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(self, "rotation_degrees", Vector3.ZERO, 0.09)
	_shake_tween.tween_property(self, "scale", Vector3.ONE, 0.09)


## Smoothly swaps pieces using cubic XY easing and a subtle Z hop so meshes never clip.
func animate_swap_to(target_pos: Vector3, arc_z: float = 0.25, duration: float = 0.15) -> Tween:
	_kill_active_tween()
	_kill_shake_tween()
	_is_falling_or_swapping = true
	_rest_pos = target_pos
	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(self, "position:x", target_pos.x, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_active_tween.tween_property(self, "position:y", target_pos.y, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	var z_seq := create_tween()
	z_seq.tween_property(self, "position:z", arc_z, duration * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	z_seq.tween_property(self, "position:z", target_pos.z, duration * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_active_tween.finished.connect(func() -> void:
		_is_falling_or_swapping = false
	)
	return _active_tween


## Smooth gravity fall followed by a crisp single squash-and-stretch landing settle.
func animate_fall_to(target_pos: Vector3, cells_fallen: float = 1.0) -> Tween:
	_kill_active_tween()
	_kill_shake_tween()
	_is_falling_or_swapping = true
	_rest_pos = target_pos
	var fall_dur: float = clampf(0.13 + sqrt(maxf(cells_fallen, 1.0)) * 0.075, 0.15, 0.34)
	_active_tween = create_tween()
	_active_tween.tween_property(self, "position", target_pos, fall_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_active_tween.tween_property(self, "scale", Vector3(1.14, 0.86, 1.14), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "scale", Vector3.ONE, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.finished.connect(func() -> void:
		_is_falling_or_swapping = false
	)
	return _active_tween


## Animates a clearly perceptible 3-stage candy crack, fracture pop, and shatter dissolve.
func animate_pop(duration: float = 0.34) -> Tween:
	_kill_active_tween()
	_kill_shake_tween()
	if _selection_ring != null:
		_selection_ring.visible = false
	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(self, "scale", Vector3(1.30, 0.72, 1.28), duration * 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "rotation_degrees", Vector3(16.0, 20.0, -24.0), duration * 0.30)
	_active_tween.chain().set_parallel(true)
	_active_tween.tween_property(self, "scale", Vector3(1.42, 1.38, 1.15), duration * 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "rotation_degrees", Vector3(-18.0, -28.0, 28.0), duration * 0.32)
	_active_tween.chain().tween_property(self, "scale", Vector3.ZERO, duration * 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return _active_tween


func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()


func _kill_shake_tween() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
		rotation_degrees = Vector3.ZERO
