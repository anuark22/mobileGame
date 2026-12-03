extends Node
## Global session state autoload tracking level score, remaining moves, combos, and end conditions.

signal score_changed(new_score: int, target_score: int)
signal moves_changed(new_moves: int)
signal combo_changed(new_combo: int)
signal level_started(level_id: int, level_name: String)
signal level_won(level_id: int, final_score: int)
signal level_lost(level_id: int, final_score: int)

const BASE_POINTS_PER_CELL: int = 30

var current_level_id: int = 1
var current_level_name: String = "Sweet Start"
var score: int = 0
var target_score: int = 1500
var moves_left: int = 25
var combo: int = 0
var is_game_over: bool = false


func start_level(level_id: int, level_name: String, max_moves: int, p_target_score: int) -> void:
	current_level_id = level_id
	current_level_name = level_name
	moves_left = max_moves
	target_score = p_target_score
	score = 0
	combo = 0
	is_game_over = false

	level_started.emit(current_level_id, current_level_name)
	score_changed.emit(score, target_score)
	moves_changed.emit(moves_left)
	combo_changed.emit(combo)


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


func check_end_condition() -> String:
	if is_game_over:
		return "WON" if score >= target_score else "LOST"

	if score >= target_score:
		is_game_over = true
		level_won.emit(current_level_id, score)
		return "WON"

	if moves_left <= 0:
		is_game_over = true
		level_lost.emit(current_level_id, score)
		return "LOST"

	return "PLAYING"
