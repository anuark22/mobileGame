class_name ResponsiveLayout
extends RefCounted
## Computes resolution-adaptive HUD, dock, modal, and world-grid dimensions across
## phone portrait, tall 20:9 phones, tablets, 16:9 desktop, and ultrawide screens.


static func compute(vp_size: Vector2, dock_count: int = 5) -> Dictionary:
	var w: float = maxf(vp_size.x, 360.0)
	var h: float = maxf(vp_size.y, 640.0)
	var is_landscape: bool = w > h * 1.15
	var has_scroll: bool = dock_count > 5
	# Keep fixed 5-slot button dimensions even when 6..8 items are owned (carousel scrolls!)
	var visible_slots: int = 5

	# Maximize ergonomic screen coverage while keeping 3D ornamental borders unclipped
	var hud_bar_width: float = clampf(w - 18.0, 520.0, 1062.0)
	var arrow_reserve: float = 124.0 if has_scroll else 0.0
	var dock_gap: float = 10.0 * float(visible_slots - 1)
	var dock_max_inner: float = hud_bar_width - 108.0 - dock_gap - arrow_reserve
	var dock_btn_w: float = clampf(dock_max_inner / float(visible_slots), 68.0, 188.0)
	var dock_btn_h: float = clampf(dock_btn_w * 1.32, 168.0, 224.0)
	var dock_icon_sz: float = clampf(dock_btn_w * 0.70, 74.0, 124.0)

	var modal_w: float = clampf(w - 130.0, 560.0, 950.0)
	var modal_max_h: float = clampf(h - 70.0, 540.0, 1780.0)
	var map_cols: int = 3 if w >= 1320.0 else 2
	var tutorial_card_w: float = clampf(w * 0.96, 560.0, 1040.0)

	return {
		"width": w,
		"height": h,
		"is_landscape": is_landscape,
		"hud_bar_width": hud_bar_width,
		"dock_has_scroll": has_scroll,
		"dock_btn_w": dock_btn_w,
		"dock_btn_h": dock_btn_h,
		"dock_icon_sz": dock_icon_sz,
		"modal_w": modal_w,
		"modal_max_h": modal_max_h,
		"map_cols": map_cols,
		"tutorial_card_w": tutorial_card_w,
	}
