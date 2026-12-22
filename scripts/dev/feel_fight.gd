extends Node
## Windowed real-fight feel pass: sprint approach, lock-on, a heavy hit (hit stop),
## a launcher (air juggle), and a dodge of a telegraph. Takes screenshots so the
## tuned feel can be judged. Run:
##   godot --path . --resolution 1280x720 -- --feel-fight

var main
var player
var monster
var camera_rig
var ui
var _out := "res://proof/feel_fight"


func start(m) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _wait(seconds: float) -> void:
	var frames := int(ceil(seconds * 60.0))
	for i in frames:
		await get_tree().physics_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	img.save_png("%s/%s.png" % [ProjectSettings.globalize_path(_out), name])
	print("[feelfight] shot " + name)


func _tap(action: String, hold: float = 0.06) -> void:
	Input.action_press(action)
	await _wait(hold)
	Input.action_release(action)
	await _wait(0.08)


func _run() -> void:
	await _wait(0.8)
	player = main.player
	monster = main.monster
	camera_rig = main.camera_rig
	ui = main.ui
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -58.0)
	monster.rotation.y = 0.0
	player.reset_to_free()
	player.hp = player.max_hp
	player.stamina = 100.0
	player.teleport(Vector3(0, 0.2, -46.0), 0.0)
	camera_rig.set_yaw(0.0)
	camera_rig.set_pitch(-0.16)
	camera_rig.set_lock_target(null)
	await _wait(0.5)
	# 1. sprint approach
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(1.0)
	await _shot("sprint_approach")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _wait(0.3)
	# 2. lock on
	camera_rig.set_lock_target(monster)
	await _wait(0.8)
	await _shot("lock_on")
	# 3. heavy hit (hit stop)
	player.teleport(Vector3(0, 0.2, -55.8), 0.0)
	await _wait(0.2)
	Input.action_press("attack_heavy")
	await _wait(0.06)
	Input.action_release("attack_heavy")
	await _wait(0.25)
	await _shot("heavy_hitstop")
	# 4. launcher
	player.stamina = 100.0
	await _wait(0.6)
	Input.action_press("launcher")
	await _wait(0.06)
	Input.action_release("launcher")
	await _wait(0.6)
	await _shot("launcher")
	# 5. dodge a telegraph
	monster._start_attack("crest_slam")
	await _wait(0.6)
	Input.action_press("dodge")
	await _wait(0.06)
	Input.action_release("dodge")
	await _wait(0.4)
	await _shot("dodge_telegraph")
	await _wait(0.6)
	print("[feelfight] RESULT ok")
	get_tree().quit(0)
