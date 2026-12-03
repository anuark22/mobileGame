extends Node3D
## Root scene controller wiring the 3D camera framing, board loading, and HUD actions.

const INITIAL_LEVEL_PATH: String = "res://data/levels/level_001.json"

@onready var camera: Camera3D = $Camera3D
@onready var board_view: BoardView3D = $BoardView3D
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_on_viewport_size_changed()

	if hud.has_signal("restart_requested"):
		hud.connect("restart_requested", _on_restart_requested)

	board_view.load_level_from_path(INITIAL_LEVEL_PATH)


func _on_viewport_size_changed() -> void:
	if camera == null:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return

	# Keep board cleanly framed on both tall phones (20:9 / 16:9) and desktop windows.
	if vp_size.x > vp_size.y:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.position = Vector3(0.0, 0.75, 13.8)
	else:
		camera.keep_aspect = Camera3D.KEEP_WIDTH
		camera.position = Vector3(0.0, 0.65, 12.6)


func _on_restart_requested() -> void:
	board_view.restart_current_level()
