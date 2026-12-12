extends Node3D
## Root scene controller managing adaptive rectangular 3D camera framing,
## fantasy 3D background planes, 12 floating theme props, boosters, and lifecycle.

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var key_light: DirectionalLight3D = $KeyLight
@onready var camera: Camera3D = $Camera3D
@onready var board_view: BoardView3D = $BoardView3D
@onready var hud: CanvasLayer = $HUD

var _catalog: WorldCatalog = WorldCatalog.new()
var _decor_root: Node3D
var _decor_factory: CandyMeshFactory = CandyMeshFactory.new()
var _decor_props: Array[Node3D] = []
var _decor_base_y: Array[float] = []
var _bg_quad: MeshInstance3D
var _bg_mat: StandardMaterial3D
var _bg_textures: Dictionary = {}
var _elapsed: float = 0.0
var _decor_accum: float = 0.0
var _active_world_index: int = -1
var _active_bg_path: String = ""
var _camera_base_pos: Vector3 = Vector3(0.0, 0.2, 13.3)
var _shake_time: float = 0.0
var _shake_duration: float = 0.0
var _shake_intensity: float = 0.0


func _ready() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 2
	if DisplayServer.get_name() != "headless":
		var vp: Viewport = get_viewport()
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 0.72 if OS.has_feature("mobile") else 0.85

	_decor_root = Node3D.new()
	_decor_root.name = "ThemeDecorRoot"
	add_child(_decor_root)

	_setup_background_quad()

	if key_light != null:
		key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key_light.directional_shadow_max_distance = 22.0

	get_viewport().size_changed.connect(_on_viewport_size_changed)

	hud.connect("restart_requested", _on_restart_requested)
	hud.connect("next_level_requested", _on_next_level_requested)
	hud.connect("level_selected", _on_level_selected)
	hud.connect("booster_requested", _on_booster_requested)
	hud.connect("quit_requested", _on_quit_requested)
	hud.connect("ui_blocking_changed", _on_ui_blocking_changed)
	hud.connect("tutorial_replay_requested", _begin_interactive_tutorial)
	board_view.booster_mode_changed.connect(_on_booster_mode_changed)
	board_view.board_geometry_changed.connect(_on_viewport_size_changed)
	board_view.screen_shake_requested.connect(shake_camera)
	board_view.special_discovered.connect(_on_special_discovered)

	if _catalog.load_all():
		hud.call("set_catalog", _catalog)
		_connect_admin_console()
		_connect_tutorial()
		_start_level_by_id(ProgressManager.get_resume_level_id())
		if not ProgressManager.tutorial_completed and DisplayServer.get_name() != "headless":
			call_deferred("_begin_interactive_tutorial")
	else:
		_connect_admin_console()
		_connect_tutorial()
		board_view.load_level_from_path("res://data/levels/level_001.json")

	_on_viewport_size_changed()
	call_deferred("_on_viewport_size_changed")


func _exit_tree() -> void:
	_decor_factory.clear_cache()
	_bg_textures.clear()


func _process(delta: float) -> void:
	_elapsed += delta
	if _shake_time > 0.0 and camera != null:
		_shake_time = maxf(0.0, _shake_time - delta)
		if _shake_time <= 0.0:
			camera.position = _camera_base_pos
		else:
			var t_norm: float = _shake_time / maxf(_shake_duration, 0.001)
			var amp: float = _shake_intensity * t_norm
			var ox: float = sin(_elapsed * 62.0) * amp
			var oy: float = cos(_elapsed * 74.0) * amp * 0.8
			camera.position = _camera_base_pos + Vector3(ox, oy, 0.0)

	if _decor_props.is_empty():
		return
	_decor_accum += delta
	if _decor_accum < 0.032:
		return
	var step_dt: float = _decor_accum
	_decor_accum = 0.0
	for i: int in range(_decor_props.size()):
		var prop: Node3D = _decor_props[i]
		if prop != null:
			prop.position.y = _decor_base_y[i] + sin(_elapsed * 1.15 + float(i) * 0.9) * 0.22
			prop.rotate_y(0.45 * step_dt)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_ESCAPE:
				hud.call("handle_back_action")
				get_viewport().set_input_as_handled()
			elif OS.is_debug_build() and (key_ev.keycode == KEY_F1 or key_ev.keycode == KEY_QUOTELEFT):
				hud.call("toggle_admin_console")
				get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud != null:
			hud.call("handle_back_action")
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		ProgressManager.save_progress()
		EconomyManager.save_economy()
		SettingsManager.save_settings()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_on_quit_requested()


func _setup_background_quad() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5625, 1.0)
	_bg_mat = StandardMaterial3D.new()
	_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bg_mat.albedo_color = Color(0.84, 0.84, 0.88, 1.0)
	_bg_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR

	_bg_quad = MeshInstance3D.new()
	_bg_quad.name = "FantasyBackgroundQuad"
	_bg_quad.mesh = quad
	_bg_quad.material_override = _bg_mat
	_bg_quad.position = Vector3(0.0, 0.25, -8.5)
	_bg_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bg_quad)


func _start_level_by_id(level_id: int) -> void:
	var lv_data: Dictionary = _catalog.get_level_by_id(level_id)
	var world_data: Dictionary = _catalog.get_world_for_level(level_id)
	if lv_data.is_empty() or world_data.is_empty():
		return
	ProgressManager.set_last_level(level_id)

	var world_idx: int = int(world_data.get("world_index", 0))
	if world_idx != _active_world_index:
		_active_world_index = world_idx
		_apply_world_environment(world_data)
		hud.call("apply_world_theme", world_data)
		AudioManager.play_world_music(world_idx)

	var bg_path: String = _catalog.get_background_for_level(level_id)
	_apply_level_background(bg_path)

	board_view.load_level_data(lv_data, world_data)
	hud.call("update_map_thumbnail", bg_path, world_idx)
	_on_viewport_size_changed()
	call_deferred("_on_viewport_size_changed")


func _apply_level_background(bg_path: String) -> void:
	if bg_path == "" or bg_path == _active_bg_path:
		return
	var tex: Texture2D = _get_cached_bg_texture(bg_path)
	if tex != null and _bg_mat != null:
		_active_bg_path = bg_path
		_bg_mat.albedo_texture = tex


func _get_cached_bg_texture(bg_path: String) -> Texture2D:
	if _bg_textures.has(bg_path):
		return _bg_textures[bg_path] as Texture2D
	if ResourceLoader.exists(bg_path):
		var tex: Texture2D = load(bg_path) as Texture2D
		if tex != null:
			_bg_textures[bg_path] = tex
			return tex
	return null


func _apply_world_environment(world_data: Dictionary) -> void:
	var sky_cfg: Dictionary = world_data.get("sky", {}) as Dictionary
	var env: Environment = world_env.environment
	if env != null and env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
		sky_mat.sky_top_color = Color.from_string(str(sky_cfg.get("top", "#1b4d52")), Color(0.11, 0.30, 0.32))
		sky_mat.sky_horizon_color = Color.from_string(str(sky_cfg.get("horizon", "#4a8c78")), Color(0.29, 0.55, 0.47))
		sky_mat.ground_bottom_color = Color.from_string(str(sky_cfg.get("ground", "#1d382c")), Color(0.11, 0.22, 0.17))
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		env.ambient_light_color = Color.from_string(str(sky_cfg.get("ambient", "#cbe8d8")), Color(0.80, 0.91, 0.85))
		env.ambient_light_energy = float(sky_cfg.get("ambient_energy", 0.62))

	if key_light != null:
		key_light.light_color = Color.from_string(str(sky_cfg.get("key_color", "#f5ebd3")), Color(0.96, 0.92, 0.83))

	var tid: String = str(world_data.get("theme_id", "fruits"))
	if _bg_mat != null:
		_bg_mat.albedo_color = Color(0.58, 0.54, 0.68, 1.0) if tid == "cotton_clouds" else Color(0.84, 0.84, 0.88, 1.0)
	_rebuild_decor_props(tid)


func _rebuild_decor_props(theme_id: String) -> void:
	for child in _decor_root.get_children():
		child.queue_free()
	_decor_props.clear()
	_decor_base_y.clear()

	# 12 smaller floating 3D props distributed around visible upper, lower, and outer bands.
	var anchors: Array[Vector3] = [
		Vector3(-4.4, 6.2, -3.2),
		Vector3(-1.6, 6.6, -3.8),
		Vector3(1.8, 6.5, -3.5),
		Vector3(4.4, 6.1, -3.0),
		Vector3(-5.2, 2.5, -3.6),
		Vector3(5.2, 2.2, -3.4),
		Vector3(-5.3, -2.0, -3.4),
		Vector3(5.3, -2.2, -3.7),
		Vector3(-4.4, -6.1, -3.1),
		Vector3(-1.5, -6.5, -3.6),
		Vector3(1.7, -6.4, -3.4),
		Vector3(4.5, -6.0, -3.0),
	]
	for i: int in range(anchors.size()):
		var prop: Node3D = _decor_factory.build_candy_visual(theme_id, i)
		prop.position = anchors[i]
		var prop_scale: float = 0.48 if (i % 2 == 0) else 0.56
		prop.scale = Vector3.ONE * prop_scale
		_disable_shadows_recursive(prop)
		_decor_root.add_child(prop)
		_decor_props.append(prop)
		_decor_base_y.append(anchors[i].y)


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows_recursive(child)


func _on_viewport_size_changed() -> void:
	if camera == null:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return

	var aspect: float = vp_size.x / vp_size.y
	var tan_half: float = tan(deg_to_rad(camera.fov * 0.5))
	var cols: int = maxi(board_view.model.cols, 5)
	var rows: int = maxi(board_view.model.rows, 5)
	var bw: float = float(cols) * BoardView3D.CELL_SIZE + 0.56
	var bh: float = float(rows) * BoardView3D.CELL_SIZE + 0.56

	var margins: Dictionary = {"top": 280.0, "bottom": 250.0}
	if hud != null:
		var m_var: Variant = hud.call("get_safe_board_margins")
		if m_var is Dictionary:
			margins = m_var as Dictionary
	var safe_top: float = float(margins.get("top", 280.0))
	var safe_bot: float = float(margins.get("bottom", 250.0))
	var avail_h: float = maxf(vp_size.y - safe_top - safe_bot, vp_size.y * 0.34)
	var avail_w: float = vp_size.x * 0.96

	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var d_h: float = (bh * vp_size.y / avail_h) / (2.0 * tan_half)
	var d_w: float = (bw * vp_size.y / avail_w) / (2.0 * tan_half)
	var cam_z: float = maxf(d_h, d_w)
	var vis_h: float = 2.0 * cam_z * tan_half
	var target_center_y_px: float = safe_top + avail_h * 0.5
	var delta_px: float = target_center_y_px - vp_size.y * 0.5
	camera.position = Vector3(0.0, (delta_px / vp_size.y) * vis_h, cam_z)
	_camera_base_pos = camera.position

	if _bg_quad != null:
		var dist_bg: float = _camera_base_pos.z - _bg_quad.position.z
		var q_vis_h: float = 2.0 * dist_bg * tan_half
		var q_vis_w: float = q_vis_h * aspect
		var cover_scale: float = maxf(q_vis_w / 0.5625, q_vis_h) * 1.04
		_bg_quad.position.y = _camera_base_pos.y
		_bg_quad.scale = Vector3(cover_scale, cover_scale, 1.0)


func shake_camera(intensity: float, duration: float = 0.26) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(_shake_duration, duration)
	_shake_time = _shake_duration


func _on_special_discovered(category: String, cell: Vector2i) -> void:
	if hud == null:
		return
	var screen_pt: Vector2 = board_view.world_cell_to_screen(cell)
	hud.call("show_special_discovery", category, screen_pt)


func _on_restart_requested() -> void:
	board_view.restart_current_level()


func _on_next_level_requested() -> void:
	var next_id: int = _catalog.get_next_level_id(GameState.current_level_id)
	if next_id > 0:
		_start_level_by_id(next_id)


func _on_level_selected(level_id: int) -> void:
	_start_level_by_id(level_id)


func _on_booster_requested(booster_id: String) -> void:
	board_view.activate_booster(booster_id)


func _on_booster_mode_changed(booster_id: String) -> void:
	hud.call("set_active_booster_mode", booster_id)
	var tut: TutorialOverlay = hud.call("get_tutorial_overlay") as TutorialOverlay
	if tut != null and tut.visible:
		tut.on_booster_mode_changed(booster_id)


func _on_ui_blocking_changed(is_blocking: bool) -> void:
	board_view.set_hints_paused(is_blocking)


func _connect_tutorial() -> void:
	var tut: TutorialOverlay = hud.call("get_tutorial_overlay") as TutorialOverlay
	if tut == null:
		return
	tut.configure(
		Callable(hud, "get_hud_spotlight_rect"),
		Callable(board_view, "world_cell_to_screen")
	)
	tut.stage_board_requested.connect(func(stage_idx: int) -> void:
		board_view.load_tutorial_stage(stage_idx)
	)
	var finish_fn := func() -> void:
		ProgressManager.mark_tutorial_completed()
		hud.call("set_tutorial_active", false)
		board_view.exit_tutorial_mode()
		var resume_id: int = maxi(GameState.current_level_id, 1)
		_start_level_by_id(resume_id)
	tut.tutorial_completed.connect(finish_fn)
	tut.tutorial_skipped.connect(finish_fn)
	board_view.tutorial_swap_completed.connect(tut.on_board_swap_completed)
	board_view.tutorial_blocker_broken.connect(tut.on_board_blocker_broken)
	board_view.tutorial_booster_used.connect(tut.on_board_booster_used)


func _begin_interactive_tutorial() -> void:
	var tut: TutorialOverlay = hud.call("get_tutorial_overlay") as TutorialOverlay
	if tut == null:
		return
	hud.call("set_tutorial_active", true)
	tut.start_tutorial()


func _on_quit_requested() -> void:
	SettingsManager.save_settings()
	ProgressManager.save_progress()
	EconomyManager.save_economy()
	get_tree().quit()


func _connect_admin_console() -> void:
	var admin: AdminConsole = hud.call("get_admin_console") as AdminConsole
	if admin == null:
		return
	admin.command_goto_level.connect(func(lv_id: int) -> void:
		ProgressManager.unlock_up_to(lv_id)
		_start_level_by_id(lv_id)
		admin.refresh_status()
	)
	admin.command_goto_world.connect(func(w_id: int) -> void:
		var target_lv: int = (w_id - 1) * 10 + 1
		ProgressManager.unlock_up_to(target_lv)
		_start_level_by_id(target_lv)
		admin.refresh_status()
	)
	admin.command_next_level.connect(func() -> void:
		var next_id: int = _catalog.get_next_level_id(GameState.current_level_id)
		if next_id > 0:
			ProgressManager.unlock_up_to(next_id)
			_start_level_by_id(next_id)
			admin.refresh_status()
	)
	admin.command_prev_level.connect(func() -> void:
		var prev_id: int = maxi(GameState.current_level_id - 1, 1)
		_start_level_by_id(prev_id)
		admin.refresh_status()
	)
	admin.command_force_win.connect(func(stars: int) -> void:
		admin.close_console()
		GameState.force_win(stars)
		board_view.sync_end_state()
		AudioManager.play_sfx("win")
	)
	admin.command_force_lose.connect(func() -> void:
		admin.close_console()
		GameState.force_lose()
		board_view.sync_end_state()
		AudioManager.play_sfx("lose")
	)
	admin.command_add_score.connect(func(amount: int) -> void:
		GameState.add_raw_score(amount)
		if GameState.check_end_condition() == "WON":
			board_view.sync_end_state()
			admin.close_console()
			AudioManager.play_sfx("win")
		else:
			admin.refresh_status()
	)
	admin.command_add_moves.connect(func(amount: int) -> void:
		GameState.add_moves(amount)
		admin.refresh_status()
	)
	admin.command_add_coins.connect(func(amount: int) -> void:
		EconomyManager.add_coins(amount)
		admin.refresh_status()
	)
	admin.command_reshuffle.connect(func() -> void:
		board_view.force_reshuffle()
	)
	admin.command_unlock_levels.connect(func(up_to: int) -> void:
		ProgressManager.unlock_up_to(up_to)
		if up_to >= 30:
			SettingsManager.set_unlock_all_levels(true)
	)
	admin.command_reset_progress.connect(func() -> void:
		SettingsManager.set_unlock_all_levels(false)
		ProgressManager.reset_progress()
		EconomyManager.reset_economy()
	)
	admin.command_set_fps.connect(func(fps_val: int) -> void:
		SettingsManager.set_target_fps(fps_val)
	)
