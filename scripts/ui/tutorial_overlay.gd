class_name TutorialOverlay
extends Control
## Animated interactive onboarding overlay:
## Steps 0..2: HUD spotlights (bar, finite moves/coins, map & settings)
## Steps 3..5: Live playable 5x5 mini-board with animated hand pointer (match, ice blocker, Martillo Dulce)
## Step 6: Interactive booster & Shop showcase card with crisp big text & responsive scroll.

signal stage_board_requested(stage_idx: int)
signal tutorial_completed
signal tutorial_skipped

const STEP_COUNT: int = 7

var _step_idx: int = -1
var _hammer_subphase: int = 0
var _anim_t: float = 0.0
var _last_card_mode: String = "center"
var _last_spot_key: String = ""
var _get_spot_rect_fn: Callable
var _get_cell_screen_fn: Callable

var _dim_bg: ColorRect
var _spotlight_box: Panel
var _card_holder: Control
var _card_panel: PanelContainer
var _step_pill: Label
var _title_label: Label
var _body_label: Label
var _showcase_scroll: ScrollContainer
var _booster_showcase: VBoxContainer
var _next_btn: Button
var _skip_btn: Button
var _hand_icon: TextureRect
var _mascot_tex: TextureRect


func _ready() -> void:
	ThemeStyler.make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	get_viewport().size_changed.connect(_on_viewport_resized)


func configure(spot_fn: Callable, cell_screen_fn: Callable) -> void:
	_get_spot_rect_fn = spot_fn
	_get_cell_screen_fn = cell_screen_fn


func apply_theme(hud_palette: Dictionary, theme_id: String = "fruits") -> void:
	if _card_panel == null:
		return
	var panel_bg: Color = ThemeStyler.parse_hex(hud_palette, "panel_bg", Color(0.22, 0.13, 0.24, 0.97))
	var border: Color = ThemeStyler.parse_hex(hud_palette, "bar_border", Color(0.96, 0.78, 0.36))
	_card_panel.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_modal_box(theme_id, panel_bg, border))


func start_tutorial() -> void:
	_anim_t = 0.0
	_hammer_subphase = 0
	visible = true
	_show_step(0)


func close_tutorial() -> void:
	visible = false
	_step_idx = -1


func on_board_swap_completed() -> void:
	if visible and _step_idx == 3:
		AudioManager.play_sfx("win")
		_show_step(4)


func on_board_blocker_broken() -> void:
	if visible and _step_idx == 4:
		AudioManager.play_sfx("win")
		_show_step(5)


func on_booster_mode_changed(booster_id: String) -> void:
	if visible and _step_idx == 5:
		if booster_id == "hammer":
			_hammer_subphase = 1
			_body_label.text = "¡Ahora toca la casilla congelada\npara destruir el hielo al instante!"
		else:
			_hammer_subphase = 0
			_body_label.text = "Toca el Martillo Dulce abajo\n(en esta guía es gratis)."


func on_board_booster_used(booster_id: String) -> void:
	if visible and _step_idx == 5 and booster_id == "hammer":
		AudioManager.play_sfx("win")
		_show_step(6)


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta

	if _spotlight_box != null and _spotlight_box.visible:
		var pulse_a: float = 0.78 + sin(_anim_t * 5.0) * 0.22
		_spotlight_box.modulate = Color(1.0, 1.0, 1.0, pulse_a)

	if _mascot_tex != null:
		_mascot_tex.position.y = sin(_anim_t * 3.2) * 4.0

	if _hand_icon != null and _hand_icon.visible:
		_update_hand_pointer()


func _build_ui() -> void:
	_dim_bg = ColorRect.new()
	ThemeStyler.make_full_rect(_dim_bg)
	_dim_bg.color = Color(0.02, 0.01, 0.06, 0.66)
	_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim_bg)

	_spotlight_box = Panel.new()
	_spotlight_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spot_sb := StyleBoxFlat.new()
	spot_sb.bg_color = Color(1.0, 0.96, 0.65, 0.08)
	spot_sb.border_color = Color(1.0, 0.88, 0.34, 0.98)
	spot_sb.set_border_width_all(6)
	spot_sb.set_corner_radius_all(22)
	spot_sb.shadow_color = Color(1.0, 0.82, 0.25, 0.50)
	spot_sb.shadow_size = 16
	_spotlight_box.add_theme_stylebox_override("panel", spot_sb)
	_spotlight_box.visible = false
	add_child(_spotlight_box)

	_card_holder = Control.new()
	ThemeStyler.make_full_rect(_card_holder)
	_card_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card_holder)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(880, 0)
	_card_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_panel.add_theme_stylebox_override(
		"panel",
		ThemeStyler.make_fantasy_modal_box("fruits", Color(0.22, 0.13, 0.24, 0.97), Color(0.96, 0.78, 0.36))
	)
	_card_holder.add_child(_card_panel)

	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 6)
	cm.add_theme_constant_override("margin_right", 6)
	cm.add_theme_constant_override("margin_top", 4)
	cm.add_theme_constant_override("margin_bottom", 4)
	_card_panel.add_child(cm)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	cm.add_child(vbox)

	# Mascot + Title Row
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	vbox.add_child(head)

	var mascot_holder := Control.new()
	mascot_holder.custom_minimum_size = Vector2(126, 126)
	head.add_child(mascot_holder)

	_mascot_tex = TextureRect.new()
	_mascot_tex.texture = ResourceLoader.load("res://assets/ui/mascot_candy.svg") as Texture2D
	_mascot_tex.custom_minimum_size = Vector2(126, 126)
	_mascot_tex.size = Vector2(126, 126)
	_mascot_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mascot_holder.add_child(_mascot_tex)

	var head_txt := VBoxContainer.new()
	head_txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	head_txt.add_theme_constant_override("separation", 4)
	head.add_child(head_txt)

	_step_pill = Label.new()
	_step_pill.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
	_step_pill.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.06, 0.95))
	_step_pill.add_theme_constant_override("outline_size", 6)
	_step_pill.add_theme_font_size_override("font_size", 35)
	head_txt.add_child(_step_pill)

	_title_label = Label.new()
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.06, 0.95))
	_title_label.add_theme_constant_override("outline_size", 7)
	_title_label.add_theme_font_size_override("font_size", 50)
	head_txt.add_child(_title_label)

	_body_label = Label.new()
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_label.add_theme_color_override("font_color", Color(0.97, 0.94, 0.99))
	_body_label.add_theme_color_override("font_outline_color", Color(0.06, 0.02, 0.05, 0.92))
	_body_label.add_theme_constant_override("outline_size", 6)
	_body_label.add_theme_font_size_override("font_size", 42)
	vbox.add_child(_body_label)

	_showcase_scroll = ScrollContainer.new()
	_showcase_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_showcase_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_showcase_scroll.visible = false
	vbox.add_child(_showcase_scroll)

	_booster_showcase = VBoxContainer.new()
	_booster_showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_booster_showcase.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_booster_showcase.alignment = BoxContainer.ALIGNMENT_CENTER
	_booster_showcase.add_theme_constant_override("separation", 16)
	_populate_booster_showcase()
	_showcase_scroll.add_child(_booster_showcase)

	# Bottom Actions
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 14)
	vbox.add_child(btns)

	_skip_btn = Button.new()
	_skip_btn.text = "Saltar guía"
	_skip_btn.custom_minimum_size = Vector2(280, 96)
	_skip_btn.add_theme_font_size_override("font_size", 35)
	ThemeStyler.apply_button_theme(_skip_btn, Color(0.32, 0.24, 0.36), Color(0.42, 0.32, 0.48), 18)
	_skip_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		close_tutorial()
		tutorial_skipped.emit()
	)
	btns.add_child(_skip_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(sp)

	_next_btn = Button.new()
	_next_btn.text = "Siguiente >"
	_next_btn.custom_minimum_size = Vector2(380, 100)
	_next_btn.add_theme_font_size_override("font_size", 37)
	ThemeStyler.apply_button_theme(_next_btn, Color(0.20, 0.66, 0.44), Color(0.28, 0.78, 0.54), 18, Color(0.98, 0.88, 0.44))
	_next_btn.pressed.connect(_on_next_pressed)
	btns.add_child(_next_btn)

	# Animated pointing hand over HUD/Board targets
	_hand_icon = TextureRect.new()
	_hand_icon.texture = ResourceLoader.load("res://assets/ui/hand_pointer.svg") as Texture2D
	_hand_icon.custom_minimum_size = Vector2(74, 74)
	_hand_icon.size = Vector2(74, 74)
	_hand_icon.pivot_offset = Vector2(24, 14)
	_hand_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hand_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hand_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_icon.z_index = 12
	_hand_icon.visible = false
	add_child(_hand_icon)


func _populate_booster_showcase() -> void:
	for item: Dictionary in EconomyManager.BOOSTER_CATALOG:
		if bool(item.get("dock_only_when_owned", false)):
			continue
		var bid: String = str(item["id"])
		var tip: String = ""
		match bid:
			"hammer":
				tip = "Rompe 1 caramelo o capa de bloque al instante."
			"shuffle":
				tip = "Mezcla todo el tablero sin gastar turnos."
			"extra_moves":
				tip = "Suma +5 turnos extra cuando casi ganas."
			"color_blast":
				tip = "Elimina todos los caramelos de un mismo color."

		var row_p := PanelContainer.new()
		row_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row_p.add_theme_stylebox_override(
			"panel",
			ThemeStyler.make_candy_panel_box(Color(0.16, 0.10, 0.19, 0.94), Color(0.84, 0.64, 0.38), 20, 3)
		)
		_booster_showcase.add_child(row_p)

		var rm := MarginContainer.new()
		rm.add_theme_constant_override("margin_left", 22)
		rm.add_theme_constant_override("margin_right", 22)
		rm.add_theme_constant_override("margin_top", 18)
		rm.add_theme_constant_override("margin_bottom", 18)
		row_p.add_child(rm)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 22)
		rm.add_child(rh)

		var ic := TextureRect.new()
		ic.texture = ResourceLoader.load(str(item["icon"])) as Texture2D
		ic.custom_minimum_size = Vector2(120, 120)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rh.add_child(ic)

		var txt_v := VBoxContainer.new()
		txt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_v.alignment = BoxContainer.ALIGNMENT_CENTER
		txt_v.add_theme_constant_override("separation", 3)
		rh.add_child(txt_v)

		var n_lbl := Label.new()
		n_lbl.text = "%s · %d Monedas" % [str(item["name"]), int(item["cost"])]
		n_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
		n_lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.05, 0.94))
		n_lbl.add_theme_constant_override("outline_size", 5)
		n_lbl.add_theme_font_size_override("font_size", 40)
		txt_v.add_child(n_lbl)

		var t_lbl := Label.new()
		t_lbl.text = tip
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t_lbl.add_theme_color_override("font_color", Color(0.95, 0.93, 0.98))
		t_lbl.add_theme_font_size_override("font_size", 32)
		txt_v.add_child(t_lbl)


func _show_step(idx: int) -> void:
	_step_idx = idx
	_anim_t = 0.0
	_step_pill.text = "GUÍA DULCE · PASO %d / %d" % [idx + 1, STEP_COUNT]
	_showcase_scroll.visible = false
	_spotlight_box.visible = false
	_hand_icon.visible = false
	_last_spot_key = ""
	_next_btn.visible = true
	_next_btn.text = "Siguiente >"
	_skip_btn.visible = idx < STEP_COUNT - 1

	match idx:
		0:
			_dim_bg.visible = true
			_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
			_title_label.text = "¡Bienvenido a CandyMatch 3D!"
			_body_label.text = "Arriba ves tu meta, puntaje y bloques.\n¡Llega al objetivo antes de quedarte sin turnos!"
			_place_card_mode("mid_low")
			_highlight_spot("top_bar")
		1:
			_dim_bg.visible = true
			_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
			_title_label.text = "Movimientos y Monedas"
			_body_label.text = "Tus movimientos son limitados.\nGana Monedas Caramelo al completar o repetir niveles."
			_place_card_mode("mid_low")
			_highlight_spot("stats")
		2:
			_dim_bg.visible = true
			_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
			_title_label.text = "3 Mundos y Ajustes"
			_body_label.text = "Toca MAPA para elegir entre 30 niveles\ny el engranaje para audio y tutorial."
			_place_card_mode("mid_low")
			_highlight_spot("map_settings")
		3:
			_dim_bg.visible = false
			_dim_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_next_btn.visible = false
			_title_label.text = "Práctica 1: Une 3 Caramelos"
			_body_label.text = "Desliza o toca los 2 caramelos iluminados\npara formar una línea de 3."
			_place_card_mode("top_clear")
			stage_board_requested.emit(0)
			_hand_icon.visible = true
		4:
			_dim_bg.visible = false
			_dim_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_next_btn.visible = false
			_title_label.text = "Práctica 2: Rompe Bloques"
			_body_label.text = "Haz una combinación al lado del hielo\npara romperlo y liberar la casilla."
			_place_card_mode("top_clear")
			stage_board_requested.emit(1)
			_hand_icon.visible = true
		5:
			_dim_bg.visible = false
			_dim_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_next_btn.visible = false
			_hammer_subphase = 0
			_title_label.text = "Práctica 3: Martillo Dulce"
			_body_label.text = "Toca el Martillo Dulce abajo\n(en esta guía es gratis)."
			_place_card_mode("top_clear")
			stage_board_requested.emit(2)
			_hand_icon.visible = true
		_:
			_dim_bg.visible = true
			_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
			_title_label.text = "Tus Comodines y Tienda"
			_body_label.text = "Úsalos en niveles difíciles y recárgalos en la Tienda:"
			_showcase_scroll.visible = true
			_next_btn.visible = true
			_next_btn.text = "¡Empezar Aventura!"
			_place_card_mode("center")

	_card_panel.pivot_offset = _card_panel.size * 0.5
	_card_panel.scale = Vector2(0.92, 0.92)
	var tw: Tween = _card_panel.create_tween()
	tw.tween_property(_card_panel, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_viewport_resized() -> void:
	if not visible:
		return
	_place_card_mode(_last_card_mode)
	if _last_spot_key != "":
		_highlight_spot(_last_spot_key)


func _place_card_mode(mode: String) -> void:
	_last_card_mode = mode
	var position_card := func() -> void:
		if not is_instance_valid(_card_panel):
			return
		var vp: Vector2 = get_viewport_rect().size
		var m: Dictionary = ResponsiveLayout.compute(vp)
		var card_w: float = float(m["tutorial_card_w"])
		var target_h: float = 0.0
		if _body_label != null:
			_body_label.size_flags_vertical = 0 if mode == "center" else Control.SIZE_EXPAND_FILL
		if mode == "center":
			target_h = clampf(vp.y * 0.65, 540.0, vp.y - 120.0)
			if _showcase_scroll != null and _showcase_scroll.visible:
				_showcase_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
				_showcase_scroll.custom_minimum_size = Vector2(0.0, maxf(target_h - 330.0, 320.0))
				if _booster_showcase != null:
					_booster_showcase.custom_minimum_size.y = _showcase_scroll.custom_minimum_size.y
		elif mode == "mid_low":
			target_h = clampf(vp.y * 0.46, 420.0, vp.y - 380.0)
		_card_panel.custom_minimum_size = Vector2(card_w, target_h)
		_card_panel.size = Vector2(card_w, target_h)
		_card_panel.reset_size()
		var card_h: float = _card_panel.size.y
		var cx: float = (vp.x - card_w) * 0.5
		var py: float = 340.0
		if mode == "top_clear":
			py = clampf(vp.y * 0.14, 220.0, 290.0)
		elif mode == "mid_low":
			py = clampf(vp.y * 0.27, 300.0, maxf(300.0, vp.y - card_h - 48.0))
		else:
			py = clampf((vp.y - card_h) * 0.5, 48.0, maxf(48.0, vp.y - card_h - 48.0))
		_card_panel.position = Vector2(cx, py)

	position_card.call()
	await get_tree().process_frame
	position_card.call()


func _highlight_spot(key: String) -> void:
	_last_spot_key = key
	if not _get_spot_rect_fn.is_valid():
		return
	var r: Rect2 = _get_spot_rect_fn.call(key) as Rect2
	if r.size.x <= 1.0 or r.size.y <= 1.0:
		return
	var pad: float = 10.0
	_spotlight_box.position = r.position - Vector2(pad, pad)
	_spotlight_box.size = r.size + Vector2(pad * 2.0, pad * 2.0)
	_spotlight_box.visible = true


func _update_hand_pointer() -> void:
	if _step_idx == 3 or _step_idx == 4:
		if not _get_cell_screen_fn.is_valid():
			return
		var p_a: Vector2 = _get_cell_screen_fn.call(Vector2i(2, 1)) as Vector2
		var p_b: Vector2 = _get_cell_screen_fn.call(Vector2i(2, 2)) as Vector2
		var cyc: float = fmod(_anim_t, 1.50) / 1.50
		var pos: Vector2 = p_a
		var scl: float = 1.0
		if cyc < 0.16:
			pos = p_a
			scl = lerpf(1.12, 0.88, cyc / 0.16)
		elif cyc < 0.72:
			var u: float = (cyc - 0.16) / 0.56
			u = u * u * (3.0 - 2.0 * u)
			pos = p_a.lerp(p_b, u)
			scl = 0.88
		else:
			pos = p_b
			scl = lerpf(0.88, 1.12, (cyc - 0.72) / 0.28)
		_hand_icon.position = pos - Vector2(18.0, 8.0)
		_hand_icon.scale = Vector2.ONE * scl
		_hand_icon.modulate.a = 1.0 if cyc < 0.90 else lerpf(1.0, 0.25, (cyc - 0.90) / 0.10)
	elif _step_idx == 5:
		var target_pos: Vector2 = Vector2.ZERO
		if _hammer_subphase == 0:
			if _get_spot_rect_fn.is_valid():
				var hr: Rect2 = _get_spot_rect_fn.call("hammer") as Rect2
				target_pos = hr.get_center()
		else:
			if _get_cell_screen_fn.is_valid():
				target_pos = _get_cell_screen_fn.call(Vector2i(2, 2)) as Vector2
		var bob: float = absf(sin(_anim_t * 4.5))
		_hand_icon.position = target_pos + Vector2(-18.0, -8.0 - bob * 18.0)
		_hand_icon.scale = Vector2.ONE * (1.0 - bob * 0.12)
		_hand_icon.modulate.a = 1.0


func _on_next_pressed() -> void:
	AudioManager.play_sfx("click")
	if _step_idx < STEP_COUNT - 1:
		_show_step(_step_idx + 1)
	else:
		close_tutorial()
		tutorial_completed.emit()
