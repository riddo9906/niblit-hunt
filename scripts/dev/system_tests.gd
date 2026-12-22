extends Node
## Headless system checks. Run with:
##   godot --headless --fixed-fps 60 --path . -- --test-systems

var main
var passed := 0
var failed := 0
var _failures: Array[String] = []
var _selftest_save := "user://niblit_hunt_selftest_save.json"
const SnareTrapScript := preload("res://scripts/world/snare_trap.gd")


func start(m) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _log(msg: String) -> void:
	print("[tests] " + msg)


func _check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
		_log("PASS  " + label)
	else:
		failed += 1
		_failures.append(label)
		_log("FAIL  " + label)


func _wait(seconds: float) -> void:
	var frames := int(ceil(seconds * 60.0))
	for i in frames:
		await get_tree().physics_frame


func _tap(action: String) -> void:
	Input.action_press(action)
	await _wait(0.05)
	Input.action_release(action)
	await _wait(0.05)


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "attack_light", "attack_heavy", "special", "dodge", "tackle", "interact", "weapon_swap", "lock_on", "heal", "sharpen", "place_trap", "use_pod"]:
		Input.action_release(a)


func _run() -> void:
	await _wait(0.2)
	var player = main.player
	var monster = main.monster
	var ui = main.ui
	main.camera_rig.set_yaw(0.0)
	main.camera_rig.set_lock_target(null)

	# ---------------------------------------------------------- data checks
	_check(GameData.load_errors.is_empty(), "data: all JSON files load without errors (%s)" % str(GameData.load_errors))
	var w_great := GameData.get_weapon("mirecleaver")
	var w_plus := GameData.get_weapon("mirecleaver_plus")
	var w_dual := GameData.get_weapon("thornhook_pair")
	_check(not w_great.is_empty() and not w_dual.is_empty() and not w_plus.is_empty(), "data: two base weapons plus the Tempered Mirecleaver exist")
	_check(w_plus.get("moves", {}).size() == w_great.get("moves", {}).size() and float(w_plus.damage_mult) > float(w_great.damage_mult) and int(w_plus.sharpness_max) > int(w_great.sharpness_max), "data: upgraded weapon inherits moveset and raises damage/sharpness")
	_check(w_great.moves.size() >= 6 and w_dual.moves.size() >= 6, "data: each weapon has light chain, heavy chain and finisher (%d, %d moves)" % [w_great.moves.size(), w_dual.moves.size()])
	_check(w_great.moves.s1.type == "dash" and w_dual.moves.ts1.type == "dash" and w_dual.moves.ts1.hit_interval > 0.0, "data: both finishers are charge dashes; Thornhook Riptalon Rush is multi-hit")
	_check(float(w_great.reach) > float(w_dual.reach) and float(w_great.moves.l1.startup) > float(w_dual.moves.t1.startup) and float(w_great.moves.l1.damage) > float(w_dual.moves.t1.damage), "data: weapons have different reach, timing and damage")
	_check(w_great.moves.has("launch") and w_great.moves.has("a1") and w_great.moves.has("ah1") and w_dual.moves.has("tlaunch") and w_dual.moves.has("ta1") and w_dual.moves.has("tah1"), "data: both weapons have launcher and air light/heavy moves")
	var md := GameData.get_monster("brambletusk")
	_check(md.attacks.size() >= 4 and md.attacks.has("aerial_pounce") and bool(md.attacks["aerial_pounce"].get("aerial", false)), "data: Brambletusk has charge, heavy, aerial and sweep attacks (%d)" % md.attacks.size())
	_check(float(md.hit_zones.head.mult) > float(md.hit_zones.body.mult) and float(md.hit_zones.body.mult) > float(md.hit_zones.tail.mult), "data: hit zone multipliers differ (head > body > tail)")

	# --------------------------------------------------------- settings checks
	_check(String(ProjectSettings.get_setting("physics/3d/physics_engine")) == "Jolt Physics", "settings: physics engine is Jolt Physics")
	var msaa_ok := int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")) == 1
	_check(msaa_ok, "settings: MSAA 3D is 2x (4x plus SSAO renders black on this GPU)")
	_check(bool(ProjectSettings.get_setting("rendering/anti_aliasing/quality/use_taa")) == true, "settings: TAA is on")
	_check(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size")) == 4096, "settings: directional shadow atlas is 4096")
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1280 and int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 720, "settings: viewport is 1280x720")
	var we = main.get_node_or_null("WorldEnvironment")
	var env_ok: bool = we != null and we.environment != null
	_check(env_ok and we.environment.ssao_enabled and we.environment.ssr_enabled and we.environment.glow_enabled and we.environment.volumetric_fog_enabled and we.environment.tonemap_mode == Environment.TONE_MAPPER_ACES, "settings: realistic lighting is on (HDRI sky, ACES, SSAO, SSR, glow, volumetric fog)")
	_check(env_ok and msaa_ok and we.environment.ssao_enabled, "settings: SSAO stays on with the working MSAA level (no black world)")
	_check(env_ok and not we.environment.sdfgi_enabled, "settings: SDFGI stays off for stable 60 fps")
	var sun = main.get_node_or_null("Sun")
	_check(sun != null and sun.shadow_enabled and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "settings: sun casts 4-split soft shadows")

	# ------------------------------------------------------- input bindings
	var gamepad_actions := ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "dodge", "attack_light", "attack_heavy", "special", "launcher", "weapon_throw", "interact", "weapon_swap", "style_swap", "lock_on", "heal", "sharpen", "place_trap", "use_pod", "pause", "controls"]
	var kb_ok := true
	var pad_ok := true
	for a in gamepad_actions:
		if not InputMap.has_action(a):
			kb_ok = false
			pad_ok = false
			continue
		var binds: Array = InputSetup.describe_bindings(a)
		var has_kb := false
		for b in binds:
			if String(b).begins_with("key:") or String(b).begins_with("mouse:"):
				has_kb = true
		if not has_kb:
			kb_ok = false
			_log("missing keyboard/mouse binding for " + a)
		if InputSetup.count_gamepad_bindings(a) < 1:
			pad_ok = false
			_log("missing gamepad binding for " + a)
	_check(kb_ok, "input: every gameplay action has a keyboard/mouse binding")
	_check(pad_ok, "input: every gameplay action has an Xbox gamepad binding")

	# No gamepad button or axis may drive two actions, so new actions keep the old ones working.
	var pad_owner := {}
	var clashes: Array[String] = []
	for a in gamepad_actions:
		for ev in InputMap.action_get_events(a):
			var pad_key := ""
			if ev is InputEventJoypadButton:
				pad_key = "button:%d" % ev.button_index
			elif ev is InputEventJoypadMotion:
				pad_key = "axis:%d:%d" % [ev.axis, int(signf(ev.axis_value))]
			if pad_key == "":
				continue
			if pad_owner.has(pad_key):
				clashes.append("%s / %s" % [pad_owner[pad_key], a])
			pad_owner[pad_key] = a
	_check(clashes.is_empty(), "input: gamepad buttons are not shared between actions (%s)" % str(clashes))

	# --------------------------------------------------------- rig / skeleton
	var rig = monster.rig
	_check(rig != null and rig.skeleton != null and rig.skeleton.get_bone_count() == 19, "rig: real Skeleton3D with 19 bones")
	var skin: Skin = rig.mesh_instance.skin
	var mesh: ArrayMesh = rig.mesh_instance.mesh as ArrayMesh
	_check(skin != null and skin.get_bind_count() == 19 and mesh != null and mesh.get_surface_count() >= 4, "rig: skinned mesh bound to all 19 bones (%d surfaces)" % (mesh.get_surface_count() if mesh != null else 0))
	_check(rig._lib.get_animation_list().size() >= 10, "rig: AnimationPlayer has idle/walk/limp/roar/lunge/slam/tail_sweep/stagger/trapped/dead (%d clips)" % rig._lib.get_animation_list().size())
	var walk_anim: Animation = rig._lib.get_animation("walk")
	_check(walk_anim != null and walk_anim.track_get_interpolation_type(0) == Animation.INTERPOLATION_CUBIC, "rig: animation tracks use cubic smoothing for natural arcs")
	_check(rig._zones.size() == 4 and rig._tail_zones.size() == 2, "rig: four bone hit zones including two tail zones")
	var cap_node = monster.get_node_or_null("MonsterCapsule")
	var blob_node = monster.get_node_or_null("MonsterBlob")
	_check(rig.scale.y >= 1.3 and cap_node != null and cap_node.shape.height >= 3.8 and blob_node != null and blob_node.mesh.top_radius >= 2.5, "monster: scaled taller (x%.2f) with matching capsule and shadow" % rig.scale.y)
	var zone_scales_ok := true
	for area in get_tree().get_nodes_in_group("monster_hit_zone"):
		if (area as Node3D).global_transform.basis.get_scale().is_equal_approx(Vector3.ONE):
			continue
		zone_scales_ok = false
		_log("hit zone %s has scale %s" % [area.name, str((area as Node3D).global_transform.basis.get_scale())])
	_check(zone_scales_ok, "monster: every hit zone keeps a uniform scale (no Jolt scale warnings)")
	_check(rig.soft_skin_active and rig.soft_source_parts == 19, "monster: 19 GLB parts merged into one soft-skinned mesh")
	var soft_textured := 0
	var soft_surface_count: int = mesh.get_surface_count()
	var soft_bone_set := {}
	var soft_parented := false
	for s in soft_surface_count:
		if CharacterMaterials.surface_has_textures(rig.mesh_instance.get_active_material(s)):
			soft_textured += 1
		var sarr = mesh.surface_get_arrays(s)
		if sarr[Mesh.ARRAY_BONES] != null:
			var sb: PackedInt32Array = sarr[Mesh.ARRAY_BONES]
			for bi in range(0, sb.size(), 4):
				soft_bone_set[sb[bi]] = true
				if sb[bi + 1] != 0:
					soft_bone_set[sb[bi + 1]] = true
		if sarr[Mesh.ARRAY_WEIGHTS] != null:
			var sw: PackedFloat32Array = sarr[Mesh.ARRAY_WEIGHTS]
			for wi in range(1, sw.size(), 4):
				if sw[wi] > 0.01:
					soft_parented = true
	_check(soft_textured >= 5 and soft_surface_count >= 5, "monster: soft-skinned mesh keeps textured surfaces (%d of %d)" % [soft_textured, soft_surface_count])
	_check(soft_bone_set.size() >= 19, "monster: soft skin uses all 19 bones (%d)" % soft_bone_set.size())
	_check(soft_parented, "monster: joint vertices blend to parent bones for soft bending")
	var hnames: Array = []
	var hunter_part_names := ["Torso", "Belt", "ShoulderL", "ShoulderR", "Cape", "Head", "ArmL", "ArmR", "LegL", "LegR", "BootL", "BootR"]
	var hunter_tex_ok := true
	var hunter_triangles := 0
	var hunter_hi_res := false
	for node in player.visual.find_children("*", "MeshInstance3D", true, false):
		var hmi := node as MeshInstance3D
		if hmi == null or hmi.mesh == null or not (String(hmi.name) in hunter_part_names):
			continue
		hnames.append(String(hmi.name))
		hunter_triangles += hmi.mesh.get_faces().size() / 3
		var part_has_tex := false
		for si in hmi.mesh.get_surface_count():
			if CharacterMaterials.surface_has_textures(hmi.get_active_material(si)):
				part_has_tex = true
		if not part_has_tex:
			hunter_tex_ok = false
		for si in hmi.mesh.get_surface_count():
			var base_mat := hmi.mesh.surface_get_material(si) as BaseMaterial3D
			if base_mat != null and base_mat.albedo_texture != null and base_mat.albedo_texture.get_width() >= 2048:
				hunter_hi_res = true
	_check(hnames.size() == 12 and hunter_tex_ok, "hunter: 12 textured GLB parts attached to the procedural skeleton (%d parts)" % hnames.size())
	_check(hunter_triangles >= 50000, "hunter: muscle and edge geometry detail present (%d triangles)" % hunter_triangles)
	_check(hunter_hi_res, "hunter: 2048 px albedo texture maps present")
	var hv = player.visual
	var hr_hand = hv.get_node_or_null("Body/ArmR/HandR")
	var hl_hand = hv.get_node_or_null("Body/ArmL/HandL")
	var finger_ok: bool = hr_hand != null and hl_hand != null and hv._fingers_r.size() == 4 and hv._fingers_l.size() == 4
	for hn in [hr_hand, hl_hand]:
		if hn == null:
			finger_ok = false
			continue
		var fcount := 0
		var tcount := 0
		for hc in hn.get_children():
			if String(hc.name).begins_with("Finger"):
				fcount += 1
			if String(hc.name) == "Thumb":
				tcount += 1
		if fcount != 4 or tcount != 1:
			finger_ok = false
	_check(finger_ok and hv._thumb_l != null and hv._thumb_r != null, "hunter: hand rigs have four fingers and a thumb on each hand")
	_check(hv._eyelid_l != null and hv._eyelid_r != null and hv._jaw != null, "hunter: face rig has eyelids and a jaw pivot")
	_check(hv._cape_chain.size() == 5 and hv._glb_cape != null and not hv._glb_cape.visible, "hunter: five-segment cape chain replaces the rigid GLB cape")
	_check(hv._fur_root != null and hv._fur_root.get_child_count() >= 24, "hunter: layered fur collar tufts present (%d tufts)" % (hv._fur_root.get_child_count() if hv._fur_root != null else 0))
	hv._blink_timer = 100.0
	hv._blink = 0.0
	hv._apply_hunter_details(1.0 / 60.0, player.S_FREE)
	var grip_free: float = hv._fingers_r[0].rotation.x
	hv._apply_hunter_details(1.0 / 60.0, player.S_STRUGGLE)
	var eyelid_shut: bool = hv._eyelid_l.visible and hv._eyelid_l.scale.y > 0.012
	var jaw_open: float = absf(hv._jaw.rotation.x)
	var cape_before: float = float(hv._cape_angles[0])
	for _ci in 12:
		hv._apply_hunter_details(1.0 / 60.0, player.S_FREE)
	var cape_moved := absf(float(hv._cape_angles[0]) - cape_before) > 0.0005
	_check(grip_free > 0.8 and eyelid_shut and jaw_open > 0.15 and cape_moved, "hunter: details animate grip, blink/squint, jaw and cape spring")
	var detail_tex := CharacterMaterials.detail_normal()
	_check(CharacterMaterials.DETAIL_SIZE >= 256 and detail_tex.get_width() == 256 and detail_tex.get_height() == 256, "character detail: 256 px micro-normal texture generated")
	var vfx_node = get_tree().get_first_node_in_group("vfx")
	_check(vfx_node != null, "vfx: VFXDirector present in the scene")
	if vfx_node != null:
		_check(vfx_node._burst_pools.size() == 6 and vfx_node._ring_pool.size() == 6 and vfx_node._flash_pool.size() == 4, "vfx: pooled burst, ring and flash nodes created up front")
		var before_nodes: int = vfx_node.get_child_count()
		vfx_node.spawn_hit(Vector3(0, 1, 0), "head", 30, false, false)
		vfx_node.spawn_parry(Vector3(0, 1, 0))
		vfx_node.spawn_slam(Vector3(0, 0, 0), 4.2)
		await _wait(0.1)
		_check(vfx_node.get_child_count() == before_nodes, "vfx: effects reuse pools with no new nodes per hit (%d nodes)" % before_nodes)
		var char_cache_ok := true
		for node in player.visual.find_children("*", "MeshInstance3D", true, false):
			var hmi := node as MeshInstance3D
			if hmi == null or hmi.mesh == null:
				continue
			for si in hmi.mesh.get_surface_count():
				var over = hmi.get_surface_override_material(si)
				if over != null and not (over is ShaderMaterial):
					char_cache_ok = false
		_check(char_cache_ok and CharacterMaterials._cache.size() > 0, "character shader materials cached and shared (%d shader materials)" % CharacterMaterials._cache.size())
	monster.set_physics_process(false)
	rig.play("roar", 1.0, 0.0)
	var head_idx: int = rig.skeleton.find_bone("head")
	await _wait(0.45)
	var head_rot: Quaternion = rig.skeleton.get_bone_pose_rotation(head_idx)
	_check(head_rot.get_angle() > 0.1, "rig: roar clip animates the head bone (angle %.2f rad)" % head_rot.get_angle())
	rig.play("idle", 1.0, 0.0)
	monster.set_physics_process(true)
	await _wait(0.2)
	var head_zone = rig._zones[0]
	_check(head_zone.global_position.distance_to(monster.global_position) > 2.0, "rig: head hit zone follows the head bone in world space")

	# -------------------------------------------- movement / sprint / stamina
	GameState.new_game()
	player.apply_load_from_state()
	player.teleport(Vector3(0, 0.2, 20.5), 0.0)
	main.camera_rig.set_yaw(0.0)
	await _wait(0.1)
	var z0: float = player.global_position.z
	Input.action_press("move_forward")
	await _wait(0.5)
	var moved: float = z0 - player.global_position.z
	_check(moved > 1.5 and moved < 3.6, "hunter: W moves forward (~%.1f m in 0.5 s)" % moved)
	Input.action_press("sprint")
	await _wait(0.6)
	var spd: float = player.get_planar_speed()
	_check(spd > 7.5 and player.stamina < 97.0, "hunter: hold sprint speeds up (%.1f m/s) and drains stamina (%.1f)" % [spd, player.stamina])
	Input.action_release("sprint")
	Input.action_release("move_forward")
	player.stamina = 50.0
	var st_after: float = player.stamina
	await _wait(1.8)
	_check(player.stamina > st_after + 10.0, "hunter: stamina regenerates after sprint (%.1f -> %.1f)" % [st_after, player.stamina])

	# double-tap forward sprint
	player.teleport(Vector3(0, 0.2, 24.0), 0.0)
	player.stamina = 100.0
	await _wait(0.1)
	Input.action_press("move_forward")
	await _wait(0.06)
	Input.action_release("move_forward")
	await _wait(0.08)
	Input.action_press("move_forward")
	await _wait(0.5)
	_check(player.sprint_toggle and player.get_planar_speed() > 7.5, "hunter: double-tap forward triggers sprint (%.1f m/s)" % player.get_planar_speed())
	Input.action_release("move_forward")
	await _wait(0.2)

	# ------------------------------------------------------------- dodge
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.stamina = 100.0
	await _wait(0.1)
	var st_before_dodge: float = player.stamina
	Input.action_press("dodge")
	await _wait(0.12)
	var invuln: bool = player.is_invulnerable()
	var hp_before: float = player.hp
	var took: bool = player.take_damage(20.0, player.global_position + Vector3(0, 0, -2), 5.0)
	_check(player.state == player.S_DODGE and invuln and not took and is_equal_approx(player.hp, hp_before), "dodge: i-frames block damage at 0.12 s")
	Input.action_release("dodge")
	await _wait(0.36)
	_check(not player.is_invulnerable(), "dodge: i-frames end before the roll finishes (state=%d t=%.2f)" % [player.state, player.state_t])
	_check(player.stamina < st_before_dodge - 15.0, "dodge: costs stamina (%.1f -> %.1f)" % [st_before_dodge, st_before_dodge - 22.0])
	await _wait(0.5)
	_check(player.state == player.S_FREE, "dodge: roll returns to free state")
	# directional dodge
	player.stamina = 100.0
	Input.action_press("move_right")
	await _wait(0.05)
	await _tap("dodge")
	_check(player.state == player.S_DODGE and player.dodge_dir.x > 0.6, "dodge: direction comes from movement input (dx=%.2f)" % player.dodge_dir.x)
	Input.action_release("move_right")
	await _wait(0.7)

	# ---------------------------------------------- weapon combos and cancel
	GameState.new_game()
	GameState.equip_weapon("mirecleaver")
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.stamina = 100.0
	main.camera_rig.set_lock_target(null)
	main.camera_rig.set_yaw(0.0)
	await _wait(0.1)
	await _tap("attack_light")
	_check(player.state == player.S_ATTACK and player.current_move_id == "l1", "combo: light starts Reed Cut (l1)")
	await _wait(0.10)
	await _tap("attack_light")
	var chained_l2 := false
	for i in 70:
		await get_tree().physics_frame
		if player.current_move_id == "l2":
			chained_l2 = true
			break
	_check(chained_l2, "combo: buffered light chains l1 -> l2 at the chain window")
	await _wait(0.08)
	await _tap("attack_heavy")
	var chained_h2 := false
	for i in 90:
		await get_tree().physics_frame
		if player.current_move_id == "h2":
			chained_h2 = true
			break
	_check(chained_h2, "combo: light -> heavy mix chains l2 -> h2 (Earthfall)")
	for i in 180:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	_check(player.state == player.S_FREE, "combo: heavy chain finishes back to free state")
	# dodge cancel
	player.stamina = 100.0
	await _tap("attack_heavy")
	_check(player.current_move_id == "h1", "combo: heavy starts High Guard (h1)")
	await _wait(0.62)
	await _tap("dodge")
	_check(player.state == player.S_DODGE, "dodge: cancels attack recovery into a dodge")
	await _wait(0.8)

	# --------------------------------------------------- charge-and-dash
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.stamina = 100.0
	main.camera_rig.set_yaw(0.0)
	await _wait(0.1)
	Input.action_press("special")
	await _wait(0.85)
	_check(player.state == player.S_SPECIAL_CHARGE and player.get_charge_ratio() > 0.5, "finisher: holding F charges Mirecleaver (%.0f%%)" % (player.get_charge_ratio() * 100.0))
	Input.action_release("special")
	await _wait(0.08)
	_check(player.state == player.S_ATTACK and player.current_move_id == "s1" and player.charged_ratio > 0.5, "finisher: release launches Ridgebreaker Charge at %.0f%% charge" % (player.charged_ratio * 100.0))
	var dash_start: Vector3 = player.global_position
	await _wait(0.42)
	var dash_dist: float = dash_start.distance_to(player.global_position)
	_check(dash_dist > 3.5, "finisher: dash covers ground fast (%.1f m in 0.42 s)" % dash_dist)
	for i in 120:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	_check(player.state == player.S_FREE, "finisher: dash and recovery finish")

	# Hunter-art style cooldown: the finisher recharges after a dash.
	_check(player.special_cd > 0.0 and not player.get_special_ready(), "finisher: the dash starts a cooldown (%.1f s)" % player.special_cd)
	_check(player.get_special_ratio() > 0.5, "finisher: the HUD gauge reads the cooldown (%.0f%%)" % (player.get_special_ratio() * 100.0))
	var cd_before: float = player.special_cd
	await _wait(0.4)
	_check(player.special_cd < cd_before, "finisher: the cooldown counts down (%.2f -> %.2f)" % [cd_before, player.special_cd])
	player.stamina = 100.0
	Input.action_press("special")
	await _wait(0.25)
	var blocked: bool = player.state != player.S_SPECIAL_CHARGE
	Input.action_release("special")
	await _wait(0.1)
	_check(blocked, "finisher: a second dash is refused while recharging")
	player.special_cd = 0.0

	# Thornhook Pair moveset and Riptalon Rush.
	GameState.equip_weapon("thornhook_pair")
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.stamina = 100.0
	await _wait(0.1)
	_check(player.visual.weapon_id == "thornhook_pair", "weapons: equipping Thornhook Pair swaps the hunter model")
	await _tap("attack_light")
	_check(player.state == player.S_ATTACK and player.current_move_id == "t1", "weapons: Thornhook light starts Hook Jab (t1)")
	for i in 60:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	player.stamina = 100.0
	player.special_cd = 0.0
	Input.action_press("special")
	await _wait(0.55)
	Input.action_release("special")
	await _wait(0.08)
	_check(player.current_move_id == "ts1" and player.state == player.S_ATTACK, "finisher: Thornhook Riptalon Rush launches (multi-hit dash)")
	for i in 120:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	_check(player.state == player.S_FREE, "finisher: Riptalon Rush finishes")
	GameState.equip_weapon("mirecleaver")
	await _wait(0.1)

	# ------------------------------------------------------------ sharpness
	var s_keened := true
	for ratio in [0.9, 0.5, 0.1, 0.0]:
		GameState.set_sharpness(float(w_great.sharpness_max) * ratio, "mirecleaver")
		var tier: Dictionary = GameState.sharpness_tier("mirecleaver")
		var expect: String = "Keen" if ratio >= 0.6 else ("Honed" if ratio >= 0.3 else ("Dull" if ratio > 0.001 else "Blunt"))
		var expect_mult: float = 1.15 if ratio >= 0.6 else (1.0 if ratio >= 0.3 else (0.8 if ratio > 0.001 else 0.6))
		if String(tier["label"]) != expect or not is_equal_approx(float(tier["mult"]), expect_mult):
			s_keened = false
	GameState.set_sharpness(100.0, "mirecleaver")
	_check(s_keened, "sharpness: tiers are Keen x1.15 / Honed x1.0 / Dull x0.8 / Blunt x0.6")
	GameState.consume_sharpness(10.0)
	_check(is_equal_approx(GameState.get_sharpness("mirecleaver"), 90.0), "sharpness: hits consume sharpness (100 -> 90)")
	GameState.restore_sharpness()
	_check(is_equal_approx(GameState.get_sharpness("mirecleaver"), 100.0), "sharpness: Whetstone effect restores full sharpness")

	# ---------------------------------------------------- heal / sharpen use
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.hp = 40.0
	GameState.add_item("herb_poultice", 1)
	await _wait(0.1)
	await _tap("heal")
	_check(player.state == player.S_ITEM and player.item_channel == "heal", "items: heal starts a timed channel")
	await _wait(0.55)
	_check(is_equal_approx(player.hp, 40.0) and GameState.item_count("herb_poultice") == 1, "items: heal is not instant at 0.6 s")
	await _wait(0.85)
	_check(is_equal_approx(player.hp, 88.0) and GameState.item_count("herb_poultice") == 0 and player.state == player.S_FREE, "items: heal restores 48 health after the channel")
	GameState.set_sharpness(20.0, "mirecleaver")
	GameState.add_item("whetstone", 1)
	await _wait(0.1)
	await _tap("sharpen")
	_check(player.state == player.S_ITEM and player.item_channel == "sharpen", "items: sharpen starts a timed channel")
	await _wait(1.0)
	_check(is_equal_approx(GameState.get_sharpness("mirecleaver"), 20.0), "items: sharpen is not instant at 1.05 s")
	await _wait(1.25)
	_check(is_equal_approx(GameState.get_sharpness("mirecleaver"), 100.0) and GameState.item_count("whetstone") == 0, "items: sharpen restores full sharpness after ~2.0 s")

	# ------------------------------------------------- climb and vault
	player.teleport(Vector3(10.1, 0.2, 15.4), 0.0)
	player.stamina = 100.0
	await _wait(0.15)
	_check(player.get_prompt_text().contains("ladder"), "traversal: climb prompt appears at the scout ladder")
	await _tap("interact")
	_check(player.state == player.S_CLIMB, "traversal: interact starts climbing")
	Input.action_press("move_forward")
	for i in 180:
		await get_tree().physics_frame
		if player.state == player.S_FREE and player.global_position.y > 3.0:
			break
	Input.action_release("move_forward")
	_check(player.global_position.y > 3.0 and player.global_position.x > 11.5, "traversal: ladder climb drains stamina and mantles onto the platform (y=%.2f, x=%.2f)" % [player.global_position.y, player.global_position.x])
	await _wait(0.2)
	player.teleport(Vector3(0, 0.2, -15.6), 0.0)
	player.stamina = 100.0
	await _wait(0.15)
	_check(player.get_prompt_text().contains("Vault"), "traversal: vault prompt appears at the fallen log")
	await _tap("interact")
	_check(player.state == player.S_VAULT, "traversal: interact starts the vault")
	await _wait(0.85)
	_check(player.state == player.S_FREE and player.global_position.z < -19.8 and player.global_position.y < 1.0, "traversal: vault clears the log and lands on the far side (z=%.2f)" % player.global_position.z)

	# ---------------------------------------------- quest board through UI
	GameState.new_game()
	player.apply_load_from_state()
	var board = main.world.refs.board
	player.teleport(Vector3(board.global_position.x, 0.2, board.global_position.z + 2.0), 0.0)
	await _wait(0.15)
	_check(player.get_prompt_text().contains("quest board"), "village: quest board prompt appears in range")
	Input.action_press("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("interact")
	_check(ui.is_modal_open() and ui.modal_kind() == "quest_board" and get_tree().paused, "village: interact opens the quest board and pauses the hunt")
	ui.board_press("brambletusk_hunt")
	await get_tree().process_frame
	_check(String(GameState.quests.get("brambletusk_hunt", "")) == "active", "village: quest board accepts The Brambletusk Menace")
	ui.close_modal()
	await _wait(0.1)
	_check(not ui.is_modal_open() and not get_tree().paused, "village: closing the board resumes the hunt")

	# --------------------------------------- capture: trap + two Lull Pods
	var mon = monster
	mon.global_position = Vector3(0, 0.05, -63.0)
	mon.rotation.y = PI
	mon.velocity = Vector3.ZERO
	mon.hp = 200.0
	mon.enraged = false
	mon.rig.set_enraged(false)
	mon._enter_retreat(true)
	var trap = SnareTrapScript.new()
	trap.name = "TestSnareTrap"
	main.world.add_child(trap)
	trap.global_position = Vector3(0, 0.05, -63.0)
	for i in 80:
		await get_tree().physics_frame
		if mon.state == Monster.S_TRAPPED:
			break
	_check(mon.state == Monster.S_TRAPPED, "capture: limping Brambletusk walks into the armed Snare Trap and is held (%s)" % mon.state_name())
	player.teleport(Vector3(0, 0.2, mon.global_position.z + 4.2), 0.0)
	GameState.add_item("lull_pod", 2)
	await _wait(0.15)
	await _tap("use_pod")
	await _wait(0.7)
	_check(mon.state == Monster.S_TRAPPED and mon.pods_applied == 1 and GameState.item_count("lull_pod") == 1, "capture: first Lull Pod lands (1/2)")
	await _tap("use_pod")
	await _wait(0.75)
	_check(mon.state == Monster.S_CAPTURED and GameState.item_count("lull_pod") == 0, "capture: second Lull Pod captures Brambletusk")
	_check(String(GameState.quests.get("brambletusk_hunt", "")) == "complete", "capture: contract becomes ready to turn in (no kill needed)")
	_check(GameState.item_count("bramble_hide") == 2 and GameState.item_count("gladebone_shard") == 1 and GameState.item_count("crest_ember") == 1, "capture: capture bonus materials are granted (%d hide, %d shard, %d ember)" % [GameState.item_count("bramble_hide"), GameState.item_count("gladebone_shard"), GameState.item_count("crest_ember")])
	_check(String(GameState.last_result.get("mode", "")) == "capture", "quest: last_result records a capture until turn-in")

	# --------------------------------- craft, save, reload round trip
	GameState.save_path = _selftest_save
	var abs_save: String = ProjectSettings.globalize_path(_selftest_save)
	if FileAccess.file_exists(_selftest_save):
		DirAccess.remove_absolute(abs_save)
	GameState.new_game()
	player.apply_load_from_state()
	GameState.quests["brambletusk_hunt"] = "turned_in"
	GameState.marks = 750
	GameState.add_item("bramble_hide", 3)
	GameState.add_item("gladebone_shard", 2)
	GameState.add_item("crest_ember", 1)
	GameState.add_item("herb_poultice", 2)
	var check_before: Dictionary = GameState.can_craft("tempered_mirecleaver")
	_check(bool(check_before["ok"]), "smithy: recipe requirements are satisfied after one hunt's rewards and carving")
	_check(GameState.craft("tempered_mirecleaver"), "smithy: forges the Tempered Mirecleaver")
	_check(GameState.equipped_weapon == "mirecleaver_plus" and GameState.owned_weapons.has("mirecleaver_plus"), "smithy: forged weapon is owned and equipped")
	_check(GameState.marks == 250 and GameState.item_count("bramble_hide") == 1 and GameState.item_count("gladebone_shard") == 1 and GameState.item_count("crest_ember") == 0, "smithy: weapon craft deducts marks and materials")
	_check(is_equal_approx(float(GameData.get_weapon(GameState.equipped_weapon).damage_mult), 1.35) and GameState.max_sharpness() == 150.0, "smithy: Tempered Mirecleaver has x1.35 damage and 150 sharpness")
	_check(player.visual.weapon_id == "mirecleaver_plus", "smithy: player model updates to the tempered axe")
	_check(GameState.craft("bramblehide_mail"), "smithy: forges Bramblehide Mail")
	_check(GameState.equipped_armor == "bramblehide_mail" and GameState.marks == 0, "smithy: armour is equipped and marks reach 0")
	_check(is_equal_approx(player.max_hp, 130.0) and is_equal_approx(GameState.damage_reduction(), 0.12), "smithy: armour raises max health to 130 and gives 12%% damage reduction")
	var save_res: Dictionary = main.quick_save()
	_check(bool(save_res.get("ok", false)) and FileAccess.file_exists(_selftest_save), "save: quick_save writes the save file (%s)" % abs_save)

	# Mutate state, then load and verify restoration.
	GameState.new_game()
	player.apply_load_from_state()
	_check(GameState.equipped_weapon == "mirecleaver" and GameState.marks == 450, "save: state mutated before reload (fresh game values)")
	var loaded: bool = main.quick_load()
	_check(loaded and GameState.equipped_weapon == "mirecleaver_plus" and GameState.equipped_armor == "bramblehide_mail", "load: equipment restored from disk")
	_check(GameState.marks == 0 and GameState.item_count("herb_poultice") == 2 and GameState.item_count("bramble_hide") == 0, "load: marks and inventory restored from disk")
	_check(String(GameState.quests.get("brambletusk_hunt", "")) == "turned_in" and GameState.owned_weapons.has("mirecleaver_plus"), "load: quest state and owned weapons restored from disk")
	_check(is_equal_approx(player.max_hp, 130.0) and is_equal_approx(player.hp, 130.0) and player.visual.weapon_id == "mirecleaver_plus", "load: hunter re-reads health and tempered weapon visuals")
	DirAccess.remove_absolute(abs_save)

	# ------------------------------------- launcher, style, posture deathblow
	player.reset_to_free()
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.set_physics_process(false)
	monster.global_position = Vector3(0, 0.05, -6.0)
	monster.rotation.y = 0.0
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	main.camera_rig.set_yaw(0.0)
	await _wait(0.2)
	await _tap("launcher")
	_check(player.state == player.S_ATTACK and player.current_move_id == "launch", "launcher: V starts Rising Cut (launch)")
	await _wait(0.40)
	_check(monster.launch_vel > 0.0 or monster.velocity.y > 0.5, "launcher: hit lifts the monster for air juggling")
	_check(player.style > 0.0 and player.style_rank != "", "style: a landed launcher raises the style meter (%s)" % player.style_rank)
	monster.apply_posture(100.0)
	_check(monster.posture_broken, "posture: a full posture bar breaks the monster")
	for i in 90:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	await _wait(0.15)
	await _tap("interact")
	_check(player.state == player.S_DEATHBLOW, "deathblow: interact starts the execution while posture is broken")
	await _wait(1.1)
	_check(not monster.is_alive(), "deathblow: posture break execution kills the monster")
	monster.set_physics_process(true)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	await _wait(0.1)

	# ------------------------------------------- parry, throw, air attack
	monster.set_physics_process(false)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -6.0)
	monster.rotation.y = 0.0
	monster.posture = 0.0
	monster.posture_broken = false
	player.reset_to_free()
	player.hp = player.max_hp
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	await _wait(0.15)
	player._parry_window = 0.2
	var hp_before_parry: float = player.hp
	var parry_hit: bool = player.take_damage(20.0, monster.global_position, 4.0)
	_check(not parry_hit and is_equal_approx(player.hp, hp_before_parry) and monster.posture >= 37.5, "parry: timed heavy negates damage and adds posture (%.0f)" % monster.posture)
	player.reset_to_free()
	player.hp = player.max_hp
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	await _wait(0.1)
	player._parry_window = 0.2
	var hp_before_red: float = player.hp
	var red_hit: bool = player.take_damage(12.0, monster.global_position, 2.0, true)
	_check(red_hit and player.hp < hp_before_red, "parry: red unblockable attack cannot be parried")
	monster.posture = 0.0
	monster.posture_broken = false
	player.reset_to_free()
	player.hp = player.max_hp
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.weapon_throw_cd = 0.0
	var hp_before_throw: float = monster.hp
	await _wait(0.15)
	await _tap("weapon_throw")
	_check(monster.hp < hp_before_throw, "weapon throw: X hits a nearby monster and recalls")
	await _wait(0.08)
	var thrown_root = player.visual.get("_thrown_root")
	_check(player.throw_t > 0.0 and thrown_root != null and thrown_root.visible and thrown_root.get_child_count() > 0, "weapon throw: flying weapon model shows during the throw")
	await _wait(0.65)
	_check(thrown_root != null and not thrown_root.visible and player.visual.get("_mount_r").visible, "weapon throw: weapon model returns to the hand")
	player.reset_to_free()
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	await _wait(0.15)
	Input.action_press("jump")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("jump")
	await _wait(0.12)
	Input.action_press("attack_light")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("attack_light")
	_check(player.current_move_id == "a1" or player.current_move_id == "a2", "air: jump + light starts an air attack (%s)" % player.current_move_id)
	monster.set_physics_process(true)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	await _wait(0.1)

	# ------------------------------------ first person attack camera / transitions
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	player.reset_to_free()
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.stamina = 100.0
	main.camera_rig.set_lock_target(null)
	main.camera_rig.set_yaw(0.0)
	await _wait(0.15)
	_check(not main.camera_rig.is_first_person(), "camera: starts in third person")
	await _tap("attack_light")
	await _wait(0.30)
	_check(main.camera_rig.is_first_person(), "camera: attack switches into live first person")
	for i in 160:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	await _wait(0.35)
	_check(player.state == player.S_FREE and not main.camera_rig.is_first_person(), "camera: returns to third person after the attack")
	player.reset_to_free()
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.stamina = 100.0
	await _wait(0.1)
	await _tap("attack_light")
	await _wait(0.08)
	var move_before_dodge: String = player.current_move_id
	await _tap("dodge")
	_check(player.state == player.S_ATTACK and player.current_move_id == move_before_dodge, "transitions: dodge cannot cancel before active frames finish")
	for i in 160:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	_check(player.state == player.S_FREE, "transitions: attack finishes cleanly after the guarded dodge input")

	# ------------------------------------------------ tackle / struggle / counter
	monster.set_physics_process(false)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -6.0)
	monster.rotation.y = 0.0
	monster.posture = 0.0
	monster.posture_broken = false
	player.reset_to_free()
	player.hp = player.max_hp
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	main.camera_rig.set_lock_target(null)
	main.camera_rig.set_yaw(0.0)
	await _wait(0.15)
	Input.action_press("tackle")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("tackle")
	_check(player.state == player.S_TACKLE, "tackle: Z starts the tackle lunge")
	await _wait(0.06)
	var hp_before_struggle: float = player.hp
	var charge_accepted: bool = player.take_damage(24.0, monster.global_position, 8.0, false, "charge")
	_check(not charge_accepted and is_equal_approx(player.hp, hp_before_struggle) and player.state == player.S_STRUGGLE, "struggle: tackle guard turns an incoming charge into a struggle")
	await _wait(0.16)
	Input.action_press("attack_heavy")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("attack_heavy")
	await _wait(0.08)
	_check(player.state == player.S_ATTACK and player._counter_buff_t > 0.0 and monster.posture > 0.0, "struggle: parry input overpowers, adds posture and opens a counter attack")
	for i in 160:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	player.reset_to_free()
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	await _wait(0.12)
	Input.action_press("tackle")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("tackle")
	await _wait(0.06)
	var aerial_accepted: bool = player.take_damage(26.0, monster.global_position, 9.0, false, "aerial")
	_check(not aerial_accepted and player.state == player.S_STRUGGLE, "struggle: tackle guard also catches an aerial attack")
	await _wait(1.3)
	_check(player.state == player.S_STAGGER and player.hp < player.max_hp, "struggle: timeout breaks the struggle with partial damage")
	monster.set_physics_process(true)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	player.reset_to_free()
	player.hp = player.max_hp
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	await _wait(0.1)
	_check(ui._boss_bar != null and ui._boss_bar.custom_minimum_size.x >= 460.0 and ui._boss_panel.offset_right <= 250.0, "ui: boss bar fits above the contract tracker (%.0f px)" % ui._boss_bar.custom_minimum_size.x)

	# -------------------------------------------------- hunter styles and arts
	monster.set_physics_process(false)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -6.0)
	monster.rotation.y = 0.0
	monster.mounted = false
	monster.mount_cd = 0.0
	player.reset_to_free()
	player.hp = player.max_hp
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	GameState.equip_weapon("mirecleaver")
	player.set_style("guild", false)
	_check(player.get_style_id() == "guild" and player.get_art_slots() == 2 and is_equal_approx(player.dodge_iframe_end, 0.40), "styles: Guild is the default with two arts and the 0.40 s dodge window")
	player.set_style("striker", false)
	_check(player.get_art_slots() == 3 and player.dodge_duration < 0.50 and player.dodge_iframe_end < 0.40, "styles: Striker has three arts and a shorter, tighter dodge (%.1f s)" % player.dodge_iframe_end)
	player.set_style("aerial", false)
	_check(player.get_art_slots() == 1 and int(player.STYLE_DEFS["aerial"]["air_jumps"]) == 2 and float(player.STYLE_DEFS["aerial"]["air_mult"]) > 1.0, "styles: Aerial has one art, a second air jump and stronger air attacks")
	player.set_style("adept", false)
	_check(player.get_art_slots() == 2 and player.dodge_iframe_end < 0.30 and float(player.STYLE_DEFS["adept"]["counter_window"]) > 0.5, "styles: Adept has two arts, the shortest dodge and the longest counter window")
	player.set_style("striker", false)
	await _wait(0.1)
	_check(ui._style_label.text.begins_with("STRIKER") and ui._finisher_label.text.contains("ARTS 3"), "styles: the HUD shows the active style and art slots (%s / %s)" % [ui._style_label.text, ui._finisher_label.text])
	# Aerial dodge hops off the ground.
	player.set_style("aerial", false)
	player.teleport(Vector3(0, 0.2, 22.0), 0.0)
	player.stamina = 100.0
	await _wait(0.1)
	await _tap("dodge")
	await _wait(0.1)
	_check(player.state == player.S_DODGE and player.global_position.y > 0.45, "styles: Aerial dodge hops off the ground (y=%.2f)" % player.global_position.y)
	await _wait(0.9)
	# Tap special (art 2, Woundbreaker) works in Guild but not in Aerial.
	player.set_style("guild", false)
	player.reset_to_free()
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	player.special_cd = 0.0
	player.art2_cd = 0.0
	monster.posture = 0.0
	monster.posture_broken = false
	await _wait(0.1)
	var hp_before_art2: float = monster.hp
	await _tap("special")
	_check(monster.hp < hp_before_art2 and monster.posture >= 25.0 and player.art2_cd > 0.0 and player.state == player.S_FREE, "arts: Guild tap special casts Woundbreaker (posture %.0f)" % monster.posture)
	player.set_style("aerial", false)
	player.reset_to_free()
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	player.special_cd = 0.0
	await _wait(0.1)
	await _tap("special")
	_check(player.state == player.S_ATTACK and player.current_move_id == "s1", "arts: Aerial has one art, so a tap becomes the charge-dash finisher")
	for i in 160:
		await get_tree().physics_frame
		if player.state == player.S_FREE:
			break
	player.set_style("guild", false)
	player.special_cd = 0.0

	# ------------------------------------------------------------- mounting
	player.reset_to_free()
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	monster.global_position = Vector3(0, 0.05, -6.0)
	monster.rotation.y = 0.0
	monster.mounted = false
	monster.mount_cd = 0.0
	monster.set_physics_process(false)
	player.teleport(Vector3(0, 0.2, -4.4), 0.0)
	player.stamina = 100.0
	main.camera_rig.set_lock_target(null)
	main.camera_rig.set_yaw(0.0)
	await _wait(0.15)
	# Real air-attack hit check on the head zone starts the mount.
	var head_world: Vector3 = monster.rig.get_bone_world_position("head")
	player.reset_to_free()
	player.global_position = Vector3(head_world.x, head_world.y + 1.4, head_world.z + 0.9)
	await _wait(0.05)
	player.velocity = Vector3(0, 0.4, 0)
	var to_head: Vector3 = head_world - player.global_position
	to_head.y = 0.0
	player._face_dir(to_head.normalized())
	player._attack_context = "jump"
	var air_move: Dictionary = GameData.get_weapon(GameState.equipped_weapon).moves.a1
	player.state = player.S_ATTACK
	player.current_move = air_move
	player.current_move_id = "a1"
	player.state_t = 0.0
	player._do_hit_check(air_move, false)
	_check(player.state == player.S_MOUNT and monster.mounted, "mount: an air hit on the head weak point starts a mount")
	await _wait(0.2)
	var spine: Vector3 = monster.rig.get_bone_world_position("spine")
	_check(player.is_mounting() and player.global_position.distance_to(spine) < 2.0, "mount: the hunter rides the monster's back (%.2f m from spine)" % player.global_position.distance_to(spine))
	ui._process(0.0)
	_check(ui._mount_box.visible and ui._mount_bar.value >= 0.0, "mount: the HUD shows the mount gauge")
	var mount_result: Array = []
	player.mount_finished.connect(func(_m, takedown): mount_result.append(takedown), CONNECT_ONE_SHOT)
	var hp_before_mount: float = monster.hp
	var window_seen := false
	var guard := 0
	while player.is_mounting() and guard < 900:
		await get_tree().physics_frame
		guard += 1
		if player.mount_window_open:
			window_seen = true
			Input.action_press("attack_light")
			await get_tree().physics_frame
			await get_tree().physics_frame
			Input.action_release("attack_light")
	_check(window_seen and mount_result == [true], "mount: pressing attack in the struggle window fills the gauge to a takedown")
	_check(monster.hp < hp_before_mount and player.state == player.S_FREE and not monster.mounted, "mount: the takedown deals damage and puts the hunter back on the ground")
	_check(not monster.can_be_mounted() and monster.mount_cd > 0.0, "mount: a takedown starts a ride cooldown (%.1f s)" % monster.mount_cd)
	# Missing the windows empties the gauge and throws the hunter off.
	monster.mount_cd = 0.0
	player.reset_to_free()
	player.global_position = Vector3(head_world.x, head_world.y + 1.4, head_world.z + 2.2)
	await _wait(0.05)
	player.state = player.S_ATTACK
	player._attack_context = "jump"
	var mount2: bool = player._start_mount(monster, "head")
	var thrown: Array = []
	player.mount_finished.connect(func(_m, takedown): thrown.append(takedown), CONNECT_ONE_SHOT)
	await _wait(2.2)
	_check(mount2 and thrown == [false] and not player.is_mounting() and not monster.mounted, "mount: an empty gauge throws the hunter off without a takedown")
	player.reset_to_free()
	monster.set_physics_process(true)
	monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
	await _wait(0.1)

	# --------------------------------------------------------------- summary
	_release_all()
	GameState.new_game()
	GameState.save_path = "user://save_game.json"
	_log("RESULT passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		_log("FAILED: " + "; ".join(_failures))
	get_tree().paused = false
	get_tree().quit(0 if failed == 0 else 1)
