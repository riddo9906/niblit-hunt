extends CharacterBody3D
class_name Monster
## Brambletusk AI state machine, data-driven attacks, telegraphs, hit zones,
## part break, rage, limp-retreat, capture, death, and carving.

signal died(mode: String)
signal captured
signal part_broken(part: String, world_pos: Vector3)
signal state_changed(new_state: int, old_state: int)
signal health_changed(hp: float, max_hp: float)
signal attack_started(attack_id: String)
signal enraged_started(pos: Vector3)
signal control_mode_changed(new_mode: int, old_mode: int)

enum ControlMode { AI, MANUAL, AGENT }

const S_ROAM := 0
const S_NOTICE := 1
const S_CHASE := 2
const S_ATTACK := 3
const S_STAGGER := 4
const S_RETREAT := 5
const S_TRAPPED := 6
const S_CAPTURED := 7
const S_DEAD := 8
const STATE_NAMES := ["ROAM", "NOTICE", "CHASE", "ATTACK", "STAGGER", "RETREAT", "TRAPPED", "CAPTURED", "DEAD"]

const GRAVITY := 24.0
const LAUNCH_GRAVITY := 17.0
const RIG_SCALE := Vector3(1.35, 1.35, 1.35)

var monster_id := "brambletusk"
var data: Dictionary = {}
var rig: BrambletuskRig
var target_player: Node3D
var interact_radius := 4.0
var home_point := Vector3(0.0, 0.05, -64.0)
var den_point := Vector3(14.0, 0.05, -80.5)

var control_mode: int = ControlMode.AI
var manual_move_dir := Vector3.ZERO
var manual_facing_dir := Vector3.ZERO
var manual_move_speed := 6.5

var state: int = S_ROAM
var state_t := 0.0
var hp := 100.0
var max_hp := 100.0
var tail_hp := 100.0
var tail_max_hp := 100.0
var tail_broken := false
var enraged := false
var hitstop_t := 0.0

var stagger_buildup := 0.0
var stagger_threshold := 190.0
var posture := 0.0
var posture_max := 100.0
var posture_broken := false
var launch_vel := 0.0
var mounted := false
var mount_cd := 0.0
var _deathblow_done := false
var stagger_time := 1.5
var stagger_anim := "stagger"

var attack_cooldown := 0.0
var attack_phase := ""
var phase_t := 0.0
var current_attack_id := ""
var current_attack: Dictionary = {}
var attack_hit_done := false
var _feinting := false
var _lag_t := 0.0
var _lag_delay := 0.0
var _combo_remaining := 0
var _feint_cooldown_t := 0.0
var _last_feint_attack := ""
var _chain_depth := 0
var attack_cycle_index := 0
var last_attack := ""

var warning_node: MeshInstance3D = null
var warning_mat: StandardMaterial3D = null
var warning_radius := 1.0

var pods_applied := 0
var carves_left := 0
var _carve_count := 3
var _dead_rig_dropped := false

var roam_wait_left := 1.0
var roam_moving := false
var roam_target := Vector3.ZERO
var roam_travel := 0.0

var knockback_vel := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var spawn_point := Vector3.ZERO

# Adaptation / learning (persists across battles and save/load)
var adapt := {
	"player_hits": 0,
	"player_misses": 0,
	"player_dodges": 0,
	"player_attacks": 0,
	"player_parries": 0,
	"preferred_range": "mid",
	"aggression": 0.5,
	"feint_chance": 0.12,
	"lag_chance": 0.10,
	"combo_chain": 0,
	"last_player_weapon": "",
	"battles": 0,
	"dodge_streak": 0,
	"hit_streak": 0,
	"recent_outcomes": [], # 1 hit landed on player, -1 player dodged, 0 miss
}


func _ready() -> void:
	add_to_group("monsters")
	add_to_group("monster")
	data = GameData.get_monster(monster_id)
	max_hp = float(data.get("max_hp", 1250.0))
	hp = max_hp
	stagger_threshold = float(data.get("stagger_threshold", 190.0))
	posture_max = float(data.get("posture_max", 100.0))
	var tail_data: Dictionary = data.get("hit_zones", {}).get("tail", {})
	tail_max_hp = float(tail_data.get("part_hp", 210.0))
	tail_hp = tail_max_hp
	_carve_count = int(data.get("carve_count", 3))
	carves_left = _carve_count
	spawn_point = global_position
	rng.seed = 20261221

	collision_layer = 4
	collision_mask = 1
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.5
	safe_margin = 0.04
	var shape := CapsuleShape3D.new()
	shape.radius = 1.5 * RIG_SCALE.x
	shape.height = 3.0 * RIG_SCALE.y
	var cs := CollisionShape3D.new()
	cs.name = "MonsterCapsule"
	cs.shape = shape
	cs.position = Vector3(0, 1.5 * RIG_SCALE.y, 0)
	add_child(cs)

	_add_blob_shadow()

	rig = BrambletuskRig.new()
	rig.name = "Rig"
	rig.monster_id = monster_id
	rig.scale = RIG_SCALE
	add_child(rig)
	rig.setup_zones(self, data.get("hit_zones", {}))

	if target_player == null:
		target_player = get_tree().get_first_node_in_group("player")
	rotation.y = PI  # spawn facing back up the trail toward the entrance
	state = -1
	_enter_roam(true)


func _add_blob_shadow() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "MonsterBlob"
	var cm := CylinderMesh.new()
	cm.top_radius = 2.1 * RIG_SCALE.x
	cm.bottom_radius = 2.1 * RIG_SCALE.x
	cm.height = 0.02
	cm.radial_segments = 24
	mi.mesh = cm
	mi.position = Vector3(0, 0.045, 0.35)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.01, 0.015, 0.012, 0.38)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func state_name() -> String:
	if state >= 0 and state < STATE_NAMES.size():
		return STATE_NAMES[state]
	return "INIT"


func is_alive() -> bool:
	return state != S_DEAD and state != S_CAPTURED


func is_targetable() -> bool:
	return is_alive() and hp > 0.0


func set_control_mode(mode: int) -> void:
	var clamped := clampi(mode, ControlMode.AI, ControlMode.AGENT)
	if clamped == control_mode:
		return
	var old_mode := control_mode
	control_mode = clamped
	if control_mode == ControlMode.AI:
		manual_move_dir = Vector3.ZERO
		manual_facing_dir = Vector3.ZERO
	control_mode_changed.emit(control_mode, old_mode)


func get_available_attacks() -> Array[String]:
	var attacks: Dictionary = data.get("attacks", {})
	var ids: Array[String] = []
	for k in attacks.keys():
		ids.append(String(k))
	ids.sort()
	return ids


func set_manual_move(move_vec, facing_dir: Vector3 = Vector3.ZERO) -> void:
	var flat := Vector3.ZERO
	if move_vec is Vector2:
		flat = Vector3(move_vec.x, 0.0, move_vec.y)
	elif move_vec is Vector3:
		flat = Vector3(move_vec.x, 0.0, move_vec.z)
	if flat.length() > 1.0:
		flat = flat.normalized()
	manual_move_dir = flat
	var flat_face := Vector3(facing_dir.x, 0.0, facing_dir.z)
	manual_facing_dir = flat_face.normalized() if flat_face.length() > 0.01 else Vector3.ZERO


func trigger_attack(attack_id: String) -> bool:
	if not is_alive() or mounted or state in [S_TRAPPED, S_CAPTURED, S_DEAD, S_STAGGER]:
		return false
	var attacks: Dictionary = data.get("attacks", {})
	if not attacks.has(attack_id):
		return false
	_start_attack(attack_id)
	return true


func apply_hitstop(t: float) -> void:
	hitstop_t = maxf(hitstop_t, t)


func _adapt_from_player() -> void:
	var dodges := int(adapt.get("player_dodges", 0))
	var hits := int(adapt.get("player_hits", 0))
	var misses := int(adapt.get("player_misses", 0))
	var total := maxi(1, dodges + hits + misses)
	var dodge_rate := float(dodges) / float(total)
	var hit_rate := float(hits) / float(total)
	# Recent outcomes weight recent behaviour more heavily.
	var recent: Array = adapt.get("recent_outcomes", [])
	var recent_dodge := 0.0
	var recent_hit := 0.0
	for o in recent:
		if int(o) == -1:
			recent_dodge += 1.0
		elif int(o) == 1:
			recent_hit += 1.0
	if recent.size() > 0:
		dodge_rate = lerp(dodge_rate, recent_dodge / float(recent.size()), 0.35)
		hit_rate = lerp(hit_rate, recent_hit / float(recent.size()), 0.35)
	# Intentional thresholds: feints only become common against dodgy players.
	adapt["feint_chance"] = clampf(0.08 + dodge_rate * 0.3, 0.04, 0.20)
	adapt["lag_chance"] = clampf(0.05 + dodge_rate * 0.2, 0.02, 0.15)
	adapt["aggression"] = clampf(0.4 + hit_rate * 0.45, 0.2, 0.9)
	# Combo chain: higher aggression -> longer chains; high dodge -> shorter, punchy chains.
	if dodge_rate > 0.6:
		adapt["combo_chain"] = 1
	else:
		adapt["combo_chain"] = 2
	# Track streaks for stable behaviour across battles.
	if dodges > int(adapt.get("player_dodges", 0)):
		adapt["dodge_streak"] = int(adapt.get("dodge_streak", 0)) + 1
	else:
		adapt["dodge_streak"] = 0
	if hits > int(adapt.get("player_hits", 0)):
		adapt["hit_streak"] = int(adapt.get("hit_streak", 0)) + 1
	else:
		adapt["hit_streak"] = 0


func apply_parry() -> void:
	apply_posture(38.0, true)


func apply_posture(amount: float, deflect: bool = false) -> void:
	if state == S_DEAD or state == S_CAPTURED or posture_broken or amount <= 0.0:
		return
	posture = clampf(posture + amount, 0.0, posture_max)
	if deflect:
		hitstop_t = maxf(hitstop_t, 0.12)
	if posture >= posture_max:
		_enter_posture_break()
	elif deflect:
		_enter_stagger(0.9, "stagger")
		GameState.message.emit("Deflect! Posture %d%%" % int(posture / posture_max * 100.0), Color(0.85, 0.95, 1.0))


func apply_launch(force: float) -> void:
	if state == S_DEAD or state == S_CAPTURED:
		return
	launch_vel = maxf(launch_vel, force)
	velocity.y = launch_vel
	_enter_stagger(1.05, "stagger")


func can_deathblow() -> bool:
	return posture_broken and state != S_DEAD and state != S_CAPTURED and not _deathblow_done


func take_deathblow(_player) -> void:
	if not can_deathblow():
		return
	_deathblow_done = true
	hp = 0.0
	health_changed.emit(hp, max_hp)
	_die("deathblow")
	GameState.message.emit("DEATHBLOW", Color(1.0, 0.35, 0.25))


func can_be_mounted() -> bool:
	return is_alive() and not mounted and mount_cd <= 0.0


func begin_mount() -> bool:
	if not can_be_mounted():
		return false
	mounted = true
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	if rig != null:
		rig.play("stagger", 0.85)
	return true


func end_mount(takedown: bool) -> void:
	mounted = false
	mount_cd = 9.0 if takedown else 12.0
	if rig != null:
		rig.position.y = 0.0


func _enter_posture_break() -> void:
	posture_broken = true
	_enter_stagger(2.6, "stagger")
	add_to_group("interactable")
	GameState.message.emit("POSTURE BROKEN — Deathblow ready! (E / A)", Color(1.0, 0.42, 0.3))


func _set_state(new_state: int) -> void:
	if state != new_state:
		var old := state
		state = new_state
		state_t = 0.0
		if rig != null and new_state != S_ATTACK:
			rig.position.y = 0.0
		state_changed.emit(new_state, old)


func _forward() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func _flat_to_player() -> Vector3:
	if target_player == null or not is_instance_valid(target_player):
		return Vector3.ZERO
	var d: Vector3 = target_player.global_position - global_position
	d.y = 0.0
	return d


func _face_dir(dir: Vector3, delta: float, speed_mul: float = 1.0) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target := atan2(-dir.x, -dir.z)
	var turn := float(data.get("turn_speed", 2.6)) * speed_mul
	rotation.y = lerp_angle(rotation.y, target, clampf(delta * turn, 0.0, 1.0))


func _snap_face(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = atan2(-dir.x, -dir.z)


func _finalize(delta: float) -> void:
	if launch_vel > 0.0:
		velocity.y = launch_vel
		launch_vel = maxf(0.0, launch_vel - LAUNCH_GRAVITY * delta)
	elif is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y = maxf(-32.0, velocity.y - GRAVITY * delta)
	velocity.x += knockback_vel.x
	velocity.z += knockback_vel.z
	knockback_vel = knockback_vel.move_toward(Vector3.ZERO, 8.0 * delta)
	move_and_slide()
	_ground_rig_to_floor(delta)


func _ground_rig_to_floor(delta: float) -> void:
	if rig == null or mounted or launch_vel > 0.0:
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var from := global_position + Vector3(0.0, 0.6, 0.0)
	var to := global_position + Vector3(0.0, -1.4, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var target_y := float(hit.position.y) - global_position.y
		rig.position.y = lerpf(rig.position.y, clampf(target_y, -0.45, 0.35), minf(1.0, 14.0 * delta))
	else:
		rig.position.y = lerpf(rig.position.y, 0.0, minf(1.0, 10.0 * delta))


# ------------------------------------------------------------- main physics

func _physics_process(delta: float) -> void:
	if rig == null:
		return
	if hitstop_t > 0.0:
		hitstop_t = maxf(0.0, hitstop_t - delta)
		rig.set_freeze(true)
		return
	rig.set_freeze(false)
	state_t += delta
	if attack_cooldown > 0.0:
		attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if _feint_cooldown_t > 0.0:
		_feint_cooldown_t = maxf(0.0, _feint_cooldown_t - delta)
	_update_warning()
	if mount_cd > 0.0:
		mount_cd = maxf(0.0, mount_cd - delta)
	if mounted:
		# The rider holds on: the monster stops its AI and bucks in place.
		velocity.x = 0.0
		velocity.z = 0.0
		if rig != null:
			rig.position.y = sin(state_t * 34.0) * 0.10
		_finalize(delta)
		return

	if control_mode != ControlMode.AI and state in [S_ROAM, S_NOTICE, S_CHASE]:
		_state_manual_move(delta)
		return

	match state:
		S_ROAM:
			_state_roam(delta)
		S_NOTICE:
			_state_notice(delta)
		S_CHASE:
			_state_chase(delta)
		S_ATTACK:
			_state_attack(delta)
		S_STAGGER:
			_state_stagger(delta)
		S_RETREAT:
			_state_retreat(delta)
		S_TRAPPED:
			_state_trapped(delta)
		S_CAPTURED:
			_state_captured(delta)
		S_DEAD:
			_state_dead(delta)


func _state_manual_move(delta: float) -> void:
	var move_len := manual_move_dir.length()
	if move_len > 0.01:
		var spd := manual_move_speed * (1.15 if enraged else 1.0)
		velocity.x = manual_move_dir.x * spd
		velocity.z = manual_move_dir.z * spd
		var face := manual_facing_dir if manual_facing_dir.length() > 0.01 else manual_move_dir
		_face_dir(face, delta, 1.35)
		rig.play("walk", 1.1)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		if manual_facing_dir.length() > 0.01:
			_face_dir(manual_facing_dir, delta, 1.35)
		rig.play("idle", 1.0)
	_finalize(delta)


# --------------------------------------------------------------------- ROAM

func _enter_roam(initial: bool = false) -> void:
	_chain_depth = 0
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	_set_state(S_ROAM)
	state_t = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	roam_moving = false
	roam_travel = 0.0
	roam_wait_left = 0.55 if initial else rng.randf_range(0.8, 2.2)
	roam_target = global_position
	rig.play("idle", 0.7)


func _state_roam(delta: float) -> void:
	if target_player != null and is_instance_valid(target_player) and target_player.is_alive():
		if _flat_to_player().length() <= float(data.get("notice_range", 24.0)):
			_enter_notice()
			return
	if roam_wait_left > 0.0:
		roam_wait_left -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		rig.play("idle", 0.7)
		_finalize(delta)
		return
	if not roam_moving:
		var a := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(3.0, 11.0)
		roam_target = home_point + Vector3(cos(a) * r, 0.0, sin(a) * r)
		roam_target.y = global_position.y
		roam_moving = true
		roam_travel = 0.0
	var to_t := roam_target - global_position
	to_t.y = 0.0
	var dist := to_t.length()
	if dist < 0.9 or roam_travel > 9.0:
		roam_moving = false
		roam_wait_left = rng.randf_range(1.0, 2.6)
		velocity.x = 0.0
		velocity.z = 0.0
		rig.play("idle", 0.65)
		_finalize(delta)
		return
	var dir := to_t.normalized()
	_face_dir(dir, delta, 0.9)
	var speed := float(data.get("walk_speed", 2.4))
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	roam_travel += delta
	rig.play("walk", 0.85)
	_finalize(delta)


# -------------------------------------------------------------- NOTICE/CHASE

func _enter_notice() -> void:
	_clear_warning()
	_set_state(S_NOTICE)
	state_t = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	rig.play("roar", 1.0)
	GameState.message.emit("Brambletusk has noticed you!", Color(1.0, 0.76, 0.36))


func _state_notice(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	var to := _flat_to_player()
	if to.length() > 0.1:
		_face_dir(to, delta, 0.7)
	if state_t >= 1.3:
		_enter_chase()
		return
	_finalize(delta)


func _enter_chase() -> void:
	_chain_depth = 0
	_set_state(S_CHASE)
	state_t = 0.0


func _state_chase(delta: float) -> void:
	if target_player == null or not is_instance_valid(target_player) or not target_player.is_alive():
		_enter_roam()
		return
	var to := _flat_to_player()
	var dist := to.length()
	if dist > float(data.get("chase_range", 46.0)):
		_enter_roam()
		return
	if hp / max_hp <= float(data.get("retreat_threshold", 0.22)):
		_enter_retreat(true)
		return
	if dist > 0.1:
		_face_dir(to, delta, 1.0)
	var speed := float(data.get("rage_speed", 5.0)) if enraged else float(data.get("chase_speed", 3.9))
	if dist > 4.4:
		var dir := to.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		rig.play("walk", 1.55 if enraged else 1.25)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		rig.play("idle", 1.5 if enraged else 1.0)
	if dist <= float(data.get("attack_range", 8.0)) and attack_cooldown <= 0.0:
		var aid := _choose_attack(dist)
		if aid != "":
			_start_attack(aid)
			return
	_finalize(delta)


func _choose_attack(dist: float) -> String:
	var cycle: Array = data.get("attack_cycle", [])
	var attacks: Dictionary = data.get("attacks", {})
	if cycle.is_empty():
		return ""
	for i in cycle.size():
		var idx := (attack_cycle_index + i) % cycle.size()
		var aid := String(cycle[idx])
		var atk: Dictionary = attacks.get(aid, {})
		if atk.is_empty():
			continue
		if bool(atk.get("requires_tail", false)) and tail_broken:
			continue
		if dist > float(atk.get("range", 6.0)):
			continue
		attack_cycle_index = (idx + 1) % cycle.size()
		return aid
	return ""


# ------------------------------------------------------------------- ATTACK

func _start_attack(aid: String) -> void:
	var attacks: Dictionary = data.get("attacks", {})
	if not attacks.has(aid):
		return
	current_attack_id = aid
	current_attack = attacks[aid]
	_chain_depth += 1
	_clear_warning()
	_set_state(S_ATTACK)
	state_t = 0.0
	phase_t = 0.0
	attack_phase = "telegraph"
	attack_hit_done = false
	# Intentional feint: only on some attacks, not the same attack twice in a row, and only when the player dodges often.
	_feinting = false
	if _feint_cooldown_t <= 0.0 and String(current_attack_id) != _last_feint_attack:
		var feint_ok := rng.randf() < float(adapt.get("feint_chance", 0.12))
		# Feints favour mid-range lunge attacks.
		if feint_ok and String(current_attack.get("shape", "")) == "line":
			_feinting = true
			_last_feint_attack = aid
			_feint_cooldown_t = 3.0
	# Lag is deliberate: only some attacks delay the hit check, scaled by dodge rate.
	_lag_t = 0.0
	_lag_delay = 0.0
	if rng.randf() < float(adapt.get("lag_chance", 0.1)):
		_lag_delay = clampf(0.08 + float(adapt.get("feint_chance", 0.12)) * 0.3, 0.08, 0.28)
	# Combo chain: only when aggression is high and the attack landed recently.
	if float(adapt.get("aggression", 0.5)) < 0.55:
		_combo_remaining = 0
	else:
		_combo_remaining = mini(int(adapt.get("combo_chain", 1)) - 1, 1)
	velocity.x = 0.0
	velocity.z = 0.0
	knockback_vel = Vector3.ZERO
	if rig != null:
		rig.position.y = 0.0
	var to := _flat_to_player()
	if to.length() > 0.1:
		_snap_face(to)
	rig.play(String(current_attack.get("anim", "lunge")), 1.0, 0.1)
	_spawn_warning(aid, current_attack)
	if bool(current_attack.get("unblockable", false)):
		GameState.message.emit("UNBLOCKABLE " + String(current_attack.get("name", aid)) + " — dodge!", Color(1.0, 0.3, 0.2))
	attack_started.emit(aid)
	var _s = load("res://assets/audio/monster.wav")
	if _s != null:
		var _p := AudioStreamPlayer.new()
		_p.stream = _s
		_p.volume_db = -12.0
		add_child(_p)
		_p.play()
		_p.finished.connect(_p.queue_free)


func _spawn_warning(aid: String, atk: Dictionary) -> void:
	warning_mat = StandardMaterial3D.new()
	warning_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warning_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	warning_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if bool(atk.get("unblockable", false)):
		warning_mat.albedo_color = Color(1.0, 0.16, 0.10, 0.38)
	else:
		warning_mat.albedo_color = Color(1.0, 0.46, 0.14, 0.32)
	warning_node = MeshInstance3D.new()
	warning_node.name = "Telegraph_" + aid
	warning_node.material_override = warning_mat
	warning_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shape := String(atk.get("shape", "circle"))
	var fwd := _forward()
	if shape == "line":
		var length := float(atk.get("lunge_distance", 6.0)) + 2.4
		var box := BoxMesh.new()
		box.size = Vector3(float(atk.get("width", 3.6)), 0.05, length)
		warning_node.mesh = box
		warning_node.position = global_position + fwd * (float(atk.get("lunge_distance", 6.0)) * 0.5 + 1.2) + Vector3(0, 0.09, 0)
		warning_node.rotation.y = rotation.y
	else:
		var radius := float(atk.get("aoe_radius", 4.0))
		warning_radius = radius
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 1.0
		cyl.height = 0.05
		cyl.radial_segments = 40
		warning_node.mesh = cyl
		warning_node.scale = Vector3(radius, 1.0, radius)
		var center := global_position + fwd * float(atk.get("forward_offset", 0.0))
		warning_node.position = Vector3(center.x, 0.09, center.z)
	if get_parent() != null:
		get_parent().add_child(warning_node)
	else:
		add_child(warning_node)


func _update_warning() -> void:
	if warning_node == null or not is_instance_valid(warning_node) or warning_mat == null:
		return
	var alpha := 0.28 + 0.14 * sin(state_t * 17.0)
	var r := 1.0
	var g := 0.46 + 0.15 * sin(state_t * 17.0)
	if state == S_ATTACK:
		var atk := current_attack
		var tele := float(atk.get("telegraph", 0.8)) * (float(data.get("rage_telegraph_mult", 0.82)) if enraged else 1.0)
		if attack_phase == "telegraph" and tele > 0.01:
			alpha = 0.24 + 0.18 * (0.5 + 0.5 * sin(state_t * 18.0 + state_t / tele * 6.0))
		elif attack_phase == "active":
			alpha = 0.52
			r = 1.0
			g = 0.3
		elif attack_phase == "recovery":
			alpha = maxf(0.0, 0.22 - phase_t * 0.5)
	# Unblockable attacks keep their red warning for the whole telegraph.
	if state == S_ATTACK and bool(current_attack.get("unblockable", false)):
		g = 0.16
	if enraged:
		g *= 0.55
	warning_mat.albedo_color = Color(r, g, 0.10, clampf(alpha, 0.0, 0.6))


func _clear_warning() -> void:
	if warning_node != null and is_instance_valid(warning_node):
		warning_node.queue_free()
	warning_node = null
	warning_mat = null


func _state_attack(delta: float) -> void:
	if current_attack.is_empty():
		_enter_chase()
		return
	var atk := current_attack
	var tele := maxf(float(atk.get("telegraph", 0.8)) * (float(data.get("rage_telegraph_mult", 0.82)) if enraged else 1.0), 0.1)
	var active := maxf(float(atk.get("active", 0.25)), 0.05)
	var recovery := maxf(float(atk.get("recovery", 0.8)), 0.05)

	if attack_phase == "telegraph":
		phase_t += delta
		velocity.x = 0.0
		velocity.z = 0.0
		if phase_t >= tele:
			if _feinting:
				_clear_warning()
				GameState.message.emit("Feint!", Color(0.9, 0.75, 0.45))
				current_attack = {}
				current_attack_id = ""
				attack_phase = ""
				_enter_chase()
				return
			attack_phase = "active"
			phase_t = 0.0
			attack_hit_done = false
			_finalize(delta)
			return

	if attack_phase == "active":
		phase_t += delta
		var shape := String(atk.get("shape", "circle"))
		var is_aerial := bool(atk.get("aerial", false))
		if shape == "line" or is_aerial:
			var fwd := _forward()
			var lunge_speed := float(atk.get("lunge_distance", 6.0)) / active
			velocity.x = fwd.x * lunge_speed
			velocity.z = fwd.z * lunge_speed
		else:
			velocity.x = 0.0
			velocity.z = 0.0
		if is_aerial and rig != null:
			var ap := clampf(phase_t / active, 0.0, 1.0)
			rig.position.y = sin(ap * PI) * float(atk.get("aerial_height", 2.4))
			if phase_t >= active:
				rig.position.y = 0.0
		_lag_t += delta
		var hit_delay := 0.12 if _lag_delay <= 0.0 else _lag_delay
		if _lag_t >= hit_delay:
			_check_attack_hit(atk)
		if phase_t >= active:
			attack_phase = "recovery"
			phase_t = 0.0
			velocity.x = 0.0
			velocity.z = 0.0
		_finalize(delta)
		return

	# recovery
	phase_t += delta
	velocity.x = 0.0
	velocity.z = 0.0
	if rig != null:
		rig.position.y = 0.0
	if phase_t >= recovery:
		attack_cooldown = float(atk.get("cooldown", 2.0)) * (float(data.get("rage_cooldown_mult", 0.68)) if enraged else 1.0)
		last_attack = current_attack_id
		_clear_warning()
		var do_combo := _combo_remaining > 0 and attack_hit_done and _chain_depth < 2
		_combo_remaining = maxi(0, _combo_remaining - 1)
		current_attack = {}
		current_attack_id = ""
		attack_phase = ""
		if do_combo:
			var aid := _choose_attack(_flat_to_player().length())
			if aid != "":
				_start_attack(aid)
				return
		_enter_chase()
		return
	_finalize(delta)


func _check_attack_hit(atk: Dictionary) -> void:
	if attack_hit_done:
		return
	if target_player == null or not is_instance_valid(target_player) or not target_player.is_alive():
		return
	if target_player.is_invulnerable():
		adapt["player_dodges"] = int(adapt.get("player_dodges", 0)) + 1
		var ro: Array = adapt.get("recent_outcomes", [])
		ro.append(-1)
		if ro.size() > 12:
			ro.pop_front()
		adapt["recent_outcomes"] = ro
		_adapt_from_player()
		return
	var shape := String(atk.get("shape", "circle"))
	var fwd := _forward()
	var ppos: Vector3 = target_player.global_position
	var hit := false
	if shape == "line":
		var to_p := Vector3(ppos.x - global_position.x, 0.0, ppos.z - global_position.z)
		var dist := to_p.length()
		if dist <= float(atk.get("hit_range", 5.5)) + 0.55:
			if dist < 0.2:
				hit = true
			else:
				var ang := rad_to_deg(fwd.angle_to(to_p.normalized()))
				if ang <= 52.0:
					hit = true
	else:
		var radius := float(atk.get("aoe_radius", 4.0))
		var center := global_position + fwd * float(atk.get("forward_offset", 0.0))
		var d := Vector2(ppos.x - center.x, ppos.z - center.z).length()
		if d <= radius + 0.35:
			hit = true
	if not hit:
		adapt["player_misses"] = int(adapt.get("player_misses", 0)) + 1
		var ro: Array = adapt.get("recent_outcomes", [])
		ro.append(0)
		if ro.size() > 12:
			ro.pop_front()
		adapt["recent_outcomes"] = ro
		return
	var dmg := float(atk.get("damage", 20.0)) * (float(data.get("rage_damage_mult", 1.25)) if enraged else 1.0)
	var src := global_position + fwd * 1.6
	var kind := String(atk.get("kind", "strike"))
	var accepted: bool = target_player.take_damage(dmg, src, float(atk.get("knockback", 8.0)), bool(atk.get("unblockable", false)), kind)
	if accepted:
		attack_hit_done = true
		adapt["player_hits"] = int(adapt.get("player_hits", 0)) + 1
		var ro: Array = adapt.get("recent_outcomes", [])
		ro.append(1)
		if ro.size() > 12:
			ro.pop_front()
		adapt["recent_outcomes"] = ro
		_adapt_from_player()


# ------------------------------------------------------------ damage receive

func take_hit(part: String, raw_damage: float, _hit_pos: Vector3, hit_dir: Vector3, move: Dictionary) -> Dictionary:
	if state == S_DEAD or state == S_CAPTURED or hp <= 0.0:
		return {"hit": false}
	var zones: Dictionary = data.get("hit_zones", {})
	var zdata: Dictionary = zones.get(part, {})
	var zone_mult := float(zdata.get("mult", 1.0))
	var dmg := maxi(1, int(round(raw_damage * zone_mult)))
	hp = maxf(0.0, hp - float(dmg))
	health_changed.emit(hp, max_hp)
	var _hs = load("res://assets/audio/hit.wav")
	if _hs != null:
		var _hp := AudioStreamPlayer.new()
		_hp.stream = _hs
		_hp.volume_db = -10.0
		add_child(_hp)
		_hp.play()
		_hp.finished.connect(_hp.queue_free)
	adapt["player_attacks"] = int(adapt.get("player_attacks", 0)) + 1
	adapt["last_player_weapon"] = String(GameState.equipped_weapon)

	var part_broken_now := false
	if part == "tail" and not tail_broken:
		tail_hp = maxf(0.0, tail_hp - float(dmg))
		if tail_hp <= 0.0:
			_break_tail()
			part_broken_now = true

	var blade_vel: Vector3 = move.get("blade_vel", Vector3.ZERO)
	var flinch_src := blade_vel if blade_vel.length() > 0.05 else hit_dir
	var flat_dir := Vector3(flinch_src.x, 0.0, flinch_src.z)
	if flat_dir.length() > 0.01:
		flat_dir = flat_dir.normalized()
	var flinch_impulse := float(move.get("knockback", 1.0)) * 1.25
	knockback_vel += flat_dir * flinch_impulse

	var is_dash := String(move.get("type", "")) == "dash"
	stagger_buildup += raw_damage * (1.45 if part == "head" else 1.0) * (1.25 if is_dash else 1.0) * (1.3 if part == "tail" else 1.0)
	var posture_gain := float(move.get("posture", 0.0)) + raw_damage * (0.055 if part == "head" else 0.035)
	apply_posture(posture_gain)

	var killed := false
	if hp <= 0.0:
		_die("slay")
		killed = true
	else:
		var ratio := hp / max_hp
		if ratio <= float(data.get("retreat_threshold", 0.22)) and state != S_RETREAT and state != S_TRAPPED and state != S_STAGGER:
			_enter_retreat(true)
		elif not part_broken_now and not enraged and ratio <= float(data.get("rage_threshold", 0.55)) and state != S_STAGGER:
			_trigger_rage()
		elif not part_broken_now and stagger_buildup >= stagger_threshold and state != S_STAGGER:
			_enter_stagger(1.6, "stagger")

	return {
		"hit": true,
		"damage": dmg,
		"part": part,
		"zone_mult": zone_mult,
		"part_broken": part_broken_now,
		"killed": killed,
		"enraged": enraged
	}


func _break_tail() -> void:
	if tail_broken:
		return
	tail_broken = true
	tail_hp = 0.0
	rig.sever_tail()
	rig.set_tail_zones_enabled(false)
	var world_pos := rig.get_bone_world_position("tail2")
	world_pos.y = 0.05
	GameState.message.emit("Tail severed! Brambletusk staggers.", Color(1.0, 0.78, 0.4))
	part_broken.emit("tail", world_pos)
	_enter_stagger(2.2, "stagger")


func _enter_stagger(duration: float, anim_name: String) -> void:
	_chain_depth = 0
	_clear_warning()
	attack_phase = ""
	current_attack = {}
	current_attack_id = ""
	_set_state(S_STAGGER)
	state_t = 0.0
	stagger_time = duration
	stagger_anim = anim_name
	stagger_buildup = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	rig.play(anim_name, 1.0, 0.12)


func _trigger_rage() -> void:
	if enraged:
		return
	enraged = true
	rig.set_enraged(true)
	attack_cooldown = 0.35
	attack_cycle_index = 0
	_enter_stagger(1.55, "roar")
	enraged_started.emit(global_position + Vector3(0, 2.0, 0))
	GameState.message.emit("Brambletusk is enraged! Its eyes burn red.", Color(1.0, 0.42, 0.26))


func _state_stagger(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if state_t >= stagger_time:
		if posture_broken:
			posture_broken = false
			posture = 0.0
			remove_from_group("interactable")
		if hp / max_hp <= float(data.get("retreat_threshold", 0.22)):
			_enter_retreat(true)
		elif target_player != null and is_instance_valid(target_player) and target_player.is_alive() and _flat_to_player().length() <= float(data.get("chase_range", 46.0)):
			_enter_chase()
		else:
			_enter_roam()
		return
	_finalize(delta)


# ------------------------------------------------------------ LIMP / RETREAT

func _enter_retreat(announce: bool = true) -> void:
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	_set_state(S_RETREAT)
	state_t = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	pods_applied = 0
	rig.play("limp", 1.0)
	if announce:
		GameState.message.emit("Brambletusk is limping! Trap it and use Lull Pods, or finish the hunt.", Color(1.0, 0.78, 0.42))


func _state_retreat(delta: float) -> void:
	# Check snare traps first.
	for trap in get_tree().get_nodes_in_group("snare_trap"):
		if trap == null or not is_instance_valid(trap) or not trap.has_method("is_armed"):
			continue
		if not trap.is_armed():
			continue
		var dx: float = trap.global_position.x - global_position.x
		var dz: float = trap.global_position.z - global_position.z
		if sqrt(dx * dx + dz * dz) <= float(trap.radius) + 0.7:
			trap.trigger()
			enter_trapped()
			return
	var to_den := den_point - global_position
	to_den.y = 0.0
	var dist := to_den.length()
	if dist > 1.0:
		var dir := to_den.normalized()
		_face_dir(dir, delta, 0.9)
		var speed := float(data.get("retreat_speed", 2.0))
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		rig.play("limp", 1.0)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		rig.play("idle", 0.55)
		if target_player != null and is_instance_valid(target_player):
			var to_p := _flat_to_player()
			if to_p.length() > 0.1:
				_face_dir(to_p, delta, 0.5)
	_finalize(delta)


# ------------------------------------------------------------- TRAPPED / END

func enter_trapped() -> void:
	if state == S_DEAD or state == S_CAPTURED:
		return
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	_set_state(S_TRAPPED)
	state_t = 0.0
	pods_applied = 0
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	rig.play("trapped", 1.0)
	GameState.message.emit("Snared! Use two Lull Pods (H / D-pad Right) while it is held.", Color(0.55, 0.94, 0.82))


func _state_trapped(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	rig.play("trapped", 1.0)
	if state_t >= float(data.get("trap_time", 6.5)):
		GameState.message.emit("Brambletusk tore free!", Color(1.0, 0.68, 0.38))
		_enter_retreat(false)
		return
	_finalize(delta)


func apply_lull_pod() -> bool:
	if state != S_TRAPPED:
		return false
	pods_applied += 1
	var need := int(data.get("capture_pods", 2))
	if pods_applied >= need:
		_capture()
		return true
	GameState.message.emit("Lull Pod hit (%d/%d). The beast is calming..." % [pods_applied, need], Color(0.55, 0.94, 0.82))
	return true


func _capture() -> void:
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	_set_state(S_CAPTURED)
	state_t = 0.0
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	rig.disable_all_zones()
	rig.play("trapped", 0.35)
	remove_from_group("interactable")
	GameState.on_hunt_complete(monster_id, "capture")
	captured.emit()
	var _cs = load("res://assets/audio/parry.wav")
	if _cs != null:
		var _cp := AudioStreamPlayer.new()
		_cp.stream = _cs
		_cp.volume_db = -6.0
		add_child(_cp)
		_cp.play()
		_cp.finished.connect(_cp.queue_free)


func _die(mode: String) -> void:
	_chain_depth = 0
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	_set_state(S_DEAD)
	state_t = 0.0
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	collision_layer = 0
	collision_mask = 1
	rig.disable_all_zones()
	rig.play("dead", 1.0)
	carves_left = _carve_count
	_dead_rig_dropped = false
	add_to_group("interactable")
	GameState.on_hunt_complete(monster_id, mode)
	var _ds = load("res://assets/audio/heavy.wav")
	if _ds != null:
		var _dp := AudioStreamPlayer.new()
		_dp.stream = _ds
		_dp.volume_db = -4.0
		add_child(_dp)
		_dp.play()
		_dp.finished.connect(_dp.queue_free)
	died.emit(mode)


func _state_dead(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_finalize(delta)
	if not _dead_rig_dropped:
		rig.position.y = lerpf(rig.position.y, -0.55, clampf(delta * 2.6, 0.0, 1.0))
		if state_t > 1.4:
			_dead_rig_dropped = true


func _state_captured(_delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_finalize(_delta)


# ------------------------------------------------------------- carve hooks

func can_interact(player) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if can_deathblow() and player.state == player.S_FREE:
		return true
	return state == S_DEAD and carves_left > 0 and player.can_carve()


func get_prompt(_player) -> String:
	if can_deathblow():
		return "DEATHBLOW (posture broken)"
	return "Carve carcass (%d left)" % carves_left


func interact(player) -> void:
	if can_deathblow() and player != null and player.has_method("start_deathblow"):
		player.start_deathblow(self)
		return
	if state == S_DEAD and carves_left > 0 and player != null:
		player.begin_carve(self)


func take_carve() -> Array:
	if state != S_DEAD or carves_left <= 0:
		return []
	var table: Array = data.get("carve_table", [])
	if table.is_empty():
		carves_left -= 1
		return []
	var idx := _carve_count - carves_left
	carves_left -= 1
	if carves_left <= 0:
		remove_from_group("interactable")
	return (table[mini(idx, table.size() - 1)] as Array).duplicate()


# ------------------------------------------------------ reset / save / load

func reset_after_player_death() -> void:
	if state == S_DEAD or state == S_CAPTURED:
		return
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	hp = max_hp
	enraged = false
	rig.set_enraged(false)
	stagger_buildup = 0.0
	posture = 0.0
	posture_broken = false
	launch_vel = 0.0
	remove_from_group("interactable")
	attack_cooldown = 1.2
	attack_cycle_index = 0
	knockback_vel = Vector3.ZERO
	global_position = spawn_point
	rotation.y = PI
	velocity = Vector3.ZERO
	_enter_roam(true)
	adapt["battles"] = int(adapt.get("battles", 0)) + 1
	health_changed.emit(hp, max_hp)


func save_snapshot() -> Dictionary:
	return {
		"hp": hp,
		"max_hp": max_hp,
		"tail_hp": tail_hp,
		"tail_broken": tail_broken,
		"enraged": enraged,
		"state": state,
		"dead": state == S_DEAD,
		"captured": state == S_CAPTURED,
		"carves_left": carves_left,
		"pods_applied": pods_applied,
		"posture": posture,
		"posture_broken": posture_broken,
		"deathblow_done": _deathblow_done,
		"adapt": adapt.duplicate(true)
	}


func restore_snapshot(d: Dictionary) -> void:
	if d.is_empty():
		return
	_clear_warning()
	current_attack = {}
	current_attack_id = ""
	attack_phase = ""
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	stagger_buildup = 0.0
	posture = clampf(float(d.get("posture", 0.0)), 0.0, posture_max)
	posture_broken = bool(d.get("posture_broken", false))
	_deathblow_done = bool(d.get("deathblow_done", false))
	launch_vel = 0.0
	attack_cooldown = 1.2
	attack_cycle_index = 0
	_feinting = false
	_lag_t = 0.0
	_lag_delay = 0.0
	_combo_remaining = 0
	hp = clampf(float(d.get("hp", max_hp)), 0.0, max_hp)
	enraged = bool(d.get("enraged", false))
	rig.set_enraged(enraged)
	tail_broken = bool(d.get("tail_broken", false))
	var ad = d.get("adapt", null)
	if ad is Dictionary:
		for k in ad.keys():
			if k == "recent_outcomes" and ad[k] is Array:
				adapt[k] = (ad[k] as Array).duplicate()
			else:
				adapt[k] = ad[k]
	# Ensure all adaptation keys exist after load (forward/back compat).
	var defaults := {
		"player_hits": 0, "player_misses": 0, "player_dodges": 0, "player_attacks": 0,
		"player_parries": 0, "preferred_range": "mid", "aggression": 0.5,
		"feint_chance": 0.12, "lag_chance": 0.1, "combo_chain": 0,
		"last_player_weapon": "", "battles": 0, "dodge_streak": 0,
		"hit_streak": 0, "recent_outcomes": []
	}
	for k in defaults.keys():
		if not adapt.has(k):
			adapt[k] = defaults[k]
	if tail_broken:
		tail_hp = 0.0
		rig.sever_tail()
		rig.set_tail_zones_enabled(false)
	else:
		tail_hp = clampf(float(d.get("tail_hp", tail_max_hp)), 0.0, tail_max_hp)
	if bool(d.get("captured", false)):
		_set_state(S_CAPTURED)
		state_t = 0.0
		rig.disable_all_zones()
		rig.play("trapped", 0.35)
		carves_left = 0
		remove_from_group("interactable")
	elif bool(d.get("dead", false)) or hp <= 0.0:
		_set_state(S_DEAD)
		state_t = 0.0
		collision_layer = 0
		collision_mask = 1
		rig.disable_all_zones()
		rig.play("dead", 1.0)
		rig.position.y = -0.55
		_dead_rig_dropped = true
		carves_left = int(d.get("carves_left", _carve_count))
		if carves_left > 0:
			add_to_group("interactable")
		else:
			remove_from_group("interactable")
	else:
		remove_from_group("interactable")
		collision_layer = 4
		collision_mask = 1
		rig.enable_all_zones()
		rig.set_tail_zones_enabled(not tail_broken)
		carves_left = _carve_count
		global_position = spawn_point
		rotation.y = PI
		_enter_roam(true)
		if posture_broken:
			add_to_group("interactable")
	health_changed.emit(hp, max_hp)




