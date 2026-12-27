extends CharacterBody3D
class_name HunterController
## Third-person hunter controller. One state machine for movement, attacks,
## combo buffering, dodge i-frames, charge-and-dash finisher, item channels,
## carving, climbing, vaulting, stagger, and death/respawn.

signal hit_landed(hit_pos: Vector3, amount: int, part: String, zone_mult: float, killed: bool, enraged: bool)
signal health_changed(hp: float, max_hp: float)
signal player_died
signal respawned
signal attack_started(move_id: String, move_name: String)
signal item_used(channel: String)
signal dodge_started(pos: Vector3, dir: Vector3)
signal parried(pos: Vector3)
signal hurt(pos: Vector3, amount: int)
signal slammed(pos: Vector3)
signal tackled(pos: Vector3, dir: Vector3)
signal struggle_started(monster, kind: String)
signal struggle_won(monster, input_kind: String)
signal struggle_lost(monster)
signal mount_started(monster)
signal mount_finished(monster, takedown: bool)

const S_FREE := 0
const S_ATTACK := 1
const S_SPECIAL_CHARGE := 2
const S_DODGE := 3
const S_ITEM := 4
const S_STAGGER := 5
const S_CLIMB := 6
const S_VAULT := 7
const S_CARVE := 8
const S_DEAD := 9
const S_DEATHBLOW := 10
const S_TACKLE := 11
const S_STRUGGLE := 12
const S_MOUNT := 13

const WALK_SPEED := 5.2
const SPRINT_SPEED := 8.3
const ACCEL := 34.0
const DECEL := 52.0
const DODGE_COST := 22.0
const STAGGER_TIME := 0.45
const GRAVITY := 24.0
const JUMP_VELOCITY := 7.2
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12
const MAX_STAMINA := 100.0
const STAMINA_REGEN := 27.0
const SPRINT_DRAIN := 12.0
const CLIMB_DRAIN := 7.0
const DOUBLE_TAP_WINDOW := 0.30
const CARVE_TIME := 1.4
const INTERACT_MASK := 2
const STYLE_MAX := 100.0
const STYLE_DECAY := 7.0
const SPECIAL_COOLDOWN := 6.0
const SPECIAL_HIT_REFUND := 0.2
const DEATHBLOW_TIME := 0.95
const TACKLE_COST := 16.0
const TACKLE_SPEED := 9.5
const TACKLE_TIME := 0.36
const TACKLE_STARTUP := 0.05
const TACKLE_GUARD_END := 0.34
const TRANSITION_WINDOW := 0.08
const STRUGGLE_TIME := 1.15

# Mounting: an air hit on a weak point starts a ridden struggle with a gauge.
const MOUNT_TIME_MAX := 9.0
const MOUNT_BUILD_TIME := 0.85
const MOUNT_WINDOW_TIME := 0.55
const MOUNT_WINDOW_GAIN := 18.0
const MOUNT_WINDOW_MISS := 18.0
const MOUNT_PASSIVE_GAIN := 4.0
const MOUNT_TAKEDOWN_DAMAGE := 150.0
const MOUNT_TAKEDOWN_POSTURE := 46.0
const HITSTOP_SCALE := 1.15

# Hunter arts. Slot 1 is the charge finisher, slot 2 the Woundbreaker tap,
# slot 3 the Skyfang dive. Each style allows a different number of slots.
const ART2_COOLDOWN := 12.0
const ART2_STAMINA := 15.0
const ART2_TAP_TIME := 0.22
const SKYFANG_COOLDOWN := 8.0

# Hunter styles: our own numbers. Each style changes the dodge, the air attack
# and how many hunter arts the hunter may use.
const STYLE_ORDER := ["guild", "striker", "aerial", "adept"]
const STYLE_DEFS := {
	"guild": {
		"name": "Guild", "arts": 2,
		"dodge_speed": 11.0, "dodge_duration": 0.55, "iframe_start": 0.05, "iframe_end": 0.40,
		"air_mult": 1.0, "air_jumps": 1, "dodge_hop": 0.0, "counter_window": 0.40,
	},
	"striker": {
		"name": "Striker", "arts": 3,
		"dodge_speed": 10.2, "dodge_duration": 0.46, "iframe_start": 0.05, "iframe_end": 0.32,
		"air_mult": 1.0, "air_jumps": 1, "dodge_hop": 0.0, "counter_window": 0.40,
	},
	"aerial": {
		"name": "Aerial", "arts": 1,
		"dodge_speed": 9.0, "dodge_duration": 0.50, "iframe_start": 0.05, "iframe_end": 0.44,
		"air_mult": 1.3, "air_jumps": 2, "dodge_hop": 5.4, "counter_window": 0.40,
	},
	"adept": {
		"name": "Adept", "arts": 2,
		"dodge_speed": 12.5, "dodge_duration": 0.42, "iframe_start": 0.04, "iframe_end": 0.26,
		"air_mult": 1.0, "air_jumps": 1, "dodge_hop": 0.0, "counter_window": 0.75,
	},
}

const SnareTrapScript := preload("res://scripts/world/snare_trap.gd")

var camera_rig: HunterCamera
var visual: HunterVisual

var state: int = S_FREE
var state_t := 0.0
var hitstop_t := 0.0
var input_enabled := true

var hp := 100.0
var max_hp := 100.0
var stamina := MAX_STAMINA
var stamina_regen_delay := 0.0
var exhausted := false
var sprint_toggle := false

var current_move_id := ""
var current_move: Dictionary = {}
var charged_ratio := 0.0
var charge_t := 0.0
var combo_queued := ""
var _active_hit_timer := 0.0
var _attack_forward := Vector3.FORWARD

var dodge_dir := Vector3.ZERO
var dodge_duration := 0.55
# Dodge shape per style; these are the Guild values until set_style runs.
var dodge_speed := 11.0
var dodge_iframe_start := 0.05
var dodge_iframe_end := 0.40
var dodge_backstep := false
var style_id := "guild"
var art_slots := 2
var art2_cd := 0.0
var skyfang_cd := 0.0
var _skyfang_armed := false
var mount_monster = null
var mount_gauge := 0.0
var mount_t := 0.0
var mount_phase_t := 0.0
var mount_window_open := false
var mount_weak := "head"

var item_channel := ""
var item_duration := 0.55
var item_applied := false

var stagger_duration := STAGGER_TIME

var climb_surface = null
var climb_phase := 0.0

var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
var vault_duration := 0.58
var vault_height := 1.3
var vault_visual_height_mult := 1.0

var carve_target = null
var carve_applied := false

var knockback_velocity := Vector3.ZERO
var _air_time := 0.0
var _fall_start_y := 0.0
var _was_on_floor := true
var _air_jumps_used := 0
var _hop_vel := 0.0
var _just_jumped := false
var _jump_slam_pending := false
var jump_slam_t := 0.0
var _coyote_t := 0.0
var _jump_buffer_t := 0.0
var _counter_window_t := 0.0
var _parry_window := 0.0
var _last_dodge_t := -10.0
var _attack_context := ""
var style := 0.0
var style_rank := "D"
var _style_last_gain := -10.0
var _style_last_key := ""
var weapon_throw_cd := 0.0
var special_cd := 0.0
var throw_t := 0.0
var throw_origin := Vector3.ZERO
var throw_target_pos := Vector3.ZERO
var deathblow_target = null
var deathblow_applied := false
var nearest_interactable = null
var respawn_point := Vector3(0, 0.2, 20.5)
var tackle_dir := Vector3.ZERO
var tackle_contact_done := false
var struggle_monster = null
var struggle_kind := ""
var struggle_amount := 0.0
var struggle_source := Vector3.ZERO
var struggle_knockback := 0.0
var _counter_buff_t := 0.0

var _clock := 0.0
var _last_forward_tap := -10.0
var _last_deny_time := -10.0
var _dead_time := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 8
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	safe_margin = 0.02

	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.8
	var cs := CollisionShape3D.new()
	cs.name = "HunterCapsule"
	cs.shape = shape
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)

	max_hp = float(GameState.max_health())
	hp = clampf(float(GameState.player_hp), 1.0, max_hp)
	GameState.player_hp = hp

	visual = HunterVisual.new()
	visual.name = "HunterVisual"
	visual.player = self
	add_child(visual)
	GameState.equipment_changed.connect(_on_equipment_changed)
	set_style("guild", false)


func _on_equipment_changed() -> void:
	# GameState already keeps player_hp in step when max health changes (crafting
	# or equipping heavier armour), so the hunter simply re-reads both values.
	max_hp = float(GameState.max_health())
	hp = clampf(float(GameState.player_hp), 1.0, max_hp)
	GameState.player_hp = hp
	if visual != null:
		visual.refresh_weapon()
	health_changed.emit(hp, max_hp)


func set_camera(rig: HunterCamera) -> void:
	camera_rig = rig


func get_planar_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _is_sprinting() -> bool:
	return Input.is_action_pressed("sprint") or sprint_toggle


func is_invulnerable() -> bool:
	return state == S_DODGE and state_t >= dodge_iframe_start and state_t <= dodge_iframe_end


func is_tackle_guarding() -> bool:
	return state == S_TACKLE and state_t >= TACKLE_STARTUP and state_t <= TACKLE_GUARD_END


func is_struggling() -> bool:
	return state == S_STRUGGLE


func _attack_active_complete() -> bool:
	if state != S_ATTACK or current_move.is_empty():
		return true
	return state_t >= float(current_move.get("startup", 0.2)) + float(current_move.get("active", 0.1))


var first_person_attack_cam := false
var agent_move_override := Vector2.ZERO
var _agent_move_timer := 0.0

func _sync_camera_mode() -> void:
	if camera_rig != null and camera_rig.has_method("set_first_person"):
		camera_rig.set_first_person(first_person_attack_cam and (state == S_ATTACK or state == S_SPECIAL_CHARGE))

func set_first_person_attack_cam(enabled: bool) -> void:
	first_person_attack_cam = enabled
	_sync_camera_mode()

func set_agent_move(move_vec: Vector2) -> void:
	agent_move_override = move_vec.limit_length(1.0)
	_agent_move_timer = 0.25

func trigger_agent_attack(attack_id: String) -> bool:
	var def := GameData.get_weapon(GameState.equipped_weapon)
	var moves: Dictionary = def.get("moves", {})
	if not moves.has(attack_id):
		return false
	if not (state == S_FREE or (state == S_ATTACK and _attack_active_complete())):
		return false
	var move: Dictionary = moves[attack_id]
	state = S_ATTACK
	state_t = 0.0
	current_move_id = attack_id
	current_move = move
	combo_queued = ""
	_active_hit_timer = 0.0
	_attack_forward = _desired_attack_dir()
	_face_dir(_attack_forward)
	attack_started.emit(current_move_id, String(move.get("name", current_move_id)))
	return true


func trigger_agent_dodge(dir: Vector2 = Vector2.ZERO) -> bool:
	if state != S_FREE and state != S_ATTACK:
		return false
	var move_dir := Vector3.ZERO
	if dir.length_squared() > 0.0001:
		move_dir = Vector3(dir.x, 0.0, dir.y).normalized()
	return _try_dodge(move_dir)


func trigger_agent_jump() -> bool:
	if state != S_FREE:
		return false
	return _try_jump()


func trigger_agent_tackle() -> bool:
	if state != S_FREE and state != S_ATTACK:
		return false
	return _try_tackle()


func trigger_agent_heal() -> bool:
	if state != S_FREE:
		return false
	_begin_item("potion")
	return state == S_ITEM


func is_alive() -> bool:
	return state != S_DEAD


func is_busy() -> bool:
	return state != S_FREE


func get_special_ready() -> bool:
	return special_cd <= 0.0


func get_special_ratio() -> float:
	return clampf(special_cd / SPECIAL_COOLDOWN, 0.0, 1.0)


func get_charge_ratio() -> float:
	var def := GameData.get_weapon(GameState.equipped_weapon)
	var move: Dictionary = def.get("moves", {}).get(String(def.get("special_move", "")), {})
	var ct := maxf(float(move.get("charge_time", 1.0)), 0.1)
	return clampf(charge_t / ct, 0.0, 1.0)


func get_style_name() -> String:
	return String(STYLE_DEFS[style_id]["name"])


func get_style_id() -> String:
	return style_id


func get_art_slots() -> int:
	return art_slots


func set_style(id: String, announce: bool = true) -> void:
	if not STYLE_DEFS.has(id):
		return
	style_id = id
	var d: Dictionary = STYLE_DEFS[id]
	art_slots = int(d["arts"])
	dodge_speed = float(d["dodge_speed"])
	dodge_duration = float(d["dodge_duration"])
	dodge_iframe_start = float(d["iframe_start"])
	dodge_iframe_end = float(d["iframe_end"])
	art2_cd = 0.0
	skyfang_cd = 0.0
	if announce:
		GameState.message.emit("Hunter style: %s  (arts %d)" % [get_style_name(), art_slots], Color(1.0, 0.86, 0.5))


func cycle_style() -> void:
	var idx := STYLE_ORDER.find(style_id)
	set_style(String(STYLE_ORDER[(idx + 1) % STYLE_ORDER.size()]))


func get_mount_ratio() -> float:
	return clampf(mount_gauge / 100.0, 0.0, 1.0)


func is_mounting() -> bool:
	return state == S_MOUNT


func _style_rank_for(value: float) -> String:
	if value >= 92.0:
		return "SSS"
	if value >= 78.0:
		return "SS"
	if value >= 62.0:
		return "S"
	if value >= 46.0:
		return "A"
	if value >= 30.0:
		return "B"
	if value >= 14.0:
		return "C"
	return "D"


func _gain_style(amount: float, key: String = "") -> void:
	if key != "" and key == _style_last_key and _clock - _style_last_gain < 0.45:
		amount *= 0.35
	_style_last_key = key
	_style_last_gain = _clock
	style = clampf(style + amount, 0.0, STYLE_MAX)
	var new_rank := _style_rank_for(style)
	if new_rank != style_rank:
		style_rank = new_rank
		# The mount prompt owns the screen while riding; rank toasts would cover it.
		if state != S_MOUNT:
			GameState.message.emit("Style " + style_rank, Color(1.0, 0.85, 0.4))


func _decay_style(delta: float) -> void:
	if _clock - _style_last_gain > 2.5:
		style = maxf(0.0, style - STYLE_DECAY * delta)
		style_rank = _style_rank_for(style)


func start_deathblow(target) -> bool:
	if target == null or not is_instance_valid(target) or state != S_FREE:
		return false
	if not target.has_method("can_deathblow") or not target.can_deathblow():
		return false
	state = S_DEATHBLOW
	state_t = 0.0
	deathblow_target = target
	deathblow_applied = false
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	var dir: Vector3 = target.global_position - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		_face_dir(dir.normalized())
		global_position += dir.normalized() * 0.9
	nearest_interactable = null
	GameState.message.emit("Deathblow!", Color(1.0, 0.38, 0.28))
	if camera_rig != null:
		camera_rig.add_trauma(0.5)
	return true


func get_prompt_text() -> String:
	if state != S_FREE or nearest_interactable == null:
		return ""
	if not is_instance_valid(nearest_interactable):
		return ""
	if not nearest_interactable.can_interact(self):
		return ""
	return String(nearest_interactable.get_prompt(self))


func teleport(pos: Vector3, yaw: float = 0.0) -> void:
	global_position = pos
	rotation.y = yaw
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	reset_to_free()


func reset_to_free() -> void:
	state = S_FREE
	state_t = 0.0
	current_move_id = ""
	current_move = {}
	charged_ratio = 0.0
	charge_t = 0.0
	combo_queued = ""
	tackle_dir = Vector3.ZERO
	tackle_contact_done = false
	if mount_monster != null and is_instance_valid(mount_monster) and mount_monster.has_method("end_mount"):
		mount_monster.end_mount(false)
	mount_monster = null
	mount_gauge = 0.0
	mount_t = 0.0
	mount_window_open = false
	_skyfang_armed = false
	struggle_monster = null
	struggle_kind = ""
	struggle_amount = 0.0
	_counter_buff_t = 0.0
	_counter_window_t = 0.0
	item_channel = ""
	climb_surface = null
	carve_target = null
	deathblow_target = null
	deathblow_applied = false
	knockback_velocity = Vector3.ZERO
	nearest_interactable = null


func sync_to_game_state() -> void:
	GameState.player_hp = hp
	GameState.player_pos = [global_position.x, global_position.y, global_position.z]
	GameState.player_yaw = rotation.y


func apply_load_from_state() -> void:
	max_hp = float(GameState.max_health())
	hp = clampf(float(GameState.player_hp), 1.0, max_hp)
	GameState.player_hp = hp
	stamina = MAX_STAMINA
	exhausted = false
	special_cd = 0.0
	reset_to_free()
	var p: Array = GameState.player_pos
	global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	rotation.y = float(GameState.player_yaw)
	velocity = Vector3.ZERO
	if visual != null:
		visual.refresh_weapon(true)
	health_changed.emit(hp, max_hp)


func can_vault() -> bool:
	return state == S_FREE


func can_climb() -> bool:
	return state == S_FREE and stamina > 5.0


func can_carve() -> bool:
	return state == S_FREE


# ------------------------------------------------------------- main loop

func _physics_process(delta: float) -> void:
	if state == S_DEAD:
		_dead_time += delta
		state_t += delta
		if not input_enabled:
			return
		velocity.x = 0.0
		velocity.z = 0.0
		_finalize_move(delta)
		if _dead_time >= 2.6:
			respawn()
		return

	if hitstop_t > 0.0:
		hitstop_t = maxf(0.0, hitstop_t - delta)
		return

	_clock += delta
	state_t += delta
	if _counter_buff_t > 0.0:
		_counter_buff_t = maxf(0.0, _counter_buff_t - delta)
	_sync_camera_mode()
	if jump_slam_t > 0.0:
		jump_slam_t = maxf(0.0, jump_slam_t - delta)
	if throw_t > 0.0:
		throw_t = maxf(0.0, throw_t - delta)
	if weapon_throw_cd > 0.0:
		weapon_throw_cd = maxf(0.0, weapon_throw_cd - delta)
	if special_cd > 0.0:
		special_cd = maxf(0.0, special_cd - delta)
	if art2_cd > 0.0:
		art2_cd = maxf(0.0, art2_cd - delta)
	if skyfang_cd > 0.0:
		skyfang_cd = maxf(0.0, skyfang_cd - delta)
	_decay_style(delta)

	if not input_enabled:
		velocity.x = move_toward(velocity.x, 0.0, DECEL * delta)
		velocity.z = move_toward(velocity.z, 0.0, DECEL * delta)
		_finalize_move(delta)
		return

	if state == S_FREE:
		_scan_interactable()
	else:
		nearest_interactable = null

	match state:
		S_FREE:
			_state_free(delta)
		S_ATTACK:
			_state_attack(delta)
		S_SPECIAL_CHARGE:
			_state_charge(delta)
		S_DODGE:
			_state_dodge(delta)
		S_ITEM:
			_state_item(delta)
		S_STAGGER:
			_state_stagger(delta)
		S_CLIMB:
			_state_climb(delta)
		S_VAULT:
			_state_vault(delta)
		S_CARVE:
			_state_carve(delta)
		S_DEATHBLOW:
			_state_deathblow(delta)
		S_TACKLE:
			_state_tackle(delta)
		S_STRUGGLE:
			_state_struggle(delta)
		S_MOUNT:
			_state_mount(delta)
		_:
			state = S_FREE


func _scan_interactable() -> void:
	var best = null
	var best_score := 1e9
	for node in get_tree().get_nodes_in_group("interactable"):
		if not is_instance_valid(node) or not node.has_method("can_interact"):
			continue
		if not node.can_interact(self):
			continue
		var dx: float = global_position.x - node.global_position.x
		var dz: float = global_position.z - node.global_position.z
		var d := sqrt(dx * dx + dz * dz)
		var dy: float = absf(global_position.y - node.global_position.y)
		if d <= float(node.interact_radius) and dy <= 4.5 and d < best_score:
			best_score = d
			best = node
	nearest_interactable = best


func _finalize_move(delta: float) -> void:
	velocity.x += knockback_velocity.x
	velocity.z += knockback_velocity.z
	knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, 18.0 * delta)
	if _hop_vel > 0.0:
		velocity.y = _hop_vel
		_hop_vel = 0.0
	elif _just_jumped:
		_just_jumped = false
		velocity.y = maxf(velocity.y, JUMP_VELOCITY)
		if not is_on_floor():
			velocity.y = maxf(-32.0, velocity.y - GRAVITY * delta)
	elif is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y = maxf(-32.0, velocity.y - GRAVITY * delta)
	move_and_slide()
	if global_position.y < -6.0:
		global_position = respawn_point
		velocity = Vector3.ZERO
		knockback_velocity = Vector3.ZERO


func _regen_stamina(delta: float, rate: float = STAMINA_REGEN) -> void:
	if stamina_regen_delay > 0.0:
		stamina_regen_delay = maxf(0.0, stamina_regen_delay - delta)
		return
	stamina = minf(MAX_STAMINA, stamina + rate * delta)
	if stamina >= 20.0:
		exhausted = false


func _spend_stamina(cost: float) -> bool:
	if stamina < cost:
		_deny("Not enough stamina.")
		return false
	stamina -= cost
	stamina_regen_delay = 0.8
	if stamina <= 0.01:
		stamina = 0.0
		exhausted = true
	return true


func _play_sound(path: String) -> void:
	var stream = load(path)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -10.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _deny(text: String) -> void:
	if _clock - _last_deny_time < 0.8:
		return
	_last_deny_time = _clock
	GameState.message.emit(text, Color(0.95, 0.72, 0.45))


func _movement_dir() -> Vector3:
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if iv.length() < 0.05:
		return Vector3.ZERO
	var dir := Vector3.ZERO
	if camera_rig != null:
		dir = camera_rig.get_flat_right() * iv.x + camera_rig.get_flat_forward() * (-iv.y)
	else:
		dir = global_transform.basis.x * iv.x + global_transform.basis.z * iv.y
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()
	return dir


func _facing_dir() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func _desired_attack_dir() -> Vector3:
	if camera_rig != null and camera_rig.lock_target != null and is_instance_valid(camera_rig.lock_target):
		var t = camera_rig.lock_target
		if not t.has_method("is_targetable") or t.is_targetable():
			var d: Vector3 = t.global_position - global_position
			d.y = 0.0
			if d.length() > 0.2 and d.length() < 26.0:
				return d.normalized()
	if camera_rig != null:
		return camera_rig.get_flat_forward()
	return _facing_dir()


func _near_ledge() -> bool:
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	var fwd := _facing_dir()
	var origin := global_position + fwd * 1.4 + Vector3(0, 0.6, 0)
	var q := PhysicsRayQueryParameters3D.new()
	q.from = origin
	q.to = origin + Vector3(0, -3.0, 0)
	q.collision_mask = 1
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	return hit.is_empty()


func _near_wall() -> bool:
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	var fwd := _facing_dir()
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	for side in [right, -right]:
		var origin := global_position + Vector3(0, 1.0, 0)
		var q := PhysicsRayQueryParameters3D.new()
		q.from = origin
		q.to = origin + side * 1.6
		q.collision_mask = 1
		q.exclude = [self]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return true
	return false


func _face_dir(dir: Vector3) -> void:
	if dir.length_squared() < 0.001:
		return
	rotation.y = atan2(-dir.x, -dir.z)


func _state_free(delta: float) -> void:
	# Interaction comes first so a prompt press is never eaten by movement.
	if Input.is_action_just_pressed("interact") and nearest_interactable != null:
		nearest_interactable.interact(self)
		return

	if Input.is_action_just_pressed("heal"):
		_begin_item("heal")
		return
	if Input.is_action_just_pressed("sharpen"):
		_begin_item("sharpen")
		return
	if Input.is_action_just_pressed("place_trap"):
		_begin_item("place_trap")
		return
	if Input.is_action_just_pressed("use_pod"):
		_begin_item("lull_pod")
		return
	if Input.is_action_just_pressed("weapon_swap"):
		GameState.player_hp = hp
		GameState.cycle_weapon()
		GameState.player_hp = hp
		return
	if Input.is_action_just_pressed("style_swap"):
		cycle_style()
		return
	if Input.is_action_just_pressed("tackle"):
		if _try_tackle():
			return

	var move_dir := _movement_dir()
	if _agent_move_timer > 0.0:
		_agent_move_timer = maxf(0.0, _agent_move_timer - delta)
		if agent_move_override.length_squared() > 0.0001:
			move_dir = Vector3(agent_move_override.x, 0.0, agent_move_override.y).normalized()

	# Coyote time and jump buffer.
	var on_floor := is_on_floor()
	if on_floor:
		_coyote_t = COYOTE_TIME
	else:
		_coyote_t = maxf(0.0, _coyote_t - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_t = JUMP_BUFFER
	else:
		_jump_buffer_t = maxf(0.0, _jump_buffer_t - delta)
	_counter_window_t = maxf(0.0, _counter_window_t - delta)
	_parry_window = maxf(0.0, _parry_window - delta)

	# Air time, fall tracking and landing feedback.
	if on_floor and not _was_on_floor:
		var fall_dist := _fall_start_y - global_position.y
		if _jump_slam_pending:
			_jump_slam_pending = false
			_do_jump_slam(fall_dist)
		if fall_dist > 1.2:
			if camera_rig != null:
				camera_rig.add_trauma(clampf(fall_dist * 0.08, 0.0, 0.45))
			hitstop_t = maxf(hitstop_t, clampf(fall_dist * 0.02, 0.0, 0.08))
	if not on_floor:
		if _was_on_floor:
			_fall_start_y = global_position.y
		_air_time += delta
	else:
		_air_time = 0.0
		_air_jumps_used = 0
	_was_on_floor = on_floor

	if Input.is_action_just_pressed("dodge"):
		if _try_dodge(move_dir):
			return

	# Jump (can be invoked any time, like dodge).
	if _jump_buffer_t > 0.0:
		if _try_jump():
			_jump_buffer_t = 0.0

	var def := GameData.get_weapon(GameState.equipped_weapon)
	if Input.is_action_just_pressed("attack_light"):
		var light_id := String(def.get("air_start", def.get("light_start", ""))) if not on_floor else String(def.get("light_start", ""))
		if _begin_attack(light_id):
			return
	if Input.is_action_just_pressed("attack_heavy"):
		_parry_window = 0.18
		var heavy_id := String(def.get("air_heavy_start", def.get("heavy_start", ""))) if not on_floor else String(def.get("heavy_start", ""))
		if _begin_attack(heavy_id):
			return
	if Input.is_action_just_pressed("launcher"):
		if _begin_attack(String(def.get("launcher_move", "launch"))):
			return
	if Input.is_action_just_pressed("weapon_throw"):
		if _try_weapon_throw():
			return
	if Input.is_action_just_pressed("special"):
		if not is_on_floor():
			if art_slots >= 3 and skyfang_cd <= 0.0:
				_begin_skyfang()
			else:
				_jump_slam_pending = true
			return
		_begin_charge()
		return

	# Double-tap forward sprint.
	if Input.is_action_just_pressed("move_forward"):
		if _clock - _last_forward_tap <= DOUBLE_TAP_WINDOW:
			sprint_toggle = true
		_last_forward_tap = _clock
	if not Input.is_action_pressed("move_forward") and not Input.is_action_pressed("move_back"):
		sprint_toggle = false

	var moving := move_dir.length() > 0.05
	var hold_sprint := Input.is_action_pressed("sprint")
	var wants_sprint := moving and (hold_sprint or sprint_toggle) and not exhausted and stamina > 0.0 and on_floor
	var speed := SPRINT_SPEED if wants_sprint else WALK_SPEED
	speed *= float(def.get("move_speed_mult", 1.0))
	# Slope-aware speed: slower uphill, faster downhill.
	if on_floor:
		var fwd := move_dir
		if fwd.length() > 0.05:
			var slope := get_floor_normal()
			speed *= clampf(slope.y, 0.7, 1.0)

	var target_vel := move_dir * speed if moving else Vector3.ZERO
	var accel := ACCEL if on_floor else ACCEL * 0.35
	var decel := DECEL if on_floor else DECEL * 0.2
	velocity.x = move_toward(velocity.x, target_vel.x, (accel if moving else decel) * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, (accel if moving else decel) * delta)
	if moving:
		_face_dir_lerp(move_dir, clampf(delta * 13.0, 0.0, 1.0))

	if wants_sprint:
		stamina = maxf(0.0, stamina - SPRINT_DRAIN * delta)
		stamina_regen_delay = 0.65
		if stamina <= 0.01:
			exhausted = true
			sprint_toggle = false
	else:
		_regen_stamina(delta)

	_finalize_move(delta)


func _face_dir_lerp(dir: Vector3, weight: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target, weight)


# ---------------------------------------------------------------- dodge

func _try_dodge(move_dir: Vector3 = Vector3.ZERO) -> bool:
	if not (state == S_FREE or (state == S_ATTACK and _attack_active_complete()) or state == S_SPECIAL_CHARGE or state == S_ITEM):
		return false
	if stamina < DODGE_COST:
		_deny("Not enough stamina to dodge.")
		return false
	var dir := move_dir
	dodge_backstep = false
	if dir.length() < 0.05:
		dodge_backstep = true
		dir = -_facing_dir()
	dir.y = 0.0
	dir = dir.normalized()
	_spend_stamina(DODGE_COST)
	state = S_DODGE
	state_t = 0.0
	_last_dodge_t = _clock
	dodge_dir = dir
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	charge_t = 0.0
	charged_ratio = 0.0
	climb_surface = null
	item_channel = ""
	if not dodge_backstep:
		_face_dir(dir)
	velocity.x = dir.x * dodge_speed
	velocity.z = dir.z * dodge_speed
	var hop := float(STYLE_DEFS[style_id]["dodge_hop"])
	if hop > 0.0:
		_hop_vel = hop
	nearest_interactable = null
	_play_sound("res://assets/audio/dodge.wav")
	dodge_started.emit(global_position, dir)
	return true


func _try_jump() -> bool:
	if not (state == S_FREE or (state == S_ATTACK and _attack_active_complete()) or state == S_SPECIAL_CHARGE or state == S_ITEM or state == S_DODGE):
		return false
	var can_ground_jump := is_on_floor() or _coyote_t > 0.0
	var can_air_jump := (not is_on_floor()) and _air_jumps_used < int(STYLE_DEFS[style_id]["air_jumps"])
	if not (can_ground_jump or can_air_jump):
		return false
	if can_air_jump:
		_air_jumps_used += 1
		GameState.message.emit("Air jump", Color(0.85, 0.95, 1.0))
	else:
		GameState.message.emit("Jump", Color(0.85, 0.95, 1.0))
	velocity.y = JUMP_VELOCITY
	_play_sound("res://assets/audio/dodge.wav")
	_just_jumped = true
	state = S_FREE
	state_t = 0.0
	if camera_rig != null:
		camera_rig.add_trauma(0.08)
	return true


func _do_jump_slam(fall_dist: float) -> void:
	jump_slam_t = 0.55
	var skyfang := _skyfang_armed
	_skyfang_armed = false
	var radius := 6.0 if skyfang else 4.5
	var dmg_base := 90 + int(fall_dist * 12.0)
	if skyfang:
		dmg_base = int(float(dmg_base) * 1.5)
	for m in get_tree().get_nodes_in_group("monsters"):
		if not is_instance_valid(m) or not m.has_method("take_hit"):
			continue
		if m.global_position.distance_to(global_position) > radius:
			continue
		m.take_hit("body", float(dmg_base), global_position, Vector3.UP, {"knockback": 6.0, "hitstop": 0.12, "shake": 0.5})
	if camera_rig != null:
		camera_rig.add_trauma(0.6)
	slammed.emit(global_position)
	GameState.message.emit("SKYFANG!" if skyfang else "Slam!", Color(0.95, 0.7, 0.35))
	_play_sound("res://assets/audio/slam.wav")
	hitstop_t = maxf(hitstop_t, 0.15)


func _begin_skyfang() -> void:
	_skyfang_armed = true
	_jump_slam_pending = true
	skyfang_cd = SKYFANG_COOLDOWN
	velocity.y = maxf(velocity.y, JUMP_VELOCITY * 0.9)
	velocity.x += _facing_dir().x * 3.0
	velocity.z += _facing_dir().z * 3.0
	_play_sound("res://assets/audio/dodge.wav")
	GameState.message.emit("Skyfang! Dive onto the target.", Color(0.95, 0.8, 0.45))


func _state_dodge(delta: float) -> void:
	var p := clampf(state_t / dodge_duration, 0.0, 1.0)
	var spd := dodge_speed * (1.0 - 0.5 * p)
	velocity.x = dodge_dir.x * spd
	velocity.z = dodge_dir.z * spd
	# Allow an attack to cancel the tail of the roll.
	if state_t > dodge_iframe_end and Input.is_action_just_pressed("attack_light"):
		var def := GameData.get_weapon(GameState.equipped_weapon)
		if _begin_attack(String(def.get("light_start", ""))):
			return
	if state_t >= dodge_duration:
		state = S_FREE
		state_t = 0.0
		velocity.x *= 0.25
		velocity.z *= 0.25
		return
	_finalize_move(delta)


# -------------------------------------------------------------- attacks

func _begin_attack(move_id: String, from_free_after_charge: bool = false) -> bool:
	var def := GameData.get_weapon(GameState.equipped_weapon)
	var moves: Dictionary = def.get("moves", {})
	if not moves.has(move_id):
		return false
	var move: Dictionary = moves[move_id]
	if String(move.get("type", "")) == "dash" and from_free_after_charge:
		return false
	if not _spend_stamina(float(move.get("stamina", 0.0))):
		combo_queued = ""
		return false
	state = S_ATTACK
	state_t = 0.0
	current_move_id = move_id
	current_move = move
	charged_ratio = 0.0
	charge_t = 0.0
	combo_queued = ""
	_active_hit_timer = 0.0
	climb_surface = null
	item_channel = ""
	nearest_interactable = null
	var fwd := _desired_attack_dir()
	_attack_forward = fwd
	_face_dir(fwd)
	velocity.x *= 0.2
	velocity.z *= 0.2
	# Track context for sprint/dash/jump/terrain attack variants.
	_attack_context = ""
	var near_ledge := _near_ledge()
	var near_wall := _near_wall()
	if not is_on_floor():
		if _clock - _last_dodge_t <= 0.35:
			_attack_context = "dashjump"
		elif near_wall:
			_attack_context = "wallrun"
		elif velocity.y > 0.5:
			_attack_context = "jump"
		elif near_ledge:
			_attack_context = "ledge"
		else:
			_attack_context = "jump"
	elif near_ledge:
		_attack_context = "ledge"
	elif near_wall and _movement_dir().length() > 0.05:
		_attack_context = "wallrun"
	elif _is_sprinting():
		_attack_context = "sprint"
	elif _clock - _last_dodge_t <= 0.35:
		_attack_context = "dash"
	if _attack_context == "jump":
		GameState.message.emit("Jump attack", Color(0.95, 0.85, 0.55))
	elif _attack_context == "sprint":
		GameState.message.emit("Sprint attack", Color(0.95, 0.85, 0.55))
	elif _attack_context == "dash":
		GameState.message.emit("Dash attack", Color(0.95, 0.85, 0.55))
	elif _attack_context == "dashjump":
		GameState.message.emit("Dash-jump attack", Color(0.95, 0.85, 0.55))
	elif _attack_context == "ledge":
		GameState.message.emit("Ledge launch", Color(0.95, 0.85, 0.55))
	elif _attack_context == "wallrun":
		GameState.message.emit("Wall-run attack", Color(0.95, 0.85, 0.55))
	if _attack_context != "" and camera_rig != null:
		camera_rig.add_trauma(0.12)
	_play_sound("res://assets/audio/hit.wav")
	attack_started.emit(move_id, String(move.get("name", move_id)))
	return true


func _try_weapon_throw() -> bool:
	if weapon_throw_cd > 0.0 or state != S_FREE:
		return false
	var target = _find_monster_in_range(18.0)
	if target == null:
		_deny("No target in range for a weapon throw.")
		return false
	var dir: Vector3 = target.global_position - global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.05 else _facing_dir()
	_face_dir(dir)
	var def := GameData.get_weapon(GameState.equipped_weapon)
	var damage := 58.0 * float(def.get("damage_mult", 1.0))
	var move: Dictionary = {
		"name": "Weapon Throw", "type": "throw", "damage": damage,
		"knockback": 4.0, "hitstop": 0.08, "shake": 0.5, "posture": 12.0,
	}
	throw_origin = global_position + Vector3(0, 1.45, 0)
	throw_target_pos = target.global_position + Vector3(0, 1.5, 0)
	var result: Dictionary = target.take_hit("body", damage, throw_target_pos, dir, move)
	if bool(result.get("hit", false)):
		_play_sound("res://assets/audio/heavy.wav")
		_gain_style(6.0, "throw")
		hit_landed.emit(target.global_position + Vector3(0, 1.8, 0), int(result.get("damage", 0)), "body", 1.0, bool(result.get("killed", false)), bool(result.get("enraged", false)))
		GameState.message.emit("Weapon thrown and recalled.", Color(0.9, 0.82, 0.55))
	weapon_throw_cd = 1.4
	throw_t = 0.6
	if camera_rig != null:
		camera_rig.add_trauma(0.18)
	return true


func _begin_charge() -> void:
	if not (state == S_FREE or (state == S_ATTACK and _attack_active_complete())):
		return
	if special_cd > 0.0:
		_deny("Finisher recharging: %.1f s." % special_cd)
		return
	var def := GameData.get_weapon(GameState.equipped_weapon)
	var move_id := String(def.get("special_move", ""))
	var moves: Dictionary = def.get("moves", {})
	if not moves.has(move_id):
		return
	var move: Dictionary = moves[move_id]
	if stamina < float(move.get("stamina", 0.0)):
		_deny("Not enough stamina for the finisher.")
		return
	state = S_SPECIAL_CHARGE
	state_t = 0.0
	current_move_id = move_id
	current_move = move
	charge_t = 0.0
	charged_ratio = 0.0
	combo_queued = ""
	nearest_interactable = null
	velocity.x = 0.0
	velocity.z = 0.0


func _state_charge(delta: float) -> void:
	charge_t += delta
	var move := current_move
	var charge_time := maxf(float(move.get("charge_time", 1.0)), 0.1)
	var move_dir := _movement_dir()
	# Slow shuffle while charging, and keep facing the camera/target.
	velocity.x = move_toward(velocity.x, move_dir.x * 1.3, 30.0 * delta)
	velocity.z = move_toward(velocity.z, move_dir.z * 1.3, 30.0 * delta)
	if state_t < charge_time * 0.85:
		_face_dir_lerp(_desired_attack_dir(), clampf(delta * 9.0, 0.0, 1.0))

	if Input.is_action_just_pressed("dodge"):
		if _try_dodge(move_dir):
			return
	if Input.is_action_just_released("special") or charge_t >= charge_time + 0.05 or Input.is_action_just_pressed("attack_heavy"):
		# A quick tap, not a hold, is hunter art 2 when the style allows it.
		if charge_t < ART2_TAP_TIME and art_slots >= 2 and art2_cd <= 0.0 and _try_art2():
			return
		var ratio := clampf(charge_t / charge_time, 0.0, 1.0)
		ratio = maxf(ratio, float(move.get("min_charge", 0.2)))
		if not _spend_stamina(float(move.get("stamina", 0.0))):
			state = S_FREE
			state_t = 0.0
			return
		charged_ratio = ratio
		special_cd = SPECIAL_COOLDOWN
		state = S_ATTACK
		state_t = 0.0
		combo_queued = ""
		_active_hit_timer = 0.0
		var fwd := _desired_attack_dir()
		_attack_forward = fwd
		_face_dir(fwd)
		GameState.message.emit("Dash! x%.0f%%" % (charged_ratio * 100.0), Color(0.95, 0.75, 0.3))
		_play_sound("res://assets/audio/heavy.wav")
		if camera_rig != null:
			camera_rig.add_trauma(0.35)
		attack_started.emit(current_move_id, String(move.get("name", current_move_id)))
		return
	_finalize_move(delta)


func _state_attack(delta: float) -> void:
	var move := current_move
	if move.is_empty():
		state = S_FREE
		return
	var startup := maxf(float(move.get("startup", 0.2)), 0.01)
	var active := maxf(float(move.get("active", 0.1)), 0.01)
	var recovery := maxf(float(move.get("recovery", 0.3)), 0.01)
	var total := startup + active + recovery
	var is_dash := String(move.get("type", "")) == "dash"
	var fwd := _facing_dir()

	# Slight steering during startup, then commit.
	if state_t < startup * 0.55:
		_face_dir_lerp(_desired_attack_dir(), clampf(delta * 12.0, 0.0, 1.0))
		fwd = _facing_dir()

	if is_dash:
		if state_t >= startup and state_t < startup + active:
			velocity.x = fwd.x * float(move.get("dash_speed", 14.0))
			velocity.z = fwd.z * float(move.get("dash_speed", 14.0))
		else:
			velocity.x = move_toward(velocity.x, 0.0, 70.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 70.0 * delta)
	else:
		var lunge_window := startup + active * 0.5
		if state_t <= lunge_window:
			var lunge_speed := float(move.get("lunge", 0.0)) / maxf(lunge_window, 0.05)
			if _attack_context in ["ledge", "wallrun", "dashjump"]:
				lunge_speed *= 1.25
			velocity.x = fwd.x * lunge_speed
			velocity.z = fwd.z * lunge_speed
			if _attack_context == "ledge":
				velocity.y = maxf(velocity.y, 4.5)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 55.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 55.0 * delta)

	# Active hit frames.
	if state_t >= startup - 0.0001 and state_t <= startup + active + 0.0001:
		_active_hit_timer -= delta
		if _active_hit_timer <= 0.0:
			_do_hit_check(move, is_dash)
			var interval := float(move.get("hit_interval", 0.0))
			_active_hit_timer = interval if interval > 0.0 else 9999.0

	# Seamless weapon switching keeps the current move and updates the model.
	if Input.is_action_just_pressed("weapon_swap") and state_t >= startup * 0.45:
		GameState.player_hp = hp
		GameState.cycle_weapon()
		GameState.player_hp = hp
		GameState.message.emit("Weapon switch", Color(0.85, 0.92, 1.0))

	# Buffer the next light/heavy input at any point in the move.
	if Input.is_action_just_pressed("attack_light"):
		combo_queued = "light"
	elif Input.is_action_just_pressed("attack_heavy"):
		combo_queued = "heavy"

	# Each invoked attack finishes its active frames before a new action can start.
	if state_t >= startup + active:
		if Input.is_action_just_pressed("tackle") and _try_tackle():
			return
		if Input.is_action_just_pressed("special") and is_on_floor():
			_begin_charge()
			if state == S_SPECIAL_CHARGE:
				return
		if Input.is_action_just_pressed("dodge"):
			if _try_dodge(_movement_dir()):
				return

	# Combo chain after a short transition window once the active phase is complete.
	var active_end := startup + active
	var chain_t := maxf(active_end + TRANSITION_WINDOW, active_end + recovery * float(move.get("chain_at", 0.45)))
	if state_t >= chain_t and combo_queued != "":
		var next_id := String(move.get("next_" + combo_queued, ""))
		var queued := combo_queued
		combo_queued = ""
		if next_id != "":
			if _begin_attack(next_id):
				return
		elif queued != "":
			pass

	if state_t >= total:
		state = S_FREE
		state_t = 0.0
		current_move = {}
		current_move_id = ""
		combo_queued = ""
		charged_ratio = 0.0
		velocity.x *= 0.35
		velocity.z *= 0.35
		return

	_finalize_move(delta)


func _move_damage(move: Dictionary, is_dash: bool) -> float:
	var def := GameData.get_weapon(GameState.equipped_weapon)
	var base := 0.0
	if is_dash:
		base = lerpf(float(move.get("damage_min", 60.0)), float(move.get("damage_max", 150.0)), charged_ratio)
	else:
		base = float(move.get("damage", 0.0))
	return base * float(def.get("damage_mult", 1.0))


func _do_hit_check(move: Dictionary, is_dash: bool) -> void:
	var world := get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	var hit_range := float(move.get("hit_range", 2.5))
	var hit_arc := float(move.get("hit_arc", 120.0))
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = hit_range + 1.3
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, 1.2, 0))
	query.collision_mask = INTERACT_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var results := space.intersect_shape(query, 32)
	if results.is_empty():
		return

	var forward := _facing_dir()
	var fp_mode := camera_rig != null and camera_rig.has_method("is_first_person") and camera_rig.is_first_person()
	var fp_aim: Dictionary = {}
	var fp_cam_dir := Vector3.ZERO
	var fp_cam_pos := Vector3.ZERO
	if fp_mode:
		fp_aim = camera_rig.aim_probe(hit_range + 4.0)
		fp_cam_dir = camera_rig.get_aim_forward()
		fp_cam_pos = camera_rig.global_position
	var origin2 := Vector2(global_position.x, global_position.z)
	var best_by_monster: Dictionary = {}
	for r in results:
		var col = r.get("collider")
		if col == null or not is_instance_valid(col):
			continue
		if not col.is_in_group("monster_hit_zone"):
			continue
		var monster = col.get_meta("monster", null)
		if monster == null or not is_instance_valid(monster):
			continue
		if not monster.has_method("take_hit") or not monster.is_alive():
			continue
		var part := String(col.get_meta("part", "body"))
		var zone_radius := float(col.get_meta("radius", 0.6))
		var cpos: Vector3 = col.global_position
		var flat := Vector3(cpos.x - global_position.x, 0.0, cpos.z - global_position.z)
		var dist := flat.length()
		if dist > hit_range + zone_radius * 0.35:
			continue
		if fp_mode:
			var to3 := cpos - fp_cam_pos
			if to3.length() > 0.1 and rad_to_deg(fp_cam_dir.angle_to(to3.normalized())) > hit_arc * 0.5 + 28.0:
				continue
		else:
			var angle_deg := 0.0
			if dist > 0.05:
				angle_deg = rad_to_deg(forward.angle_to(flat.normalized()))
			if angle_deg > hit_arc * 0.5 + 8.0:
				continue
			if absf(cpos.y - (global_position.y + 1.2)) > 3.4:
				continue
		var mult := float(col.get_meta("zone_mult", 1.0))
		var score := dist - (mult - 1.0) * 0.45
		if fp_mode and not fp_aim.is_empty() and fp_aim.get("monster") == monster and String(fp_aim.get("part", "")) == part:
			score -= 8.0
		var mid: int = monster.get_instance_id()
		if not best_by_monster.has(mid) or score < float(best_by_monster[mid]["score"]):
			best_by_monster[mid] = {"col": col, "part": part, "monster": monster, "score": score, "pos": cpos, "mult": mult}

	if best_by_monster.is_empty():
		return

	var def := GameData.get_weapon(GameState.equipped_weapon)
	var tier := GameState.sharpness_tier()
	var raw := _move_damage(move, is_dash) * float(tier["mult"])
	if _counter_window_t > 0.0:
		raw *= 1.5
		_counter_window_t = 0.0
		GameState.message.emit("Counter!", Color(1.0, 0.55, 0.25))
		_play_sound("res://assets/audio/heavy.wav")
		if camera_rig != null:
			camera_rig.add_trauma(0.2)
	if _counter_buff_t > 0.0:
		raw *= 1.65
		_counter_buff_t = 0.0
		GameState.message.emit("Overpower counter!", Color(1.0, 0.72, 0.3))
		_play_sound("res://assets/audio/heavy.wav")
		if camera_rig != null:
			camera_rig.add_trauma(0.22)
	match _attack_context:
		"sprint":
			raw *= 1.15
		"dash":
			raw *= 1.25
		"jump":
			raw *= 1.2
		"dashjump":
			raw *= 1.45
		"ledge":
			raw *= 1.35
		"wallrun":
			raw *= 1.3
	if not is_on_floor():
		raw *= float(STYLE_DEFS[style_id]["air_mult"])
	for mid in best_by_monster:
		var entry: Dictionary = best_by_monster[mid]
		var monster = entry["monster"]
		var hit_pos: Vector3 = entry["pos"]
		var hit_normal := (global_position - hit_pos)
		hit_normal.y = 0.0
		if hit_normal.length_squared() > 0.0001:
			hit_normal = hit_normal.normalized()
		else:
			hit_normal = -forward
		# Compute swept blade velocity along the swing arc so directional flinch matches the cut vector.
		var move_id_str := current_move_id
		var swing_sgn := 1.0 if (move_id_str.ends_with("1") or move_id_str.ends_with("3") or move_id_str.ends_with("s1")) else -1.0
		var swing_tan := Vector3(-forward.z, 0.0, forward.x) * swing_sgn
		var blade_speed := 10.5 if String(move.get("input", "")) == "heavy" else 7.5
		if is_dash:
			blade_speed = 13.0
		var blade_vel := (forward * 0.45 + swing_tan * 0.85).normalized() * blade_speed + Vector3(0.0, 1.5 if float(move.get("launch", 0.0)) > 0.0 else 0.0, 0.0)
		var hit_move := move.duplicate()
		hit_move["blade_vel"] = blade_vel
		hit_move["hit_normal"] = hit_normal
		var result: Dictionary = monster.take_hit(entry["part"], raw, hit_pos, forward, hit_move)
		if not bool(result.get("hit", false)):
			continue
		var dmg := int(result.get("damage", 0))
		var part := String(entry["part"])
		var zone_mult := float(result.get("zone_mult", 1.0))
		var killed := bool(result.get("killed", false))
		var enraged := bool(result.get("enraged", false))
		if float(move.get("launch", 0.0)) > 0.0 and monster.has_method("apply_launch"):
			monster.apply_launch(float(move.get("launch", 0.0)))
			GameState.message.emit("Launcher! Air juggle is open.", Color(0.85, 0.95, 1.0))
			_attack_context = "air"
		if not is_on_floor() and velocity.y < 1.0:
			velocity.y = maxf(velocity.y, 2.2)
		var style_key := String(move.get("input", "")) + ":" + part + ":" + String(move.get("name", ""))
		_gain_style(3.0 + (1.5 if part == "head" else 0.0) + (2.0 if _attack_context != "" else 0.0), style_key)
		hitstop_t = maxf(hitstop_t, float(move.get("hitstop", 0.07)) * HITSTOP_SCALE)
		if camera_rig != null:
			camera_rig.add_trauma(float(move.get("shake", 0.45)) + (0.25 if part == "head" else 0.0))
		if monster.has_method("apply_hitstop"):
			monster.apply_hitstop(float(move.get("hitstop", 0.05)) * 0.8 * HITSTOP_SCALE)
		var cost := float(def.get("sharpness_cost", 1.0))
		GameState.consume_sharpness(cost)
		special_cd = maxf(0.0, special_cd - SPECIAL_HIT_REFUND)
		var vfx_nodes := get_tree().get_nodes_in_group("vfx")
		if not vfx_nodes.is_empty() and is_instance_valid(vfx_nodes[0]) and vfx_nodes[0].has_method("spawn_hit"):
			vfx_nodes[0].spawn_hit(hit_pos, dmg, part, zone_mult, hit_normal)
		hit_landed.emit(hit_pos, dmg, part, zone_mult, killed, enraged)
		# An air hit on a weak point drives the hunter onto the monster.
		if not is_on_floor() and zone_mult >= 1.5 and monster.has_method("can_be_mounted") and monster.can_be_mounted():
			if _start_mount(monster, part):
				return


func _try_art2() -> bool:
	if art_slots < 2 or art2_cd > 0.0:
		return false
	if not _spend_stamina(ART2_STAMINA):
		return false
	art2_cd = ART2_COOLDOWN
	var def := GameData.get_weapon(GameState.equipped_weapon)
	var dmg := 34.0 * float(def.get("damage_mult", 1.0))
	var move: Dictionary = {"name": "Woundbreaker", "knockback": 2.0, "hitstop": 0.08, "shake": 0.45, "posture": 26.0}
	var fwd := _facing_dir()
	for m in get_tree().get_nodes_in_group("monsters"):
		if not is_instance_valid(m) or not m.has_method("take_hit") or not m.is_alive():
			continue
		if m.global_position.distance_to(global_position) > 3.8:
			continue
		m.take_hit("body", dmg, m.global_position, fwd, move)
	_gain_style(8.0, "art2")
	GameState.message.emit("Hunter art: Woundbreaker!", Color(1.0, 0.84, 0.45))
	_play_sound("res://assets/audio/heavy.wav")
	hitstop_t = maxf(hitstop_t, 0.1)
	if camera_rig != null:
		camera_rig.add_trauma(0.4)
	state = S_FREE
	state_t = 0.0
	current_move = {}
	current_move_id = ""
	charge_t = 0.0
	charged_ratio = 0.0
	return true


# ------------------------------------------------------------ tackle / struggle

func _try_tackle() -> bool:
	if not (state == S_FREE or (state == S_ATTACK and _attack_active_complete())):
		return false
	if stamina < TACKLE_COST:
		_deny("Not enough stamina to tackle.")
		return false
	_spend_stamina(TACKLE_COST)
	state = S_TACKLE
	state_t = 0.0
	tackle_dir = _desired_attack_dir()
	tackle_dir.y = 0.0
	if tackle_dir.length() < 0.05:
		tackle_dir = _facing_dir()
	tackle_dir = tackle_dir.normalized()
	_face_dir(tackle_dir)
	velocity.x = tackle_dir.x * TACKLE_SPEED
	velocity.z = tackle_dir.z * TACKLE_SPEED
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	charge_t = 0.0
	charged_ratio = 0.0
	tackle_contact_done = false
	nearest_interactable = null
	_play_sound("res://assets/audio/dodge.wav")
	tackled.emit(global_position + Vector3(0, 1.1, 0), tackle_dir)
	if camera_rig != null:
		camera_rig.add_trauma(0.18)
	return true


func _state_tackle(delta: float) -> void:
	var steer := _desired_attack_dir()
	if state_t < 0.09 and steer.length_squared() > 0.001:
		tackle_dir = steer.normalized()
		_face_dir_lerp(tackle_dir, clampf(delta * 18.0, 0.0, 1.0))
	var drive := TACKLE_SPEED * (0.75 if state_t < TACKLE_GUARD_END else 0.35)
	velocity.x = move_toward(velocity.x, tackle_dir.x * drive, 45.0 * delta)
	velocity.z = move_toward(velocity.z, tackle_dir.z * drive, 45.0 * delta)
	if not tackle_contact_done:
		for m in get_tree().get_nodes_in_group("monsters"):
			if not is_instance_valid(m) or not m.has_method("take_hit") or not m.is_alive():
				continue
			var d: float = global_position.distance_to(m.global_position)
			if d <= 3.2:
				if m.has_method("apply_posture"):
					m.apply_posture(12.0)
				tackle_contact_done = true
				_gain_style(4.0, "tackle")
				GameState.message.emit("Tackle hit!", Color(0.95, 0.82, 0.48))
				if camera_rig != null:
					camera_rig.add_trauma(0.2)
				break
	if state_t >= TACKLE_TIME:
		state = S_FREE
		state_t = 0.0
		tackle_dir = Vector3.ZERO
		velocity.x *= 0.35
		velocity.z *= 0.35
		return
	_finalize_move(delta)


func _begin_struggle(monster, kind: String, amount: float, source_pos: Vector3, knockback_force: float) -> void:
	state = S_STRUGGLE
	state_t = 0.0
	struggle_monster = monster
	struggle_kind = kind
	struggle_amount = amount
	struggle_source = source_pos
	struggle_knockback = knockback_force
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	charge_t = 0.0
	charged_ratio = 0.0
	tackle_dir = Vector3.ZERO
	var dir := source_pos - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		_face_dir(dir.normalized())
	_play_sound("res://assets/audio/parry.wav")
	parried.emit(global_position + Vector3(0, 1.2, 0))
	struggle_started.emit(monster, kind)
	GameState.message.emit("STRUGGLE! Press PARRY (RMB/Y) or ATTACK to overpower.", Color(1.0, 0.72, 0.3))
	if camera_rig != null:
		camera_rig.add_trauma(0.4)
	hitstop_t = maxf(hitstop_t, 0.12)
	if monster != null and is_instance_valid(monster) and monster.has_method("apply_parry"):
		monster.apply_parry()


func _state_struggle(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	var win := ""
	if Input.is_action_just_pressed("attack_heavy") or Input.is_action_just_pressed("tackle"):
		win = "parry"
	elif Input.is_action_just_pressed("attack_light") or Input.is_action_just_pressed("special"):
		win = "light"
	if win != "":
		_resolve_struggle(true, win)
		return
	if state_t >= STRUGGLE_TIME:
		_resolve_struggle(false, "")
		return
	_finalize_move(delta)


func _resolve_struggle(won: bool, input_kind: String) -> void:
	var monster = struggle_monster
	if won:
		_gain_style(14.0, "struggle")
		GameState.message.emit("Overpower! Counter!", Color(1.0, 0.72, 0.3))
		struggle_won.emit(monster, input_kind)
		if monster != null and is_instance_valid(monster) and monster.has_method("apply_posture"):
			monster.apply_posture(32.0 if input_kind == "parry" else 22.0)
		if camera_rig != null:
			camera_rig.add_trauma(0.35)
		state = S_FREE
		state_t = 0.0
		_counter_buff_t = 1.2
		var def := GameData.get_weapon(GameState.equipped_weapon)
		var start_id := String(def.get("heavy_start", "")) if input_kind == "parry" else String(def.get("light_start", ""))
		if start_id != "":
			_begin_attack(start_id)
	else:
		struggle_lost.emit(monster)
		var dmg := maxf(1.0, struggle_amount * 0.4 * (1.0 - GameState.damage_reduction()))
		hp = maxf(0.0, hp - dmg)
		GameState.player_hp = hp
		health_changed.emit(hp, max_hp)
		hurt.emit(global_position + Vector3(0, 1.0, 0), int(dmg))
		GameState.message.emit("Struggle broken! Shoved back.", Color(1.0, 0.4, 0.3))
		var dir := global_position - struggle_source
		dir.y = 0.0
		if dir.length() < 0.05:
			dir = -_facing_dir()
		knockback_velocity += dir.normalized() * maxf(6.0, struggle_knockback)
		state = S_STAGGER
		state_t = 0.0
		stagger_duration = 0.55
		if hp <= 0.0:
			_die()
	struggle_monster = null
	struggle_kind = ""
	struggle_amount = 0.0


# ------------------------------------------------------------------ mount

func _start_mount(monster, part: String) -> bool:
	if state != S_ATTACK or is_on_floor():
		return false
	if monster == null or not is_instance_valid(monster) or not monster.has_method("begin_mount"):
		return false
	if not monster.begin_mount():
		return false
	state = S_MOUNT
	state_t = 0.0
	mount_monster = monster
	mount_gauge = 0.0
	mount_t = 0.0
	mount_phase_t = 0.0
	mount_window_open = false
	mount_weak = part
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	nearest_interactable = null
	_gain_style(10.0, "mount")
	GameState.message.emit("MOUNTED! Press ATTACK (LMB/X) in the struggle window.", Color(1.0, 0.82, 0.4))
	_play_sound("res://assets/audio/parry.wav")
	if camera_rig != null:
		camera_rig.add_trauma(0.45)
	hitstop_t = maxf(hitstop_t, 0.1)
	mount_started.emit(monster)
	return true


func _state_mount(delta: float) -> void:
	if mount_monster == null or not is_instance_valid(mount_monster) or not mount_monster.is_alive():
		_finish_mount(false)
		return
	var monster = mount_monster
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	mount_t += delta
	mount_phase_t += delta
	if monster.rig != null:
		global_position = monster.rig.get_bone_world_position("spine") + Vector3(0, 0.55, 0)
	rotation.y = monster.rotation.y
	if mount_window_open:
		if Input.is_action_just_pressed("attack_light") or Input.is_action_just_pressed("attack_heavy") or Input.is_action_just_pressed("tackle") or Input.is_action_just_pressed("dodge"):
			mount_gauge = minf(100.0, mount_gauge + MOUNT_WINDOW_GAIN)
			mount_window_open = false
			mount_phase_t = 0.0
			_gain_style(4.0, "mount_hit")
			hitstop_t = maxf(hitstop_t, 0.05)
			if camera_rig != null:
				camera_rig.add_trauma(0.22)
			_play_sound("res://assets/audio/hit.wav")
		elif mount_phase_t >= MOUNT_WINDOW_TIME:
			mount_gauge = maxf(0.0, mount_gauge - MOUNT_WINDOW_MISS)
			mount_window_open = false
			mount_phase_t = 0.0
			GameState.message.emit("Shaken! Hold on.", Color(1.0, 0.6, 0.4))
			_play_sound("res://assets/audio/monster.wav")
	else:
		mount_gauge = minf(100.0, mount_gauge + MOUNT_PASSIVE_GAIN * delta)
		if mount_phase_t >= MOUNT_BUILD_TIME:
			mount_window_open = true
			mount_phase_t = 0.0
	if mount_gauge >= 100.0:
		_finish_mount(true)
	elif mount_t >= MOUNT_TIME_MAX or mount_gauge <= 0.0:
		_finish_mount(false)


func _finish_mount(takedown: bool) -> void:
	var monster = mount_monster
	mount_monster = null
	mount_window_open = false
	mount_phase_t = 0.0
	if takedown and monster != null and is_instance_valid(monster) and monster.is_alive():
		var fwd := _facing_dir()
		monster.take_hit(mount_weak, MOUNT_TAKEDOWN_DAMAGE, monster.global_position, fwd, {"knockback": 2.0, "hitstop": 0.14, "posture": MOUNT_TAKEDOWN_POSTURE})
		_gain_style(18.0, "takedown")
		GameState.message.emit("TAKEDOWN!", Color(1.0, 0.78, 0.35))
		_play_sound("res://assets/audio/heavy.wav")
		hitstop_t = maxf(hitstop_t, 0.16)
		if camera_rig != null:
			camera_rig.add_trauma(0.6)
	else:
		GameState.message.emit("Thrown off!", Color(1.0, 0.5, 0.35))
		_play_sound("res://assets/audio/heavy.wav")
		if camera_rig != null:
			camera_rig.add_trauma(0.35)
	if monster != null and is_instance_valid(monster) and monster.has_method("end_mount"):
		monster.end_mount(takedown)
	# Step off the monster onto the ground behind it.
	var back := -_facing_dir()
	global_position += back * 2.6
	global_position.y = maxf(global_position.y - 2.2, 0.2)
	velocity.x = back.x * 3.0
	velocity.z = back.z * 3.0
	mount_gauge = 0.0
	mount_t = 0.0
	state = S_FREE
	state_t = 0.0
	mount_finished.emit(monster, takedown)


# ------------------------------------------------------------------ items

func _find_monster_in_range(max_dist: float, state_filter: int = -1):
	var best = null
	var best_d := max_dist
	for m in get_tree().get_nodes_in_group("monsters"):
		if not is_instance_valid(m) or not (m is Monster):
			continue
		if not m.is_alive():
			continue
		var d: float = global_position.distance_to(m.global_position)
		if d <= best_d:
			if state_filter >= 0 and int(m.state) != state_filter:
				continue
			best_d = d
			best = m
	return best


func _begin_item(channel: String) -> void:
	var duration := 0.55
	match channel:
		"heal":
			if GameState.item_count("herb_poultice") <= 0:
				_deny("No Herb Poultice. Open the supply box in Brindlewatch.")
				return
			if hp >= max_hp - 0.5:
				_deny("Health is already full.")
				return
			duration = float(GameData.get_item("herb_poultice").get("use_time", 1.25))
		"sharpen":
			if GameState.item_count("whetstone") <= 0:
				_deny("No Whetstone. Open the supply box in Brindlewatch.")
				return
			if GameState.get_sharpness() >= GameState.max_sharpness() - 0.5:
				_deny("Weapon is already keen.")
				return
			duration = float(GameData.get_item("whetstone").get("use_time", 2.0))
		"place_trap":
			if GameState.item_count("snare_trap") <= 0:
				_deny("No Snare Trap.")
				return
		"lull_pod":
			if GameState.item_count("lull_pod") <= 0:
				_deny("No Lull Pod.")
				return
			var target = _find_monster_in_range(10.5, Monster.S_TRAPPED)
			if target == null:
				_deny("Lull Pods only work on a snared, limping Brambletusk.")
				return
		_:
			return
	state = S_ITEM
	state_t = 0.0
	item_channel = channel
	item_duration = duration
	item_applied = false
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	charge_t = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	nearest_interactable = null


func _state_item(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 60.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 60.0 * delta)

	if not item_applied and Input.is_action_just_pressed("dodge"):
		if _try_dodge(_movement_dir()):
			return

	var frac := 0.62
	if item_channel == "sharpen":
		frac = 0.86
	elif item_channel == "place_trap" or item_channel == "lull_pod":
		frac = 0.55
	if not item_applied and state_t >= item_duration * frac:
		_apply_item_effect()
	if state_t >= item_duration:
		state = S_FREE
		state_t = 0.0
		item_channel = ""
		return
	_finalize_move(delta)


func _apply_item_effect() -> void:
	item_applied = true
	match item_channel:
		"heal":
			if GameState.remove_item("herb_poultice", 1):
				var item := GameData.get_item("herb_poultice")
				var amount := float(item.get("heal", 48))
				hp = minf(max_hp, hp + amount)
				GameState.player_hp = hp
				health_changed.emit(hp, max_hp)
				GameState.message.emit("Herb Poultice restores %d health." % int(amount), Color(0.55, 0.95, 0.66))
				_play_sound("res://assets/audio/parry.wav")
				item_used.emit("heal")
		"sharpen":
			if GameState.remove_item("whetstone", 1):
				GameState.restore_sharpness()
				GameState.message.emit("Weapon sharpened to %s." % String(GameState.sharpness_tier()["label"]), Color(0.65, 0.92, 0.9))
				_play_sound("res://assets/audio/heavy.wav")
				item_used.emit("sharpen")
		"place_trap":
			if GameState.remove_item("snare_trap", 1):
				var world := get_tree().get_first_node_in_group("world")
				if world != null:
					var trap = SnareTrapScript.new()
					trap.name = "SnareTrap"
					world.add_child(trap)
					var fwd := _facing_dir()
					trap.global_position = Vector3(global_position.x + fwd.x * 1.1, 0.05, global_position.z + fwd.z * 1.1)
				GameState.message.emit("Snare Trap placed. Lure the limping beast into it.", Color(0.95, 0.82, 0.48))
				item_used.emit("place_trap")
		"lull_pod":
			var target = _find_monster_in_range(10.5, Monster.S_TRAPPED)
			if target != null and GameState.item_count("lull_pod") > 0 and GameState.remove_item("lull_pod", 1):
				target.apply_lull_pod()
				item_used.emit("lull_pod")
			else:
				GameState.message.emit("No snared monster in range.", Color(0.95, 0.72, 0.45))


# ---------------------------------------------------------------- stagger

func _state_stagger(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	_regen_stamina(delta, 16.0)
	if state_t >= stagger_duration:
		state = S_FREE
		state_t = 0.0
		return
	_finalize_move(delta)


func take_damage(amount: float, source_pos: Vector3, knockback_force: float = 0.0, unblockable: bool = false, kind: String = "") -> bool:
	if state == S_DEAD:
		return false
	if state == S_MOUNT:
		# A hit knocks the rider off before the damage lands.
		_finish_mount(false)
	if is_tackle_guarding() and kind in ["charge", "dash", "heavy", "grapple", "aerial", "lunge", "slam"]:
		var mon = null
		var best := 12.0
		for m in get_tree().get_nodes_in_group("monsters"):
			if not is_instance_valid(m):
				continue
			var d: float = m.global_position.distance_to(global_position)
			if d < best:
				best = d
				mon = m
		_begin_struggle(mon, kind, amount, source_pos, knockback_force)
		return false
	if unblockable:
		_parry_window = 0.0
		GameState.message.emit("Unblockable! Dodge it.", Color(1.0, 0.32, 0.22))
	if _parry_window > 0.0:
		_parry_window = 0.0
		_counter_window_t = 0.45
		GameState.message.emit("Parry!", Color(1.0, 0.85, 0.35))
		_gain_style(10.0, "parry")
		_play_sound("res://assets/audio/parry.wav")
		parried.emit(global_position + Vector3(0, 1.2, 0))
		# Only the monster in front of the hunter loses posture to a parry.
		for m in get_tree().get_nodes_in_group("monsters"):
			if not is_instance_valid(m) or not m.has_method("apply_parry"):
				continue
			if global_position.distance_to(m.global_position) <= 14.0:
				m.apply_parry()
		if camera_rig != null:
			camera_rig.add_trauma(0.25)
		hitstop_t = maxf(hitstop_t, 0.1)
		return false
	if is_invulnerable():
		_counter_window_t = maxf(_counter_window_t, float(STYLE_DEFS[style_id]["counter_window"]))
		_gain_style(12.0 if style_id == "adept" else 4.0, "dodge")
		if style_id == "adept":
			GameState.message.emit("Adept evade! Counter window open.", Color(0.85, 0.95, 1.0))
		if camera_rig != null:
			camera_rig.add_trauma(0.12)
		return false
	var dmg := maxf(1.0, amount * (1.0 - GameState.damage_reduction()))
	hp = maxf(0.0, hp - dmg)
	GameState.player_hp = hp
	health_changed.emit(hp, max_hp)
	hurt.emit(global_position + Vector3(0, 1.0, 0), int(dmg))
	_play_sound("res://assets/audio/hit.wav")
	var dir := global_position - source_pos
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = -_facing_dir()
	dir = dir.normalized()
	knockback_velocity += dir * knockback_force * 1.15
	if camera_rig != null:
		camera_rig.add_trauma(0.6 + minf(0.4, knockback_force * 0.03))
	hitstop_t = maxf(hitstop_t, 0.09)
	if hp <= 0.0:
		_die()
		return true
	var armored := state == S_ATTACK and String(current_move.get("type", "")) == "dash"
	if armored:
		return true
	if state == S_VAULT:
		finish_vault_position()
	if state == S_CLIMB:
		climb_surface = null
	state = S_STAGGER
	state_t = 0.0
	stagger_duration = STAGGER_TIME
	item_channel = ""
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	charge_t = 0.0
	charged_ratio = 0.0
	nearest_interactable = null
	return true


func _die() -> void:
	if state == S_MOUNT:
		_finish_mount(false)
	state = S_DEAD
	state_t = 0.0
	_dead_time = 0.0
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	item_channel = ""
	climb_surface = null
	charge_t = 0.0
	nearest_interactable = null
	GameState.message.emit("You fell. The lodge healers carry you back to Brindlewatch.", Color(0.95, 0.45, 0.38))
	_play_sound("res://assets/audio/heavy.wav")
	player_died.emit()


func respawn() -> void:
	global_position = respawn_point
	rotation.y = 0.0
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	hp = max_hp
	stamina = MAX_STAMINA
	exhausted = false
	special_cd = 0.0
	reset_to_free()
	GameState.player_hp = hp
	health_changed.emit(hp, max_hp)
	GameState.message.emit("You recover at Brindlewatch.", Color(0.70, 0.90, 0.78))
	respawned.emit()


# ------------------------------------------------------------------ climb

func start_climb(surface) -> void:
	if not can_climb() or surface == null:
		return
	state = S_CLIMB
	state_t = 0.0
	climb_surface = surface
	climb_phase = 0.0
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	charge_t = 0.0
	rotation.y = float(surface.face_yaw)
	nearest_interactable = null


func _state_climb(_delta: float) -> void:
	if climb_surface == null or not is_instance_valid(climb_surface):
		state = S_FREE
		climb_surface = null
		return
	var surf = climb_surface
	var delta := get_physics_process_delta_time()
	var climb_in := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var target_x: float = surf.global_position.x
	var target_z: float = surf.global_position.z
	var k := clampf(delta * 10.0, 0.0, 1.0)
	global_position.x = lerpf(global_position.x, target_x, k)
	global_position.z = lerpf(global_position.z, target_z, k)

	if Input.is_action_just_pressed("dodge") or Input.is_action_just_pressed("interact"):
		state = S_FREE
		state_t = 0.0
		climb_surface = null
		return

	if absf(climb_in) > 0.05:
		climb_phase += climb_in * delta * 5.5
		global_position.y += climb_in * 2.35 * delta
		stamina = maxf(0.0, stamina - CLIMB_DRAIN * delta)
		stamina_regen_delay = 0.6
		if stamina <= 0.01:
			exhausted = true
			GameState.message.emit("Grip lost! Stamina is empty.", Color(0.95, 0.72, 0.45))
			state = S_FREE
			state_t = 0.0
			climb_surface = null
			return
		if global_position.y >= surf.top_point.y - 0.05:
			_mantle_from_climb(surf)
			return
		global_position.y = clampf(global_position.y, surf.global_position.y, surf.top_point.y + 0.2)


func _mantle_from_climb(surf) -> void:
	vault_from = global_position
	vault_to = surf.top_point
	vault_duration = 0.42
	vault_height = 0.28
	vault_visual_height_mult = 0.35
	state = S_VAULT
	state_t = 0.0
	climb_surface = null
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO


# ------------------------------------------------------------------ vault

func start_vault(vault) -> void:
	if not can_vault() or vault == null:
		return
	if not _spend_stamina(float(vault.stamina_cost)):
		return
	vault_from = global_position
	vault_to = vault.get_landing_for(global_position)
	vault_to.y = 0.2
	vault_duration = 0.58
	vault_height = float(vault.vault_height)
	vault_visual_height_mult = 1.0
	var dir: Vector3 = vault_to - vault_from
	dir.y = 0.0
	if dir.length() > 0.1:
		_face_dir(dir.normalized())
	state = S_VAULT
	state_t = 0.0
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	nearest_interactable = null


func _state_vault(_delta: float) -> void:
	var p := clampf(state_t / maxf(vault_duration, 0.05), 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, p)
	var pos := vault_from.lerp(vault_to, e)
	pos.y += sin(p * PI) * vault_height * vault_visual_height_mult
	global_position = pos
	if p >= 1.0:
		global_position = vault_to
		state = S_FREE
		state_t = 0.0
		vault_visual_height_mult = 1.0
		velocity = Vector3.ZERO
		return


func finish_vault_position() -> void:
	if state == S_VAULT:
		global_position = vault_to
		vault_visual_height_mult = 1.0


# ------------------------------------------------------------------ carve

func begin_carve(target) -> bool:
	if not can_carve() or target == null or not is_instance_valid(target):
		return false
	state = S_CARVE
	state_t = 0.0
	carve_target = target
	carve_applied = false
	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	current_move = {}
	current_move_id = ""
	combo_queued = ""
	var dir: Vector3 = target.global_position - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		_face_dir(dir.normalized())
	nearest_interactable = null
	return true


func _state_deathblow(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if deathblow_target == null or not is_instance_valid(deathblow_target):
		state = S_FREE
		deathblow_target = null
		return
	if not deathblow_applied and state_t >= 0.42:
		deathblow_applied = true
		if deathblow_target.has_method("take_deathblow"):
			deathblow_target.take_deathblow(self)
		_gain_style(24.0, "deathblow")
		_play_sound("res://assets/audio/slam.wav")
		if camera_rig != null:
			camera_rig.add_trauma(0.7)
		hitstop_t = maxf(hitstop_t, 0.16)
	if state_t >= DEATHBLOW_TIME:
		state = S_FREE
		state_t = 0.0
		deathblow_target = null
		return
	_finalize_move(delta)


func _state_carve(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if Input.is_action_just_pressed("dodge") and state_t < 0.5:
		state = S_FREE
		state_t = 0.0
		carve_target = null
		return
	if carve_target == null or not is_instance_valid(carve_target):
		state = S_FREE
		state_t = 0.0
		carve_target = null
		return
	if not carve_applied and state_t >= CARVE_TIME:
		carve_applied = true
		var mats: Array = carve_target.take_carve()
		for id in mats:
			GameState.add_item(String(id), 1)
		var names: Array[String] = []
		for id in mats:
			names.append(GameData.item_name(String(id)))
		if not names.is_empty():
			GameState.message.emit("Carved: " + ", ".join(names) + ".", Color(0.98, 0.84, 0.52))
		item_used.emit("carve")
	if state_t >= CARVE_TIME + 0.18:
		state = S_FREE
		state_t = 0.0
		carve_target = null
		return
	_finalize_move(delta)
