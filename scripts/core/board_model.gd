class_name BoardModel
extends RefCounted
## Pure data-driven Match-3 board model decoupled from rendering and input.
##
## Coordinates use Vector2i(col, row) where x = col (0..cols-1) and
## y = row (0..rows-1, top to bottom).

const EMPTY: int = -1
const BLOCKED: int = -2

var rows: int = 8
var cols: int = 8
var piece_types: int = 5
var grid: Array = []
var blockers: Array = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


## Initializes the board with random pieces, zero initial matches, and at least one valid move.
func initialize(
	p_rows: int,
	p_cols: int,
	p_piece_types: int,
	blocked_cells: Array = [],
	seed_value: int = -1,
	blocker_cells: Array = []
) -> void:
	rows = maxi(p_rows, 3)
	cols = maxi(p_cols, 3)
	piece_types = maxi(p_piece_types, 3)

	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()

	_build_empty_grid(blocked_cells, blocker_cells)

	for _attempt: int in range(25):
		_fill_playable_without_matches(false)
		if has_valid_moves():
			return

	# Last-resort fallback if a tiny/heavily-blocked layout is tight.
	reshuffle()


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


## Swaps the values of two valid cells in place.
func swap_cells(a: Vector2i, b: Vector2i) -> void:
	if not is_in_bounds(a) or not is_in_bounds(b):
		return
	var tmp: int = grid[a.y][a.x]
	grid[a.y][a.x] = grid[b.y][b.x]
	grid[b.y][b.x] = tmp


## Finds all merged match groups and classifies each group's shape.
## Returns Array of {"piece_type": int, "cells": Array[Vector2i], "shape": String}.
func find_match_groups() -> Array[Dictionary]:
	var runs: Array[Dictionary] = []

	# Horizontal runs (>= 3, unlocked pieces only)
	for r: int in range(rows):
		var c: int = 0
		while c < cols:
			var p: int = grid[r][c]
			if p < 0 or blockers[r][c] > 0:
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

	# Vertical runs (>= 3, unlocked pieces only)
	for c: int in range(cols):
		var r: int = 0
		while r < rows:
			var p: int = grid[r][c]
			if p < 0 or blockers[r][c] > 0:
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
		var max_run_len: int = 0
		var cell_set: Dictionary = {}
		var piece_type: int = runs[i]["piece_type"]

		while not queue.is_empty():
			var idx: int = queue.pop_back()
			var run: Dictionary = runs[idx]
			if run["is_horizontal"]:
				has_h = true
			else:
				has_v = true
			max_run_len = maxi(max_run_len, run["length"])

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
		if max_run_len >= 5:
			shape = "LINE_5_PLUS"
		elif has_h and has_v:
			shape = "L_OR_T"
		elif group_cells.size() == 4:
			shape = "LINE_4"

		groups.append({
			"piece_type": piece_type,
			"cells": group_cells,
			"shape": shape,
		})

	return groups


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


## Attempts to swap two adjacent cells; reverts automatically if no match forms.
func try_swap(a: Vector2i, b: Vector2i) -> Dictionary:
	var empty_groups: Array[Dictionary] = []
	var empty_cells: Array[Vector2i] = []

	if not can_swap(a, b):
		return {"valid": false, "groups": empty_groups, "matched_cells": empty_cells}

	swap_cells(a, b)
	var groups: Array[Dictionary] = find_match_groups()
	if groups.is_empty():
		swap_cells(a, b)
		return {"valid": false, "groups": empty_groups, "matched_cells": empty_cells}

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
	}


## Clears matched playable cells to EMPTY and returns the number of cleared cells.
func clear_cells(cells: Array[Vector2i]) -> int:
	var cleared: int = 0
	for cell: Vector2i in cells:
		if is_in_bounds(cell) and grid[cell.y][cell.x] >= 0:
			grid[cell.y][cell.x] = EMPTY
			cleared += 1
	return cleared


## Returns all unlocked board positions currently holding the specified playable piece_type.
func find_cells_of_type(piece_type: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if piece_type < 0:
		return result
	for r: int in range(rows):
		for c: int in range(cols):
			if grid[r][c] == piece_type and blockers[r][c] == 0:
				result.append(Vector2i(c, r))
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
## Returns Array of {"from": Vector2i, "to": Vector2i, "piece_type": int}.
func apply_gravity() -> Array[Dictionary]:
	var moves: Array[Dictionary] = []
	for c: int in range(cols):
		var write_row: int = rows - 1
		for r: int in range(rows - 1, -1, -1):
			var val: int = grid[r][c]
			if val == BLOCKED or blockers[r][c] > 0:
				write_row = r - 1
			elif val >= 0:
				if r != write_row:
					grid[write_row][c] = val
					grid[r][c] = EMPTY
					moves.append({
						"from": Vector2i(c, r),
						"to": Vector2i(c, write_row),
						"piece_type": val,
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
			if get_cell(pos) < 0:
				continue
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nb: Vector2i = pos + step
				if not can_swap(pos, nb) or get_cell(pos) == get_cell(nb):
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

	for r: int in range(rows):
		var src: Array = custom_grid[r] as Array
		var row_arr: Array[int] = []
		var blk_arr: Array[int] = []
		for c: int in range(cols):
			row_arr.append(int(src[c]))
			blk_arr.append(0)
		grid.append(row_arr)
		blockers.append(blk_arr)

	for b_item in custom_blockers:
		if b_item is Array and (b_item as Array).size() >= 2:
			var arr: Array = b_item as Array
			var b_pos := Vector2i(int(arr[0]), int(arr[1]))
			var hp: int = int(arr[2]) if arr.size() >= 3 else 1
			set_blocker(b_pos, hp)


## Reshuffles unlocked playable pieces on deadlock until no matches exist and a valid move exists.
func reshuffle() -> bool:
	var positions: Array[Vector2i] = []
	var values: Array[int] = []

	for r: int in range(rows):
		for c: int in range(cols):
			if grid[r][c] >= 0 and blockers[r][c] == 0:
				positions.append(Vector2i(c, r))
				values.append(grid[r][c])

	if positions.size() < 3:
		return false

	# First try pure permutations of existing unlocked pieces.
	for _attempt: int in range(40):
		_shuffle_int_array(values)
		for i: int in range(positions.size()):
			var p: Vector2i = positions[i]
			grid[p.y][p.x] = values[i]
		if find_match_groups().is_empty() and has_valid_moves():
			return true

	# Fallback: regenerate unlocked cells if existing multiset cannot satisfy constraints.
	for _attempt: int in range(20):
		_fill_playable_without_matches(true)
		if has_valid_moves():
			return true

	return false


func _build_empty_grid(blocked_cells: Array, blocker_cells: Array = []) -> void:
	grid.clear()
	blockers.clear()
	for _r: int in range(rows):
		var row_arr: Array[int] = []
		row_arr.resize(cols)
		row_arr.fill(EMPTY)
		grid.append(row_arr)

		var blk_arr: Array[int] = []
		blk_arr.resize(cols)
		blk_arr.fill(0)
		blockers.append(blk_arr)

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
				if not match_left and not match_up:
					candidates.append(t)
			if candidates.is_empty():
				grid[r][c] = _rng.randi_range(0, piece_types - 1)
			else:
				grid[r][c] = candidates[_rng.randi_range(0, candidates.size() - 1)]


func _would_swap_match(a: Vector2i, b: Vector2i) -> bool:
	if not can_swap(a, b):
		return false
	if get_cell(a) == get_cell(b):
		return false
	swap_cells(a, b)
	var matched: bool = _has_match_at(a) or _has_match_at(b)
	swap_cells(a, b)
	return matched


func _has_match_at(pos: Vector2i) -> bool:
	var p: int = get_cell(pos)
	if p < 0 or get_blocker(pos) > 0:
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
	return v_count >= 3


func _shuffle_int_array(arr: Array[int]) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
