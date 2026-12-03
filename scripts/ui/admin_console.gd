class_name AdminConsole
extends Control
## Dual-mode Admin / Dev Console featuring 1-tap quick buttons (mobile & PC)
## and an interactive CLI for skipping worlds/levels, forcing wins, adding coins, and testing.

signal closed
signal command_goto_level(level_id: int)
signal command_goto_world(world_id: int)
signal command_next_level
signal command_prev_level
signal command_force_win(stars: int)
signal command_force_lose
signal command_add_score(amount: int)
signal command_add_moves(amount: int)
signal command_add_coins(amount: int)
signal command_reshuffle
signal command_unlock_levels(up_to: int)
signal command_reset_progress
signal command_set_fps(fps: int)

var _panel: PanelContainer
var _status_label: Label
var _log_view: RichTextLabel
var _cmd_input: LineEdit
var _send_btn: Button
var _close_btn: Button
var _quick_buttons: Array[Button] = []

var _history: Array[String] = []
var _history_idx: int = -1


func _ready() -> void:
	ThemeStyler.make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_append_log("[color=#9de8ff]Consola Admin lista.[/color] Escribe [b]help[/b] o usa los accesos rápidos.")


func open_console() -> void:
	refresh_status()
	visible = true
	if _cmd_input != null:
		_cmd_input.grab_focus()


func close_console() -> void:
	visible = false
	closed.emit()


func refresh_status() -> void:
	if _status_label == null:
		return
	var local_num: int = ((GameState.current_level_id - 1) % 10) + 1
	_status_label.text = "%s · Nv.%d (ID %d/30) | Pts: %d/%d | Movs: %d | Monedas: %d" % [
		GameState.current_world_name,
		local_num,
		GameState.current_level_id,
		GameState.score,
		GameState.target_score,
		GameState.moves_left,
		EconomyManager.get_coins(),
	]


func apply_theme(hud_palette: Dictionary) -> void:
	if _panel == null:
		return
	var panel_bg: Color = ThemeStyler.parse_hex(hud_palette, "panel_bg", Color(0.14, 0.11, 0.22, 0.97))
	var border: Color = ThemeStyler.parse_hex(hud_palette, "bar_border", Color(0.75, 0.56, 0.36, 0.90))
	var btn_bg: Color = ThemeStyler.parse_hex(hud_palette, "btn_bg", Color(0.84, 0.30, 0.45))
	var btn_hover: Color = ThemeStyler.parse_hex(hud_palette, "btn_hover", Color(0.95, 0.40, 0.56))

	_panel.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(panel_bg, border, 24, 3))
	ThemeStyler.apply_button_theme(_send_btn, btn_bg, btn_hover, 12)
	ThemeStyler.apply_button_theme(_close_btn, Color(0.28, 0.22, 0.34), Color(0.38, 0.32, 0.48), 12)


## Parses and executes an admin CLI command. Returns {"ok": bool, "message": String}.
func execute_command(raw_cmd: String) -> Dictionary:
	var trimmed: String = raw_cmd.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "message": "Comando vacío."}

	var parts: PackedStringArray = trimmed.split(" ", false)
	var verb: String = parts[0].to_lower()
	var msg: String = ""

	match verb:
		"help":
			msg = (
				"Comandos: goto <1..30> | level <1..30> | world <1..3> | map <1..3> | "
				+ "next | prev | win [1|2|3] | lose | score <n> | moves <n> | coins <n> | "
				+ "reshuffle | unlock all | unlock <1..30> | reset progress | fps <0|60|120> | clear"
			)
			_append_log("[color=#ffd059]> %s[/color]\n%s" % [trimmed, msg])
			return {"ok": true, "message": msg}

		"goto", "level":
			if parts.size() < 2 or not parts[1].is_valid_int():
				return _fail(trimmed, "Uso: %s <1..30>" % verb)
			var lv_id: int = parts[1].to_int()
			if lv_id < 1 or lv_id > 30:
				return _fail(trimmed, "Nivel fuera de rango (1..30): %d" % lv_id)
			msg = "Saltando al nivel %d..." % lv_id
			_ok(trimmed, msg)
			command_goto_level.emit(lv_id)
			return {"ok": true, "message": msg}

		"world", "map":
			if parts.size() < 2 or not parts[1].is_valid_int():
				return _fail(trimmed, "Uso: %s <1..3>" % verb)
			var w_id: int = parts[1].to_int()
			if w_id < 1 or w_id > 3:
				return _fail(trimmed, "Mundo fuera de rango (1..3): %d" % w_id)
			msg = "Saltando al mundo %d..." % w_id
			_ok(trimmed, msg)
			command_goto_world.emit(w_id)
			return {"ok": true, "message": msg}

		"next":
			msg = "Avanzando al siguiente nivel..."
			_ok(trimmed, msg)
			command_next_level.emit()
			return {"ok": true, "message": msg}

		"prev":
			msg = "Retrocediendo al nivel anterior..."
			_ok(trimmed, msg)
			command_prev_level.emit()
			return {"ok": true, "message": msg}

		"win":
			var stars: int = 3
			if parts.size() >= 2:
				if not parts[1].is_valid_int():
					return _fail(trimmed, "Uso: win [1|2|3]")
				stars = parts[1].to_int()
				if stars < 1 or stars > 3:
					return _fail(trimmed, "Estrellas válidas: 1, 2 o 3")
			msg = "Forzando victoria con %d★..." % stars
			_ok(trimmed, msg)
			command_force_win.emit(stars)
			return {"ok": true, "message": msg}

		"lose":
			msg = "Forzando derrota del nivel actual..."
			_ok(trimmed, msg)
			command_force_lose.emit()
			return {"ok": true, "message": msg}

		"score":
			if parts.size() < 2 or not parts[1].is_valid_int():
				return _fail(trimmed, "Uso: score <cantidad>")
			var pts: int = parts[1].to_int()
			msg = "Sumando %d puntos..." % pts
			_ok(trimmed, msg)
			command_add_score.emit(pts)
			return {"ok": true, "message": msg}

		"moves":
			if parts.size() < 2 or not parts[1].is_valid_int():
				return _fail(trimmed, "Uso: moves <cantidad>")
			var mv: int = parts[1].to_int()
			msg = "Ajustando movimientos (%+d)..." % mv
			_ok(trimmed, msg)
			command_add_moves.emit(mv)
			return {"ok": true, "message": msg}

		"coins":
			if parts.size() < 2 or not parts[1].is_valid_int():
				return _fail(trimmed, "Uso: coins <cantidad>")
			var c_amt: int = parts[1].to_int()
			msg = "Sumando %+d Monedas Caramelo..." % c_amt
			_ok(trimmed, msg)
			command_add_coins.emit(c_amt)
			return {"ok": true, "message": msg}

		"reshuffle":
			msg = "Mezclando tablero..."
			_ok(trimmed, msg)
			command_reshuffle.emit()
			return {"ok": true, "message": msg}

		"unlock":
			if parts.size() < 2:
				return _fail(trimmed, "Uso: unlock all | unlock <1..30>")
			var arg: String = parts[1].to_lower()
			var up_to: int = 30
			if arg != "all":
				if not arg.is_valid_int():
					return _fail(trimmed, "Uso: unlock all | unlock <1..30>")
				up_to = arg.to_int()
				if up_to < 1 or up_to > 30:
					return _fail(trimmed, "Rango válido: 1..30")
			msg = "Desbloqueando hasta nivel %d..." % up_to
			_ok(trimmed, msg)
			command_unlock_levels.emit(up_to)
			return {"ok": true, "message": msg}

		"reset":
			if parts.size() < 2 or parts[1].to_lower() != "progress":
				return _fail(trimmed, "Uso: reset progress")
			msg = "Reiniciando progreso y economía..."
			_ok(trimmed, msg)
			command_reset_progress.emit()
			return {"ok": true, "message": msg}

		"fps":
			if parts.size() < 2 or not parts[1].is_valid_int():
				return _fail(trimmed, "Uso: fps <0|60|120>")
			var fps_val: int = parts[1].to_int()
			if fps_val != 0 and fps_val != 60 and fps_val != 120:
				return _fail(trimmed, "Valores válidos para fps: 0 (Auto), 60 o 120")
			msg = "Aplicando límite FPS: %d" % fps_val
			_ok(trimmed, msg)
			command_set_fps.emit(fps_val)
			return {"ok": true, "message": msg}

		"clear":
			if _log_view != null:
				_log_view.clear()
			return {"ok": true, "message": "Log limpiado."}

		_:
			return _fail(trimmed, "Comando desconocido: '%s'. Escribe 'help'." % verb)


func _ok(raw: String, msg: String) -> void:
	_append_log("[color=#ffd059]> %s[/color]\n[color=#7ef59b]%s[/color]" % [raw, msg])


func _fail(raw: String, msg: String) -> Dictionary:
	_append_log("[color=#ffd059]> %s[/color]\n[color=#ff7b8a]%s[/color]" % [raw, msg])
	return {"ok": false, "message": msg}


func _append_log(bbcode: String) -> void:
	if _log_view != null:
		_log_view.append_text(bbcode + "\n")


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	ThemeStyler.make_full_rect(backdrop)
	backdrop.color = Color(0.02, 0.02, 0.06, 0.78)
	ThemeStyler.bind_backdrop_close(backdrop, func() -> void:
		AudioManager.play_sfx("click")
		close_console()
	)
	add_child(backdrop)

	var center := CenterContainer.new()
	ThemeStyler.make_full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(900, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var title := Label.new()
	title.text = "CONSOLA ADMIN / DEV"
	title.add_theme_font_size_override("font_size", 30)
	title_box.add_child(title)

	_status_label = Label.new()
	_status_label.text = "Estado actual"
	_status_label.add_theme_color_override("font_color", Color(0.75, 0.90, 1.0))
	_status_label.add_theme_font_size_override("font_size", 19)
	title_box.add_child(_status_label)

	_close_btn = Button.new()
	_close_btn.text = "X"
	_close_btn.custom_minimum_size = Vector2(58, 50)
	_close_btn.add_theme_font_size_override("font_size", 22)
	_close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		close_console()
	)
	header.add_child(_close_btn)

	# Quick 1-tap Action Grid (3 columns x 4 rows)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	_add_quick_btn(grid, "Mundo 1: Frutas", Color(0.18, 0.52, 0.34), func() -> void: _run_btn_cmd("world 1"))
	_add_quick_btn(grid, "Mundo 2: ChocoFizz", Color(0.56, 0.32, 0.16), func() -> void: _run_btn_cmd("world 2"))
	_add_quick_btn(grid, "Mundo 3: Nube Dulce", Color(0.48, 0.24, 0.58), func() -> void: _run_btn_cmd("world 3"))

	_add_quick_btn(grid, "<< Nivel Ant.", Color(0.22, 0.40, 0.68), func() -> void: _run_btn_cmd("prev"))
	_add_quick_btn(grid, "Siguiente >>", Color(0.22, 0.40, 0.68), func() -> void: _run_btn_cmd("next"))
	_add_quick_btn(grid, "Ganar (3★)", Color(0.18, 0.62, 0.38), func() -> void: _run_btn_cmd("win 3"))

	_add_quick_btn(grid, "+1000 Pts", Color(0.64, 0.44, 0.14), func() -> void: _run_btn_cmd("score 1000"))
	_add_quick_btn(grid, "+10 Movs", Color(0.64, 0.44, 0.14), func() -> void: _run_btn_cmd("moves 10"))
	_add_quick_btn(grid, "+500 Monedas", Color(0.76, 0.52, 0.12), func() -> void: _run_btn_cmd("coins 500"))

	_add_quick_btn(grid, "Desbloquear 30", Color(0.20, 0.50, 0.56), func() -> void: _run_btn_cmd("unlock all"))
	_add_quick_btn(grid, "Reshuffle", Color(0.40, 0.32, 0.62), func() -> void: _run_btn_cmd("reshuffle"))
	_add_quick_btn(grid, "Reset Prog.", Color(0.62, 0.20, 0.26), func() -> void: _run_btn_cmd("reset progress"))

	# Output Log
	var log_panel := PanelContainer.new()
	log_panel.add_theme_stylebox_override(
		"panel",
		ThemeStyler.make_candy_panel_box(Color(0.05, 0.04, 0.09, 0.92), Color(0.38, 0.34, 0.54), 14, 2)
	)
	vbox.add_child(log_panel)

	var log_margin := MarginContainer.new()
	log_margin.add_theme_constant_override("margin_left", 14)
	log_margin.add_theme_constant_override("margin_right", 14)
	log_margin.add_theme_constant_override("margin_top", 10)
	log_margin.add_theme_constant_override("margin_bottom", 10)
	log_panel.add_child(log_margin)

	_log_view = RichTextLabel.new()
	_log_view.bbcode_enabled = true
	_log_view.scroll_following = true
	_log_view.custom_minimum_size = Vector2(0, 240)
	_log_view.add_theme_font_size_override("normal_font_size", 19)
	_log_view.add_theme_font_size_override("bold_font_size", 19)
	log_margin.add_child(_log_view)

	# Command Input Row
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 12)
	vbox.add_child(input_row)

	_cmd_input = LineEdit.new()
	_cmd_input.placeholder_text = "Comando (ej: goto 15, coins 300, world 2, win 3)"
	_cmd_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd_input.custom_minimum_size = Vector2(0, 56)
	_cmd_input.add_theme_font_size_override("font_size", 21)
	_cmd_input.text_submitted.connect(func(_text: String) -> void: _submit_input())
	_cmd_input.gui_input.connect(_on_input_gui_event)
	input_row.add_child(_cmd_input)

	_send_btn = Button.new()
	_send_btn.text = "Ejecutar"
	_send_btn.custom_minimum_size = Vector2(148, 56)
	_send_btn.add_theme_font_size_override("font_size", 21)
	_send_btn.pressed.connect(_submit_input)
	input_row.add_child(_send_btn)


func _add_quick_btn(parent: GridContainer, label_text: String, bg: Color, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = label_text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 54)
	btn.add_theme_font_size_override("font_size", 19)
	ThemeStyler.apply_button_theme(btn, bg, bg.lightened(0.16), 12)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	_quick_buttons.append(btn)


func _run_btn_cmd(cmd: String) -> void:
	AudioManager.play_sfx("click")
	execute_command(cmd)
	refresh_status()


func _submit_input() -> void:
	if _cmd_input == null:
		return
	var raw: String = _cmd_input.text.strip_edges()
	if raw.is_empty():
		return
	_history.append(raw)
	_history_idx = _history.size()
	_cmd_input.clear()
	AudioManager.play_sfx("click")
	execute_command(raw)
	refresh_status()


func _on_input_gui_event(event: InputEvent) -> void:
	if _history.is_empty():
		return
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo:
			if kev.keycode == KEY_UP:
				_history_idx = maxi(_history_idx - 1, 0)
				_cmd_input.text = _history[_history_idx]
				_cmd_input.caret_column = _cmd_input.text.length()
				accept_event()
			elif kev.keycode == KEY_DOWN:
				_history_idx = mini(_history_idx + 1, _history.size())
				_cmd_input.text = "" if _history_idx >= _history.size() else _history[_history_idx]
				_cmd_input.caret_column = _cmd_input.text.length()
				accept_event()
