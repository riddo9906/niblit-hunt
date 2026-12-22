extends Node
## Loads all data-driven definitions for the hunt. Add new weapons, items,
## monsters, quests, and recipes by adding rows to data/*.json.

var weapons: Dictionary = {}
var items: Dictionary = {}
var armor: Dictionary = {}
var supplies: Dictionary = {}
var monsters: Dictionary = {}
var quests: Dictionary = {}
var recipes: Dictionary = {}
var load_errors: Array[String] = []

var _weapon_cache: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	load_errors.clear()
	_weapon_cache.clear()
	weapons = _load_json("res://data/weapons.json").get("weapons", {})
	var item_doc := _load_json("res://data/items.json")
	items = item_doc.get("items", {})
	armor = item_doc.get("armor", {})
	supplies = item_doc.get("supplies", {})
	monsters = _load_json("res://data/monsters.json").get("monsters", {})
	quests = _load_json("res://data/quests.json").get("quests", {})
	recipes = _load_json("res://data/recipes.json").get("recipes", {})


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		load_errors.append("missing " + path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		load_errors.append("bad json " + path)
		return {}
	return parsed


## Returns a resolved weapon. An entry with "extends" inherits every field from
## its base (including the full moveset) and overrides only the fields it lists.
func get_weapon(id: String) -> Dictionary:
	if _weapon_cache.has(id):
		return _weapon_cache[id]
	var raw: Dictionary = weapons.get(id, {})
	if raw.is_empty():
		return {}
	var resolved: Dictionary = raw.duplicate(true)
	var base_id := String(resolved.get("extends", ""))
	if base_id != "":
		var base := get_weapon(base_id)
		for key in base:
			if key == "moves":
				var merged_moves: Dictionary = base["moves"].duplicate(true)
				if resolved.has("moves"):
					for move_id in resolved["moves"]:
						merged_moves[move_id] = resolved["moves"][move_id]
				resolved["moves"] = merged_moves
			elif not resolved.has(key):
				resolved[key] = base[key]
	resolved["id"] = id
	_weapon_cache[id] = resolved
	return resolved


func get_item(id: String) -> Dictionary:
	return items.get(id, {})


func get_armor(id: String) -> Dictionary:
	return armor.get(id, {})


func get_monster(id: String) -> Dictionary:
	return monsters.get(id, {})


func get_quest(id: String) -> Dictionary:
	return quests.get(id, {})


func get_recipe(id: String) -> Dictionary:
	return recipes.get(id, {})


func item_name(id: String) -> String:
	if items.has(id):
		return String(items[id].get("name", id))
	if armor.has(id):
		return String(armor[id].get("name", id))
	if weapons.has(id) or get_weapon(id).size() > 0:
		return String(get_weapon(id).get("name", id))
	return id.capitalize()


func material_ids() -> Array:
	var out: Array = []
	for id in items:
		if String(items[id].get("kind", "")) == "material":
			out.append(id)
	return out


func consumable_ids() -> Array:
	var out: Array = []
	for id in items:
		if String(items[id].get("kind", "")) != "material":
			out.append(id)
	return out
