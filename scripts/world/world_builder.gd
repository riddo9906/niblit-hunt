extends Node3D
class_name WorldBuilder
## Builds the seamless open slice: Brindlewatch village, the old trail, and
## Mossfang Glade. Everything is one scene tree with no loading screens.
## Gameplay collision is static bodies on layer 1. Visual shadows are disabled
## for the RX 580 profile; blob shadows sit under the characters.

const VILLAGE_SPAWN := Vector3(0.0, 0.2, 20.5)
const GLADE_CENTER := Vector3(0.0, 0.0, -64.0)
const MONSTER_SPAWN := Vector3(0.0, 0.15, -62.0)
const MONSTER_HOME := Vector3(0.0, 0.05, -64.0)
const DEN_POINT := Vector3(14.0, 0.05, -80.5)
const ARENA_RADIUS := 31.5
const LOG_Z := -18.0

const C_GRASS := Color(0.24, 0.36, 0.20)
const C_GLADE := Color(0.19, 0.34, 0.25)
const C_PATH := Color(0.62, 0.50, 0.33)
const C_PLAZA := Color(0.47, 0.42, 0.33)
const C_WOOD := Color(0.30, 0.20, 0.13)
const C_WOOD_LIGHT := Color(0.48, 0.33, 0.20)
const C_BARK := Color(0.27, 0.19, 0.14)
const C_PLASTER := Color(0.78, 0.70, 0.56)
const C_THATCH := Color(0.60, 0.41, 0.20)
const C_ROOF_TEAL := Color(0.16, 0.38, 0.36)
const C_STONE := Color(0.42, 0.45, 0.42)
const C_STONE_DARK := Color(0.28, 0.31, 0.30)
const C_MOSS := Color(0.40, 0.58, 0.28)
const C_METAL := Color(0.52, 0.56, 0.58)
const C_BRASS := Color(0.76, 0.55, 0.23)
const C_IVORY := Color(0.92, 0.88, 0.74)
const C_TEAL := Color(0.28, 0.62, 0.58)
const C_AMBER := Color(1.0, 0.67, 0.24)
const C_EMBER := Color(1.0, 0.42, 0.12)
const C_WATER := Color(0.14, 0.38, 0.42)
const C_LEAF_A := Color(0.20, 0.42, 0.25)
const C_LEAF_B := Color(0.27, 0.50, 0.28)
const C_LEAF_C := Color(0.18, 0.38, 0.33)

var refs: Dictionary = {}
var _materials: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _seq := 0


func _ready() -> void:
	_rng.seed = 20261221
	build()


func build() -> void:
	add_to_group("world")
	_build_ground()
	_build_boundaries()
	_build_village()
	_build_trail()
	_build_glade()


# ------------------------------------------------------------- materials

func _mat(color: Color, emission: Color = Color(0, 0, 0), energy: float = 0.0, roughness: float = 0.92, metallic: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%.2f|%.2f|%.2f|%.2f" % [color.to_html(true), emission.to_html(true), energy, roughness, metallic, alpha]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = roughness
	m.metallic = metallic
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_materials[key] = m
	return m


func _next_name(prefix: String) -> String:
	_seq += 1
	return "%s_%d" % [prefix, _seq]


func _no_shadow(gi: GeometryInstance3D) -> void:
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_box(parent: Node, nm: String, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, collide: bool = true, emission: Color = Color(0, 0, 0), energy: float = 0.0, metallic: float = 0.0, roughness: float = 0.92) -> Node3D:
	var holder: Node3D
	var mesh_i := MeshInstance3D.new()
	mesh_i.name = _next_name(nm + "_mesh")
	var bm := BoxMesh.new()
	bm.size = size
	mesh_i.mesh = bm
	mesh_i.material_override = _mat(color, emission, energy, roughness, metallic)
	_no_shadow(mesh_i)
	if collide:
		var sb := StaticBody3D.new()
		sb.name = _next_name(nm)
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = pos
		sb.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		sb.add_child(mesh_i)
		parent.add_child(sb)
		holder = sb
	else:
		mesh_i.position = pos
		mesh_i.rotation_degrees = rot_deg
		parent.add_child(mesh_i)
		holder = mesh_i
	return holder


func _add_static_box(parent: Node, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = _next_name("Collider")
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_cyl(parent: Node, nm: String, top_r: float, bottom_r: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, collide: bool = false, segments: int = 10, emission: Color = Color(0, 0, 0), energy: float = 0.0, metallic: float = 0.0, roughness: float = 0.92) -> Node3D:
	var holder: Node3D
	var mesh_i := MeshInstance3D.new()
	mesh_i.name = _next_name(nm + "_mesh")
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bottom_r
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 2
	mesh_i.mesh = cm
	mesh_i.material_override = _mat(color, emission, energy, roughness, metallic)
	_no_shadow(mesh_i)
	if collide:
		var sb := StaticBody3D.new()
		sb.name = _next_name(nm)
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = pos
		sb.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = maxf(top_r, bottom_r)
		shape.height = height
		cs.shape = shape
		sb.add_child(cs)
		sb.add_child(mesh_i)
		parent.add_child(sb)
		holder = sb
	else:
		mesh_i.position = pos
		mesh_i.rotation_degrees = rot_deg
		parent.add_child(mesh_i)
		holder = mesh_i
	return holder


func _add_sphere(parent: Node, nm: String, radius: float, pos: Vector3, color: Color, scale: Vector3 = Vector3.ONE, collide: bool = false, rot_deg: Vector3 = Vector3.ZERO, emission: Color = Color(0, 0, 0), energy: float = 0.0, segments: int = 10) -> Node3D:
	var holder: Node3D
	var mesh_i := MeshInstance3D.new()
	mesh_i.name = _next_name(nm + "_mesh")
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = segments
	sm.rings = maxi(4, segments / 2)
	mesh_i.mesh = sm
	mesh_i.material_override = _mat(color, emission, energy, 0.95, 0.0)
	mesh_i.scale = scale
	_no_shadow(mesh_i)
	if collide:
		var sb := StaticBody3D.new()
		sb.name = _next_name(nm)
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = pos
		sb.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		# Jolt does not support non-uniform shape scale; fit a uniform sphere
		# inside the displayed ellipsoid instead.
		shape.radius = radius * minf(scale.x, minf(scale.y, scale.z)) * 0.92
		cs.shape = shape
		sb.add_child(cs)
		sb.add_child(mesh_i)
		parent.add_child(sb)
		holder = sb
	else:
		mesh_i.position = pos
		mesh_i.rotation_degrees = rot_deg
		parent.add_child(mesh_i)
		holder = mesh_i
	return holder


func _add_label(parent: Node, text: String, pos: Vector3, size: int = 64, color: Color = Color(0.96, 0.92, 0.80), billboard: bool = true, pixel: float = 0.0045, rot_deg: Vector3 = Vector3.ZERO) -> Label3D:
	var label := Label3D.new()
	label.name = _next_name("Label")
	label.text = text
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 12
	label.outline_modulate = Color(0.04, 0.055, 0.045, 0.95)
	label.position = pos
	label.rotation_degrees = rot_deg
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	label.no_depth_test = false
	label.shaded = false
	parent.add_child(label)
	return label


func _add_blob_shadow(parent: Node, pos: Vector3, radius: float, alpha: float = 0.30) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = _next_name("Blob")
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.02
	cm.radial_segments = 20
	mi.mesh = cm
	mi.position = pos
	mi.material_override = _mat(Color(0.02, 0.03, 0.025, alpha), Color(0, 0, 0), 0.0, 1.0, 0.0, alpha)
	_no_shadow(mi)
	parent.add_child(mi)
	return mi


# --------------------------------------------------------------- ground

func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(150, 1.0, 220)
	cs.shape = box
	ground.add_child(cs)
	# Align the collision surface with the visual ground plane (top at ~0.012).
	ground.position = Vector3(0, -0.488, 0)
	add_child(ground)

	var plane := MeshInstance3D.new()
	plane.name = "GroundVisual"
	var pm := PlaneMesh.new()
	pm.size = Vector2(150, 220)
	plane.mesh = pm
	plane.position = Vector3(0, 0, -30)
	plane.material_override = _mat(C_GRASS, Color(0, 0, 0), 0.0, 1.0)
	_no_shadow(plane)
	add_child(plane)

	# Village plaza, hunt-glade clearing, and the old trail.
	_add_cyl(self, "Plaza", 11.0, 11.0, 0.06, Vector3(0, 0.03, 14.5), C_PLAZA, Vector3.ZERO, false, 28)
	_add_cyl(self, "PlazaInlay", 6.2, 6.2, 0.065, Vector3(0, 0.035, 14.5), Color(0.53, 0.47, 0.36), Vector3.ZERO, false, 24)
	_add_cyl(self, "GladeFloor", 26.0, 26.0, 0.06, Vector3(GLADE_CENTER.x, 0.03, GLADE_CENTER.z), C_GLADE, Vector3.ZERO, false, 36)
	_add_cyl(self, "GladeHeart", 10.5, 10.5, 0.065, Vector3(GLADE_CENTER.x, 0.035, GLADE_CENTER.z), Color(0.23, 0.39, 0.26), Vector3.ZERO, false, 28)

	var z := 5.2
	var idx := 0
	while z > -98.0:
		var w := 4.2 if z > -36.0 else 3.4
		var shade := C_PATH.lightened(0.05) if idx % 2 == 0 else C_PATH.darkened(0.05)
		_add_box(self, "PathSlab", Vector3(w, 0.045, 2.35), Vector3(0, 0.05, z), shade, Vector3(0, 0, 0), false)
		z -= 2.3
		idx += 1

	# Scattered grass tufts (tiny cones, visual only) for ground texture.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 70:
		var px := rng.randf_range(-30.0, 30.0)
		var pz := rng.randf_range(-92.0, 26.0)
		if absf(px) < 3.0 or px * px + (pz - 14.5) * (pz - 14.5) < 144.0 or px * px + (pz + 64.0) * (pz + 64.0) < 121.0:
			continue
		var tuft := _add_cyl(self, "Tuft", 0.01, 0.16, rng.randf_range(0.3, 0.65), Vector3(px, 0.22, pz), Color(0.28, 0.46, 0.24).lightened(rng.randf_range(-0.05, 0.08)), Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8)), false, 5)
		_no_shadow(tuft as GeometryInstance3D)


func _build_boundaries() -> void:
	_add_static_box(self, Vector3(1.5, 8.0, 150.0), Vector3(37.5, 4.0, -31.0))
	_add_static_box(self, Vector3(1.5, 8.0, 150.0), Vector3(-37.5, 4.0, -31.0))
	_add_static_box(self, Vector3(90.0, 8.0, 1.5), Vector3(0.0, 4.0, 33.5))
	_add_static_box(self, Vector3(90.0, 8.0, 1.5), Vector3(0.0, 4.0, -99.0))


# --------------------------------------------------------------- village

func _build_village() -> void:
	_build_hut("HutNorthWest", Vector3(-10.8, 0, 7.6), 25.0)
	_build_hut("HutNorthEast", Vector3(10.8, 0, 8.0), -25.0)
	_build_hut("HutSouthWest", Vector3(-10.0, 0, 22.6), 150.0)
	_build_hut("HutSouthEast", Vector3(10.4, 0, 22.8), -150.0)

	_build_campfire(Vector3(0, 0, 14.5))
	_build_quest_board(Vector3(-4.6, 0, 9.0))
	_build_supply_box(Vector3(4.6, 0, 9.0))
	_build_smithy(Vector3(-11.2, 0, 15.0))
	_build_gate(Vector3(0, 0, 5.4))
	_build_watchtower()

	# Village lanterns on short posts.
	for lp in [Vector3(-5.0, 0, 18.6), Vector3(5.0, 0, 18.6), Vector3(-2.2, 0, 22.6), Vector3(2.2, 0, 22.6)]:
		_add_box(self, "LanternPost", Vector3(0.14, 1.9, 0.14), lp + Vector3(0, 0.95, 0), C_WOOD, Vector3.ZERO, false)
		_add_box(self, "LanternBox", Vector3(0.3, 0.36, 0.3), lp + Vector3(0, 2.05, 0), C_AMBER, Vector3.ZERO, false, C_AMBER, 2.2)
		_add_box(self, "LanternCap", Vector3(0.42, 0.08, 0.42), lp + Vector3(0, 2.27, 0), C_WOOD, Vector3.ZERO, false)

	# Signpost near spawn.
	_add_box(self, "SignPost", Vector3(0.16, 2.2, 0.16), Vector3(2.6, 1.1, 23.2), C_WOOD, Vector3.ZERO, false)
	_add_box(self, "SignArrow", Vector3(1.6, 0.42, 0.12), Vector3(2.6, 1.85, 23.2), C_WOOD_LIGHT, Vector3(0, 0, 0), false)
	_add_label(self, "TRAIL TO THE GLADE", Vector3(2.6, 2.45, 23.1), 40, Color(0.96, 0.9, 0.75), true, 0.004)


func _build_hut(nm: String, pos: Vector3, yaw_deg: float) -> void:
	var root := Node3D.new()
	root.name = nm
	root.position = pos
	root.rotation_degrees.y = yaw_deg
	add_child(root)
	_add_cyl(root, "HutBase", 2.9, 2.9, 0.28, Vector3(0, 0.14, 0), C_STONE_DARK, Vector3.ZERO, false, 12)
	_add_cyl(root, "HutWall", 2.55, 2.7, 2.45, Vector3(0, 1.5, 0), C_PLASTER, Vector3.ZERO, true, 12)
	_add_cyl(root, "HutRoof", 0.12, 3.5, 2.35, Vector3(0, 3.9, 0), C_THATCH, Vector3.ZERO, false, 12)
	_add_cyl(root, "HutRoofRidge", 0.42, 0.42, 0.55, Vector3(0, 5.25, 0), C_ROOF_TEAL, Vector3.ZERO, false, 8)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(root, "HutBeam", Vector3(0.22, 2.7, 0.22), Vector3(2.25 * sx, 1.45, 2.25 * sz), C_WOOD, Vector3(0, 45.0 * sx * sz, 0), false)
	_add_box(root, "HutDoor", Vector3(1.05, 2.05, 0.22), Vector3(0, 1.05, 2.62), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "HutDoorFrame", Vector3(1.35, 0.2, 0.25), Vector3(0, 2.17, 2.62), C_WOOD_LIGHT, Vector3.ZERO, false)
	_add_box(root, "HutWindowL", Vector3(0.52, 0.56, 0.14), Vector3(-1.65, 1.85, 2.1), C_AMBER, Vector3(0, 38, 0), false, C_AMBER, 1.3)
	_add_box(root, "HutWindowR", Vector3(0.52, 0.56, 0.14), Vector3(1.65, 1.85, 2.1), C_AMBER, Vector3(0, -38, 0), false, C_AMBER, 1.3)
	_add_box(root, "HutChimney", Vector3(0.62, 1.7, 0.62), Vector3(1.45, 4.45, -0.9), C_STONE_DARK, Vector3.ZERO, false)
	_add_cyl(root, "HutBannerPole", 0.05, 0.05, 1.5, Vector3(-2.7, 3.3, 1.8), C_WOOD, Vector3.ZERO, false, 6)
	_add_box(root, "HutBanner", Vector3(0.55, 1.0, 0.05), Vector3(-2.7, 3.4, 2.15), C_TEAL, Vector3.ZERO, false, C_TEAL, 0.15)


func _build_campfire(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Campfire"
	root.position = pos
	add_child(root)
	for i in 9:
		var a := TAU * float(i) / 9.0
		_add_sphere(root, "FireStone", 0.28, Vector3(cos(a) * 1.15, 0.2, sin(a) * 1.15), C_STONE, Vector3(1.2, 0.75, 1.0), false, Vector3(0, rad_to_deg(a), 0), Color(0, 0, 0), 0.0, 7)
	for i in 3:
		_add_box(root, "FireLog", Vector3(1.35, 0.17, 0.17), Vector3(0, 0.34, 0), C_BARK, Vector3(0, 60.0 * i, 0), false)
	_add_cyl(root, "FlameOuter", 0.03, 0.38, 1.05, Vector3(0, 0.95, 0), C_EMBER, Vector3.ZERO, false, 7, C_EMBER, 2.6)
	_add_cyl(root, "FlameInner", 0.02, 0.2, 0.68, Vector3(0, 0.78, 0), Color(1.0, 0.86, 0.4), Vector3.ZERO, false, 6, Color(1.0, 0.82, 0.35), 3.0)
	_add_label(root, "BRINDLEWATCH", Vector3(0, 0.0, 0), 1, Color(0, 0, 0), false, 0.001).visible = false
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.62, 0.32)
	light.light_energy = 1.1
	light.omni_range = 8.5
	light.omni_attenuation = 1.4
	light.position = Vector3(0, 1.25, 0)
	light.shadow_enabled = false
	root.add_child(light)


func _build_quest_board(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "QuestBoard"
	root.position = pos
	add_child(root)
	_add_box(root, "BoardPostL", Vector3(0.24, 2.95, 0.24), Vector3(-1.25, 1.48, 0), C_WOOD, Vector3.ZERO, true)
	_add_box(root, "BoardPostR", Vector3(0.24, 2.95, 0.24), Vector3(1.25, 1.48, 0), C_WOOD, Vector3.ZERO, true)
	_add_box(root, "BoardPanel", Vector3(2.95, 1.72, 0.16), Vector3(0, 1.95, 0), C_WOOD_LIGHT, Vector3.ZERO, true)
	_add_box(root, "BoardRoof", Vector3(3.5, 0.16, 0.8), Vector3(0, 3.05, 0.1), C_ROOF_TEAL, Vector3(-10, 0, 0), false)
	# Parchment notices on the plaza-facing side (+Z).
	_add_box(root, "NoticeA", Vector3(0.46, 0.58, 0.035), Vector3(-0.88, 2.15, 0.095), C_IVORY, Vector3(0, 0, 3), false)
	_add_box(root, "NoticeB", Vector3(0.52, 0.66, 0.035), Vector3(-0.12, 2.02, 0.095), C_IVORY, Vector3(0, 0, -2), false)
	_add_box(root, "NoticeC", Vector3(0.42, 0.52, 0.035), Vector3(0.68, 2.2, 0.095), C_IVORY, Vector3(0, 0, 2), false)
	_add_box(root, "NoticeSealA", Vector3(0.11, 0.11, 0.045), Vector3(-0.12, 1.8, 0.1), C_EMBER, Vector3(0, 0, 45), false, C_EMBER, 1.0)
	_add_box(root, "NoticeSealB", Vector3(0.1, 0.1, 0.045), Vector3(0.68, 2.05, 0.1), C_BRASS, Vector3(0, 0, 45), false)
	_add_box(root, "BoardLantern", Vector3(0.26, 0.32, 0.26), Vector3(1.55, 2.9, 0.1), C_AMBER, Vector3.ZERO, false, C_AMBER, 2.2)
	_add_label(root, "QUEST BOARD", Vector3(0, 3.65, 0), 72, Color(1.0, 0.86, 0.5), true, 0.0045)

	var board := QuestBoard.new()
	board.name = "QuestBoardInteract"
	board.position = pos + Vector3(0, 0.05, 0.5)
	add_child(board)
	refs["board"] = board


func _build_supply_box(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "SupplyBox"
	root.position = pos
	add_child(root)
	_add_box(root, "ChestBase", Vector3(1.65, 0.82, 1.0), Vector3(0, 0.47, 0), C_WOOD_LIGHT, Vector3.ZERO, true)
	_add_box(root, "ChestLid", Vector3(1.8, 0.26, 1.12), Vector3(0, 1.0, 0), C_WOOD, Vector3(-4, 0, 0), false)
	_add_box(root, "ChestBandL", Vector3(0.13, 0.95, 1.06), Vector3(-0.55, 0.56, 0), C_BRASS, Vector3.ZERO, false, Color(0, 0, 0), 0.0, 0.5, 0.4)
	_add_box(root, "ChestBandR", Vector3(0.13, 0.95, 1.06), Vector3(0.55, 0.56, 0), C_BRASS, Vector3.ZERO, false, Color(0, 0, 0), 0.0, 0.5, 0.4)
	_add_box(root, "ChestLock", Vector3(0.24, 0.28, 0.15), Vector3(0, 0.9, 0.55), C_BRASS, Vector3.ZERO, false, Color(0, 0, 0), 0.0, 0.5, 0.4)
	_add_box(root, "SupplyCrate", Vector3(0.7, 0.5, 0.55), Vector3(1.25, 0.25, 0.25), C_WOOD_LIGHT, Vector3(0, 15, 0), false)
	_add_cyl(root, "SupplySack", 0.26, 0.34, 0.58, Vector3(-1.25, 0.29, 0.3), C_PLASTER, Vector3.ZERO, false, 8)
	_add_label(root, "SUPPLY BOX", Vector3(0, 2.0, 0), 72, Color(0.72, 0.92, 0.76), true, 0.0045)

	var box := SupplyBox.new()
	box.name = "SupplyBoxInteract"
	box.position = pos + Vector3(0, 0.05, 0.5)
	add_child(box)
	refs["supply"] = box


func _build_smithy(pos: Vector3) -> void:
	# Local +Z faces the plaza (east after the +90 degree root yaw).
	var root := Node3D.new()
	root.name = "Smithy"
	root.position = pos
	root.rotation_degrees.y = 90.0
	add_child(root)
	_add_box(root, "ForgeBase", Vector3(3.4, 1.25, 2.5), Vector3(0, 0.62, -0.15), C_STONE, Vector3.ZERO, true)
	_add_box(root, "ForgeTop", Vector3(3.55, 0.18, 2.65), Vector3(0, 1.32, -0.15), C_STONE_DARK, Vector3.ZERO, false)
	_add_box(root, "ForgeCoals", Vector3(1.7, 0.14, 1.25), Vector3(0.25, 1.44, 0.05), C_EMBER, Vector3.ZERO, false, C_EMBER, 2.4)
	_add_box(root, "Chimney", Vector3(1.0, 3.3, 1.0), Vector3(-1.0, 2.05, -0.85), C_STONE_DARK, Vector3.ZERO, true)
	_add_box(root, "ChimneyCap", Vector3(1.3, 0.22, 1.3), Vector3(-1.0, 3.82, -0.85), C_STONE, Vector3.ZERO, false)
	_add_box(root, "SmithyCanopy", Vector3(4.4, 0.18, 3.3), Vector3(0, 3.1, 0.25), C_ROOF_TEAL, Vector3(7, 0, 0), false)
	_add_box(root, "CanopyPostL", Vector3(0.2, 3.1, 0.2), Vector3(-2.0, 1.55, 1.6), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "CanopyPostR", Vector3(0.2, 3.1, 0.2), Vector3(2.0, 1.55, 1.6), C_WOOD, Vector3.ZERO, false)
	# Anvil in front of the forge.
	_add_box(root, "AnvilStump", Vector3(0.95, 0.62, 0.95), Vector3(1.85, 0.31, 2.15), C_BARK, Vector3.ZERO, true)
	_add_box(root, "AnvilBase", Vector3(0.5, 0.24, 0.36), Vector3(1.85, 0.74, 2.15), C_METAL, Vector3.ZERO, false, Color(0, 0, 0), 0.0, 0.6, 0.4)
	_add_box(root, "AnvilTop", Vector3(1.15, 0.22, 0.42), Vector3(1.65, 0.95, 2.15), C_METAL, Vector3.ZERO, false, Color(0, 0, 0), 0.0, 0.6, 0.4)
	_add_cyl(root, "AnvilHorn", 0.03, 0.22, 0.55, Vector3(0.95, 0.97, 2.15), C_METAL, Vector3(0, 0, 90), false, 8, Color(0, 0, 0), 0.0, 0.6, 0.4)
	_add_box(root, "TemperBarrel", Vector3(0.85, 0.9, 0.85), Vector3(-2.2, 0.45, 2.1), C_WOOD, Vector3.ZERO, true)
	_add_cyl(root, "TemperWater", 0.34, 0.34, 0.06, Vector3(-2.2, 0.91, 2.1), C_WATER, Vector3.ZERO, false, 10)
	_add_box(root, "QuenchBlade", Vector3(0.06, 1.1, 0.16), Vector3(-2.2, 1.35, 2.1), C_METAL, Vector3(0, 20, 14), false, Color(0, 0, 0), 0.0, 0.6, 0.4)
	_add_label(root, "SMITHY", Vector3(0, 4.2, 0.2), 78, Color(1.0, 0.78, 0.4), true, 0.0045)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.22)
	light.light_energy = 1.0
	light.omni_range = 6.5
	light.position = Vector3(0.25, 1.9, 0.3)
	light.shadow_enabled = false
	root.add_child(light)

	var smithy := Smithy.new()
	smithy.name = "SmithyInteract"
	smithy.position = pos + Vector3(3.0, 0.05, -1.55)
	add_child(smithy)
	refs["smithy"] = smithy


func _build_gate(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "NorthGate"
	root.position = pos
	add_child(root)
	_add_box(root, "GatePostL", Vector3(0.62, 4.6, 0.62), Vector3(-3.5, 2.3, 0), C_WOOD, Vector3.ZERO, true)
	_add_box(root, "GatePostR", Vector3(0.62, 4.6, 0.62), Vector3(3.5, 2.3, 0), C_WOOD, Vector3.ZERO, true)
	_add_box(root, "GateBeam", Vector3(8.9, 0.58, 0.72), Vector3(0, 4.52, 0), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "PalisadeL", Vector3(5.0, 3.0, 0.55), Vector3(-6.3, 1.5, 0), C_WOOD_LIGHT, Vector3.ZERO, true)
	_add_box(root, "PalisadeR", Vector3(5.0, 3.0, 0.55), Vector3(6.3, 1.5, 0), C_WOOD_LIGHT, Vector3.ZERO, true)
	for i in 7:
		_add_cyl(root, "PalisadeTipL", 0.02, 0.34, 0.75, Vector3(-8.4 + i * 0.7, 3.25, 0), C_WOOD, Vector3.ZERO, false, 6)
		_add_cyl(root, "PalisadeTipR", 0.02, 0.34, 0.75, Vector3(4.3 + i * 0.7, 3.25, 0), C_WOOD, Vector3.ZERO, false, 6)
	_add_box(root, "GateBannerL", Vector3(0.72, 1.7, 0.06), Vector3(-3.5, 3.1, 0.36), C_TEAL, Vector3.ZERO, false, C_TEAL, 0.15)
	_add_box(root, "GateBannerR", Vector3(0.72, 1.7, 0.06), Vector3(3.5, 3.1, 0.36), C_EMBER, Vector3.ZERO, false, C_EMBER, 0.3)
	_add_box(root, "GateLanternL", Vector3(0.34, 0.42, 0.34), Vector3(-3.5, 4.05, 0.55), C_AMBER, Vector3.ZERO, false, C_AMBER, 2.2)
	_add_box(root, "GateLanternR", Vector3(0.34, 0.42, 0.34), Vector3(3.5, 4.05, 0.55), C_AMBER, Vector3.ZERO, false, C_AMBER, 2.2)
	_add_label(root, "BRINDLEWATCH", Vector3(0, 5.45, 0), 92, Color(1.0, 0.9, 0.68), true, 0.0052)


func _build_watchtower() -> void:
	var tower_pos := Vector3(12.4, 0, 15.4)
	var root := Node3D.new()
	root.name = "ScoutWatchtower"
	root.position = tower_pos
	add_child(root)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(root, "TowerPost", Vector3(0.24, 3.2, 0.24), Vector3(1.45 * sx, 1.6, 1.45 * sz), C_WOOD, Vector3.ZERO, true)
	_add_box(root, "TowerDeck", Vector3(3.5, 0.25, 3.5), Vector3(0, 3.1, 0), C_WOOD_LIGHT, Vector3.ZERO, true)
	_add_box(root, "TowerRailN", Vector3(3.5, 0.14, 0.12), Vector3(0, 3.92, -1.7), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "TowerRailS", Vector3(3.5, 0.14, 0.12), Vector3(0, 3.92, 1.7), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "TowerRailE", Vector3(0.12, 0.14, 3.5), Vector3(1.7, 3.92, 0), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "TowerPostN", Vector3(0.12, 0.9, 0.12), Vector3(0, 3.72, -1.7), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "TowerPostE", Vector3(0.12, 0.9, 0.12), Vector3(1.7, 3.72, 0), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "TowerPostS", Vector3(0.12, 0.9, 0.12), Vector3(0, 3.72, 1.7), C_WOOD, Vector3.ZERO, false)
	# Roof on two poles.
	_add_box(root, "TowerRoof", Vector3(4.0, 0.16, 4.0), Vector3(0, 5.65, 0), C_ROOF_TEAL, Vector3(8, 0, 0), false)
	_add_box(root, "TowerRoofPoleA", Vector3(0.16, 2.4, 0.16), Vector3(-1.5, 4.6, -1.5), C_WOOD, Vector3.ZERO, false)
	_add_box(root, "TowerRoofPoleB", Vector3(0.16, 2.4, 0.16), Vector3(1.5, 4.6, 1.5), C_WOOD, Vector3.ZERO, false)
	# Ladder on the plaza-facing (west, local -X) side.
	for sz in [-1.0, 1.0]:
		_add_box(root, "LadderRail", Vector3(0.1, 3.55, 0.1), Vector3(-1.95, 1.78, 0.42 * sz), C_WOOD_LIGHT, Vector3.ZERO, false)
	for i in 9:
		_add_box(root, "LadderRung", Vector3(0.1, 0.08, 0.94), Vector3(-1.95, 0.35 + i * 0.38, 0), C_WOOD_LIGHT, Vector3.ZERO, false)
	_add_label(root, "SCOUT LADDER", Vector3(-2.9, 2.0, 0), 48, Color(0.74, 0.92, 0.86), true, 0.0038)

	var climb := ClimbPoint.new()
	climb.name = "ScoutLadderClimb"
	climb.position = Vector3(10.1, 0.05, 15.4)
	climb.top_point = Vector3(12.4, 3.26, 15.4)
	climb.climb_height = 3.2
	climb.face_yaw = -PI * 0.5
	add_child(climb)
	refs["climb"] = climb
	refs["climb_top"] = climb.top_point


# ----------------------------------------------------------------- trail

func _build_trail() -> void:
	# Trees and rocks along both sides of the trail.
	for i in 9:
		var z := 2.0 - i * 4.2
		for side in [-1.0, 1.0]:
			var x: float = side * (5.6 + _rng.randf_range(0.0, 7.5))
			if absf(x) < 5.0:
				x = side * 5.6
			_build_tree(Vector3(x, 0, z + _rng.randf_range(-1.4, 1.4)), _rng.randf_range(0.85, 1.25))
	for i in 8:
		var z := -2.0 - i * 4.3
		for side in [-1.0, 1.0]:
			var x: float = side * (5.4 + _rng.randf_range(0.4, 4.8))
			_build_rock(Vector3(x, 0, z + _rng.randf_range(-1.0, 1.0)), _rng.randf_range(0.7, 1.5))

	# Fallen log vault obstacle across the trail.
	var log_root := Node3D.new()
	log_root.name = "FallenLog"
	log_root.position = Vector3(0, 0.04, LOG_Z)
	add_child(log_root)
	_add_cyl(log_root, "LogTrunk", 0.62, 0.68, 13.0, Vector3(0, 0.62, 0), C_BARK, Vector3(0, 0, 90), false, 12)
	_add_static_box(log_root, Vector3(13.0, 1.28, 1.3), Vector3(0, 0.64, 0))
	for off in [-4.2, -1.8, 2.4, 4.8]:
		_add_cyl(log_root, "LogStub", 0.12, 0.28, 1.3, Vector3(off, 1.2, -0.3), C_BARK, Vector3(-25, 0, 28 * signf(off)), false, 7)
	for off in [-3.0, 0.2, 3.4]:
		_add_sphere(log_root, "LogMoss", 0.55, Vector3(off, 1.26, 0.05), C_MOSS, Vector3(0.9, 0.3, 0.72), false, Vector3.ZERO, Color(0, 0, 0), 0.0, 8)
	_add_label(log_root, "FALLEN LOG", Vector3(0, 2.15, 0), 48, Color(0.86, 0.94, 0.76), true, 0.0036)

	var vault := VaultPoint.new()
	vault.name = "FallenLogVault"
	vault.position = Vector3(0, 0.05, LOG_Z)
	vault.landing_offset = 2.5
	vault.vault_height = 1.55
	add_child(vault)
	refs["vault"] = vault

	# Trail lanterns.
	for z in [-3.0, -11.0, -27.0, -33.5]:
		var side := -1.0 if int(absf(z)) % 2 == 1 else 1.0
		var lx := side * 2.9
		_add_box(self, "TrailPost", Vector3(0.14, 2.1, 0.14), Vector3(lx, 1.05, z), C_WOOD, Vector3.ZERO, false)
		_add_box(self, "TrailLantern", Vector3(0.28, 0.34, 0.28), Vector3(lx, 2.22, z), C_AMBER, Vector3.ZERO, false, C_AMBER, 2.3)
		_add_box(self, "TrailLanternCap", Vector3(0.4, 0.08, 0.4), Vector3(lx, 2.44, z), C_WOOD, Vector3.ZERO, false)

	# Glowing flora along the trail edges.
	for data in [[-3.6, -6.0, 0], [3.8, -14.0, 1], [-4.4, -23.0, 0], [4.1, -29.5, 1], [-3.8, -31.5, 0]]:
		_build_mushroom_cluster(Vector3(data[0], 0, data[1]), data[2] == 0)

	# Mossfang Glade entrance arch.
	var arch := Node3D.new()
	arch.name = "GladeArch"
	arch.position = Vector3(0, 0, -36.5)
	add_child(arch)
	_add_box(arch, "ArchPillarL", Vector3(0.95, 4.3, 0.95), Vector3(-3.5, 2.15, 0), C_STONE, Vector3.ZERO, true)
	_add_box(arch, "ArchPillarR", Vector3(0.95, 4.3, 0.95), Vector3(3.5, 2.15, 0), C_STONE, Vector3.ZERO, true)
	_add_box(arch, "ArchLintel", Vector3(8.6, 0.82, 1.1), Vector3(0, 4.55, 0), C_STONE_DARK, Vector3.ZERO, false)
	_add_sphere(arch, "ArchMossL", 0.7, Vector3(-3.2, 4.95, 0.1), C_MOSS, Vector3(1.3, 0.45, 1.0), false, Vector3.ZERO, Color(0, 0, 0), 0.0, 8)
	_add_sphere(arch, "ArchMossR", 0.6, Vector3(1.8, 5.0, -0.1), C_MOSS, Vector3(1.4, 0.4, 0.9), false, Vector3.ZERO, Color(0, 0, 0), 0.0, 8)
	_add_box(arch, "ArchRuneL", Vector3(0.16, 1.9, 0.08), Vector3(-3.5, 2.2, 0.5), C_TEAL, Vector3.ZERO, false, C_TEAL, 2.2)
	_add_box(arch, "ArchRuneR", Vector3(0.16, 1.9, 0.08), Vector3(3.5, 2.2, 0.5), C_TEAL, Vector3.ZERO, false, C_TEAL, 2.2)
	_add_label(arch, "MOSSFANG GLADE", Vector3(0, 5.55, 0), 78, Color(0.62, 0.95, 0.84), true, 0.0048)


func _build_tree(pos: Vector3, size_mul: float = 1.0) -> void:
	var root := Node3D.new()
	root.name = _next_name("Tree")
	root.position = pos
	add_child(root)
	var h := 4.4 * size_mul
	_add_cyl(root, "Trunk", 0.26 * size_mul, 0.42 * size_mul, h, Vector3(0, h * 0.5, 0), C_BARK, Vector3.ZERO, true, 8)
	var leaf_colors := [C_LEAF_A, C_LEAF_B, C_LEAF_C]
	var base_col: Color = leaf_colors[_rng.randi() % 3]
	var top_y := h
	_add_sphere(root, "CrownA", 1.85 * size_mul, Vector3(0, top_y + 0.5 * size_mul, 0), base_col, Vector3(1.15, 1.0, 1.15), false, Vector3(0, _rng.randf_range(0, 180), 0))
	_add_sphere(root, "CrownB", 1.35 * size_mul, Vector3(0.95 * size_mul, top_y - 0.35 * size_mul, 0.35 * size_mul), base_col.lightened(0.08), Vector3(1.0, 0.86, 1.0), false, Vector3(0, _rng.randf_range(0, 180), 0))
	_add_sphere(root, "CrownC", 1.2 * size_mul, Vector3(-0.85 * size_mul, top_y - 0.2 * size_mul, -0.4 * size_mul), base_col.darkened(0.08), Vector3(1.0, 0.9, 1.0), false, Vector3(0, _rng.randf_range(0, 180), 0))


func _build_rock(pos: Vector3, size_mul: float = 1.0) -> void:
	var col := C_STONE.lerp(C_MOSS, _rng.randf_range(0.0, 0.35))
	_add_sphere(self, "Rock", 0.9 * size_mul, pos + Vector3(0, 0.48 * size_mul, 0), col, Vector3(_rng.randf_range(0.9, 1.4), _rng.randf_range(0.7, 1.05), _rng.randf_range(0.9, 1.35)) * size_mul, true, Vector3(0, _rng.randf_range(0, 180), _rng.randf_range(-8, 8)), Color(0, 0, 0), 0.0, 8)


func _build_mushroom_cluster(pos: Vector3, teal: bool = true) -> void:
	var cap_col := Color(0.35, 0.92, 0.80) if teal else Color(1.0, 0.72, 0.32)
	var root := Node3D.new()
	root.name = _next_name("Shrooms")
	root.position = pos
	add_child(root)
	for i in 3:
		var a := TAU * float(i) / 3.0 + _rng.randf_range(0.0, 0.8)
		var off := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.25, 0.55)
		var h := _rng.randf_range(0.32, 0.72) if i == 0 else _rng.randf_range(0.2, 0.42)
		_add_cyl(root, "ShroomStem", 0.05, 0.07, h, off + Vector3(0, h * 0.5, 0), C_IVORY, Vector3.ZERO, false, 6)
		_add_sphere(root, "ShroomCap", 0.2, off + Vector3(0, h + 0.05, 0), cap_col, Vector3(1.0, 0.55, 1.0), false, Vector3.ZERO, cap_col, 1.8, 8)


# ----------------------------------------------------------------- glade

func _build_glade() -> void:
	# Ring of boulders with a wide entrance gap toward the trail (north, +Z).
	var ring_count := 26
	for i in ring_count:
		var a := TAU * float(i) / float(ring_count)
		if absf(angle_difference(a, PI * 0.5)) < deg_to_rad(19.0):
			continue
		var r := ARENA_RADIUS + _rng.randf_range(-0.8, 1.3)
		var p := GLADE_CENTER + Vector3(cos(a) * r, 0, sin(a) * r)
		var sx := _rng.randf_range(4.6, 6.2)
		var sy := _rng.randf_range(4.4, 7.6)
		var sz := _rng.randf_range(4.6, 6.2)
		var col := C_STONE.lerp(C_MOSS, _rng.randf_range(0.0, 0.35)).darkened(_rng.randf_range(0.0, 0.12))
		_add_sphere(self, "CliffBoulder", 1.0, p + Vector3(0, sy * 0.32, 0), col, Vector3(sx, sy, sz), true, Vector3(0, _rng.randf_range(0, 180), _rng.randf_range(-5, 5)), Color(0, 0, 0), 0.0, 9)

	# Backdrop cliffs and trees outside the arena ring.
	for i in 18:
		var a := TAU * float(i) / 18.0 + 0.15
		var r := 37.5 + _rng.randf_range(0.0, 3.0)
		var p := GLADE_CENTER + Vector3(cos(a) * r, 0, sin(a) * r)
		if absf(p.x) > 36.0 or p.z < -98.0:
			continue
		if absf(angle_difference(a, PI * 0.5)) < deg_to_rad(20.0):
			continue
		if i % 3 == 0:
			_build_tree(p, _rng.randf_range(1.15, 1.55))
		else:
			var sx2 := _rng.randf_range(5.0, 7.5)
			var sy2 := _rng.randf_range(6.5, 11.0)
			_add_sphere(self, "BackCliff", 1.0, p + Vector3(0, sy2 * 0.32, 0), C_STONE_DARK.lerp(C_MOSS, 0.18), Vector3(sx2, sy2, sx2), false, Vector3.ZERO, Color(0, 0, 0), 0.0, 8)

	# Interior arena landmarks (kept clear of the fight lane through the middle).
	_build_standing_stones(Vector3(-10.5, 0, -73.5))
	_build_den(Vector3(14.0, 0, -84.0))
	_build_pond(Vector3(13.2, 0.035, -55.5))

	for data in [[-17.0, -58.0, 0], [18.2, -61.0, 1], [-14.5, -77.5, 0], [-5.0, -86.0, 1], [6.0, -87.5, 0], [-22.0, -69.0, 1], [21.0, -72.0, 0], [-8.0, -51.0, 1], [8.3, -43.5, 0], [20.0, -86.0, 1]]:
		_build_mushroom_cluster(Vector3(data[0], 0, data[1]), data[2] == 0)
	for data in [[-22.0, -63.0], [-18.0, -82.0], [22.0, -52.0], [24.0, -80.0], [-25.0, -74.0], [6.5, -90.0], [-12.0, -50.0]]:
		_build_tree(Vector3(data[0], 0, data[1]), _rng.randf_range(0.9, 1.25))
	for data in [[-16.0, -67.0], [17.5, -79.0], [-21.5, -56.0], [22.5, -67.0], [-9.0, -84.0], [3.0, -91.0], [8.0, -85.5]]:
		_build_rock(Vector3(data[0], 0, data[1]), _rng.randf_range(0.9, 1.6))

	# Faint green glow over the glade heart.
	var glow := OmniLight3D.new()
	glow.name = "GladeGlow"
	glow.light_color = Color(0.52, 0.9, 0.74)
	glow.light_energy = 0.7
	glow.omni_range = 18.0
	glow.position = GLADE_CENTER + Vector3(0, 5.0, 0)
	glow.shadow_enabled = false
	add_child(glow)


func _build_standing_stones(center: Vector3) -> void:
	var root := Node3D.new()
	root.name = "AncientStones"
	root.position = center
	add_child(root)
	var placements := [
		[Vector3(0, 0, 0), 0.0, 0.0, 4.4],
		[Vector3(3.6, 0, 1.2), 75.0, 9.0, 3.5],
		[Vector3(-3.3, 0, 1.6), -60.0, -7.0, 3.1],
		[Vector3(1.2, 0, 4.3), 15.0, 5.0, 2.6],
		[Vector3(-1.8, 0, -3.6), 40.0, -4.0, 2.4]
	]
	for item in placements:
		var p: Vector3 = item[0]
		var yaw: float = item[1]
		var tilt: float = item[2]
		var h: float = item[3]
		_add_box(root, "StandingStone", Vector3(1.35, h, 0.8), p + Vector3(0, h * 0.5, 0), C_STONE.lerp(C_MOSS, 0.15), Vector3(tilt, yaw, 0), true)
		_add_box(root, "StoneRune", Vector3(0.22, h * 0.55, 0.08), p + Vector3(0, h * 0.55, 0), C_TEAL, Vector3(tilt, yaw, 0), false, C_TEAL, 2.0)
		_add_sphere(root, "StoneMossCap", 0.62, p + Vector3(0, h + 0.05, 0), C_MOSS, Vector3(1.0, 0.35, 0.8), false, Vector3(0, yaw, 0), Color(0, 0, 0), 0.0, 8)


func _build_den(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "BrambletuskDen"
	root.position = pos
	add_child(root)
	_add_cyl(root, "DenFloor", 5.2, 5.2, 0.05, Vector3(0, 0.03, 0), Color(0.15, 0.18, 0.14), Vector3.ZERO, false, 20)
	_add_sphere(root, "DenRockL", 1.0, Vector3(-3.6, 2.0, 0.4), C_STONE_DARK.lerp(C_MOSS, 0.2), Vector3(2.4, 4.2, 2.9), true, Vector3(0, 20, 6), Color(0, 0, 0), 0.0, 9)
	_add_sphere(root, "DenRockR", 1.0, Vector3(3.7, 2.1, 0.3), C_STONE_DARK.lerp(C_MOSS, 0.26), Vector3(2.5, 4.4, 3.0), true, Vector3(0, -25, -5), Color(0, 0, 0), 0.0, 9)
	_add_sphere(root, "DenBackRock", 1.0, Vector3(0.2, 2.4, -3.0), Color(0.12, 0.15, 0.13), Vector3(3.6, 4.8, 2.0), true, Vector3.ZERO, Color(0, 0, 0), 0.0, 9)
	_add_box(root, "DenRoofSlab", Vector3(8.2, 0.85, 4.4), Vector3(0, 5.0, -0.4), C_STONE, Vector3(-7, 4, 2), true)
	_add_cyl(root, "DenCrystalA", 0.03, 0.3, 1.8, Vector3(-1.4, 0.85, -1.8), C_AMBER, Vector3(12, 0, -18), false, 6, C_AMBER, 2.6)
	_add_cyl(root, "DenCrystalB", 0.03, 0.22, 1.2, Vector3(1.1, 0.6, -2.0), C_AMBER, Vector3(-8, 0, 22), false, 6, C_AMBER, 2.4)
	_add_cyl(root, "DenCrystalC", 0.02, 0.16, 0.9, Vector3(2.2, 0.45, -1.5), C_TEAL, Vector3(10, 0, 10), false, 6, C_TEAL, 2.0)


func _build_pond(center: Vector3) -> void:
	var root := Node3D.new()
	root.name = "GladePond"
	root.position = center
	add_child(root)
	_add_cyl(root, "Water", 5.2, 5.2, 0.04, Vector3.ZERO, C_WATER, Vector3.ZERO, false, 24, Color(0.08, 0.24, 0.26), 0.35, 0.1, 0.25)
	_add_cyl(root, "WaterShine", 3.3, 3.3, 0.045, Vector3(0.5, 0.005, -0.4), Color(0.22, 0.5, 0.52), Vector3.ZERO, false, 20, Color(0.2, 0.46, 0.48), 0.45, 0.1, 0.2)
	for i in 10:
		var a := TAU * float(i) / 10.0 + 0.3
		var r := 4.6 + _rng.randf_range(0.0, 0.8)
		var base := Vector3(cos(a) * r, 0.0, sin(a) * r)
		_add_cyl(root, "Reed", 0.015, 0.06, _rng.randf_range(0.9, 1.6), base + Vector3(0, 0.6, 0), Color(0.28, 0.46, 0.25), Vector3(_rng.randf_range(-8, 8), 0, _rng.randf_range(-8, 8)), false, 5)
		_add_cyl(root, "ReedHead", 0.02, 0.07, 0.34, base + Vector3(0, 1.38, 0), Color(0.42, 0.3, 0.18), Vector3.ZERO, false, 5)


# ------------------------------------------------------------ runtime spawns

func spawn_severed_tail(pos: Vector3) -> CarvePoint:
	var cp := CarvePoint.new()
	cp.name = "SeveredTail"
	cp.display_name = "severed tail"
	cp.table = ["gladebone_shard"]
	cp.remaining = 1
	var p := Vector3(clampf(pos.x, -34.0, 34.0), 0.05, clampf(pos.z, -95.0, 30.0))
	cp.position = p
	add_child(cp)

	var root := Node3D.new()
	root.name = "TailVisual"
	root.rotation_degrees = Vector3(0, _rng.randf_range(0, 360), 0)
	cp.add_child(root)
	_add_sphere(root, "TailChunkA", 0.42, Vector3(0, 0.35, 0.0), Color(0.26, 0.32, 0.20), Vector3(1.0, 0.8, 1.2), false, Vector3.ZERO, Color(0, 0, 0), 0.0, 8)
	_add_sphere(root, "TailChunkB", 0.32, Vector3(0.5, 0.26, 0.45), Color(0.30, 0.38, 0.22), Vector3(1.0, 0.8, 1.1), false, Vector3.ZERO, Color(0, 0, 0), 0.0, 8)
	_add_cyl(root, "TailTuft", 0.02, 0.24, 0.85, Vector3(-0.25, 0.45, -0.65), C_AMBER, Vector3(-72, 0, 22), false, 7, C_AMBER, 0.9)
	_add_label(root, "SEVERED TAIL", Vector3(0, 1.35, 0), 40, Color(1.0, 0.78, 0.42), true, 0.0035)
	_add_blob_shadow(root, Vector3(0, 0.03, 0), 0.9, 0.25)
	return cp
