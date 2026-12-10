extends Node
## Global session state autoload tracking level score, remaining moves, combos, and end conditions.

signal score_changed(new_score: int, target_score: int)
signal moves_changed(new_moves: int)
signal combo_changed(new_combo: int)
signal blockers_changed(remaining: int)
signal level_started(level_id: int, level_name: String)
signal level_won(level_id: int, final_score: int)
signal level_lost(level_id: int, final_score: int)

const BASE_POINTS_PER_CELL: int = 30

var current_level_id: int = 1
var current_level_name: String = "Sweet Start"
var current_world_name: String = "Frutalandia"
var current_world_index: int = 0
var current_theme_id: String = "fruits"
var current_difficulty: String = "normal"
var score: int = 0
var target_score: int = 1500
var moves_left: int = 25
var combo: int = 0
var blockers_remaining: int = 0
var require_clear_blockers: bool = false
var is_game_over: bool = false
var last_earned_stars: int = 0
var last_earned_coins: int = 0
var last_is_first_clear: bool = false
var last_move_bonus: int = 0


func start_level(
	level_id: int,
	level_name: String,
	max_moves: int,
	p_target_score: int,
	world_name: String = "",
	theme_id: String = "fruits",
	world_index: int = 0,
	difficulty: String = "normal"
) -> void:
	current_level_id = level_id
	current_level_name = level_name
	current_world_name = world_name if world_name != "" else current_world_name
	current_world_index = world_index
	current_theme_id = theme_id
	current_difficulty = difficulty
	moves_left = max_moves
	target_score = p_target_score
	score = 0
	combo = 0
	blockers_remaining = 0
	require_clear_blockers = false
	is_game_over = false
	last_earned_stars = 0
	last_earned_coins = 0
	last_is_first_clear = false
	last_move_bonus = 0

	level_started.emit(current_level_id, current_level_name)
	score_changed.emit(score, target_score)
	moves_changed.emit(moves_left)
	combo_changed.emit(combo)
	blockers_changed.emit(0)


func set_initial_blockers(count: int) -> void:
	blockers_remaining = maxi(count, 0)
	require_clear_blockers = blockers_remaining > 0
	blockers_changed.emit(blockers_remaining)


func update_blockers_remaining(count: int) -> void:
	blockers_remaining = maxi(count, 0)
	blockers_changed.emit(blockers_remaining)


func reset_combo() -> void:
	if combo != 0:
		combo = 0
		combo_changed.emit(combo)


func increment_combo() -> void:
	combo += 1
	combo_changed.emit(combo)


func add_match_score(cell_count: int, shape: String = "LINE_3") -> int:
	var shape_bonus: int = 0
	match shape:
		"LINE_4":
			shape_bonus = 60
		"L_OR_T":
			shape_bonus = 100
		"LINE_5_PLUS":
			shape_bonus = 180
		_:
			shape_bonus = 0

	var combo_multiplier: float = 1.0 + maxf(0.0, float(combo - 1) * 0.25)
	var gained: int = int(round((cell_count * BASE_POINTS_PER_CELL + shape_bonus) * combo_multiplier))
	score += gained
	score_changed.emit(score, target_score)
	return gained


func consume_move() -> void:
	if moves_left > 0:
		moves_left -= 1
		moves_changed.emit(moves_left)


func add_raw_score(amount: int) -> void:
	score = maxi(score + amount, 0)
	score_changed.emit(score, target_score)


func add_moves(amount: int) -> void:
	moves_left = maxi(moves_left + amount, 0)
	moves_changed.emit(moves_left)


func force_win(star_tier: int = 3) -> void:
	if is_game_over:
		return
	var tier: int = clampi(star_tier, 1, 3)
	var needed: int = target_score
	if tier == 3:
		needed = int(ceil(float(target_score) * 1.42))
	elif tier == 2:
		needed = int(ceil(float(target_score) * 1.20))
	score = maxi(score, needed)
	blockers_remaining = 0
	blockers_changed.emit(0)
	score_changed.emit(score, target_score)
	check_end_condition()


func force_lose() -> void:
	if is_game_over:
		return
	moves_left = 0
	if score >= target_score and not (require_clear_blockers and blockers_remaining > 0):
		score = maxi(target_score - 10, 0)
		score_changed.emit(score, target_score)
	moves_changed.emit(moves_left)
	check_end_condition()


func is_win_ready() -> bool:
	var blockers_ok: bool = (not require_clear_blockers) or blockers_remaining <= 0
	return (not is_game_over) and score >= target_score and blockers_ok


func check_end_condition() -> String:
	var blockers_ok: bool = (not require_clear_blockers) or blockers_remaining <= 0
	if is_game_over:
		return "WON" if (score >= target_score and blockers_ok) else "LOST"

	if score >= target_score and blockers_ok:
		is_game_over = true
		last_move_bonus = maxi(moves_left, 0) * 220
		if last_move_bonus > 0:
			score += last_move_bonus
			score_changed.emit(score, target_score)
		var prev_stars: int = ProgressManager.get_stars(current_level_id)
		var is_first_clear: bool = prev_stars == 0
		last_earned_stars = ProgressManager.record_level_win(current_level_id, score, target_score)
		var reward: Dictionary = EconomyManager.award_level_coins(
			current_world_index,
			current_difficulty,
			last_earned_stars,
			is_first_clear,
			prev_stars
		)
		last_earned_coins = int(reward.get("coins", 0))
		last_is_first_clear = bool(reward.get("is_first_clear", false))
		level_won.emit(current_level_id, score)
		return "WON"

	if moves_left <= 0:
		is_game_over = true
		last_earned_stars = 0
		level_lost.emit(current_level_id, score)
		return "LOST"

	return "PLAYING"
