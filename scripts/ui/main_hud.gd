extends CanvasLayer
## Global Candy-themed mobile HUD coordinating Map thumbnail, difficulty & score bar,
## Candy Coins pill, compact Gear Settings button, Bottom Boosters Dock, Shop, and modals.

signal restart_requested
signal next_level_requested
signal level_selected(level_id: int)
signal booster_requested(booster_id: String)
signal quit_requested
signal ui_blocking_changed(is_blocking: bool)
signal tutorial_replay_requested

const SettingsModalScript = preload("res://scripts/ui/settings_modal.gd")
const WorldMapPanelScript = preload("res://scripts/ui/world_map_panel.gd")
const AdminConsoleScript = preload("res://scripts/ui/admin_console.gd")
const ShopModalScript = preload("res://scripts/ui/shop_modal.gd")
const TutorialOverlayScript = preload("res://scripts/ui/tutorial_overlay.gd")

@onready var root_margin: MarginContainer = $MarginContainer
@onready var top_bar: PanelContainer = $MarginContainer/VBoxContainer/TopBarCenter/TopBar
@onready var map_thumb_btn: Button = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/MapThumbButton
@onready var map_thumb_tex: TextureRect = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/MapThumbButton/ThumbMargin/ThumbTex
@onready var level_label: Label = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/HeaderRow/LevelLabel
@onready var difficulty_pill: Label = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/HeaderRow/DifficultyPill
@onready var score_progress: ProgressBar = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/ScoreProgress
@onready var score_label: Label = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/ScoreLabel
@onready var blocker_pill: PanelContainer = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/BlockerPill
@onready var blocker_label: Label = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/BlockerPill/Margin/BlockerLabel
@onready var moves_pill: PanelContainer = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/MovesPill
@onready var moves_label: Label = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/MovesPill/Margin/MovesLabel
@onready var coins_pill: PanelContainer = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/CoinsPill
@onready var coins_label: Label = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/CoinsPill/Margin/HBox/CoinsLabel
@onready var add_coins_btn: Button = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/InfoBox/StatsRow/CoinsPill/Margin/HBox/AddCoinsBtn
@onready var settings_button: Button = $MarginContainer/VBoxContainer/TopBarCenter/TopBar/Margin/HBox/SettingsButton

@onready var sub_bar: HBoxContainer = $MarginContainer/VBoxContainer/SubBar
@onready var booster_hint_label: Label = $MarginContainer/VBoxContainer/SubBar/BoosterHintLabel
@onready var fps_label: Label = $MarginContainer/VBoxContainer/SubBar/FpsLabel
@onready var combo_label: Label = $MarginContainer/VBoxContainer/ComboLabel

@onready var bottom_dock: PanelContainer = $MarginContainer/VBoxContainer/BottomDockCenter/BottomDock
@onready var dock_hbox: HBoxContainer = $MarginContainer/VBoxContainer/BottomDockCenter/BottomDock/Margin/DockHBox

@onready var end_overlay: ColorRect = $EndOverlay
@onready var end_panel: PanelContainer = $EndOverlay/CenterContainer/Panel
@onready var end_title_label: Label = $EndOverlay/CenterContainer/Panel/Margin/VBox/EndTitleLabel
@onready var end_stars_label: Label = $EndOverlay/CenterContainer/Panel/Margin/VBox/EndStarsLabel
@onready var end_score_label: Label = $EndOverlay/CenterContainer/Panel/Margin/VBox/EndScoreLabel
@onready var end_coins_label: Label = $EndOverlay/CenterContainer/Panel/Margin/VBox/EndCoinsLabel
@onready var next_level_button: Button = $EndOverlay/CenterContainer/Panel/Margin/VBox/NextLevelButton
@onready var restart_button: Button = $EndOverlay/CenterContainer/Panel/Margin/VBox/RestartButton
@onready var end_map_button: Button = $EndOverlay/CenterContainer/Panel/Margin/VBox/EndMapButton

var _settings_modal: Control
var _world_map: Control
var _shop_modal: ShopModal
var _admin_console: AdminConsole
var _tutorial_overlay: TutorialOverlay
var _dev_button: Button
var _exit_overlay: ColorRect
var _exit_panel: PanelContainer
var _exit_confirm_btn: Button
var _exit_cancel_btn: Button
var _end_mascot: TextureRect
var _end_playtest_msg: Label

var _booster_buttons: Dictionary = {}
var _booster_badges: Dictionary = {}
var _booster_pills: Dictionary = {}
var _booster_icons: Dictionary = {}
var _shop_dock_btn: Button
var _shop_dock_icon: TextureRect
var _shop_dock_lbl: Label
var _dock_scroll: ScrollContainer
var _dock_left_btn: Button
var _dock_right_btn: Button
var _dock_drag_active: bool = false
var _dock_drag_start_x: float = 0.0
var _dock_drag_start_scroll: int = 0
var _dock_drag_moved: float = 0.0
var _dock_suppress_click: bool = false
var _dock_only_when_owned: Dictionary = {}
var _special_tip_overlay: ColorRect
var _special_tip_ring: Panel
var _special_tip_panel: PanelContainer
var _special_tip_icon: TextureRect
var _special_tip_title: Label
var _special_tip_body: Label
var _special_tip_combo: Label
var _special_tip_btn: Button
var _special_tip_category: String = ""
var _tutorial_active: bool = false

var _catalog: WorldCatalog
var _current_palette: Dictionary = {}
var _active_booster_mode: String = ""
var _fps_timer: float = 0.0


func _ready() -> void:
	ThemeStyler.ensure_font_fallbacks()
	GameState.level_started.connect(_on_level_started)
	GameState.score_changed.connect(_on_score_changed)
	GameState.moves_changed.connect(_on_moves_changed)
	GameState.blockers_changed.connect(_on_blockers_changed)
	GameState.combo_changed.connect(_on_combo_changed)
	GameState.level_won.connect(_on_level_won)
	GameState.level_lost.connect(_on_level_lost)
	SettingsManager.settings_changed.connect(_on_settings_changed)
	EconomyManager.coins_changed.connect(_on_coins_changed)
	EconomyManager.boosters_changed.connect(_refresh_booster_dock)

	map_thumb_btn.pressed.connect(_on_map_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	add_coins_btn.pressed.connect(_on_shop_pressed)
	next_level_button.pressed.connect(_on_next_level_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	end_map_button.pressed.connect(_on_map_pressed)

	end_overlay.visible = false
	end_overlay.visibility_changed.connect(_emit_ui_blocking)
	combo_label.visible = false
	booster_hint_label.visible = false

	_setup_playtest_finale_nodes()
	_build_bottom_dock()
	_build_overlays()
	_on_settings_changed()
	_on_coins_changed(EconomyManager.get_coins())
	_refresh_booster_dock()
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func _setup_playtest_finale_nodes() -> void:
	var end_vbox: VBoxContainer = end_title_label.get_parent() as VBoxContainer
	if end_vbox == null:
		return
	_end_mascot = TextureRect.new()
	_end_mascot.texture = ResourceLoader.load("res://assets/ui/mascot_candy.svg") as Texture2D
	_end_mascot.custom_minimum_size = Vector2(108, 108)
	_end_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_end_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_end_mascot.visible = false
	end_vbox.add_child(_end_mascot)
	end_vbox.move_child(_end_mascot, 0)

	_end_playtest_msg = Label.new()
	_end_playtest_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_playtest_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_playtest_msg.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	_end_playtest_msg.add_theme_font_size_override("font_size", 22)
	_end_playtest_msg.visible = false
	end_vbox.add_child(_end_playtest_msg)
	end_vbox.move_child(_end_playtest_msg, end_score_label.get_index() + 1)


func _process(delta: float) -> void:
	if not SettingsManager.show_fps or fps_label == null:
		return
	_fps_timer += delta
	if _fps_timer >= 0.25:
		_fps_timer = 0.0
		fps_label.text = "%d FPS" % int(round(Engine.get_frames_per_second()))


func set_catalog(catalog: WorldCatalog) -> void:
	_catalog = catalog
	if _world_map != null:
		_world_map.call("setup", catalog)


func update_map_thumbnail(bg_path: String, _world_idx: int) -> void:
	if map_thumb_tex != null and bg_path != "" and ResourceLoader.exists(bg_path):
		map_thumb_tex.texture = load(bg_path) as Texture2D


func set_active_booster_mode(booster_id: String) -> void:
	_active_booster_mode = booster_id
	if booster_id == "":
		booster_hint_label.visible = false
	else:
		var info: Dictionary = EconomyManager.get_booster_info(booster_id)
		var bname: String = str(info.get("name", booster_id))
		if bool(info.get("dock_only_when_owned", false)):
			booster_hint_label.text = "Toca un caramelo para transformarlo en %s (toca de nuevo para cancelar)" % bname
		else:
			booster_hint_label.text = "Toca un caramelo para usar %s (toca el botón otra vez para cancelar)" % bname
		booster_hint_label.visible = true
	_refresh_booster_dock()


func apply_world_theme(world_data: Dictionary) -> void:
	var hud_palette: Dictionary = world_data.get("hud", {}) as Dictionary
	var theme_id: String = str(world_data.get("theme_id", GameState.current_theme_id))
	_current_palette = hud_palette

	var bar_bg: Color = ThemeStyler.parse_hex(hud_palette, "bar_bg", Color(0.23, 0.14, 0.09, 0.92))
	var border: Color = ThemeStyler.parse_hex(hud_palette, "bar_border", Color(0.85, 0.64, 0.36))
	var panel_bg: Color = ThemeStyler.parse_hex(hud_palette, "panel_bg", Color(0.26, 0.15, 0.11, 0.96))
	var accent: Color = ThemeStyler.parse_hex(hud_palette, "accent", Color(0.95, 0.76, 0.30))
	var btn_bg: Color = ThemeStyler.parse_hex(hud_palette, "btn_bg", Color(0.78, 0.26, 0.36))
	var btn_hover: Color = ThemeStyler.parse_hex(hud_palette, "btn_hover", Color(0.88, 0.36, 0.46))

	top_bar.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_bar_box(theme_id, bar_bg, border, false))
	bottom_dock.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_bar_box(theme_id, bar_bg, border, true))
	end_panel.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_modal_box(theme_id, panel_bg, border))

	blocker_pill.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(Color(0.14, 0.09, 0.07, 0.90), border, 14, 3))
	moves_pill.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(Color(0.14, 0.09, 0.07, 0.90), border, 14, 3))
	coins_pill.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(Color(0.14, 0.09, 0.07, 0.90), Color(0.92, 0.72, 0.28), 14, 3))

	_refresh_blocker_pill(GameState.blockers_remaining)
	moves_label.add_theme_color_override("font_color", accent)
	combo_label.add_theme_color_override("font_color", accent)

	ThemeStyler.style_candy_progress(score_progress, accent.darkened(0.08), accent.lightened(0.30), border)
	ThemeStyler.sync_candy_progress(score_progress)

	ThemeStyler.apply_button_theme(map_thumb_btn, Color(0.24, 0.16, 0.12), Color(0.34, 0.24, 0.18), 16, border)
	ThemeStyler.apply_button_theme(settings_button, Color(0.32, 0.20, 0.15), Color(0.42, 0.28, 0.22), 18, border)
	ThemeStyler.apply_button_theme(add_coins_btn, Color(0.82, 0.54, 0.14), Color(0.94, 0.66, 0.22), 10)
	ThemeStyler.apply_button_theme(next_level_button, Color(0.18, 0.62, 0.38), Color(0.26, 0.74, 0.48), 18, Color(0.75, 0.96, 0.80))
	ThemeStyler.apply_button_theme(restart_button, btn_bg, btn_hover, 18, border)
	ThemeStyler.apply_button_theme(end_map_button, Color(0.24, 0.42, 0.72), Color(0.32, 0.52, 0.84), 18)

	if _shop_dock_btn != null:
		ThemeStyler.apply_button_theme(_shop_dock_btn, Color(0.76, 0.48, 0.14), Color(0.88, 0.58, 0.22), 18, Color(0.98, 0.84, 0.48))
	if _dock_left_btn != null:
		ThemeStyler.apply_button_theme(_dock_left_btn, btn_bg, btn_hover, 16, border)
	if _dock_right_btn != null:
		ThemeStyler.apply_button_theme(_dock_right_btn, btn_bg, btn_hover, 16, border)

	if _settings_modal != null:
		_settings_modal.call("apply_theme", hud_palette, theme_id)
	if _world_map != null:
		_world_map.call("apply_theme", hud_palette, theme_id)
	if _shop_modal != null:
		_shop_modal.apply_theme(hud_palette, theme_id)
	if _tutorial_overlay != null:
		_tutorial_overlay.apply_theme(hud_palette, theme_id)
	if _admin_console != null:
		_admin_console.apply_theme(hud_palette)
	if _dev_button != null:
		ThemeStyler.apply_button_theme(_dev_button, Color(0.28, 0.22, 0.44, 0.90), Color(0.38, 0.30, 0.60), 12)
	if _exit_panel != null:
		_exit_panel.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_modal_box(theme_id, panel_bg, border))
		ThemeStyler.apply_button_theme(_exit_confirm_btn, Color(0.70, 0.18, 0.24), Color(0.86, 0.26, 0.32), 16)
		ThemeStyler.apply_button_theme(_exit_cancel_btn, btn_bg, btn_hover, 16)
	if _special_tip_panel != null:
		_special_tip_panel.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_modal_box(theme_id, panel_bg, border))
		ThemeStyler.apply_button_theme(_special_tip_btn, Color(0.18, 0.64, 0.40), Color(0.28, 0.76, 0.50), 16, Color(0.84, 0.98, 0.76))


func get_admin_console() -> AdminConsole:
	return _admin_console


func toggle_admin_console() -> void:
	if _admin_console == null:
		return
	if _admin_console.visible:
		_admin_console.close_console()
	else:
		_admin_console.open_console()


func get_tutorial_overlay() -> TutorialOverlay:
	return _tutorial_overlay


func set_tutorial_active(active: bool) -> void:
	_tutorial_active = active
	_refresh_booster_dock()


func is_any_modal_open() -> bool:
	return (
		end_overlay.visible
		or (_exit_overlay != null and _exit_overlay.visible)
		or (_special_tip_overlay != null and _special_tip_overlay.visible)
		or (_world_map != null and _world_map.visible)
		or (_shop_modal != null and _shop_modal.visible)
		or (_settings_modal != null and _settings_modal.visible)
		or (_admin_console != null and _admin_console.visible)
		or (_tutorial_overlay != null and _tutorial_overlay.visible)
	)


func get_hud_spotlight_rect(target_name: String) -> Rect2:
	match target_name:
		"top_bar":
			return top_bar.get_global_rect() if top_bar != null else Rect2()
		"stats":
			if moves_pill != null and coins_pill != null:
				return moves_pill.get_global_rect().merge(coins_pill.get_global_rect())
			return Rect2()
		"map_settings":
			if map_thumb_btn != null and settings_button != null:
				return map_thumb_btn.get_global_rect().merge(settings_button.get_global_rect())
			return Rect2()
		"hammer":
			var hb: Button = _booster_buttons.get("hammer", null) as Button
			return hb.get_global_rect() if hb != null else Rect2()
		"shop":
			return _shop_dock_btn.get_global_rect() if _shop_dock_btn != null else Rect2()
		_:
			return Rect2()


func _emit_ui_blocking() -> void:
	ui_blocking_changed.emit(is_any_modal_open())


## Returns pixel top/bottom safe space occupied by the 3D fantasy bars so Camera3D frames the board cleanly.
func get_safe_board_margins() -> Dictionary:
	var vp_h: float = maxf(get_viewport().get_visible_rect().size.y, 640.0)
	var top_px: float = 250.0
	var bot_px: float = 210.0
	if top_bar != null and top_bar.size.y > 10.0:
		top_px = top_bar.get_global_rect().end.y + 6.0
	if bottom_dock != null and bottom_dock.size.y > 10.0:
		bot_px = maxf(vp_h - bottom_dock.get_global_rect().position.y + 6.0, 180.0)
	return {"top": top_px, "bottom": bot_px}


func _get_visible_dock_count() -> int:
	var vis: int = 1 if _shop_dock_btn != null else 0
	for bid: String in _booster_buttons.keys():
		var b: Button = _booster_buttons[bid] as Button
		if b != null and b.visible:
			vis += 1
	return maxi(vis, 5)


func _apply_responsive_layout() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if OS.has_feature("mobile") and root_margin != null:
		var scr: Vector2i = DisplayServer.screen_get_size()
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		var top_inset: float = clampf(float(safe.position.y) * (vp.y / maxf(float(scr.y), 1.0)), 0.0, 140.0)
		root_margin.add_theme_constant_override("margin_top", int(maxf(38.0, top_inset + 24.0)))
	var vis_dock: int = _get_visible_dock_count()
	var m: Dictionary = ResponsiveLayout.compute(vp, vis_dock)
	var bar_w: float = float(m["hud_bar_width"])
	if top_bar != null:
		top_bar.custom_minimum_size.x = bar_w

	var btn_sz := Vector2(float(m["dock_btn_w"]), float(m["dock_btn_h"]))
	var icon_sz := Vector2(float(m["dock_icon_sz"]), float(m["dock_icon_sz"]))
	var has_scroll: bool = bool(m.get("dock_has_scroll", false))
	if _dock_left_btn != null:
		_dock_left_btn.visible = has_scroll
		_dock_left_btn.custom_minimum_size = Vector2(54.0, btn_sz.y)
	if _dock_right_btn != null:
		_dock_right_btn.visible = has_scroll
		_dock_right_btn.custom_minimum_size = Vector2(54.0, btn_sz.y)
	if _dock_scroll != null:
		var slots_w: float = btn_sz.x * 5.0 + 40.0
		var scroll_w: float = slots_w if not has_scroll else minf(slots_w, bar_w - 224.0)
		_dock_scroll.custom_minimum_size = Vector2(scroll_w, btn_sz.y + 8.0)

	for bid: String in _booster_buttons.keys():
		var b: Button = _booster_buttons[bid] as Button
		if b != null:
			b.custom_minimum_size = btn_sz
		var ic: TextureRect = _booster_icons.get(bid, null) as TextureRect
		if ic != null:
			ic.custom_minimum_size = icon_sz
	if _shop_dock_btn != null:
		_shop_dock_btn.custom_minimum_size = btn_sz
	if _shop_dock_icon != null:
		_shop_dock_icon.custom_minimum_size = icon_sz
	if _shop_dock_lbl != null:
		_shop_dock_lbl.add_theme_font_size_override("font_size", 28 if not has_scroll else 25)

	var mw: float = float(m["modal_w"])
	if end_panel != null:
		end_panel.custom_minimum_size.x = mw
	if _exit_panel != null:
		_exit_panel.custom_minimum_size.x = minf(mw, 840.0)
	if _special_tip_panel != null:
		_special_tip_panel.custom_minimum_size.x = minf(mw, 860.0)


## Handles Android Back button / PC Escape gracefully through open UI layers.
func handle_back_action() -> void:
	if _tutorial_overlay != null and _tutorial_overlay.visible:
		AudioManager.play_sfx("click")
		_tutorial_overlay.close_tutorial()
		_tutorial_overlay.tutorial_skipped.emit()
		return
	if _special_tip_overlay != null and _special_tip_overlay.visible:
		AudioManager.play_sfx("click")
		_close_special_discovery()
		return
	if _exit_overlay != null and _exit_overlay.visible:
		_exit_overlay.visible = false
		return
	if _admin_console != null and _admin_console.visible:
		_admin_console.close_console()
		return
	if _shop_modal != null and _shop_modal.visible:
		_shop_modal.close_shop()
		return
	if _settings_modal != null and _settings_modal.visible:
		_settings_modal.call("close_modal")
		return
	if _world_map != null and _world_map.visible:
		_world_map.call("close_map")
		return
	_open_exit_confirm()


func _build_bottom_dock() -> void:
	# Wrap DockHBox in a touch-friendly horizontal carousel slider + left/right scroll buttons
	var dock_margin: MarginContainer = dock_hbox.get_parent() as MarginContainer
	if dock_margin != null and _dock_scroll == null:
		var carousel := HBoxContainer.new()
		carousel.name = "DockCarousel"
		carousel.add_theme_constant_override("separation", 6)

		_dock_left_btn = Button.new()
		_dock_left_btn.text = "◀"
		_dock_left_btn.custom_minimum_size = Vector2(54, 134)
		_dock_left_btn.add_theme_font_size_override("font_size", 28)
		_dock_left_btn.visible = false
		_dock_left_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			_scroll_dock_by(-260)
		)
		carousel.add_child(_dock_left_btn)

		_dock_scroll = ScrollContainer.new()
		_dock_scroll.name = "DockScroll"
		_dock_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_dock_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_dock_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_dock_scroll.gui_input.connect(_on_dock_scroll_gui_input)
		carousel.add_child(_dock_scroll)

		dock_margin.remove_child(dock_hbox)
		_dock_scroll.add_child(dock_hbox)
		dock_margin.add_child(carousel)

		_dock_right_btn = Button.new()
		_dock_right_btn.text = "▶"
		_dock_right_btn.custom_minimum_size = Vector2(54, 134)
		_dock_right_btn.add_theme_font_size_override("font_size", 28)
		_dock_right_btn.visible = false
		_dock_right_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			_scroll_dock_by(260)
		)
		carousel.add_child(_dock_right_btn)

	for item: Dictionary in EconomyManager.BOOSTER_CATALOG:
		var bid: String = str(item["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(174, 134)
		btn.clip_text = false
		btn.tooltip_text = "%s: %s" % [str(item["name"]), str(item["desc"])]
		ThemeStyler.apply_button_theme(btn, Color(0.24, 0.17, 0.30), Color(0.34, 0.25, 0.42), 18, Color(0.84, 0.66, 0.44))

		var v := VBoxContainer.new()
		ThemeStyler.make_full_rect(v)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		btn.add_child(v)

		var icon := TextureRect.new()
		icon.texture = load(str(item["icon"])) as Texture2D
		icon.custom_minimum_size = Vector2(66, 66)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(icon)

		var pill_center := CenterContainer.new()
		pill_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(pill_center)

		var badge_pill := PanelContainer.new()
		badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill_center.add_child(badge_pill)

		var bm := MarginContainer.new()
		bm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bm.add_theme_constant_override("margin_left", 12)
		bm.add_theme_constant_override("margin_right", 12)
		bm.add_theme_constant_override("margin_top", 2)
		bm.add_theme_constant_override("margin_bottom", 2)
		badge_pill.add_child(bm)

		var badge := Label.new()
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_theme_font_size_override("font_size", 25)
		badge.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.08, 0.95))
		badge.add_theme_constant_override("outline_size", 5)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bm.add_child(badge)

		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.gui_input.connect(_on_dock_item_gui_input.bind(btn))
		btn.pressed.connect(func() -> void:
			if _dock_suppress_click:
				_dock_suppress_click = false
				return
			AudioManager.play_sfx("click")
			if _tutorial_active or EconomyManager.get_booster_count(bid) > 0:
				booster_requested.emit(bid)
			else:
				_on_shop_pressed()
		)
		dock_hbox.add_child(btn)
		_booster_buttons[bid] = btn
		_booster_badges[bid] = badge
		_booster_pills[bid] = badge_pill
		_booster_icons[bid] = icon
		_dock_only_when_owned[bid] = bool(item.get("dock_only_when_owned", false))

	_shop_dock_btn = Button.new()
	_shop_dock_btn.custom_minimum_size = Vector2(174, 134)
	ThemeStyler.apply_button_theme(_shop_dock_btn, Color(0.76, 0.48, 0.14), Color(0.88, 0.58, 0.22), 18, Color(0.98, 0.84, 0.48))

	var sv := VBoxContainer.new()
	ThemeStyler.make_full_rect(sv)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	sv.add_theme_constant_override("separation", 2)
	_shop_dock_btn.add_child(sv)

	_shop_dock_icon = TextureRect.new()
	_shop_dock_icon.texture = load("res://assets/ui/icon_shop.svg") as Texture2D
	_shop_dock_icon.custom_minimum_size = Vector2(66, 66)
	_shop_dock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shop_dock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shop_dock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(_shop_dock_icon)

	var s_lbl := Label.new()
	s_lbl.text = "Tienda"
	s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s_lbl.add_theme_font_size_override("font_size", 23)
	s_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.09, 0.04, 0.95))
	s_lbl.add_theme_constant_override("outline_size", 4)
	s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(s_lbl)
	_shop_dock_lbl = s_lbl

	_shop_dock_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_shop_dock_btn.gui_input.connect(_on_dock_item_gui_input.bind(_shop_dock_btn))
	_shop_dock_btn.pressed.connect(func() -> void:
		if _dock_suppress_click:
			_dock_suppress_click = false
			return
		_on_shop_pressed()
	)
	dock_hbox.add_child(_shop_dock_btn)


func _scroll_dock_by(delta_px: int) -> void:
	if _dock_scroll == null:
		return
	var hbar: HScrollBar = _dock_scroll.get_h_scroll_bar()
	var max_val: int = int(maxf(0.0, hbar.max_value - hbar.page)) if hbar != null else 600
	var target: int = clampi(_dock_scroll.scroll_horizontal + delta_px, 0, max_val)
	var tw: Tween = _dock_scroll.create_tween()
	tw.tween_property(_dock_scroll, "scroll_horizontal", target, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_dock_item_gui_input(event: InputEvent, item_btn: Control) -> void:
	if _dock_scroll == null:
		return
	var hbar: HScrollBar = _dock_scroll.get_h_scroll_bar()
	var max_val: int = int(maxf(0.0, hbar.max_value - hbar.page)) if hbar != null else 600
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_dock_drag_active = true
			_dock_drag_start_x = st.position.x
			_dock_drag_start_scroll = _dock_scroll.scroll_horizontal
			_dock_drag_moved = 0.0
			_dock_suppress_click = false
		else:
			_dock_drag_active = false
	elif event is InputEventScreenDrag and _dock_drag_active:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		var dx: float = sd.position.x - _dock_drag_start_x
		_dock_drag_moved = maxf(_dock_drag_moved, absf(dx))
		_dock_scroll.scroll_horizontal = clampi(_dock_drag_start_scroll - int(roundf(dx)), 0, max_val)
		if _dock_drag_moved > 26.0:
			_dock_suppress_click = true
			if item_btn != null:
				item_btn.accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.device == -1:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dock_drag_active = true
				_dock_drag_start_x = mb.position.x
				_dock_drag_start_scroll = _dock_scroll.scroll_horizontal
				_dock_drag_moved = 0.0
				_dock_suppress_click = false
			else:
				_dock_drag_active = false
	elif event is InputEventMouseMotion and _dock_drag_active:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.device == -1:
			return
		var dx: float = mm.position.x - _dock_drag_start_x
		_dock_drag_moved = maxf(_dock_drag_moved, absf(dx))
		_dock_scroll.scroll_horizontal = clampi(_dock_drag_start_scroll - int(roundf(dx)), 0, max_val)
		if _dock_drag_moved > 26.0:
			_dock_suppress_click = true
			if item_btn != null:
				item_btn.accept_event()


func _on_dock_scroll_gui_input(event: InputEvent) -> void:
	if _dock_scroll == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_LEFT:
			_scroll_dock_by(-160)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
			_scroll_dock_by(160)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_dock_drag_active = mb.pressed
			_dock_drag_start_x = mb.position.x
			_dock_drag_start_scroll = _dock_scroll.scroll_horizontal
	elif event is InputEventMouseMotion and _dock_drag_active:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_dock_scroll.scroll_horizontal = maxi(0, _dock_drag_start_scroll - int(mm.position.x - _dock_drag_start_x))
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		_dock_drag_active = st.pressed
		_dock_drag_start_x = st.position.x
		_dock_drag_start_scroll = _dock_scroll.scroll_horizontal
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_dock_scroll.scroll_horizontal = maxi(0, _dock_drag_start_scroll - int(sd.position.x - _dock_drag_start_x))


func _refresh_booster_dock() -> void:
	for item: Dictionary in EconomyManager.BOOSTER_CATALOG:
		var bid: String = str(item["id"])
		var cnt: int = EconomyManager.get_booster_count(bid)
		var only_owned: bool = bool(_dock_only_when_owned.get(bid, false))
		var btn: Button = _booster_buttons.get(bid, null) as Button
		if btn != null:
			btn.visible = (not only_owned) or (cnt > 0) or (_active_booster_mode == bid)

	var vis_dock: int = _get_visible_dock_count()
	var count_sz: int = 33
	var buy_sz: int = 23

	for item: Dictionary in EconomyManager.BOOSTER_CATALOG:
		var bid: String = str(item["id"])
		var cnt: int = EconomyManager.get_booster_count(bid)
		var btn: Button = _booster_buttons.get(bid, null) as Button
		var badge: Label = _booster_badges.get(bid, null) as Label
		var pill: PanelContainer = _booster_pills.get(bid, null) as PanelContainer
		if badge != null:
			if cnt > 0:
				badge.text = "x%d" % cnt
				badge.add_theme_font_size_override("font_size", count_sz)
				badge.add_theme_color_override("font_color", Color(1.0, 0.92, 0.52))
			else:
				badge.text = "Comprar"
				badge.add_theme_font_size_override("font_size", buy_sz)
				badge.add_theme_color_override("font_color", Color(1.0, 0.72, 0.36))
		if pill != null:
			var pill_border: Color = Color(0.95, 0.80, 0.38) if cnt > 0 else Color(0.84, 0.54, 0.28)
			pill.add_theme_stylebox_override("panel", ThemeStyler.make_candy_panel_box(Color(0.09, 0.05, 0.11, 0.94), pill_border, 11, 2))
		if btn != null:
			var is_active: bool = _active_booster_mode == bid
			var bg: Color = Color(0.24, 0.58, 0.38) if is_active else Color(0.24, 0.17, 0.30)
			var border: Color = Color(0.98, 0.88, 0.38) if is_active else Color(0.84, 0.66, 0.44)
			ThemeStyler.apply_button_theme(btn, bg, bg.lightened(0.15), 18, border)

	if is_inside_tree():
		_apply_responsive_layout()


func _build_overlays() -> void:
	if OS.is_debug_build() and sub_bar != null:
		_dev_button = Button.new()
		_dev_button.name = "DevButton"
		_dev_button.text = "DEV"
		_dev_button.custom_minimum_size = Vector2(84, 36)
		_dev_button.add_theme_font_size_override("font_size", 17)
		_dev_button.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			toggle_admin_console()
		)
		sub_bar.add_child(_dev_button)
		sub_bar.move_child(_dev_button, 0)

	_world_map = WorldMapPanelScript.new()
	_world_map.name = "WorldMapPanel"
	add_child(_world_map)
	_world_map.connect("level_selected", _on_map_level_selected)
	_world_map.connect("settings_requested", _on_settings_pressed)
	_world_map.connect("shop_requested", _on_shop_pressed)
	_world_map.connect("quit_requested", _open_exit_confirm)
	_world_map.visibility_changed.connect(_emit_ui_blocking)

	_shop_modal = ShopModalScript.new()
	_shop_modal.name = "ShopModal"
	add_child(_shop_modal)
	_shop_modal.visibility_changed.connect(_emit_ui_blocking)

	_settings_modal = SettingsModalScript.new()
	_settings_modal.name = "SettingsModal"
	add_child(_settings_modal)
	_settings_modal.connect("restart_requested", _on_restart_pressed)
	_settings_modal.connect("map_requested", _on_map_pressed)
	_settings_modal.connect("admin_requested", toggle_admin_console)
	_settings_modal.connect("quit_requested", _open_exit_confirm)
	_settings_modal.connect("tutorial_requested", func() -> void:
		tutorial_replay_requested.emit()
	)
	_settings_modal.visibility_changed.connect(_emit_ui_blocking)

	_tutorial_overlay = TutorialOverlayScript.new()
	_tutorial_overlay.name = "TutorialOverlay"
	add_child(_tutorial_overlay)
	_tutorial_overlay.visibility_changed.connect(_emit_ui_blocking)

	_admin_console = AdminConsoleScript.new()
	_admin_console.name = "AdminConsole"
	add_child(_admin_console)
	_admin_console.visibility_changed.connect(_emit_ui_blocking)

	_build_exit_confirm_modal()
	_exit_overlay.visibility_changed.connect(_emit_ui_blocking)
	_build_special_discovery_modal()
	_special_tip_overlay.visibility_changed.connect(_emit_ui_blocking)


func _build_special_discovery_modal() -> void:
	_special_tip_overlay = ColorRect.new()
	_special_tip_overlay.name = "SpecialDiscoveryOverlay"
	ThemeStyler.make_full_rect(_special_tip_overlay)
	_special_tip_overlay.color = Color(0.02, 0.01, 0.05, 0.64)
	ThemeStyler.bind_backdrop_close(_special_tip_overlay, func() -> void:
		AudioManager.play_sfx("click")
		_close_special_discovery()
	)
	_special_tip_overlay.visible = false
	add_child(_special_tip_overlay)

	_special_tip_ring = Panel.new()
	_special_tip_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_special_tip_ring.custom_minimum_size = Vector2(128, 128)
	_special_tip_ring.size = Vector2(128, 128)
	var ring_sb := StyleBoxFlat.new()
	ring_sb.bg_color = Color(1.0, 0.94, 0.55, 0.12)
	ring_sb.border_color = Color(1.0, 0.88, 0.34, 0.98)
	ring_sb.set_border_width_all(6)
	ring_sb.set_corner_radius_all(64)
	ring_sb.shadow_color = Color(1.0, 0.82, 0.25, 0.55)
	ring_sb.shadow_size = 18
	_special_tip_ring.add_theme_stylebox_override("panel", ring_sb)
	_special_tip_overlay.add_child(_special_tip_ring)

	_special_tip_panel = PanelContainer.new()
	_special_tip_panel.custom_minimum_size = Vector2(760, 0)
	_special_tip_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_special_tip_overlay.add_child(_special_tip_panel)

	var pm := MarginContainer.new()
	pm.add_theme_constant_override("margin_left", 8)
	pm.add_theme_constant_override("margin_right", 8)
	pm.add_theme_constant_override("margin_top", 6)
	pm.add_theme_constant_override("margin_bottom", 6)
	_special_tip_panel.add_child(pm)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	pm.add_child(pv)

	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 16)
	pv.add_child(top_h)

	_special_tip_icon = TextureRect.new()
	_special_tip_icon.custom_minimum_size = Vector2(82, 82)
	_special_tip_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_special_tip_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_h.add_child(_special_tip_icon)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.alignment = BoxContainer.ALIGNMENT_CENTER
	title_v.add_theme_constant_override("separation", 4)
	top_h.add_child(title_v)

	var tag_lbl := Label.new()
	tag_lbl.text = "¡NUEVA FICHA ESPECIAL!"
	tag_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.40))
	tag_lbl.add_theme_font_size_override("font_size", 28)
	title_v.add_child(tag_lbl)

	_special_tip_title = Label.new()
	_special_tip_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_special_tip_title.add_theme_font_size_override("font_size", 42)
	title_v.add_child(_special_tip_title)

	_special_tip_body = Label.new()
	_special_tip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_special_tip_body.add_theme_color_override("font_color", Color(0.97, 0.94, 0.99))
	_special_tip_body.add_theme_font_size_override("font_size", 32)
	pv.add_child(_special_tip_body)

	_special_tip_combo = Label.new()
	_special_tip_combo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_special_tip_combo.add_theme_color_override("font_color", Color(0.68, 0.96, 0.78))
	_special_tip_combo.add_theme_font_size_override("font_size", 28)
	pv.add_child(_special_tip_combo)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	pv.add_child(btn_row)

	_special_tip_btn = Button.new()
	_special_tip_btn.text = "¡Entendido!"
	_special_tip_btn.custom_minimum_size = Vector2(330, 88)
	_special_tip_btn.add_theme_font_size_override("font_size", 34)
	_special_tip_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		_close_special_discovery()
	)
	btn_row.add_child(_special_tip_btn)


func show_special_discovery(category: String, screen_pos: Vector2) -> void:
	if _special_tip_overlay == null or category == "" or ProgressManager.has_seen_special(category):
		return
	if (_tutorial_overlay != null and _tutorial_overlay.visible) or is_any_modal_open():
		return

	_special_tip_category = category
	match category:
		"striped":
			_special_tip_icon.texture = load("res://assets/ui/icon_special_striped.svg") as Texture2D
			_special_tip_title.text = "Caramelo Rayado"
			_special_tip_body.text = "Al unir 4 caramelos en línea creas una ficha rayada.\n¡Cuando explota, barre toda una fila o columna completa!"
			_special_tip_combo.text = "Tip Combo: Júntalo con otro Rayado o Bomba 3x3 para multiplicar su área."
		"wrapped":
			_special_tip_icon.texture = load("res://assets/ui/icon_special_wrapped.svg") as Texture2D
			_special_tip_title.text = "Caramelo Bomba 3x3"
			_special_tip_body.text = "Al unir en forma L o T forjas esta bomba envuelta.\n¡Explota con gran fuerza sacudiendo el tablero y rompiendo bloques en 3x3!"
			_special_tip_combo.text = "Tip Combo: Combínala con otra Bomba 3x3 para una mega explosión 5x5."
		"color_bomb":
			_special_tip_icon.texture = load("res://assets/ui/icon_special_rainbow.svg") as Texture2D
			_special_tip_title.text = "Esfera Arcoíris"
			_special_tip_body.text = "Al unir 5 caramelos en línea creas esta esfera mágica.\nDeslízala hacia cualquier caramelo para destruir todos los de su tipo."
			_special_tip_combo.text = "Tip Combo: ¡Únela con un Rayado, Bomba 3x3 u otra Esfera Arcoíris!"
		_:
			return

	_special_tip_overlay.visible = true
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if screen_pos.x > 10.0 and screen_pos.y > 10.0:
		_special_tip_ring.visible = true
		_special_tip_ring.position = screen_pos - (_special_tip_ring.size * 0.5)
	else:
		_special_tip_ring.visible = false

	_place_special_tip_card(vp, screen_pos)
	var anim_cb := func() -> void:
		if not is_instance_valid(_special_tip_panel) or not _special_tip_overlay.visible:
			return
		_place_special_tip_card(get_viewport().get_visible_rect().size, screen_pos)
		_special_tip_panel.pivot_offset = _special_tip_panel.size * 0.5
		_special_tip_panel.scale = Vector2(0.90, 0.90)
		var tw: Tween = _special_tip_panel.create_tween()
		tw.tween_property(_special_tip_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	get_tree().process_frame.connect(anim_cb, CONNECT_ONE_SHOT)


func _place_special_tip_card(vp: Vector2, screen_pos: Vector2) -> void:
	if _special_tip_panel == null or not _special_tip_overlay.visible:
		return
	var m: Dictionary = ResponsiveLayout.compute(vp, _get_visible_dock_count())
	var card_w: float = minf(float(m["modal_w"]), 780.0)
	_special_tip_panel.custom_minimum_size = Vector2(card_w, 0.0)
	_special_tip_panel.size = Vector2(card_w, 0.0)
	_special_tip_panel.reset_size()
	var card_h: float = _special_tip_panel.get_combined_minimum_size().y
	_special_tip_panel.size = Vector2(card_w, card_h)
	var cx: float = (vp.x - card_w) * 0.5
	var py: float
	if screen_pos.y > vp.y * 0.48:
		py = clampf(screen_pos.y - card_h - 110.0, 220.0, maxf(220.0, vp.y * 0.45 - card_h * 0.2))
	else:
		py = clampf(screen_pos.y + 120.0, vp.y * 0.46, maxf(220.0, vp.y - card_h - 210.0))
	_special_tip_panel.position = Vector2(cx, py)


func _close_special_discovery() -> void:
	if _special_tip_overlay != null:
		_special_tip_overlay.visible = false
	if _special_tip_category != "":
		ProgressManager.mark_special_seen(_special_tip_category)
		_special_tip_category = ""


func _build_exit_confirm_modal() -> void:
	_exit_overlay = ColorRect.new()
	_exit_overlay.name = "ExitConfirmOverlay"
	ThemeStyler.make_full_rect(_exit_overlay)
	_exit_overlay.color = Color(0.02, 0.02, 0.06, 0.80)
	ThemeStyler.bind_backdrop_close(_exit_overlay, func() -> void:
		AudioManager.play_sfx("click")
		_exit_overlay.visible = false
	)
	_exit_overlay.visible = false
	add_child(_exit_overlay)

	var center := CenterContainer.new()
	ThemeStyler.make_full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_overlay.add_child(center)

	_exit_panel = PanelContainer.new()
	_exit_panel.custom_minimum_size = Vector2(680, 0)
	_exit_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_exit_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_exit_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "¿SALIR DEL JUEGO?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 42)
	vbox.add_child(title)

	var msg := Label.new()
	msg.text = "Tu progreso, monedas y ajustes están guardados."
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 29)
	vbox.add_child(msg)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	vbox.add_child(hbox)

	_exit_cancel_btn = Button.new()
	_exit_cancel_btn.text = "Seguir jugando"
	_exit_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_exit_cancel_btn.custom_minimum_size = Vector2(0, 86)
	_exit_cancel_btn.add_theme_font_size_override("font_size", 32)
	_exit_cancel_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		_exit_overlay.visible = false
	)
	hbox.add_child(_exit_cancel_btn)

	_exit_confirm_btn = Button.new()
	_exit_confirm_btn.text = "Sí, salir"
	_exit_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_exit_confirm_btn.custom_minimum_size = Vector2(0, 86)
	_exit_confirm_btn.add_theme_font_size_override("font_size", 32)
	_exit_confirm_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		quit_requested.emit()
	)
	hbox.add_child(_exit_confirm_btn)


func _open_exit_confirm() -> void:
	if _exit_overlay != null:
		_exit_overlay.visible = true


func _on_settings_changed() -> void:
	if fps_label != null:
		fps_label.visible = SettingsManager.show_fps


func _on_coins_changed(new_coins: int) -> void:
	if coins_label != null:
		coins_label.text = str(new_coins)


func _on_level_started(level_id: int, level_name: String) -> void:
	var local_num: int = ((level_id - 1) % 10) + 1
	level_label.text = "%s · Nv.%d — %s" % [GameState.current_world_name, local_num, level_name]
	var diff: String = GameState.current_difficulty
	difficulty_pill.text = "Difícil" if diff == "hard" else ("Medio" if diff == "medium" else "Normal")
	difficulty_pill.add_theme_color_override(
		"font_color",
		Color(1.0, 0.56, 0.56) if diff == "hard" else (Color(1.0, 0.84, 0.44) if diff == "medium" else Color(0.65, 0.94, 0.72))
	)
	end_overlay.visible = false
	if _end_mascot != null:
		_end_mascot.visible = false
	if _end_playtest_msg != null:
		_end_playtest_msg.visible = false
	if end_title_label != null:
		end_title_label.add_theme_color_override("font_color", Color.WHITE)
	combo_label.visible = false
	_refresh_blocker_pill(GameState.blockers_remaining)
	if _admin_console != null and _admin_console.visible:
		_admin_console.refresh_status()


func _refresh_blocker_pill(remaining: int) -> void:
	if blocker_pill == null or blocker_label == null:
		return
	if not GameState.require_clear_blockers:
		blocker_pill.visible = false
		return
	blocker_pill.visible = true
	var tid: String = GameState.current_theme_id
	if remaining <= 0:
		blocker_label.text = "✓ Libre"
		blocker_label.add_theme_color_override("font_color", Color(0.62, 0.94, 0.72))
	else:
		var tag: String = "Cacao" if tid == "choco_soda" else ("Capullo" if tid == "cotton_clouds" else "Hielo")
		var tint: Color = Color(0.96, 0.74, 0.42) if tid == "choco_soda" else (Color(0.94, 0.76, 0.96) if tid == "cotton_clouds" else Color(0.72, 0.92, 0.98))
		blocker_label.text = "%s: %d" % [tag, remaining]
		blocker_label.add_theme_color_override("font_color", tint)


func _on_blockers_changed(remaining: int) -> void:
	_refresh_blocker_pill(remaining)
	if _admin_console != null and _admin_console.visible:
		_admin_console.refresh_status()


func _on_score_changed(new_score: int, target_score: int) -> void:
	score_label.text = "%d / %d" % [new_score, target_score]
	score_progress.max_value = maxf(float(target_score), 1.0)
	score_progress.value = minf(float(new_score), float(target_score))
	ThemeStyler.sync_candy_progress(score_progress)
	if _admin_console != null and _admin_console.visible:
		_admin_console.refresh_status()


func _on_moves_changed(new_moves: int) -> void:
	moves_label.text = "MOVS: %d" % new_moves
	if _admin_console != null and _admin_console.visible:
		_admin_console.refresh_status()


func _on_combo_changed(new_combo: int) -> void:
	if new_combo >= 2:
		combo_label.text = "COMBO x%d!" % new_combo
		combo_label.visible = true
	else:
		combo_label.visible = false


func _on_level_won(level_id: int, final_score: int) -> void:
	var has_next: bool = _catalog != null and _catalog.get_next_level_id(level_id) > 0
	var is_playtest_finale: bool = not has_next
	if is_playtest_finale:
		end_title_label.text = "¡TERMINASTE EL PLAYTEST!"
		end_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
		if _end_mascot != null:
			_end_mascot.visible = true
		if _end_playtest_msg != null:
			_end_playtest_msg.text = "¡Muchas gracias por jugar CandyMatch 3D!\nHas completado los 30 niveles de esta versión de prueba.\nPronto continuaremos con nuevos mundos, retos y mucho más contenido dulce."
			_end_playtest_msg.visible = true
	else:
		end_title_label.text = "¡NIVEL COMPLETADO!"
		end_title_label.add_theme_color_override("font_color", Color.WHITE)
		if _end_mascot != null:
			_end_mascot.visible = false
		if _end_playtest_msg != null:
			_end_playtest_msg.visible = false

	var stars_n: int = GameState.last_earned_stars
	var star_str: String = ""
	for i: int in range(3):
		star_str += "★ " if i < stars_n else "☆ "
	end_stars_label.text = star_str.strip_edges()
	end_stars_label.visible = true
	if GameState.last_move_bonus > 0:
		end_score_label.text = "Puntaje final: %d\n(+%d bono por turnos extra)" % [final_score, GameState.last_move_bonus]
	else:
		end_score_label.text = "Puntaje final: %d" % final_score
	var tag: String = "¡Bono 1ª vez!" if GameState.last_is_first_clear else "Recompensa farmeo"
	end_coins_label.text = "+%d Monedas Caramelo (%s)" % [GameState.last_earned_coins, tag]
	end_coins_label.visible = true
	next_level_button.visible = has_next
	end_overlay.visible = true
	if end_panel != null:
		end_panel.pivot_offset = end_panel.size * 0.5
		end_panel.scale = Vector2(0.88, 0.88)
		var tw: Tween = end_panel.create_tween()
		tw.tween_property(end_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_level_lost(_level_id: int, final_score: int) -> void:
	end_stars_label.visible = false
	end_coins_label.visible = false
	if _end_mascot != null:
		_end_mascot.visible = false
	if _end_playtest_msg != null:
		_end_playtest_msg.visible = false
	end_title_label.add_theme_color_override("font_color", Color.WHITE)
	if GameState.score >= GameState.target_score and GameState.require_clear_blockers and GameState.blockers_remaining > 0:
		end_title_label.text = "¡BLOQUES PENDIENTES!"
		end_score_label.text = "Puntaje: %d / %d · Faltaron %d bloques" % [final_score, GameState.target_score, GameState.blockers_remaining]
	else:
		end_title_label.text = "SIN MOVIMIENTOS"
		end_score_label.text = "Puntaje: %d / %d" % [final_score, GameState.target_score]
	next_level_button.visible = false
	end_overlay.visible = true


func _on_settings_pressed() -> void:
	AudioManager.play_sfx("click")
	if _settings_modal != null:
		_settings_modal.call("open_modal")


func _on_shop_pressed() -> void:
	AudioManager.play_sfx("click")
	if _shop_modal != null:
		_shop_modal.open_shop()


func _on_map_pressed() -> void:
	AudioManager.play_sfx("click")
	end_overlay.visible = false
	if _world_map != null:
		var world_idx: int = (GameState.current_level_id - 1) / 10
		_world_map.call("open_map", world_idx)


func _on_map_level_selected(level_id: int) -> void:
	level_selected.emit(level_id)


func _on_next_level_pressed() -> void:
	AudioManager.play_sfx("click")
	next_level_requested.emit()


func _on_restart_pressed() -> void:
	AudioManager.play_sfx("click")
	restart_requested.emit()
