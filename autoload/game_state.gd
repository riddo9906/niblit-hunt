extends Node
## Authoritative game progress for the slice: inventory, marks, equipment,
## sharpness, quest state, supply claims, crafting, and save/load.

signal inventory_changed
signal equipment_changed
signal quest_changed
signal message(text: String, color: Color)

const SAVE_VERSION := 1
const BASE_HEALTH := 100
const STARTING_MARKS := 450

var save_path := "user://save_game.json"

var inventory: Dictionary = {}
var marks: int = 0
var owned_weapons: Array = []
var equipped_weapon: String = "mirecleaver"
var owned_armors: Array = []
var equipped_armor: String = "trailhand_garb"
var sharpness: Dictionary = {}
var quests: Dictionary = {}
var supply_claimed: Dictionary = {}
var last_result: Dictionary = {}

# Live hunter values kept here so quick save can include them.
var player_hp: float = BASE_HEALTH
var player_pos: Array = [0.0, 0.2, 20.5]
var player_yaw: float = 0.0
var monster_snapshot: Dictionary = {}
var monster2_snapshot: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	new_game()


func new_game() -> void:
	inventory = {}
	for id in GameData.items:
		inventory[id] = 0
	if inventory.has("potion"):
		inventory["potion"] = 3
	marks = STARTING_MARKS
	owned_weapons = ["mirecleaver", "thornhook_pair"]
	equipped_weapon = "mirecleaver"
	owned_armors = ["trailhand_garb"]
	equipped_armor = "trailhand_garb"
	sharpness = {}
	for wid in owned_weapons:
		sharpness[wid] = float(max_sharpness(wid))
	quests = {}
	for qid in GameData.quests:
		quests[qid] = "available"
	supply_claimed = {}
	last_result = {}
	player_hp = float(max_health())
	player_pos = [0.0, 0.2, 20.5]
	player_yaw = 0.0
	monster_snapshot = {}
	monster2_snapshot = {}
	_emit_all()


func _emit_all() -> void:
	inventory_changed.emit()
	equipment_changed.emit()
	quest_changed.emit()


# ------------------------------------------------------------------ items

func item_count(id: String) -> int:
	return int(inventory.get(id, 0))


func add_item(id: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	inventory[id] = item_count(id) + amount
	inventory_changed.emit()


func remove_item(id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return true
	if item_count(id) < amount:
		return false
	inventory[id] = item_count(id) - amount
	inventory_changed.emit()
	return true


# ------------------------------------------------------------- equipment

func weapon() -> Dictionary:
	return GameData.get_weapon(equipped_weapon)


func armor() -> Dictionary:
	return GameData.get_armor(equipped_armor)


func max_health() -> int:
	return BASE_HEALTH + int(armor().get("bonus_health", 0))


func damage_reduction() -> float:
	return float(armor().get("defense", 0.0))


func max_sharpness(weapon_id: String = "") -> float:
	var id := weapon_id if weapon_id != "" else equipped_weapon
	return float(GameData.get_weapon(id).get("sharpness_max", 100.0))


func get_sharpness(weapon_id: String = "") -> float:
	var id := weapon_id if weapon_id != "" else equipped_weapon
	if not sharpness.has(id):
		return max_sharpness(id)
	return float(sharpness[id])


func set_sharpness(value: float, weapon_id: String = "") -> void:
	var id := weapon_id if weapon_id != "" else equipped_weapon
	sharpness[id] = clampf(value, 0.0, max_sharpness(id))


func sharpness_ratio(weapon_id: String = "") -> float:
	var id := weapon_id if weapon_id != "" else equipped_weapon
	var mx := max_sharpness(id)
	if mx <= 0.0:
		return 0.0
	return get_sharpness(id) / mx


## Sharpness tier gives a damage multiplier and a UI label/colour.
func sharpness_tier(weapon_id: String = "") -> Dictionary:
	var r := sharpness_ratio(weapon_id)
	if r >= 0.60:
		return {"label": "Keen", "mult": 1.15, "color": Color(0.45, 0.95, 0.72)}
	if r >= 0.30:
		return {"label": "Honed", "mult": 1.00, "color": Color(0.95, 0.84, 0.42)}
	if r > 0.001:
		return {"label": "Dull", "mult": 0.80, "color": Color(0.95, 0.56, 0.30)}
	return {"label": "Blunt", "mult": 0.60, "color": Color(0.90, 0.30, 0.25)}


func consume_sharpness(amount: float) -> void:
	if amount <= 0.0:
		return
	set_sharpness(get_sharpness() - amount)


func restore_sharpness() -> void:
	set_sharpness(max_sharpness())
	equipment_changed.emit()


func equip_weapon(id: String) -> bool:
	if not owned_weapons.has(id):
		return false
	equipped_weapon = id
	equipment_changed.emit()
	return true


func equip_armor(id: String) -> bool:
	if not owned_armors.has(id):
		return false
	var old_max := max_health()
	equipped_armor = id
	var new_max := max_health()
	player_hp = minf(float(new_max), player_hp + maxf(0.0, float(new_max - old_max)))
	equipment_changed.emit()
	return true


func cycle_weapon() -> String:
	if owned_weapons.is_empty():
		return equipped_weapon
	var idx := owned_weapons.find(equipped_weapon)
	idx = (idx + 1) % owned_weapons.size()
	equip_weapon(String(owned_weapons[idx]))
	message.emit("Equipped " + String(weapon().get("name", equipped_weapon)), Color(0.86, 0.90, 0.82))
	return equipped_weapon


# ---------------------------------------------------------------- quests

func active_quest_id() -> String:
	for qid in quests:
		if String(quests[qid]) == "active":
			return String(qid)
	return ""


func active_quest_for_monster(monster_id: String) -> String:
	for qid in quests:
		if String(quests[qid]) != "active":
			continue
		if String(GameData.get_quest(qid).get("monster", "")) == monster_id:
			return String(qid)
	return ""


func accept_quest(qid: String) -> bool:
	if not quests.has(qid) or String(quests[qid]) != "available":
		return false
	quests[qid] = "active"
	var q := GameData.get_quest(qid)
	message.emit("Quest accepted: " + String(q.get("title", qid)), Color(0.98, 0.82, 0.42))
	quest_changed.emit()
	return true


func on_hunt_complete(monster_id: String, mode: String) -> String:
	var qid := active_quest_for_monster(monster_id)
	if qid == "":
		message.emit("The beast is down, but no contract is active.", Color(0.85, 0.85, 0.8))
		return ""
	quests[qid] = "complete"
	last_result = {"quest_id": qid, "monster": monster_id, "mode": mode}
	if mode == "capture":
		var bonus: Dictionary = GameData.get_monster(monster_id).get("capture_bonus", {})
		for id in bonus:
			add_item(String(id), int(bonus[id]))
		message.emit("Brambletusk captured! Capture bonus added. Return to the quest board.", Color(0.55, 0.95, 0.78))
	else:
		message.emit("Brambletusk slain. Carve the carcass, then return to the quest board.", Color(0.98, 0.82, 0.42))
	quest_changed.emit()
	return qid


func turn_in_quest(qid: String) -> bool:
	if not quests.has(qid) or String(quests[qid]) != "complete":
		return false
	var q := GameData.get_quest(qid)
	marks += int(q.get("reward_marks", 0))
	var rewards: Dictionary = q.get("reward_items", {})
	for id in rewards:
		add_item(String(id), int(rewards[id]))
	quests[qid] = "turned_in"
	message.emit("Contract complete. Reward claimed.", Color(0.98, 0.82, 0.42))
	quest_changed.emit()
	return true


# --------------------------------------------------------------- supplies

func supplies_available_for() -> String:
	for qid in quests:
		var status := String(quests[qid])
		if (status == "active" or status == "complete") and not bool(supply_claimed.get(qid, false)):
			return String(qid)
	return ""


func take_supplies() -> Dictionary:
	var qid := supplies_available_for()
	if qid == "":
		return {}
	supply_claimed[qid] = true
	var given: Dictionary = {}
	for id in GameData.supplies:
		var n := int(GameData.supplies[id])
		add_item(String(id), n)
		given[String(id)] = n
	message.emit("Provisional supplies taken.", Color(0.70, 0.90, 0.72))
	return given


# --------------------------------------------------------------- crafting

func can_craft(recipe_id: String) -> Dictionary:
	var recipe := GameData.get_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "Unknown recipe."}
	var out_id := String(recipe.get("output", ""))
	var rtype := String(recipe.get("type", ""))
	if rtype == "weapon" and owned_weapons.has(out_id):
		return {"ok": false, "reason": "Already forged."}
	if rtype == "armor" and owned_armors.has(out_id):
		return {"ok": false, "reason": "Already forged."}
	var base := String(recipe.get("requires_owned", ""))
	if base != "" and not owned_weapons.has(base):
		return {"ok": false, "reason": "Requires " + GameData.item_name(base) + "."}
	if marks < int(recipe.get("marks", 0)):
		return {"ok": false, "reason": "Not enough marks."}
	var mats: Dictionary = recipe.get("materials", {})
	for id in mats:
		if item_count(String(id)) < int(mats[id]):
			return {"ok": false, "reason": "Missing " + GameData.item_name(String(id)) + "."}
	return {"ok": true, "reason": ""}


func craft(recipe_id: String) -> bool:
	var check := can_craft(recipe_id)
	if not bool(check["ok"]):
		message.emit(String(check["reason"]), Color(0.95, 0.55, 0.42))
		return false
	var recipe := GameData.get_recipe(recipe_id)
	marks -= int(recipe.get("marks", 0))
	var mats: Dictionary = recipe.get("materials", {})
	for id in mats:
		remove_item(String(id), int(mats[id]))
	var out_id := String(recipe.get("output", ""))
	var rtype := String(recipe.get("type", ""))
	if rtype == "weapon":
		if not owned_weapons.has(out_id):
			owned_weapons.append(out_id)
		sharpness[out_id] = max_sharpness(out_id)
		equipped_weapon = out_id
	elif rtype == "armor":
		var old_max := max_health()
		if not owned_armors.has(out_id):
			owned_armors.append(out_id)
		equipped_armor = out_id
		var new_max := max_health()
		player_hp = minf(float(new_max), player_hp + maxf(0.0, float(new_max - old_max)))
	inventory_changed.emit()
	equipment_changed.emit()
	message.emit("Forged " + String(recipe.get("name", out_id)) + "!", Color(0.98, 0.82, 0.42))
	return true


# ------------------------------------------------------------- save / load

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"inventory": inventory.duplicate(true),
		"marks": marks,
		"owned_weapons": owned_weapons.duplicate(),
		"equipped_weapon": equipped_weapon,
		"owned_armors": owned_armors.duplicate(),
		"equipped_armor": equipped_armor,
		"sharpness": sharpness.duplicate(true),
		"quests": quests.duplicate(true),
		"supply_claimed": supply_claimed.duplicate(true),
		"last_result": last_result.duplicate(true),
		"player_hp": player_hp,
		"player_pos": player_pos.duplicate(),
		"player_yaw": player_yaw,
		"monster": monster_snapshot.duplicate(true),
		"monster2": monster2_snapshot.duplicate(true)
	}


func from_dict(data: Dictionary) -> void:
	inventory = {}
	for id in GameData.items:
		inventory[id] = 0
	var inv: Dictionary = data.get("inventory", {})
	for id in inv:
		inventory[String(id)] = int(inv[id])
	marks = int(data.get("marks", 0))
	owned_weapons = []
	for id in data.get("owned_weapons", []):
		owned_weapons.append(String(id))
	equipped_weapon = String(data.get("equipped_weapon", "mirecleaver"))
	owned_armors = []
	for id in data.get("owned_armors", []):
		owned_armors.append(String(id))
	equipped_armor = String(data.get("equipped_armor", "trailhand_garb"))
	sharpness = {}
	var sh: Dictionary = data.get("sharpness", {})
	for id in sh:
		sharpness[String(id)] = float(sh[id])
	quests = {}
	for qid in GameData.quests:
		quests[qid] = "available"
	var qs: Dictionary = data.get("quests", {})
	for qid in qs:
		quests[String(qid)] = String(qs[qid])
	supply_claimed = {}
	var sc: Dictionary = data.get("supply_claimed", {})
	for qid in sc:
		supply_claimed[String(qid)] = bool(sc[qid])
	last_result = data.get("last_result", {}).duplicate(true)
	player_hp = float(data.get("player_hp", max_health()))
	var pos = data.get("player_pos", [0.0, 0.2, 20.5])
	player_pos = [float(pos[0]), float(pos[1]), float(pos[2])] if typeof(pos) == TYPE_ARRAY and pos.size() >= 3 else [0.0, 0.2, 20.5]
	player_yaw = float(data.get("player_yaw", 0.0))
	monster_snapshot = data.get("monster", {}).duplicate(true)
	monster2_snapshot = data.get("monster2", {}).duplicate(true)
	_emit_all()


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


func save_game() -> Dictionary:
	var payload := to_dict()
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		var err := FileAccess.get_open_error()
		message.emit("Save failed (%d)." % err, Color(0.95, 0.5, 0.4))
		return {"ok": false, "error": err, "path": save_path}
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return {"ok": true, "path": save_path}


func load_game() -> Dictionary:
	if not has_save():
		message.emit("No save file found.", Color(0.95, 0.65, 0.4))
		return {}
	var text := FileAccess.get_file_as_string(save_path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		message.emit("Save file is damaged.", Color(0.95, 0.5, 0.4))
		return {}
	from_dict(parsed)
	message.emit("Save loaded.", Color(0.70, 0.90, 0.78))
	return parsed
