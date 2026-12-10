class_name BoardModel
extends RefCounted
## Pure data-driven Match-3 board model decoupled from rendering and input.
##
## Coordinates use Vector2i(col, row) where x = col (0..cols-1) and
## y = row (0..rows-1, top to bottom).

const EMPTY: int = -1
const BLOCKED: int = -2
const COLOR_BOMB_PIECE: int = 99

enum SpecialType {
	NONE = 0,
	STRIPED_H = 1,
	STRIPED_V = 2,
	WRAPPED = 3,
	COLOR_BOMB = 4,
}

var rows: int = 8
var cols: int = 8
var piece_types: int = 5
var grid: Array = []
var blockers: Array = []
var specials: Array = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func special_from_name(name_str: String) -> int:
	match name_str.to_lower().strip_edges():
		"striped_h":
			return SpecialType.STRIPED_H
		"striped_v":
			return SpecialType.STRIPED_V
		"wrapped":
			return SpecialType.WRAPPED
		"color_bomb":
			return SpecialType.COLOR_BOMB
		_:
			return SpecialType.NONE


static func special_category(sp_type: int) -> String:
	match sp_type:
		SpecialType.STRIPED_H, SpecialType.STRIPED_V:
			return "striped"
		SpecialType.WRAPPED:
			return "wrapped"
		SpecialType.COLOR_BOMB:
			return "color_bomb"
		_:
			return ""


func _init() -> void:
	_rng.randomize()


## Initializes the board with random pieces, zero initial matches, and at least one valid move.
func initialize(
	p_rows: int,
	p_cols: int,
	p_piece_types: int,
	blocked_cells: Array = [],
	seed_value: int = -1,
	blocker_cells: Array = [],
	initial_specials: Array = []
) -> void:
	rows = maxi(p_rows, 3)
	cols = maxi(p_cols, 3)
	piece_types = maxi(p_piece_types, 3)

	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()

	_build_empty_grid(blocked_cells, blocker_cells)

	var ok: bool = false
	for _attempt: int in range(25):
		_fill_playable_without_matches(false)
		if has_valid_moves():
			ok = true
			break

	if not ok:
		# Last-resort fallback if a tiny/heavily-blocked layout is tight.
		reshuffle()

	_apply_initial_specials(initial_specials)


## Returns true if pos lies inside the board boundaries.
func is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < cols and pos.y >= 0 and pos.y < rows


## Returns the cell value at pos, or BLOCKED if out of bounds.
func get_cell(pos: Vector2i) -> int:
	if not is_in_bounds(pos):
		return BLOCKED
	return grid[pos.y][pos.x]


## Sets the cell value at pos if inside board bounds.
func set_cell(pos: Vector2i, value: int) -> void:
	if not is_in_bounds(pos):
		return
	grid[pos.y][pos.x] = value


## Returns the blocker HP at pos (0 = unlocked, 1..2 = coated layers).
func get_blocker(pos: Vector2i) -> int:
	if not is_in_bounds(pos) or blockers.is_empty():
		return 0
	return blockers[pos.y][pos.x]


## Sets the blocker HP at pos (clamped 0..2) on non-BLOCKED cells.
func set_blocker(pos: Vector2i, hp: int) -> void:
	if not is_in_bounds(pos) or blockers.is_empty():
		return
	if grid[pos.y][pos.x] == BLOCKED:
		return
	blockers[pos.y][pos.x] = clampi(hp, 0, 2)


## Returns the number of cells still covered by destructible blockers.
func get_remaining_blockers() -> int:
	var count: int = 0
	for r: int in range(rows):
		for c: int in range(cols):
			if blockers[r][c] > 0:
				count += 1
	return count


## Returns the total remaining HP across all destructible blockers.
func get_total_blocker_hp() -> int:
	var total: int = 0
	for r: int in range(rows):
		for c: int in range(cols):
			total += blockers[r][c]
	return total


## Returns true when two cells are orthogonal neighbors (Manhattan distance == 1).
func are_adjacent(a: Vector2i, b: Vector2i) -> bool:
	var diff: Vector2i = (a - b).abs()
	return diff.x + diff.y == 1


## Returns true when two cells are in bounds, adjacent, unlocked, and contain playable pieces.
func can_swap(a: Vector2i, b: Vector2i) -> bool:
	if not is_in_bounds(a) or not is_in_bounds(b):
		return false
	if not are_adjacent(a, b):
		return false
	if get_blocker(a) > 0 or get_blocker(b) > 0:
		return false
	return get_cell(a) >= 0 and get_cell(b) >= 0


## Returns the SpecialType at pos (0 = normal piece).
func get_special(pos: Vector2i) -> int:
	if not is_in_bounds(pos) or specials.is_empty():
		return SpecialType.NONE
	return specials[pos.y][pos.x]


## Sets the SpecialType at pos on unlocked non-BLOCKED cells.
func set_special(pos: Vector2i, sp_type: int) -> void:
	_ensure_specials_grid()
	if not is_in_bounds(pos) or specials.is_empty():
		return
	if grid[pos.y][pos.x] == BLOCKED:
		return
	var clamped: int = clampi(sp_type, SpecialType.NONE, SpecialType.COLOR_BOMB)
	specials[pos.y][pos.x] = clamped
	if clamped == SpecialType.COLOR_BOMB:
		grid[pos.y][pos.x] = COLOR_BOMB_PIECE


## Ensures the specials 2D array matches current grid dimensions.
func _ensure_specials_grid() -> void:
	if rows <= 0 or cols <= 0:
		return
	if specials.size() == rows and (rows == 0 or (specials[0] as Array).size() == cols):
		return
	specials.clear()
	for _r: int in range(rows):
		var sp_arr: Array[int] = []
		sp_arr.resize(cols)
		sp_arr.fill(SpecialType.NONE)
		specials.append(sp_arr)


## Swaps the piece values and SpecialType flags of two valid cells in place.
func swap_cells(a: Vector2i, b: Vector2i) -> void:
	if not is_in_bounds(a) or not is_in_bounds(b):
		return
	var tmp: int = grid[a.y][a.x]
	grid[a.y][a.x] = grid[b.y][b.x]
	grid[b.y][b.x] = tmp
	if not specials.is_empty():
		var tmp_sp: int = specials[a.y][a.x]
		specials[a.y][a.x] = specials[b.y][b.x]
		specials[b.y][b.x] = tmp_sp


## Finds all merged match groups and classifies each group's shape.
## Returns Array of {"piece_type": int, "cells": Array[Vector2i], "shape": String}.
func find_match_groups() -> Array[Dictionary]:
	var runs: Array[Dictionary] = []

	# Horizontal runs (>= 3, unlocked color pieces only)
	for r: int in range(rows):
		var c: int = 0
		while c < cols:
			var p: int = grid[r][c]
			if p < 0 or p == COLOR_BOMB_PIECE or blockers[r][c] > 0:
				c += 1
				continue
			var end_c: int = c + 1
			while end_c < cols and grid[r][end_c] == p and blockers[r][end_c] == 0:
				end_c += 1
			if end_c - c >= 3:
				var run_cells: Array[Vector2i] = []
				for x: int in range(c, end_c):
					run_cells.append(Vector2i(x, r))
				runs.append({
					"piece_type": p,
					"cells": run_cells,
					"is_horizontal": true,
					"length": end_c - c,
				})
			c = end_c

	# Vertical runs (>= 3, unlocked color pieces only)
	for c: int in range(cols):
		var r: int = 0
		while r < rows:
			var p: int = grid[r][c]
			if p < 0 or p == COLOR_BOMB_PIECE or blockers[r][c] > 0:
				r += 1
				continue
			var end_r: int = r + 1
			while end_r < rows and grid[end_r][c] == p and blockers[end_r][c] == 0:
				end_r += 1
			if end_r - r >= 3:
				var run_cells: Array[Vector2i] = []
				for y: int in range(r, end_r):
					run_cells.append(Vector2i(c, y))
				runs.append({
					"piece_type": p,
					"cells": run_cells,
					"is_horizontal": false,
					"length": end_r - r,
				})
			r = end_r

	# Non-linear 2x2 square matches (forges WRAPPED bombon bomb!)
	for r: int in range(rows - 1):
		for c: int in range(cols - 1):
			var p: int = grid[r][c]
			if p < 0 or p == COLOR_BOMB_PIECE or blockers[r][c] > 0:
				continue
			if blockers[r][c + 1] == 0 and blockers[r + 1][c] == 0 and blockers[r + 1][c + 1] == 0 \
				and grid[r][c + 1] == p and grid[r + 1][c] == p and grid[r + 1][c + 1] == p:
				var sq_cells: Array[Vector2i] = [
					Vector2i(c, r),
					Vector2i(c + 1, r),
					Vector2i(c, r + 1),
					Vector2i(c + 1, r + 1),
				]
				runs.append({
					"piece_type": p,
					"cells": sq_cells,
					"is_horizontal": false,
					"is_square": true,
					"length": 4,
				})

	if runs.is_empty():
		return []

	# Map each cell to the indices of runs touching it for connected-component merging.
	var cell_to_runs: Dictionary = {}
	for i: int in range(runs.size()):
		var run_cells: Array[Vector2i] = runs[i]["cells"]
		for cell: Vector2i in run_cells:
			if not cell_to_runs.has(cell):
				cell_to_runs[cell] = []
			cell_to_runs[cell].append(i)

	var visited: Array[bool] = []
	visited.resize(runs.size())
	visited.fill(false)

	var groups: Array[Dictionary] = []
	for i: int in range(runs.size()):
		if visited[i]:
			continue

		var queue: Array[int] = [i]
		visited[i] = true
		var has_h: bool = false
		var has_v: bool = false
		var has_sq: bool = false
		var max_run_len: int = 0
		var cell_set: Dictionary = {}
		var piece_type: int = runs[i]["piece_type"]

		while not queue.is_empty():
			var idx: int = queue.pop_back()
			var run: Dictionary = runs[idx]
			if bool(run.get("is_square", false)):
				has_sq = true
			elif bool(run.get("is_horizontal", false)):
				has_h = true
			else:
				has_v = true
			max_run_len = maxi(max_run_len, int(run.get("length", 3)))

			var r_cells: Array[Vector2i] = run["cells"]
			for cell: Vector2i in r_cells:
				cell_set[cell] = true
				var neighbors: Array = cell_to_runs[cell]
				for n_idx: int in neighbors:
					if not visited[n_idx]:
						visited[n_idx] = true
						queue.append(n_idx)

		var group_cells: Array[Vector2i] = []
		for key in cell_set.keys():
			group_cells.append(key as Vector2i)

		var shape: String = "LINE_3"
		if max_run_len >= 5 or group_cells.size() >= 7:
			shape = "LINE_5_PLUS"
		elif has_h and has_v:
			shape = "L_OR_T"
		elif has_sq:
			shape = "SQUARE_2X2"
		elif group_cells.size() == 4:
			shape = "LINE_4"

		groups.append({
			"piece_type": piece_type,
			"cells": group_cells,
			"shape": shape,
			"is_horizontal": has_h and not has_v,
		})

	return groups


## Attempts to swap two adjacent cells, handling special combinations first,
## then standard matches (reverts automatically if neither applies).
func try_swap(a: Vector2i, b: Vector2i) -> Dictionary:
	var empty_groups: Array[Dictionary] = []
	var empty_cells: Array[Vector2i] = []

	if not can_swap(a, b):
		return {"valid": false, "groups": empty_groups, "matched_cells": empty_cells, "combo_type": "", "combo_info": {}}

	var combo_info: Dictionary = _detect_special_combo(a, b)
	if not combo_info.is_empty():
		swap_cells(a, b)
		var c_type: String = str(combo_info.get("type", ""))
		combo_info["swap_a"] = a
		combo_info["swap_b"] = b
		combo_info["a"] = a
		combo_info["b"] = b
		var combo_groups: Array[Dictionary] = empty_groups
		var combo_matched: Array[Vector2i] = empty_cells
		if c_type == "single_special":
			combo_groups = find_match_groups()
			var c_seen: Dictionary = {}
			for cg: Dictionary in combo_groups:
				var cg_cells: Array[Vector2i] = cg["cells"]
				for cc: Vector2i in cg_cells:
					if not c_seen.has(cc):
						c_seen[cc] = true
						combo_matched.append(cc)
		return {
			"valid": true,
			"groups": combo_groups,
			"matched_cells": combo_matched,
			"combo_type": c_type,
			"combo_info": combo_info,
			"swap_a": a,
			"swap_b": b,
		}

	swap_cells(a, b)
	var groups: Array[Dictionary] = find_match_groups()
	if groups.is_empty():
		swap_cells(a, b)
		return {"valid": false, "groups": empty_groups, "matched_cells": empty_cells, "combo_type": "", "combo_info": {}}

	var seen: Dictionary = {}
	var matched_cells: Array[Vector2i] = []
	for g: Dictionary in groups:
		var g_cells: Array[Vector2i] = g["cells"]
		for cell: Vector2i in g_cells:
			if not seen.has(cell):
				seen[cell] = true
				matched_cells.append(cell)

	return {
		"valid": true,
		"groups": groups,
		"matched_cells": matched_cells,
		"combo_type": "",
		"combo_info": {},
		"swap_a": a,
		"swap_b": b,
	}


## Clears matched playable cells to EMPTY (and SpecialType.NONE) and returns cleared count.
func clear_cells(cells: Array[Vector2i]) -> int:
	var cleared: int = 0
	for cell: Vector2i in cells:
		if is_in_bounds(cell) and grid[cell.y][cell.x] >= 0:
			grid[cell.y][cell.x] = EMPTY
			if not specials.is_empty():
				specials[cell.y][cell.x] = SpecialType.NONE
			cleared += 1
	return cleared


## Plans special pieces forged by LINE_4, L_OR_T, and LINE_5_PLUS match groups.
func plan_match_forges(
	groups: Array[Dictionary],
	swap_a: Vector2i = Vector2i(-1, -1),
	swap_b: Vector2i = Vector2i(-1, -1)
) -> Array[Dictionary]:
	var plans: Array[Dictionary] = []
	var used_spots: Dictionary = {}
	for g: Dictionary in groups:
		var shape: String = str(g.get("shape", "LINE_3"))
		var new_sp: int = SpecialType.NONE
		match shape:
			"LINE_5_PLUS":
				new_sp = SpecialType.COLOR_BOMB
			"L_OR_T", "SQUARE_2X2":
				new_sp = SpecialType.WRAPPED
			"LINE_4":
				new_sp = SpecialType.STRIPED_H if bool(g.get("is_horizontal", true)) else SpecialType.STRIPED_V
			_:
				continue

		var g_cells: Array[Vector2i] = g.get("cells", []) as Array[Vector2i]
		if g_cells.is_empty():
			continue

		var chosen := Vector2i(-1, -1)
		for cand: Vector2i in [swap_b, swap_a]:
			if cand in g_cells and not used_spots.has(cand) and get_special(cand) == SpecialType.NONE:
				chosen = cand
				break
		if chosen == Vector2i(-1, -1):
			var mid: Vector2i = g_cells[g_cells.size() / 2]
			if not used_spots.has(mid) and get_special(mid) == SpecialType.NONE:
				chosen = mid
			else:
				for c: Vector2i in g_cells:
					if not used_spots.has(c) and get_special(c) == SpecialType.NONE:
						chosen = c
						break
		if chosen == Vector2i(-1, -1):
			continue

		used_spots[chosen] = true
		plans.append({
			"pos": chosen,
			"piece_type": COLOR_BOMB_PIECE if new_sp == SpecialType.COLOR_BOMB else int(g.get("piece_type", 0)),
			"special_type": new_sp,
		})
	return plans


## Expands seed clears + optional special+special combo through chain detonations cleanly via BFS.
func collect_blast_wave(
	seed_cells: Array[Vector2i],
	combo_info: Dictionary = {},
	exempt_cells: Dictionary = {}
) -> Dictionary:
	var clear_set: Dictionary = {}
	var direct_blocker_set: Dictionary = {}
	var visited_specials: Dictionary = {}
	var blast_events: Array[Dictionary] = []
	var transformed_cells: Array[Dictionary] = []
	var queue: Array[Dictionary] = []

	var add_hit := func(pos: Vector2i, hit_blocker: bool) -> void:
		if not is_in_bounds(pos) or grid[pos.y][pos.x] == BLOCKED:
			return
		if blockers[pos.y][pos.x] > 0:
			if hit_blocker:
				direct_blocker_set[pos] = true
			return
		if grid[pos.y][pos.x] < 0:
			return
		clear_set[pos] = true
		var sp: int = get_special(pos)
		if sp != SpecialType.NONE and not exempt_cells.has(pos) and not visited_specials.has(pos):
			visited_specials[pos] = true
			queue.append({"pos": pos, "sp": sp, "p_type": grid[pos.y][pos.x]})

	# 1. Seed regular cleared cells (matches or single-cell hammer/blast)
	for cell: Vector2i in seed_cells:
		if is_in_bounds(cell) and grid[cell.y][cell.x] >= 0 and blockers[cell.y][cell.x] == 0:
			clear_set[cell] = true
			var sp: int = get_special(cell)
			if sp != SpecialType.NONE and not exempt_cells.has(cell) and not visited_specials.has(cell):
				visited_specials[cell] = true
				queue.append({"pos": cell, "sp": sp, "p_type": grid[cell.y][cell.x]})

	# 2. Seed combo activations (Special+Special or ColorBomb+Normal)
	if not combo_info.is_empty():
		var ctype: String = str(combo_info.get("type", ""))
		var ca: Vector2i = combo_info.get("a", Vector2i(-1, -1))
		var cb: Vector2i = combo_info.get("b", Vector2i(-1, -1))
		var origin: Vector2i = combo_info.get("origin", cb)
		var color_t: int = int(combo_info.get("color_type", -1))

		# Mark swapped participants as consumed & already handled (single_special consumes only origin)
		if ctype == "single_special":
			if is_in_bounds(origin) and grid[origin.y][origin.x] >= 0:
				var sp_orig: int = get_special(origin)
				clear_set[origin] = true
				visited_specials[origin] = true
				if sp_orig != SpecialType.NONE:
					queue.append({"pos": origin, "sp": sp_orig, "p_type": grid[origin.y][origin.x]})
		else:
			for ep: Vector2i in [ca, cb]:
				if is_in_bounds(ep) and grid[ep.y][ep.x] >= 0:
					clear_set[ep] = true
					visited_specials[ep] = true

		match ctype:
			"double_striped":
				var ev_cells: Array[Vector2i] = []
				for x: int in range(cols):
					var p := Vector2i(x, origin.y)
					add_hit.call(p, true)
					ev_cells.append(p)
				for y: int in range(rows):
					var p := Vector2i(origin.x, y)
					add_hit.call(p, true)
					ev_cells.append(p)
				blast_events.append({"type": "double_striped", "origin": origin, "cells": ev_cells, "radius": 2.5})

			"double_wrapped":
				var ev_cells: Array[Vector2i] = []
				for dy: int in range(-2, 3):
					for dx: int in range(-2, 3):
						var p := origin + Vector2i(dx, dy)
						add_hit.call(p, true)
						if is_in_bounds(p):
							ev_cells.append(p)
				blast_events.append({"type": "double_wrapped", "origin": origin, "cells": ev_cells, "radius": 3.4})

			"striped_wrapped":
				var ev_cells: Array[Vector2i] = []
				for dy: int in range(-1, 2):
					var ry: int = origin.y + dy
					if ry >= 0 and ry < rows:
						for x: int in range(cols):
							var p := Vector2i(x, ry)
							add_hit.call(p, true)
							ev_cells.append(p)
				for dx: int in range(-1, 2):
					var cx: int = origin.x + dx
					if cx >= 0 and cx < cols:
						for y: int in range(rows):
							var p := Vector2i(cx, y)
							add_hit.call(p, true)
							ev_cells.append(p)
				blast_events.append({"type": "striped_wrapped", "origin": origin, "cells": ev_cells, "radius": 3.2})

			"color_single":
				var matched: Array[Vector2i] = find_cells_of_type(color_t)
				for p: Vector2i in matched:
					add_hit.call(p, false)
				blast_events.append({"type": "color_single", "origin": origin, "cells": matched, "color_type": color_t, "radius": 2.2})

			"color_striped":
				var matched: Array[Vector2i] = find_cells_of_type(color_t)
				for i: int in range(matched.size()):
					var p: Vector2i = matched[i]
					var new_sp: int = SpecialType.STRIPED_H if (i % 2 == 0) else SpecialType.STRIPED_V
					transformed_cells.append({"pos": p, "special_type": new_sp, "piece_type": color_t})
					clear_set[p] = true
					visited_specials[p] = true
					queue.append({"pos": p, "sp": new_sp, "p_type": color_t})
				blast_events.append({"type": "color_striped", "origin": origin, "cells": matched, "color_type": color_t, "radius": 2.8})

			"color_wrapped":
				var matched: Array[Vector2i] = find_cells_of_type(color_t)
				for p: Vector2i in matched:
					transformed_cells.append({"pos": p, "special_type": SpecialType.WRAPPED, "piece_type": color_t})
					clear_set[p] = true
					visited_specials[p] = true
					queue.append({"pos": p, "sp": SpecialType.WRAPPED, "p_type": color_t})
				blast_events.append({"type": "color_wrapped", "origin": origin, "cells": matched, "color_type": color_t, "radius": 3.0})

			"double_color_bomb":
				var ev_cells: Array[Vector2i] = []
				for r: int in range(rows):
					for c: int in range(cols):
						var p := Vector2i(c, r)
						if grid[r][c] == BLOCKED:
							continue
						if blockers[r][c] > 0:
							direct_blocker_set[p] = true
						elif grid[r][c] >= 0:
							clear_set[p] = true
							visited_specials[p] = true
							ev_cells.append(p)
				blast_events.append({"type": "double_color_bomb", "origin": origin, "cells": ev_cells, "radius": 4.8})

	# 3. Process chain reactions deterministically via BFS
	while not queue.is_empty():
		var item: Dictionary = queue.pop_front()
		var pos: Vector2i = item["pos"]
		var sp: int = int(item["sp"])
		match sp:
			SpecialType.STRIPED_H:
				var row_cells: Array[Vector2i] = []
				for x: int in range(cols):
					var p := Vector2i(x, pos.y)
					add_hit.call(p, true)
					row_cells.append(p)
				blast_events.append({"type": "striped_h", "origin": pos, "cells": row_cells, "piece_type": int(item.get("p_type", 0)), "radius": 2.0})

			SpecialType.STRIPED_V:
				var col_cells: Array[Vector2i] = []
				for y: int in range(rows):
					var p := Vector2i(pos.x, y)
					add_hit.call(p, true)
					col_cells.append(p)
				blast_events.append({"type": "striped_v", "origin": pos, "cells": col_cells, "piece_type": int(item.get("p_type", 0)), "radius": 2.0})

			SpecialType.WRAPPED:
				var area_cells: Array[Vector2i] = []
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						var p := pos + Vector2i(dx, dy)
						add_hit.call(p, true)
						if is_in_bounds(p):
							area_cells.append(p)
				blast_events.append({"type": "wrapped", "origin": pos, "cells": area_cells, "piece_type": int(item.get("p_type", 0)), "radius": 2.5})

			SpecialType.COLOR_BOMB:
				var zap_t: int = _pick_most_common_color()
				var zap_cells: Array[Vector2i] = find_cells_of_type(zap_t)
				for p: Vector2i in zap_cells:
					add_hit.call(p, false)
				blast_events.append({"type": "color_single", "origin": pos, "cells": zap_cells, "color_type": zap_t, "radius": 2.2})

	var final_clears: Array[Vector2i] = []
	for key in clear_set.keys():
		var p: Vector2i = key as Vector2i
		if not exempt_cells.has(p):
			final_clears.append(p)

	var final_blockers: Array[Vector2i] = []
	for bkey in direct_blocker_set.keys():
		final_blockers.append(bkey as Vector2i)

	return {
		"clear_cells": final_clears,
		"direct_blocker_hits": final_blockers,
		"blast_events": blast_events,
		"transformed_cells": transformed_cells,
	}


## Directly damages blocker coatings struck by special lasers/explosions.
func damage_blockers_direct(positions: Array[Vector2i], dmg: int = 1) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var seen: Dictionary = {}
	for pos: Vector2i in positions:
		if seen.has(pos):
			continue
		seen[pos] = true
		var ev: Dictionary = damage_blocker_at(pos, dmg)
		if bool(ev.get("damaged", false)):
			events.append(ev)
	return events


## Returns all unlocked board positions currently holding the specified playable piece_type.
func find_cells_of_type(piece_type: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if piece_type < 0 or piece_type == COLOR_BOMB_PIECE:
		return result
	for r: int in range(rows):
		for c: int in range(cols):
			if grid[r][c] == piece_type and blockers[r][c] == 0:
				result.append(Vector2i(c, r))
	return result


## Returns a deduplicated list of all matched cell coordinates.
func find_matches() -> Array[Vector2i]:
	var groups: Array[Dictionary] = find_match_groups()
	var seen: Dictionary = {}
	var result: Array[Vector2i] = []
	for g: Dictionary in groups:
		var g_cells: Array[Vector2i] = g["cells"]
		for cell: Vector2i in g_cells:
			if not seen.has(cell):
				seen[cell] = true
				result.append(cell)
	return result


## Damages any coated blocker cells orthogonally adjacent to cleared_cells by 1 HP.
## Returns Array of {"pos": Vector2i, "old_hp": int, "new_hp": int}.
func damage_adjacent_blockers(cleared_cells: Array[Vector2i]) -> Array[Dictionary]:
	var hit_set: Dictionary = {}
	var events: Array[Dictionary] = []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	for cell: Vector2i in cleared_cells:
		for d: Vector2i in dirs:
			var nb: Vector2i = cell + d
			if is_in_bounds(nb) and blockers[nb.y][nb.x] > 0 and not hit_set.has(nb):
				hit_set[nb] = true

	for key in hit_set.keys():
		var pos: Vector2i = key as Vector2i
		var old_hp: int = blockers[pos.y][pos.x]
		var new_hp: int = maxi(old_hp - 1, 0)
		blockers[pos.y][pos.x] = new_hp
		events.append({
			"pos": pos,
			"old_hp": old_hp,
			"new_hp": new_hp,
		})

	return events


## Directly damages a blocker cell by dmg HP (e.g. from Martillo Dulce).
func damage_blocker_at(pos: Vector2i, dmg: int = 1) -> Dictionary:
	if not is_in_bounds(pos) or blockers.is_empty():
		return {"damaged": false, "pos": pos, "old_hp": 0, "new_hp": 0}
	var old_hp: int = blockers[pos.y][pos.x]
	if old_hp <= 0:
		return {"damaged": false, "pos": pos, "old_hp": 0, "new_hp": 0}
	var new_hp: int = maxi(old_hp - maxi(dmg, 1), 0)
	blockers[pos.y][pos.x] = new_hp
	return {
		"damaged": true,
		"pos": pos,
		"old_hp": old_hp,
		"new_hp": new_hp,
	}


## Collapses pieces downward within each column while respecting BLOCKED and coated cells.
## Returns Array of {"from": Vector2i, "to": Vector2i, "piece_type": int, "special": int}.
func apply_gravity() -> Array[Dictionary]:
	_ensure_specials_grid()
	var moves: Array[Dictionary] = []
	for c: int in range(cols):
		var write_row: int = rows - 1
		for r: int in range(rows - 1, -1, -1):
			var val: int = grid[r][c]
			if val == BLOCKED or blockers[r][c] > 0:
				write_row = r - 1
			elif val >= 0:
				var sp: int = specials[r][c] if not specials.is_empty() else SpecialType.NONE
				if r != write_row:
					grid[write_row][c] = val
					grid[r][c] = EMPTY
					if not specials.is_empty():
						specials[write_row][c] = sp
						specials[r][c] = SpecialType.NONE
					moves.append({
						"from": Vector2i(c, r),
						"to": Vector2i(c, write_row),
						"piece_type": val,
						"special": sp,
					})
				write_row -= 1
	return moves


## Fills all EMPTY cells with new random pieces and returns spawn descriptors.
## Returns Array of {"pos": Vector2i, "piece_type": int, "drop_index": int}.
func refill_empty_cells() -> Array[Dictionary]:
	var spawns: Array[Dictionary] = []
	for c: int in range(cols):
		var empty_index: int = 0
		for r: int in range(rows - 1, -1, -1):
			if grid[r][c] == EMPTY:
				empty_index += 1
				var p_type: int = _rng.randi_range(0, piece_types - 1)
				grid[r][c] = p_type
				if not specials.is_empty():
					specials[r][c] = SpecialType.NONE
				spawns.append({
					"pos": Vector2i(c, r),
					"piece_type": p_type,
					"drop_index": empty_index,
				})
	return spawns


## Finds the first valid swap pair [a, b] on the board, or [] on deadlock.
func find_hint_move() -> Array[Vector2i]:
	for r: int in range(rows):
		for c: int in range(cols):
			var pos: Vector2i = Vector2i(c, r)
			if get_cell(pos) < 0:
				continue
			var right: Vector2i = Vector2i(c + 1, r)
			if c + 1 < cols and _would_swap_match(pos, right):
				return [pos, right]
			var down: Vector2i = Vector2i(c, r + 1)
			if r + 1 < rows and _would_swap_match(pos, down):
				return [pos, down]
	return []


## Returns true if at least one legal match-producing swap exists.
func has_valid_moves() -> bool:
	return not find_hint_move().is_empty()


## Evaluates valid swaps and returns the highest-value hint [a, b], prioritizing
## moves adjacent to destructible blockers and 4+/L/T combos.
func find_smart_hint_move() -> Array[Vector2i]:
	var best_pair: Array[Vector2i] = []
	var best_score: int = -1
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	for r: int in range(rows):
		for c: int in range(cols):
			var pos := Vector2i(c, r)
			if get_blocker(pos) > 0:
				continue
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nb: Vector2i = pos + step
				if not can_swap(pos, nb):
					continue
				var combo: Dictionary = _detect_special_combo(pos, nb)
				if not combo.is_empty():
					var combo_score: int = 120
					var ctype: String = str(combo.get("type", ""))
					if ctype == "double_color_bomb":
						combo_score = 320
					elif ctype != "color_single":
						combo_score = 220
					if combo_score > best_score:
						best_score = combo_score
						best_pair = [pos, nb]
					continue
				if get_cell(pos) == get_cell(nb):
					continue
				swap_cells(pos, nb)
				var groups: Array[Dictionary] = find_match_groups()
				if not groups.is_empty():
					var candidate_score: int = 0
					for g: Dictionary in groups:
						var g_cells: Array[Vector2i] = g["cells"]
						var shape: String = str(g["shape"])
						candidate_score += 10 + g_cells.size() * 4
						if shape == "L_OR_T" or g_cells.size() >= 4:
							candidate_score += 30
						for mc: Vector2i in g_cells:
							for d: Vector2i in dirs:
								if get_blocker(mc + d) > 0:
									candidate_score += 100
					if candidate_score > best_score:
						best_score = candidate_score
						best_pair = [pos, nb]
				swap_cells(pos, nb)

	return best_pair


## Loads a deterministic custom grid + optional blockers (ideal for interactive tutorial stages).
func load_custom_grid(custom_grid: Array, custom_blockers: Array = [], p_piece_types: int = 5) -> void:
	rows = custom_grid.size()
	cols = (custom_grid[0] as Array).size() if rows > 0 else 0
	piece_types = clampi(p_piece_types, 3, 6)
	grid.clear()
	blockers.clear()
	specials.clear()

	for r: int in range(rows):
		var src: Array = custom_grid[r] as Array
		var row_arr: Array[int] = []
		var blk_arr: Array[int] = []
		var sp_arr: Array[int] = []
		for c: int in range(cols):
			row_arr.append(int(src[c]))
			blk_arr.append(0)
			sp_arr.append(SpecialType.NONE)
		grid.append(row_arr)
		blockers.append(blk_arr)
		specials.append(sp_arr)

	for b_item in custom_blockers:
		if b_item is Array and (b_item as Array).size() >= 2:
			var arr: Array = b_item as Array
			var b_pos := Vector2i(int(arr[0]), int(arr[1]))
			var hp: int = int(arr[2]) if arr.size() >= 3 else 1
			set_blocker(b_pos, hp)


## Reshuffles unlocked playable pieces on deadlock while keeping special flags paired with pieces.
func reshuffle() -> bool:
	_ensure_specials_grid()
	var positions: Array[Vector2i] = []
	var items: Array[Vector2i] = []

	for r: int in range(rows):
		for c: int in range(cols):
			if grid[r][c] >= 0 and blockers[r][c] == 0:
				positions.append(Vector2i(c, r))
				items.append(Vector2i(grid[r][c], get_special(Vector2i(c, r))))

	if positions.size() < 3:
		return false

	# First try pure permutations of existing unlocked pieces + their specials.
	for _attempt: int in range(40):
		_shuffle_pair_array(items)
		for i: int in range(positions.size()):
			var p: Vector2i = positions[i]
			grid[p.y][p.x] = items[i].x
			specials[p.y][p.x] = items[i].y
		if find_match_groups().is_empty() and has_valid_moves():
			return true

	# Fallback: regenerate unlocked cells cleanly.
	for _attempt: int in range(20):
		_fill_playable_without_matches(true)
		for p: Vector2i in positions:
			specials[p.y][p.x] = SpecialType.NONE
		if has_valid_moves():
			return true

	return false


func _build_empty_grid(blocked_cells: Array, blocker_cells: Array = []) -> void:
	grid.clear()
	blockers.clear()
	specials.clear()
	for _r: int in range(rows):
		var row_arr: Array[int] = []
		row_arr.resize(cols)
		row_arr.fill(EMPTY)
		grid.append(row_arr)

		var blk_arr: Array[int] = []
		blk_arr.resize(cols)
		blk_arr.fill(0)
		blockers.append(blk_arr)

		var sp_arr: Array[int] = []
		sp_arr.resize(cols)
		sp_arr.fill(SpecialType.NONE)
		specials.append(sp_arr)

	for item in blocked_cells:
		var pos: Vector2i = Vector2i(-1, -1)
		if item is Vector2i:
			pos = item
		elif item is Array and item.size() >= 2:
			pos = Vector2i(int(item[0]), int(item[1]))
		if is_in_bounds(pos):
			grid[pos.y][pos.x] = BLOCKED

	for b_item in blocker_cells:
		var b_pos: Vector2i = Vector2i(-1, -1)
		var hp: int = 1
		if b_item is Array and b_item.size() >= 2:
			b_pos = Vector2i(int(b_item[0]), int(b_item[1]))
			if b_item.size() >= 3:
				hp = clampi(int(b_item[2]), 1, 2)
		elif b_item is Dictionary:
			var bd: Dictionary = b_item as Dictionary
			b_pos = Vector2i(int(bd.get("col", -1)), int(bd.get("row", -1)))
			hp = clampi(int(bd.get("hp", 1)), 1, 2)
		if is_in_bounds(b_pos) and grid[b_pos.y][b_pos.x] != BLOCKED:
			blockers[b_pos.y][b_pos.x] = hp


func _fill_playable_without_matches(preserve_locked: bool = false) -> void:
	for r: int in range(rows):
		for c: int in range(cols):
			if grid[r][c] == BLOCKED:
				continue
			if preserve_locked and blockers[r][c] > 0 and grid[r][c] >= 0:
				continue
			var candidates: Array[int] = []
			for t: int in range(piece_types):
				var match_left: bool = c >= 2 and blockers[r][c - 1] == 0 and blockers[r][c - 2] == 0 and grid[r][c - 1] == t and grid[r][c - 2] == t
				var match_up: bool = r >= 2 and blockers[r - 1][c] == 0 and blockers[r - 2][c] == 0 and grid[r - 1][c] == t and grid[r - 2][c] == t
				var match_sq: bool = r >= 1 and c >= 1 and blockers[r][c - 1] == 0 and blockers[r - 1][c] == 0 and blockers[r - 1][c - 1] == 0 and grid[r][c - 1] == t and grid[r - 1][c] == t and grid[r - 1][c - 1] == t
				if not match_left and not match_up and not match_sq:
					candidates.append(t)
			if candidates.is_empty():
				grid[r][c] = _rng.randi_range(0, piece_types - 1)
			else:
				grid[r][c] = candidates[_rng.randi_range(0, candidates.size() - 1)]


func _apply_initial_specials(initial_specials: Array) -> void:
	for entry in initial_specials:
		var pos := Vector2i(-1, -1)
		var sp_type: int = SpecialType.NONE
		if entry is Array and (entry as Array).size() >= 3:
			var arr: Array = entry as Array
			pos = Vector2i(int(arr[0]), int(arr[1]))
			sp_type = special_from_name(str(arr[2]))
		elif entry is Dictionary:
			var d: Dictionary = entry as Dictionary
			pos = Vector2i(int(d.get("col", -1)), int(d.get("row", -1)))
			sp_type = special_from_name(str(d.get("type", "")))
		if sp_type != SpecialType.NONE and is_in_bounds(pos) and grid[pos.y][pos.x] >= 0 and get_blocker(pos) == 0:
			set_special(pos, sp_type)


func _detect_special_combo(a: Vector2i, b: Vector2i) -> Dictionary:
	var sp_a: int = get_special(a)
	var sp_b: int = get_special(b)
	if sp_a == SpecialType.NONE and sp_b == SpecialType.NONE:
		return {}

	var is_str_a: bool = sp_a == SpecialType.STRIPED_H or sp_a == SpecialType.STRIPED_V
	var is_str_b: bool = sp_b == SpecialType.STRIPED_H or sp_b == SpecialType.STRIPED_V
	var col_a: int = grid[a.y][a.x]
	var col_b: int = grid[b.y][b.x]

	if sp_a == SpecialType.COLOR_BOMB and sp_b == SpecialType.COLOR_BOMB:
		return {"type": "double_color_bomb", "origin": b, "color_type": -1}
	if sp_a == SpecialType.COLOR_BOMB and is_str_b:
		return {"type": "color_striped", "origin": b, "color_type": col_b}
	if sp_b == SpecialType.COLOR_BOMB and is_str_a:
		return {"type": "color_striped", "origin": a, "color_type": col_a}
	if sp_a == SpecialType.COLOR_BOMB and sp_b == SpecialType.WRAPPED:
		return {"type": "color_wrapped", "origin": b, "color_type": col_b}
	if sp_b == SpecialType.COLOR_BOMB and sp_a == SpecialType.WRAPPED:
		return {"type": "color_wrapped", "origin": a, "color_type": col_a}
	if sp_a == SpecialType.COLOR_BOMB and col_b >= 0 and col_b != COLOR_BOMB_PIECE:
		return {"type": "color_single", "origin": a, "color_type": col_b}
	if sp_b == SpecialType.COLOR_BOMB and col_a >= 0 and col_a != COLOR_BOMB_PIECE:
		return {"type": "color_single", "origin": b, "color_type": col_a}
	if sp_a == SpecialType.WRAPPED and sp_b == SpecialType.WRAPPED:
		return {"type": "double_wrapped", "origin": b, "color_type": -1}
	if (sp_a == SpecialType.WRAPPED and is_str_b) or (sp_b == SpecialType.WRAPPED and is_str_a):
		return {"type": "striped_wrapped", "origin": b, "color_type": -1}
	if is_str_a and is_str_b:
		return {"type": "double_striped", "origin": b, "color_type": -1}
	if sp_a != SpecialType.NONE and sp_b == SpecialType.NONE and col_b >= 0:
		return {"type": "single_special", "origin": b, "color_type": col_a}
	if sp_b != SpecialType.NONE and sp_a == SpecialType.NONE and col_a >= 0:
		return {"type": "single_special", "origin": a, "color_type": col_b}
	return {}


func _pick_most_common_color() -> int:
	var counts: Dictionary = {}
	for r: int in range(rows):
		for c: int in range(cols):
			var p: int = grid[r][c]
			if p >= 0 and p != COLOR_BOMB_PIECE and blockers[r][c] == 0:
				counts[p] = int(counts.get(p, 0)) + 1
	var best_t: int = 0
	var best_cnt: int = -1
	for k in counts.keys():
		if int(counts[k]) > best_cnt:
			best_cnt = int(counts[k])
			best_t = int(k)
	return best_t


func _would_swap_match(a: Vector2i, b: Vector2i) -> bool:
	if not can_swap(a, b):
		return false
	if not _detect_special_combo(a, b).is_empty():
		return true
	if get_cell(a) == get_cell(b):
		return false
	swap_cells(a, b)
	var matched: bool = _has_match_at(a) or _has_match_at(b)
	swap_cells(a, b)
	return matched


func _has_match_at(pos: Vector2i) -> bool:
	var p: int = get_cell(pos)
	if p < 0 or p == COLOR_BOMB_PIECE or get_blocker(pos) > 0:
		return false

	var h_count: int = 1
	var cx: int = pos.x - 1
	while cx >= 0 and grid[pos.y][cx] == p and blockers[pos.y][cx] == 0:
		h_count += 1
		cx -= 1
	cx = pos.x + 1
	while cx < cols and grid[pos.y][cx] == p and blockers[pos.y][cx] == 0:
		h_count += 1
		cx += 1
	if h_count >= 3:
		return true

	var v_count: int = 1
	var cy: int = pos.y - 1
	while cy >= 0 and grid[cy][pos.x] == p and blockers[cy][pos.x] == 0:
		v_count += 1
		cy -= 1
	cy = pos.y + 1
	while cy < rows and grid[cy][pos.x] == p and blockers[cy][pos.x] == 0:
		v_count += 1
		cy += 1
	if v_count >= 3:
		return true

	# Check 2x2 square matches touching pos
	for dy: int in [-1, 0]:
		for dx: int in [-1, 0]:
			var sx: int = pos.x + dx
			var sy: int = pos.y + dy
			if sx >= 0 and sx + 1 < cols and sy >= 0 and sy + 1 < rows:
				if blockers[sy][sx] == 0 and blockers[sy][sx + 1] == 0 \
					and blockers[sy + 1][sx] == 0 and blockers[sy + 1][sx + 1] == 0 \
					and grid[sy][sx] == p and grid[sy][sx + 1] == p \
					and grid[sy + 1][sx] == p and grid[sy + 1][sx + 1] == p:
					return true
	return false


## Returns all unlocked board coordinates currently holding any SpecialType.
func find_remaining_specials() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for r: int in range(rows):
		for c: int in range(cols):
			var pos := Vector2i(c, r)
			if grid[r][c] >= 0 and get_blocker(pos) == 0 and get_special(pos) != SpecialType.NONE:
				result.append(pos)
	return result


## Detects when gravity causes a falling special piece to land directly atop/beside another special piece.
func find_gravity_special_collision(moved_dests: Array[Vector2i]) -> Dictionary:
	for pos: Vector2i in moved_dests:
		if not is_in_bounds(pos) or get_blocker(pos) > 0:
			continue
		var sp_a: int = get_special(pos)
		if sp_a == SpecialType.NONE:
			continue
		for d: Vector2i in [Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = pos + d
			if is_in_bounds(nb) and get_blocker(nb) == 0 and get_special(nb) != SpecialType.NONE:
				var combo: Dictionary = _detect_special_combo(pos, nb)
				if not combo.is_empty():
					combo["a"] = pos
					combo["b"] = nb
					combo["swap_a"] = pos
					combo["swap_b"] = nb
					return combo
	return {}


func _shuffle_pair_array(arr: Array[Vector2i]) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
