class_name CandyMeshFactory
extends RefCounted
## Builds composite 3D candy models, sculpted organic trees/branches (with bark shaders),
## soft translucent pastel cloud clusters, faceted reflective ice crystals, melted chocolate
## glazes, animated thematic borders, and hint/selection rings.

var _shaders: Dictionary = {}
var _shader_materials: Dictionary = {}
var _materials: Dictionary = {}
var _meshes: Dictionary = {}
var _ring_mesh: TorusMesh
var _ring_mat: StandardMaterial3D
var _hint_mesh: TorusMesh
var _hint_mat: StandardMaterial3D


func clear_cache() -> void:
	_shaders.clear()
	_shader_materials.clear()
	_materials.clear()
	_meshes.clear()
	_ring_mesh = null
	_ring_mat = null
	_hint_mesh = null
	_hint_mat = null


## Builds a composite 3D candy or candy-slime miniature for (theme_id, piece_type).
func build_candy_visual(theme_id: String, piece_type: int) -> Node3D:
	var root := Node3D.new()
	var idx: int = posmod(piece_type, 6)

	match theme_id:
		"choco_soda":
			_build_choco_soda(root, idx)
		"cotton_clouds":
			_build_cotton_cloud(root, idx)
		_:
			_build_fruit(root, idx)

	return root


## Backward-compatible single-cell obstacle sculpture helper.
func build_obstacle_sculpture(theme_id: String, variant: int) -> Node3D:
	var res: Dictionary = build_obstacle_cluster(
		theme_id,
		[Vector2i(variant, 0)],
		[Vector3.ZERO],
		1.08
	)
	return res["root"] as Node3D


## Builds ONE continuous, organic 3D sculpture spanning a connected cluster of BLOCKED cells.
## Returns {"root": Node3D, "animated_nodes": Array[Node3D]}.
func build_obstacle_cluster(
	theme_id: String,
	cells: Array[Vector2i],
	cell_positions: Array[Vector3],
	_cell_size: float
) -> Dictionary:
	var root := Node3D.new()
	var animated: Array[Node3D] = []
	if cells.is_empty() or cell_positions.is_empty():
		return {"root": root, "animated_nodes": animated}

	var pos_map: Dictionary = {}
	var sum_x: float = 0.0
	for i: int in range(cells.size()):
		pos_map[cells[i]] = cell_positions[i]
		sum_x += float(cells[i].x)
	var avg_x: float = sum_x / float(cells.size())

	# World 3: Soft translucent layered cotton clouds (no geometric spheres!)
	if theme_id == "cotton_clouds":
		return _build_cloud_cluster(root, animated, cells, cell_positions, pos_map)

	# World 1 & World 2: Natural organic spanning-tree curved branch + sculpted leaves
	var is_choco: bool = theme_id == "choco_soda"
	var bark_mat: Material = _get_bark_shader_mat(is_choco)
	var leaf_mat_a: StandardMaterial3D = (
		_get_mat("obs_choco_leaf_a", Color(0.58, 0.34, 0.17), 0.24, 0.10)
		if is_choco else
		_get_mat("obs_fruit_leaf_a", Color(0.22, 0.62, 0.27), 0.36, 0.02)
	)
	var leaf_mat_b: StandardMaterial3D = (
		_get_mat("obs_choco_leaf_b", Color(0.76, 0.48, 0.22), 0.22, 0.14)
		if is_choco else
		_get_mat("obs_fruit_leaf_b", Color(0.38, 0.74, 0.32), 0.34, 0.02)
	)
	var accent_mat_a: StandardMaterial3D = (
		_get_mat("obs_choco_caramel", Color(0.90, 0.64, 0.24), 0.20, 0.32)
		if is_choco else
		_get_mat("obs_fruit_berry", Color(0.88, 0.22, 0.34), 0.20, 0.04)
	)
	var accent_mat_b: StandardMaterial3D = (
		_get_mat("obs_choco_mint", Color(0.34, 0.80, 0.64), 0.24, 0.06)
		if is_choco else
		_get_mat("obs_fruit_blossom", Color(0.98, 0.84, 0.36), 0.26, 0.05)
	)

	var leaf_lg: ArrayMesh = _get_sculpted_leaf_mesh("obs_leaf_lg", 0.42, 0.21, 0.08)
	var leaf_sm: ArrayMesh = _get_sculpted_leaf_mesh("obs_leaf_sm", 0.32, 0.16, 0.06)
	var berry_mesh: SphereMesh = _get_sphere("obs_berry_sm", 0.078, 0.14)

	# Choose bottom-most cell closest to horizontal cluster center as natural tree root anchor
	var anchor: Vector2i = cells[0]
	for c: Vector2i in cells:
		if c.y > anchor.y or (c.y == anchor.y and absf(float(c.x) - avg_x) < absf(float(anchor.x) - avg_x)):
			anchor = c

	if cells.size() == 1:
		var p0: Vector3 = pos_map[anchor] as Vector3
		var base_pt := p0 + Vector3(-0.08, -0.44, -0.05)
		var mid_pt := p0 + Vector3(0.05, -0.04, 0.02)
		var tip_main := p0 + Vector3(0.24, 0.36, 0.08)
		var limb_pts: Array[Vector3] = [base_pt, mid_pt, tip_main]
		var limb_rads: Array[float] = [0.16, 0.105, 0.042]
		_add_mesh(root, _build_curved_branch_mesh("single_%s_%d" % [theme_id, anchor.x], limb_pts, limb_rads, 10), bark_mat, Vector3.ZERO)

		var twig_pts: Array[Vector3] = [mid_pt, p0 + Vector3(-0.14, 0.16, 0.05), p0 + Vector3(-0.30, 0.34, 0.09)]
		var twig_rads: Array[float] = [0.08, 0.055, 0.028]
		_add_mesh(root, _build_curved_branch_mesh("single_tw_%s_%d" % [theme_id, anchor.x], twig_pts, twig_rads, 8), bark_mat, Vector3.ZERO)

		var crown_a := _build_foliage_cluster(leaf_lg, leaf_sm, berry_mesh, leaf_mat_a, leaf_mat_b, accent_mat_a, accent_mat_b, anchor.x + anchor.y)
		crown_a.position = tip_main
		root.add_child(crown_a)
		animated.append(crown_a)

		var crown_b := _build_foliage_cluster(leaf_sm, leaf_sm, berry_mesh, leaf_mat_b, leaf_mat_a, accent_mat_b, accent_mat_a, anchor.x * 3 + 1)
		crown_b.position = p0 + Vector3(-0.28, 0.32, 0.09)
		crown_b.scale = Vector3.ONE * 0.85
		root.add_child(crown_b)
		animated.append(crown_b)
		return {"root": root, "animated_nodes": animated}

	# Multi-cell cluster: BFS spanning tree (zero boxy loops!)
	var visited: Dictionary = {anchor: true}
	var depth_map: Dictionary = {anchor: 0}
	var parent_map: Dictionary = {}
	var child_count: Dictionary = {}
	var queue: Array[Vector2i] = [anchor]
	var max_depth: int = 1
	# Prioritize upward growth first, then lateral spread, so silhouettes read like natural trees
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]

	while not queue.is_empty():
		var curr: Vector2i = queue.pop_front()
		var d_curr: int = int(depth_map[curr])
		max_depth = maxi(max_depth, d_curr)
		for d: Vector2i in dirs:
			var nb: Vector2i = curr + d
			if pos_map.has(nb) and not visited.has(nb):
				visited[nb] = true
				depth_map[nb] = d_curr + 1
				parent_map[nb] = curr
				child_count[curr] = int(child_count.get(curr, 0)) + 1
				queue.append(nb)

	# Build sculpted organic root flare at anchor base
	var p_anchor: Vector3 = pos_map[anchor] as Vector3
	var root_pts: Array[Vector3] = [
		p_anchor + Vector3(0.0, -0.48, -0.05),
		p_anchor + Vector3(0.02 * (1.0 if anchor.x % 2 == 0 else -1.0), -0.18, -0.02),
		p_anchor + Vector3(0.0, 0.04, 0.02),
	]
	_add_mesh(root, _build_curved_branch_mesh("root_%d_%d" % [anchor.x, anchor.y], root_pts, [0.23, 0.16, 0.135], 12), bark_mat, Vector3.ZERO)

	# Build continuous curved spline segments for every tree edge
	for c: Vector2i in cells:
		if not parent_map.has(c):
			continue
		var par: Vector2i = parent_map[c] as Vector2i
		var p_start: Vector3 = (pos_map[par] as Vector3) + Vector3(0.0, 0.0, 0.0)
		var p_end: Vector3 = (pos_map[c] as Vector3) + Vector3(0.0, 0.0, 0.03)
		var seed_v: int = c.x * 13 + c.y * 7
		var perp: Vector3 = (p_end - p_start).cross(Vector3.BACK).normalized()
		if perp.length_squared() < 0.01:
			perp = Vector3.RIGHT
		var bow_sign: float = 1.0 if (seed_v % 2 == 0) else -1.0
		var p_mid: Vector3 = (p_start + p_end) * 0.5 + perp * (0.14 * bow_sign) + Vector3(0.0, 0.0, 0.04)

		var d_p: float = float(depth_map.get(par, 0)) / maxf(float(max_depth), 1.0)
		var d_c: float = float(depth_map.get(c, 1)) / maxf(float(max_depth), 1.0)
		var r_start: float = lerpf(0.155, 0.072, d_p)
		var r_end: float = lerpf(0.140, 0.052, d_c)
		var seg_mesh: ArrayMesh = _build_curved_branch_mesh(
			"br_%s_%d_%d_%d_%d" % [theme_id, par.x, par.y, c.x, c.y],
			[p_start, p_mid, p_end],
			[r_start, (r_start + r_end) * 0.52, r_end],
			10
		)
		_add_mesh(root, seg_mesh, bark_mat, Vector3.ZERO)

		# Terminal branch tips sprout curved forks + lush sculpted leaves & fruits
		var is_tip: bool = int(child_count.get(c, 0)) == 0
		if is_tip:
			var grow_dir: Vector3 = (p_end - p_start).normalized()
			if grow_dir.y < 0.15:
				grow_dir = (grow_dir + Vector3(0.0, 0.55, 0.0)).normalized()
			var tip_end: Vector3 = p_end + grow_dir * 0.34 + perp * (0.12 * bow_sign) + Vector3(0.0, 0.0, 0.06)
			var tip_mid: Vector3 = (p_end + tip_end) * 0.5 + Vector3(0.0, 0.06, 0.03)
			var twig_m: ArrayMesh = _build_curved_branch_mesh(
				"tip_%s_%d_%d" % [theme_id, c.x, c.y],
				[p_end, tip_mid, tip_end],
				[r_end, r_end * 0.62, 0.025],
				8
			)
			_add_mesh(root, twig_m, bark_mat, Vector3.ZERO)

			var sprig := _build_foliage_cluster(leaf_lg, leaf_sm, berry_mesh, leaf_mat_a, leaf_mat_b, accent_mat_a, accent_mat_b, seed_v)
			sprig.position = tip_end
			root.add_child(sprig)
			animated.append(sprig)
		elif seed_v % 3 == 0:
			# Subtle side bud sprig along upper forks without crowding the branch
			var fork_sprig := _build_foliage_cluster(leaf_sm, leaf_sm, berry_mesh, leaf_mat_b, leaf_mat_a, accent_mat_b, accent_mat_a, seed_v + 5)
			fork_sprig.position = p_end + Vector3(0.14 * bow_sign, 0.12, 0.08)
			fork_sprig.scale = Vector3.ONE * 0.78
			root.add_child(fork_sprig)
			animated.append(fork_sprig)

	return {"root": root, "animated_nodes": animated}


## Builds living thematic 3D board frames (vine leaves, choco drips, or soft pastel cloud bank).
## Returns {"root": Node3D, "animated_nodes": Array[Node3D]}.
func build_board_border_decor(theme_id: String, cols: int, rows: int, cell_size: float) -> Dictionary:
	var root := Node3D.new()
	var animated: Array[Node3D] = []
	var w: float = float(cols) * cell_size + 0.46
	var h: float = float(rows) * cell_size + 0.46
	var half_w: float = w * 0.5 + 0.10
	var half_h: float = h * 0.5 + 0.10

	match theme_id:
		"cotton_clouds":
			# Continuous overlapping pastel translucent cloud billows framing the whole board softly
			var cloud_mat_a: Material = _get_cloud_shader_mat(
				"bframe_cloud_a",
				Color(0.93, 0.85, 0.98, 1.0),
				Color(0.60, 0.44, 0.74, 1.0),
				Color(0.98, 0.88, 0.96, 1.0),
				0.72,
				0.08
			)
			var cloud_mat_b: Material = _get_cloud_shader_mat(
				"bframe_cloud_b",
				Color(0.98, 0.86, 0.92, 1.0),
				Color(0.68, 0.46, 0.68, 1.0),
				Color(1.0, 0.90, 0.94, 1.0),
				0.68,
				0.08
			)
			var star_mat: StandardMaterial3D = _get_mat("bframe_cloud_star", Color(0.95, 0.80, 0.42), 0.24, 0.28)
			var lobe_sm: ArrayMesh = _get_sculpted_cloud_lobe_mesh("bf_cloud_lobe_sm", 0.34)
			var lobe_lg: ArrayMesh = _get_sculpted_cloud_lobe_mesh("bf_cloud_lobe_lg", 0.44)
			var star_mesh: SphereMesh = _get_sphere("bf_star_pearl", 0.08, 0.14)

			var step_x: float = cell_size * 0.42
			var count_x: int = maxi(int(round((half_w * 2.0) / step_x)), 10)
			for i: int in range(count_x + 1):
				var t: float = float(i) / float(count_x)
				var px: float = lerpf(-half_w, half_w, t)
				var jx: float = sin(float(i) * 1.9) * 0.08
				var jy: float = cos(float(i) * 2.3) * 0.07
				var mat_u: Material = cloud_mat_a if (i % 2 == 0) else cloud_mat_b
				var mesh_u: ArrayMesh = lobe_lg if (i % 3 == 0) else lobe_sm
				var top_p := _add_mesh(root, mesh_u, mat_u, Vector3(px + jx, half_h + 0.08 + jy, -0.30), Vector3(1.15, 0.86, 0.85), Vector3(0, 0, sin(float(i)) * 14.0))
				var bot_p := _add_mesh(root, mesh_u, mat_u, Vector3(px - jx, -half_h - 0.08 - jy, -0.30), Vector3(1.15, 0.86, 0.85), Vector3(0, 0, cos(float(i)) * 14.0))
				animated.append(top_p)
				animated.append(bot_p)
				if i % 5 == 2:
					_add_mesh(root, star_mesh, star_mat, Vector3(px, half_h + 0.16, -0.10))

			var step_y: float = cell_size * 0.42
			var count_y: int = maxi(int(round((half_h * 2.0) / step_y)), 10)
			for j: int in range(1, count_y):
				var t: float = float(j) / float(count_y)
				var py: float = lerpf(-half_h, half_h, t)
				var jx: float = cos(float(j) * 2.1) * 0.07
				var mat_u: Material = cloud_mat_b if (j % 2 == 0) else cloud_mat_a
				var mesh_u: ArrayMesh = lobe_lg if (j % 3 == 0) else lobe_sm
				var left_p := _add_mesh(root, mesh_u, mat_u, Vector3(-half_w - 0.08 + jx, py, -0.30), Vector3(0.86, 1.15, 0.85), Vector3(0, 0, 90.0 + sin(float(j)) * 12.0))
				var right_p := _add_mesh(root, mesh_u, mat_u, Vector3(half_w + 0.08 - jx, py, -0.30), Vector3(0.86, 1.15, 0.85), Vector3(0, 0, 90.0 + cos(float(j)) * 12.0))
				animated.append(left_p)
				animated.append(right_p)

		"choco_soda":
			var bar_mat: StandardMaterial3D = _get_mat("bframe_choco", Color(0.34, 0.16, 0.09), 0.26, 0.08)
			var gold_mat: StandardMaterial3D = _get_mat("bframe_caramel", Color(0.86, 0.58, 0.22), 0.20, 0.42)
			var glaze_mat: Material = _get_choco_shader_mat("bframe_glaze", 0.0)
			var pink_sprink: StandardMaterial3D = _get_mat("bf_sp_pink", Color(0.90, 0.34, 0.56), 0.24, 0.0)
			var mint_sprink: StandardMaterial3D = _get_mat("bf_sp_mint", Color(0.28, 0.82, 0.62), 0.24, 0.0)

			var h_rail: BoxMesh = _get_box("rail_h_%d" % cols, Vector3(w + 0.26, 0.24, 0.28))
			var v_rail: BoxMesh = _get_box("rail_v_%d" % rows, Vector3(0.24, h + 0.26, 0.28))
			_add_mesh(root, h_rail, bar_mat, Vector3(0.0, half_h, -0.44))
			_add_mesh(root, h_rail, bar_mat, Vector3(0.0, -half_h, -0.44))
			_add_mesh(root, v_rail, bar_mat, Vector3(-half_w, 0.0, -0.44))
			_add_mesh(root, v_rail, bar_mat, Vector3(half_w, 0.0, -0.44))

			var pip_mesh: BoxMesh = _get_box("bf_choco_pip", Vector3(cell_size * 0.68, 0.18, 0.16))
			var drip_cap: ArrayMesh = _get_sculpted_choco_drape_mesh("bf_drip_drape", 0.22)
			var spr_mesh: BoxMesh = _get_box("bf_sprinkle", Vector3(0.11, 0.04, 0.04))
			for c: int in range(cols):
				var px: float = -((float(cols - 1) * cell_size) * 0.5) + float(c) * cell_size
				_add_mesh(root, pip_mesh, bar_mat, Vector3(px, half_h + 0.02, -0.30))
				_add_mesh(root, pip_mesh, bar_mat, Vector3(px, -half_h - 0.02, -0.30))
				_add_mesh(root, spr_mesh, pink_sprink if c % 2 == 0 else mint_sprink, Vector3(px, half_h + 0.04, -0.18), Vector3.ONE, Vector3(0, 0, 24.0 if c % 2 == 0 else -28.0))
				if c % 2 == 0:
					var drip := _add_mesh(root, drip_cap, glaze_mat, Vector3(px + 0.14, half_h - 0.12, -0.22), Vector3(0.65, 0.85, 0.65))
					animated.append(drip)

			var stud_mesh: SphereMesh = _get_sphere("bf_stud", 0.21, 0.34)
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var st := _add_mesh(root, stud_mesh, gold_mat, Vector3(sx * half_w, sy * half_h, -0.26))
					animated.append(st)

		_:
			# Frutalandia: Organic bark-shader vines wrapping the edges with sculpted pointed leaves & berries
			var vine_mat: Material = _get_bark_shader_mat(false)
			var leaf_mat_a: StandardMaterial3D = _get_mat("bframe_leaf_a", Color(0.20, 0.62, 0.28), 0.34, 0.03)
			var leaf_mat_b: StandardMaterial3D = _get_mat("bframe_leaf_b", Color(0.34, 0.72, 0.32), 0.32, 0.03)
			var berry_mat: StandardMaterial3D = _get_mat("bframe_berry", Color(0.88, 0.22, 0.34), 0.20, 0.04)

			var h_vine_pts: Array[Vector3] = [Vector3(-half_w, 0.0, -0.40), Vector3(-half_w * 0.35, 0.04, -0.38), Vector3(half_w * 0.35, -0.04, -0.38), Vector3(half_w, 0.0, -0.40)]
			var v_vine_pts: Array[Vector3] = [Vector3(0.0, -half_h, -0.40), Vector3(0.04, -half_h * 0.35, -0.38), Vector3(-0.04, half_h * 0.35, -0.38), Vector3(0.0, half_h, -0.40)]
			var h_vine: ArrayMesh = _build_curved_branch_mesh("bf_vine_h_%d" % cols, h_vine_pts, [0.14, 0.12, 0.12, 0.14], 8)
			var v_vine: ArrayMesh = _build_curved_branch_mesh("bf_vine_v_%d" % rows, v_vine_pts, [0.14, 0.12, 0.12, 0.14], 8)
			_add_mesh(root, h_vine, vine_mat, Vector3(0.0, half_h, 0.0))
			_add_mesh(root, h_vine, vine_mat, Vector3(0.0, -half_h, 0.0))
			_add_mesh(root, v_vine, vine_mat, Vector3(-half_w, 0.0, 0.0))
			_add_mesh(root, v_vine, vine_mat, Vector3(half_w, 0.0, 0.0))

			var leaf_mesh: ArrayMesh = _get_sculpted_leaf_mesh("bf_sculpt_leaf", 0.34, 0.17, 0.06)
			var berry_mesh: SphereMesh = _get_sphere("bf_berry", 0.095, 0.17)
			for c: int in range(cols):
				var px: float = -((float(cols - 1) * cell_size) * 0.5) + float(c) * cell_size
				var leaf_t := _add_mesh(root, leaf_mesh, leaf_mat_a if c % 2 == 0 else leaf_mat_b, Vector3(px - 0.14, half_h + 0.02, -0.26), Vector3.ONE, Vector3(12.0, -18.0, 22.0 if c % 2 == 0 else 155.0))
				var leaf_b := _add_mesh(root, leaf_mesh, leaf_mat_b if c % 2 == 0 else leaf_mat_a, Vector3(px - 0.14, -half_h - 0.02, -0.26), Vector3.ONE, Vector3(-12.0, -18.0, -22.0 if c % 2 == 0 else -155.0))
				animated.append(leaf_t)
				animated.append(leaf_b)
				if c % 2 == 1:
					_add_mesh(root, berry_mesh, berry_mat, Vector3(px + 0.16, half_h + 0.04, -0.20))
					_add_mesh(root, berry_mesh, berry_mat, Vector3(px - 0.16, -half_h - 0.04, -0.20))

			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var corner_sprig := _build_foliage_cluster(leaf_mesh, leaf_mesh, berry_mesh, leaf_mat_a, leaf_mat_b, berry_mat, berry_mat, int((sx + 2.0) * 3.0 + sy))
					corner_sprig.position = Vector3(sx * half_w, sy * half_h, -0.24)
					corner_sprig.scale = Vector3.ONE * 0.85
					root.add_child(corner_sprig)
					animated.append(corner_sprig)

	return {"root": root, "animated_nodes": animated}


## Builds a sculpted 3D themed destructible blocker coating over a cell (HP 1 or 2).
func build_blocker_overlay(theme_id: String, hp: int) -> Node3D:
	var root := Node3D.new()
	var layers: int = clampi(hp, 1, 2)
	var crack_val: float = 0.0 if layers >= 2 else 1.0

	match theme_id:
		"choco_soda":
			var choco_mat: Material = _get_choco_shader_mat("blk_choco_%d" % layers, crack_val)
			_add_mesh(root, _get_sculpted_choco_drape_mesh("blk_choco_drape", 0.50), choco_mat, Vector3(0.0, 0.06, 0.04))
			if layers >= 2:
				var caramel_mat: StandardMaterial3D = _get_mat("blk_choco_caramel_ring", Color(0.90, 0.62, 0.22), 0.16, 0.28)
				_add_mesh(root, _get_torus("blk_choco_ring", 0.075, 0.34), caramel_mat, Vector3(0.0, 0.18, 0.16), Vector3.ONE, Vector3(72.0, 12.0, 0.0))

		"cotton_clouds":
			var cloud_wrap: Material = _get_cloud_shader_mat(
				"blk_cloud_%d" % layers,
				Color(0.96, 0.88, 1.0, 1.0),
				Color(0.70, 0.52, 0.84, 1.0),
				Color(1.0, 0.88, 0.96, 1.0),
				0.64 if layers >= 2 else 0.44,
				0.06
			)
			var lobe_sm: ArrayMesh = _get_sculpted_cloud_lobe_mesh("blk_cloud_lobe_sm", 0.26)
			var offsets: Array[Vector3] = [
				Vector3(-0.20, 0.14, 0.18),
				Vector3(0.20, 0.14, 0.18),
				Vector3(0.0, -0.18, 0.22),
				Vector3(0.0, 0.04, 0.12),
			]
			for i: int in range(offsets.size()):
				_add_mesh(root, lobe_sm, cloud_wrap, offsets[i], Vector3.ONE * (0.88 if i == 3 else 1.0), Vector3(0, float(i) * 40.0, float(i) * 18.0))
			if layers >= 2:
				var ribbon_mat: StandardMaterial3D = _get_mat("blk_cloud_ribbon", Color(0.90, 0.52, 0.72), 0.34, 0.04)
				_add_mesh(root, _get_torus("blk_cloud_ring", 0.065, 0.37), ribbon_mat, Vector3(0.0, 0.0, 0.10), Vector3.ONE, Vector3(20.0, 15.0, 0.0))

		_:
			# Frutalandia: Sculpted chamfered crystal ice prism with animated reflection & frost veins
			var ice_mat: Material = _get_ice_shader_mat("blk_ice_mat_%d" % layers, 0.58 if layers >= 2 else 0.42, crack_val)
			_add_mesh(root, _get_sculpted_ice_mesh("blk_ice_crystal"), ice_mat, Vector3(0.0, 0.0, 0.04))
			if layers >= 2:
				var spire_mesh: ArrayMesh = _get_sculpted_ice_mesh("blk_ice_spire_sm")
				_add_mesh(root, spire_mesh, ice_mat, Vector3(-0.28, 0.26, 0.26), Vector3(0.32, 0.46, 0.32), Vector3(24.0, 30.0, 32.0))
				_add_mesh(root, spire_mesh, ice_mat, Vector3(0.28, -0.26, 0.26), Vector3(0.30, 0.44, 0.30), Vector3(-22.0, -34.0, -28.0))

	return root


## Returns lightweight cached mesh & material for 3D blocker break/melt/poof VFX.
func get_vfx_shard_mesh_and_mat(theme_id: String) -> Dictionary:
	match theme_id:
		"choco_soda":
			return {
				"mesh": _get_sphere("vfx_choco_drop", 0.11, 0.22),
				"mat": _get_mat("vfx_choco_mat", Color(0.26, 0.12, 0.06), 0.14, 0.08),
			}
		"cotton_clouds":
			return {
				"mesh": _get_sculpted_cloud_lobe_mesh("vfx_cloud_puff", 0.14),
				"mat": _get_alpha_mat("vfx_cloud_mat", Color(0.86, 0.72, 0.94, 0.76), 0.55, 0.0),
			}
		_:
			return {
				"mesh": _get_sculpted_ice_mesh("vfx_ice_shard"),
				"mat": _get_alpha_mat("vfx_ice_mat", Color(0.72, 0.95, 1.0, 0.78), 0.08, 0.15),
			}


## Builds a lightweight selection ring MeshInstance3D using shared mesh/material.
func build_selection_ring() -> MeshInstance3D:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.41
		_ring_mesh.outer_radius = 0.49
		_ring_mesh.rings = 18
		_ring_mesh.ring_segments = 8
	if _ring_mat == null:
		_ring_mat = StandardMaterial3D.new()
		_ring_mat.albedo_color = Color(0.98, 0.90, 0.42, 1.0)
		_ring_mat.emission_enabled = true
		_ring_mat.emission = Color(0.95, 0.85, 0.35, 1.0)
		_ring_mat.emission_energy_multiplier = 0.95
		_ring_mat.roughness = 0.25

	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_mat
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring.position = Vector3(0.0, 0.0, -0.22)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## Builds a glowing smart-hint / tutorial ring MeshInstance3D using shared mesh/material.
func build_hint_ring() -> MeshInstance3D:
	if _hint_mesh == null:
		_hint_mesh = TorusMesh.new()
		_hint_mesh.inner_radius = 0.42
		_hint_mesh.outer_radius = 0.52
		_hint_mesh.rings = 20
		_hint_mesh.ring_segments = 8
	if _hint_mat == null:
		_hint_mat = StandardMaterial3D.new()
		_hint_mat.albedo_color = Color(0.55, 0.96, 0.88, 1.0)
		_hint_mat.emission_enabled = true
		_hint_mat.emission = Color(0.45, 0.98, 0.85, 1.0)
		_hint_mat.emission_energy_multiplier = 1.45
		_hint_mat.roughness = 0.18

	var ring := MeshInstance3D.new()
	ring.mesh = _hint_mesh
	ring.material_override = _hint_mat
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring.position = Vector3(0.0, 0.0, 0.28)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


# ---------------------------------------------------------------------------
# Organic Foliage & Pastel Cloud Cluster Assemblers
# ---------------------------------------------------------------------------
func _build_foliage_cluster(
	leaf_lg: ArrayMesh,
	leaf_sm: ArrayMesh,
	berry_mesh: Mesh,
	leaf_mat_a: Material,
	leaf_mat_b: Material,
	berry_mat_a: Material,
	berry_mat_b: Material,
	seed_val: int
) -> Node3D:
	var sprig := Node3D.new()
	var leaf_angles: Array[Vector3] = [
		Vector3(14.0, 12.0, 26.0),
		Vector3(-12.0, 152.0, 24.0),
		Vector3(18.0, -82.0, 30.0),
		Vector3(-16.0, 86.0, 22.0),
		Vector3(24.0, -32.0, 48.0),
	]
	for k: int in range(leaf_angles.size()):
		var lm: Mesh = leaf_lg if (k < 3) else leaf_sm
		var mat_l: Material = leaf_mat_a if ((k + seed_val) % 2 == 0) else leaf_mat_b
		_add_mesh(sprig, lm, mat_l, Vector3(0.0, 0.02 * float(k % 2), 0.02), Vector3.ONE, leaf_angles[k], k == 0)

	_add_mesh(sprig, berry_mesh, berry_mat_a, Vector3(0.11, 0.11, 0.16))
	_add_mesh(sprig, berry_mesh, berry_mat_b, Vector3(-0.10, -0.06, 0.15), Vector3.ONE * 0.85)
	return sprig


func _build_cloud_cluster(
	root: Node3D,
	animated: Array[Node3D],
	cells: Array[Vector2i],
	cell_positions: Array[Vector3],
	pos_map: Dictionary
) -> Dictionary:
	var cloud_a: Material = _get_cloud_shader_mat(
		"obs_cloud_a",
		Color(0.95, 0.88, 0.99, 1.0),
		Color(0.66, 0.50, 0.80, 1.0),
		Color(1.0, 0.90, 0.96, 1.0),
		0.76,
		0.08
	)
	var cloud_b: Material = _get_cloud_shader_mat(
		"obs_cloud_b",
		Color(0.98, 0.88, 0.94, 1.0),
		Color(0.72, 0.52, 0.76, 1.0),
		Color(1.0, 0.92, 0.96, 1.0),
		0.72,
		0.08
	)
	var star_mat: StandardMaterial3D = _get_mat("obs_cloud_star", Color(0.94, 0.78, 0.42), 0.26, 0.25)
	var lobe_lg: ArrayMesh = _get_sculpted_cloud_lobe_mesh("obs_cloud_lobe_lg", 0.46)
	var lobe_sm: ArrayMesh = _get_sculpted_cloud_lobe_mesh("obs_cloud_lobe_sm", 0.30)

	for i: int in range(cells.size()):
		var p: Vector3 = cell_positions[i]
		var billow := Node3D.new()
		billow.position = p + Vector3(0.0, 0.0, -0.02)
		root.add_child(billow)
		var rot_y: float = float((cells[i].x * 37 + cells[i].y * 53) % 180)
		_add_mesh(billow, lobe_lg, cloud_a if (i % 2 == 0) else cloud_b, Vector3.ZERO, Vector3(1.12, 0.92, 0.92), Vector3(8.0, rot_y, 0.0))
		_add_mesh(billow, lobe_sm, cloud_b if (i % 2 == 0) else cloud_a, Vector3(0.20, 0.14, 0.12), Vector3.ONE, Vector3(-6.0, rot_y + 45.0, 12.0))
		_add_mesh(billow, lobe_sm, cloud_a, Vector3(-0.18, -0.10, 0.10), Vector3.ONE * 0.88, Vector3(5.0, rot_y - 35.0, -10.0))
		if i % 3 == 0:
			_add_mesh(billow, _get_sphere("obs_berry", 0.072, 0.13), star_mat, Vector3(0.02, 0.28, 0.20))
		animated.append(billow)

	for i: int in range(cells.size()):
		var c: Vector2i = cells[i]
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var nb: Vector2i = c + dir
			if pos_map.has(nb):
				var mid: Vector3 = (cell_positions[i] + (pos_map[nb] as Vector3)) * 0.5
				var bridge := _add_mesh(root, lobe_lg, cloud_a, mid + Vector3(0.0, 0.04, 0.02), Vector3(0.95, 0.86, 0.86), Vector3(0.0, float(i) * 28.0, 0.0))
				animated.append(bridge)

	return {"root": root, "animated_nodes": animated}


# ---------------------------------------------------------------------------
# Procedural SurfaceTool 3D Meshes (Leaves, Curved Branches, Ice, Choco, Cloud)
# ---------------------------------------------------------------------------
func _build_curved_branch_mesh(key: String, ctrl_pts: Array[Vector3], ctrl_rads: Array[float], radial_segs: int = 10) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh

	# Subdivide control points smoothly via piecewise quadratic midpoint curve
	var dense_pts: Array[Vector3] = []
	var dense_rads: Array[float] = []
	var steps_per_seg: int = 4
	if ctrl_pts.size() >= 3:
		var p0: Vector3 = ctrl_pts[0]
		var p1: Vector3 = ctrl_pts[1]
		var p2: Vector3 = ctrl_pts[2]
		var total_steps: int = (ctrl_pts.size() - 1) * steps_per_seg
		for i: int in range(total_steps + 1):
			var u: float = float(i) / float(total_steps)
			var pt: Vector3
			if ctrl_pts.size() == 3:
				pt = (1.0 - u) * (1.0 - u) * p0 + 2.0 * (1.0 - u) * u * p1 + u * u * p2
			else:
				pt = _sample_polyline(ctrl_pts, u)
			dense_pts.append(pt)
			dense_rads.append(_sample_float_array(ctrl_rads, u))
	else:
		dense_pts = ctrl_pts
		dense_rads = ctrl_rads

	var mesh: ArrayMesh = _sweep_tube_mesh(dense_pts, dense_rads, radial_segs)
	_meshes[key] = mesh
	return mesh


func _sample_polyline(pts: Array[Vector3], t: float) -> Vector3:
	var n: int = pts.size()
	var scaled: float = clampf(t, 0.0, 1.0) * float(n - 1)
	var idx: int = mini(int(floor(scaled)), n - 2)
	var frac: float = scaled - float(idx)
	var p_a: Vector3 = pts[maxi(idx - 1, 0)]
	var p_b: Vector3 = pts[idx]
	var p_c: Vector3 = pts[idx + 1]
	var p_d: Vector3 = pts[mini(idx + 2, n - 1)]
	var t2: float = frac * frac
	var t3: float = t2 * frac
	return 0.5 * (
		(2.0 * p_b)
		+ (-p_a + p_c) * frac
		+ (2.0 * p_a - 5.0 * p_b + 4.0 * p_c - p_d) * t2
		+ (-p_a + 3.0 * p_b - 3.0 * p_c + p_d) * t3
	)


func _sample_float_array(vals: Array[float], t: float) -> float:
	var n: int = vals.size()
	if n == 0:
		return 0.1
	if n == 1:
		return vals[0]
	var scaled: float = clampf(t, 0.0, 1.0) * float(n - 1)
	var idx: int = mini(int(floor(scaled)), n - 2)
	return lerpf(vals[idx], vals[idx + 1], scaled - float(idx))


func _sweep_tube_mesh(pts: Array[Vector3], rads: Array[float], segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)

	var ring_count: int = pts.size()
	if ring_count < 2:
		return st.commit()

	var t0: Vector3 = (pts[1] - pts[0]).normalized()
	var b_vec: Vector3 = Vector3.BACK if absf(t0.dot(Vector3.BACK)) < 0.92 else Vector3.RIGHT
	b_vec = (b_vec - t0 * b_vec.dot(t0)).normalized()

	var ring_verts: Array = []
	for i: int in range(ring_count):
		var tan_v: Vector3
		if i == 0:
			tan_v = (pts[1] - pts[0]).normalized()
		elif i == ring_count - 1:
			tan_v = (pts[i] - pts[i - 1]).normalized()
		else:
			tan_v = (pts[i + 1] - pts[i - 1]).normalized()
		if tan_v.length_squared() < 0.0001:
			tan_v = Vector3.UP

		b_vec = (b_vec - tan_v * b_vec.dot(tan_v))
		if b_vec.length_squared() < 0.0001:
			b_vec = Vector3.RIGHT.cross(tan_v)
		b_vec = b_vec.normalized()
		var n_vec: Vector3 = tan_v.cross(b_vec).normalized()
		var rad: float = rads[i]

		var ring_start: int = i * segs
		for k: int in range(segs):
			var ang: float = TAU * float(k) / float(segs)
			var offset: Vector3 = (b_vec * cos(ang) + n_vec * sin(ang)) * rad
			st.add_vertex(pts[i] + offset)
		ring_verts.append(ring_start)

	# Connect tube sides (Godot clockwise front-face winding)
	for i: int in range(ring_count - 1):
		var r0: int = int(ring_verts[i])
		var r1: int = int(ring_verts[i + 1])
		for k: int in range(segs):
			var kn: int = (k + 1) % segs
			st.add_index(r0 + k)
			st.add_index(r1 + k)
			st.add_index(r1 + kn)

			st.add_index(r0 + k)
			st.add_index(r1 + kn)
			st.add_index(r0 + kn)

	# Close start and end caps cleanly
	var cap_start_idx: int = ring_count * segs
	st.add_vertex(pts[0])
	var cap_end_idx: int = cap_start_idx + 1
	st.add_vertex(pts[ring_count - 1])
	var r_last: int = int(ring_verts[ring_count - 1])
	for k: int in range(segs):
		var kn: int = (k + 1) % segs
		st.add_index(cap_start_idx)
		st.add_index(kn)
		st.add_index(k)

		st.add_index(cap_end_idx)
		st.add_index(r_last + k)
		st.add_index(r_last + kn)

	st.generate_normals()
	return st.commit()


func _get_sculpted_leaf_mesh(key: String, length: float, width: float, arch: float) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)

	# Closed 4-vertex-per-ring 3D pointed almond leaf extending +X from 0 to length
	var slices: int = 6
	st.add_vertex(Vector3(0.0, 0.0, 0.0)) # index 0: stem base

	for s: int in range(1, slices):
		var t: float = float(s) / float(slices)
		var x: float = length * t
		var half_w: float = width * 0.5 * sin(t * PI) * (1.0 - 0.14 * t)
		var y_base: float = sin(t * PI) * arch
		var thick: float = 0.022 * sin(t * PI)
		var cup: float = width * 0.08 * sin(t * PI)

		st.add_vertex(Vector3(x, y_base + thick * 0.35, 0.0))        # top central vein
		st.add_vertex(Vector3(x, y_base + cup, half_w))              # +Z side blade
		st.add_vertex(Vector3(x, y_base - thick, 0.0))               # underside ridge
		st.add_vertex(Vector3(x, y_base + cup, -half_w))             # -Z side blade

	var tip_idx: int = 1 + (slices - 1) * 4
	st.add_vertex(Vector3(length, -arch * 0.12, 0.0))

	# Cap base (0) to first ring (indices 1..4)
	for k: int in range(4):
		var kn: int = (k + 1) % 4
		st.add_index(0)
		st.add_index(1 + k)
		st.add_index(1 + kn)

	# Connect middle rings
	for s: int in range(slices - 2):
		var r0: int = 1 + s * 4
		var r1: int = 1 + (s + 1) * 4
		for k: int in range(4):
			var kn: int = (k + 1) % 4
			st.add_index(r0 + k)
			st.add_index(r1 + k)
			st.add_index(r1 + kn)

			st.add_index(r0 + k)
			st.add_index(r1 + kn)
			st.add_index(r0 + kn)

	# Cap last ring to tip_idx
	var r_end: int = 1 + (slices - 2) * 4
	for k: int in range(4):
		var kn: int = (k + 1) % 4
		st.add_index(tip_idx)
		st.add_index(r_end + kn)
		st.add_index(r_end + k)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_meshes[key] = mesh
	return mesh


func _get_sculpted_ice_mesh(key: String) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh

	# Chamfered octagonal faceted crystal ice block (~0.88 x 0.88 x 0.78)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs: int = 8
	var ring_z: Array[float] = [-0.36, -0.24, 0.24, 0.36]
	var ring_r: Array[float] = [0.34, 0.45, 0.44, 0.32]

	for i: int in range(ring_z.size()):
		for k: int in range(segs):
			var ang: float = (TAU * float(k) / float(segs)) + (PI / 8.0)
			var sq_warp: float = 1.0 + 0.08 * cos(ang * 4.0)
			var rx: float = cos(ang) * ring_r[i] * sq_warp
			var ry: float = sin(ang) * ring_r[i] * sq_warp
			st.add_vertex(Vector3(rx, ry, ring_z[i]))

	var back_c: int = ring_z.size() * segs
	st.add_vertex(Vector3(0.0, 0.0, -0.40))
	var front_c: int = back_c + 1
	st.add_vertex(Vector3(0.0, 0.0, 0.40))

	for i: int in range(ring_z.size() - 1):
		var r0: int = i * segs
		var r1: int = (i + 1) * segs
		for k: int in range(segs):
			var kn: int = (k + 1) % segs
			st.add_index(r0 + k)
			st.add_index(r1 + k)
			st.add_index(r1 + kn)

			st.add_index(r0 + k)
			st.add_index(r1 + kn)
			st.add_index(r0 + kn)

	var r_front: int = (ring_z.size() - 1) * segs
	for k: int in range(segs):
		var kn: int = (k + 1) % segs
		st.add_index(back_c)
		st.add_index(k)
		st.add_index(kn)

		st.add_index(front_c)
		st.add_index(r_front + kn)
		st.add_index(r_front + k)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_meshes[key] = mesh
	return mesh


func _get_sculpted_choco_drape_mesh(key: String, radius: float) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)

	var segs: int = 18
	var lat_rings: int = 6
	var pts: Array[Vector3] = []
	var rads: Array[float] = []
	for j: int in range(lat_rings):
		var t: float = float(j) / float(lat_rings - 1)
		pts.append(Vector3(0.0, lerpf(-radius * 0.55, radius * 0.55, t), 0.0))
		rads.append(radius * sin(lerpf(0.18, 0.92, t) * PI) * 0.96)

	var row_starts: Array = []
	for j: int in range(lat_rings):
		var start_idx: int = j * segs
		row_starts.append(start_idx)
		var base_y: float = pts[j].y
		var rad: float = rads[j]
		var skirt_w: float = maxf(0.0, 1.0 - float(j) / 3.0)
		for k: int in range(segs):
			var ang: float = TAU * float(k) / float(segs)
			var drip_y: float = (sin(ang * 5.0) * 0.14 + cos(ang * 3.0) * 0.08) * radius * skirt_w
			var vx: float = cos(ang) * rad
			var vz: float = sin(ang) * rad * 0.90 + 0.08
			st.add_vertex(Vector3(vx, base_y - drip_y, vz))

	for j: int in range(lat_rings - 1):
		var r0: int = int(row_starts[j])
		var r1: int = int(row_starts[j + 1])
		for k: int in range(segs):
			var kn: int = (k + 1) % segs
			st.add_index(r0 + k)
			st.add_index(r1 + kn)
			st.add_index(r1 + k)

			st.add_index(r0 + k)
			st.add_index(r0 + kn)
			st.add_index(r1 + kn)

	var bot_c: int = lat_rings * segs
	st.add_vertex(Vector3(0.0, -radius * 0.62, 0.04))
	var top_c: int = bot_c + 1
	st.add_vertex(Vector3(0.0, radius * 0.64, 0.04))
	var r_top: int = int(row_starts[lat_rings - 1])
	for k: int in range(segs):
		var kn: int = (k + 1) % segs
		st.add_index(bot_c)
		st.add_index(kn)
		st.add_index(k)

		st.add_index(top_c)
		st.add_index(r_top + k)
		st.add_index(r_top + kn)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_meshes[key] = mesh
	return mesh


func _get_sculpted_cloud_lobe_mesh(key: String, radius: float) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)

	var segs: int = 16
	var rings: int = 8
	for j: int in range(1, rings):
		var phi: float = PI * float(j) / float(rings)
		var sin_p: float = sin(phi)
		var cos_p: float = cos(phi)
		for k: int in range(segs):
			var theta: float = TAU * float(k) / float(segs)
			var lump: float = 1.0 + 0.14 * sin(3.0 * theta) * sin(2.0 * phi) + 0.10 * cos(2.0 * theta + phi)
			var rx: float = radius * 1.06 * sin_p * cos(theta) * lump
			var ry: float = radius * 0.78 * cos_p * lump
			var rz: float = radius * 0.90 * sin_p * sin(theta) * lump
			st.add_vertex(Vector3(rx, ry, rz))

	var top_idx: int = (rings - 1) * segs
	st.add_vertex(Vector3(0.0, radius * 0.78, 0.0))
	var bot_idx: int = top_idx + 1
	st.add_vertex(Vector3(0.0, -radius * 0.78, 0.0))

	for k: int in range(segs):
		var kn: int = (k + 1) % segs
		st.add_index(top_idx)
		st.add_index(k)
		st.add_index(kn)

	for j: int in range(rings - 2):
		var r0: int = j * segs
		var r1: int = (j + 1) * segs
		for k: int in range(segs):
			var kn: int = (k + 1) % segs
			st.add_index(r0 + k)
			st.add_index(r1 + k)
			st.add_index(r1 + kn)

			st.add_index(r0 + k)
			st.add_index(r1 + kn)
			st.add_index(r0 + kn)

	var r_last: int = (rings - 2) * segs
	for k: int in range(segs):
		var kn: int = (k + 1) % segs
		st.add_index(bot_idx)
		st.add_index(r_last + kn)
		st.add_index(r_last + k)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_meshes[key] = mesh
	return mesh


# ---------------------------------------------------------------------------
# ShaderMaterial Helpers (Instance-Cached, Never Static)
# ---------------------------------------------------------------------------
func _load_shader(shader_path: String) -> Shader:
	if _shaders.has(shader_path):
		return _shaders[shader_path] as Shader
	var sh: Shader = load(shader_path) as Shader
	if sh != null:
		_shaders[shader_path] = sh
	return sh


func _get_bark_shader_mat(is_choco: bool) -> Material:
	var key: String = "bark_choco" if is_choco else "bark_fruit"
	if _shader_materials.has(key):
		return _shader_materials[key] as Material
	var sh: Shader = _load_shader("res://assets/shaders/bark_organic.gdshader")
	if sh == null:
		return _get_mat(key, Color(0.32, 0.16, 0.09) if is_choco else Color(0.42, 0.25, 0.14), 0.45, 0.04)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	if is_choco:
		sm.set_shader_parameter("albedo_a", Color(0.38, 0.19, 0.10))
		sm.set_shader_parameter("albedo_b", Color(0.20, 0.09, 0.04))
		sm.set_shader_parameter("rim_color", Color(0.84, 0.56, 0.26))
		sm.set_shader_parameter("roughness_val", 0.34)
		sm.set_shader_parameter("metallic_val", 0.08)
	else:
		sm.set_shader_parameter("albedo_a", Color(0.46, 0.28, 0.16))
		sm.set_shader_parameter("albedo_b", Color(0.27, 0.15, 0.08))
		sm.set_shader_parameter("rim_color", Color(0.66, 0.72, 0.42))
		sm.set_shader_parameter("roughness_val", 0.54)
		sm.set_shader_parameter("metallic_val", 0.02)
	_shader_materials[key] = sm
	return sm


func _get_cloud_shader_mat(
	key: String,
	col_top: Color,
	col_bot: Color,
	glow_col: Color,
	core_alpha: float,
	edge_alpha: float
) -> Material:
	if _shader_materials.has(key):
		return _shader_materials[key] as Material
	var sh: Shader = _load_shader("res://assets/shaders/cloud_soft.gdshader")
	if sh == null:
		return _get_alpha_mat(key, col_top, 0.65, 0.0)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("color_top", col_top)
	sm.set_shader_parameter("color_bottom", col_bot)
	sm.set_shader_parameter("glow_color", glow_col)
	sm.set_shader_parameter("core_alpha", core_alpha)
	sm.set_shader_parameter("edge_alpha", edge_alpha)
	_shader_materials[key] = sm
	return sm


func _get_ice_shader_mat(key: String, base_alpha: float, crack_level: float) -> Material:
	if _shader_materials.has(key):
		return _shader_materials[key] as Material
	var sh: Shader = _load_shader("res://assets/shaders/blocker_ice.gdshader")
	if sh == null:
		return _get_alpha_mat(key, Color(0.58, 0.90, 0.99, base_alpha), 0.10, 0.12)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("ice_tint", Color(0.56, 0.88, 0.99))
	sm.set_shader_parameter("rim_tint", Color(0.95, 0.99, 1.0))
	sm.set_shader_parameter("base_alpha", base_alpha)
	sm.set_shader_parameter("crack_level", crack_level)
	_shader_materials[key] = sm
	return sm


func _get_choco_shader_mat(key: String, crack_level: float) -> Material:
	if _shader_materials.has(key):
		return _shader_materials[key] as Material
	var sh: Shader = _load_shader("res://assets/shaders/blocker_choco.gdshader")
	if sh == null:
		return _get_alpha_mat(key, Color(0.24, 0.11, 0.06, 0.90), 0.14, 0.08)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("crack_level", crack_level)
	_shader_materials[key] = sm
	return sm


# ---------------------------------------------------------------------------
# Theme 1: Fruits & Fruit Slimes (Frutalandia)
# ---------------------------------------------------------------------------
func _build_fruit(root: Node3D, idx: int) -> void:
	var leaf_mat: StandardMaterial3D = _get_mat("fruit_leaf", Color(0.18, 0.72, 0.28), 0.38, 0.0)
	var stem_mat: StandardMaterial3D = _get_mat("fruit_stem", Color(0.38, 0.22, 0.12), 0.65, 0.0)

	match idx:
		0: # Strawberry Slime Creature
			var berry_mat: StandardMaterial3D = _get_mat("fruit_strawberry", Color(0.90, 0.18, 0.30), 0.24, 0.04)
			_add_mesh(root, _get_sphere("slime_berry", 0.35, 0.66), berry_mat, Vector3(0, -0.05, 0), Vector3(1.06, 0.96, 1.0), Vector3.ZERO, true)
			_add_mesh(root, _get_cylinder("berry_calyx", 0.24, 0.05, 0.08, 6), leaf_mat, Vector3(0, 0.28, 0), Vector3.ONE, Vector3(0, 15.0, 0))
			_add_mesh(root, _get_cylinder("fruit_stem_sm", 0.04, 0.05, 0.14, 6), stem_mat, Vector3(0, 0.37, 0))
			_add_slime_eyes(root, 0.31, 0.02, 0.12)
		1: # Lemon
			var lemon_mat: StandardMaterial3D = _get_mat("fruit_lemon", Color(0.94, 0.79, 0.18), 0.24, 0.04)
			_add_mesh(root, _get_sphere("lemon_body", 0.31, 0.62), lemon_mat, Vector3.ZERO, Vector3(1.28, 0.92, 0.92), Vector3(0, 0, 18.0), true)
			_add_mesh(root, _get_sculpted_leaf_mesh("lemon_leaf_s", 0.26, 0.13, 0.04), leaf_mat, Vector3(0.08, 0.24, 0.04), Vector3.ONE, Vector3(10.0, 0.0, 26.0))
		2: # Green Apple Slime Creature
			var apple_mat: StandardMaterial3D = _get_mat("fruit_apple", Color(0.22, 0.78, 0.34), 0.22, 0.05)
			_add_mesh(root, _get_sphere("slime_apple", 0.36, 0.64), apple_mat, Vector3(0, -0.04, 0), Vector3(1.08, 0.92, 1.04), Vector3.ZERO, true)
			_add_mesh(root, _get_cylinder("apple_stem", 0.038, 0.045, 0.18, 6), stem_mat, Vector3(0, 0.32, 0), Vector3.ONE, Vector3(0, 0, -10.0))
			_add_mesh(root, _get_sculpted_leaf_mesh("apple_leaf_s", 0.25, 0.13, 0.04), leaf_mat, Vector3(0.04, 0.33, 0), Vector3.ONE, Vector3(14.0, 10.0, 22.0))
			_add_slime_eyes(root, 0.33, 0.02, 0.12)
		3: # Blueberry
			var blue_mat: StandardMaterial3D = _get_mat("fruit_blueberry", Color(0.18, 0.46, 0.92), 0.24, 0.05)
			var crown_mat: StandardMaterial3D = _get_mat("fruit_blueberry_crown", Color(0.11, 0.28, 0.66), 0.4, 0.0)
			_add_mesh(root, _get_sphere("blue_body", 0.36, 0.64), blue_mat, Vector3(0, -0.02, 0), Vector3(1.04, 0.90, 1.04), Vector3.ZERO, true)
			_add_mesh(root, _get_cylinder("blue_crown", 0.15, 0.10, 0.10, 6), crown_mat, Vector3(0, 0.29, 0))
			_add_mesh(root, _get_sculpted_leaf_mesh("blue_leaf_s", 0.22, 0.11, 0.04), leaf_mat, Vector3(0.06, 0.29, 0.03), Vector3.ONE, Vector3(8.0, 0.0, 22.0))
		4: # Grape Jelly Slime Creature
			var grape_mat: StandardMaterial3D = _get_mat("fruit_grape", Color(0.58, 0.22, 0.88), 0.22, 0.05)
			_add_mesh(root, _get_sphere("slime_grape_body", 0.33, 0.60), grape_mat, Vector3(0, -0.06, 0), Vector3(1.06, 0.94, 1.0), Vector3.ZERO, true)
			_add_mesh(root, _get_sphere("grape_top_l", 0.15, 0.28), grape_mat, Vector3(-0.15, 0.22, 0.02))
			_add_mesh(root, _get_sphere("grape_top_r", 0.15, 0.28), grape_mat, Vector3(0.15, 0.22, -0.02))
			_add_mesh(root, _get_cylinder("grape_stem", 0.04, 0.04, 0.14, 6), stem_mat, Vector3(0, 0.34, 0))
			_add_slime_eyes(root, 0.30, -0.02, 0.11)
		_: # Orange
			var orange_mat: StandardMaterial3D = _get_mat("fruit_orange", Color(0.94, 0.49, 0.14), 0.25, 0.04)
			_add_mesh(root, _get_sphere("orange_body", 0.36, 0.70), orange_mat, Vector3(0, -0.02, 0), Vector3(1.0, 0.96, 1.0), Vector3.ZERO, true)
			_add_mesh(root, _get_cylinder("orange_cap", 0.07, 0.07, 0.06, 6), leaf_mat, Vector3(0, 0.33, 0))
			_add_mesh(root, _get_sculpted_leaf_mesh("orange_leaf_s", 0.26, 0.14, 0.04), leaf_mat, Vector3(0.05, 0.33, 0), Vector3.ONE, Vector3(8.0, 15.0, 24.0))


# ---------------------------------------------------------------------------
# Theme 2: Chocolates, Sodas & Fizz Slimes (ChocoFizz)
# ---------------------------------------------------------------------------
func _build_choco_soda(root: Node3D, idx: int) -> void:
	var silver_mat: StandardMaterial3D = _get_mat("soda_silver", Color(0.80, 0.84, 0.89), 0.24, 0.80)
	var white_mat: StandardMaterial3D = _get_mat("soda_white", Color(0.94, 0.94, 0.96), 0.28, 0.0)

	match idx:
		0: # Chocolate Bar with Gold Foil Wrapper
			var choco_mat: StandardMaterial3D = _get_mat("choco_dark", Color(0.32, 0.15, 0.08), 0.28, 0.05)
			var gold_mat: StandardMaterial3D = _get_mat("choco_gold", Color(0.88, 0.67, 0.22), 0.24, 0.80)
			_add_mesh(root, _get_box("choco_slab", Vector3(0.54, 0.68, 0.20)), choco_mat, Vector3(0, 0.04, 0), Vector3.ONE, Vector3(8.0, 12.0, -8.0), true)
			for gx: float in [-0.12, 0.12]:
				for gy: float in [0.06, 0.24]:
					_add_mesh(root, _get_box("choco_pip", Vector3(0.18, 0.14, 0.07)), choco_mat, Vector3(gx, gy, 0.11), Vector3.ONE, Vector3(8.0, 12.0, -8.0))
			_add_mesh(root, _get_box("choco_foil", Vector3(0.58, 0.28, 0.24)), gold_mat, Vector3(0, -0.22, 0), Vector3.ONE, Vector3(8.0, 12.0, -8.0))
		1: # Cola Can
			var cola_mat: StandardMaterial3D = _get_mat("soda_cola", Color(0.84, 0.16, 0.22), 0.22, 0.30)
			_add_mesh(root, _get_cylinder("can_body", 0.27, 0.27, 0.66, 14), cola_mat, Vector3.ZERO, Vector3.ONE, Vector3(10.0, 0.0, 12.0), true)
			_add_mesh(root, _get_cylinder("can_band", 0.276, 0.276, 0.15, 14), white_mat, Vector3.ZERO, Vector3.ONE, Vector3(10.0, 0.0, 12.0))
			_add_mesh(root, _get_cylinder("can_rim", 0.25, 0.27, 0.06, 14), silver_mat, Vector3(-0.07, 0.33, 0.01), Vector3.ONE, Vector3(10.0, 0.0, 12.0))
			_add_mesh(root, _get_cylinder("can_rim_bot", 0.27, 0.24, 0.06, 14), silver_mat, Vector3(0.07, -0.33, -0.01), Vector3.ONE, Vector3(10.0, 0.0, 12.0))
		2: # Lime Soda Slime Creature
			var lime_mat: StandardMaterial3D = _get_mat("soda_lime", Color(0.18, 0.78, 0.42), 0.18, 0.08)
			_add_mesh(root, _get_sphere("slime_lime", 0.35, 0.62), lime_mat, Vector3(0, -0.05, 0), Vector3(1.06, 0.92, 1.0), Vector3.ZERO, true)
			_add_mesh(root, _get_sphere("fizz_bub_1", 0.10, 0.20), white_mat, Vector3(-0.12, 0.28, 0.02))
			_add_mesh(root, _get_sphere("fizz_bub_2", 0.13, 0.24), white_mat, Vector3(0.08, 0.31, -0.02))
			_add_slime_eyes(root, 0.31, -0.02, 0.12)
		3: # Berry Soda Bottle
			var berry_can_mat: StandardMaterial3D = _get_mat("soda_berry", Color(0.16, 0.50, 0.92), 0.20, 0.25)
			var cyan_mat: StandardMaterial3D = _get_mat("soda_cyan", Color(0.45, 0.84, 0.94), 0.24, 0.20)
			_add_mesh(root, _get_cylinder("bottle_body", 0.24, 0.26, 0.48, 14), berry_can_mat, Vector3(0, -0.10, 0), Vector3.ONE, Vector3(0, 0, -10.0), true)
			_add_mesh(root, _get_cylinder("bottle_label", 0.256, 0.256, 0.16, 14), cyan_mat, Vector3(0, -0.08, 0), Vector3.ONE, Vector3(0, 0, -10.0))
			_add_mesh(root, _get_cylinder("bottle_neck", 0.10, 0.22, 0.24, 14), berry_can_mat, Vector3(0.04, 0.22, 0), Vector3.ONE, Vector3(0, 0, -10.0))
			_add_mesh(root, _get_cylinder("bottle_cap", 0.11, 0.11, 0.10, 12), silver_mat, Vector3(0.07, 0.36, 0), Vector3.ONE, Vector3(0, 0, -10.0))
		4: # Caramel Truffle Slime Creature
			var milk_choco_mat: StandardMaterial3D = _get_mat("choco_milk", Color(0.52, 0.29, 0.16), 0.24, 0.05)
			var caramel_mat: StandardMaterial3D = _get_mat("choco_caramel", Color(0.88, 0.62, 0.22), 0.20, 0.12)
			var cup_mat: StandardMaterial3D = _get_mat("choco_cup", Color(0.55, 0.24, 0.80), 0.38, 0.15)
			_add_mesh(root, _get_cylinder("truffle_cup", 0.31, 0.22, 0.26, 12), cup_mat, Vector3(0, -0.18, 0))
			_add_mesh(root, _get_sphere("slime_truffle", 0.33, 0.56), milk_choco_mat, Vector3(0, 0.05, 0), Vector3(1.04, 0.94, 1.0), Vector3.ZERO, true)
			_add_mesh(root, _get_torus("truffle_drizzle", 0.13, 0.22), caramel_mat, Vector3(0, 0.27, 0))
			_add_slime_eyes(root, 0.30, 0.06, 0.11)
		_: # Orange Soda Cup with Straw
			var orange_cup_mat: StandardMaterial3D = _get_mat("soda_orange", Color(0.92, 0.48, 0.14), 0.24, 0.05)
			var straw_mat: StandardMaterial3D = _get_mat("soda_straw", Color(0.92, 0.26, 0.44), 0.26, 0.0)
			_add_mesh(root, _get_cylinder("scup_body", 0.29, 0.20, 0.52, 14), orange_cup_mat, Vector3(0, -0.08, 0), Vector3.ONE, Vector3.ZERO, true)
			_add_mesh(root, _get_sphere("scup_lid", 0.28, 0.28), white_mat, Vector3(0, 0.18, 0))
			_add_mesh(root, _get_cylinder("scup_straw", 0.038, 0.038, 0.34, 8), straw_mat, Vector3(0.08, 0.38, 0), Vector3.ONE, Vector3(0, 0, -24.0))


# ---------------------------------------------------------------------------
# Theme 3: Muted Cotton Candy, Marshmallows & Slimes (Nube Dulce)
# ---------------------------------------------------------------------------
func _build_cotton_cloud(root: Node3D, idx: int) -> void:
	var cone_mat: StandardMaterial3D = _get_mat("cloud_cone", Color(0.84, 0.72, 0.56), 0.50, 0.0)
	var stick_mat: StandardMaterial3D = _get_mat("cloud_stick", Color(0.88, 0.86, 0.90), 0.38, 0.0)

	match idx:
		0: # Dusty-Rose Cotton Candy
			var pink_mat: StandardMaterial3D = _get_mat("cloud_pink", Color(0.84, 0.42, 0.62), 0.52, 0.0)
			_add_mesh(root, _get_cylinder("cc_cone", 0.12, 0.03, 0.42, 10), cone_mat, Vector3(0, -0.24, 0))
			var puffs: Array[Vector3] = [
				Vector3(0, 0.14, 0),
				Vector3(-0.18, 0.06, 0.06),
				Vector3(0.18, 0.06, -0.04),
				Vector3(0.0, 0.28, 0.02),
				Vector3(0.05, 0.05, -0.14),
			]
			for i: int in range(puffs.size()):
				_add_mesh(root, _get_sphere("cc_puff", 0.21, 0.40), pink_mat, puffs[i], Vector3.ONE, Vector3.ZERO, i == 0)
		1: # Marshmallow Slime Creature
			var mallow_white: StandardMaterial3D = _get_mat("mallow_white", Color(0.88, 0.82, 0.80), 0.52, 0.0)
			var mallow_gold: StandardMaterial3D = _get_mat("mallow_gold", Color(0.90, 0.72, 0.36), 0.48, 0.0)
			_add_mesh(root, _get_cylinder("slime_mallow", 0.31, 0.32, 0.58, 14), mallow_white, Vector3(0, -0.02, 0), Vector3.ONE, Vector3(8.0, 0.0, 0.0), true)
			_add_mesh(root, _get_cylinder("mallow_band", 0.318, 0.318, 0.14, 14), mallow_gold, Vector3(0, -0.14, 0), Vector3.ONE, Vector3(8.0, 0.0, 0.0))
			_add_slime_eyes(root, 0.29, 0.08, 0.11)
		2: # Soft Mint Swirl Lollipop
			var mint_mat: StandardMaterial3D = _get_mat("cloud_mint", Color(0.28, 0.74, 0.58), 0.26, 0.04)
			var cream_gloss: StandardMaterial3D = _get_mat("cloud_cream_gloss", Color(0.90, 0.90, 0.92), 0.24, 0.04)
			_add_mesh(root, _get_cylinder("lolli_disc", 0.33, 0.33, 0.18, 16), mint_mat, Vector3(0, 0.12, 0), Vector3.ONE, Vector3(90.0, 0.0, 0.0), true)
			_add_mesh(root, _get_torus("lolli_swirl", 0.11, 0.22), cream_gloss, Vector3(0, 0.12, 0.07), Vector3.ONE, Vector3(90.0, 0.0, 0.0))
			_add_mesh(root, _get_cylinder("lolli_stick", 0.036, 0.036, 0.40, 8), stick_mat, Vector3(0, -0.24, 0))
		3: # Sky-Cloud Slime Creature
			var blue_cloud_mat: StandardMaterial3D = _get_mat("cloud_blue", Color(0.36, 0.64, 0.88), 0.48, 0.0)
			_add_mesh(root, _get_sphere("slime_sky_core", 0.34, 0.56), blue_cloud_mat, Vector3(0, -0.06, 0), Vector3(1.10, 0.90, 0.98), Vector3.ZERO, true)
			_add_mesh(root, _get_sphere("slime_sky_ear_l", 0.16, 0.28), blue_cloud_mat, Vector3(-0.22, 0.16, 0.02))
			_add_mesh(root, _get_sphere("slime_sky_ear_r", 0.16, 0.28), blue_cloud_mat, Vector3(0.22, 0.16, 0.02))
			_add_slime_eyes(root, 0.30, -0.02, 0.12)
		4: # Muted Lavender Cupcake
			var lav_mat: StandardMaterial3D = _get_mat("cloud_lavender", Color(0.58, 0.36, 0.78), 0.40, 0.0)
			var wrapper_mat: StandardMaterial3D = _get_mat("cloud_wrapper", Color(0.80, 0.58, 0.74), 0.48, 0.0)
			var cherry_mat: StandardMaterial3D = _get_mat("cloud_cherry", Color(0.84, 0.22, 0.36), 0.22, 0.06)
			_add_mesh(root, _get_cylinder("cupcake_base", 0.31, 0.22, 0.30, 12), wrapper_mat, Vector3(0, -0.18, 0), Vector3.ONE, Vector3.ZERO, true)
			_add_mesh(root, _get_sphere("cupcake_frost", 0.31, 0.44), lav_mat, Vector3(0, 0.06, 0))
			_add_mesh(root, _get_sphere("cupcake_top", 0.20, 0.28), lav_mat, Vector3(0, 0.22, 0))
			_add_mesh(root, _get_sphere("cupcake_cherry", 0.09, 0.18), cherry_mat, Vector3(0, 0.38, 0))
		_: # Warm Peach Wrapped Candy
			var peach_mat: StandardMaterial3D = _get_mat("cloud_peach", Color(0.88, 0.52, 0.32), 0.24, 0.06)
			var foil_peach: StandardMaterial3D = _get_mat("cloud_peach_foil", Color(0.88, 0.70, 0.48), 0.28, 0.28)
			_add_mesh(root, _get_sphere("candy_core", 0.26, 0.52), peach_mat, Vector3.ZERO, Vector3(1.18, 0.90, 0.90), Vector3(0, 0, 22.0), true)
			_add_mesh(root, _get_cylinder("candy_wrap_l", 0.15, 0.06, 0.22, 10), foil_peach, Vector3(-0.31, -0.12, 0), Vector3.ONE, Vector3(0, 0, 112.0))
			_add_mesh(root, _get_cylinder("candy_wrap_r", 0.15, 0.06, 0.22, 10), foil_peach, Vector3(0.31, 0.12, 0), Vector3.ONE, Vector3(0, 0, -68.0))


# ---------------------------------------------------------------------------
# Cute 3D Candy Slime Facial Features
# ---------------------------------------------------------------------------
func _add_slime_eyes(root: Node3D, z_pos: float, y_pos: float, spread: float) -> void:
	var sclera_mat: StandardMaterial3D = _get_mat("slime_sclera", Color(0.95, 0.95, 0.97), 0.20, 0.0)
	var pupil_mat: StandardMaterial3D = _get_mat("slime_pupil", Color(0.08, 0.06, 0.12), 0.15, 0.05)
	var cheek_mat: StandardMaterial3D = _get_mat("slime_cheek", Color(0.94, 0.45, 0.56), 0.45, 0.0)

	var sclera_mesh: SphereMesh = _get_sphere("eye_sclera", 0.070, 0.13)
	var pupil_mesh: SphereMesh = _get_sphere("eye_pupil", 0.042, 0.08)
	var shine_mesh: SphereMesh = _get_sphere("eye_shine", 0.017, 0.032)
	var cheek_mesh: SphereMesh = _get_sphere("slime_cheek_m", 0.045, 0.065)

	for side: float in [-1.0, 1.0]:
		var ex: float = side * spread
		_add_mesh(root, sclera_mesh, sclera_mat, Vector3(ex, y_pos, z_pos))
		_add_mesh(root, pupil_mesh, pupil_mat, Vector3(ex, y_pos, z_pos + 0.042))
		_add_mesh(root, shine_mesh, sclera_mat, Vector3(ex - 0.014, y_pos + 0.018, z_pos + 0.068))
		_add_mesh(root, cheek_mesh, cheek_mat, Vector3(ex * 1.45, y_pos - 0.08, z_pos - 0.03))


# ---------------------------------------------------------------------------
# Cached Standard Mesh & Material Helpers
# ---------------------------------------------------------------------------
func _get_mat(key: String, color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_materials[key] = mat
	return mat


func _get_alpha_mat(key: String, color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_materials[key] = mat
	return mat


func _get_sphere(key: String, radius: float, height: float) -> SphereMesh:
	if _meshes.has(key):
		return _meshes[key] as SphereMesh
	var m := SphereMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 14
	m.rings = 8
	_meshes[key] = m
	return m


func _get_cylinder(key: String, top_r: float, bot_r: float, height: float, segs: int) -> CylinderMesh:
	if _meshes.has(key):
		return _meshes[key] as CylinderMesh
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = height
	m.radial_segments = segs
	m.rings = 1
	_meshes[key] = m
	return m


func _get_box(key: String, size: Vector3) -> BoxMesh:
	if _meshes.has(key):
		return _meshes[key] as BoxMesh
	var m := BoxMesh.new()
	m.size = size
	_meshes[key] = m
	return m


func _get_torus(key: String, inner_r: float, outer_r: float) -> TorusMesh:
	if _meshes.has(key):
		return _meshes[key] as TorusMesh
	var m := TorusMesh.new()
	m.inner_radius = inner_r
	m.outer_radius = outer_r
	m.rings = 16
	m.ring_segments = 8
	_meshes[key] = m
	return m


func _add_mesh(
	parent: Node3D,
	mesh: Mesh,
	mat: Material,
	pos: Vector3,
	scl: Vector3 = Vector3.ONE,
	rot_deg: Vector3 = Vector3.ZERO,
	cast_shadows: bool = false
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
