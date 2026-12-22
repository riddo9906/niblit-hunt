extends Node3D
class_name BrambletuskRig
## Brambletusk visual rig: a real Skeleton3D with 19 bones, one skinned
## ArrayMesh built from Godot primitive pieces, an AnimationPlayer with attack,
## locomotion, stagger, trapped and death clips, and bone-attached hit zones.

const HIDE_DARK := Color(0.17, 0.22, 0.14)
const HIDE := Color(0.25, 0.31, 0.19)
const HIDE_LIGHT := Color(0.32, 0.39, 0.24)
const SNOUT := Color(0.36, 0.31, 0.25)
const ARMOR := Color(0.33, 0.37, 0.35)
const MOSS := Color(0.43, 0.58, 0.27)
const MOSS_DARK := Color(0.28, 0.42, 0.20)
const IVORY := Color(0.93, 0.88, 0.72)
const AMBER := Color(1.0, 0.72, 0.32)
const AMBER_DEEP := Color(1.0, 0.46, 0.15)
const CLAW := Color(0.82, 0.78, 0.62)

# Bone name -> [parent name or "", global rest position in rig space].
const BONE_DEFS := [
	["hips", "", Vector3(0.0, 1.45, 0.55)],
	["spine", "hips", Vector3(0.0, 1.72, -0.05)],
	["chest", "spine", Vector3(0.0, 1.88, -0.72)],
	["neck", "chest", Vector3(0.0, 2.05, -1.42)],
	["head", "neck", Vector3(0.0, 2.10, -2.22)],
	["jaw", "head", Vector3(0.0, 1.84, -2.50)],
	["crest", "head", Vector3(0.0, 2.55, -1.95)],
	["leg_fl_upper", "chest", Vector3(-0.82, 1.28, -1.02)],
	["leg_fl_lower", "leg_fl_upper", Vector3(-0.90, 0.64, -0.96)],
	["leg_fr_upper", "chest", Vector3(0.82, 1.28, -1.02)],
	["leg_fr_lower", "leg_fr_upper", Vector3(0.90, 0.64, -0.96)],
	["leg_bl_upper", "hips", Vector3(-0.78, 1.22, 1.15)],
	["leg_bl_lower", "leg_bl_upper", Vector3(-0.88, 0.62, 1.10)],
	["leg_br_upper", "hips", Vector3(0.78, 1.22, 1.15)],
	["leg_br_lower", "leg_br_upper", Vector3(0.88, 0.62, 1.10)],
	["tail1", "hips", Vector3(0.0, 1.52, 1.48)],
	["tail2", "tail1", Vector3(0.0, 1.36, 2.05)],
	["tail3", "tail2", Vector3(0.0, 1.10, 2.60)],
	["tail4", "tail3", Vector3(0.0, 0.80, 3.12)]
]

var skeleton: Skeleton3D
var mesh_instance: MeshInstance3D
var anim_player: AnimationPlayer
var _lib: AnimationLibrary
var _mesh: ArrayMesh
var _mats: Dictionary = {}
var _eye_mat: StandardMaterial3D
var _crest_mat: StandardMaterial3D
var monster_id := "brambletusk"
var _current_anim := ""
var _current_speed := 1.0
var _frozen := false
var soft_skin_active := false
var soft_source_parts := 0

var _zones: Array = []
var _tail_zones: Array = []
## Parallel to _zones: the bone attachment and the offset, cached once at setup.
var _zone_att: Array = []
var _zone_off: Array = []
var _bone_idx: Dictionary = {}
var _bone_parents: Dictionary = {}

const SOFT_BLEND_RADIUS := {
	"hips": 0.55, "spine": 0.55, "chest": 0.60, "neck": 0.40, "head": 0.38, "jaw": 0.26, "crest": 0.22,
	"leg_fl_upper": 0.48, "leg_fl_lower": 0.32, "leg_fr_upper": 0.48, "leg_fr_lower": 0.32,
	"leg_bl_upper": 0.48, "leg_bl_lower": 0.32, "leg_br_upper": 0.48, "leg_br_lower": 0.32,
	"tail1": 0.34, "tail2": 0.28, "tail3": 0.24, "tail4": 0.20
}


func _ready() -> void:
	if monster_id != "brambletusk":
		# Use a distinct palette for other monsters.
		pass
	_build()
	if monster_id == "brambletusk":
		_attach_glb_visual()


const GLB_BONE_MAP := {
	"BrambleHips": "hips",
	"BrambleSpine": "spine",
	"BrambleChest": "chest",
	"BrambleNeck": "neck",
	"BrambleHead": "head",
	"BrambleJaw": "jaw",
	"BrambleCrest": "crest",
	"BrambleLegFLUpper": "leg_fl_upper",
	"BrambleLegFLLower": "leg_fl_lower",
	"BrambleLegFRUpper": "leg_fr_upper",
	"BrambleLegFRLower": "leg_fr_lower",
	"BrambleLegBLUpper": "leg_bl_upper",
	"BrambleLegBLLower": "leg_bl_lower",
	"BrambleLegBRUpper": "leg_br_upper",
	"BrambleLegBRLower": "leg_br_lower",
	"BrambleTail1": "tail1",
	"BrambleTail2": "tail2",
	"BrambleTail3": "tail3",
	"BrambleTail4": "tail4"
}


func _attach_glb_visual() -> void:
	var res = load("res://assets/characters/brambletusk.glb")
	if res == null:
		return
	var inst = res.instantiate()
	var groups: Dictionary = {}
	var source_parts := 0
	for child in inst.get_children():
		if not (child is Node3D):
			continue
		var nm := String(child.name)
		if not GLB_BONE_MAP.has(nm):
			continue
		var clone: Node3D = child.duplicate()
		clone.position = Vector3.ZERO
		clone.rotation = Vector3.ZERO
		clone.scale = Vector3.ONE
		_tune_glb_meshes(clone)
		var bone_name: String = String(GLB_BONE_MAP[nm])
		for smi in _collect_meshes(clone):
			var mm: Mesh = smi.mesh
			if mm == null:
				continue
			var xform := _relative_xform(smi, clone)
			for si in mm.get_surface_count():
				var arr := mm.surface_get_arrays(si)
				if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
					continue
				var mat: Material = smi.get_surface_override_material(si)
				if mat == null:
					mat = smi.get_active_material(si)
				if mat == null:
					continue
				var key := str(mat.get_instance_id())
				if not groups.has(key):
					groups[key] = {
						"material": mat,
						"verts": PackedVector3Array(),
						"norms": PackedVector3Array(),
						"tangents": PackedFloat32Array(),
						"uvs": PackedVector2Array(),
						"indices": PackedInt32Array(),
						"bones": PackedInt32Array(),
						"weights": PackedFloat32Array()
					}
				_append_soft_surface(groups[key], arr, xform, bone_name)
		source_parts += 1
		clone.free()
	inst.queue_free()
	if groups.is_empty() or mesh_instance == null:
		return
	var combined := ArrayMesh.new()
	for key in groups:
		var g: Dictionary = groups[key]
		var out: Array = []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = g.verts
		out[Mesh.ARRAY_NORMAL] = g.norms
		out[Mesh.ARRAY_TANGENT] = g.tangents
		out[Mesh.ARRAY_TEX_UV] = g.uvs
		out[Mesh.ARRAY_INDEX] = g.indices
		out[Mesh.ARRAY_BONES] = g.bones
		out[Mesh.ARRAY_WEIGHTS] = g.weights
		var si := combined.get_surface_count()
		combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		combined.surface_set_material(si, g.material)
	var skin := Skin.new()
	for i in skeleton.get_bone_count():
		skin.add_bind(i, skeleton.get_bone_global_rest(i).affine_inverse())
	mesh_instance.mesh = combined
	mesh_instance.skin = skin
	mesh_instance.skeleton = NodePath("../Skeleton3D")
	mesh_instance.visible = true
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	soft_skin_active = true
	soft_source_parts = source_parts
	mesh_instance.set_meta("soft_skin_active", true)


func _collect_meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for ch in node.get_children():
		out.append_array(_collect_meshes(ch))
	return out


func _relative_xform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _bone_parent_index(bone_name: String) -> int:
	var pname := String(_bone_parents.get(bone_name, ""))
	if pname == "" or not _bone_idx.has(pname):
		return -1
	return int(_bone_idx[pname])


func _append_soft_surface(g: Dictionary, arr: Array, xform: Transform3D, bone_name: String) -> void:
	var src_v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var src_n = arr[Mesh.ARRAY_NORMAL]
	var src_t = arr[Mesh.ARRAY_TANGENT]
	var src_uv = arr[Mesh.ARRAY_TEX_UV]
	var src_i = arr[Mesh.ARRAY_INDEX]
	var n := src_v.size()
	if n == 0:
		return
	var verts := PackedVector3Array()
	verts.resize(n)
	var norms := PackedVector3Array()
	norms.resize(n)
	var tangents := PackedFloat32Array()
	tangents.resize(n * 4)
	var uvs := PackedVector2Array()
	uvs.resize(n)
	var bones := PackedInt32Array()
	bones.resize(n * 4)
	var weights := PackedFloat32Array()
	weights.resize(n * 4)
	var child_idx: int = int(_bone_idx.get(bone_name, 0))
	var rest_xf: Transform3D = skeleton.get_bone_global_rest(child_idx) * xform
	var basis := rest_xf.basis
	var parent_idx := _bone_parent_index(bone_name)
	var radius := float(SOFT_BLEND_RADIUS.get(bone_name, 0.4))
	var joint: Vector3 = skeleton.get_bone_global_rest(child_idx).origin
	for i in n:
		var p: Vector3 = rest_xf * src_v[i]
		verts[i] = p
		norms[i] = (basis * src_n[i]).normalized() if src_n != null and i < src_n.size() else Vector3.UP
		if src_t != null and src_t.size() >= (i + 1) * 4:
			var tx := (basis * Vector3(src_t[i * 4], src_t[i * 4 + 1], src_t[i * 4 + 2])).normalized()
			tangents[i * 4] = tx.x
			tangents[i * 4 + 1] = tx.y
			tangents[i * 4 + 2] = tx.z
			tangents[i * 4 + 3] = src_t[i * 4 + 3]
		else:
			tangents[i * 4] = 1.0
			tangents[i * 4 + 3] = 1.0
		if src_uv != null and i < src_uv.size():
			uvs[i] = src_uv[i]
		var wp := 0.0
		if parent_idx >= 0:
			wp = clampf((1.0 - joint.distance_to(p) / radius) * 0.45, 0.0, 0.45)
		bones[i * 4] = child_idx
		weights[i * 4] = 1.0 - wp
		if wp > 0.001:
			bones[i * 4 + 1] = parent_idx
			weights[i * 4 + 1] = wp
	var offset: int = g.verts.size()
	if src_i != null and src_i.size() > 0:
		for j in src_i.size():
			g.indices.append(int(src_i[j]) + offset)
	else:
		for j in n:
			g.indices.append(offset + j)
	g.verts.append_array(verts)
	g.norms.append_array(norms)
	g.tangents.append_array(tangents)
	g.uvs.append_array(uvs)
	g.bones.append_array(bones)
	g.weights.append_array(weights)


func _tune_glb_meshes(root: Node) -> void:
	CharacterMaterials.upgrade_root(root)



func _build() -> void:
	_setup_skeleton()
	_build_mesh()
	_build_animations()


# ---------------------------------------------------------------- skeleton

func _setup_skeleton() -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	add_child(skeleton)
	var global_pos: Dictionary = {}
	for def in BONE_DEFS:
		var bone_name: String = def[0]
		var parent_name: String = def[1]
		var gpos: Vector3 = def[2]
		global_pos[bone_name] = gpos
		_bone_parents[bone_name] = parent_name
		var idx := skeleton.add_bone(bone_name)
		_bone_idx[bone_name] = idx
		var parent_idx := -1
		if parent_name != "":
			parent_idx = int(_bone_idx[parent_name])
			skeleton.set_bone_parent(idx, parent_idx)
		var local_pos: Vector3 = gpos if parent_idx < 0 else gpos - Vector3(global_pos[parent_name])
		skeleton.set_bone_rest(idx, Transform3D(Basis.IDENTITY, local_pos))
	skeleton.reset_bone_poses()


# ------------------------------------------------------------------- mesh

func _get_mat(color: Color, metallic: float = 0.0, roughness: float = 0.9, emission: Color = Color(0, 0, 0), energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%.2f" % [color.to_html(true), metallic, roughness, emission.to_html(true), energy]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission != Color(0, 0, 0) or energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	_mats[key] = m
	return m


func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE) -> Transform3D:
	var rad := Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	var basis := Basis.from_euler(rad) * Basis.from_scale(scale)
	return Transform3D(basis, pos)


func _sphere(radius: float = 1.0, segments: int = 12) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = segments
	m.rings = maxi(5, segments / 2)
	return m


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


func _cone(bottom_r: float, height: float, top_r: float = 0.01) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom_r
	m.top_radius = top_r
	m.height = height
	m.radial_segments = 8
	m.rings = 1
	return m


func _add_piece(bone_name: String, primitive: PrimitiveMesh, xform: Transform3D, color: Color, metallic: float = 0.0, roughness: float = 0.9, emission: Color = Color(0, 0, 0), energy: float = 0.0, special: String = "") -> void:
	if not _bone_idx.has(bone_name):
		return
	var bone: int = int(_bone_idx[bone_name])
	var arrays := primitive.get_mesh_arrays()
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var src_i = arrays[Mesh.ARRAY_INDEX]

	var n := src_v.size()
	var verts := PackedVector3Array()
	verts.resize(n)
	var norms := PackedVector3Array()
	norms.resize(n)
	var bones := PackedInt32Array()
	bones.resize(n * 4)
	var weights := PackedFloat32Array()
	weights.resize(n * 4)
	var b := xform.basis
	for i in n:
		verts[i] = xform.origin + b * src_v[i]
		if i < src_n.size():
			norms[i] = (b * src_n[i]).normalized()
		bones[i * 4] = bone
		bones[i * 4 + 1] = 0
		bones[i * 4 + 2] = 0
		bones[i * 4 + 3] = 0
		weights[i * 4] = 1.0
		weights[i * 4 + 1] = 0.0
		weights[i * 4 + 2] = 0.0
		weights[i * 4 + 3] = 0.0

	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = norms
	if src_i != null and src_i.size() > 0:
		out[Mesh.ARRAY_INDEX] = src_i
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights

	var mat: StandardMaterial3D
	if special == "eye":
		if _eye_mat == null:
			_eye_mat = StandardMaterial3D.new()
			_eye_mat.albedo_color = AMBER
			_eye_mat.roughness = 0.25
			_eye_mat.emission_enabled = true
			_eye_mat.emission = AMBER
			_eye_mat.emission_energy_multiplier = 3.2
		mat = _eye_mat
	elif special == "crest":
		if _crest_mat == null:
			_crest_mat = StandardMaterial3D.new()
			_crest_mat.albedo_color = AMBER
			_crest_mat.roughness = 0.35
			_crest_mat.emission_enabled = true
			_crest_mat.emission = AMBER
			_crest_mat.emission_energy_multiplier = 1.0
		mat = _crest_mat
	else:
		mat = _get_mat(color, metallic, roughness, emission, energy)

	var s_idx := _mesh.get_surface_count()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	_mesh.surface_set_material(s_idx, mat)


func _add_mirrored(bone_left: String, bone_right: String, primitive: PrimitiveMesh, pos: Vector3, rot_deg: Vector3, scale: Vector3, color: Color, metallic: float = 0.0, roughness: float = 0.9, special: String = "") -> void:
	# Mirror across X: position.x flips, Y/Z rotation flips sign, Z rotation flips.
	_add_piece(bone_left, primitive, _xf(Vector3(-pos.x, pos.y, pos.z), Vector3(rot_deg.x, -rot_deg.y, rot_deg.z), scale), color, metallic, roughness, Color(0, 0, 0), 0.0, special)
	_add_piece(bone_right, primitive, _xf(pos, rot_deg, scale), color, metallic, roughness, Color(0, 0, 0), 0.0, special)
	# Note: for symmetric pieces this gives a left/right mirror about the centre line.


func _build_mesh() -> void:
	_mesh = ArrayMesh.new()
	var unit := _sphere(0.5, 14)

	# Torso, hump, haunches.
	_add_piece("spine", _sphere(1.0, 16), _xf(Vector3(0, 1.82, 0.12), Vector3.ZERO, Vector3(1.12, 0.95, 1.85)), HIDE)
	_add_piece("chest", _sphere(1.0, 14), _xf(Vector3(0, 2.02, -0.78), Vector3(-8, 0, 0), Vector3(1.12, 1.02, 1.12)), HIDE_LIGHT)
	_add_piece("hips", _sphere(1.0, 14), _xf(Vector3(0, 1.58, 1.02), Vector3.ZERO, Vector3(1.05, 0.92, 0.98)), HIDE)
	_add_piece("spine", _sphere(1.0, 12), _xf(Vector3(0, 1.55, 0.25), Vector3.ZERO, Vector3(0.92, 0.6, 1.4)), HIDE_DARK)
	# Armoured shoulder plates.
	_add_mirrored("chest", "chest", _sphere(1.0, 10), Vector3(0.78, 2.15, -0.88), Vector3(0, 12, 22), Vector3(0.62, 0.9, 0.86), ARMOR, 0.15, 0.8)
	_add_mirrored("chest", "chest", _sphere(1.0, 10), Vector3(0.88, 1.55, -1.0), Vector3(0, 0, 12), Vector3(0.42, 0.7, 0.62), HIDE_DARK)
	_add_mirrored("hips", "hips", _sphere(1.0, 10), Vector3(0.72, 1.9, 1.05), Vector3(0, 0, -16), Vector3(0.52, 0.68, 0.82), ARMOR, 0.1, 0.85)

	# Moss blanket over the back.
	_add_piece("spine", _sphere(1.0, 12), _xf(Vector3(0.28, 2.66, 0.25), Vector3(0, 0, 4), Vector3(0.92, 0.26, 1.0)), MOSS)
	_add_piece("chest", _sphere(1.0, 12), _xf(Vector3(-0.36, 2.63, -0.72), Vector3(-6, 0, -5), Vector3(0.78, 0.25, 0.85)), MOSS_DARK)
	_add_piece("spine", _sphere(1.0, 10), _xf(Vector3(-0.52, 2.42, 0.85), Vector3(0, 0, -12), Vector3(0.52, 0.22, 0.7)), MOSS)
	_add_piece("hips", _sphere(1.0, 10), _xf(Vector3(0.24, 2.28, 1.42), Vector3(8, 0, 0), Vector3(0.68, 0.24, 0.62)), MOSS_DARK)
	# Amber buds growing out of the moss.
	for bud in [[Vector3(-0.58, 2.82, 0.2), 0.2, 0.42, 18], [Vector3(0.34, 2.86, -0.42), 0.15, 0.34, -16], [Vector3(0.12, 2.97, -0.86), 0.13, 0.3, 8], [Vector3(-0.2, 2.62, 1.25), 0.14, 0.32, -24]]:
		_add_piece("spine" if bud[0].z < 0.9 else "hips", _cone(bud[1], bud[2]), _xf(bud[0], Vector3(0, 0, bud[3])), AMBER_DEEP, 0.0, 0.5, AMBER_DEEP, 0.9)

	# Neck and head.
	_add_piece("neck", _sphere(1.0, 12), _xf(Vector3(0, 2.06, -1.45), Vector3.ZERO, Vector3(0.82, 0.82, 0.95)), HIDE_LIGHT)
	_add_piece("head", _sphere(1.0, 14), _xf(Vector3(0, 2.1, -2.28), Vector3.ZERO, Vector3(0.76, 0.74, 0.9)), HIDE_DARK)
	_add_piece("head", _sphere(1.0, 12), _xf(Vector3(0, 1.99, -2.93), Vector3(4, 0, 0), Vector3(0.54, 0.42, 0.68)), SNOUT)
	_add_piece("head", _sphere(1.0, 10), _xf(Vector3(0, 2.03, -3.47), Vector3.ZERO, Vector3(0.28, 0.22, 0.16)), Color(0.12, 0.11, 0.1))
	# Brow ridge.
	_add_mirrored("head", "head", _box(Vector3(1.0, 1.0, 1.0)), Vector3(0.44, 2.38, -2.72), Vector3(-12, 0, 18), Vector3(0.26, 0.12, 0.34), HIDE_DARK)
	# Ears.
	_add_mirrored("head", "head", _cone(0.22, 0.68), Vector3(0.56, 2.62, -2.0), Vector3(-14, 0, -38), Vector3(0.6, 1.0, 1.0), HIDE)
	# Eyes.
	_add_piece("head", _sphere(0.105, 10), _xf(Vector3(-0.47, 2.24, -2.82)), AMBER, 0.0, 0.25, Color(0, 0, 0), 0.0, "eye")
	_add_piece("head", _sphere(0.105, 10), _xf(Vector3(0.47, 2.24, -2.82)), AMBER, 0.0, 0.25, Color(0, 0, 0), 0.0, "eye")
	# Big forward-curving tusks from the upper jaw.
	_add_mirrored("head", "head", _cone(0.17, 1.15, 0.025), Vector3(0.5, 2.12, -3.22), Vector3(-62, 0, -18), Vector3(1.0, 1.0, 1.0), IVORY, 0.05, 0.5)
	_add_mirrored("head", "head", _cone(0.10, 0.52, 0.02), Vector3(0.78, 2.34, -3.18), Vector3(-80, 0, -44), Vector3.ONE, IVORY, 0.05, 0.5)
	# Lower jaw.
	_add_piece("jaw", _box(Vector3(0.68, 0.26, 0.9)), _xf(Vector3(0, 1.68, -2.74), Vector3(6, 0, 0)), HIDE_DARK)
	_add_piece("jaw", _sphere(0.4, 10), _xf(Vector3(0, 1.66, -3.08), Vector3(6, 0, 0), Vector3(1.0, 0.55, 0.85)), SNOUT.darkened(0.12))
	_add_mirrored("jaw", "jaw", _cone(0.07, 0.3, 0.015), Vector3(0.25, 1.8, -3.28), Vector3(-18, 0, 0), Vector3.ONE, IVORY, 0.0, 0.6)

	# Amber crest fins on the crown.
	for fin in [[Vector3(0, 2.96, -2.28), Vector3(24, 0, 0), 0.34, 0.95], [Vector3(0, 3.04, -1.84), Vector3(20, 0, 0), 0.38, 1.12], [Vector3(0, 2.92, -1.38), Vector3(24, 0, 0), 0.3, 0.9], [Vector3(0, 2.7, -1.02), Vector3(28, 0, 0), 0.22, 0.66]]:
		_add_piece("crest", _cone(fin[2], fin[3]), _xf(fin[0], fin[1], Vector3(0.32, 1.0, 1.0)), AMBER, 0.0, 0.3, Color(0, 0, 0), 0.0, "crest")
	_add_piece("crest", _cone(0.22, 0.62), _xf(Vector3(-0.3, 2.74, -1.82), Vector3(22, 0, -24), Vector3(0.35, 1.0, 1.0)), AMBER, 0.0, 0.3, Color(0, 0, 0), 0.0, "crest")
	_add_piece("crest", _cone(0.22, 0.62), _xf(Vector3(0.3, 2.74, -1.82), Vector3(22, 0, 24), Vector3(0.35, 1.0, 1.0)), AMBER, 0.0, 0.3, Color(0, 0, 0), 0.0, "crest")

	# Four legs: upper capsule, lower capsule, foot, claws.
	var legs := [
		["leg_fl_upper", "leg_fl_lower", Vector3(-0.88, 0.98, -1.0), Vector3(-0.9, 0.37, -0.96), Vector3(-0.9, 0.15, -1.08)],
		["leg_fr_upper", "leg_fr_lower", Vector3(0.88, 0.98, -1.0), Vector3(0.9, 0.37, -0.96), Vector3(0.9, 0.15, -1.08)],
		["leg_bl_upper", "leg_bl_lower", Vector3(-0.86, 0.93, 1.18), Vector3(-0.88, 0.34, 1.13), Vector3(-0.88, 0.15, 1.02)],
		["leg_br_upper", "leg_br_lower", Vector3(0.86, 0.93, 1.18), Vector3(0.88, 0.34, 1.13), Vector3(0.88, 0.15, 1.02)]
	]
	for leg in legs:
		var bu: String = leg[0]
		var bl: String = leg[1]
		var pu: Vector3 = leg[2]
		var pl: Vector3 = leg[3]
		var pf: Vector3 = leg[4]
		_add_piece(bu, _capsule(0.37, 1.18), _xf(pu, Vector3.ZERO, Vector3(1.0, 1.0, 1.08)), HIDE_DARK)
		_add_piece(bl, _capsule(0.25, 0.86), _xf(pl, Vector3.ZERO, Vector3.ONE), HIDE)
		_add_piece(bl, _sphere(0.5, 10), _xf(pf, Vector3.ZERO, Vector3(0.72, 0.36, 0.95)), HIDE_DARK)
		# Armour knee band.
		_add_piece(bl, _sphere(0.5, 8), _xf(pl + Vector3(0, 0.34, -0.08), Vector3.ZERO, Vector3(0.62, 0.22, 0.66)), ARMOR, 0.15, 0.8)
		for ci in 3:
			var cx: float = (ci - 1) * 0.2
			_add_piece(bl, _cone(0.075, 0.3, 0.01), _xf(pf + Vector3(cx, -0.02, -0.4), Vector3(-98, 0, 0)), CLAW, 0.0, 0.5)

	# Tail segments and glowing tuft.
	_add_piece("tail1", _sphere(1.0, 12), _xf(Vector3(0, 1.47, 1.86), Vector3.ZERO, Vector3(0.98, 0.94, 1.42)), HIDE)
	_add_piece("tail2", _sphere(1.0, 12), _xf(Vector3(0, 1.27, 2.43), Vector3.ZERO, Vector3(0.82, 0.8, 1.32)), HIDE_LIGHT)
	_add_piece("tail3", _sphere(1.0, 12), _xf(Vector3(0, 1.0, 2.96), Vector3.ZERO, Vector3(0.68, 0.66, 1.2)), HIDE)
	_add_piece("tail4", _sphere(1.0, 10), _xf(Vector3(0, 0.72, 3.44), Vector3.ZERO, Vector3(0.53, 0.5, 1.06)), HIDE_DARK)
	_add_piece("tail4", _cone(0.25, 0.85), _xf(Vector3(0, 0.72, 3.99), Vector3(86, 0, 0), Vector3(1.0, 1.0, 1.0)), AMBER_DEEP, 0.0, 0.4, AMBER_DEEP, 1.3)
	_add_piece("tail1", _sphere(1.0, 8), _xf(Vector3(0.1, 1.86, 1.86), Vector3.ZERO, Vector3(0.42, 0.2, 0.7)), MOSS)
	_add_piece("tail2", _sphere(1.0, 8), _xf(Vector3(-0.1, 1.62, 2.4), Vector3.ZERO, Vector3(0.36, 0.18, 0.62)), MOSS_DARK)
	_add_piece("tail3", _sphere(1.0, 8), _xf(Vector3(0.08, 1.3, 2.92), Vector3.ZERO, Vector3(0.28, 0.16, 0.56)), MOSS)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "BrambletuskMesh"
	mesh_instance.mesh = _mesh
	var skin := Skin.new()
	for i in skeleton.get_bone_count():
		skin.add_bind(i, skeleton.get_bone_global_rest(i).affine_inverse())
	mesh_instance.skin = skin
	mesh_instance.skeleton = NodePath("../Skeleton3D")
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)


# -------------------------------------------------------------- animations

func _quat(euler_deg: Vector3) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z)))


func _add_clip(clip_name: String, length: float, loop: bool, tracks: Dictionary) -> void:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for bone_name in tracks:
		if not _bone_idx.has(bone_name):
			continue
		var keys: Array = tracks[bone_name]
		var t_idx := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t_idx, NodePath("Skeleton3D:" + String(bone_name)))
		a.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_CUBIC)
		for key in keys:
			a.rotation_track_insert_key(t_idx, float(key[0]), _quat(key[1]))
	_lib.add_animation(clip_name, a)


func _add_scale_tracks(anim_name: String, scales: Dictionary) -> void:
	if not _lib.has_animation(anim_name):
		return
	var a: Animation = _lib.get_animation(anim_name)
	for bone_name in scales:
		if not _bone_idx.has(bone_name):
			continue
		var t_idx := a.add_track(Animation.TYPE_SCALE_3D)
		a.track_set_path(t_idx, NodePath("Skeleton3D:" + String(bone_name)))
		a.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_CUBIC)
		for key in scales[bone_name]:
			a.scale_track_insert_key(t_idx, float(key[0]), key[1])


func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)
	anim_player.root_node = NodePath("..")
	_lib = AnimationLibrary.new()
	anim_player.add_animation_library("monster", _lib)

	# idle
	_add_clip("idle", 2.4, true, {
		"spine": [[0.0, Vector3(0, 0, 0)], [1.2, Vector3(1.5, 1, 0)], [2.4, Vector3(0, 0, 0)]],
		"chest": [[0.0, Vector3(0, 0, 0)], [0.9, Vector3(-2, 0, 1)], [1.8, Vector3(1.5, 0, -1)], [2.4, Vector3(0, 0, 0)]],
		"neck": [[0.0, Vector3(1, 0, 0)], [1.2, Vector3(-2, 2, 0)], [2.4, Vector3(1, 0, 0)]],
		"head": [[0.0, Vector3(0, 0, 0)], [0.8, Vector3(2, 5, 2)], [1.7, Vector3(-2, -4, -2)], [2.4, Vector3(0, 0, 0)]],
		"jaw": [[0.0, Vector3(0, 0, 0)], [1.2, Vector3(-4, 0, 0)], [2.4, Vector3(0, 0, 0)]],
		"tail1": [[0.0, Vector3(0, 0, 0)], [0.6, Vector3(2, 9, 0)], [1.2, Vector3(0, 0, 0)], [1.8, Vector3(-2, -9, 0)], [2.4, Vector3(0, 0, 0)]],
		"tail2": [[0.0, Vector3(0, 4, 0)], [0.6, Vector3(2, 12, 0)], [1.2, Vector3(0, -2, 0)], [1.8, Vector3(-2, -13, 0)], [2.4, Vector3(0, 4, 0)]],
		"tail3": [[0.0, Vector3(0, 8, 0)], [0.6, Vector3(0, 16, 0)], [1.2, Vector3(0, -6, 0)], [1.8, Vector3(0, -17, 0)], [2.4, Vector3(0, 8, 0)]],
		"tail4": [[0.0, Vector3(0, 12, 0)], [0.6, Vector3(0, 20, 0)], [1.2, Vector3(0, -8, 0)], [1.8, Vector3(0, -22, 0)], [2.4, Vector3(0, 12, 0)]]
	})

	# walk
	_add_clip("walk", 0.8, true, {
		"spine": [[0.0, Vector3(0, 0, 2)], [0.2, Vector3(2, 0, 0)], [0.4, Vector3(0, 0, -2)], [0.6, Vector3(-2, 0, 0)], [0.8, Vector3(0, 0, 2)]],
		"chest": [[0.0, Vector3(0, 0, -2)], [0.2, Vector3(-2, 0, 0)], [0.4, Vector3(0, 0, 2)], [0.6, Vector3(2, 0, 0)], [0.8, Vector3(0, 0, -2)]],
		"neck": [[0.0, Vector3(-2, 0, 0)], [0.4, Vector3(2, 0, 0)], [0.8, Vector3(-2, 0, 0)]],
		"head": [[0.0, Vector3(-3, 0, 0)], [0.2, Vector3(1, 0, 0)], [0.4, Vector3(-3, 0, 0)], [0.6, Vector3(1, 0, 0)], [0.8, Vector3(-3, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(28, 0, 0)], [0.2, Vector3(8, 0, 0)], [0.4, Vector3(-24, 0, 0)], [0.6, Vector3(-2, 0, 0)], [0.8, Vector3(28, 0, 0)]],
		"leg_fl_lower": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(20, 0, 0)], [0.4, Vector3(4, 0, 0)], [0.6, Vector3(-22, 0, 0)], [0.8, Vector3(0, 0, 0)]],
		"leg_fr_upper": [[0.0, Vector3(-24, 0, 0)], [0.2, Vector3(-2, 0, 0)], [0.4, Vector3(28, 0, 0)], [0.6, Vector3(8, 0, 0)], [0.8, Vector3(-24, 0, 0)]],
		"leg_fr_lower": [[0.0, Vector3(4, 0, 0)], [0.2, Vector3(-22, 0, 0)], [0.4, Vector3(0, 0, 0)], [0.6, Vector3(20, 0, 0)], [0.8, Vector3(4, 0, 0)]],
		"leg_bl_upper": [[0.0, Vector3(-22, 0, 0)], [0.2, Vector3(-2, 0, 0)], [0.4, Vector3(24, 0, 0)], [0.6, Vector3(8, 0, 0)], [0.8, Vector3(-22, 0, 0)]],
		"leg_bl_lower": [[0.0, Vector3(2, 0, 0)], [0.2, Vector3(-20, 0, 0)], [0.4, Vector3(0, 0, 0)], [0.6, Vector3(18, 0, 0)], [0.8, Vector3(2, 0, 0)]],
		"leg_br_upper": [[0.0, Vector3(24, 0, 0)], [0.2, Vector3(8, 0, 0)], [0.4, Vector3(-22, 0, 0)], [0.6, Vector3(-2, 0, 0)], [0.8, Vector3(24, 0, 0)]],
		"leg_br_lower": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(18, 0, 0)], [0.4, Vector3(2, 0, 0)], [0.6, Vector3(-20, 0, 0)], [0.8, Vector3(0, 0, 0)]],
		"tail1": [[0.0, Vector3(4, 8, 0)], [0.4, Vector3(-2, -8, 0)], [0.8, Vector3(4, 8, 0)]],
		"tail2": [[0.0, Vector3(2, -6, 0)], [0.4, Vector3(-2, 10, 0)], [0.8, Vector3(2, -6, 0)]],
		"tail3": [[0.0, Vector3(0, 10, 0)], [0.4, Vector3(0, -12, 0)], [0.8, Vector3(0, 10, 0)]],
		"tail4": [[0.0, Vector3(0, 14, 0)], [0.4, Vector3(0, -16, 0)], [0.8, Vector3(0, 14, 0)]]
	})

	# limp: drooped head, uneven gait, body roll, tail low.
	_add_clip("limp", 1.2, true, {
		"spine": [[0.0, Vector3(5, 0, 6)], [0.3, Vector3(7, 0, 2)], [0.6, Vector3(5, 0, -5)], [0.9, Vector3(7, 0, 0)], [1.2, Vector3(5, 0, 6)]],
		"chest": [[0.0, Vector3(6, 0, -3)], [0.6, Vector3(8, 0, 3)], [1.2, Vector3(6, 0, -3)]],
		"neck": [[0.0, Vector3(-12, 0, 0)], [0.6, Vector3(-10, 0, 0)], [1.2, Vector3(-12, 0, 0)]],
		"head": [[0.0, Vector3(-14, 0, 3)], [0.6, Vector3(-12, 0, -3)], [1.2, Vector3(-14, 0, 3)]],
		"jaw": [[0.0, Vector3(-9, 0, 0)], [0.6, Vector3(-6, 0, 0)], [1.2, Vector3(-9, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(12, 0, 0)], [0.3, Vector3(0, 0, 0)], [0.6, Vector3(-10, 0, 0)], [0.9, Vector3(2, 0, 0)], [1.2, Vector3(12, 0, 0)]],
		"leg_fl_lower": [[0.0, Vector3(4, 0, 0)], [0.6, Vector3(10, 0, 0)], [1.2, Vector3(4, 0, 0)]],
		"leg_fr_upper": [[0.0, Vector3(-20, 0, 0)], [0.3, Vector3(2, 0, 0)], [0.6, Vector3(22, 0, 0)], [0.9, Vector3(4, 0, 0)], [1.2, Vector3(-20, 0, 0)]],
		"leg_fr_lower": [[0.0, Vector3(14, 0, 0)], [0.3, Vector3(-16, 0, 0)], [0.6, Vector3(0, 0, 0)], [0.9, Vector3(18, 0, 0)], [1.2, Vector3(14, 0, 0)]],
		"leg_bl_upper": [[0.0, Vector3(-16, 0, 0)], [0.3, Vector3(0, 0, 0)], [0.6, Vector3(18, 0, 0)], [0.9, Vector3(4, 0, 0)], [1.2, Vector3(-16, 0, 0)]],
		"leg_br_upper": [[0.0, Vector3(18, 0, 0)], [0.3, Vector3(4, 0, 0)], [0.6, Vector3(-14, 0, 0)], [0.9, Vector3(0, 0, 0)], [1.2, Vector3(18, 0, 0)]],
		"leg_bl_lower": [[0.0, Vector3(8, 0, 0)], [0.6, Vector3(-12, 0, 0)], [1.2, Vector3(8, 0, 0)]],
		"leg_br_lower": [[0.0, Vector3(-10, 0, 0)], [0.6, Vector3(10, 0, 0)], [1.2, Vector3(-10, 0, 0)]],
		"tail1": [[0.0, Vector3(16, 5, 0)], [0.6, Vector3(18, -5, 0)], [1.2, Vector3(16, 5, 0)]],
		"tail2": [[0.0, Vector3(14, -4, 0)], [0.6, Vector3(16, 6, 0)], [1.2, Vector3(14, -4, 0)]],
		"tail3": [[0.0, Vector3(10, 6, 0)], [0.6, Vector3(12, -6, 0)], [1.2, Vector3(10, 6, 0)]],
		"tail4": [[0.0, Vector3(8, 8, 0)], [0.6, Vector3(10, -8, 0)], [1.2, Vector3(8, 8, 0)]]
	})

	# roar: rear back, raise head, open jaw, flare crest, brace legs.
	_add_clip("roar", 1.6, false, {
		"spine": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-6, 0, 0)], [0.95, Vector3(-5, 0, 0)], [1.25, Vector3(2, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"chest": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-16, 0, 0)], [0.95, Vector3(-14, 0, 0)], [1.25, Vector3(3, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"neck": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(18, 0, 0)], [0.95, Vector3(20, 0, 0)], [1.25, Vector3(-4, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"head": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(16, 0, 0)], [0.95, Vector3(20, 0, 0)], [1.25, Vector3(-5, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"jaw": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-34, 0, 0)], [0.95, Vector3(-34, 0, 0)], [1.25, Vector3(-6, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"crest": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-18, 0, 0)], [0.95, Vector3(-16, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(14, 0, -8)], [0.95, Vector3(14, 0, -8)], [1.6, Vector3(0, 0, 0)]],
		"leg_fr_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(14, 0, 8)], [0.95, Vector3(14, 0, 8)], [1.6, Vector3(0, 0, 0)]],
		"leg_bl_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-16, 0, 0)], [0.95, Vector3(-16, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"leg_br_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-16, 0, 0)], [0.95, Vector3(-16, 0, 0)], [1.6, Vector3(0, 0, 0)]],
		"tail1": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-12, 8, 0)], [0.95, Vector3(-12, -8, 0)], [1.6, Vector3(0, 0, 0)]],
		"tail2": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-10, 10, 0)], [0.95, Vector3(-10, -10, 0)], [1.6, Vector3(0, 0, 0)]],
		"tail3": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-8, 12, 0)], [0.95, Vector3(-8, -12, 0)], [1.6, Vector3(0, 0, 0)]],
		"tail4": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-6, 14, 0)], [0.95, Vector3(-6, -14, 0)], [1.6, Vector3(0, 0, 0)]]
	})

	# lunge: crouch, then thrust the tusks forward.
	_add_clip("lunge", 1.0, false, {
		"spine": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(5, 0, 0)], [0.52, Vector3(10, 0, 0)], [0.72, Vector3(8, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"chest": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(10, 0, 0)], [0.52, Vector3(8, 0, 0)], [0.72, Vector3(6, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"neck": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(8, 0, 0)], [0.52, Vector3(-24, 0, 0)], [0.72, Vector3(-22, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"head": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-8, 0, 0)], [0.52, Vector3(-18, 0, 0)], [0.72, Vector3(-16, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"jaw": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-14, 0, 0)], [0.52, Vector3(-24, 0, 0)], [0.72, Vector3(-18, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-14, 0, 0)], [0.52, Vector3(26, 0, 0)], [0.72, Vector3(20, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"leg_fr_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-14, 0, 0)], [0.52, Vector3(26, 0, 0)], [0.72, Vector3(20, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"leg_bl_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(14, 0, 0)], [0.52, Vector3(-24, 0, 0)], [0.72, Vector3(-18, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"leg_br_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(14, 0, 0)], [0.52, Vector3(-24, 0, 0)], [0.72, Vector3(-18, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"tail1": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-8, 0, 0)], [0.52, Vector3(14, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"tail2": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-6, 0, 0)], [0.52, Vector3(12, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"tail3": [[0.0, Vector3(0, 0, 0)], [0.52, Vector3(10, 0, 0)], [1.0, Vector3(0, 0, 0)]],
		"tail4": [[0.0, Vector3(0, 0, 0)], [0.52, Vector3(8, 0, 0)], [1.0, Vector3(0, 0, 0)]]
	})

	# slam: rear high, then crash head and crest down.
	_add_clip("slam", 1.25, false, {
		"spine": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(-12, 0, 0)], [0.67, Vector3(14, 0, 0)], [0.9, Vector3(14, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"chest": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(-30, 0, 0)], [0.67, Vector3(26, 0, 0)], [0.9, Vector3(24, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"neck": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(20, 0, 0)], [0.67, Vector3(-36, 0, 0)], [0.9, Vector3(-34, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"head": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(18, 0, 0)], [0.67, Vector3(-34, 0, 0)], [0.9, Vector3(-32, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"jaw": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(-24, 0, 0)], [0.67, Vector3(-8, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"crest": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(-12, 0, 0)], [0.67, Vector3(20, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(32, 0, -6)], [0.67, Vector3(-16, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"leg_fr_upper": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(32, 0, 6)], [0.67, Vector3(-16, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"leg_fl_lower": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(22, 0, 0)], [0.67, Vector3(-12, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"leg_fr_lower": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(22, 0, 0)], [0.67, Vector3(-12, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"leg_bl_upper": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(-16, 0, 0)], [0.67, Vector3(10, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"leg_br_upper": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(-16, 0, 0)], [0.67, Vector3(10, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"tail1": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(20, 0, 0)], [0.67, Vector3(-20, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"tail2": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(16, 0, 0)], [0.67, Vector3(-16, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"tail3": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(12, 0, 0)], [0.67, Vector3(-12, 0, 0)], [1.25, Vector3(0, 0, 0)]],
		"tail4": [[0.0, Vector3(0, 0, 0)], [0.45, Vector3(8, 0, 0)], [0.67, Vector3(-8, 0, 0)], [1.25, Vector3(0, 0, 0)]]
	})

	# tail_sweep: coil the hips, then whip the tail around.
	_add_clip("tail_sweep", 0.95, false, {
		"hips": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, -16, 0)], [0.5, Vector3(0, 22, 0)], [0.7, Vector3(0, 18, 0)], [0.95, Vector3(0, 0, 0)]],
		"spine": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, -24, 0)], [0.5, Vector3(0, 30, 0)], [0.7, Vector3(0, 26, 0)], [0.95, Vector3(0, 0, 0)]],
		"chest": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, 22, 0)], [0.5, Vector3(0, -22, 0)], [0.7, Vector3(0, -18, 0)], [0.95, Vector3(0, 0, 0)]],
		"neck": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, 20, 0)], [0.5, Vector3(0, -24, 0)], [0.95, Vector3(0, 0, 0)]],
		"head": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, 22, 0)], [0.5, Vector3(0, -26, 0)], [0.95, Vector3(0, 0, 0)]],
		"jaw": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(-12, 0, 0)], [0.6, Vector3(-18, 0, 0)], [0.95, Vector3(0, 0, 0)]],
		"tail1": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, -52, 0)], [0.5, Vector3(0, 72, 0)], [0.7, Vector3(0, 60, 0)], [0.95, Vector3(0, 0, 0)]],
		"tail2": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, -44, 0)], [0.5, Vector3(0, 58, 0)], [0.7, Vector3(0, 48, 0)], [0.95, Vector3(0, 0, 0)]],
		"tail3": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, -36, 0)], [0.5, Vector3(0, 46, 0)], [0.7, Vector3(0, 38, 0)], [0.95, Vector3(0, 0, 0)]],
		"tail4": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, -26, 0)], [0.5, Vector3(0, 34, 0)], [0.7, Vector3(0, 28, 0)], [0.95, Vector3(0, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(10, 0, -10)], [0.5, Vector3(-6, 0, 0)], [0.95, Vector3(0, 0, 0)]],
		"leg_fr_upper": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(-6, 0, 0)], [0.5, Vector3(10, 0, 10)], [0.95, Vector3(0, 0, 0)]]
	})

	# stagger: rock from side to side.
	_add_clip("stagger", 1.1, false, {
		"hips": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(0, 0, 10)], [0.5, Vector3(0, 0, -10)], [0.8, Vector3(0, 0, 5)], [1.1, Vector3(0, 0, 0)]],
		"spine": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(4, 8, 8)], [0.5, Vector3(4, -8, -8)], [0.8, Vector3(2, 4, 4)], [1.1, Vector3(0, 0, 0)]],
		"chest": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(6, -6, -6)], [0.5, Vector3(6, 6, 6)], [1.1, Vector3(0, 0, 0)]],
		"neck": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(-12, 10, 0)], [0.5, Vector3(-12, -10, 0)], [1.1, Vector3(0, 0, 0)]],
		"head": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(-18, 14, 6)], [0.5, Vector3(-18, -14, -6)], [0.8, Vector3(-8, 4, 0)], [1.1, Vector3(0, 0, 0)]],
		"jaw": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(-18, 0, 0)], [0.5, Vector3(-14, 0, 0)], [1.1, Vector3(0, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(12, 0, -8)], [0.5, Vector3(-4, 0, 0)], [1.1, Vector3(0, 0, 0)]],
		"leg_fr_upper": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(-4, 0, 0)], [0.5, Vector3(12, 0, 8)], [1.1, Vector3(0, 0, 0)]],
		"leg_bl_upper": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(-10, 0, 0)], [0.5, Vector3(8, 0, 0)], [1.1, Vector3(0, 0, 0)]],
		"leg_br_upper": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(8, 0, 0)], [0.5, Vector3(-10, 0, 0)], [1.1, Vector3(0, 0, 0)]],
		"tail1": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(18, 12, 0)], [0.5, Vector3(16, -12, 0)], [1.1, Vector3(0, 0, 0)]],
		"tail2": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(14, 14, 0)], [0.5, Vector3(12, -14, 0)], [1.1, Vector3(0, 0, 0)]],
		"tail3": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(10, 12, 0)], [0.5, Vector3(10, -12, 0)], [1.1, Vector3(0, 0, 0)]],
		"tail4": [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(8, 10, 0)], [0.5, Vector3(8, -10, 0)], [1.1, Vector3(0, 0, 0)]]
	})

	# trapped: thrash against the snare.
	_add_clip("trapped", 1.0, true, {
		"hips": [[0.0, Vector3(0, 0, -4)], [0.25, Vector3(0, 0, 4)], [0.5, Vector3(0, 0, -4)], [0.75, Vector3(0, 0, 4)], [1.0, Vector3(0, 0, -4)]],
		"spine": [[0.0, Vector3(5, 0, -4)], [0.25, Vector3(-3, 0, 4)], [0.5, Vector3(5, 0, -4)], [0.75, Vector3(-3, 0, 4)], [1.0, Vector3(5, 0, -4)]],
		"chest": [[0.0, Vector3(4, 0, 3)], [0.25, Vector3(0, 0, -3)], [0.5, Vector3(4, 0, 3)], [0.75, Vector3(0, 0, -3)], [1.0, Vector3(4, 0, 3)]],
		"neck": [[0.0, Vector3(-8, 12, 0)], [0.25, Vector3(-4, -14, 0)], [0.5, Vector3(-8, 12, 0)], [0.75, Vector3(-4, -14, 0)], [1.0, Vector3(-8, 12, 0)]],
		"head": [[0.0, Vector3(-8, 16, 4)], [0.25, Vector3(-4, -16, -4)], [0.5, Vector3(-8, 16, 4)], [0.75, Vector3(-4, -16, -4)], [1.0, Vector3(-8, 16, 4)]],
		"jaw": [[0.0, Vector3(-16, 0, 0)], [0.25, Vector3(-8, 0, 0)], [0.5, Vector3(-16, 0, 0)], [0.75, Vector3(-8, 0, 0)], [1.0, Vector3(-16, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(22, 0, -6)], [0.25, Vector3(-16, 0, -4)], [0.5, Vector3(22, 0, -6)], [0.75, Vector3(-16, 0, -4)], [1.0, Vector3(22, 0, -6)]],
		"leg_fr_upper": [[0.0, Vector3(-16, 0, 4)], [0.25, Vector3(22, 0, 6)], [0.5, Vector3(-16, 0, 4)], [0.75, Vector3(22, 0, 6)], [1.0, Vector3(-16, 0, 4)]],
		"leg_bl_upper": [[0.0, Vector3(-14, 0, 0)], [0.25, Vector3(18, 0, 0)], [0.5, Vector3(-14, 0, 0)], [0.75, Vector3(18, 0, 0)], [1.0, Vector3(-14, 0, 0)]],
		"leg_br_upper": [[0.0, Vector3(18, 0, 0)], [0.25, Vector3(-14, 0, 0)], [0.5, Vector3(18, 0, 0)], [0.75, Vector3(-14, 0, 0)], [1.0, Vector3(18, 0, 0)]],
		"tail1": [[0.0, Vector3(6, 26, 0)], [0.25, Vector3(-4, -26, 0)], [0.5, Vector3(6, 26, 0)], [0.75, Vector3(-4, -26, 0)], [1.0, Vector3(6, 26, 0)]],
		"tail2": [[0.0, Vector3(4, -22, 0)], [0.25, Vector3(-4, 24, 0)], [0.5, Vector3(4, -22, 0)], [0.75, Vector3(-4, 24, 0)], [1.0, Vector3(4, -22, 0)]],
		"tail3": [[0.0, Vector3(0, 24, 0)], [0.25, Vector3(0, -24, 0)], [0.5, Vector3(0, 24, 0)], [0.75, Vector3(0, -24, 0)], [1.0, Vector3(0, 24, 0)]],
		"tail4": [[0.0, Vector3(0, 28, 0)], [0.25, Vector3(0, -28, 0)], [0.5, Vector3(0, 28, 0)], [0.75, Vector3(0, -28, 0)], [1.0, Vector3(0, 28, 0)]]
	})

	# dead: roll onto the side and stay down.
	_add_clip("dead", 1.1, false, {
		"hips": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, 0, 18)], [0.7, Vector3(0, 0, 82)], [1.1, Vector3(0, 0, 86)]],
		"spine": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(0, 0, 8)], [1.1, Vector3(0, 0, 6)]],
		"chest": [[0.0, Vector3(0, 0, 0)], [0.25, Vector3(4, 0, -6)], [1.1, Vector3(0, 0, 4)]],
		"neck": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(8, 0, 0)], [1.1, Vector3(14, 0, -6)]],
		"head": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(12, 0, 0)], [1.1, Vector3(24, 0, -8)]],
		"jaw": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-16, 0, 0)], [1.1, Vector3(-22, 0, 0)]],
		"leg_fl_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(10, 0, -16)], [1.1, Vector3(6, 0, -18)]],
		"leg_fr_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-8, 0, 14)], [1.1, Vector3(-6, 0, 18)]],
		"leg_bl_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(8, 0, -12)], [1.1, Vector3(6, 0, -16)]],
		"leg_br_upper": [[0.0, Vector3(0, 0, 0)], [0.3, Vector3(-6, 0, 12)], [1.1, Vector3(-4, 0, 14)]],
		"tail1": [[0.0, Vector3(0, 0, 0)], [0.4, Vector3(10, 10, 0)], [1.1, Vector3(14, 14, 0)]],
		"tail2": [[0.0, Vector3(0, 0, 0)], [0.4, Vector3(8, 12, 0)], [1.1, Vector3(12, 16, 0)]],
		"tail3": [[0.0, Vector3(0, 0, 0)], [0.4, Vector3(6, 12, 0)], [1.1, Vector3(10, 14, 0)]],
		"tail4": [[0.0, Vector3(0, 0, 0)], [0.4, Vector3(4, 10, 0)], [1.1, Vector3(8, 12, 0)]]
	})

	# crest_flare is used by set_enraged to push the crest up briefly.
	_current_anim = ""
	_current_speed = 1.0


# ------------------------------------------------------------------- zones

func setup_zones(monster, hit_zones_data: Dictionary) -> void:
	_zones.clear()
	_tail_zones.clear()
	_zone_att.clear()
	_zone_off.clear()
	var defs := [
		["head", Vector3(0, 0.0, -0.22), float(hit_zones_data.get("head", {}).get("radius", 0.85)), float(hit_zones_data.get("head", {}).get("mult", 1.55))],
		["spine", Vector3(0, 0.05, -0.4), float(hit_zones_data.get("body", {}).get("radius", 1.25)), float(hit_zones_data.get("body", {}).get("mult", 1.0))],
		["tail2", Vector3(0, 0.0, 0.28), float(hit_zones_data.get("tail", {}).get("radius", 0.70)), float(hit_zones_data.get("tail", {}).get("mult", 0.8))],
		["tail3", Vector3(0, 0.0, 0.2), float(hit_zones_data.get("tail", {}).get("radius", 0.62)), float(hit_zones_data.get("tail", {}).get("mult", 0.8))]
	]
	for d in defs:
		var bone_name: String = d[0]
		var part := "body" if bone_name == "spine" else ("tail" if bone_name.begins_with("tail") else "head")
		var att := BoneAttachment3D.new()
		att.name = "Zone_" + bone_name
		att.bone_name = bone_name
		skeleton.add_child(att)
		var offset: Vector3 = d[1]
		var area := Area3D.new()
		area.name = "HitZone_" + part + "_" + bone_name
		# Keep the zone free of the bone scale so Jolt always gets a uniform body.
		area.top_level = true
		area.collision_layer = 2
		area.collision_mask = 0
		area.monitoring = false
		area.monitorable = false
		area.input_ray_pickable = false
		var cs := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = float(d[2]) * absf(scale.x)
		cs.shape = shape
		area.add_child(cs)
		area.set_meta("part", part)
		area.set_meta("bone", bone_name)
		area.set_meta("radius", float(d[2]))
		area.set_meta("zone_mult", float(d[3]))
		area.set_meta("monster", monster)
		area.add_to_group("monster_hit_zone")
		add_child(area)
		area.global_transform = Transform3D(Basis.IDENTITY, att.global_transform * offset)
		_zones.append(area)
		_zone_att.append(att)
		_zone_off.append(offset)
		if part == "tail":
			_tail_zones.append(area)


func _process(_delta: float) -> void:
	# Follow the bone every frame, but never inherit its scale.
	for i in _zones.size():
		var area = _zones[i]
		var att = _zone_att[i]
		if not is_instance_valid(area) or not is_instance_valid(att):
			continue
		area.global_transform = Transform3D(Basis.IDENTITY, att.global_transform * _zone_off[i])


func get_bone_world_position(bone_name: String) -> Vector3:
	if skeleton == null or not _bone_idx.has(bone_name):
		return global_position
	var pose := skeleton.get_bone_global_pose(int(_bone_idx[bone_name]))
	return skeleton.global_transform * pose.origin


func set_tail_zones_enabled(value: bool) -> void:
	for area in _tail_zones:
		if is_instance_valid(area):
			area.collision_layer = 2 if value else 0
			area.monitoring = false


func disable_all_zones() -> void:
	for area in _zones:
		if is_instance_valid(area):
			area.collision_layer = 0


func enable_all_zones() -> void:
	for area in _zones:
		if is_instance_valid(area):
			area.collision_layer = 2


# ------------------------------------------------------------------ animation

func play(anim_name: String, speed: float = 1.0, blend: float = 0.15) -> void:
	if anim_player == null or not _lib.has_animation(anim_name):
		return
	_current_speed = speed
	if anim_name == _current_anim and anim_player.is_playing():
		anim_player.speed_scale = 0.0 if _frozen else speed
		return
	_current_anim = anim_name
	anim_player.play("monster/" + anim_name, blend)
	anim_player.speed_scale = 0.0 if _frozen else speed


func set_freeze(frozen: bool) -> void:
	_frozen = frozen
	if anim_player != null:
		anim_player.speed_scale = 0.0 if frozen else _current_speed


func set_enraged(value: bool) -> void:
	if _eye_mat != null:
		_eye_mat.emission = Color(1.0, 0.14, 0.07) if value else AMBER
		_eye_mat.albedo_color = Color(1.0, 0.2, 0.12) if value else AMBER
		_eye_mat.emission_energy_multiplier = 4.2 if value else 3.2
	if _crest_mat != null:
		_crest_mat.emission = Color(1.0, 0.24, 0.08) if value else AMBER
		_crest_mat.albedo_color = Color(1.0, 0.36, 0.2) if value else AMBER
		_crest_mat.emission_energy_multiplier = 2.2 if value else 1.0


func sever_tail() -> void:
	for bone_name in ["tail2", "tail3", "tail4"]:
		if _bone_idx.has(bone_name):
			# Tiny scale collapses the geometry; rotation animation tracks still run.
			skeleton.set_bone_pose_scale(int(_bone_idx[bone_name]), Vector3(0.001, 0.001, 0.001))

