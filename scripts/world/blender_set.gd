extends Node3D
class_name BlenderSet
## Loads the Blender-authored Brindlewatch / Mossfang Glade set and gives every
## solid COL_ mesh a Jolt trimesh collider. Procedural stand-in meshes are hidden
## so the village and glade read as the Blender-built place; gameplay anchors
## (quest board, smithy, supply, climb, vault) stay in the same world positions.

const SET_PATH := "res://assets/world/brindlewatch_set.glb"
const HIDE_MESH_ROOTS := [
	"HutNorthWest", "HutNorthEast", "HutSouthWest", "HutSouthEast",
	"NorthGate", "QuestBoard", "SupplyBox", "Smithy", "GladeArch",
	"FallenLog", "BrambletuskDen", "AncientStones",
]
const HIDE_DIRECT := ["GroundVisual", "Plaza", "PlazaInlay", "GladeFloor", "GladeHeart", "PathSlab", "BackCliff"]
const KEEP_NAMES := ["DenCrystal"]

var loaded := false
var collider_count := 0


func load_set(world: Node3D) -> void:
	if not FileAccess.file_exists(SET_PATH):
		push_warning("Blender set missing: " + SET_PATH)
		return
	# Load the glTF directly so the project runs without an editor import step.
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(SET_PATH, state)
	if err != OK:
		push_warning("Blender set parse failed (%d): %s" % [err, SET_PATH])
		return
	var instance: Node3D = doc.generate_scene(state)
	if instance == null:
		push_warning("Blender set scene failed: " + SET_PATH)
		return
	instance.name = "BrindlewatchSet"
	add_child(instance)
	loaded = true

	_hide_procedural(world)
	_build_collision(instance)
	print("[blender] set loaded: %d static COL_ meshes, %d trimesh colliders" % [count_col(instance), collider_count])


func count_col(root: Node) -> int:
	var n := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if node.name.begins_with("COL_"):
			n += 1
	return n


func _build_collision(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not String(mi.name).begins_with("COL_"):
			continue
		if mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.create_trimesh_collision()
		collider_count += 1
	_set_visual_shadows(root)
	_tune_visual_materials(root)


func _set_visual_shadows(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var vis := node as MeshInstance3D
		if vis == null or String(vis.name).begins_with("COL_"):
			continue
		var nm := String(vis.name)
		var large_ground := nm.begins_with("VIS_Ground") or nm.begins_with("VIS_Plaza") or nm.begins_with("VIS_GladeFloor") or nm.begins_with("VIS_Trail") or nm.begins_with("VIS_Path")
		vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if large_ground else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _tune_visual_materials(root: Node) -> void:
	var seen := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or String(mi.name).begins_with("COL_") or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat == null or not (mat is BaseMaterial3D) or seen.has(mat):
				continue
			seen[mat] = true
			var bm := mat as BaseMaterial3D
			bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			var nm := String(bm.resource_name)
			var rough := bm.roughness
			var damp := false
			if nm.contains("cobblestone"):
				rough = 0.56
				damp = true
			elif nm.contains("stone") or nm.contains("grass rock"):
				rough = 0.70
				damp = true
			elif nm.contains("brown planks"):
				rough = 0.62
				damp = true
			elif nm.contains("bark"):
				rough = 0.80
			elif nm.contains("mud and leaves"):
				rough = 0.74
				damp = true
			elif nm.contains("sand") or nm.contains("plaster"):
				rough = 0.80
			elif nm.contains("thatch"):
				rough = 0.86
			bm.roughness = rough
			bm.normal_scale = 1.15
			bm.metallic_specular = 0.5
			if damp:
				bm.clearcoat_enabled = true
				bm.clearcoat = 0.16
				bm.clearcoat_roughness = 0.38


func _hide_procedural(world: Node3D) -> void:
	for nm in HIDE_DIRECT:
		for child in world.get_children():
			if String(child.name).begins_with(nm):
				_hide_meshes(child)
	for root_name in HIDE_MESH_ROOTS:
		var root := world.get_node_or_null(root_name)
		if root:
			_hide_meshes(root)
	# The procedural arena boulders are replaced by the Blender cliff ring.
	for child in world.get_children():
		if String(child.name).begins_with("CliffBoulder"):
			_hide_meshes(child)


func _hide_meshes(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi and not _keep(mi.name):
			mi.visible = false
	if root is MeshInstance3D and not _keep(root.name):
		(root as MeshInstance3D).visible = false


func _keep(node_name: String) -> bool:
	for prefix in KEEP_NAMES:
		if node_name.begins_with(prefix):
			return true
	return false
