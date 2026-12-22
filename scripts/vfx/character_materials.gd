class_name CharacterMaterials

const SHADER := preload("res://scripts/vfx/character_pbr.gdshader")
const DETAIL_SIZE := 256

static var _detail_normal: ImageTexture = null
static var _cache: Dictionary = {}


static func detail_normal() -> Texture2D:
	if _detail_normal != null:
		return _detail_normal
	var n := DETAIL_SIZE
	var h := PackedFloat32Array()
	h.resize(n * n)
	for y in n:
		for x in n:
			var u := float(x) / float(n)
			var v := float(y) / float(n)
			var a := sin((u + v) * TAU * 8.0) * 0.5
			var b := sin((u - v) * TAU * 8.0) * 0.5
			var c := sin(u * TAU * 19.0) * sin(v * TAU * 17.0) * 0.35
			var d := sin(u * TAU * 41.0 + cos(v * TAU * 37.0)) * 0.22
			var e := sin((u * 3.0 + v) * TAU * 13.0) * cos((v * 2.0 - u) * TAU * 11.0) * 0.18
			h[y * n + x] = a + b + c + d + e
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var hl := h[y * n + ((x + n - 1) % n)]
			var hr := h[y * n + ((x + 1) % n)]
			var hu := h[((y + n - 1) % n) * n + x]
			var hd := h[((y + 1) % n) * n + x]
			var nx := -(hr - hl) * 0.9
			var ny := -(hd - hu) * 0.9
			var inv := 1.0 / sqrt(nx * nx + ny * ny + 1.0)
			img.set_pixel(x, y, Color(nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, inv * 0.5 + 0.5, 1.0))
	img.generate_mipmaps()
	_detail_normal = ImageTexture.create_from_image(img)
	return _detail_normal


static func surface_has_textures(mat: Material) -> bool:
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		return sm.get_shader_parameter("albedo_tex") != null and sm.get_shader_parameter("normal_tex") != null
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		return bm.albedo_texture != null and bm.normal_texture != null
	return false


static func upgrade_root(root: Node) -> void:
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "MeshInstance3D", true, false))
	var detail := detail_normal()
	for node in nodes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var src = mi.get_active_material(i)
			if not (src is BaseMaterial3D):
				continue
			var mat := src as BaseMaterial3D
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if mat.albedo_texture == null or mat.normal_texture == null:
				continue
			var cache_key := String(mat.resource_name) + "|" + str(mat.albedo_texture.get_rid()) + "|" + str(mat.normal_texture.get_rid())
			if _cache.has(cache_key):
				mi.set_surface_override_material(i, _cache[cache_key])
				continue
			var sm := ShaderMaterial.new()
			sm.shader = SHADER
			sm.set_shader_parameter("albedo_tex", mat.albedo_texture)
			sm.set_shader_parameter("normal_tex", mat.normal_texture)
			sm.set_shader_parameter("detail_normal", detail)
			var nm := String(mat.resource_name).to_lower()
			var ns := 1.35
			var ds := 0.5
			var sc := 5.0
			var rim := 0.3
			var rim_col := Color(0.72, 0.84, 0.96)
			if nm.contains("bark"):
				ns = 1.75
				ds = 0.7
				sc = 4.0
				rim = 0.28
				rim_col = Color(0.86, 0.82, 0.58)
			elif nm.contains("moss"):
				ns = 1.5
				ds = 0.7
				sc = 6.0
				rim = 0.24
				rim_col = Color(0.84, 0.88, 0.6)
			elif nm.contains("hide"):
				ns = 1.55
				ds = 0.6
				sc = 5.0
				rim = 0.25
				rim_col = Color(0.86, 0.82, 0.58)
			elif nm.contains("leather"):
				ns = 1.35
				ds = 0.55
				sc = 6.0
				rim = 0.32
			elif nm.contains("cloth"):
				ns = 1.25
				ds = 0.65
				sc = 7.5
				rim = 0.34
			elif nm.contains("metal") or nm.contains("brass"):
				ns = 1.15
				ds = 0.28
				sc = 4.5
				rim = 0.45
			elif nm.contains("skin"):
				ns = 1.0
				ds = 0.25
				sc = 8.0
				rim = 0.24
			elif nm.contains("ivory"):
				ns = 0.95
				ds = 0.2
				sc = 3.0
				rim = 0.25
				rim_col = Color(0.88, 0.82, 0.62)
			elif nm.contains("claw"):
				ns = 1.2
				ds = 0.25
				sc = 5.0
				rim = 0.32
				rim_col = Color(0.82, 0.78, 0.68)
			sm.set_shader_parameter("normal_strength", ns * 1.1)
			sm.set_shader_parameter("detail_strength", ds * 1.15)
			sm.set_shader_parameter("detail_scale", sc)
			sm.set_shader_parameter("roughness", mat.roughness)
			sm.set_shader_parameter("metallic", mat.metallic)
			sm.set_shader_parameter("rim_strength", rim)
			sm.set_shader_parameter("rim_color", rim_col)
			if mat.emission_enabled:
				sm.set_shader_parameter("emission", mat.emission)
				sm.set_shader_parameter("emission_energy", mat.emission_energy_multiplier)
			_cache[cache_key] = sm
			mi.set_surface_override_material(i, sm)
