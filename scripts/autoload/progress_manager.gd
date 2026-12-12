extends Node
## Persistent player progression across all 30 levels (scores, stars, unlocks).

signal progress_changed

const PROGRESS_PATH: String = "user://progress.json"
const DEFAULT_UNLOCKED_LEVELS: Array[int] = [1, 11, 21]

var best_scores: Dictionary = {}
var stars: Dictionary = {}
var unlocked_levels: Dictionary = {}
var tutorial_completed: bool = false
var seen_specials: Dictionary = {}
var last_level_id: int = 1


func _ready() -> void:
	load_progress()


func load_progress() -> void:
	best_scores.clear()
	stars.clear()
	unlocked_levels.clear()
	seen_specials.clear()
	tutorial_completed = false
	last_level_id = 1
	for lv_id: int in DEFAULT_UNLOCKED_LEVELS:
		unlocked_levels[str(lv_id)] = true

	if not FileAccess.file_exists(PROGRESS_PATH):
		return

	var text: String = FileAccess.get_file_as_string(PROGRESS_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed as Dictionary
	tutorial_completed = bool(data.get("tutorial_completed", false))
	last_level_id = clampi(int(data.get("last_level_id", 1)), 1, 30)
	if data.get("best_scores") is Dictionary:
		best_scores = (data["best_scores"] as Dictionary).duplicate()
	if data.get("stars") is Dictionary:
		stars = (data["stars"] as Dictionary).duplicate()
	if data.get("unlocked_levels") is Dictionary:
		var saved_unlocks: Dictionary = data["unlocked_levels"] as Dictionary
		for key in saved_unlocks.keys():
			if bool(saved_unlocks[key]):
				unlocked_levels[str(key)] = true
	if data.get("seen_specials") is Dictionary:
		var saved_seen: Dictionary = data["seen_specials"] as Dictionary
		for key in saved_seen.keys():
			if bool(saved_seen[key]):
				seen_specials[str(key)] = true


func save_progress() -> void:
	var payload: Dictionary = {
		"best_scores": best_scores,
		"stars": stars,
		"unlocked_levels": unlocked_levels,
		"tutorial_completed": tutorial_completed,
		"seen_specials": seen_specials,
		"last_level_id": last_level_id,
	}
	var file: FileAccess = FileAccess.open(PROGRESS_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(payload, "\t"))


func has_seen_special(category: String) -> bool:
	return bool(seen_specials.get(category, false))


func mark_special_seen(category: String) -> void:
	if category == "" or has_seen_special(category):
		return
	seen_specials[category] = true
	save_progress()
	progress_changed.emit()


func mark_tutorial_completed() -> void:
	tutorial_completed = true
	save_progress()
	progress_changed.emit()


func reset_tutorial() -> void:
	tutorial_completed = false
	save_progress()
	progress_changed.emit()


func is_level_unlocked(level_id: int) -> bool:
	if SettingsManager.unlock_all_levels:
		return true
	if level_id in DEFAULT_UNLOCKED_LEVELS:
		return true
	return bool(unlocked_levels.get(str(level_id), false))


func get_stars(level_id: int) -> int:
	return int(stars.get(str(level_id), 0))


func get_best_score(level_id: int) -> int:
	return int(best_scores.get(str(level_id), 0))


func get_world_stars(start_level_id: int, end_level_id: int) -> int:
	var total: int = 0
	for lv_id: int in range(start_level_id, end_level_id + 1):
		total += get_stars(lv_id)
	return total


func record_level_win(level_id: int, score: int, target_score: int) -> int:
	var earned_stars: int = 1
	if score >= int(ceil(float(target_score) * 1.42)):
		earned_stars = 3
	elif score >= int(ceil(float(target_score) * 1.20)):
		earned_stars = 2

	var key: String = str(level_id)
	stars[key] = maxi(get_stars(level_id), earned_stars)
	best_scores[key] = maxi(get_best_score(level_id), score)
	unlocked_levels[key] = true

	if level_id < 30:
		unlocked_levels[str(level_id + 1)] = true

	save_progress()
	progress_changed.emit()
	return earned_stars


func unlock_up_to(max_level_id: int) -> void:
	var limit: int = clampi(max_level_id, 1, 30)
	for lv_id: int in range(1, limit + 1):
		unlocked_levels[str(lv_id)] = true
	save_progress()
	progress_changed.emit()


func set_last_level(level_id: int) -> void:
	var clamped: int = clampi(level_id, 1, 30)
	if last_level_id == clamped:
		return
	last_level_id = clamped
	save_progress()


func get_resume_level_id() -> int:
	if is_level_unlocked(last_level_id):
		return last_level_id
	for lv_id: int in range(30, 0, -1):
		if is_level_unlocked(lv_id):
			return lv_id
	return 1


func reset_progress() -> void:
	best_scores.clear()
	stars.clear()
	unlocked_levels.clear()
	seen_specials.clear()
	tutorial_completed = false
	last_level_id = 1
	for lv_id: int in DEFAULT_UNLOCKED_LEVELS:
		unlocked_levels[str(lv_id)] = true
	save_progress()
	progress_changed.emit()
