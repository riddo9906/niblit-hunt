class_name VFXDirector
extends Node3D
## Combat and world VFX: impact sparks, flashes, shockwave rings, dust, attack
## telegraphs, enrage embers and ambient drifting pollen/leaves. All effects
## are procedural (textures generated once in code) and one-shot nodes free
## themselves after their lifetime.

var _soft_tex: Texture2D
var _star_tex: Texture2D
var _ring_tex: Texture2D
var _streak_tex: Texture2D
var _leaf_tex: Texture2D
var _ambient_pollen: GPUParticles3D
var _ambient_leaves: GPUParticles3D
var _follow_target: Node3D
var _burst_pools: Dictionary = {}
var _burst_cursor: Dictionary = {}
var _ring_pool: Array = []
var _flash_pool: Array = []
var _ring_cursor := 0
var _flash_cursor := 0
var _ring_tweens: Dictionary = {}
var _flash_tweens: Dictionary = {}


func _ready() -> void:
	add_to_group("vfx")
	_ensure_assets()
	_build_pools()
	_build_ambient()


func _ensure_assets() -> void:
	if _soft_tex != null:
		return
	_soft_tex = _make_radial_texture(64, 2.2)
	_star_tex = _make_star_texture(64)
	_ring_tex = _make_ring_texture(128)
	_streak_tex = _make_streak_texture(32, 96)
	_leaf_tex = _make_leaf_texture(64)


func set_follow_target(target: Node3D) -> void:
	_follow_target = target


func _process(_delta: float) -> void:
	if _follow_target == null or not is_instance_valid(_follow_target):
		return
	if _ambient_pollen != null:
		_ambient_pollen.global_position = _follow_target.global_position + Vector3(0, 2.2, 0)
	if _ambient_leaves != null:
		_ambient_leaves.global_position = _follow_target.global_position + Vector3(0, 7.0, 0)


# ------------------------------------------------------------- textures

func _make_radial_texture(size: int, power: float) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	var r0 := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / r0
			var a := pow(clampf(1.0 - d, 0.0, 1.0), power)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_star_texture(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var dx := ((x + 0.5) / float(size)) * 2.0 - 1.0
			var dy := ((y + 0.5) / float(size)) * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var a := pow(clampf(1.0 - r, 0.0, 1.0), 3.0)
			var sx := maxf(0.0, 1.0 - absf(dx) * 15.0) * maxf(0.0, 1.0 - absf(dy) * 1.15)
			var sy := maxf(0.0, 1.0 - absf(dy) * 15.0) * maxf(0.0, 1.0 - absf(dx) * 1.15)
			a = clampf(a + (sx + sy) * 0.9, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_ring_texture(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	var r0 := float(size) * 0.5
	for y in size:
		for x in size:
			var r := Vector2(x + 0.5, y + 0.5).distance_to(c) / r0
			var band := exp(-pow((r - 0.82) / 0.045, 2.0))
			var glow := exp(-pow((r - 0.82) / 0.13, 2.0)) * 0.35
			var a := clampf(band + glow, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_streak_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := (y + 0.5) / float(h)
		var vy := pow(sin(PI * v), 0.7)
		for x in w:
			var dx := ((x + 0.5) / float(w)) * 2.0 - 1.0
			var a := pow(clampf(1.0 - absf(dx), 0.0, 1.0), 1.8) * vy
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_leaf_texture(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var dx := ((x + 0.5) / float(size)) * 2.0 - 1.0
			var dy := ((y + 0.5) / float(size)) * 2.0 - 1.0
			var r := sqrt(pow(dx / 0.52, 2.0) + pow(dy / 0.92, 2.0))
			var a := pow(clampf(1.0 - r, 0.0, 1.0), 1.15)
			var vein := maxf(0.0, 1.0 - absf(dx) * 16.0) * 0.35
			a = clampf(a - vein, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------- builders

func _make_quad_mat(tex: Texture2D, additive: bool, billboard_mode: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = billboard_mode
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat


func _build_pools() -> void:
	var defs := [
		["star_add", _star_tex, true, 32, 0.8, Vector2(0.17, 0.17), 4],
		["streak_add", _streak_tex, true, 28, 1.0, Vector2(0.1, 0.55), 3],
		["soft_add", _soft_tex, true, 12, 1.0, Vector2(0.35, 0.35), 2],
		["soft_mix", _soft_tex, false, 16, 1.4, Vector2(0.36, 0.36), 6],
		["star_mix", _star_tex, false, 16, 1.0, Vector2(0.14, 0.14), 2],
		["streak_mix", _streak_tex, false, 24, 1.2, Vector2(0.14, 0.46), 2],
	]
	for d in defs:
		var key := String(d[0])
		var tex: Texture2D = d[1]
		var additive: bool = d[2]
		var amount: int = d[3]
		var life: float = d[4]
		var qsize: Vector2 = d[5]
		var n: int = d[6]
		var quad := _ambient_quad(qsize, tex, additive)
		var pool: Array = []
		for j in n:
			var p := GPUParticles3D.new()
			p.name = "VFX_%s_%d" % [key, j]
			p.amount = amount
			p.lifetime = life
			p.one_shot = true
			p.explosiveness = 0.95
			p.randomness = 0.55
			p.local_coords = false
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			p.visibility_aabb = AABB(Vector3(-16, -10, -16), Vector3(32, 22, 32))
			p.emitting = false
			var pm := ParticleProcessMaterial.new()
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.16
			pm.spread = 180.0
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.color = Color(1, 1, 1, 1)
			var grad := Gradient.new()
			grad.set_color(0, Color(1, 1, 1, 1))
			grad.set_color(1, Color(1, 1, 1, 0))
			var gt := GradientTexture1D.new()
			gt.gradient = grad
			pm.color_ramp = gt
			p.process_material = pm
			p.draw_pass_1 = quad
			add_child(p)
			pool.append(p)
		_burst_pools[key] = pool
		_burst_cursor[key] = 0
	var rquad := QuadMesh.new()
	rquad.size = Vector2(2, 2)
	for i in 6:
		var rmi := MeshInstance3D.new()
		rmi.name = "Ring_%d" % i
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmi.mesh = rquad
		rmi.material_override = _make_quad_mat(_ring_tex, true, BaseMaterial3D.BILLBOARD_DISABLED)
		rmi.visible = false
		add_child(rmi)
		_ring_pool.append(rmi)
	var fquad := QuadMesh.new()
	fquad.size = Vector2(1, 1)
	for i in 4:
		var fmi := MeshInstance3D.new()
		fmi.name = "Flash_%d" % i
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fmi.mesh = fquad
		fmi.material_override = _make_quad_mat(_star_tex, true, BaseMaterial3D.BILLBOARD_ENABLED)
		fmi.visible = false
		add_child(fmi)
		_flash_pool.append(fmi)


func _make_burst(_count: int, _lifetime: float, tex: Texture2D, color: Color, additive: bool, vmin: float, vmax: float, gravity: Vector3, smin: float, smax: float, spread: float, dir: Vector3, _mesh_size: Vector2, damping: float) -> GPUParticles3D:
	var key := "star_add"
	if tex == _star_tex:
		key = "star_add" if additive else "star_mix"
	elif tex == _streak_tex:
		key = "streak_add" if additive else "streak_mix"
	elif tex == _soft_tex:
		key = "soft_add" if additive else "soft_mix"
	var pool: Array = _burst_pools[key]
	var idx: int = int(_burst_cursor.get(key, 0))
	_burst_cursor[key] = (idx + 1) % pool.size()
	var p := pool[idx] as GPUParticles3D
	var pm := p.process_material as ParticleProcessMaterial
	pm.direction = dir.normalized()
	pm.spread = spread
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.gravity = gravity
	pm.damping_min = damping
	pm.damping_max = damping
	pm.scale_min = smin
	pm.scale_max = smax
	pm.color = color
	return p


func _launch(burst: GPUParticles3D, pos: Vector3, _lifetime: float) -> void:
	burst.position = pos
	burst.restart()
	burst.emitting = true


func _flash_light(_pos: Vector3, _color: Color, _radius: float, _duration: float) -> void:
	# Dynamic lights caused frame hitches on the RX 580; additive sprites carry the flash.
	pass


func _flash_sprite(pos: Vector3, color: Color, scale: float, duration: float) -> void:
	if _flash_pool.is_empty():
		_build_pools()
	var idx := _flash_cursor
	_flash_cursor = (idx + 1) % _flash_pool.size()
	var mi := _flash_pool[idx] as MeshInstance3D
	var mat := mi.material_override as StandardMaterial3D
	var old = _flash_tweens.get(mi, null)
	if old != null and old.is_running():
		old.kill()
	mi.visible = true
	mi.global_position = pos
	mi.rotation_degrees = Vector3.ZERO
	mi.scale = Vector3.ONE * scale * 0.35
	mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * scale * 1.35, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), duration)
	tw.tween_callback(func(): mi.visible = false).set_delay(duration)
	_flash_tweens[mi] = tw


func _ring(pos: Vector3, color: Color, start_scale: float, end_scale: float, duration: float, ground: bool) -> void:
	if _ring_pool.is_empty():
		_build_pools()
	var idx := _ring_cursor
	_ring_cursor = (idx + 1) % _ring_pool.size()
	var mi := _ring_pool[idx] as MeshInstance3D
	var mat := mi.material_override as StandardMaterial3D
	var old = _ring_tweens.get(mi, null)
	if old != null and old.is_running():
		old.kill()
	mi.visible = true
	mi.global_position = pos
	mi.rotation_degrees = Vector3(-90, 0, 0) if ground else Vector3.ZERO
	mi.scale = Vector3.ONE * start_scale
	mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * end_scale, duration).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), duration)
	tw.tween_callback(func(): mi.visible = false).set_delay(duration)
	_ring_tweens[mi] = tw


func _dust_puff(pos: Vector3, color: Color, count: int, size: float) -> void:
	var burst := _make_burst(count, 0.85, _soft_tex, color, false, 0.9, 3.0, Vector3(0.0, 0.4, 0.0), size * 0.8, size * 1.8, 82.0, Vector3.UP, Vector2(0.34, 0.34), 1.4)
	_launch(burst, pos + Vector3(0, 0.12, 0), 0.85)


# ------------------------------------------------------------- public effects

func spawn_hit(pos: Vector3, part: String, amount: int, killed: bool, enraged: bool, hit_normal: Vector3 = Vector3.UP) -> void:
	_ensure_assets()
	var col := Color(1.0, 0.80, 0.42)
	if part == "head":
		col = Color(1.0, 0.92, 0.55)
	if enraged:
		col = Color(1.0, 0.46, 0.26)
	var count := 14 + clampi(int(amount / 10.0), 0, 10)
	if part == "head":
		count += 6
	if killed:
		count += 12
	var spark_dir := hit_normal.normalized() if hit_normal.length() > 0.01 else Vector3.UP
	var sparks := _make_burst(count, 0.42, _star_tex, col, true, 3.0, 11.0, Vector3(0.0, -8.0, 0.0), 0.55, 1.5, 65.0, spark_dir, Vector2(0.17, 0.17), 2.2)
	_launch(sparks, pos, 0.42)
	_dust_puff(pos, Color(0.55, 0.48, 0.40, 0.6), 4, 0.45)
	_flash_sprite(pos, col, 1.5 if not killed else 2.6, 0.18)
	_flash_light(pos, col, 6.0 if not killed else 9.0, 0.20)
	_ring(pos, col, 0.45, 1.7 if not killed else 3.2, 0.28, false)
	if killed:
		var shock := _make_burst(16, 0.7, _star_tex, Color(1.0, 0.86, 0.5), true, 2.0, 8.0, Vector3(0.0, -4.0, 0.0), 0.7, 1.6, 180.0, Vector3.UP, Vector2(0.2, 0.2), 1.6)
		_launch(shock, pos, 0.7)
		_ring(pos, Color(1.0, 0.86, 0.5), 0.8, 4.6, 0.55, false)


func spawn_part_break(pos: Vector3) -> void:
	_ensure_assets()
	var sparks := _make_burst(26, 0.7, _star_tex, Color(1.0, 0.82, 0.42), true, 3.0, 12.0, Vector3(0.0, -7.5, 0.0), 0.7, 1.8, 180.0, Vector3.UP, Vector2(0.2, 0.2), 1.8)
	_launch(sparks, pos, 0.7)
	_flash_sprite(pos, Color(1.0, 0.86, 0.5), 3.0, 0.28)
	_ring(pos, Color(1.0, 0.84, 0.46), 0.7, 4.2, 0.5, false)
	_dust_puff(Vector3(pos.x, pos.y - 1.2, pos.z), Color(0.62, 0.56, 0.42, 0.6), 12, 1.5)


func spawn_enrage(pos: Vector3) -> void:
	_ensure_assets()
	var streak := _make_burst(28, 1.0, _streak_tex, Color(1.0, 0.38, 0.18), true, 1.5, 5.5, Vector3(0.0, 1.8, 0.0), 0.8, 1.7, 85.0, Vector3.UP, Vector2(0.1, 0.65), 1.2)
	_launch(streak, pos + Vector3(0, 1.2, 0), 1.0)
	_flash_sprite(pos + Vector3(0, 2.2, 0), Color(1.0, 0.4, 0.2), 3.4, 0.32)
	_ring(pos + Vector3(0, 0.09, 0), Color(1.0, 0.34, 0.16), 1.2, 6.0, 0.65, true)


func spawn_attack_telegraph(pos: Vector3, attack_id: String, radius: float, duration: float, unblockable: bool) -> void:
	_ensure_assets()
	var col := Color(1.0, 0.26, 0.14) if unblockable else Color(1.0, 0.62, 0.22)
	if attack_id == "tusk_lunge":
		var burst := _make_burst(12, 0.75, _soft_tex, Color(0.7, 0.62, 0.46, 0.55), false, 1.0, 3.2, Vector3(0.0, 0.3, 0.0), 1.2, 2.4, 80.0, Vector3.UP, Vector2(0.3, 0.3), 1.2)
		_launch(burst, pos + Vector3(0, 0.2, 0), 0.75)
		return
	var r := radius if radius > 0.1 else 4.2
	_ring(pos + Vector3(0, 0.08, 0), col, r * 0.35, r * 1.22, maxf(0.25, duration), true)
	var glow := _make_burst(10, maxf(0.4, duration), _soft_tex, Color(col.r, col.g, col.b, 0.5), true, 0.3, 1.0, Vector3(0.0, 0.5, 0.0), 2.2, 3.4, 85.0, Vector3.UP, Vector2(0.35, 0.35), 0.8)
	_launch(glow, pos + Vector3(0, 0.25, 0), maxf(0.4, duration))


func spawn_slam(pos: Vector3, radius: float) -> void:
	_ensure_assets()
	var r := maxf(1.5, radius)
	for i in 4:
		var ang := TAU * float(i) / 4.0
		var p := pos + Vector3(cos(ang) * r * 0.42, 0.12, sin(ang) * r * 0.42)
		_dust_puff(p, Color(0.64, 0.56, 0.40, 0.62), 6, 1.4)
	var stones := _make_burst(10, 0.8, _star_tex, Color(0.78, 0.68, 0.48), false, 2.0, 7.0, Vector3(0.0, -11.0, 0.0), 0.4, 0.9, 80.0, Vector3.UP, Vector2(0.12, 0.12), 0.8)
	_launch(stones, pos + Vector3(0, 0.3, 0), 0.8)
	_ring(pos + Vector3(0, 0.09, 0), Color(1.0, 0.72, 0.34), r * 0.4, r * 1.25, 0.42, true)
	_flash_light(pos + Vector3(0, 0.6, 0), Color(1.0, 0.7, 0.38), r * 2.5, 0.25)


func spawn_parry(pos: Vector3) -> void:
	_ensure_assets()
	var sparks := _make_burst(22, 0.5, _star_tex, Color(1.0, 0.9, 0.5), true, 4.0, 13.0, Vector3(0.0, -5.0, 0.0), 0.6, 1.5, 180.0, Vector3.UP, Vector2(0.16, 0.16), 2.0)
	_launch(sparks, pos, 0.5)
	_flash_sprite(pos, Color(1.0, 0.9, 0.5), 2.8, 0.24)
	_ring(pos, Color(1.0, 0.88, 0.5), 0.35, 2.8, 0.34, false)


func spawn_player_hurt(pos: Vector3) -> void:
	_ensure_assets()
	var sparks := _make_burst(20, 0.45, _star_tex, Color(1.0, 0.3, 0.2), true, 2.0, 8.0, Vector3(0.0, -7.0, 0.0), 0.5, 1.2, 180.0, Vector3.UP, Vector2(0.14, 0.14), 1.8)
	_launch(sparks, pos, 0.45)
	_flash_sprite(pos, Color(1.0, 0.32, 0.22), 1.8, 0.2)
	_flash_light(pos, Color(1.0, 0.3, 0.2), 6.0, 0.2)


func spawn_dodge(pos: Vector3, dir: Vector3) -> void:
	_ensure_assets()
	var back := Vector3(-dir.x, 0.0, -dir.z) * 0.5
	_dust_puff(pos + back, Color(0.7, 0.64, 0.5, 0.5), 10, 1.1)
	var streak := _make_burst(8, 0.35, _streak_tex, Color(0.72, 0.9, 0.88), true, 1.5, 4.0, Vector3.ZERO, 0.5, 1.0, 45.0, -dir, Vector2(0.08, 0.6), 2.0)
	_launch(streak, pos + Vector3(0, 1.0, 0), 0.35)


func spawn_death(pos: Vector3) -> void:
	_ensure_assets()
	var chunks := _make_burst(28, 1.0, _streak_tex, Color(0.76, 0.62, 0.38), false, 2.0, 9.0, Vector3(0.0, -9.0, 0.0), 0.7, 1.6, 160.0, Vector3.UP, Vector2(0.14, 0.46), 0.9)
	_launch(chunks, pos + Vector3(0, 2.0, 0), 1.0)
	var smoke := _make_burst(14, 1.4, _soft_tex, Color(0.55, 0.52, 0.42, 0.55), false, 0.8, 3.0, Vector3(0.0, 0.6, 0.0), 1.8, 3.4, 90.0, Vector3.UP, Vector2(0.4, 0.4), 1.0)
	_launch(smoke, pos + Vector3(0, 1.2, 0), 1.4)
	_flash_sprite(pos + Vector3(0, 2.2, 0), Color(1.0, 0.8, 0.44), 4.0, 0.45)
	_dust_puff(pos, Color(0.62, 0.56, 0.42, 0.6), 14, 2.0)
	_ring(pos + Vector3(0, 0.09, 0), Color(1.0, 0.78, 0.42), 1.0, 6.5, 0.8, true)


# ------------------------------------------------------------- ambient

func _build_ambient() -> void:
	# Golden pollen motes around the player.
	_ambient_pollen = GPUParticles3D.new()
	_ambient_pollen.name = "AmbientPollen"
	_ambient_pollen.amount = 28
	_ambient_pollen.lifetime = 9.0
	_ambient_pollen.preprocess = 6.0
	_ambient_pollen.explosiveness = 0.0
	_ambient_pollen.randomness = 1.0
	_ambient_pollen.local_coords = false
	_ambient_pollen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ambient_pollen.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 24, 60))
	var ppm := ParticleProcessMaterial.new()
	ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ppm.emission_box_extents = Vector3(24, 4.5, 24)
	ppm.direction = Vector3.UP
	ppm.spread = 85.0
	ppm.initial_velocity_min = 0.04
	ppm.initial_velocity_max = 0.28
	ppm.gravity = Vector3(0.08, 0.02, 0.05)
	ppm.scale_min = 0.55
	ppm.scale_max = 1.35
	ppm.color = Color(1.0, 0.86, 0.48, 0.9)
	var pgrad := Gradient.new()
	pgrad.set_color(0, Color(1, 1, 1, 0.0))
	pgrad.set_color(1, Color(1, 1, 1, 0.0))
	pgrad.add_point(0.25, Color(1, 1, 1, 1.0))
	pgrad.add_point(0.75, Color(1, 1, 1, 1.0))
	var pgt := GradientTexture1D.new()
	pgt.gradient = pgrad
	ppm.color_ramp = pgt
	_ambient_pollen.process_material = ppm
	_ambient_pollen.draw_pass_1 = _ambient_quad(Vector2(0.11, 0.11), _soft_tex, true)
	add_child(_ambient_pollen)
	_ambient_pollen.emitting = true

	# Falling leaves drifting through the clearing.
	_ambient_leaves = GPUParticles3D.new()
	_ambient_leaves.name = "AmbientLeaves"
	_ambient_leaves.amount = 14
	_ambient_leaves.lifetime = 8.0
	_ambient_leaves.preprocess = 5.0
	_ambient_leaves.explosiveness = 0.0
	_ambient_leaves.randomness = 1.0
	_ambient_leaves.local_coords = false
	_ambient_leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ambient_leaves.visibility_aabb = AABB(Vector3(-28, -18, -28), Vector3(56, 36, 56))
	var lpm := ParticleProcessMaterial.new()
	lpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	lpm.emission_box_extents = Vector3(20, 0.6, 20)
	lpm.direction = Vector3.DOWN
	lpm.spread = 38.0
	lpm.initial_velocity_min = 0.25
	lpm.initial_velocity_max = 0.7
	lpm.gravity = Vector3(0.16, -0.22, 0.08)
	lpm.scale_min = 0.65
	lpm.scale_max = 1.25
	lpm.angle_min = -180.0
	lpm.angle_max = 180.0
	lpm.color = Color(0.64, 0.66, 0.28, 0.9)
	var lgrad := Gradient.new()
	lgrad.set_color(0, Color(0.72, 0.72, 0.36, 0.0))
	lgrad.set_color(1, Color(0.54, 0.44, 0.24, 0.0))
	lgrad.add_point(0.2, Color(0.7, 0.72, 0.34, 1.0))
	lgrad.add_point(0.75, Color(0.62, 0.54, 0.28, 1.0))
	var lgt := GradientTexture1D.new()
	lgt.gradient = lgrad
	lpm.color_ramp = lgt
	_ambient_leaves.process_material = lpm
	_ambient_leaves.draw_pass_1 = _ambient_quad(Vector2(0.15, 0.22), _leaf_tex, false)
	add_child(_ambient_leaves)
	_ambient_leaves.emitting = true


func _ambient_quad(size: Vector2, tex: Texture2D, additive: bool) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = _make_quad_mat(tex, additive, BaseMaterial3D.BILLBOARD_PARTICLES)
	return quad
