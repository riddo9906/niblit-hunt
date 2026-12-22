extends Node
## Windowed proof that a mount starts from real input: jump, air-attack the
## head, then press attack in each struggle window until the takedown.
## The harness only stages the hunter in front of the monster. Every jump,
## attack and struggle press goes through the real input actions.
## Run with:
##   godot --path . --resolution 1280x720 -- --drive-mount

var main
var player
var monster
var ui
var camera_rig
var _fail := 0
var _hits := 0
var _head_hits := 0
var _wall := 0.0
var _out := "res://proof/mount_drive"


func start(m) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _log(msg: String) -> void:
	print("[mountdrive] " + msg)


func _check(cond: bool, label: String) -> void:
	if cond:
		_log("PASS  %s" % label)
	else:
		_fail += 1
		_log("FAIL  %s" % label)


func _wait(seconds: float) -> void:
	var frames := int(ceil(seconds * 60.0))
	for i in frames:
		if is_inside_tree():
			await get_tree().physics_frame
	_wall += seconds


func _tap(action: String, hold: float = 0.05) -> void:
	Input.action_press(action)
	await _wait(hold)
	Input.action_release(action)
	await _wait(0.05)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		DirAccess.make_dir_recursive_absolute(_out)
		img.save_png("%s/%s.png" % [_out, name])
		_log("shot %s/%s.png" % [_out, name])


func _face(target: Vector3) -> void:
	var d: Vector3 = target - player.global_position
	d.y = 0.0
	if d.length_squared() < 0.001:
		return
	camera_rig.set_lock_target(null)
	camera_rig.set_yaw(atan2(-d.x, -d.z))


func _head() -> Vector3:
	return monster.rig.get_bone_world_position("head")


## One real jump attack from the ground in front of the monster.
func _jump_attack(dist: float, attack_delay: float) -> bool:
	var head := _head()
	var outward: Vector3 = player.global_position - monster.global_position
	outward.y = 0.0
	if outward.length() < 0.1:
		outward = Vector3(0, 0, 1)
	outward = outward.normalized()
	var stand: Vector3 = monster.global_position + outward * dist
	stand.y = 0.25
	player.teleport(stand, 0.0)
	player.stamina = 100.0
	await _wait(0.25)
	_face(_head())
	await _wait(0.08)
	Input.action_press("jump")
	await _wait(0.06)
	Input.action_release("jump")
	var guard := 0
	while player.is_on_floor() and guard < 40:
		await get_tree().physics_frame
		guard += 1
	await _wait(attack_delay)
	await _tap("attack_light", 0.06)
	var t := 0.0
	while t < 1.2:
		if player.state == player.S_MOUNT:
			return true
		await _wait(0.05)
		t += 0.05
	return player.state == player.S_MOUNT


func _run() -> void:
	await _wait(0.8)
	player = main.player
	monster = main.monster
	ui = main.ui
	camera_rig = main.camera_rig
	player.hit_landed.connect(func(_p, _d, part, _m, _k, _e):
		_hits += 1
		if String(part) == "head":
			_head_hits += 1)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.mounted = false
	monster.mount_cd = 0.0
	# Stage the hunter in the glade next to the monster, then stop touching the world.
	var anchor: Vector3 = monster.global_position
	player.teleport(Vector3(anchor.x, 0.25, anchor.z + 6.0), 0.0)
	await _wait(0.4)
	_log("start: player=%s monster=%s head_y=%.2f" % [str(player.global_position), str(monster.global_position), _head().y])

	# ------------------------------------------------ 1. real jump attack
	var started := false
	var attempt := 0
	for dist in [2.4, 2.8, 3.2, 2.0]:
		for delay in [0.18, 0.28, 0.10, 0.38]:
			if started:
				break
			attempt += 1
			started = await _jump_attack(float(dist), float(delay))
			_log("attempt %d: stand=%.1f m, attack after %.2f s -> state=%d mounted=%s hits=%d head_hits=%d head_dy=%.2f" % [
				attempt, float(dist), float(delay), player.state, str(monster.mounted), _hits, _head_hits,
				_head().y - player.global_position.y])
		if started:
			break
	_check(started, "a real jump attack on the head starts the mount (attempt %d)" % attempt)
	if not started:
		_log("RESULT mount_started=false hits=%d head_hits=%d" % [_hits, _head_hits])
		get_tree().quit(1)
		return
	await _wait(0.2)
	await _shot("mount_started")
	var spine: Vector3 = monster.rig.get_bone_world_position("spine")
	_check(player.is_mounting() and player.global_position.distance_to(spine) < 2.0,
		"the hunter rides the back (%.2f m from the spine)" % player.global_position.distance_to(spine))
	ui._process(0.0)
	_check(ui._mount_box.visible, "the mount gauge is on screen")

	# ------------------------------------------- 2. real struggle presses
	var hp_before: float = monster.hp
	var windows := 0
	var presses := 0
	var gauge_log: Array = []
	var result: Array = []
	player.mount_finished.connect(func(_m, takedown): result.append(takedown), CONNECT_ONE_SHOT)
	var guard := 0
	var struggle_ms := Time.get_ticks_msec()
	while player.is_mounting() and guard < 900:
		guard += 1
		await get_tree().physics_frame
		if player.mount_window_open:
			windows += 1
			gauge_log.append(snappedf(player.get_mount_ratio(), 0.01))
			if windows == 2:
				await _shot("mount_struggle")
			await _tap("attack_light", 0.04)
			presses += 1
	var struggle_s := (Time.get_ticks_msec() - struggle_ms) / 1000.0
	_log("struggle: windows=%d presses=%d gauge_before_press=%s frames=%d time=%.2fs" % [windows, presses, str(gauge_log), guard, struggle_s])
	_check(windows >= 3 and presses == windows, "every struggle window opened and took a real press (%d windows)" % windows)
	_check(result == [true], "filling the gauge ends in a takedown (result=%s)" % str(result))
	await _wait(0.1)
	await _shot("mount_takedown")
	var dmg: float = hp_before - monster.hp
	_check(dmg >= 100.0, "the takedown deals real damage (%.0f)" % dmg)
	_check(player.state == player.S_FREE and not monster.mounted, "the hunter is free and the monster is not ridden any more")
	_check(not player.is_mounting() and player.get_mount_ratio() == 0.0, "the gauge resets after the takedown")
	_check(monster.mount_cd > 0.0 and not monster.can_be_mounted(), "a ride cooldown follows the takedown (%.1f s)" % monster.mount_cd)
	_check(player.global_position.distance_to(monster.global_position) > 1.5, "the hunter steps off the monster (%.2f m)" % player.global_position.distance_to(monster.global_position))
	_log("RESULT mount_started=true windows=%d presses=%d takedown_damage=%.0f state=%d struggle_time=%.2fs" % [
		windows, presses, dmg, player.state, struggle_s])
	await _wait(0.4)
	get_tree().quit(0 if _fail == 0 else 1)
