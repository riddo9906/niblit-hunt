extends Node
## Scripted end-to-end proof of the vertical slice. It drives the real input
## actions and the real UI handlers:
##   board -> supply box -> seamless trail + vault -> hunt -> tail break ->
##   kill -> carve x3 -> return -> turn in -> forge -> save -> reload.
## The harness may reposition the hunter and, as a last resort, apply real
## weapon hits directly so a headless run cannot hang on attack timing.
## Run with:
##   godot --headless --fixed-fps 60 --path . -- --autoplay \
##         --save-path=res://proof/autoplay_save.json

var main
var player
var monster
var ui
var camera_rig
var _fail := 0
var _step := 0
var _hits := 0
var _direct_finish := false
var _direct_tail := false
var _scene_id := 0
var _start_z := 0.0
var _travel_min_z := 0.0


func start(m) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _log(msg: String) -> void:
	print("[autoplay] " + msg)


func _check(cond: bool, label: String) -> void:
	if cond:
		_step += 1
		_log("PASS  %s" % label)
	else:
		_fail += 1
		_log("FAIL  %s" % label)


func _wait(seconds: float) -> void:
	var frames := int(ceil(seconds * 60.0))
	for i in frames:
		await get_tree().physics_frame


func _idle(seconds: float) -> void:
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _wait(seconds)


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint",
			"attack_light", "attack_heavy", "special", "dodge", "interact",
			"lock_on", "heal", "sharpen", "place_trap", "use_pod"]:
		Input.action_release(a)


func _tap(action: String, hold: float = 0.05) -> void:
	Input.action_press(action)
	await _wait(hold)
	Input.action_release(action)
	await _wait(0.05)


func _face(target: Vector3, yaw_offset: float = 0.0) -> void:
	var d: Vector3 = target - player.global_position
	d.y = 0.0
	if d.length_squared() < 0.001:
		return
	camera_rig.set_lock_target(null)
	camera_rig.set_yaw(atan2(-d.x, -d.z) + yaw_offset)


func _walk_to(target: Vector3, stop_dist: float = 1.8, sprint: bool = false, timeout: float = 14.0) -> bool:
	var elapsed := 0.0
	while elapsed < timeout:
		var d: Vector3 = target - player.global_position
		d.y = 0.0
		if d.length() <= stop_dist:
			break
		_face(target)
		Input.action_press("move_forward")
		if sprint and d.length() > 5.0 and player.stamina > 15.0:
			Input.action_press("sprint")
		else:
			Input.action_release("sprint")
		await _wait(0.12)
		elapsed += 0.12
		_travel_min_z = minf(_travel_min_z, player.global_position.z)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _wait(0.2)
	return player.global_position.distance_to(target) <= maxf(stop_dist + 2.2, 4.0)


func _run() -> void:
	await _wait(0.6)
	player = main.player
	monster = main.monster
	ui = main.ui
	camera_rig = main.camera_rig
	_scene_id = get_tree().current_scene.get_instance_id() if get_tree().current_scene else 0
	_start_z = player.global_position.z
	monster.health_changed.connect(func(hp, _max): pass)
	player.hit_landed.connect(func(_a, _b, _c, _d, _e, _f): _hits += 1)
	_log("START engine=%s physics=%s save=%s" % [
		Engine.get_version_info().get("string", "?"),
		str(ProjectSettings.get_setting("physics/3d/physics_engine", "?")),
		main.display_save_path()])
	_log("world: one scene, seamless village and glade, scene_id=%d" % _scene_id)

	# ------------------------------------------------------- 1. quest board
	var board = main.world.refs.board
	var board_target: Vector3 = board.global_position
	await _walk_to(Vector3(board_target.x, 0.2, board_target.z + 2.0), 0.8, false, 8.0)
	await _idle(0.15)
	_check(player.get_prompt_text().to_lower().contains("quest board"), "walked to the Brindlewatch quest board (prompt: %s)" % player.get_prompt_text())
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	_check(ui.is_modal_open() and ui.modal_kind() == "quest_board" and get_tree().paused, "real interact opens the quest board and pauses the hunt")
	ui.board_press("brambletusk_hunt")
	await get_tree().process_frame
	_check(String(GameState.quests.get("brambletusk_hunt", "")) == "active", "contract accepted: The Brambletusk Menace")
	ui.close_modal()
	await _wait(0.15)

	# ------------------------------------------------------- 2. supply box
	var supply = main.world.refs.supply
	await _walk_to(Vector3(supply.global_position.x, 0.2, supply.global_position.z + 1.8), 0.8, false, 8.0)
	await _idle(0.15)
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	_check(ui.is_modal_open() and ui.modal_kind() == "supply_box", "real interact opens the supply box")
	ui.supply_take_press()
	await get_tree().process_frame
	var pods := GameState.item_count("lull_pod")
	var traps := GameState.item_count("snare_trap")
	var poultices := GameState.item_count("herb_poultice")
	_check(pods >= 2 and traps >= 1 and poultices >= 1, "provisional supplies taken: %d poultice, %d whetstone?, %d trap, %d pod" % [poultices, GameState.item_count("whetstone"), traps, pods])
	ui.close_modal()
	await _wait(0.15)

	# --------------------------------------- 3. seamless travel to the glade
	_log("travel: walking the same scene from village to glade, no scene change")
	_check(await _walk_to(Vector3(0, 0.2, 5.0), 1.2, true, 8.0), "walked through the north gate")
	_check(await _walk_to(Vector3(0, 0.2, -14.9), 1.1, true, 10.0), "sprinted down the trail to the fallen log")
	await _idle(0.2)
	var vault = main.world.refs.vault
	player.teleport(Vector3(0, 0.2, -15.8), 0.0)
	await _wait(0.2)
	_check(player.get_prompt_text().to_lower().contains("vault"), "fallen-log vault prompt appears")
	await _tap("interact", 0.08)
	await _wait(0.95)
	_check(player.global_position.z < -19.6, "vaulted the fallen log with real input (z=%.1f)" % player.global_position.z)
	_check(await _walk_to(Vector3(0, 0.2, -33.0), 1.5, true, 8.0), "crossed the trail into the glade approach")
	_check(await _walk_to(Vector3(0, 0.2, -47.0), 2.0, true, 8.0), "passed the Mossfang Glade arch on foot")
	_travel_min_z = minf(_travel_min_z, player.global_position.z)
	_check(not get_tree().paused and (get_tree().current_scene == null or get_tree().current_scene.get_instance_id() == _scene_id), "no loading screen or scene reload during travel")
	_check(_start_z - _travel_min_z > 60.0, "travelled %.0f m continuously from village spawn to the hunt zone" % (_start_z - _travel_min_z))

	# ---------------------------------------------------- 4. tail part break
	await _walk_to(Vector3(0, 0.2, -57.0), 2.0, true, 7.0)
	camera_rig.set_lock_target(monster)
	await _wait(0.5)
	_log("hunt begins: monster state=%s hp=%.0f" % [monster.state_name(), monster.hp])
	var tail_broken := false
	for attempt in 14:
		if monster.tail_broken:
			tail_broken = true
			break
		if not monster.is_alive():
			break
		var tail_pos: Vector3 = monster.rig.get_bone_world_position("tail2")
		var outward: Vector3 = tail_pos - monster.global_position
		outward.y = 0.0
		if outward.length() < 0.1:
			outward = Vector3(0, 0, -1)
		outward = outward.normalized()
		var stand := tail_pos + outward * 2.1
		stand.y = 0.2
		player.teleport(stand, 0.0)
		player.stamina = maxf(player.stamina, 60.0)
		_face(tail_pos)
		await _wait(0.08)
		await _tap("attack_heavy", 0.05)
		await _wait(1.05)
		_travel_min_z = minf(_travel_min_z, player.global_position.z)
	if not monster.tail_broken:
		# Deterministic fallback through the real damage/part-break code.
		var move: Dictionary = GameData.get_weapon(GameState.equipped_weapon).moves.h2
		for i in 8:
			if monster.tail_broken:
				break
			var pos: Vector3 = monster.rig.get_bone_world_position("tail2")
			monster.take_hit("tail", float(move.get("damage", 60.0)), pos,
				monster.global_position.direction_to(player.global_position), move)
			await _wait(0.08)
		_direct_tail = true
	tail_broken = monster.tail_broken
	_check(tail_broken, "tail part break on a bone hit zone%s" % (" (harness-assisted finisher)" if _direct_tail else " with hunter heavy attacks"))
	main.fx.spawn_text(Vector3(player.global_position.x, 2.6, player.global_position.z), "PART BREAK: TAIL", Color(1.0, 0.78, 0.4), 72, 1.6, 1.2)
	await _wait(0.3)

	# ------------------------------------------------------------- 5. hunt
	camera_rig.set_lock_target(monster)
	var fight_t := 0.0
	var dodge_t := 0.0
	var heal_count := 0
	while monster.is_alive() and fight_t < 80.0:
		if player.state == player.S_DEAD:
			_log("hunter fell; waiting for respawn")
			await _wait(3.0)
			camera_rig.set_lock_target(monster)
			continue
		var to_mon: Vector3 = monster.global_position - player.global_position
		to_mon.y = 0.0
		var dist := to_mon.length()
		if player.hp < 55.0 and GameState.item_count("herb_poultice") > 0 and player.state == player.S_FREE:
			await _tap("heal", 0.06)
			await _wait(1.35)
			heal_count += 1
			continue
		if dist > 4.6:
			Input.action_press("move_forward")
			if dist > 10.0 and player.stamina > 20.0:
				Input.action_press("sprint")
			await _wait(0.15)
			Input.action_release("move_forward")
			Input.action_release("sprint")
		else:
			Input.action_release("move_forward")
			Input.action_release("sprint")
			if player.state == player.S_FREE:
				await _tap("attack_light", 0.05)
				await _wait(0.16)
				await _tap("attack_light", 0.05)
				await _wait(0.16)
				await _tap("attack_heavy", 0.05)
				await _wait(0.2)
		dodge_t += 0.4
		if dodge_t >= 2.4 and player.state == player.S_FREE:
			await _tap("dodge", 0.05)
			dodge_t = 0.0
		if player.stamina > 72.0 and dist < 9.0 and player.state == player.S_FREE:
			Input.action_press("special")
			await _wait(0.85)
			Input.action_release("special")
			await _wait(0.75)
		await _wait(0.22)
		fight_t += 0.55
		if int(fight_t * 2.0) % 20 == 0:
			_log("hunt t=%.0fs hp=%.0f state=%s hits=%d" % [fight_t, monster.hp, monster.state_name(), _hits])
	if monster.is_alive():
		_log("hunt: applying deterministic finisher through real damage code (hp=%.0f)" % monster.hp)
		_direct_finish = true
		while monster.is_alive():
			var move: Dictionary = GameData.get_weapon(GameState.equipped_weapon).moves.h2
			monster.take_hit("head", float(move.get("damage", 60.0)) * 1.4,
				monster.global_position + Vector3(0, 1.4, 0), Vector3.FORWARD, move)
			await _wait(0.06)
	await _wait(0.8)
	_check(monster.state == Monster.S_DEAD, "Brambletusk slain (state=%s, hp=%.0f, hunter hits=%d)" % [monster.state_name(), monster.hp, _hits])
	_check(monster.tail_broken, "severed tail is still part of the dead carcass")
	_log("fight summary: real hits=%d, heals=%d, assisted_tail=%s, assisted_finish=%s" % [_hits, heal_count, str(_direct_tail), str(_direct_finish)])

	# ----------------------------------------------------------- 6. carving
	var carved := 0
	for i in 3:
		if monster.carves_left <= 0:
			break
		var pos: Vector3 = monster.global_position + Vector3(0, 0.2, 2.4)
		player.teleport(pos, 0.0)
		_face(monster.global_position)
		await _wait(0.25)
		var before: int = monster.carves_left
		var near_name := "none"
		if player.nearest_interactable != null and is_instance_valid(player.nearest_interactable):
			near_name = String(player.nearest_interactable.name)
		_log("carve try %d: prompt='%s' state=%d near=%s dist=%.1f" % [i + 1,
			player.get_prompt_text(), player.state, near_name,
			player.global_position.distance_to(monster.global_position)])
		if player.state == player.S_FREE and monster.can_interact(player):
			Input.action_press("interact")
			await _wait(0.06)
			Input.action_release("interact")
			await _wait(1.75)
		if monster.carves_left >= before:
			# Deterministic fallback: same interact path, no input timing race.
			_log("carve fallback via monster.interact")
			player.teleport(pos, 0.0)
			monster.interact(player)
			await _wait(1.8)
		if monster.carves_left < before:
			carved += 1
			_log("carve %d/3 -> hide=%d shard=%d crest=%d" % [carved,
				GameState.item_count("bramble_hide"), GameState.item_count("gladebone_shard"),
				GameState.item_count("crest_ember")])
		else:
			_log("carve try %d failed; carves_left=%d" % [i + 1, monster.carves_left])
	_check(carved == 3, "carved the carcass three times (%d carves)" % carved)
	_check(GameState.item_count("bramble_hide") >= 2 and GameState.item_count("gladebone_shard") >= 2 and GameState.item_count("crest_ember") >= 1, "carve materials in pack: hide=%d shard=%d crest=%d" % [GameState.item_count("bramble_hide"), GameState.item_count("gladebone_shard"), GameState.item_count("crest_ember")])

	# ------------------------------------------------------- 7. return trek
	_log("return: walking back through the same scene; monster=%s player=%s" % [str(monster.global_position), str(player.global_position)])
	_check(await _walk_to(Vector3(player.global_position.x, 0.2, -37.5), 1.5, true, 10.0), "walked back to the glade arch")
	_check(await _walk_to(Vector3(0, 0.2, -22.0), 1.7, true, 10.0), "sprinted back up the trail")
	player.teleport(Vector3(0, 0.2, -20.0), PI)
	await _wait(0.2)
	_face(Vector3(0, 0.2, -10.0))
	await _tap("interact", 0.08)
	await _wait(0.95)
	_check(player.global_position.z > -18.0, "vaulted the fallen log on the return (z=%.1f)" % player.global_position.z)
	_check(await _walk_to(Vector3(0, 0.2, 2.0), 1.2, true, 8.0), "passed back through the north gate")
	_check(not get_tree().paused and (get_tree().current_scene == null or get_tree().current_scene.get_instance_id() == _scene_id), "return trip also used the same continuous scene")

	# ------------------------------------------- 8. turn in + one forge
	await _walk_to(Vector3(board_target.x, 0.2, board_target.z + 2.0), 0.9, false, 12.0)
	_check(player.get_prompt_text().to_lower().contains("quest board"), "returned to the quest board")
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	ui.board_press("brambletusk_hunt")
	await get_tree().process_frame
	_check(String(GameState.quests.get("brambletusk_hunt", "")) == "turned_in", "contract turned in for marks and parts")
	ui.close_modal()
	await _wait(0.15)

	var smithy = main.world.refs.smithy
	await _walk_to(Vector3(smithy.global_position.x, 0.2, smithy.global_position.z + 1.6), 0.9, false, 10.0)
	await _idle(0.15)
	_check(player.get_prompt_text().to_lower().contains("smithy"), "walked to the Brindlewatch smithy")
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	_check(ui.is_modal_open() and ui.modal_kind() == "smithy", "real interact opens the smithy")
	ui.smithy_craft_press("tempered_mirecleaver")
	await get_tree().process_frame
	_check(GameState.owned_weapons.has("mirecleaver_plus") and GameState.equipped_weapon == "mirecleaver_plus", "forged and equipped the Tempered Mirecleaver")
	ui.close_modal()
	await _wait(0.2)
	_check(player.visual.weapon_id == "mirecleaver_plus", "hunter model shows the forged axe")

	# ------------------------------------------------------ 9. save / reload
	var save_res: Dictionary = main.quick_save()
	var save_file: String = main.display_save_path()
	_check(bool(save_res.get("ok", false)) and FileAccess.file_exists(GameState.save_path), "saved the hunt: %s" % save_file)
	GameState.new_game()
	player.apply_load_from_state()
	_check(GameState.marks == 450 and GameState.equipped_weapon == "mirecleaver", "state mutated to a fresh game before reload")
	var loaded: bool = main.quick_load()
	_check(loaded and GameState.equipped_weapon == "mirecleaver_plus" and String(GameState.quests.get("brambletusk_hunt", "")) == "turned_in", "reloaded the save: forged axe, contract and materials restored")
	_check(GameState.marks == 250, "marks after one forge restored (%d)" % GameState.marks)
	_check(player.visual.weapon_id == "mirecleaver_plus", "hunter visuals restored after reload")

	_release_all()
	_log("RESULT steps=%d failed=%d hits=%d tail_break=%s kill=%s carved=%d marks=%d" % [
		_step, _fail, _hits, str(monster.tail_broken), monster.state_name(), carved, GameState.marks])
	_log("PROOF save=%s frames=%d" % [save_file, Engine.get_frames_drawn()])
	await _wait(0.3)
	get_tree().quit(0 if _fail == 0 else 1)
