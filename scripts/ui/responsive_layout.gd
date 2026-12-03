class_name ResponsiveLayout
extends RefCounted
## Computes resolution-adaptive HUD, dock, modal, and world-grid dimensions across
## phone portrait, tall 20:9 phones, tablets, 16:9 desktop, and ultrawide screens.


static func compute(vp_size: Vector2) -> Dictionary:
	var w: float = maxf(vp_size.x, 360.0)
	var h: float = maxf(vp_size.y, 640.0)
	var is_landscape: bool = w > h * 1.15

	# Center bars at a comfortable ergonomic width even on wide desktop / tablets
	var hud_bar_width: float = clampf(w - 76.0, 520.0, 1004.0)
	var dock_btn_w: float = clampf((hud_bar_width - 176.0) / 5.0, 96.0, 164.0)
	var dock_btn_h: float = clampf(dock_btn_w * 0.78, 92.0, 134.0)
	var dock_icon_sz: float = clampf(dock_btn_w * 0.39, 44.0, 68.0)

	var modal_w: float = clampf(w - 136.0, 520.0, 900.0)
	var modal_max_h: float = clampf(h - 180.0, 480.0, 1440.0)
	var map_cols: int = 3 if w >= 1320.0 else 2
	var tutorial_card_w: float = clampf(w - 128.0, 520.0, 900.0)

	return {
		"width": w,
		"height": h,
		"is_landscape": is_landscape,
		"hud_bar_width": hud_bar_width,
		"dock_btn_w": dock_btn_w,
		"dock_btn_h": dock_btn_h,
		"dock_icon_sz": dock_icon_sz,
		"modal_w": modal_w,
		"modal_max_h": modal_max_h,
		"map_cols": map_cols,
		"tutorial_card_w": tutorial_card_w,
	}
