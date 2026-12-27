extends Node3D
class_name HunterVisual
## Procedural hunter model and weapon poses. Built from Godot primitives with
## no external art. Reads the hunter controller's state and animates limbs,
## weapon pose, weapon trail, charge ring, and item glow.

var player  # HunterController (untyped to avoid class cycle)
var weapon_id := ""
var weapon_class := "greataxe"

var _body: Node3D
var _torso: Node3D
var _head: Node3D
var _scarf_tail: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _mount_l: Node3D
var _mount_r: Node3D
var _blob: MeshInstance3D

var _trail: MeshInstance3D
var _trail_mat: StandardMaterial3D
var _trail_mesh: ImmediateMesh
var _thrown_root: Node3D
var _charge_ring: MeshInstance3D
var _charge_mat: StandardMaterial3D
var _orb: MeshInstance3D
var _orb_mat: StandardMaterial3D

var _mats: Dictionary = {}
var _time := 0.0
var _walk_phase := 0.0
var _last_trail_key := ""
var _fp_hidden := false
var _hand_l: Node3D
var _hand_r: Node3D
var _fingers_l: Array = []
var _fingers_r: Array = []
var _thumb_l: Node3D
var _thumb_r: Node3D
var _eyelid_l: MeshInstance3D
var _eyelid_r: MeshInstance3D
var _jaw: Node3D
var _cape_chain: Array = []
var _cape_angles: Array = []
var _cape_vel: Array = []
var _glb_cape: Node3D
var _fur_root: Node3D
var _blink_timer := 2.0
var _blink := 0.0


func _ready() -> void:
	_build_body()
	_build_fx()
	_thrown_root = Node3D.new()
	_thrown_root.name = "ThrownWeapon"
	_thrown_root.top_level = true
	_thrown_root.visible = false
	add_child(_thrown_root)
	refresh_weapon(true)


func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.85, emission: Color = Color(0, 0, 0), energy: float = 0.0, unshaded: bool = false, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%.2f|%s|%.2f" % [color.to_html(true), metallic, roughness, emission.to_html(true), energy, str(unshaded), alpha]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.metallic = metallic
	m.roughness = roughness
	if emission != Color(0, 0, 0) or energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m


func _part(parent: Node, mesh: Mesh, color: Color, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE, metallic: float = 0.0, roughness: float = 0.85, emission: Color = Color(0, 0, 0), energy: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scale
	mi.material_override = _mat(color, metallic, roughness, emission, energy)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 10
	m.rings = 4
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	return m


func _cyl(radius: float, height: float, top_radius: float = -1.0, segments: int = 10) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_radius < 0.0 else top_radius
	m.height = height
	m.radial_segments = segments
	m.rings = 1
	return m


func _build_body() -> void:
	# Soft blob shadow on the ground so the hunter reads without sun shadows.
	_blob = MeshInstance3D.new()
	var blob_mesh := _cyl(0.62, 0.02, 0.62, 20)
	_blob.mesh = blob_mesh
	_blob.position = Vector3(0, 0.045, 0)
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob_mat.albedo_color = Color(0.01, 0.015, 0.012, 0.42)
	_blob.material_override = blob_mat
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blob)

	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	# Pivots used by animation.
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0, 1.18, 0)
	_body.add_child(_torso)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0, 1.88, 0)
	_body.add_child(_head)
	_scarf_tail = Node3D.new()
	_scarf_tail.position = Vector3(0.22, 1.63, 0.28)
	_body.add_child(_scarf_tail)

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LegL" if side < 0.0 else "LegR"
		leg.position = Vector3(0.19 * side, 0.94, 0.0)
		_body.add_child(leg)
		if side < 0.0:
			_leg_l = leg
		else:
			_leg_r = leg

	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.name = "ArmL" if side < 0.0 else "ArmR"
		arm.position = Vector3(0.47 * side, 1.47, 0.0)
		_body.add_child(arm)
		var mount := Node3D.new()
		mount.name = "MountL" if side < 0.0 else "MountR"
		mount.position = Vector3(0, -0.73, -0.03)
		arm.add_child(mount)
		if side < 0.0:
			_arm_l = arm
			_mount_l = mount
		else:
			_arm_r = arm
			_mount_r = mount

	if not _build_body_from_glb():
		_build_body_procedural()
	_build_detail_rig()


func _attach_glb_part(src: Node3D, target: Node3D, offset: Vector3) -> Node3D:
	var clone: Node3D = src.duplicate()
	clone.position = offset
	clone.rotation = Vector3.ZERO
	clone.scale = Vector3.ONE
	target.add_child(clone)
	_tune_glb_part_materials(clone)
	return clone


func _tune_glb_part_materials(root: Node) -> void:
	CharacterMaterials.upgrade_root(root)


func _build_body_from_glb() -> bool:
	var res = load("res://assets/characters/hunter.glb")
	if res == null:
		return false
	var inst = res.instantiate()
	var map := {
		"Torso": [_torso, Vector3(0, 0.07, 0)],
		"Belt": [_torso, Vector3(0, -0.23, 0)],
		"ShoulderL": [_torso, Vector3(-0.35, 0.32, 0)],
		"ShoulderR": [_torso, Vector3(0.35, 0.32, 0)],
		"Cape": [_torso, Vector3(0.0, -0.13, -0.18)],
		"Head": [_head, Vector3(0, -0.13, 0)],
		"ArmL": [_arm_l, Vector3(0.05, -0.32, 0)],
		"ArmR": [_arm_r, Vector3(-0.05, -0.32, 0)],
		"LegL": [_leg_l, Vector3(0.05, -0.39, 0)],
		"LegR": [_leg_r, Vector3(-0.05, -0.39, 0)],
		"BootL": [_leg_l, Vector3(0.05, -0.82, 0.03)],
		"BootR": [_leg_r, Vector3(-0.05, -0.82, 0.03)],
	}
	var attached := 0
	for child in inst.get_children():
		if not (child is Node3D):
			continue
		var n := String(child.name)
		if map.has(n):
			var entry: Array = map[n]
			var cloned := _attach_glb_part(child, entry[0], entry[1])
			if n == "Cape":
				_glb_cape = cloned
				cloned.visible = false
			attached += 1
	inst.queue_free()
	return attached > 0


func _build_body_procedural() -> void:
	var teal := Color(0.11, 0.39, 0.38)
	var teal_dark := Color(0.07, 0.24, 0.25)
	var leather := Color(0.27, 0.18, 0.12)
	var leather_light := Color(0.43, 0.30, 0.18)
	var brass := Color(0.80, 0.58, 0.24)
	var skin := Color(0.78, 0.58, 0.43)
	var cloth_dark := Color(0.17, 0.20, 0.20)
	var orange := Color(0.86, 0.42, 0.16)

	for side in [-1.0, 1.0]:
		var leg: Node3D = _leg_l if side < 0.0 else _leg_r
		_part(leg, _capsule(0.135, 0.86), cloth_dark, Vector3(0, -0.42, 0))
		_part(leg, _box(Vector3(0.25, 0.20, 0.42)), leather, Vector3(0, -0.84, -0.06))
		_part(leg, _box(Vector3(0.27, 0.12, 0.16)), leather_light, Vector3(0, -0.72, -0.18))
		_part(leg, _sphere(0.11), brass, Vector3(0, -0.49, -0.13), Vector3.ZERO, Vector3(1.0, 1.1, 0.6), 0.4, 0.4)

	_part(_torso, _capsule(0.33, 0.92), teal, Vector3(0, 0.06, 0), Vector3.ZERO, Vector3(1.0, 1.0, 0.72))
	_part(_torso, _box(Vector3(0.66, 0.13, 0.44)), leather, Vector3(0, -0.36, 0))
	_part(_torso, _box(Vector3(0.16, 0.16, 0.11)), brass, Vector3(0, -0.36, -0.25), Vector3.ZERO, Vector3.ONE, 0.5, 0.35)
	_part(_torso, _box(Vector3(0.46, 0.34, 0.15)), leather_light, Vector3(0, 0.16, -0.25))
	_part(_torso, _box(Vector3(0.36, 0.06, 0.06)), brass, Vector3(0, 0.31, -0.33), Vector3.ZERO, Vector3.ONE, 0.5, 0.35)
	for side in [-1.0, 1.0]:
		_part(_torso, _sphere(0.2), brass, Vector3(0.42 * side, 0.33, 0.0), Vector3(0, 0, 18.0 * side), Vector3(1.25, 0.72, 1.1), 0.45, 0.45)
	_part(_torso, _box(Vector3(0.56, 0.32, 0.40)), teal_dark, Vector3(0, -0.52, 0.02), Vector3.ZERO, Vector3.ONE)

	_part(_head, _sphere(0.235), skin, Vector3(0, 0.02, -0.03))
	_part(_head, _sphere(0.265), teal_dark, Vector3(0, 0.07, 0.06), Vector3.ZERO, Vector3(1.0, 1.0, 0.95))
	_part(_head, _box(Vector3(0.17, 0.10, 0.12)), teal, Vector3(0, 0.20, -0.17), Vector3(-16, 0, 0))
	_part(_head, _box(Vector3(0.36, 0.075, 0.08)), cloth_dark, Vector3(0, 0.05, -0.215))
	_part(_head, _sphere(0.028), Color(1.0, 0.85, 0.55), Vector3(-0.085, 0.05, -0.255), Vector3.ZERO, Vector3.ONE, 0.0, 0.3, Color(1.0, 0.8, 0.45), 1.2)
	_part(_head, _sphere(0.028), Color(1.0, 0.85, 0.55), Vector3(0.085, 0.05, -0.255), Vector3.ZERO, Vector3.ONE, 0.0, 0.3, Color(1.0, 0.8, 0.45), 1.2)
	_part(_head, _box(Vector3(0.56, 0.17, 0.50)), orange, Vector3(0, -0.25, 0.03))
	_part(_scarf_tail, _box(Vector3(0.18, 0.08, 0.72)), orange, Vector3(0, 0, 0.34), Vector3(-14, 0, 0))
	_part(_scarf_tail, _box(Vector3(0.12, 0.06, 0.3)), orange.darkened(0.12), Vector3(0, -0.04, 0.82), Vector3(-22, 0, 0))

	for side in [-1.0, 1.0]:
		var arm: Node3D = _arm_l if side < 0.0 else _arm_r
		_part(arm, _capsule(0.105, 0.72), teal, Vector3(0, -0.33, 0))
		_part(arm, _sphere(0.135), leather, Vector3(0, -0.70, -0.02), Vector3.ZERO, Vector3(1.0, 1.05, 1.05))
		_part(arm, _box(Vector3(0.20, 0.26, 0.22)), leather_light, Vector3(0, -0.47, 0))

func _build_detail_rig() -> void:
	_build_hands()
	_build_face_rig()
	_build_cape()
	_build_fur()


func _build_hands() -> void:
	var dark := Color(0.20, 0.15, 0.11)
	var leather := Color(0.30, 0.22, 0.16)
	var brass := Color(0.55, 0.40, 0.18)
	for side in [-1.0, 1.0]:
		var arm: Node3D = _arm_l if side < 0.0 else _arm_r
		var hand := Node3D.new()
		hand.name = "HandL" if side < 0.0 else "HandR"
		hand.position = Vector3(0.05 if side < 0.0 else -0.05, -0.64, -0.01)
		arm.add_child(hand)
		_part(hand, _box(Vector3(0.075, 0.028, 0.05)), brass, Vector3(0, 0.0, -0.055), Vector3.ZERO, Vector3.ONE, 0.6, 0.4)
		var roots: Array = []
		for fi in 4:
			var f := Node3D.new()
			f.name = "Finger%d" % (fi + 1)
			var x := -0.039 + float(fi) * 0.026
			f.position = Vector3(x, -0.035, -0.04 + absf(float(fi) - 1.5) * 0.006)
			hand.add_child(f)
			_part(f, _capsule(0.015, 0.092), dark if fi % 2 == 0 else leather, Vector3(0, -0.045, 0), Vector3.ZERO, Vector3.ONE)
			_part(f, _box(Vector3(0.022, 0.018, 0.024)), brass, Vector3(0, -0.008, 0), Vector3.ZERO, Vector3.ONE, 0.6, 0.45)
			roots.append(f)
		var thumb := Node3D.new()
		thumb.name = "Thumb"
		thumb.position = Vector3(-side * 0.048, -0.025, -0.015)
		hand.add_child(thumb)
		_part(thumb, _capsule(0.017, 0.075), leather, Vector3(-side * 0.012, -0.035, -0.012), Vector3(0, 0, side * 22.0), Vector3.ONE)
		if side < 0.0:
			_hand_l = hand
			_fingers_l = roots
			_thumb_l = thumb
		else:
			_hand_r = hand
			_fingers_r = roots
			_thumb_r = thumb


func _build_face_rig() -> void:
	var hood := Color(0.15, 0.17, 0.16)
	var dark := Color(0.12, 0.09, 0.07)
	var brass := Color(0.55, 0.40, 0.18)
	_eyelid_l = _part(_head, _sphere(1.0), hood, Vector3(-0.063, -0.095, -0.205), Vector3.ZERO, Vector3(0.031, 0.004, 0.018))
	_eyelid_r = _part(_head, _sphere(1.0), hood, Vector3(0.063, -0.095, -0.205), Vector3.ZERO, Vector3(0.031, 0.004, 0.018))
	_eyelid_l.name = "EyelidL"
	_eyelid_r.name = "EyelidR"
	_jaw = Node3D.new()
	_jaw.name = "Jaw"
	_jaw.position = Vector3(0, -0.19, -0.135)
	_head.add_child(_jaw)
	_part(_jaw, _box(Vector3(0.12, 0.045, 0.055)), dark, Vector3(0, -0.015, -0.045), Vector3(-8.0, 0.0, 0.0))
	_part(_jaw, _box(Vector3(0.10, 0.022, 0.02)), brass, Vector3(0, 0.0, -0.075))
	for sx in [-1.0, 1.0]:
		_part(_jaw, _box(Vector3(0.022, 0.05, 0.03)), brass, Vector3(sx * 0.055, 0.0, -0.06))


func _textured_cloth_mat(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	var alb_path := "res://assets/characters/textures/cloth_albedo.png"
	if ResourceLoader.exists(alb_path):
		m.albedo_texture = load(alb_path)
		m.uv1_scale = Vector3(2.0, 2.0, 1.0)
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var nrm_path := "res://assets/characters/textures/cloth_normal.png"
	if ResourceLoader.exists(nrm_path):
		m.normal_enabled = true
		m.normal_texture = load(nrm_path)
		m.normal_scale = 0.6
	return m


func _build_cape() -> void:
	var cloth_mat := _textured_cloth_mat(Color(0.22, 0.27, 0.26))
	var orange_mat := _textured_cloth_mat(Color(0.56, 0.30, 0.12))
	var root := Node3D.new()
	root.name = "CapeRoot"
	root.position = Vector3(0, 0.24, 0.16)
	_torso.add_child(root)
	var widths := [0.46, 0.50, 0.52, 0.50, 0.44]
	var seg_h := 0.16
	var parent: Node3D = root
	for i in 5:
		var seg := Node3D.new()
		seg.name = "CapeSeg%d" % (i + 1)
		seg.position = Vector3.ZERO if i == 0 else Vector3(0, -seg_h, 0)
		parent.add_child(seg)
		var mi := MeshInstance3D.new()
		mi.name = "CapeCloth"
		var bm := BoxMesh.new()
		bm.size = Vector3(widths[i], seg_h + 0.015, 0.018)
		mi.mesh = bm
		mi.position = Vector3(0, -seg_h * 0.5, 0)
		mi.material_override = cloth_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		seg.add_child(mi)
		if i == 4:
			var trim := MeshInstance3D.new()
			trim.mesh = _box(Vector3(widths[i] + 0.005, 0.035, 0.022))
			trim.position = Vector3(0, -seg_h + 0.018, 0)
			trim.material_override = orange_mat
			seg.add_child(trim)
		if i == 0:
			for sx in [-1.0, 1.0]:
				var clasp := MeshInstance3D.new()
				clasp.mesh = _sphere(0.035)
				clasp.position = Vector3(sx * 0.18, -0.01, 0.015)
				clasp.material_override = _mat(Color(0.55, 0.40, 0.18), 0.6, 0.45)
				clasp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				seg.add_child(clasp)
		_cape_chain.append(seg)
		_cape_angles.append(-0.08 - float(i) * 0.03)
		_cape_vel.append(0.0)
		parent = seg


func _build_fur() -> void:
	var root := Node3D.new()
	root.name = "FurCollar"
	root.position = Vector3(0, 0.0, 0.0)
	_torso.add_child(root)
	_fur_root = root
	var mats := [Color(0.24, 0.19, 0.14), Color(0.18, 0.14, 0.11), Color(0.30, 0.24, 0.17)]
	for ring in 2:
		var count := 16 if ring == 0 else 12
		for i in count:
			var a := TAU * float(i) / float(count)
			var rx := 0.30 if ring == 0 else 0.25
			var rz := 0.22 if ring == 0 else 0.18
			var px := cos(a) * rx
			var pz := sin(a) * rz - 0.01
			var py := 0.30 - float(ring) * 0.05 + sin(a) * 0.02
			var tilt_x := rad_to_deg(-sin(a) * 35.0 - 10.0)
			var tilt_z := rad_to_deg(cos(a) * 35.0)
			var tuft := _part(root, _cyl(0.023 if ring == 0 else 0.019, 0.11 if ring == 0 else 0.09, 0.0, 6), mats[(i + ring) % mats.size()], Vector3(px, py, pz), Vector3(tilt_x, 0.0, tilt_z))
			tuft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _apply_hunter_details(delta: float, state: int) -> void:
	if _hand_l == null or _hand_r == null:
		return
	var curl_r := 0.35
	var curl_l := 0.30
	var wrist_r := 0.0
	var wrist_l := 0.0
	var open := 0.02 + sin(_time * 1.6) * 0.008
	var squint := 0.0
	match state:
		player.S_FREE:
			if weapon_class == "greataxe":
				curl_r = 1.0
				curl_l = 0.35 + sin(_time * 1.5) * 0.03
			else:
				curl_r = 0.95
				curl_l = 0.95
		player.S_ATTACK:
			curl_r = 1.12 + sin(_time * 26.0) * 0.04
			curl_l = 0.22 if weapon_class == "greataxe" else 1.10
			wrist_r = -0.22
			wrist_l = 0.18 if weapon_class == "greataxe" else -0.18
			open = 0.15
			squint = 0.20
		player.S_SPECIAL_CHARGE:
			curl_r = 1.22
			curl_l = 0.85
			wrist_r = -0.25
			open = 0.10
			squint = 0.15
		player.S_DODGE:
			curl_r = 1.30
			curl_l = 1.30
			squint = 0.30
		player.S_ITEM:
			curl_r = 0.35
			curl_l = 0.55
			wrist_l = -0.15
		player.S_STAGGER:
			curl_r = 0.10
			curl_l = 0.10
			wrist_r = 0.25
			wrist_l = -0.20
			open = 0.24
			squint = 0.60
		player.S_CLIMB:
			curl_r = 0.86
			curl_l = 0.86
		player.S_VAULT:
			curl_r = 0.85
			curl_l = 0.85
		player.S_CARVE:
			curl_r = 1.04
			curl_l = 0.44
			wrist_r = -0.20
			squint = 0.20
		player.S_DEATHBLOW:
			curl_r = 1.35
			curl_l = 1.35
			open = 0.12
			squint = 0.35
		player.S_DEAD:
			curl_r = 0.04
			curl_l = 0.04
			wrist_r = 0.30
			wrist_l = 0.30
			open = 0.16
			squint = 0.85
		player.S_TACKLE:
			curl_r = 1.34
			curl_l = 1.34
			open = 0.12
			squint = 0.40
		player.S_STRUGGLE:
			curl_r = 0.78 + sin(_time * 18.0) * 0.08
			curl_l = 0.78 - sin(_time * 18.0) * 0.08
			open = 0.22
			squint = 0.55
	for i in _fingers_r.size():
		var fr: Node3D = _fingers_r[i]
		fr.rotation.x = curl_r + float(i) * 0.03
		fr.rotation.z = 0.0
	for i in _fingers_l.size():
		var fl: Node3D = _fingers_l[i]
		fl.rotation.x = curl_l + float(i) * 0.03
		fl.rotation.z = 0.0
	_hand_r.rotation = Vector3(wrist_r, 0.0, 0.0)
	_hand_l.rotation = Vector3(wrist_l, 0.0, 0.0)
	if _thumb_r != null:
		_thumb_r.rotation = Vector3(curl_r * 0.38, 0.0, -0.40)
	if _thumb_l != null:
		_thumb_l.rotation = Vector3(curl_l * 0.38, 0.0, 0.40)
	if _jaw != null:
		_jaw.rotation.x = -open
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink = 1.0
		_blink_timer = randf_range(2.4, 5.2)
	_blink = maxf(0.0, _blink - delta * 9.0)
	var close := clampf(maxf(_blink, squint), 0.0, 1.0)
	if _eyelid_l != null:
		_eyelid_l.visible = close > 0.02
		_eyelid_l.scale = Vector3(0.031, 0.004 + 0.030 * close, 0.018)
	if _eyelid_r != null:
		_eyelid_r.visible = close > 0.02
		_eyelid_r.scale = Vector3(0.031, 0.004 + 0.030 * close, 0.018)
	var speed: float = player.get_planar_speed()
	var sn := clampf(speed / 8.0, 0.0, 1.5)
	var base := -0.08 - sn * 0.62 - (0.0 if player.is_on_floor() else 0.18)
	for i in _cape_chain.size():
		var flutter := sin(_time * (3.0 + float(i) * 0.4) + float(i) * 0.8) * (0.035 + sn * 0.05)
		var target := base - (sn * 0.10 + 0.04) * float(i) + flutter * (0.6 + float(i) * 0.25)
		var stiff := 30.0 - float(i) * 3.0
		_cape_vel[i] = (float(_cape_vel[i]) + (target - float(_cape_angles[i])) * stiff * delta) * exp(-6.5 * delta)
		_cape_angles[i] = clampf(float(_cape_angles[i]) + float(_cape_vel[i]) * delta, -1.35, 0.35)
		var parent_a := 0.0 if i == 0 else float(_cape_angles[i - 1])
		var seg_node: Node3D = _cape_chain[i]
		seg_node.rotation.x = float(_cape_angles[i]) - parent_a
		seg_node.rotation.z = sin(_time * 2.1 + float(i) * 0.6) * 0.06 * (0.35 + sn) * (0.5 + float(i) * 0.2)
	if _fur_root != null:
		_fur_root.rotation.x = sin(_time * 1.9) * 0.012 + sn * 0.02


func _build_fx() -> void:
	# Weapon trail: a flat arc ribbon in front of the hunter.
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.name = "WeaponTrail"
	_trail.mesh = _trail_mesh
	_trail.position = Vector3(0, 1.15, 0)
	_trail_mat = StandardMaterial3D.new()
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_mat.albedo_color = Color(0.55, 0.95, 0.8, 0.5)
	_trail.material_override = _trail_mat
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.visible = false
	add_child(_trail)

	# Charge ring at the feet for the charge-and-dash finisher.
	_charge_ring = MeshInstance3D.new()
	_charge_ring.name = "ChargeRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.06
	torus.rings = 32
	torus.ring_segments = 6
	_charge_ring.mesh = torus
	_charge_ring.position = Vector3(0, 0.07, 0)
	_charge_mat = StandardMaterial3D.new()
	_charge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_mat.albedo_color = Color(1.0, 0.74, 0.32, 0.75)
	_charge_ring.material_override = _charge_mat
	_charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_ring.visible = false
	add_child(_charge_ring)

	# Item/channel glow orb near the left hand.
	_orb = MeshInstance3D.new()
	_orb.name = "ItemGlow"
	_orb.mesh = _sphere(0.15)
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_orb_mat.albedo_color = Color(0.5, 1.0, 0.65, 0.85)
	_orb.material_override = _orb_mat
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.visible = false
	_body.add_child(_orb)


func refresh_weapon(force: bool = false) -> void:
	var new_id := GameState.equipped_weapon
	if not force and new_id == weapon_id:
		return
	weapon_id = new_id
	var def := GameData.get_weapon(weapon_id)
	weapon_class = String(def.get("class", "greataxe"))
	for child in _mount_r.get_children():
		child.queue_free()
	for child in _mount_l.get_children():
		child.queue_free()
	if _thrown_root != null:
		for child in _thrown_root.get_children():
			child.queue_free()
	if weapon_class == "greataxe":
		_build_greataxe(_mount_r, weapon_id == "mirecleaver_plus")
		_mount_l.visible = false
		_build_greataxe(_thrown_root, weapon_id == "mirecleaver_plus")
	else:
		_mount_l.visible = true
		_build_short_blade(_mount_r, false)
		_build_short_blade(_mount_l, true)
		_build_short_blade(_thrown_root, false)


func _build_greataxe(mount: Node3D, tempered: bool) -> void:
	var wood := Color(0.25, 0.17, 0.11)
	var metal := Color(0.62, 0.68, 0.70) if not tempered else Color(0.90, 0.68, 0.34)
	var edge := Color(0.45, 0.9, 0.82) if not tempered else Color(1.0, 0.72, 0.28)
	_part(mount, _cyl(0.048, 2.85, 0.055, 8), wood, Vector3(0, 0.65, 0))
	_part(mount, _cyl(0.075, 0.18, 0.075, 8), Color(0.72, 0.55, 0.28), Vector3(0, -0.72, 0), Vector3.ZERO, Vector3.ONE, 0.5, 0.4)
	_part(mount, _cyl(0.075, 0.18, 0.075, 8), Color(0.72, 0.55, 0.28), Vector3(0, 0.0, 0), Vector3.ZERO, Vector3.ONE, 0.5, 0.4)
	_part(mount, _cyl(0.065, 0.20, 0.065, 8), Color(0.72, 0.55, 0.28), Vector3(0, 1.55, 0), Vector3.ZERO, Vector3.ONE, 0.5, 0.4)
	# Heavy crescent head, edge forward (-Z).
	_part(mount, _box(Vector3(0.12, 0.86, 0.62)), metal, Vector3(0, 1.92, -0.26), Vector3(-8, 0, 0), Vector3.ONE, 0.55, 0.38)
	_part(mount, _box(Vector3(0.075, 0.98, 0.20)), edge, Vector3(0, 1.92, -0.60), Vector3(-8, 0, 0), Vector3.ONE, 0.3, 0.3, edge, 1.35 if tempered else 0.55)
	_part(mount, _box(Vector3(0.10, 0.30, 0.34)), metal, Vector3(0, 1.94, 0.24), Vector3(0, 0, 0), Vector3.ONE, 0.55, 0.38)
	_part(mount, _box(Vector3(0.14, 0.26, 0.24)), metal, Vector3(0, 2.38, -0.06), Vector3(0, 0, 0), Vector3.ONE, 0.5, 0.4)
	_part(mount, _box(Vector3(0.16, 0.22, 0.18)), wood, Vector3(0, 2.20, 0.10), Vector3(0, 0, 0))


func _build_short_blade(mount: Node3D, left: bool) -> void:
	var wood := Color(0.24, 0.17, 0.12)
	var metal := Color(0.72, 0.76, 0.76)
	var edge := Color(1.0, 0.62, 0.36)
	_part(mount, _cyl(0.036, 0.30, 0.04, 8), wood, Vector3(0, -0.02, 0))
	_part(mount, _box(Vector3(0.24, 0.07, 0.12)), Color(0.78, 0.58, 0.25), Vector3(0, 0.14, 0), Vector3.ZERO, Vector3.ONE, 0.5, 0.4)
	_part(mount, _box(Vector3(0.065, 0.66, 0.16)), metal, Vector3(0, 0.47, -0.02), Vector3(0, 0, 0), Vector3.ONE, 0.55, 0.35)
	_part(mount, _box(Vector3(0.045, 0.60, 0.055)), edge, Vector3(0, 0.47, -0.11), Vector3.ZERO, Vector3.ONE, 0.3, 0.3, edge, 0.9)
	# Hook at the tip.
	_part(mount, _box(Vector3(0.06, 0.22, 0.16)), metal, Vector3(0, 0.80, -0.16), Vector3(-34, 0, 0), Vector3.ONE, 0.55, 0.35)
	_part(mount, _box(Vector3(0.05, 0.20, 0.08)), edge, Vector3(0, 0.88, -0.27), Vector3(-12, 0, 0), Vector3.ONE, 0.3, 0.3, edge, 0.6)
	if left:
		_part(mount, _sphere(0.05), edge, Vector3(0, 0.0, 0), Vector3.ZERO, Vector3.ONE, 0.3, 0.3, edge, 0.7)


func _phase3(w: float, h: float, r: float, wind: Vector3, strike: Vector3, rest: Vector3) -> Vector3:
	if r > 0.0:
		return strike.lerp(rest, smoothstep(0.0, 1.0, r))
	if h > 0.0:
		return wind.lerp(strike, smoothstep(0.0, 1.0, h))
	return rest.lerp(wind, smoothstep(0.0, 1.0, w))


func _trail_key(arc: float, radius: float, color: Color) -> String:
	return "%d|%.2f|%s" % [int(arc), radius, color.to_html()]


func _update_trail(arc_deg: float, radius: float, color: Color, alpha: float) -> void:
	# Peak opacity capped at 0.40 to keep combat readable; ribbon hugs cutting edge (0.68 -> 0.96 of radius)
	var col := Color(color.r, color.g, color.b, clampf(alpha, 0.0, 0.40) * color.a)
	var key := _trail_key(arc_deg, radius, col)
	if key != _last_trail_key:
		_last_trail_key = key
		_trail_mesh.clear_surfaces()
		_trail_mat.albedo_color = col
		_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _trail_mat)
		var segments := 26 if arc_deg < 350.0 else 40
		var half := deg_to_rad(arc_deg) * 0.5
		for i in segments + 1:
			var a := lerpf(-half, half, float(i) / float(segments))
			var dir := Vector3(sin(a), 0.0, -cos(a))
			_trail_mesh.surface_add_vertex(dir * radius * 0.68 + Vector3(0, sin(a) * 0.06, 0))
			_trail_mesh.surface_add_vertex(dir * radius * 0.96 + Vector3(0, sin(a) * 0.14, 0))
		_trail_mesh.surface_end()
	_trail_mat.albedo_color = col
	_trail.visible = true


func _process(delta: float) -> void:
	if player == null:
		return
	_time += delta
	refresh_weapon(false)
	_reset_pose()
	var throw_t := float(player.get("throw_t"))
	var throwing := throw_t > 0.0
	_mount_r.visible = not throwing
	if weapon_class != "greataxe":
		_mount_l.visible = not throwing
	_update_thrown_weapon(throwing, throw_t)
	if player != null and player.get("jump_slam_t") != null and float(player.jump_slam_t) > 0.0:
		_pose_slam(float(player.jump_slam_t))
		_scarf_tail.rotation.x = sin(_time * 2.3) * 0.08
		_scarf_tail.rotation.y = sin(_time * 1.7 + 0.5) * 0.12
		_apply_hunter_details(delta, player.S_SPECIAL_CHARGE)
		return
	var state: int = player.state
	var state_t: float = player.state_t

	match state:
		player.S_FREE:
			_pose_free(delta)
		player.S_ATTACK:
			_pose_attack(state_t)
		player.S_SPECIAL_CHARGE:
			_pose_charge(state_t)
		player.S_DODGE:
			_pose_dodge(state_t)
		player.S_ITEM:
			_pose_item(state_t)
		player.S_STAGGER:
			_pose_stagger(state_t)
		player.S_CLIMB:
			_pose_climb(state_t)
		player.S_VAULT:
			_pose_vault(state_t)
		player.S_CARVE:
			_pose_carve(state_t)
		player.S_DEATHBLOW:
			_pose_deathblow(state_t)
		player.S_DEAD:
			_pose_dead(state_t)
		player.S_TACKLE:
			_pose_tackle(state_t)
		player.S_STRUGGLE:
			_pose_struggle(state_t)
		_:
			_pose_free(delta)
	_scarf_tail.rotation.x = sin(_time * 2.3) * 0.08 - clampf(player.get_planar_speed() / 8.0, 0.0, 1.0) * 0.45
	_scarf_tail.rotation.y = sin(_time * 1.7 + 0.5) * 0.12
	_apply_hunter_details(delta, state)
	var fp_hide := false
	if player.camera_rig != null:
		fp_hide = player.camera_rig._fp_blend > 0.55
	_apply_fp_visibility(fp_hide)
	if fp_hide:
		_blob.visible = false


func _update_thrown_weapon(throwing: bool, throw_t: float) -> void:
	if _thrown_root == null:
		return
	_thrown_root.visible = throwing
	if not throwing:
		return
	var duration := 0.6
	var elapsed := clampf(duration - throw_t, 0.0, duration)
	var out_time := 0.28
	var origin: Vector3 = player.get("throw_origin")
	if origin == Vector3.ZERO:
		origin = global_position + Vector3(0, 1.45, 0)
	var target: Vector3 = player.get("throw_target_pos")
	if target == Vector3.ZERO:
		target = origin - global_transform.basis.z * 8.0
	var hand_now := global_position + Vector3(0, 1.45, 0) - global_transform.basis.z * 0.45
	var pos: Vector3
	var spin: float
	if elapsed < out_time:
		var p := clampf(elapsed / out_time, 0.0, 1.0)
		pos = origin.lerp(target, smoothstep(0.0, 1.0, p))
		pos.y += sin(p * PI) * 0.75
		spin = p * 9.0
	else:
		var p := clampf((elapsed - out_time) / maxf(duration - out_time, 0.01), 0.0, 1.0)
		pos = target.lerp(hand_now, smoothstep(0.0, 1.0, p))
		pos.y += sin(p * PI) * 0.55
		spin = 9.0 + p * 10.0
	_thrown_root.global_position = pos
	_thrown_root.rotation = Vector3(spin * 2.0, spin * 0.8, spin)
	_thrown_root.scale = Vector3.ONE


func _reset_pose() -> void:
	_body.position = Vector3.ZERO
	_body.rotation = Vector3.ZERO
	_body.scale = Vector3.ONE
	_torso.position = Vector3(0, 1.18, 0)
	_torso.rotation = Vector3.ZERO
	_torso.scale = Vector3.ONE
	_head.scale = Vector3.ONE
	_arm_l.scale = Vector3.ONE
	_arm_r.scale = Vector3.ONE
	_leg_l.scale = Vector3.ONE
	_leg_r.scale = Vector3.ONE
	_head.rotation = Vector3.ZERO
	_leg_l.rotation = Vector3.ZERO
	_leg_r.rotation = Vector3.ZERO
	_arm_l.rotation = Vector3.ZERO
	_arm_r.rotation = Vector3.ZERO
	_mount_l.rotation_degrees = Vector3.ZERO
	_mount_r.rotation_degrees = Vector3.ZERO
	if _hand_l != null:
		_hand_l.rotation = Vector3.ZERO
		_hand_r.rotation = Vector3.ZERO
		for f in _fingers_l:
			f.rotation = Vector3.ZERO
		for f in _fingers_r:
			f.rotation = Vector3.ZERO
		if _thumb_l != null:
			_thumb_l.rotation = Vector3.ZERO
			_thumb_r.rotation = Vector3.ZERO
	if _jaw != null:
		_jaw.rotation = Vector3.ZERO
	_trail.visible = false
	_charge_ring.visible = false
	_orb.visible = false
	_blob.visible = true
	_last_trail_key = ""


func _pose_slam(t: float) -> void:
	var p := clampf(1.0 - t / 0.55, 0.0, 1.0)
	# Crouch into a slam, then extend arms and weapon downward.
	_body.position.y = -0.18 * (1.0 - p)
	_torso.rotation.x = 0.55 * (1.0 - p) + 0.35
	_leg_l.rotation.x = 0.35
	_leg_r.rotation.x = 0.35
	_arm_l.rotation.x = -1.2 * (1.0 - p)
	_arm_r.rotation.x = -1.2 * (1.0 - p)
	_mount_l.rotation_degrees.x = -35.0
	_mount_r.rotation_degrees.x = -35.0
	# Shockwave ring hint.
	_trail.visible = true


func _pose_free(delta: float) -> void:
	var speed: float = player.get_planar_speed()
	var amt := clampf(speed / 5.0, 0.0, 1.35)
	_walk_phase += delta * (3.5 + speed * 1.35)
	var stride := sin(_walk_phase)
	var stride_lag := sin(_walk_phase - 0.32)
	var sw := stride * 0.62 * amt
	_leg_l.rotation.x = sw
	_leg_r.rotation.x = -sw
	# Weight shift, torso counter-rotation and head stabilisation.
	_body.position.x = stride * 0.024 * amt
	_body.position.y = absf(sin(_walk_phase)) * 0.018 * amt
	_torso.position.y = 1.18 + absf(sin(_walk_phase)) * 0.045 * amt + sin(_time * 2.1) * 0.012 + sin(_time * 1.3) * 0.006
	_torso.rotation.x = -0.07 * clampf(speed / 8.0, 0.0, 1.0) + sin(_time * 1.6) * 0.008
	_torso.rotation.y = stride * 0.12 * amt
	_torso.rotation.z = -stride * 0.045 * amt
	_body.rotation.z = -stride * 0.025 * amt
	var breath := 1.0 - minf(amt, 0.8)
	_torso.scale = Vector3(1.0 + sin(_time * 1.7) * 0.010 * breath, 1.0 + sin(_time * 1.7 + 0.5) * 0.012, 1.0 + sin(_time * 1.7) * 0.010 * breath)
	_head.rotation.x = sin(_time * 1.8) * 0.03 + amt * 0.05 - _torso.rotation.x * 0.35
	_head.rotation.y = -_torso.rotation.y * 0.5 + sin(_time * 0.8) * 0.03 * breath
	_head.rotation.z = -_torso.rotation.z * 0.5
	if weapon_class == "greataxe":
		_arm_r.rotation = Vector3(-0.38 + stride_lag * 0.16 * amt, 0.0, -0.20 - stride * 0.035 * amt)
		_arm_l.rotation = Vector3(0.10 - stride_lag * 0.34 * amt, 0.0, 0.24)
		_mount_r.rotation_degrees = Vector3(30.0 + stride * 3.0 * amt, 14.0, 36.0)
	else:
		_arm_r.rotation = Vector3(-0.18 - stride * 0.52 * amt, 0.0, -0.26)
		_arm_l.rotation = Vector3(-0.18 + stride * 0.52 * amt, 0.0, 0.26)
		_mount_r.rotation_degrees = Vector3(-96.0 + sin(_walk_phase - 0.25) * 6.0 * amt, 0.0, -10.0)
		_mount_l.rotation_degrees = Vector3(-96.0 - sin(_walk_phase - 0.25) * 6.0 * amt, 0.0, 10.0)


func _pose_attack(t: float) -> void:
	var move: Dictionary = player.current_move
	if move.is_empty():
		_pose_free(0.016)
		return
	var startup := float(move.get("startup", 0.2))
	var active := maxf(float(move.get("active", 0.1)), 0.01)
	var recovery := maxf(float(move.get("recovery", 0.3)), 0.01)
	var w := clampf(t / startup, 0.0, 1.0)
	var h := clampf((t - startup) / active, 0.0, 1.0)
	var r := clampf((t - startup - active) / recovery, 0.0, 1.0)
	# Kinetic-chain phase lag: hips lead (t), spine trails ~50ms, shoulder ~80ms, weapon mount ~110ms.
	var t_spine := maxf(0.0, t - 0.05)
	var t_arm := maxf(0.0, t - 0.08)
	var t_weap := maxf(0.0, t - 0.11)
	var w_s := clampf(t_spine / startup, 0.0, 1.0)
	var h_s := clampf((t_spine - startup) / active, 0.0, 1.0)
	var r_s := clampf((t_spine - startup - active) / recovery, 0.0, 1.0)
	var w_a := clampf(t_arm / startup, 0.0, 1.0)
	var h_a := clampf((t_arm - startup) / active, 0.0, 1.0)
	var r_a := clampf((t_arm - startup - active) / recovery, 0.0, 1.0)
	var w_w := clampf(t_weap / startup, 0.0, 1.0)
	var h_w := clampf((t_weap - startup) / active, 0.0, 1.0)
	var r_w := clampf((t_weap - startup - active) / recovery, 0.0, 1.0)
	var is_dash := String(move.get("type", "")) == "dash"
	var move_id: String = player.current_move_id
	var sgn := 1.0 if (move_id.ends_with("1") or move_id.ends_with("3") or move_id.ends_with("s1")) else -1.0
	var heavy := String(move.get("input", "")) == "heavy"
	var launcher := float(move.get("launch", 0.0)) > 0.0
	var windup := smoothstep(0.0, 1.0, w)
	var lead := smoothstep(0.0, 1.0, h) * (1.0 - smoothstep(0.0, 1.0, r))
	var lead_s := smoothstep(0.0, 1.0, h_s) * (1.0 - smoothstep(0.0, 1.0, r_s))
	_body.position.x = -sgn * 0.075 * (windup * 0.35 + lead)
	_torso.position.x = -sgn * 0.045 * lead_s
	_torso.rotation.z = clampf(-sgn * 0.09 * lead_s, -0.35, 0.35)
	var flex := 1.0 + 0.045 * lead_s
	_arm_r.scale = Vector3(flex, flex, flex)
	_arm_l.scale = Vector3(1.0 + 0.02 * lead_s, 1.0 + 0.02 * lead_s, 1.0 + 0.02 * lead_s)

	if not player.is_on_floor():
		_body.position.y += 0.12
		_leg_l.rotation.x = 0.55
		_leg_r.rotation.x = -0.35
		if launcher:
			_torso.rotation.x = clampf(-0.35 + 0.75 * h_s, -0.55, 0.65)
			_arm_r.rotation = Vector3(-2.4 + 2.8 * h_a, 0.0, -0.35)
			_arm_l.rotation = Vector3(-2.2 + 2.6 * h_a, 0.0, 0.35)
			if weapon_class == "greataxe":
				_mount_r.rotation_degrees = Vector3(-110 + 180 * h_w, 0, 20)
			else:
				_mount_r.rotation_degrees = Vector3(-120 + 170 * h_w, 0, -20)
				_mount_l.rotation_degrees = Vector3(-120 + 170 * h_w, 0, 20)
			return

	if weapon_class == "greataxe":
		if is_dash:
			_torso.rotation.x = clampf(_phase3(w_s, h_s, r_s, Vector3(0.35, 0.0, 0.0), Vector3(0.62, 0.0, 0.0), Vector3.ZERO).x, -0.55, 0.65)
			_torso.position.y = 1.10
			_arm_r.rotation = _phase3(w_a, h_a, r_a, Vector3(0.7, 0.0, -0.3), Vector3(1.35, 0.0, 0.0), Vector3(-0.38, 0.0, -0.20))
			_arm_l.rotation = Vector3(0.7, 0.0, 0.35)
			_mount_r.rotation_degrees = _phase3(w_w, h_w, r_w, Vector3(-40, 0, 5), Vector3(-86, 0, 2), Vector3(30, 14, 36))
		else:
			var amp := 1.10 if heavy else 0.95
			_torso.rotation.y = clampf(_phase3(w_s, h_s, r_s, Vector3(sgn * 0.92 * amp, 0, 0), Vector3(-sgn * 0.95 * amp, 0, 0), Vector3.ZERO).x, -1.15, 1.15)
			_torso.rotation.x = clampf(_phase3(w_s, h_s, r_s, Vector3(-0.18, 0, 0), Vector3(0.42, 0, 0), Vector3.ZERO).x, -0.55, 0.65)
			_torso.position.y = 1.12
			_arm_r.rotation = _phase3(w_a, h_a, r_a, Vector3(-2.15, 0.0, -0.5 * sgn), Vector3(0.98, 0.0, -0.14 * sgn), Vector3(-0.38, 0.0, -0.20))
			_arm_l.rotation = _phase3(w_a, h_a, r_a, Vector3(-0.7, 0.0, 0.5), Vector3(0.35, 0.0, 0.22), Vector3(0.10, 0.0, 0.24))
			_mount_r.rotation_degrees = _phase3(w_w, h_w, r_w, Vector3(-34, sgn * 30, 14), Vector3(58, -sgn * 26, 24), Vector3(30, 14, 36))
			_leg_l.rotation.x = 0.25 + 0.25 * h
			_leg_r.rotation.x = -0.30 - 0.2 * h
	else:
		if is_dash:
			_torso.rotation.x = clampf(_phase3(w_s, h_s, r_s, Vector3(0.32, 0.0, 0.0), Vector3(0.55, 0.0, 0.0), Vector3.ZERO).x, -0.55, 0.65)
			_torso.position.y = 1.10
			_arm_r.rotation = _phase3(w_a, h_a, r_a, Vector3(0.6, 0, -0.5), Vector3(1.25, 0, -0.15), Vector3(-0.18, 0, -0.26))
			_arm_l.rotation = _phase3(w_a, h_a, r_a, Vector3(0.6, 0, 0.5), Vector3(1.25, 0, 0.15), Vector3(-0.18, 0, 0.26))
			_mount_r.rotation_degrees = Vector3(-78, 0, -18)
			_mount_l.rotation_degrees = Vector3(-78, 0, 18)
		elif float(move.get("hit_arc", 120.0)) >= 350.0:
			_torso.rotation.y = _phase3(w_s, h_s, r_s, Vector3(-0.65, 0, 0), Vector3(TAU - 0.25, 0, 0), Vector3.ZERO).x
			_torso.rotation.x = 0.18
			_arm_r.rotation = Vector3(-1.25, 0, -0.95)
			_arm_l.rotation = Vector3(-1.25, 0, 0.95)
			_mount_r.rotation_degrees = Vector3(-64, 0, -76)
			_mount_l.rotation_degrees = Vector3(-64, 0, 76)
		else:
			_torso.rotation.y = clampf(_phase3(w_s, h_s, r_s, Vector3(sgn * 0.85, 0, 0), Vector3(-sgn * 0.90, 0, 0), Vector3.ZERO).x, -1.15, 1.15)
			_torso.rotation.x = clampf(_phase3(w_s, h_s, r_s, Vector3(-0.12, 0, 0), Vector3(0.35, 0, 0), Vector3.ZERO).x, -0.55, 0.65)
			_torso.position.y = 1.13
			_arm_r.rotation = _phase3(w_a, h_a, r_a, Vector3(-1.75, 0, -0.5 * sgn), Vector3(0.95, 0, -0.10 * sgn), Vector3(-0.18, 0, -0.26))
			_arm_l.rotation = _phase3(w_a, h_a, r_a, Vector3(-1.55, 0, 0.55 * sgn), Vector3(0.80, 0, 0.16 * sgn), Vector3(-0.18, 0, 0.26))
			_mount_r.rotation_degrees = _phase3(w_w, h_w, r_w, Vector3(-128, sgn * 28, -12), Vector3(-52, -sgn * 22, 8), Vector3(-96, 0, -10))
			_mount_l.rotation_degrees = _phase3(w_w, h_w, r_w, Vector3(-128, -sgn * 28, 12), Vector3(-52, sgn * 22, -8), Vector3(-96, 0, 10))
			_leg_l.rotation.x = 0.2
			_leg_r.rotation.x = -0.25

	# Head stabilises against the torso twist; the chest settles after impact.
	_head.rotation.y = -_torso.rotation.y * 0.38
	_head.rotation.x = -_torso.rotation.x * 0.22 + 0.06 * lead_s

	# Trail shows only while the attack is active.
	if t >= startup - 0.01 and t <= startup + active + 0.05:
		var col := Color(0.55, 0.95, 0.8)
		var def := GameData.get_weapon(weapon_id)
		var tc: Array = def.get("trail_color", [0.55, 0.95, 0.8, 0.55])
		col = Color(tc[0], tc[1], tc[2])
		var alpha := clampf(1.0 - h * 0.75, 0.0, 1.0) * 0.9
		if is_dash:
			_update_trail(95.0, float(move.get("hit_range", 2.5)) * 1.15, col, alpha)
		else:
			_update_trail(float(move.get("hit_arc", 120.0)), float(move.get("hit_range", 3.0)), col, alpha)


func _pose_charge(t: float) -> void:
	var def := GameData.get_weapon(weapon_id)
	var move: Dictionary = def.get("moves", {}).get(String(def.get("special_move", "")), {})
	var ct := maxf(float(move.get("charge_time", 1.0)), 0.1)
	var ratio := clampf(t / ct, 0.0, 1.0)
	var coil := smoothstep(0.0, 1.0, ratio)
	var tremble := sin(_time * 24.0) * 0.018 * coil
	_body.position.y = -0.14 - 0.10 * ratio
	_body.position.x = sin(_time * 2.4) * 0.022 * coil
	_torso.rotation.x = 0.28
	_torso.rotation.y = -0.55
	_torso.rotation.z = -0.07 * coil + tremble
	_torso.position.y = 1.10
	_head.rotation.y = 0.24 * coil
	_head.rotation.z = -_torso.rotation.z * 0.5
	_torso.scale = Vector3(1.0 + 0.015 * coil, 1.0 + 0.02 * coil, 1.0 + 0.015 * coil)
	_arm_r.scale = Vector3.ONE * (1.0 + 0.04 * coil)
	_arm_l.scale = Vector3.ONE * (1.0 + 0.04 * coil)
	if weapon_class == "greataxe":
		_arm_r.rotation = Vector3(-2.05 - 0.15 * ratio, 0.0, -0.48)
		_arm_l.rotation = Vector3(-1.5, 0.0, 0.6)
		_mount_r.rotation_degrees = Vector3(-30 - 10 * ratio, 34, 14)
	else:
		_arm_r.rotation = Vector3(-1.7 - 0.15 * ratio, 0.0, -0.62)
		_arm_l.rotation = Vector3(-1.7 - 0.15 * ratio, 0.0, 0.62)
		_mount_r.rotation_degrees = Vector3(-124, 26, -16)
		_mount_l.rotation_degrees = Vector3(-124, -26, 16)
	_leg_l.rotation.x = 0.35
	_leg_r.rotation.x = -0.35
	_charge_ring.visible = true
	var pulse := 1.0 + 0.12 * sin(_time * 14.0)
	_charge_ring.scale = Vector3.ONE * (0.75 + ratio * 0.6) * pulse
	_charge_ring.rotation.y += 0.04 + ratio * 0.08
	_charge_mat.albedo_color = Color(1.0, 0.72 + 0.2 * ratio, 0.32, 0.35 + 0.55 * ratio)


func _apply_fp_visibility(hide: bool) -> void:
	if hide == _fp_hidden:
		return
	_fp_hidden = hide
	_head.visible = not hide
	_torso.visible = not hide
	_leg_l.visible = not hide
	_leg_r.visible = not hide
	_scarf_tail.visible = not hide


func _pose_tackle(t: float) -> void:
	var p := clampf(t / 0.36, 0.0, 1.0)
	var dip := sin(p * PI)
	_torso.position.y = 1.05 - 0.10 * dip
	_torso.rotation.x = -0.45 - 0.15 * dip
	_torso.rotation.z = sin(p * PI) * 0.10
	_body.position.z = -0.15 * dip
	_body.position.y = -0.06 * dip
	_head.rotation.x = 0.22 * dip
	_torso.scale = Vector3(1.0 + 0.02 * dip, 1.0 + 0.03 * dip, 1.0 + 0.02 * dip)
	_arm_l.scale = Vector3.ONE * (1.0 + 0.04 * dip)
	_arm_r.scale = Vector3.ONE * (1.0 + 0.04 * dip)
	_arm_l.rotation = Vector3(-1.15, 0.0, 0.25)
	_arm_r.rotation = Vector3(-1.15, 0.0, -0.25)
	_mount_l.rotation_degrees = Vector3(-25.0, 0.0, 10.0)
	_mount_r.rotation_degrees = Vector3(-25.0, 0.0, -10.0)
	_leg_l.rotation.x = 0.40
	_leg_r.rotation.x = -0.35


func _pose_struggle(t: float) -> void:
	var _p := clampf(t / 1.15, 0.0, 1.0)
	var shake := sin(_time * 24.0) * 0.06
	_torso.position.y = 1.10
	_torso.rotation.x = -0.25 + shake
	_torso.rotation.z = sin(_time * 18.0) * 0.08
	_arm_l.rotation = Vector3(-0.95, 0.0, 0.35 + shake)
	_arm_r.rotation = Vector3(-0.95, 0.0, -0.35 - shake)
	_leg_l.rotation.x = 0.28
	_leg_r.rotation.x = -0.22
	_head.rotation.x = 0.18 + shake * 0.5
	var strain := absf(sin(_time * 14.0))
	_torso.scale = Vector3(1.0 + 0.015 * strain, 1.0 + 0.02 * strain, 1.0 + 0.015 * strain)


func _pose_dodge(t: float) -> void:
	var dur := maxf(float(player.dodge_duration), 0.1)
	var p := clampf(t / dur, 0.0, 1.0)
	var tuck := sin(p * PI)
	_body.position.y = -0.34 * tuck
	_body.rotation.x = -1.05 * tuck
	_head.rotation.x = 0.35 * tuck
	_torso.position.y = 1.05
	_torso.rotation.x = 0.55 * tuck
	_leg_l.rotation.x = 0.95 * tuck
	_leg_r.rotation.x = 0.95 * tuck
	_arm_r.rotation = Vector3(-0.7, 0.0, -0.35)
	_arm_l.rotation = Vector3(-0.7, 0.0, 0.35)
	if weapon_class == "greataxe":
		_mount_r.rotation_degrees = Vector3(70, 0, 42)
	else:
		_mount_r.rotation_degrees = Vector3(-110, 0, -20)
		_mount_l.rotation_degrees = Vector3(-110, 0, 20)


func _pose_item(t: float) -> void:
	var channel: String = player.item_channel
	var total := maxf(float(player.item_duration), 0.05)
	var p := clampf(t / total, 0.0, 1.0)
	_body.position.y = -0.20
	_leg_l.rotation.x = 0.55
	_leg_r.rotation.x = 0.30
	if channel == "heal":
		_torso.rotation.x = -0.10
		_arm_l.rotation = Vector3(-2.55, 0.0, 0.28)
		_arm_r.rotation = Vector3(-0.2, 0.0, -0.25)
		if weapon_class == "greataxe":
			_mount_r.rotation_degrees = Vector3(35, 10, 42)
		else:
			_mount_r.rotation_degrees = Vector3(-110, 0, -20)
			_mount_l.rotation_degrees = Vector3(-110, 0, 20)
		_orb.visible = true
		_orb.position = Vector3(-0.36, 1.78, -0.20)
		_orb.scale = Vector3.ONE * (0.8 + 0.35 * sin(_time * 11.0))
		_orb_mat.albedo_color = Color(0.45, 1.0, 0.58, 0.6 + 0.3 * p)
		_head.rotation.x = 0.22
	elif channel == "sharpen":
		_torso.rotation.x = 0.40
		_torso.position.y = 1.08
		_arm_r.rotation = Vector3(0.95, 0.0, 0.15)
		_arm_l.rotation = Vector3(0.85 + 0.12 * sin(_time * 10.0), 0.0, -0.25)
		if weapon_class == "greataxe":
			_mount_r.rotation_degrees = Vector3(-12, -15, 86)
		else:
			_mount_r.rotation_degrees = Vector3(-82, 0, 6)
			_mount_l.rotation_degrees = Vector3(-82, 0, -6)
		_orb.visible = true
		_orb.position = Vector3(0.05 + 0.16 * sin(_time * 9.0), 1.12, -0.55)
		_orb.scale = Vector3.ONE * (0.65 + 0.3 * absf(sin(_time * 13.0)))
		_orb_mat.albedo_color = Color(1.0, 0.78, 0.34, 0.85)
	elif channel == "lull_pod":
		_torso.rotation.y = lerpf(-0.5, 0.75, smoothstep(0.25, 0.75, p))
		_torso.rotation.x = 0.18
		_arm_l.rotation = Vector3(lerpf(-2.3, 0.85, smoothstep(0.25, 0.75, p)), 0.0, 0.25)
		_arm_r.rotation = Vector3(-0.3, 0.0, -0.25)
		_mount_r.rotation_degrees = Vector3(30, 14, 36)
		_orb.visible = true
		_orb.position = Vector3(-0.15, 1.65, -0.35)
		_orb_mat.albedo_color = Color(0.55, 0.92, 0.82, 0.8)
	else:  # place_trap
		_torso.rotation.x = lerpf(0.15, 0.55, smoothstep(0.0, 0.5, p))
		_body.position.y = -0.32
		_arm_l.rotation = Vector3(0.95, 0.0, 0.35)
		_arm_r.rotation = Vector3(0.65, 0.0, -0.35)
		_mount_r.rotation_degrees = Vector3(30, 14, 36)


func _pose_stagger(t: float) -> void:
	var p := clampf(t / 0.45, 0.0, 1.0)
	var k := sin(p * PI)
	_body.rotation.x = 0.45 * k
	_torso.rotation.x = 0.35 * k
	_torso.rotation.z = 0.15 * sin(t * 28.0) * (1.0 - p)
	_head.rotation.x = 0.35 * k
	_arm_r.rotation = Vector3(-0.9, 0.0, -0.65) * k + Vector3(-0.2, 0.0, -0.2) * (1.0 - k)
	_arm_l.rotation = Vector3(-0.9, 0.0, 0.65) * k + Vector3(-0.2, 0.0, 0.2) * (1.0 - k)
	_leg_l.rotation.x = 0.3 * k
	_leg_r.rotation.x = -0.25 * k
	if weapon_class == "greataxe":
		_mount_r.rotation_degrees = Vector3(50, 10, 48)
	else:
		_mount_r.rotation_degrees = Vector3(-105, 0, -25)
		_mount_l.rotation_degrees = Vector3(-105, 0, 25)


func _pose_climb(_t: float) -> void:
	var ph: float = player.climb_phase
	_torso.rotation.x = 0.10
	_body.position.y = 0.0
	_leg_l.rotation.x = 0.55 + 0.35 * sin(ph)
	_leg_r.rotation.x = 0.55 - 0.35 * sin(ph)
	_arm_l.rotation = Vector3(-2.55 + 0.35 * sin(ph), 0.0, 0.25)
	_arm_r.rotation = Vector3(-2.55 - 0.35 * sin(ph), 0.0, -0.25)
	if weapon_class == "greataxe":
		_mount_r.rotation_degrees = Vector3(0, 0, 100)
	else:
		_mount_r.rotation_degrees = Vector3(-110, 0, -30)
		_mount_l.rotation_degrees = Vector3(-110, 0, 30)


func _pose_vault(t: float) -> void:
	var dur := maxf(float(player.vault_duration), 0.1)
	var p := clampf(t / dur, 0.0, 1.0)
	var k := sin(p * PI)
	_body.rotation.x = -0.62 * k
	_body.position.y = 0.15 * k
	_leg_l.rotation.x = 1.0 * k
	_leg_r.rotation.x = 0.75 * k
	_torso.rotation.x = 0.35 * k
	_arm_l.rotation = Vector3(-1.4, 0.0, 0.35) * k
	_arm_r.rotation = Vector3(-1.0, 0.0, -0.25) * k
	if weapon_class == "greataxe":
		_mount_r.rotation_degrees = Vector3(35, 0, 42)


func _pose_carve(t: float) -> void:
	_body.position.y = -0.28
	_torso.rotation.x = 0.55
	_torso.position.y = 1.05
	_leg_l.rotation.x = 0.75
	_leg_r.rotation.x = 0.55
	var saw := sin(t * 9.0)
	_arm_l.rotation = Vector3(0.95 + 0.18 * saw, 0.0, 0.18)
	_arm_r.rotation = Vector3(0.95 - 0.18 * saw, 0.0, -0.18)
	if weapon_class == "greataxe":
		_mount_r.rotation_degrees = Vector3(40, 0, 100)
	else:
		_mount_r.rotation_degrees = Vector3(-110, 0, -30)
		_mount_l.rotation_degrees = Vector3(-110, 0, 30)
	_orb.visible = true
	_orb.position = Vector3(0.0, 0.9 + 0.06 * saw, -0.52)
	_orb_mat.albedo_color = Color(1.0, 0.82, 0.4, 0.8)


func _pose_deathblow(t: float) -> void:
	var p := clampf(t / 0.95, 0.0, 1.0)
	var strike := smoothstep(0.25, 0.55, p)
	_body.position.y = -0.2 * (1.0 - strike)
	_torso.rotation.x = 0.5 * strike
	_arm_r.rotation = Vector3(-2.3 + 3.2 * strike, 0.0, -0.4)
	_arm_l.rotation = Vector3(-1.0 + 1.2 * strike, 0.0, 0.3)
	_leg_l.rotation.x = 0.35
	_leg_r.rotation.x = -0.3
	if weapon_class == "greataxe":
		_mount_r.rotation_degrees = Vector3(-80 + 150 * strike, 0, 30)
	else:
		_mount_r.rotation_degrees = Vector3(-80 + 150 * strike, 0, -20)
		_mount_l.rotation_degrees = Vector3(-80 + 150 * strike, 0, 20)
	if p > 0.45:
		_update_trail(150.0, 3.4, Color(1.0, 0.35, 0.25), 0.8 * (1.0 - strike))


func _pose_dead(t: float) -> void:
	var p := clampf(t / 0.85, 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, p)
	_body.rotation.z = -PI * 0.5 * s
	_body.position.y = 0.10 * s
	_leg_l.rotation.x = 0.25 * s
	_leg_r.rotation.x = -0.2 * s
	_arm_r.rotation = Vector3(-0.3, 0.0, -0.4) * s
	_arm_l.rotation = Vector3(-0.2, 0.0, 0.5) * s
	_head.rotation.x = 0.25 * s
	if weapon_class == "greataxe":
		_mount_r.rotation_degrees = Vector3(40, 0, 100)
