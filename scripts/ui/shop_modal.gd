class_name ShopModal
extends Control
## Centered Candy Booster Shop modal allowing players to spend farmed Candy Coins
## on gameplay power-ups, plus a preview of future real-money packages.

signal closed

var _panel: PanelContainer
var _scroll: ScrollContainer
var _content_vbox: VBoxContainer
var _coins_label: Label
var _close_btn: Button
var _items_box: VBoxContainer
var _buy_buttons: Dictionary = {}
var _owned_labels: Dictionary = {}
var _active_palette: Dictionary = {}


func _ready() -> void:
	ThemeStyler.make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	EconomyManager.coins_changed.connect(_on_economy_updated)
	EconomyManager.boosters_changed.connect(_on_economy_updated)
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func open_shop() -> void:
	_refresh_items()
	visible = true
	_apply_responsive_layout()
	await get_tree().process_frame
	if not visible:
		return
	_apply_responsive_layout()
	if _panel != null:
		_panel.pivot_offset = _panel.size * 0.5
		_panel.scale = Vector2(0.92, 0.92)
		var tw: Tween = _panel.create_tween()
		tw.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_shop() -> void:
	visible = false
	closed.emit()


func apply_theme(hud_palette: Dictionary, theme_id: String = "fruits") -> void:
	_active_palette = hud_palette
	if _panel == null:
		return
	var panel_bg: Color = ThemeStyler.parse_hex(hud_palette, "panel_bg", Color(0.24, 0.14, 0.10, 0.96))
	var border: Color = ThemeStyler.parse_hex(hud_palette, "bar_border", Color(0.85, 0.65, 0.36))
	var btn_bg: Color = ThemeStyler.parse_hex(hud_palette, "btn_bg", Color(0.78, 0.28, 0.38))
	var btn_hover: Color = ThemeStyler.parse_hex(hud_palette, "btn_hover", Color(0.88, 0.36, 0.46))

	_panel.add_theme_stylebox_override("panel", ThemeStyler.make_fantasy_modal_box(theme_id, panel_bg, border))
	ThemeStyler.apply_button_theme(_close_btn, btn_bg, btn_hover, 16, border)
	_refresh_items()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	ThemeStyler.make_full_rect(backdrop)
	backdrop.color = Color(0.03, 0.02, 0.06, 0.78)
	ThemeStyler.bind_backdrop_close(backdrop, func() -> void:
		AudioManager.play_sfx("click")
		close_shop()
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

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer_v.add_child(header)

	var shop_icon := TextureRect.new()
	shop_icon.texture = load("res://assets/ui/icon_shop.svg") as Texture2D
	shop_icon.custom_minimum_size = Vector2(54, 54)
	shop_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shop_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(shop_icon)

	var title := Label.new()
	title.text = "TIENDA DULCE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.05, 0.95))
	title.add_theme_constant_override("outline_size", 6)
	header.add_child(title)

	var coin_pill := PanelContainer.new()
	coin_pill.add_theme_stylebox_override(
		"panel",
		ThemeStyler.make_candy_panel_box(Color(0.22, 0.14, 0.08, 0.95), Color(0.92, 0.72, 0.28), 16, 2)
	)
	header.add_child(coin_pill)

	var cp_margin := MarginContainer.new()
	cp_margin.add_theme_constant_override("margin_left", 16)
	cp_margin.add_theme_constant_override("margin_right", 16)
	cp_margin.add_theme_constant_override("margin_top", 8)
	cp_margin.add_theme_constant_override("margin_bottom", 8)
	coin_pill.add_child(cp_margin)

	var cp_hbox := HBoxContainer.new()
	cp_hbox.add_theme_constant_override("separation", 10)
	cp_margin.add_child(cp_hbox)

	var coin_tex := TextureRect.new()
	coin_tex.texture = load("res://assets/ui/icon_coin.svg") as Texture2D
	coin_tex.custom_minimum_size = Vector2(46, 46)
	coin_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cp_hbox.add_child(coin_tex)

	_coins_label = Label.new()
	_coins_label.text = "120"
	_coins_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	_coins_label.add_theme_font_size_override("font_size", 30)
	cp_hbox.add_child(_coins_label)

	_close_btn = Button.new()
	_close_btn.text = "X"
	_close_btn.custom_minimum_size = Vector2(70, 66)
	_close_btn.add_theme_font_size_override("font_size", 30)
	_close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		close_shop()
	)
	header.add_child(_close_btn)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer_v.add_child(_scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 14)
	_content_vbox = vbox
	_scroll.add_child(vbox)

	var sub := Label.new()
	sub.text = "Gana Monedas Caramelo superando niveles y úsalas en comodines:"
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_color_override("font_color", Color(0.86, 0.82, 0.88))
	sub.add_theme_font_size_override("font_size", 24)
	vbox.add_child(sub)

	# Booster Items List
	_items_box = VBoxContainer.new()
	_items_box.add_theme_constant_override("separation", 12)
	vbox.add_child(_items_box)

	var added_special_hdr: bool = false
	for item: Dictionary in EconomyManager.BOOSTER_CATALOG:
		var bid: String = str(item["id"])
		if bool(item.get("dock_only_when_owned", false)) and not added_special_hdr:
			added_special_hdr = true
			var sp_hdr := Label.new()
			sp_hdr.text = "Fichas Especiales (aparecen en tu barra inferior al comprarlas):"
			sp_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sp_hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
			sp_hdr.add_theme_font_size_override("font_size", 24)
			_items_box.add_child(sp_hdr)
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override(
			"panel",
			ThemeStyler.make_candy_panel_box(Color(0.16, 0.11, 0.14, 0.90), Color(0.68, 0.50, 0.36, 0.75), 18, 2)
		)
		_items_box.add_child(row_panel)

		var rm := MarginContainer.new()
		rm.add_theme_constant_override("margin_left", 16)
		rm.add_theme_constant_override("margin_right", 16)
		rm.add_theme_constant_override("margin_top", 12)
		rm.add_theme_constant_override("margin_bottom", 12)
		row_panel.add_child(rm)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 14)
		rm.add_child(rh)

		var icon := TextureRect.new()
		icon.texture = load(str(item["icon"])) as Texture2D
		icon.custom_minimum_size = Vector2(102, 102)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rh.add_child(icon)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		rh.add_child(info)

		var name_lbl := Label.new()
		name_lbl.text = str(item["name"])
		name_lbl.add_theme_font_size_override("font_size", 31)
		info.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(item["desc"])
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_color_override("font_color", Color(0.84, 0.78, 0.80))
		desc_lbl.add_theme_font_size_override("font_size", 25)
		info.add_child(desc_lbl)

		var owned_lbl := Label.new()
		owned_lbl.add_theme_color_override("font_color", Color(0.65, 0.92, 0.72))
		owned_lbl.add_theme_font_size_override("font_size", 25)
		info.add_child(owned_lbl)
		_owned_labels[bid] = owned_lbl

		var buy_btn := Button.new()
		buy_btn.custom_minimum_size = Vector2(228, 84)
		buy_btn.add_theme_font_size_override("font_size", 28)
		buy_btn.text = "Comprar · %d" % int(item["cost"])
		buy_btn.pressed.connect(func() -> void:
			if EconomyManager.buy_booster(bid):
				AudioManager.play_sfx("win")
			else:
				AudioManager.play_sfx("invalid")
			_refresh_items()
		)
		rh.add_child(buy_btn)
		_buy_buttons[bid] = buy_btn

	vbox.add_child(HSeparator.new())

	# Future Real-Money Packs Preview (MonetizationService placeholder)
	var premium_lbl := Label.new()
	premium_lbl.text = "Paquetes con dinero real (Próximamente):"
	premium_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	premium_lbl.add_theme_color_override("font_color", Color(0.85, 0.78, 0.68))
	premium_lbl.add_theme_font_size_override("font_size", 23)
	vbox.add_child(premium_lbl)

	var packs_row := HBoxContainer.new()
	packs_row.add_theme_constant_override("separation", 10)
	vbox.add_child(packs_row)

	for pack: Dictionary in EconomyManager.REAL_MONEY_PACKS_PREVIEW:
		var p_btn := Button.new()
		p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p_btn.custom_minimum_size = Vector2(0, 90)
		p_btn.disabled = true
		p_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p_btn.add_theme_font_size_override("font_size", 21)
		var short_name: String = str(pack["name"]).replace(" de ", " ").replace(" (Boosters + 3000)", "")
		var short_price: String = str(pack["price"]).replace(" USD", "")
		p_btn.text = "%s\n%s · Pronto" % [short_name, short_price]
		ThemeStyler.apply_button_theme(p_btn, Color(0.24, 0.18, 0.28), Color(0.32, 0.24, 0.36), 14)
		packs_row.add_child(p_btn)


func _apply_responsive_layout() -> void:
	if _panel == null:
		return
	var m: Dictionary = ResponsiveLayout.compute(get_viewport().get_visible_rect().size)
	var mw: float = float(m["modal_w"])
	_panel.custom_minimum_size.x = mw
	_panel.size = Vector2(mw, 0.0)
	if _scroll != null and _content_vbox != null:
		var max_scroll_h: float = maxf(float(m["modal_max_h"]) - 230.0, 260.0)
		var natural_h: float = _content_vbox.get_combined_minimum_size().y + 12.0
		_scroll.custom_minimum_size.y = minf(natural_h, max_scroll_h)
	_panel.reset_size()


func _on_economy_updated(_arg: Variant = null) -> void:
	if visible:
		_refresh_items()


func _refresh_items() -> void:
	if _coins_label == null:
		return
	var coins: int = EconomyManager.get_coins()
	_coins_label.text = str(coins)

	for item: Dictionary in EconomyManager.BOOSTER_CATALOG:
		var bid: String = str(item["id"])
		var cost: int = int(item["cost"])
		var owned: int = EconomyManager.get_booster_count(bid)
		var owned_lbl: Label = _owned_labels.get(bid, null) as Label
		if owned_lbl != null:
			owned_lbl.text = "En inventario: %d" % owned
		var buy_btn: Button = _buy_buttons.get(bid, null) as Button
		if buy_btn != null:
			buy_btn.disabled = coins < cost
			ThemeStyler.apply_button_theme(
				buy_btn,
				Color(0.84, 0.52, 0.14) if coins >= cost else Color(0.32, 0.26, 0.24),
				Color(0.95, 0.62, 0.22),
				14
			)
