extends Node3D
class_name DamageNumbers
## Floating damage numbers and impact flashes for hits, part breaks and kills.

var _mats: Dictionary = {}


func _flash_mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html(true)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, 0.85)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.0
	_mats[key] = m
	return m


func spawn_text(pos: Vector3, text: String, color: Color, size: int = 72, rise: float = 1.7, life: float = 1.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.006
	label.modulate = color
	label.outline_size = 16
	label.outline_modulate = Color(0.03, 0.04, 0.03, 0.95)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.shaded = false
	label.position = pos
	add_child(label)
	label.scale = Vector3(1.35, 1.35, 1.35)
	var tw := label.create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "scale", Vector3.ONE, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(label, "position:y", pos.y + rise, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(label, "modulate:a", 0.0, life * 0.45).set_delay(life * 0.55)
	tw.chain().tween_callback(label.queue_free)
	return label


func spawn_hit(pos: Vector3, amount: int, part: String, zone_mult: float, killed: bool, enraged: bool) -> void:
	var color := Color(0.95, 0.93, 0.86)
	var size := 66
	if part == "head":
		color = Color(1.0, 0.82, 0.36)
		size = 84
	elif part == "tail":
		color = Color(0.56, 0.94, 0.88)
		size = 62
	if zone_mult < 0.99:
		color = color.darkened(0.08)
	if killed:
		size = 96
		color = Color(1.0, 0.55, 0.30)
	var label_pos := Vector3(pos.x, maxf(pos.y + 0.35, 1.2), pos.z)
	if part == "body":
		label_pos.x += randf_range(-0.35, 0.35)
	spawn_text(label_pos, str(amount), color, size, 1.5, 0.9)
	if part == "head":
		spawn_text(label_pos + Vector3(0, 0.42, 0), "WEAK", Color(1.0, 0.86, 0.5), 38, 0.7, 0.7)
	if killed:
		spawn_text(pos + Vector3(0, 1.7, 0), "SLAIN", Color(1.0, 0.62, 0.35), 96, 2.2, 1.5)
	_add_flash(pos, Color(1.0, 0.86, 0.55) if part == "head" else Color(1.0, 0.72, 0.45), 0.55 if zone_mult >= 1.3 else 0.38)


func _add_flash(pos: Vector3, color: Color, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	mi.mesh = sphere
	mi.material_override = _flash_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = Vector3.ONE * radius * 0.4
	add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius * 2.6, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "transparency", 1.0, 0.2).set_delay(0.03)
	tw.chain().tween_callback(mi.queue_free)
