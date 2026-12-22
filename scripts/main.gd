extends Node
## Entry point for the Niblit Hunt vertical slice. Builds the environment,
## seamless world, hunter, Brambletusk, UI, and selects a run mode:
##   (default)          normal play
##   --autoplay         scripted end-to-end playthrough proof
##   --test-systems     headless system checks
##   --perf-probe       rendered Vulkan FPS probe with screenshots
##   --capture-feel     windowed feel measurements and screenshots (hit stop, FOV, launcher, telegraph, mount)
##   --save-path=<p>    override save file path

var world: WorldBuilder
var player: HunterController
var camera_rig: HunterCamera
var monster: Monster
var monster2: Monster
var ui: GameUI
var fx: DamageNumbers
var vfx: VFXDirector
var _mode := "play"
var _vfx_enabled := true
var _perf_seconds := 20.0
var _out_dir := "res://proof"


func _ready() -> void:
	var save_override := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--autoplay":
			_mode = "autoplay"
		elif arg == "--test-systems":
			_mode = "tests"
		elif arg == "--perf-probe":
			_mode = "perf"
		elif arg == "--capture-feel":
			_mode = "feel"
		elif arg == "--feel-fight":
			_mode = "feelfight"
		elif arg == "--drive-mount":
			_mode = "mount"
		elif arg == "--no-vfx":
			_vfx_enabled = false
		elif arg.begins_with("--perf-seconds="):
			_perf_seconds = float(arg.trim_prefix("--perf-seconds="))
		elif arg.begins_with("--out-dir="):
			_out_dir = arg.trim_prefix("--out-dir=")
		elif arg.begins_with("--save-path="):
			save_override = arg.trim_prefix("--save-path=")
	if save_override != "":
		GameState.save_path = save_override
	print("[main] mode=%s engine=%s physics=%s save_path=%s" % [_mode, Engine.get_version_info().get("string", "?"), str(ProjectSettings.get_setting("physics/3d/physics_engine", "?")), GameState.save_path])

	GameState.new_game()
	_build_environment()
	_build_world_and_actors()
	_build_ui()

	if _mode == "autoplay":
		var driver_script := load("res://scripts/dev/playthrough_driver.gd")
		var driver = driver_script.new()
		driver.name = "PlaythroughDriver"
		add_child(driver)
		driver.start(self)
	elif _mode == "tests":
		var tests_script := load("res://scripts/dev/system_tests.gd")
		var tests = tests_script.new()
		tests.name = "SystemTests"
		add_child(tests)
		tests.start(self)
	elif _mode == "perf":
		var probe_script := load("res://scripts/dev/perf_probe.gd")
		var probe = probe_script.new()
		probe.name = "PerfProbe"
		add_child(probe)
		probe.start(self, _perf_seconds, _out_dir)
	elif _mode == "mount":
		var mount_script := load("res://scripts/dev/mount_drive.gd")
		var drive = mount_script.new()
		drive.name = "MountDrive"
		add_child(drive)
		drive.start(self)
	elif _mode == "feelfight":
		var ff_script := load("res://scripts/dev/feel_fight.gd")
		var ff = ff_script.new()
		ff.name = "FeelFight"
		add_child(ff)
		ff.start(self)
	elif _mode == "feel":
		var feel_script := load("res://scripts/dev/feel_capture.gd")
		var feel = feel_script.new()
		feel.name = "FeelCapture"
		add_child(feel)
		feel.start(self, _out_dir, String(_out_dir).get_file())
	else:
		camera_rig.set_gameplay_input(true)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var hdri = load("res://assets/kit/hdri/sky_day_1k.hdr")
	if hdri is Texture2D:
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = hdri
		pm.filter = true
		pm.energy_multiplier = 1.0
		sky.sky_material = pm
	else:
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.16, 0.34, 0.58)
		sm.sky_horizon_color = Color(0.62, 0.74, 0.70)
		sm.sky_curve = 0.12
		sm.sky_energy_multiplier = 1.0
		sm.ground_horizon_color = Color(0.45, 0.55, 0.45)
		sm.ground_bottom_color = Color(0.15, 0.21, 0.16)
		sm.ground_curve = 0.1
		sm.sun_angle_max = 14.0
		sm.sun_curve = 0.1
		sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.95
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.05
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = 0.12
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_bounce_feedback = 0.5
	env.sdfgi_min_cell_size = 0.2
	env.sdfgi_cascades = 4
	env.sdfgi_energy = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.78, 0.72)
	env.fog_light_energy = 0.85
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.2
	env.fog_aerial_perspective = 0.35
	env.fog_sun_scatter = 0.25
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.85, 0.9, 0.86)
	env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
	env.volumetric_fog_emission_energy = 0.0
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.2
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.85
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.04
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 85.0
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.5
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.5
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-24.0, 142.0, 0.0)
	fill.light_color = Color(0.58, 0.76, 0.92)
	fill.light_energy = 0.18
	fill.shadow_enabled = false
	add_child(fill)


func _build_world_and_actors() -> void:
	world = WorldBuilder.new()
	world.name = "World"
	add_child(world)

	var blender_set := BlenderSet.new()
	blender_set.name = "BlenderSetLoader"
	add_child(blender_set)
	blender_set.load_set(world)

	player = HunterController.new()
	player.name = "Hunter"
	add_child(player)
	player.global_position = world.refs.get("village_spawn", Vector3(0, 0.2, 20.5))
	player.rotation.y = 0.0
	player.respawn_point = player.global_position

	camera_rig = HunterCamera.new()
	camera_rig.name = "HunterCamera"
	add_child(camera_rig)
	camera_rig.yaw = 0.0
	camera_rig.pitch = -0.20
	camera_rig.setup(player)
	player.set_camera(camera_rig)

	monster = Monster.new()
	monster.name = "Brambletusk"
	monster.home_point = world.refs.get("monster_home", Vector3(0, 0.05, -64))
	monster.den_point = world.refs.get("den", Vector3(14, 0.05, -80.5))
	monster.position = world.refs.get("monster_spawn", Vector3(0, 0.15, -62))
	monster.target_player = player
	add_child(monster)

	monster2 = Monster.new()
	monster2.name = "Thornback"
	monster2.monster_id = "thornback"
	monster2.home_point = world.refs.get("monster_home", Vector3(0, 0.05, -64)) + Vector3(120, 0, -10)
	monster2.den_point = world.refs.get("den", Vector3(14, 0.05, -80.5)) + Vector3(120, 0, -10)
	monster2.position = world.refs.get("monster_spawn", Vector3(0, 0.15, -62)) + Vector3(120, 0, -10)
	monster2.target_player = player
	add_child(monster2)

	fx = DamageNumbers.new()
	fx.name = "DamageNumbers"
	add_child(fx)

	if _vfx_enabled:
		vfx = VFXDirector.new()
		vfx.name = "VFXDirector"
		add_child(vfx)
		vfx.set_follow_target(player)


func _build_ui() -> void:
	ui = GameUI.new()
	ui.name = "GameUI"
	add_child(ui)
	ui.player = player
	ui.monster = monster
	ui.camera_rig = camera_rig

	player.hit_landed.connect(_on_hit_landed)
	player.respawned.connect(_on_player_respawned)
	player.dodge_started.connect(_on_dodge_started)
	player.tackled.connect(_on_tackled)
	player.parried.connect(_on_parried)
	player.struggle_started.connect(_on_struggle_started)
	player.hurt.connect(_on_player_hurt)
	player.slammed.connect(_on_player_slam)
	monster.part_broken.connect(_on_part_broken)
	monster.attack_started.connect(_on_monster_attack.bind(monster))
	monster.enraged_started.connect(_on_monster_enraged)
	monster.died.connect(_on_monster_died.bind(monster))
	if monster2 != null:
		monster2.part_broken.connect(_on_part_broken)
		monster2.attack_started.connect(_on_monster_attack.bind(monster2))
		monster2.enraged_started.connect(_on_monster_enraged)
		monster2.died.connect(_on_monster_died.bind(monster2))
	ui.modal_changed.connect(_on_modal_changed)
	ui.request_save.connect(quick_save)
	ui.request_load.connect(quick_load)
	ui.request_quit.connect(_on_quit_requested)

	var board = world.refs.get("board", null)
	if board != null and board.has_signal("open_requested"):
		board.open_requested.connect(ui.open_quest_board)
	var smithy = world.refs.get("smithy", null)
	if smithy != null and smithy.has_signal("open_requested"):
		smithy.open_requested.connect(ui.open_smithy)
	var supply = world.refs.get("supply", null)
	if supply != null and supply.has_signal("open_requested"):
		supply.open_requested.connect(ui.open_supply_box)

	camera_rig.set_gameplay_input(true)


func _on_hit_landed(hit_pos: Vector3, amount: int, part: String, zone_mult: float, killed: bool, enraged: bool) -> void:
	fx.spawn_hit(hit_pos, amount, part, zone_mult, killed, enraged)
	if vfx != null:
		vfx.spawn_hit(hit_pos, part, amount, killed, enraged)


func _on_part_broken(part: String, pos: Vector3) -> void:
	if vfx != null:
		vfx.spawn_part_break(pos)
	if part == "tail":
		var tail_point := world.spawn_severed_tail(pos)
		if vfx != null:
			vfx.spawn_part_break(tail_point.global_position + Vector3(0, 1.0, 0))
		fx.spawn_text(Vector3(tail_point.global_position.x, 2.2, tail_point.global_position.z), "TAIL SEVERED", Color(1.0, 0.78, 0.4), 84, 1.8, 1.4)


func _on_dodge_started(pos: Vector3, dir: Vector3) -> void:
	if vfx != null:
		vfx.spawn_dodge(pos, dir)


func _on_parried(pos: Vector3) -> void:
	if vfx != null:
		vfx.spawn_parry(pos)


func _on_tackled(pos: Vector3, dir: Vector3) -> void:
	if vfx != null:
		vfx.spawn_dodge(pos, dir)


func _on_struggle_started(_monster, _kind: String) -> void:
	if vfx != null:
		vfx.spawn_parry(player.global_position + Vector3(0, 1.2, 0))


func _on_player_hurt(pos: Vector3, _amount: int) -> void:
	if vfx != null:
		vfx.spawn_player_hurt(pos)


func _on_player_slam(pos: Vector3) -> void:
	if vfx != null:
		vfx.spawn_slam(pos, 4.5)


func _on_monster_attack(attack_id: String, mon) -> void:
	if vfx == null or mon == null or not is_instance_valid(mon):
		return
	var atk: Dictionary = mon.current_attack
	var radius := float(atk.get("aoe_radius", 4.2))
	var tele := float(atk.get("telegraph", 0.8))
	vfx.spawn_attack_telegraph(mon.global_position, attack_id, radius, tele, bool(atk.get("unblockable", false)))


func _on_monster_enraged(pos: Vector3) -> void:
	if vfx != null:
		vfx.spawn_enrage(pos)


func _on_monster_died(_mode: String, mon) -> void:
	if vfx != null and mon != null and is_instance_valid(mon):
		vfx.spawn_death(mon.global_position)


func _on_player_respawned() -> void:
	if monster != null and is_instance_valid(monster):
		monster.reset_after_player_death()
	if monster2 != null and is_instance_valid(monster2):
		monster2.reset_after_player_death()
	camera_rig.set_lock_target(null)


func _on_modal_changed(open: bool) -> void:
	if camera_rig != null:
		camera_rig.set_gameplay_input(not open)


func _on_quit_requested() -> void:
	get_tree().paused = false
	get_tree().quit(0)


# ------------------------------------------------------------- save / load

func display_save_path() -> String:
	var p := GameState.save_path
	if p.begins_with("res://"):
		return ProjectSettings.globalize_path(p)
	return p


func quick_save() -> Dictionary:
	player.sync_to_game_state()
	GameState.monster_snapshot = monster.save_snapshot()
	if monster2 != null and is_instance_valid(monster2):
		GameState.monster2_snapshot = monster2.save_snapshot()
	var res := GameState.save_game()
	if bool(res.get("ok", false)):
		GameState.message.emit("Game saved.", Color(0.72, 0.92, 0.78))
		if ui.is_modal_open() and ui.modal_kind() == "pause":
			ui.set_pause_note("Saved to " + display_save_path())
	else:
		GameState.message.emit("Save failed: could not write " + display_save_path(), Color(0.95, 0.5, 0.4))
	return res


func quick_load() -> bool:
	if ui.is_modal_open():
		ui.close_modal()
	var data := GameState.load_game()
	if data.is_empty():
		return false
	player.apply_load_from_state()
	var qid := "brambletusk_hunt"
	if not GameState.quests.has(qid):
		for q in GameState.quests:
			qid = String(q)
			break
	var status := String(GameState.quests.get(qid, "available")) if GameState.quests.has(qid) else "available"
	var snap: Dictionary = data.get("monster", {})
	if status == "available" or snap.is_empty():
		# Fresh contract state: reset the monster completely.
		monster.remove_from_group("interactable")
		monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
		monster.tail_broken = false
		monster.tail_hp = monster.tail_max_hp
		monster.rig.set_tail_zones_enabled(true)
		monster.hp = monster.max_hp
		monster.enraged = false
		monster.rig.set_enraged(false)
	else:
		monster.restore_snapshot(snap)
	if monster2 != null and is_instance_valid(monster2):
		var snap2: Dictionary = data.get("monster2", {})
		var qid2 := "thornback_hunt"
		var status2 := String(GameState.quests.get(qid2, "available")) if GameState.quests.has(qid2) else "available"
		if status2 == "available" or snap2.is_empty():
			monster2.remove_from_group("interactable")
			monster2.restore_snapshot({"hp": monster2.max_hp, "dead": false, "captured": false, "tail_broken": false})
			monster2.tail_broken = false
			monster2.tail_hp = monster2.tail_max_hp
			monster2.rig.set_tail_zones_enabled(true)
			monster2.hp = monster2.max_hp
			monster2.enraged = false
			monster2.rig.set_enraged(false)
		else:
			monster2.restore_snapshot(snap2)
	camera_rig.set_lock_target(null)
	camera_rig.set_yaw(player.rotation.y)
	camera_rig.set_pitch(-0.20)
	GameState.message.emit("Game loaded from " + display_save_path() + ".", Color(0.72, 0.92, 0.78))
	return true
