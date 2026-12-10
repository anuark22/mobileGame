class_name ThemeStyler
extends RefCounted
## Global Candy 3D UI identity helpers: thick beveled 3D relief panels & buttons,
## subtle luminous rim shaders, bouncy press animations, lollipop sliders,
## candy toggles, animated candy-cane progress bars, and thematic world crowns.


static func parse_hex(palette: Dictionary, key: String, fallback: Color) -> Color:
	return Color.from_string(str(palette.get(key, "")), fallback)


## Appends Godot's built-in fallback font to the project's FontVariation so symbols render cleanly everywhere.
static func ensure_font_fallbacks() -> void:
	var proj_theme: Theme = ThemeDB.get_project_theme()
	if proj_theme == null:
		return
	var df: Font = proj_theme.default_font
	if df is FontVariation:
		var fv: FontVariation = df as FontVariation
		var built_in: Font = ThemeDB.fallback_font
		if built_in != null:
			var fbs: Array[Font] = fv.fallbacks.duplicate()
			if not fbs.has(built_in):
				fbs.append(built_in)
				fv.fallbacks = fbs


## Forces a Control to fill its parent cleanly with zero residual offsets.
static func make_full_rect(ctrl: Control) -> void:
	ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Wires a backdrop Control so clicking/tapping outside the modal panel closes it.
static func bind_backdrop_close(backdrop: Control, on_close: Callable) -> void:
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				on_close.call()
		elif event is InputEventScreenTouch:
			var st: InputEventScreenTouch = event as InputEventScreenTouch
			if st.pressed:
				on_close.call()
	)


static func get_theme_crown_texture(theme_id: String) -> Texture2D:
	var path: String = "res://assets/ui/header_fruits.svg"
	if theme_id == "choco_soda":
		path = "res://assets/ui/header_choco.svg"
	elif theme_id == "cotton_clouds":
		path = "res://assets/ui/header_clouds.svg"
	return ResourceLoader.load(path) as Texture2D


static func get_fantasy_bar_texture(theme_id: String) -> Texture2D:
	var path: String = "res://assets/ui/hud_bar_fruits.png"
	if theme_id == "choco_soda":
		path = "res://assets/ui/hud_bar_choco.png"
	elif theme_id == "cotton_clouds":
		path = "res://assets/ui/hud_bar_clouds.png"
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	return null


static func get_fantasy_modal_texture(theme_id: String) -> Texture2D:
	var path: String = "res://assets/ui/hud_modal_fruits.png"
	if theme_id == "choco_soda":
		path = "res://assets/ui/hud_modal_choco.png"
	elif theme_id == "cotton_clouds":
		path = "res://assets/ui/hud_modal_clouds.png"
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	return null


static func make_fantasy_bar_box(
	theme_id: String,
	fallback_bg: Color,
	fallback_border: Color,
	is_dock: bool = false
) -> StyleBox:
	var tex: Texture2D = get_fantasy_bar_texture(theme_id)
	if tex == null:
		return make_candy_panel_box(fallback_bg, fallback_border, 26, 6)

	var sb := StyleBoxTexture.new()
	sb.texture = tex

	if theme_id == "cotton_clouds":
		sb.texture_margin_left = 98.0
		sb.texture_margin_right = 98.0
		sb.texture_margin_top = 86.0
		sb.texture_margin_bottom = 64.0
		sb.expand_margin_left = 46.0
		sb.expand_margin_right = 46.0
		sb.expand_margin_top = 50.0 if not is_dock else 38.0
		sb.expand_margin_bottom = 38.0
		sb.content_margin_left = 52.0
		sb.content_margin_right = 52.0
		sb.content_margin_top = 36.0 if not is_dock else 48.0
		sb.content_margin_bottom = 28.0
	elif theme_id == "choco_soda":
		sb.texture_margin_left = 46.0
		sb.texture_margin_right = 46.0
		sb.texture_margin_top = 116.0
		sb.texture_margin_bottom = 44.0
		sb.expand_margin_left = 14.0
		sb.expand_margin_right = 14.0
		sb.expand_margin_top = 72.0 if not is_dock else 52.0
		sb.expand_margin_bottom = 10.0
		sb.content_margin_left = 30.0
		sb.content_margin_right = 30.0
		sb.content_margin_top = 44.0 if not is_dock else 60.0
		sb.content_margin_bottom = 32.0
	else:
		sb.texture_margin_left = 86.0
		sb.texture_margin_right = 92.0
		sb.texture_margin_top = 86.0
		sb.texture_margin_bottom = 48.0
		sb.expand_margin_left = 38.0
		sb.expand_margin_right = 38.0
		sb.expand_margin_top = 52.0 if not is_dock else 38.0
		sb.expand_margin_bottom = 14.0
		sb.content_margin_left = 48.0
		sb.content_margin_right = 48.0
		sb.content_margin_top = 32.0 if not is_dock else 42.0
		sb.content_margin_bottom = 30.0

	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


static func make_fantasy_modal_box(
	theme_id: String,
	fallback_bg: Color,
	fallback_border: Color
) -> StyleBox:
	var tex: Texture2D = get_fantasy_modal_texture(theme_id)
	if tex == null:
		return make_candy_panel_box(fallback_bg, fallback_border, 30, 6)

	var sb := StyleBoxTexture.new()
	sb.texture = tex

	if theme_id == "cotton_clouds":
		sb.texture_margin_left = 134.0
		sb.texture_margin_right = 134.0
		sb.texture_margin_top = 128.0
		sb.texture_margin_bottom = 88.0
		sb.expand_margin_left = 72.0
		sb.expand_margin_right = 72.0
		sb.expand_margin_top = 52.0
		sb.expand_margin_bottom = 28.0
		sb.content_margin_left = 62.0
		sb.content_margin_right = 62.0
		sb.content_margin_top = 74.0
		sb.content_margin_bottom = 58.0
	elif theme_id == "choco_soda":
		sb.texture_margin_left = 68.0
		sb.texture_margin_right = 68.0
		sb.texture_margin_top = 180.0
		sb.texture_margin_bottom = 64.0
		sb.expand_margin_left = 16.0
		sb.expand_margin_right = 16.0
		sb.expand_margin_top = 100.0
		sb.expand_margin_bottom = 12.0
		sb.content_margin_left = 50.0
		sb.content_margin_right = 50.0
		sb.content_margin_top = 80.0
		sb.content_margin_bottom = 52.0
	else:
		sb.texture_margin_left = 122.0
		sb.texture_margin_right = 122.0
		sb.texture_margin_top = 136.0
		sb.texture_margin_bottom = 94.0
		sb.expand_margin_left = 56.0
		sb.expand_margin_right = 56.0
		sb.expand_margin_top = 62.0
		sb.expand_margin_bottom = 12.0
		sb.content_margin_left = 60.0
		sb.content_margin_right = 60.0
		sb.content_margin_top = 72.0
		sb.content_margin_bottom = 78.0

	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


static func make_panel_box(
	bg: Color,
	border: Color,
	radius: int = 28,
	border_w: int = 5
) -> StyleBoxFlat:
	return make_candy_panel_box(bg, border, radius, border_w)


static func make_candy_panel_box(
	bg: Color,
	border: Color,
	radius: int = 28,
	border_w: int = 5
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w + 4
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.02, 0.01, 0.05, 0.56)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 7)
	return sb


static func make_candy_button_box(
	bg: Color,
	border: Color,
	radius: int = 18,
	border_w: int = 4,
	bottom_extra: int = 4
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w + bottom_extra
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(border.r, border.g, border.b, 0.24)
	sb.shadow_size = 7
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func attach_gloss_overlay(
	ctrl: Control,
	glow_color: Color,
	gloss: float = 0.20,
	glow: float = 0.16
) -> void:
	if ctrl == null or ctrl is PanelContainer:
		return
	var overlay: ColorRect = ctrl.get_node_or_null("_CandyGlossOverlay") as ColorRect
	if overlay == null:
		overlay = ColorRect.new()
		overlay.name = "_CandyGlossOverlay"
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		make_full_rect(overlay)
		var sh: Shader = ResourceLoader.load("res://assets/shaders/ui_candy_bevel.gdshader") as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			overlay.material = sm
		else:
			overlay.color = Color(1.0, 1.0, 1.0, 0.0)
		ctrl.add_child(overlay)

	var mat: ShaderMaterial = overlay.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("glow_color", glow_color)
		mat.set_shader_parameter("gloss_strength", gloss)
		mat.set_shader_parameter("glow_strength", glow)


static func attach_bouncy_feel(btn: Button) -> void:
	if btn == null:
		return
	btn.pivot_offset = btn.size * 0.5
	if btn.has_meta("_candy_bouncy"):
		return
	btn.set_meta("_candy_bouncy", true)

	btn.resized.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
	)

	var set_hover_glow := func(boost: float) -> void:
		var ov: ColorRect = btn.get_node_or_null("_CandyGlossOverlay") as ColorRect
		if ov != null and ov.material is ShaderMaterial:
			(ov.material as ShaderMaterial).set_shader_parameter("hover_boost", boost)

	btn.button_down.connect(func() -> void:
		if btn.disabled:
			return
		var prev: Variant = btn.get_meta("_bounce_tw", null)
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
		btn.pivot_offset = btn.size * 0.5
		set_hover_glow.call(0.85)
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.92, 0.90), 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		btn.set_meta("_bounce_tw", tw)
	)

	btn.pressed.connect(func() -> void:
		var prev: Variant = btn.get_meta("_bounce_tw", null)
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
		btn.pivot_offset = btn.size * 0.5
		set_hover_glow.call(0.90)
		var tw: Tween = btn.create_tween()
		tw.set_parallel(true)
		tw.tween_property(btn, "scale", Vector2(1.07, 1.05), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "rotation_degrees", 1.8, 0.08)
		tw.chain().set_parallel(true)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "rotation_degrees", 0.0, 0.14)
		tw.finished.connect(func() -> void:
			set_hover_glow.call(0.0)
		)
		btn.set_meta("_bounce_tw", tw)
	)

	btn.mouse_entered.connect(func() -> void:
		if btn.disabled:
			return
		set_hover_glow.call(0.55)
		var prev: Variant = btn.get_meta("_bounce_tw", null)
		if prev is Tween and (prev as Tween).is_valid():
			return
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(1.035, 1.035), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		btn.set_meta("_bounce_tw", tw)
	)

	btn.mouse_exited.connect(func() -> void:
		set_hover_glow.call(0.0)
		var prev: Variant = btn.get_meta("_bounce_tw", null)
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.set_parallel(true)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "rotation_degrees", 0.0, 0.10)
		btn.set_meta("_bounce_tw", tw)
	)


static func apply_button_theme(
	btn: Button,
	bg: Color,
	hover: Color,
	radius: int = 18,
	border_override: Color = Color(-1, -1, -1)
) -> void:
	if btn == null:
		return
	var border_col: Color = border_override if border_override.r >= 0.0 else bg.lightened(0.36)
	btn.add_theme_stylebox_override("normal", make_candy_button_box(bg, border_col, radius, 4, 7))
	btn.add_theme_stylebox_override("hover", make_candy_button_box(hover, border_col.lightened(0.14), radius, 4, 7))
	btn.add_theme_stylebox_override("pressed", make_candy_button_box(bg.darkened(0.16), border_col, radius, 4, 1))
	btn.add_theme_stylebox_override(
		"disabled",
		make_candy_button_box(Color(bg.r, bg.g, bg.b, 0.36), Color(border_col.r, border_col.g, border_col.b, 0.36), radius, 3, 2)
	)
	btn.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.05, 0.95))
	btn.add_theme_constant_override("outline_size", 5)
	attach_gloss_overlay(btn, border_col.lightened(0.28), 0.24, 0.18)
	attach_bouncy_feel(btn)


static func style_candy_slider(
	slider: HSlider,
	fill_a: Color,
	fill_b: Color,
	border: Color
) -> void:
	if slider == null:
		return
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.11, 0.07, 0.09, 0.92)
	track.border_color = border.darkened(0.22)
	track.set_border_width_all(2)
	track.set_corner_radius_all(10)
	track.content_margin_top = 8
	track.content_margin_bottom = 8

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_a
	fill.border_color = fill_b
	fill.set_border_width_all(2)
	fill.set_corner_radius_all(10)
	fill.content_margin_top = 8
	fill.content_margin_bottom = 8

	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)

	var knob: Texture2D = ResourceLoader.load("res://assets/ui/slider_lollipop.svg") as Texture2D
	if knob != null:
		slider.add_theme_icon_override("grabber", knob)
		slider.add_theme_icon_override("grabber_highlight", knob)


static func style_candy_toggle(cb: CheckButton) -> void:
	if cb == null:
		return
	var on_tex: Texture2D = ResourceLoader.load("res://assets/ui/toggle_on.svg") as Texture2D
	var off_tex: Texture2D = ResourceLoader.load("res://assets/ui/toggle_off.svg") as Texture2D
	if on_tex != null:
		cb.add_theme_icon_override("checked", on_tex)
		cb.add_theme_icon_override("checked_disabled", on_tex)
	if off_tex != null:
		cb.add_theme_icon_override("unchecked", off_tex)
		cb.add_theme_icon_override("unchecked_disabled", off_tex)


static func style_candy_progress(
	bar: ProgressBar,
	fill_a: Color,
	fill_b: Color,
	border: Color
) -> void:
	if bar == null:
		return
	var prog_bg := StyleBoxFlat.new()
	prog_bg.bg_color = Color(0.10, 0.06, 0.08, 0.88)
	prog_bg.border_color = border
	prog_bg.set_border_width_all(3)
	prog_bg.set_corner_radius_all(11)

	var prog_fill := StyleBoxFlat.new()
	prog_fill.bg_color = fill_a
	prog_fill.border_color = fill_b
	prog_fill.set_border_width_all(2)
	prog_fill.set_corner_radius_all(9)

	bar.add_theme_stylebox_override("background", prog_bg)
	bar.add_theme_stylebox_override("fill", prog_fill)

	# Attach clipped animated diagonal candy-cane shader strip inside the progress bar
	var clip: Control = bar.get_node_or_null("_CandyStripeClip") as Control
	var stripe_rect: ColorRect
	if clip == null:
		clip = Control.new()
		clip.name = "_CandyStripeClip"
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.clip_contents = true
		clip.anchor_left = 0.0
		clip.anchor_top = 0.0
		clip.anchor_right = 1.0
		clip.anchor_bottom = 1.0
		clip.offset_left = 3.0
		clip.offset_top = 3.0
		clip.offset_right = -3.0
		clip.offset_bottom = -3.0
		bar.add_child(clip)

		stripe_rect = ColorRect.new()
		stripe_rect.name = "_CandyStripeFill"
		stripe_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe_rect.anchor_left = 0.0
		stripe_rect.anchor_top = 0.0
		stripe_rect.anchor_right = clampf(bar.ratio, 0.0, 1.0)
		stripe_rect.anchor_bottom = 1.0
		var sh: Shader = ResourceLoader.load("res://assets/shaders/ui_candy_stripe.gdshader") as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			stripe_rect.material = sm
		clip.add_child(stripe_rect)
	else:
		stripe_rect = clip.get_node_or_null("_CandyStripeFill") as ColorRect

	if stripe_rect != null:
		stripe_rect.anchor_right = clampf(bar.ratio, 0.0, 1.0)
		var mat: ShaderMaterial = stripe_rect.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("color_a", fill_a)
			mat.set_shader_parameter("color_b", fill_b)


static func sync_candy_progress(bar: ProgressBar) -> void:
	if bar == null:
		return
	var stripe_rect: ColorRect = bar.get_node_or_null("_CandyStripeClip/_CandyStripeFill") as ColorRect
	if stripe_rect != null:
		stripe_rect.anchor_right = clampf(bar.ratio, 0.0, 1.0)
