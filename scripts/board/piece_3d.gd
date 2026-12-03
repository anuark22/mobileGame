class_name Piece3D
extends Node3D
## 3D visual representation and tween animator for a single Match-3 piece.

const PIECE_COLORS: Array[Color] = [
	Color(1.0, 0.22, 0.39),  # 0: Strawberry Sphere
	Color(1.0, 0.82, 0.16),  # 1: Lemon Cube
	Color(0.18, 0.90, 0.61), # 2: Mint Hex-Gem
	Color(0.18, 0.54, 1.0),  # 3: Blueberry Torus
	Color(0.71, 0.30, 1.0),  # 4: Grape Capsule
	Color(1.0, 0.54, 0.24),  # 5: Peach Prism
]

var piece_type: int = 0
var grid_pos: Vector2i = Vector2i.ZERO
var is_selected: bool = false

var _mesh_instance: MeshInstance3D
var _material: StandardMaterial3D
var _active_tween: Tween
var _spin_speed: float = 0.55


func _ready() -> void:
	_ensure_visuals()


func _process(delta: float) -> void:
	if _mesh_instance != null:
		var speed: float = _spin_speed * (2.6 if is_selected else 1.0)
		_mesh_instance.rotate_y(speed * delta)


## Configures the 3D geometry and glossy PBR material for the given piece_type.
func setup(p_piece_type: int, p_grid_pos: Vector2i) -> void:
	piece_type = p_piece_type
	grid_pos = p_grid_pos
	_ensure_visuals()
	_apply_type_appearance(piece_type)


## Highlights or unhighlights this piece when selected by tap/click.
func set_selected(selected: bool) -> void:
	is_selected = selected
	if _material != null:
		_material.emission_enabled = selected
		if selected:
			var c: Color = PIECE_COLORS[posmod(piece_type, PIECE_COLORS.size())]
			_material.emission = c
			_material.emission_energy_multiplier = 0.65
		else:
			_material.emission_energy_multiplier = 0.0

	var target_scale: Vector3 = Vector3.ONE * (1.16 if selected else 1.0)
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "scale", target_scale, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Smoothly animates swapping or moving to target_pos.
func animate_move_to(target_pos: Vector3, duration: float = 0.16) -> Tween:
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "position", target_pos, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	return _active_tween


## Animates gravity or refill drops with a subtle candy bounce on landing.
func animate_fall_to(target_pos: Vector3, duration: float = 0.24) -> Tween:
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "position", target_pos, duration).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	return _active_tween


## Animates match pop/disappear before freeing the node.
func animate_pop(duration: float = 0.18) -> Tween:
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "scale", Vector3.ONE * 1.22, duration * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "scale", Vector3.ZERO, duration * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	return _active_tween


func _ensure_visuals() -> void:
	if _mesh_instance != null:
		return
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_mesh_instance)

	_material = StandardMaterial3D.new()
	_material.roughness = 0.18
	_material.metallic = 0.08
	_material.clearcoat_enabled = true
	_material.clearcoat = 0.85
	_material.clearcoat_roughness = 0.12
	_mesh_instance.material_override = _material


func _apply_type_appearance(p_type: int) -> void:
	var idx: int = posmod(p_type, PIECE_COLORS.size())
	_material.albedo_color = PIECE_COLORS[idx]
	_mesh_instance.rotation_degrees = Vector3.ZERO

	match idx:
		0:
			var sphere := SphereMesh.new()
			sphere.radius = 0.37
			sphere.height = 0.74
			sphere.radial_segments = 24
			sphere.rings = 16
			_mesh_instance.mesh = sphere
		1:
			var box := BoxMesh.new()
			box.size = Vector3(0.58, 0.58, 0.58)
			_mesh_instance.mesh = box
			_mesh_instance.rotation_degrees = Vector3(20.0, 28.0, 12.0)
		2:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.36
			cyl.bottom_radius = 0.36
			cyl.height = 0.34
			cyl.radial_segments = 6
			_mesh_instance.mesh = cyl
			_mesh_instance.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		3:
			var torus := TorusMesh.new()
			torus.inner_radius = 0.16
			torus.outer_radius = 0.37
			torus.rings = 24
			torus.ring_segments = 16
			_mesh_instance.mesh = torus
			_mesh_instance.rotation_degrees = Vector3(68.0, 0.0, 0.0)
		4:
			var cap := CapsuleMesh.new()
			cap.radius = 0.25
			cap.height = 0.74
			cap.radial_segments = 20
			cap.rings = 8
			_mesh_instance.mesh = cap
			_mesh_instance.rotation_degrees = Vector3(0.0, 0.0, 28.0)
		_:
			var prism := PrismMesh.new()
			prism.size = Vector3(0.68, 0.68, 0.52)
			_mesh_instance.mesh = prism
			_mesh_instance.rotation_degrees = Vector3(12.0, 20.0, 0.0)


func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
