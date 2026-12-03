class_name WorldCatalog
extends RefCounted
## Loads and indexes the 3 themed worlds (10 levels each = 30 levels total)
## along with level-to-background mapping.

const WORLD_PATHS: Array[String] = [
	"res://data/worlds/world_1_fruits.json",
	"res://data/worlds/world_2_choco_soda.json",
	"res://data/worlds/world_3_cotton_clouds.json",
]

var _worlds: Array[Dictionary] = []
var _levels_by_id: Dictionary = {}
var _world_by_level_id: Dictionary = {}


func load_all() -> bool:
	_worlds.clear()
	_levels_by_id.clear()
	_world_by_level_id.clear()

	for path: String in WORLD_PATHS:
		if not FileAccess.file_exists(path):
			push_error("World JSON missing: %s" % path)
			return false
		var text: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text)
		if not (parsed is Dictionary):
			push_error("Invalid world JSON: %s" % path)
			return false
		var world_data: Dictionary = parsed as Dictionary
		_worlds.append(world_data)

		var levels: Array = world_data.get("levels", [])
		for lv in levels:
			if lv is Dictionary:
				var lv_dict: Dictionary = lv as Dictionary
				var lv_id: int = int(lv_dict.get("id", 0))
				if lv_id > 0:
					_levels_by_id[lv_id] = lv_dict
					_world_by_level_id[lv_id] = world_data

	return not _worlds.is_empty()


func get_worlds() -> Array[Dictionary]:
	return _worlds


func get_world(world_idx: int) -> Dictionary:
	if world_idx < 0 or world_idx >= _worlds.size():
		return {}
	return _worlds[world_idx]


func get_level_by_id(level_id: int) -> Dictionary:
	return _levels_by_id.get(level_id, {}) as Dictionary


func get_world_for_level(level_id: int) -> Dictionary:
	return _world_by_level_id.get(level_id, {}) as Dictionary


func get_next_level_id(level_id: int) -> int:
	var candidate: int = level_id + 1
	if _levels_by_id.has(candidate):
		return candidate
	return -1


func get_total_level_count() -> int:
	return _levels_by_id.size()


## Maps level 1..10 within a world to its 3 background variations (1-3 -> 0, 4-7 -> 1, 8-10 -> 2).
func get_background_for_level(level_id: int) -> String:
	var world_data: Dictionary = get_world_for_level(level_id)
	var lv_data: Dictionary = get_level_by_id(level_id)
	if world_data.is_empty() or lv_data.is_empty():
		return ""
	var bgs: Array = world_data.get("backgrounds", [])
	if bgs.is_empty():
		return ""
	var world_lv: int = int(lv_data.get("world_level", ((level_id - 1) % 10) + 1))
	var bg_idx: int = 0
	if world_lv >= 8:
		bg_idx = 2
	elif world_lv >= 4:
		bg_idx = 1
	bg_idx = clampi(bg_idx, 0, bgs.size() - 1)
	return str(bgs[bg_idx])
