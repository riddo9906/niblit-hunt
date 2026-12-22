extends Node
## Feel capture harness for the tuning pass. It measures the numbers behind the
## feel (hit stop, sprint and lock-on FOV, launcher arc, monster telegraph) and
## saves screenshots so a before and an after run can be compared side by side.
## Run windowed:
##   godot --path . --resolution 1280x720 -- --capture-feel --out-dir=res://proof/feel_after

var main
var player
var monster
var camera_rig
var _out_dir := "res://proof/feel"
var _tag := "run"
var _shots: Array[String] = []
var _report: Dictionary = {}


func start(m, out_dir: String, tag: String) -> void:
	main = m
	_out_dir = out_dir
	_tag = tag
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _wait(seconds: float) -> void:
	var frames := int(ceil(seconds * float(Engine.physics_ticks_per_second)))
	for i in frames:
		await get_tree().physics_frame


func _tick() -> float:
	return 1.0 / float(Engine.physics_ticks_per_second)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path(_out_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("%s_%s.png" % [_tag, name])
	var err := img.save_png(path)
	if err == OK:
		_shots.append(path)
		print("[feel] shot " + path)
	else:
		print("[feel] shot FAILED %s err=%d" % [path, err])


func _setup_glade() -> void:
	GameState.accept_quest("brambletusk_hunt")
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -58.0)
	monster.rotation.y = 0.0
	monster.hp = monster.max_hp
	player.reset_to_free()
	player.hp = player.max_hp
	player.stamina = 100.0
	player.special_cd = 0.0
	player.teleport(Vector3(0, 0.2, -52.0), 0.0)
	camera_rig.set_yaw(0.0)
	camera_rig.set_pitch(-0.16)
	camera_rig.set_lock_target(null)
	await _wait(0.4)


func _measure_sprint_fov() -> void:
	player.teleport(Vector3(0, 0.2, -40.0), 0.0)
	camera_rig.set_lock_target(null)
	player.stamina = 100.0
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(1.3)
	_report["fov_walk_target"] = 66.0
	_report["fov_sprint"] = snappedf(camera_rig._camera.fov, 0.01)
	_report["sprint_speed"] = snappedf(player.get_planar_speed(), 0.01)
	await _shot("sprint_fov")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _wait(0.5)


func _measure_lock_fov() -> void:
	player.teleport(Vector3(0, 0.2, -52.0), 0.0)
	camera_rig.set_lock_target(monster)
	await _wait(1.1)
	_report["fov_lock"] = snappedf(camera_rig._camera.fov, 0.01)
	await _shot("lock_fov")
	camera_rig.set_lock_target(null)
	await _wait(0.4)


func _measure_launcher() -> void:
	# Freeze the monster so both runs hit the same test dummy pose.
	monster.set_physics_process(false)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -58.0)
	monster.rotation.y = 0.0
	player.teleport(Vector3(0, 0.2, -55.4), 0.0)
	player.stamina = 100.0
	camera_rig.set_yaw(0.0)
	await _wait(0.2)
	var base_y: float = monster.global_position.y
	Input.action_press("launcher")
	await _wait(0.05)
	Input.action_release("launcher")
	# The hit lands on the active frames; enable physics so the lift can show.
	var lift_t := 0.0
	var peak_launch := 0.0
	while lift_t < 0.7 and peak_launch <= 0.0:
		await get_tree().physics_frame
		lift_t += _tick()
		peak_launch = maxf(peak_launch, monster.launch_vel)
	monster.set_physics_process(true)
	base_y = monster.global_position.y
	_report["launch_force"] = snappedf(peak_launch, 0.01)
	var apex := base_y
	var air_t := 0.0
	var peak_hitstop := 0.0
	var lift_at := -1.0
	var elapsed := 0.0
	while elapsed < 2.2:
		await get_tree().physics_frame
		elapsed += _tick()
		peak_hitstop = maxf(peak_hitstop, player.hitstop_t)
		apex = maxf(apex, monster.global_position.y)
		if monster.global_position.y > base_y + 0.4:
			if lift_at < 0.0:
				lift_at = elapsed
			air_t += _tick()
		if elapsed > 0.5 and monster.global_position.y <= base_y + 0.05 and air_t > 0.0:
			break
	_report["launcher_apex"] = snappedf(apex - base_y, 0.01)
	_report["launcher_air_time"] = snappedf(air_t, 0.01)
	_report["hitstop_launcher"] = snappedf(peak_hitstop, 0.001)
	monster.set_physics_process(false)
	await _shot("launcher_air")
	# Heavy hit stop on a solid hit.
	player.teleport(Vector3(0, 0.2, -56.6), 0.0)
	player.stamina = 100.0
	await _wait(1.2)
	var heavy_peak := 0.0
	Input.action_press("attack_heavy")
	await _wait(0.05)
	Input.action_release("attack_heavy")
	var ht := 0.0
	while ht < 1.2:
		await get_tree().physics_frame
		ht += _tick()
		heavy_peak = maxf(heavy_peak, player.hitstop_t)
	_report["hitstop_heavy"] = snappedf(heavy_peak, 0.001)


func _measure_telegraph() -> void:
	monster.restore_snapshot({"hp": monster.max_hp * 0.9, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -58.0)
	monster.rotation.y = 0.0
	monster.enraged = false
	monster.rig.set_enraged(false)
	monster.adapt["feint_chance"] = 0.0
	monster.adapt["lag_chance"] = 0.0
	monster.adapt["combo_chain"] = 0
	monster.attack_cooldown = 0.0
	monster.set_physics_process(true)
	player.teleport(Vector3(0, 0.2, -55.2), 0.0)
	await _wait(0.2)
	var attacks: Dictionary = monster.data.get("attacks", {})
	var tele := {}
	for aid in ["tusk_lunge", "crest_slam"]:
		tele[aid] = float(attacks.get(aid, {}).get("telegraph", 0.0))
	monster._start_attack("crest_slam")
	await _wait(0.30)
	_report["telegraph_phase_at_shot"] = monster.attack_phase
	await _shot("telegraph_slam")
	monster._enter_chase()
	await _wait(0.2)
	_report["telegraph"] = tele
	_report["rage_telegraph_mult"] = float(monster.data.get("rage_telegraph_mult", 1.0))


func _measure_styles() -> void:
	player.set_style("aerial", false)
	player.teleport(Vector3(0, 0.2, -54.0), 0.0)
	camera_rig.set_lock_target(monster)
	await _wait(0.6)
	await _shot("style_aerial_hud")
	_report["style"] = player.get_style_name()
	_report["art_slots"] = player.get_art_slots()
	_report["hud_style_text"] = main.ui._style_label.text
	_report["hud_art_text"] = main.ui._finisher_label.text
	player.set_style("guild", false)
	camera_rig.set_lock_target(null)
	await _wait(0.3)


func _measure_mount() -> void:
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -58.0)
	monster.rotation.y = 0.0
	monster.mounted = false
	monster.mount_cd = 0.0
	player.reset_to_free()
	player.stamina = 100.0
	player.global_position = monster.rig.get_bone_world_position("head") + Vector3(0, 1.4, 2.2)
	await _wait(0.05)
	player.state = player.S_ATTACK
	player._attack_context = "jump"
	var ok: bool = player._start_mount(monster, "head")
	_report["mount_started"] = ok
	await _wait(0.2)
	await _shot("mount_gauge")
	var pressed := 0
	var guard := 0
	while player.is_mounting() and guard < 900:
		await get_tree().physics_frame
		guard += 1
		if player.mount_window_open:
			Input.action_press("attack_light")
			await get_tree().physics_frame
			await get_tree().physics_frame
			Input.action_release("attack_light")
			pressed += 1
	_report["mount_windows_hit"] = pressed
	_report["mount_gauge_at_end"] = snappedf(player.get_mount_ratio(), 0.01)
	await _wait(0.3)
	await _shot("mount_takedown")
	monster.mount_cd = 0.0
	player.reset_to_free()


func _run() -> void:
	player = main.player
	monster = main.monster
	camera_rig = main.camera_rig
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait(1.0)
	await _setup_glade()
	await _measure_sprint_fov()
	await _measure_lock_fov()
	await _measure_launcher()
	await _measure_telegraph()
	await _measure_styles()
	await _measure_mount()
	_report["shots"] = _shots
	_report["tag"] = _tag
	var path := ProjectSettings.globalize_path(_out_dir).path_join("%s_report.json" % _tag)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_report, "  "))
		f.close()
	print("[feel] REPORT " + JSON.stringify(_report))
	print("[feel] RESULT ok")
	await _wait(0.2)
	get_tree().quit(0)
