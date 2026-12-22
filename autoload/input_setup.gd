extends Node
## Registers gameplay input at runtime so there are no hand-edited project.godot
## input blocks. Every gameplay action gets a keyboard/mouse binding and, where
## it makes sense, an Xbox controller binding.


func _ready() -> void:
	_register_movement()
	_register_actions()
	_register_utility()


func _ensure_action(action: String, deadzone: float = 0.25) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action, deadzone)
	InputMap.action_set_deadzone(action, deadzone)


func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	return ev


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	return ev


func _joy(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	return ev


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	return ev


func _register_movement() -> void:
	_ensure_action("move_forward", 0.25)
	InputMap.action_add_event("move_forward", _key(KEY_W))
	InputMap.action_add_event("move_forward", _axis(JOY_AXIS_LEFT_Y, -1.0))
	_ensure_action("move_back", 0.25)
	InputMap.action_add_event("move_back", _key(KEY_S))
	InputMap.action_add_event("move_back", _axis(JOY_AXIS_LEFT_Y, 1.0))
	_ensure_action("move_left", 0.25)
	InputMap.action_add_event("move_left", _key(KEY_A))
	InputMap.action_add_event("move_left", _axis(JOY_AXIS_LEFT_X, -1.0))
	_ensure_action("move_right", 0.25)
	InputMap.action_add_event("move_right", _key(KEY_D))
	InputMap.action_add_event("move_right", _axis(JOY_AXIS_LEFT_X, 1.0))


func _register_actions() -> void:
	_ensure_action("sprint")
	InputMap.action_add_event("sprint", _key(KEY_SHIFT))
	InputMap.action_add_event("sprint", _joy(JOY_BUTTON_LEFT_SHOULDER))

	_ensure_action("jump")
	InputMap.action_add_event("jump", _key(KEY_C))
	InputMap.action_add_event("jump", _axis(JOY_AXIS_TRIGGER_LEFT, 1.0))

	_ensure_action("dodge")
	InputMap.action_add_event("dodge", _key(KEY_SPACE))
	InputMap.action_add_event("dodge", _joy(JOY_BUTTON_B))

	_ensure_action("tackle")
	InputMap.action_add_event("tackle", _key(KEY_Z))

	_ensure_action("attack_light")
	InputMap.action_add_event("attack_light", _mouse(MOUSE_BUTTON_LEFT))
	InputMap.action_add_event("attack_light", _joy(JOY_BUTTON_X))

	_ensure_action("attack_heavy")
	InputMap.action_add_event("attack_heavy", _mouse(MOUSE_BUTTON_RIGHT))
	InputMap.action_add_event("attack_heavy", _joy(JOY_BUTTON_Y))

	_ensure_action("special")
	InputMap.action_add_event("special", _key(KEY_F))
	InputMap.action_add_event("special", _joy(JOY_BUTTON_RIGHT_SHOULDER))

	_ensure_action("launcher")
	InputMap.action_add_event("launcher", _key(KEY_V))
	InputMap.action_add_event("launcher", _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0))

	_ensure_action("weapon_throw")
	InputMap.action_add_event("weapon_throw", _key(KEY_X))
	InputMap.action_add_event("weapon_throw", _joy(JOY_BUTTON_BACK))

	_ensure_action("interact")
	InputMap.action_add_event("interact", _key(KEY_E))
	InputMap.action_add_event("interact", _joy(JOY_BUTTON_A))

	_ensure_action("weapon_swap")
	InputMap.action_add_event("weapon_swap", _key(KEY_TAB))
	InputMap.action_add_event("weapon_swap", _joy(JOY_BUTTON_LEFT_STICK))

	_ensure_action("style_swap")
	InputMap.action_add_event("style_swap", _key(KEY_B))
	InputMap.action_add_event("style_swap", _joy(JOY_BUTTON_PADDLE1))

	_ensure_action("lock_on")
	InputMap.action_add_event("lock_on", _key(KEY_Q))
	InputMap.action_add_event("lock_on", _joy(JOY_BUTTON_RIGHT_STICK))

	_ensure_action("heal")
	InputMap.action_add_event("heal", _key(KEY_R))
	InputMap.action_add_event("heal", _joy(JOY_BUTTON_DPAD_UP))

	_ensure_action("sharpen")
	InputMap.action_add_event("sharpen", _key(KEY_T))
	InputMap.action_add_event("sharpen", _joy(JOY_BUTTON_DPAD_DOWN))

	_ensure_action("place_trap")
	InputMap.action_add_event("place_trap", _key(KEY_G))
	InputMap.action_add_event("place_trap", _joy(JOY_BUTTON_DPAD_LEFT))

	_ensure_action("use_pod")
	InputMap.action_add_event("use_pod", _key(KEY_H))
	InputMap.action_add_event("use_pod", _joy(JOY_BUTTON_DPAD_RIGHT))


func _register_utility() -> void:
	_ensure_action("pause")
	InputMap.action_add_event("pause", _key(KEY_ESCAPE))
	InputMap.action_add_event("pause", _joy(JOY_BUTTON_START))

	_ensure_action("controls")
	InputMap.action_add_event("controls", _key(KEY_F1))
	InputMap.action_add_event("controls", _joy(JOY_BUTTON_MISC1))

	_ensure_action("quick_save")
	InputMap.action_add_event("quick_save", _key(KEY_F5))

	_ensure_action("quick_load")
	InputMap.action_add_event("quick_load", _key(KEY_F9))


## Helper for tests and the controls screen.
func describe_bindings(action: String) -> Array[String]:
	var out: Array[String] = []
	if not InputMap.has_action(action):
		return out
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			out.append("key:" + OS.get_keycode_string(ev.physical_keycode))
		elif ev is InputEventMouseButton:
			out.append("mouse:" + str(ev.button_index))
		elif ev is InputEventJoypadButton:
			out.append("joy_button:" + str(ev.button_index))
		elif ev is InputEventJoypadMotion:
			out.append("joy_axis:%d:%+.0f" % [ev.axis, ev.axis_value])
	return out


func count_gamepad_bindings(action: String) -> int:
	var n := 0
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			n += 1
	return n
