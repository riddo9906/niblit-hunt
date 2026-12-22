extends Node3D
class_name HunterCamera
## Third-person orbit camera: free mouse/right-stick look, shoulder offset,
## spring-arm collision, lock-on, and trauma-based shake.

const PITCH_MIN := -1.10
const PITCH_MAX := 0.78
const MOUSE_SENS := 0.0026
const STICK_SENS := 2.7

var player: Node3D
var yaw := 0.0
var pitch := -0.20
var trauma := 0.0
var _kick := 0.0
var input_enabled := true
var lock_target: Node3D = null
var first_person := false
var _fp_blend := 0.0

var _pitch_pivot: Node3D
var _arm: SpringArm3D
var _camera: Camera3D
var _time := 0.0
var _headless := false
var _lock_cycle_cd := 0.0
var _stick_cycle_latched := false
var _base_fov := 66.0
var _fov_x := 0.0


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_pitch_pivot = Node3D.new()
	_pitch_pivot.name = "PitchPivot"
	add_child(_pitch_pivot)

	_arm = SpringArm3D.new()
	_arm.name = "SpringArm"
	_arm.spring_length = 5.5
	_arm.margin = 0.25
	_arm.collision_mask = 1
	var sphere := SphereShape3D.new()
	sphere.radius = 0.28
	_arm.shape = sphere
	_arm.position = Vector3(0.55, 0.0, 0.0)
	_pitch_pivot.add_child(_arm)

	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 66.0
	_camera.near = 0.08
	_camera.far = 190.0
	_camera.current = true
	_arm.add_child(_camera)
	rotation.y = yaw
	_pitch_pivot.rotation.x = pitch


func setup(target: Node3D) -> void:
	player = target
	if _arm != null and player is CollisionObject3D:
		_arm.add_excluded_object(player.get_rid())
	global_position = player.global_position + Vector3(0, 1.55, 0)


func set_gameplay_input(enabled: bool) -> void:
	input_enabled = enabled
	if _headless:
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE)


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)
	_kick += amount * 0.14


func set_yaw(value: float) -> void:
	yaw = value


func set_pitch(value: float) -> void:
	pitch = clampf(value, PITCH_MIN, PITCH_MAX)


func set_first_person(enabled: bool) -> void:
	first_person = enabled


func is_first_person() -> bool:
	return _fp_blend > 0.35


func get_aim_forward() -> Vector3:
	if _camera != null:
		return -_camera.global_transform.basis.z
	return get_flat_forward()


func aim_probe(max_dist: float = 28.0) -> Dictionary:
	if _camera == null or not is_inside_tree():
		return {}
	var origin := _camera.global_position
	var dir := -_camera.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_dist, 2)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	if player is CollisionObject3D:
		q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	var col = hit.get("collider", null)
	if col == null or not col.is_in_group("monster_hit_zone"):
		return {}
	return {"monster": col.get_meta("monster", null), "part": String(col.get_meta("part", "body")), "pos": col.global_position, "collider": col}


func get_flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func get_flat_right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or _headless:
		return
	if event is InputEventMouseButton and event.pressed and lock_target != null and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		cycle_lock(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if lock_target != null:
			return
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, PITCH_MIN, PITCH_MAX)
	elif event is InputEventMouseButton and event.pressed and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _process(delta: float) -> void:
	if player == null:
		return
	global_position = player.global_position + Vector3(0.0, 1.55, 0.0)
	_time += delta

	if input_enabled:
		if Input.is_action_just_pressed("lock_on"):
			toggle_lock()
		var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(rx) < 0.18:
			rx = 0.0
		if absf(ry) < 0.18:
			ry = 0.0
		if lock_target == null or first_person:
			yaw -= rx * STICK_SENS * delta
			pitch = clampf(pitch - ry * STICK_SENS * 0.8 * delta, PITCH_MIN, PITCH_MAX)
		else:
			_lock_cycle_cd = maxf(0.0, _lock_cycle_cd - delta)
			if absf(rx) > 0.72 and not _stick_cycle_latched and _lock_cycle_cd <= 0.0:
				cycle_lock(1 if rx > 0.0 else -1)
				_lock_cycle_cd = 0.35
				_stick_cycle_latched = true
			elif absf(rx) < 0.25:
				_stick_cycle_latched = false

	if lock_target != null:
		if not is_instance_valid(lock_target) or not _lock_is_alive():
			lock_target = null
		elif not first_person:
			var to := lock_target.global_position + Vector3(0, 1.7, 0) - global_position
			var flat := Vector2(to.x, to.z).length()
			if flat > 46.0:
				lock_target = null
			else:
				var desired_yaw := atan2(-to.x, -to.z)
				yaw = lerp_angle(yaw, desired_yaw, clampf(delta * 11.0, 0.0, 1.0))
				var desired_pitch := clampf(atan2(to.y, maxf(flat, 1.0)) - 0.20, -0.55, 0.25)
				pitch = lerpf(pitch, desired_pitch, clampf(delta * 5.0, 0.0, 1.0))

	_fp_blend = move_toward(_fp_blend, 1.0 if first_person else 0.0, delta * 7.5)
	_arm.spring_length = lerpf(5.5, 0.10, _fp_blend)
	_arm.position = Vector3(lerpf(0.55, 0.0, _fp_blend), lerpf(0.0, 0.10, _fp_blend), 0.0)
	rotation.y = yaw
	_pitch_pivot.rotation.x = pitch

	trauma = maxf(0.0, trauma - delta * 1.0)
	_kick = move_toward(_kick, 0.0, 0.7 * delta)
	var shake := trauma * trauma
	_camera.h_offset = sin(_time * 49.0) * 0.42 * shake
	_camera.v_offset = sin(_time * 61.0 + 1.3) * 0.32 * shake
	_camera.rotation.z = sin(_time * 43.0 + 0.4) * 0.08 * shake
	_pitch_pivot.rotation.x = pitch + _kick
	# Fast movement and lock-on widen the view slightly so the target stays readable.
	var speed := 0.0
	if player.has_method("get_planar_speed"):
		speed = float(player.get_planar_speed())
	var target_fov := _base_fov + clampf((speed - 5.2) * 3.0, 0.0, 12.0) + (5.5 if lock_target != null else 0.0) + 9.0 * _fp_blend
	_fov_x = lerpf(_fov_x, target_fov, clampf(delta * 8.0, 0.0, 1.0))
	_camera.fov = _fov_x


func _lock_is_alive() -> bool:
	if lock_target.has_method("is_targetable"):
		return lock_target.is_targetable()
	return true


func toggle_lock() -> void:
	if lock_target != null:
		lock_target = null
		return
	if player == null:
		return
	var best: Node3D = null
	var best_d := 999.0
	for m in get_tree().get_nodes_in_group("monsters"):
		if not is_instance_valid(m) or not m is Node3D:
			continue
		if m.has_method("is_targetable") and not m.is_targetable():
			continue
		var d := player.global_position.distance_to(m.global_position)
		if d < 34.0 and d < best_d:
			best_d = d
			best = m
	lock_target = best
	if best == null:
		return


func set_lock_target(target: Node3D) -> void:
	lock_target = target


func cycle_lock(direction: int = 1) -> void:
	if player == null:
		return
	var candidates: Array = []
	for m in get_tree().get_nodes_in_group("monsters"):
		if not is_instance_valid(m) or not m is Node3D:
			continue
		if m.has_method("is_targetable") and not m.is_targetable():
			continue
		if player.global_position.distance_to(m.global_position) <= 46.0:
			candidates.append(m)
	if candidates.is_empty():
		lock_target = null
		return
	var idx := candidates.find(lock_target)
	if idx < 0:
		lock_target = candidates[0]
	else:
		idx = (idx + direction + candidates.size()) % candidates.size()
		lock_target = candidates[idx]
