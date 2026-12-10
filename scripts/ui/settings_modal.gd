extends Control
## Centered 3D Candy-themed Settings modal with world crown ornament, lollipop sliders,
## candy toggles, performance controls, tutorial replay, navigation, and safe exit.

signal closed
signal restart_requested
signal map_requested
signal admin_requested
signal quit_requested
signal tutorial_requested

var _panel: PanelContainer
var _scroll: ScrollContainer
var _content_vbox: VBoxContainer
var _title_banner: PanelContainer
var _audio_card: PanelContainer
var _perf_card: PanelContainer

var _master_slider: HSlider
var _master_pct: Label
var _music_slider: HSlider
var _music_pct: Label
var _music_mute: CheckButton
var _sfx_slider: HSlider
var _sfx_pct: Label
var _sfx_mute: CheckButton
var _fps_option: OptionButton
var _show_fps_check: CheckButton
var _unlock_all_check: CheckButton

var _close_btn: Button
var _tutorial_btn: Button
var _resume_btn: Button
var _restart_btn: Button
var _map_btn: Button
var _quit_btn: Button
var _admin_btn: Button

var _is_syncing: bool = false


func _ready() -> void:
	ThemeStyler.make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func open_modal() -> void:
	_sync_from_settings()
	_apply_responsive_layout()
	call_deferred("_apply_responsive_layout")
	visible = true
	if _panel != null:
		_panel.pivot_offset = _panel.size * 0.5
		_panel.scale = Vector2(0.92, 0.92)
		var tw: Tween = _panel.create_tween()
		tw.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_modal() -> void:
	visible = false
	closed.emit()


func apply_theme(hud_palette: Dictionary, theme_id: String = "fruits") -> void:
	if _panel == null:
		return
	var panel_bg: Color = ThemeStyler.parse_hex(hud_palette, "panel_bg", Color(0.24, 0.14, 0.10, 0.96))
	var bar_bg: Color = ThemeStyler.parse_hex(hud_palette, "bar_bg", Color(0.18, 0.10, 0.08, 0.92))
	var border: Color = ThemeStyler.parse_hex(hud_palette, "bar_border", Color(0.85, 0.65, 0.36))
	var accent: Color = ThemeStyler.parse_hex(hud_palette, "accent", Color(0.95, 0.76, 0.30))
	var btn_bg: Color = ThemeStyler.parse_hex(hud_palette, "btn_bg", Color(0.78, 0.28, 0.38))
	var btn_hover: Color = ThemeStyler.parse_hex(hud_palette, "btn_hover", Color(0.88, 0.36, 0.46))

	_panel.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_modal_box(theme_id, panel_bg, border))
	if _title_banner != null:
		_title_banner.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(btn_bg.darkened(0.12), border.lightened(0.14), 18, 3))
	var card_bg: Color = bar_bg.darkened(0.16)
	var card_border: Color = border.darkened(0.18)
	if _audio_card != null:
		_audio_card.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(card_bg, card_border, 20, 3))
	if _perf_card != null:
		_perf_card.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(card_bg, card_border, 20, 3))

	ThemeStyler.style_candy_slider(_master_slider, accent.darkened(0.12), accent.lightened(0.15), border)
	ThemeStyler.style_candy_slider(_music_slider, Color(0.28, 0.76, 0.64), Color(0.62, 0.94, 0.84), border)
	ThemeStyler.style_candy_slider(_sfx_slider, Color(0.88, 0.40, 0.62), Color(0.98, 0.72, 0.86), border)

	ThemeStyler.style_candy_toggle(_music_mute)
	ThemeStyler.style_candy_toggle(_sfx_mute)
	ThemeStyler.style_candy_toggle(_show_fps_check)
	ThemeStyler.style_candy_toggle(_unlock_all_check)

	ThemeStyler.apply_button_theme(_fps_option, Color(0.26, 0.19, 0.30), Color(0.36, 0.27, 0.42), 14, border)
	ThemeStyler.apply_button_theme(_tutorial_btn, Color(0.22, 0.54, 0.74), Color(0.32, 0.66, 0.86), 16, Color(0.62, 0.90, 0.98))
	ThemeStyler.apply_button_theme(_resume_btn, btn_bg, btn_hover, 16, border)
	ThemeStyler.apply_button_theme(_restart_btn, Color(0.24, 0.46, 0.78), Color(0.32, 0.56, 0.88), 16)
	ThemeStyler.apply_button_theme(_map_btn, Color(0.22, 0.58, 0.42), Color(0.30, 0.70, 0.52), 16)
	ThemeStyler.apply_button_theme(_close_btn, Color(0.66, 0.22, 0.34), Color(0.82, 0.32, 0.44), 16, border)
	ThemeStyler.apply_button_theme(_quit_btn, Color(0.64, 0.16, 0.22), Color(0.80, 0.24, 0.30), 16)
	if _admin_btn != null:
		ThemeStyler.apply_button_theme(_admin_btn, Color(0.36, 0.26, 0.58), Color(0.48, 0.36, 0.72), 16)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	ThemeStyler.make_full_rect(backdrop)
	backdrop.color = Color(0.03, 0.02, 0.06, 0.78)
	ThemeStyler.bind_backdrop_close(backdrop, func() -> void:
		AudioManager.play_sfx("click")
		close_modal()
	)
	add_child(backdrop)

	var safe_margin := MarginContainer.new()
	ThemeStyler.make_full_rect(safe_margin)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_margin.add_theme_constant_override("margin_left", 10)
	safe_margin.add_theme_constant_override("margin_right", 10)
	safe_margin.add_theme_constant_override("margin_top", 18)
	safe_margin.add_theme_constant_override("margin_bottom", 14)
	add_child(safe_margin)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_margin.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(840, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	_panel.add_child(margin)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 14)
	margin.add_child(outer_v)

	# Stylized Candy Ribbon Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer_v.add_child(header)

	_title_banner = PanelContainer.new()
	_title_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_banner)

	var tb_margin := MarginContainer.new()
	tb_margin.add_theme_constant_override("margin_left", 18)
	tb_margin.add_theme_constant_override("margin_right", 18)
	tb_margin.add_theme_constant_override("margin_top", 8)
	tb_margin.add_theme_constant_override("margin_bottom", 8)
	_title_banner.add_child(tb_margin)

	var tb_hbox := HBoxContainer.new()
	tb_hbox.add_theme_constant_override("separation", 10)
	tb_margin.add_child(tb_hbox)

	var gear_tex := TextureRect.new()
	gear_tex.texture = ResourceLoader.load("res://assets/ui/icon_gear.svg") as Texture2D
	gear_tex.custom_minimum_size = Vector2(44, 44)
	gear_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gear_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tb_hbox.add_child(gear_tex)

	var title := Label.new()
	title.text = "AJUSTES DULCES"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_outline_color", Color(0.10, 0.04, 0.06, 0.90))
	title.add_theme_constant_override("outline_size", 6)
	tb_hbox.add_child(title)

	_close_btn = Button.new()
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(82, 76)
	_close_btn.add_theme_font_size_override("font_size", 34)
	_close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		close_modal()
	)
	header.add_child(_close_btn)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(_scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 26)
	_content_vbox = vbox
	_scroll.add_child(vbox)

	# Sub-Card 1: Audio & Music
	_audio_card = PanelContainer.new()
	vbox.add_child(_audio_card)

	var audio_margin := MarginContainer.new()
	audio_margin.add_theme_constant_override("margin_left", 20)
	audio_margin.add_theme_constant_override("margin_right", 20)
	audio_margin.add_theme_constant_override("margin_top", 14)
	audio_margin.add_theme_constant_override("margin_bottom", 14)
	_audio_card.add_child(audio_margin)

	var audio_v := VBoxContainer.new()
	audio_v.add_theme_constant_override("separation", 10)
	audio_margin.add_child(audio_v)

	var audio_hdr := Label.new()
	audio_hdr.text = "Sonido y Música"
	audio_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56))
	audio_hdr.add_theme_font_size_override("font_size", 27)
	audio_v.add_child(audio_hdr)

	var master_row: Dictionary = _create_slider_row("Volumen General", audio_v)
	_master_slider = master_row["slider"]
	_master_pct = master_row["pct"]
	_master_slider.value_changed.connect(_on_master_changed)

	var music_row: Dictionary = _create_slider_row("Música", audio_v)
	_music_slider = music_row["slider"]
	_music_pct = music_row["pct"]
	_music_slider.value_changed.connect(_on_music_changed)

	var sfx_row: Dictionary = _create_slider_row("Efectos (SFX)", audio_v)
	_sfx_slider = sfx_row["slider"]
	_sfx_pct = sfx_row["pct"]
	_sfx_slider.value_changed.connect(_on_sfx_changed)

	var mute_grid := HBoxContainer.new()
	mute_grid.add_theme_constant_override("separation", 16)
	audio_v.add_child(mute_grid)

	_music_mute = CheckButton.new()
	_music_mute.text = "Silenciar música"
	_music_mute.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_mute.add_theme_font_size_override("font_size", 24)
	_music_mute.toggled.connect(_on_music_mute_toggled)
	mute_grid.add_child(_music_mute)

	_sfx_mute = CheckButton.new()
	_sfx_mute.text = "Silenciar efectos"
	_sfx_mute.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_mute.add_theme_font_size_override("font_size", 24)
	_sfx_mute.toggled.connect(_on_sfx_mute_toggled)
	mute_grid.add_child(_sfx_mute)

	# Sub-Card 2: Performance, Gameplay & Interactive Tutorial
	_perf_card = PanelContainer.new()
	vbox.add_child(_perf_card)

	var perf_margin := MarginContainer.new()
	perf_margin.add_theme_constant_override("margin_left", 20)
	perf_margin.add_theme_constant_override("margin_right", 20)
	perf_margin.add_theme_constant_override("margin_top", 14)
	perf_margin.add_theme_constant_override("margin_bottom", 14)
	_perf_card.add_child(perf_margin)

	var perf_v := VBoxContainer.new()
	perf_v.add_theme_constant_override("separation", 10)
	perf_margin.add_child(perf_v)

	var perf_hdr := Label.new()
	perf_hdr.text = "Juego y Rendimiento"
	perf_hdr.add_theme_color_override("font_color", Color(0.76, 0.94, 0.88))
	perf_hdr.add_theme_font_size_override("font_size", 27)
	perf_v.add_child(perf_hdr)

	var fps_hbox := HBoxContainer.new()
	fps_hbox.add_theme_constant_override("separation", 14)
	perf_v.add_child(fps_hbox)

	var fps_lbl := Label.new()
	fps_lbl.text = "Límite de FPS"
	fps_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_lbl.add_theme_font_size_override("font_size", 26)
	fps_hbox.add_child(fps_lbl)

	_fps_option = OptionButton.new()
	_fps_option.custom_minimum_size = Vector2(300, 64)
	_fps_option.add_theme_font_size_override("font_size", 25)
	_fps_option.add_item("Auto (VSync)", 0)
	_fps_option.add_item("60 FPS", 60)
	_fps_option.add_item("120 FPS", 120)
	_fps_option.item_selected.connect(_on_fps_selected)
	fps_hbox.add_child(_fps_option)

	_show_fps_check = CheckButton.new()
	_show_fps_check.text = "Mostrar contador de FPS"
	_show_fps_check.add_theme_font_size_override("font_size", 24)
	_show_fps_check.toggled.connect(_on_show_fps_toggled)
	perf_v.add_child(_show_fps_check)

	_unlock_all_check = CheckButton.new()
	_unlock_all_check.text = "Desbloquear 30 niveles (Prueba)"
	_unlock_all_check.add_theme_font_size_override("font_size", 24)
	_unlock_all_check.toggled.connect(_on_unlock_all_toggled)
	perf_v.add_child(_unlock_all_check)

	_tutorial_btn = Button.new()
	_tutorial_btn.text = "Repetir Tutorial Interactivo"
	_tutorial_btn.custom_minimum_size = Vector2(0, 84)
	_tutorial_btn.add_theme_font_size_override("font_size", 28)
	_tutorial_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		visible = false
		tutorial_requested.emit()
	)
	perf_v.add_child(_tutorial_btn)

	# Action Buttons Grid
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 16)
	vbox.add_child(grid)

	_resume_btn = _make_action_btn("Continuar", grid)
	_resume_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		close_modal()
	)

	_restart_btn = _make_action_btn("Reiniciar Nivel", grid)
	_restart_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		visible = false
		restart_requested.emit()
	)

	_map_btn = _make_action_btn("Mapa de Mundos", grid)
	_map_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		visible = false
		map_requested.emit()
	)

	_quit_btn = _make_action_btn("Salir del Juego", grid)
	_quit_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		quit_requested.emit()
	)

	if OS.is_debug_build():
		_admin_btn = Button.new()
		_admin_btn.text = "Consola Admin (DEV)"
		_admin_btn.custom_minimum_size = Vector2(0, 70)
		_admin_btn.add_theme_font_size_override("font_size", 26)
		_admin_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			visible = false
			admin_requested.emit()
		)
		vbox.add_child(_admin_btn)


func _apply_responsive_layout() -> void:
	if _panel == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var m: Dictionary = ResponsiveLayout.compute(vp)
	var mw: float = clampf(vp.x * 0.96, float(m["modal_w"]), maxf(vp.x - 20.0, 560.0))
	var mh: float = clampf(vp.y * 0.95, 580.0, maxf(vp.y - 28.0, 580.0))
	_panel.custom_minimum_size = Vector2(mw, mh)
	_panel.size = Vector2(mw, mh)
	if _scroll != null and _content_vbox != null:
		_scroll.custom_minimum_size.y = maxf(mh - 210.0, 320.0)
	_panel.reset_size()


func _create_slider_row(label_text: String, parent: VBoxContainer) -> Dictionary:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	row.add_child(top)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 30)
	top.add_child(lbl)

	var pct_pill := PanelContainer.new()
	pct_pill.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(Color(0.14, 0.08, 0.10, 0.92), Color(0.86, 0.66, 0.36), 12, 3))
	top.add_child(pct_pill)

	var pm := MarginContainer.new()
	pm.add_theme_constant_override("margin_left", 14)
	pm.add_theme_constant_override("margin_right", 14)
	pm.add_theme_constant_override("margin_top", 4)
	pm.add_theme_constant_override("margin_bottom", 4)
	pct_pill.add_child(pm)

	var pct := Label.new()
	pct.text = "85%"
	pct.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	pct.add_theme_font_size_override("font_size", 28)
	pm.add_child(pct)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.custom_minimum_size = Vector2(0, 58)
	row.add_child(slider)

	return {"slider": slider, "pct": pct}


func _make_action_btn(text: String, parent: GridContainer) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 104)
	btn.add_theme_font_size_override("font_size", 35)
	parent.add_child(btn)
	return btn


func _sync_from_settings() -> void:
	_is_syncing = true
	_master_slider.value = roundf(SettingsManager.master_volume * 100.0)
	_master_pct.text = "%d%%" % int(_master_slider.value)
	_music_slider.value = roundf(SettingsManager.music_volume * 100.0)
	_music_pct.text = "%d%%" % int(_music_slider.value)
	_music_mute.button_pressed = SettingsManager.music_muted
	_sfx_slider.value = roundf(SettingsManager.sfx_volume * 100.0)
	_sfx_pct.text = "%d%%" % int(_sfx_slider.value)
	_sfx_mute.button_pressed = SettingsManager.sfx_muted
	_show_fps_check.button_pressed = SettingsManager.show_fps
	_unlock_all_check.button_pressed = SettingsManager.unlock_all_levels

	for i: int in range(_fps_option.item_count):
		if _fps_option.get_item_id(i) == SettingsManager.target_fps:
			_fps_option.select(i)
			break
	_is_syncing = false


func _on_master_changed(val: float) -> void:
	_master_pct.text = "%d%%" % int(val)
	if not _is_syncing:
		SettingsManager.set_master_volume(val / 100.0)


func _on_music_changed(val: float) -> void:
	_music_pct.text = "%d%%" % int(val)
	if not _is_syncing:
		SettingsManager.set_music_volume(val / 100.0)


func _on_music_mute_toggled(toggled: bool) -> void:
	if not _is_syncing:
		SettingsManager.set_music_muted(toggled)


func _on_sfx_changed(val: float) -> void:
	_sfx_pct.text = "%d%%" % int(val)
	if not _is_syncing:
		SettingsManager.set_sfx_volume(val / 100.0)


func _on_sfx_mute_toggled(toggled: bool) -> void:
	if not _is_syncing:
		SettingsManager.set_sfx_muted(toggled)
		if not toggled:
			AudioManager.play_sfx("click")


func _on_fps_selected(index: int) -> void:
	if not _is_syncing:
		var fps_val: int = _fps_option.get_item_id(index)
		SettingsManager.set_target_fps(fps_val)
		AudioManager.play_sfx("click")


func _on_show_fps_toggled(toggled: bool) -> void:
	if not _is_syncing:
		SettingsManager.set_show_fps(toggled)
		AudioManager.play_sfx("click")


func _on_unlock_all_toggled(toggled: bool) -> void:
	if not _is_syncing:
		SettingsManager.set_unlock_all_levels(toggled)
		AudioManager.play_sfx("click")
