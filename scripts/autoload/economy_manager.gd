extends Node
## Persistent Candy Coins & Booster inventory manager with difficulty-scaled
## first-clear and replay farming rewards.

signal coins_changed(new_coins: int)
signal boosters_changed

const ECONOMY_PATH: String = "user://economy.json"
const INITIAL_COINS: int = 120

const BOOSTER_CATALOG: Array[Dictionary] = [
	{
		"id": "hammer",
		"name": "Martillo Dulce",
		"desc": "Rompe cualquier caramelo sin gastar movimiento.",
		"cost": 60,
		"icon": "res://assets/ui/icon_hammer.svg",
		"target_required": true,
	},
	{
		"id": "shuffle",
		"name": "Mezcla Mágica",
		"desc": "Reordena todos los caramelos del tablero.",
		"cost": 50,
		"icon": "res://assets/ui/icon_shuffle.svg",
		"target_required": false,
	},
	{
		"id": "extra_moves",
		"name": "+5 Movimientos",
		"desc": "Añade 5 movimientos extra a la partida actual.",
		"cost": 90,
		"icon": "res://assets/ui/icon_moves.svg",
		"target_required": false,
	},
	{
		"id": "color_blast",
		"name": "Bomba de Color",
		"desc": "Elimina todos los caramelos del color elegido.",
		"cost": 120,
		"icon": "res://assets/ui/icon_color_blast.svg",
		"target_required": true,
	},
	{
		"id": "spawn_striped",
		"name": "Caramelo Rayado",
		"desc": "Convierte un caramelo en ficha rayada de fila o columna.",
		"cost": 75,
		"icon": "res://assets/ui/icon_special_striped.svg",
		"target_required": true,
		"dock_only_when_owned": true,
	},
	{
		"id": "spawn_wrapped",
		"name": "Caramelo Bomba 3x3",
		"desc": "Convierte un caramelo en bomba explosiva 3x3.",
		"cost": 95,
		"icon": "res://assets/ui/icon_special_wrapped.svg",
		"target_required": true,
		"dock_only_when_owned": true,
	},
	{
		"id": "spawn_color_bomb",
		"name": "Esfera Arcoíris",
		"desc": "Convierte cualquier casilla en Esfera Arcoíris combinable.",
		"cost": 140,
		"icon": "res://assets/ui/icon_special_rainbow.svg",
		"target_required": true,
		"dock_only_when_owned": true,
	},
]

const REAL_MONEY_PACKS_PREVIEW: Array[Dictionary] = [
	{"name": "Puñado de Monedas", "coins": 500, "price": "$0.99 USD"},
	{"name": "Cofre de Caramelo", "coins": 1400, "price": "$2.49 USD"},
	{"name": "Pack Maestro (Boosters + 3000)", "coins": 3000, "price": "$4.99 USD"},
]

var candy_coins: int = INITIAL_COINS
var boosters: Dictionary = {
	"hammer": 2,
	"shuffle": 2,
	"extra_moves": 1,
	"color_blast": 1,
	"spawn_striped": 0,
	"spawn_wrapped": 0,
	"spawn_color_bomb": 0,
}


func _ready() -> void:
	load_economy()


func load_economy() -> void:
	candy_coins = INITIAL_COINS
	boosters = {
		"hammer": 2,
		"shuffle": 2,
		"extra_moves": 1,
		"color_blast": 1,
		"spawn_striped": 0,
		"spawn_wrapped": 0,
		"spawn_color_bomb": 0,
	}

	if not FileAccess.file_exists(ECONOMY_PATH):
		return

	var text: String = FileAccess.get_file_as_string(ECONOMY_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed as Dictionary
	candy_coins = maxi(int(data.get("candy_coins", INITIAL_COINS)), 0)
	if data.get("boosters") is Dictionary:
		var saved_b: Dictionary = data["boosters"] as Dictionary
		for item: Dictionary in BOOSTER_CATALOG:
			var bid: String = str(item["id"])
			boosters[bid] = maxi(int(saved_b.get(bid, boosters.get(bid, 0))), 0)


func save_economy() -> void:
	var payload: Dictionary = {
		"candy_coins": candy_coins,
		"boosters": boosters,
	}
	var file: FileAccess = FileAccess.open(ECONOMY_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(payload, "\t"))


func reset_economy() -> void:
	candy_coins = INITIAL_COINS
	boosters = {
		"hammer": 2,
		"shuffle": 2,
		"extra_moves": 1,
		"color_blast": 1,
		"spawn_striped": 0,
		"spawn_wrapped": 0,
		"spawn_color_bomb": 0,
	}
	save_economy()
	coins_changed.emit(candy_coins)
	boosters_changed.emit()


func get_coins() -> int:
	return candy_coins


func get_booster_count(booster_id: String) -> int:
	return int(boosters.get(booster_id, 0))


func get_booster_info(booster_id: String) -> Dictionary:
	for item: Dictionary in BOOSTER_CATALOG:
		if str(item["id"]) == booster_id:
			return item
	return {}


func add_coins(amount: int) -> void:
	candy_coins = maxi(candy_coins + amount, 0)
	save_economy()
	coins_changed.emit(candy_coins)


func buy_booster(booster_id: String) -> bool:
	var info: Dictionary = get_booster_info(booster_id)
	if info.is_empty():
		return false
	var cost: int = int(info.get("cost", 0))
	if candy_coins < cost:
		return false
	candy_coins -= cost
	boosters[booster_id] = get_booster_count(booster_id) + 1
	save_economy()
	coins_changed.emit(candy_coins)
	boosters_changed.emit()
	return true


func consume_booster(booster_id: String) -> bool:
	var current: int = get_booster_count(booster_id)
	if current <= 0:
		return false
	boosters[booster_id] = current - 1
	save_economy()
	boosters_changed.emit()
	return true


## Computes reward for completing a level (first clear vs 40% replay farming + star bonus).
func calculate_level_coins(
	world_index: int,
	difficulty: String,
	stars: int,
	is_first_clear: bool,
	previous_stars: int
) -> int:
	var w: int = clampi(world_index, 0, 2)
	var s: int = clampi(stars, 1, 3)
	var full_amount: int = 0
	match difficulty:
		"hard":
			full_amount = (75 + w * 20) + s * 25
		"medium":
			full_amount = (50 + w * 15) + s * 20
		_:
			full_amount = (35 + w * 10) + s * 15

	if is_first_clear:
		return full_amount

	var farm_base: int = maxi(15, int(round(float(full_amount) * 0.40)))
	var star_upgrade_bonus: int = maxi(0, s - previous_stars) * 15
	return farm_base + star_upgrade_bonus


## Awards Candy Coins upon winning a level and returns {"coins": int, "is_first_clear": bool}.
func award_level_coins(
	world_index: int,
	difficulty: String,
	stars: int,
	is_first_clear: bool,
	previous_stars: int
) -> Dictionary:
	var earned: int = calculate_level_coins(world_index, difficulty, stars, is_first_clear, previous_stars)
	add_coins(earned)
	return {
		"coins": earned,
		"is_first_clear": is_first_clear,
	}


## Returns estimated 3-star reward (first clear) or replay farming preview for Map UI.
func preview_level_reward(world_index: int, difficulty: String, is_completed: bool) -> int:
	return calculate_level_coins(world_index, difficulty, 3, not is_completed, 3 if is_completed else 0)
