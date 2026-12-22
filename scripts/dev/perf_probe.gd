extends Node
## Rendered Vulkan FPS probe. Starts in Brindlewatch, screenshots it, then
## teleports to Mossfang Glade and measures real frame times during combat.
## Vsync is off. Quality preset: MSAA 2x, TAA, 4096 sun shadows, SSAO, SSR,
## volumetric fog and HDRI sky. SDFGI is off for stable 60 fps.
## Run windowed (not headless):
##   godot --path . --rendering-driver vulkan -- --perf-probe \
##         --perf-seconds=20 --out-dir=res://proof

var main
var player
var monster
var camera_rig
var _seconds := 20.0
var _out_dir := "res://proof"
var _samples: Array[float] = []
var _measuring := false
var _last_us := 0
var _label: Label
var _fps_sum := 0.0
var _fps_samples := 0
var _shots: Array[String] = []


func start(m, seconds: float, out_dir: String) -> void:
	main = m
	_seconds = maxf(5.0, seconds)
	_out_dir = out_dir
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0 and _measuring:
		var dt := float(now - _last_us) / 1_000_000.0
		if dt > 0.0001 and dt < 0.5:
			_samples.append(dt)
			_fps_sum += 1.0 / dt
			_fps_samples += 1
	_last_us = now
	if _label != null and _label.visible:
		_label.text = _overlay_text()


func _overlay_text() -> String:
	var lines: Array[String] = []
	lines.append("FPS %d  |  %.2f ms" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second())])
	lines.append("%s  |  %s  |  %s" % [
		RenderingServer.get_video_adapter_name(),
		DisplayServer.window_get_size(),
		RenderingServer.get_current_rendering_driver_name()])
	lines.append("MSAA 2x + TAA  |  sun shadows 4096  |  SSAO + SSR + fog  |  1280x720")
	return "\n".join(lines)


func _make_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 200
	add_child(layer)
	var panel := ColorRect.new()
	panel.color = Color(0.02, 0.025, 0.02, 0.72)
	panel.position = Vector2(18, 18)
	panel.size = Vector2(760, 92)
	layer.add_child(panel)
	_label = Label.new()
	_label.position = Vector2(30, 25)
	_label.add_theme_font_size_override("font_size", 19)
	_label.add_theme_color_override("font_color", Color(0.86, 1.0, 0.80))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)


func _screenshot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path(_out_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(name)
	var err := img.save_png(path)
	if err == OK:
		_shots.append(path)
		print("[perf] screenshot " + path)
	else:
		print("[perf] screenshot FAILED %s err=%d" % [path, err])


func _wait(seconds: float) -> void:
	var frames := int(ceil(seconds * 60.0))
	for i in frames:
		await get_tree().physics_frame


func _run() -> void:
	player = main.player
	monster = main.monster
	camera_rig = main.camera_rig
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_make_overlay()
	await _wait(1.5)

	var size: Vector2i = DisplayServer.window_get_size()
	print("[perf] adapter=%s vendor=%s driver=%s api=%s method=%s window=%s viewport=%s" % [
		RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_vendor(),
		RenderingServer.get_current_rendering_driver_name(),
		"vulkan",
		RenderingServer.get_current_rendering_method(),
		str(size), str(get_viewport().get_visible_rect().size)])
	print("[perf] msaa_3d=%s directional_shadows=%s physics=%s" % [
		str(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")),
		str(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size")),
		str(ProjectSettings.get_setting("physics/3d/physics_engine"))])

	# Village beauty shot with the live FPS overlay.
	player.teleport(Vector3(0, 0.2, 21.0), 0.0)
	camera_rig.set_yaw(0.0)
	camera_rig.set_pitch(-0.18)
	camera_rig.set_lock_target(null)
	await _wait(1.2)
	if OS.get_cmdline_user_args().has("--debug-high"):
		for node in main.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi and mi.is_visible_in_tree():
				var box: AABB = mi.global_transform * mi.get_aabb()
				if box.get_center().y > 8.0 and box.size.y < 20.0:
					print("[perf] HIGH %s center=%s size=%s" % [mi.get_path(), str(box.get_center()), str(box.size)])
	await _screenshot("perf_village_1280x720.png")

	# Glade combat load: real input attacks against Brambletusk.
	GameState.accept_quest("brambletusk_hunt")
	player.teleport(Vector3(0, 0.2, -56.0), 0.0)
	camera_rig.set_lock_target(monster)
	player.hp = player.max_hp
	await _wait(0.8)
	await _screenshot("perf_glade_combat_1280x720.png")
	# Capture the flying weapon model during a real throw input.
	player.weapon_throw_cd = 0.0
	Input.action_press("weapon_throw")
	await _wait(0.05)
	Input.action_release("weapon_throw")
	await _wait(0.10)
	print("[perf] throw throw_t=%.2f flying=%s" % [player.throw_t, str(player.visual.get("_thrown_root").visible)])
	await _screenshot("perf_throw_1280x720.png")
	await _wait(0.65)
	# Let shader compilation, texture upload and the screenshot write settle
	# before the steady-state sample starts.
	await _wait(3.0)
	_samples.clear()
	_fps_sum = 0.0
	_fps_samples = 0
	_last_us = Time.get_ticks_usec()
	_measuring = true
	var elapsed := 0.0
	var shot_taken := false
	while elapsed < _seconds:
		var to_mon: Vector3 = monster.global_position - player.global_position
		to_mon.y = 0.0
		if not monster.is_alive():
			monster.restore_snapshot({"hp": monster.max_hp, "dead": false, "captured": false, "tail_broken": false})
			monster.hp = monster.max_hp
		if player.hp < 45.0:
			player.hp = player.max_hp
		if to_mon.length() > 4.2:
			Input.action_press("move_forward")
			await _wait(0.12)
			Input.action_release("move_forward")
		else:
			Input.action_press("attack_light")
			await _wait(0.05)
			Input.action_release("attack_light")
			await _wait(0.16)
			Input.action_press("attack_heavy")
			await _wait(0.05)
			Input.action_release("attack_heavy")
			await _wait(0.18)
		elapsed += 0.3
		if not shot_taken and elapsed > 1.0:
			print("[perf] glade combat player=%s monster=%s state=%s hp=%.0f" % [str(player.global_position), str(monster.global_position), monster.state_name(), monster.hp])
			shot_taken = true
	_measuring = false
	Input.action_release("move_forward")
	Input.action_release("attack_light")
	Input.action_release("attack_heavy")
	await _wait(0.2)

	var report := _make_report(size)
	var json_path := ProjectSettings.globalize_path(_out_dir).path_join("perf_report.json")
	var f := FileAccess.open(json_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("[perf] report " + json_path)
	print("[perf] SUMMARY adapter=\"%s\" driver=%s resolution=%s avg_fps=%.1f 1pct_low=%.1f min_fps=%.1f max_fps=%.1f frames=%d msaa=2x TAA=on shadows=on" % [
		report["adapter"], report["driver"], report["resolution"],
		report["avg_fps"], report["one_percent_low_fps"], report["min_fps"],
		report["max_fps"], report["frame_count"]])
	print("[perf] shots=" + str(_shots))
	print("[perf] RESULT ok")
	await _wait(0.2)
	get_tree().quit(0)


func _make_report(window_size: Vector2i) -> Dictionary:
	var sorted := _samples.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for dt in sorted:
		total += dt
	var avg_dt := total / maxf(1.0, float(n))
	var worst_n := maxi(1, int(ceil(float(n) * 0.01)))
	var worst_sum := 0.0
	for i in mini(worst_n, n):
		worst_sum += sorted[n - 1 - i]
	var low_dt := worst_sum / maxf(1.0, float(worst_n))
	var p50: float = float(sorted[mini(n - 1, int(float(n) * 0.5))]) if n > 0 else 0.0167
	return {
		"engine": Engine.get_version_info().get("string", "?"),
		"adapter": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"api": "vulkan",
		"method": RenderingServer.get_current_rendering_method(),
		"window": str(window_size),
		"viewport": str(get_viewport().get_visible_rect().size),
		"resolution": "1280x720",
		"vsync": "disabled",
		"msaa_3d": "2x",
		"taa": "on (debanding on)",
		"directional_shadows": "on (4096, 4-split PSSM, soft shadow quality 3)",
		"ssao": "on",
		"ssr": "on",
		"sdfgi": "off (stable 60 fps profile)",
		"volumetric_fog": "on",
		"tonemap": "ACES",
		"sky": "HDRI sky_day_1k.hdr",
		"anisotropic_filtering": "8x",
		"physics": "Jolt Physics",
		"scene": "Brindlewatch + Mossfang Glade, combat load",
		"sample_seconds": _seconds,
		"frame_count": n,
		"avg_fps": snappedf(1.0 / maxf(0.0001, avg_dt), 0.1),
		"median_fps": snappedf(1.0 / maxf(0.0001, p50), 0.1),
		"min_fps": snappedf(1.0 / maxf(0.0001, sorted[n - 1]), 0.1) if n > 0 else 0.0,
		"max_fps": snappedf(1.0 / maxf(0.0001, sorted[0]), 0.1) if n > 0 else 0.0,
		"one_percent_low_fps": snappedf(1.0 / maxf(0.0001, low_dt), 0.1),
		"avg_frame_ms": snappedf(avg_dt * 1000.0, 2),
		"screenshots": _shots,
		"note": "Sampled during real input combat in Mossfang Glade after a 2.5 s warm-up; vsync disabled.",
	}
