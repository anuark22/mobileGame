extends Control
## Centered World & Level Map selector displaying miniature themed previews,
## 30 level cards with difficulty, grid dimensions, stars, and coin rewards.

signal level_selected(level_id: int)
signal closed
signal settings_requested
signal shop_requested
signal quit_requested

var _catalog: WorldCatalog
var _selected_world_idx: int = 0
var _active_palette: Dictionary = {}

var _main_panel: PanelContainer
var _banner_panel: PanelContainer
var _banner_thumb: TextureRect
var _world_tabs: Array[Button] = []
var _total_stars_label: Label
var _coins_label: Label
var _world_title_label: Label
var _world_sub_label: Label
var _world_stars_label: Label
var _levels_grid: GridContainer
var _settings_btn: Button
var _shop_btn: Button
var _back_btn: Button
var _quit_btn: Button
var _close_btn: Button


func _ready() -> void:
	ThemeStyler.make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	ProgressManager.progress_changed.connect(_refresh_levels)
	EconomyManager.coins_changed.connect(func(_c: int) -> void: _refresh_levels())
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func setup(catalog: WorldCatalog) -> void:
	_catalog = catalog
	_refresh_tabs()
	_refresh_levels()


func open_map(initial_world_idx: int = -1) -> void:
	if initial_world_idx >= 0:
		_selected_world_idx = clampi(initial_world_idx, 0, 2)
	_apply_responsive_layout()
	_refresh_tabs()
	_refresh_levels()
	visible = true
	if _main_panel != null:
		_main_panel.pivot_offset = _main_panel.size * 0.5
		_main_panel.scale = Vector2(0.94, 0.94)
		var tw: Tween = _main_panel.create_tween()
		tw.tween_property(_main_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_map() -> void:
	visible = false
	closed.emit()


func apply_theme(hud_palette: Dictionary, theme_id: String = "fruits") -> void:
	_active_palette = hud_palette
	if _main_panel == null:
		return
	var panel_bg: Color = ThemeStyler.parse_hex(hud_palette, "panel_bg", Color(0.22, 0.14, 0.12, 0.96))
	var bar_bg: Color = ThemeStyler.parse_hex(hud_palette, "bar_bg", Color(0.18, 0.11, 0.10, 0.92))
	var border: Color = ThemeStyler.parse_hex(hud_palette, "bar_border", Color(0.84, 0.64, 0.36))
	var btn_bg: Color = ThemeStyler.parse_hex(hud_palette, "btn_bg", Color(0.78, 0.28, 0.38))
	var btn_hover: Color = ThemeStyler.parse_hex(hud_palette, "btn_hover", Color(0.88, 0.36, 0.46))

	_main_panel.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_modal_box(theme_id, panel_bg, border))
	_banner_panel.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(bar_bg, border, 22, 3))
	ThemeStyler.apply_button_theme(_settings_btn, Color(0.28, 0.36, 0.62), Color(0.36, 0.46, 0.74), 16, border)
	ThemeStyler.apply_button_theme(_shop_btn, Color(0.76, 0.48, 0.16), Color(0.88, 0.58, 0.24), 16, Color(0.98, 0.84, 0.48))
	ThemeStyler.apply_button_theme(_back_btn, btn_bg, btn_hover, 16, border)
	ThemeStyler.apply_button_theme(_quit_btn, Color(0.62, 0.18, 0.24), Color(0.78, 0.26, 0.32), 16)
	ThemeStyler.apply_button_theme(_close_btn, Color(0.62, 0.20, 0.32), Color(0.78, 0.28, 0.40), 16, border)
	_refresh_tabs()
	_refresh_levels()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	ThemeStyler.make_full_rect(backdrop)
	backdrop.color = Color(0.03, 0.02, 0.07, 0.78)
	ThemeStyler.bind_backdrop_close(backdrop, func() -> void:
		AudioManager.play_sfx("click")
		close_map()
	)
	add_child(backdrop)

	var safe_margin := MarginContainer.new()
	ThemeStyler.make_full_rect(safe_margin)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_margin.add_theme_constant_override("margin_left", 24)
	safe_margin.add_theme_constant_override("margin_right", 24)
	safe_margin.add_theme_constant_override("margin_top", 56)
	safe_margin.add_theme_constant_override("margin_bottom", 32)
	add_child(safe_margin)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_margin.add_child(center)

	_main_panel = PanelContainer.new()
	_main_panel.custom_minimum_size = Vector2(900, 1400)
	_main_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_main_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	_main_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	# Header
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(hbox)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(title_box)

	var title := Label.new()
	title.text = "MAPA DE MUNDOS"
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.05, 0.95))
	title.add_theme_constant_override("outline_size", 5)
	title_box.add_child(title)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 18)
	title_box.add_child(stats_row)

	_total_stars_label = Label.new()
	_total_stars_label.text = "★ 0 / 90"
	_total_stars_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	_total_stars_label.add_theme_font_size_override("font_size", 26)
	stats_row.add_child(_total_stars_label)

	_coins_label = Label.new()
	_coins_label.text = "Monedas: 120"
	_coins_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.45))
	_coins_label.add_theme_font_size_override("font_size", 26)
	stats_row.add_child(_coins_label)

	_shop_btn = Button.new()
	_shop_btn.text = "Tienda"
	_shop_btn.icon = load("res://assets/ui/icon_shop.svg") as Texture2D
	_shop_btn.expand_icon = true
	_shop_btn.custom_minimum_size = Vector2(156, 68)
	_shop_btn.add_theme_font_size_override("font_size", 24)
	_shop_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		shop_requested.emit()
	)
	hbox.add_child(_shop_btn)

	_settings_btn = Button.new()
	_settings_btn.icon = load("res://assets/ui/icon_gear.svg") as Texture2D
	_settings_btn.expand_icon = true
	_settings_btn.custom_minimum_size = Vector2(68, 68)
	_settings_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		settings_requested.emit()
	)
	hbox.add_child(_settings_btn)

	_close_btn = Button.new()
	_close_btn.text = "X"
	_close_btn.custom_minimum_size = Vector2(68, 68)
	_close_btn.add_theme_font_size_override("font_size", 28)
	_close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		close_map()
	)
	hbox.add_child(_close_btn)

	# World Selector Tabs
	var tabs_hbox := HBoxContainer.new()
	tabs_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(tabs_hbox)

	var tab_names: Array[String] = ["1. Frutalandia", "2. ChocoFizz", "3. Nube Dulce"]
	for i: int in range(3):
		var tab_btn := Button.new()
		tab_btn.text = tab_names[i]
		tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_btn.custom_minimum_size = Vector2(0, 72)
		tab_btn.add_theme_font_size_override("font_size", 24)
		var world_idx: int = i
		tab_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			_selected_world_idx = world_idx
			_refresh_tabs()
			_refresh_levels()
		)
		tabs_hbox.add_child(tab_btn)
		_world_tabs.append(tab_btn)

	# Selected World Banner with Miniature Preview
	_banner_panel = PanelContainer.new()
	vbox.add_child(_banner_panel)

	var b_margin := MarginContainer.new()
	b_margin.add_theme_constant_override("margin_left", 16)
	b_margin.add_theme_constant_override("margin_right", 18)
	b_margin.add_theme_constant_override("margin_top", 12)
	b_margin.add_theme_constant_override("margin_bottom", 12)
	_banner_panel.add_child(b_margin)

	var b_hbox := HBoxContainer.new()
	b_hbox.add_theme_constant_override("separation", 16)
	b_margin.add_child(b_hbox)

	_banner_thumb = TextureRect.new()
	_banner_thumb.custom_minimum_size = Vector2(96, 146)
	_banner_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	b_hbox.add_child(_banner_thumb)

	var b_left := VBoxContainer.new()
	b_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_left.alignment = BoxContainer.ALIGNMENT_CENTER
	b_left.add_theme_constant_override("separation", 6)
	b_hbox.add_child(b_left)

	_world_title_label = Label.new()
	_world_title_label.add_theme_font_size_override("font_size", 36)
	b_left.add_child(_world_title_label)

	_world_sub_label = Label.new()
	_world_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_world_sub_label.add_theme_font_size_override("font_size", 25)
	b_left.add_child(_world_sub_label)

	_world_stars_label = Label.new()
	_world_stars_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	_world_stars_label.add_theme_font_size_override("font_size", 32)
	_world_stars_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b_hbox.add_child(_world_stars_label)

	# 10-Level Scrollable Grid
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_levels_grid = GridContainer.new()
	_levels_grid.columns = 2
	_levels_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_levels_grid.add_theme_constant_override("h_separation", 14)
	_levels_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_levels_grid)

	# Footer Actions
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	vbox.add_child(footer)

	_back_btn = Button.new()
	_back_btn.text = "Volver al Juego"
	_back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back_btn.custom_minimum_size = Vector2(0, 78)
	_back_btn.add_theme_font_size_override("font_size", 27)
	_back_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		close_map()
	)
	footer.add_child(_back_btn)

	_quit_btn = Button.new()
	_quit_btn.text = "Salir del Juego"
	_quit_btn.custom_minimum_size = Vector2(260, 78)
	_quit_btn.add_theme_font_size_override("font_size", 27)
	_quit_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		quit_requested.emit()
	)
	footer.add_child(_quit_btn)


func _apply_responsive_layout() -> void:
	if _main_panel == null:
		return
	var m: Dictionary = ResponsiveLayout.compute(get_viewport().get_visible_rect().size)
	_main_panel.custom_minimum_size = Vector2(float(m["modal_w"]), clampf(float(m["modal_max_h"]) - 40.0, 500.0, 1420.0))
	if _levels_grid != null:
		_levels_grid.columns = int(m["map_cols"])


func _refresh_tabs() -> void:
	if _catalog == null:
		return
	var worlds: Array[Dictionary] = _catalog.get_worlds()
	for i: int in range(_world_tabs.size()):
		if i < worlds.size():
			var w: Dictionary = worlds[i]
			_world_tabs[i].text = "%d. %s" % [i + 1, str(w.get("name", ""))]
			var w_hud: Dictionary = w.get("hud", {}) as Dictionary
			var accent: Color = ThemeStyler.parse_hex(w_hud, "btn_bg", Color(0.5, 0.35, 0.8))
			if i == _selected_world_idx:
				ThemeStyler.apply_button_theme(_world_tabs[i], accent, accent.lightened(0.15), 14)
			else:
				ThemeStyler.apply_button_theme(_world_tabs[i], Color(0.18, 0.16, 0.26), Color(0.26, 0.24, 0.38), 14)


func _refresh_levels() -> void:
	if _catalog == null or _levels_grid == null:
		return

	var total_stars: int = ProgressManager.get_world_stars(1, 30)
	_total_stars_label.text = "★ %d / 90" % total_stars
	_coins_label.text = "Monedas: %d" % EconomyManager.get_coins()

	var world_data: Dictionary = _catalog.get_world(_selected_world_idx)
	if world_data.is_empty():
		return

	_world_title_label.text = "Mundo %d: %s" % [_selected_world_idx + 1, str(world_data.get("name", ""))]
	_world_sub_label.text = str(world_data.get("subtitle", ""))
	var w_hud: Dictionary = world_data.get("hud", {}) as Dictionary
	var text_muted: Color = ThemeStyler.parse_hex(w_hud, "text_muted", Color(0.85, 0.85, 0.95))
	_world_sub_label.add_theme_color_override("font_color", text_muted)

	var bgs: Array = world_data.get("backgrounds", [])
	if not bgs.is_empty() and _banner_thumb != null:
		var preview_path: String = str(bgs[0])
		if ResourceLoader.exists(preview_path):
			_banner_thumb.texture = load(preview_path) as Texture2D

	var levels: Array = world_data.get("levels", [])
	var start_id: int = _selected_world_idx * 10 + 1
	var end_id: int = start_id + 9
	var w_stars: int = ProgressManager.get_world_stars(start_id, end_id)
	_world_stars_label.text = "%d / 30 ★" % w_stars

	for child in _levels_grid.get_children():
		child.queue_free()

	var card_bg: Color = ThemeStyler.parse_hex(w_hud, "bar_bg", Color(0.18, 0.14, 0.26, 0.92))
	var card_hover: Color = ThemeStyler.parse_hex(w_hud, "btn_bg", Color(0.75, 0.30, 0.55))

	for lv in levels:
		if not (lv is Dictionary):
			continue
		var lv_dict: Dictionary = lv as Dictionary
		var lv_id: int = int(lv_dict.get("id", 1))
		var w_num: int = int(lv_dict.get("world_level", 1))
		var lv_name: String = str(lv_dict.get("name", ""))
		var diff: String = str(lv_dict.get("difficulty", "normal"))
		var r_cnt: int = int(lv_dict.get("rows", 8))
		var c_cnt: int = int(lv_dict.get("cols", 8))
		var moves_cnt: int = int(lv_dict.get("max_moves", 20))
		var unlocked: bool = ProgressManager.is_level_unlocked(lv_id)
		var earned_stars: int = ProgressManager.get_stars(lv_id)
		var best: int = ProgressManager.get_best_score(lv_id)
		var coin_prev: int = EconomyManager.preview_level_reward(_selected_world_idx, diff, earned_stars > 0)

		var diff_es: String = "Difícil" if diff == "hard" else ("Medio" if diff == "medium" else "Normal")

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 182)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = not unlocked
		btn.add_theme_font_size_override("font_size", 27)

		var star_text: String = ""
		for s: int in range(3):
			star_text += "★" if s < earned_stars else "☆"

		if unlocked:
			var reward_tag: String = ("Farm: +%d" % coin_prev) if earned_stars > 0 else ("1ª vez: +%d" % coin_prev)
			var score_line: String = ("Mejor: %d · %s" % [best, reward_tag]) if best > 0 else reward_tag
			btn.text = "Nv.%d · %s\n%s  (%dx%d · %d movs)\n%s · %s" % [w_num, lv_name, star_text, c_cnt, r_cnt, moves_cnt, diff_es, score_line]
			ThemeStyler.apply_button_theme(btn, card_bg, card_hover, 18)
			btn.pressed.connect(func() -> void:
				AudioManager.play_sfx("click")
				visible = false
				level_selected.emit(lv_id)
			)
		else:
			btn.text = "Nv.%d · %s\n🔒 Bloqueado (%s)\nCompleta el anterior" % [w_num, lv_name, diff_es]
			ThemeStyler.apply_button_theme(btn, Color(0.12, 0.11, 0.16, 0.65), Color(0.16, 0.15, 0.22, 0.65), 18)

		_levels_grid.add_child(btn)
