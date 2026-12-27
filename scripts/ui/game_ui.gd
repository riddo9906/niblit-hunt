extends CanvasLayer
class_name GameUI
## HUD, boss bar, prompts, toasts, damage feedback labels (elsewhere), and all
## modal screens: quest board, smithy, supply box, pause, controls.

signal modal_changed(open: bool)
signal request_save
signal request_load
signal request_quit

const AMBER := Color(1.0, 0.78, 0.42)
const TEAL := Color(0.55, 0.94, 0.82)
const PARCHMENT := Color(0.95, 0.91, 0.80)
const MUTED := Color(0.70, 0.74, 0.68)
const DANGER := Color(1.0, 0.42, 0.28)
const GOOD := Color(0.58, 0.94, 0.68)

var player: HunterController
var monster: Monster
var camera_rig: HunterCamera

var _hud: Control
var _fps_label: Label
var _location_label: Label
var _hp_bar: ProgressBar
var _hp_fill: StyleBoxFlat
var _hp_label: Label
var _stamina_bar: ProgressBar
var _stamina_fill: StyleBoxFlat
var _style_bar: ProgressBar
var _style_fill: StyleBoxFlat
var _style_label: Label
var _finisher_label: Label
var _posture_bar: ProgressBar
var _posture_fill: StyleBoxFlat
var _posture_label: Label
var _sharp_bar: ProgressBar
var _sharp_fill: StyleBoxFlat
var _sharp_label: Label
var _weapon_label: Label
var _armor_label: Label
var _items_label: Label
var _quest_panel: PanelContainer
var _quest_title: Label
var _quest_status: Label
var _marks_label: Label
var _boss_panel: PanelContainer
var _boss_bar: ProgressBar
var _boss_fill: StyleBoxFlat
var _boss_status: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _charge_box: VBoxContainer
var _charge_bar: ProgressBar
var _charge_label: Label
var _struggle_prompt: Label
var _mount_box: VBoxContainer
var _mount_bar: ProgressBar
var _mount_label: Label
var _toast_box: VBoxContainer
var _hint_label: Label
var _controls_hint_label: Label

var _modal_layer: Control
var _modal_panel: PanelContainer
var _modal_title: Label
var _modal_subtitle: Label
var _modal_body: VBoxContainer
var _modal_footer: HBoxContainer
var _modal_kind := ""
var _focusables: Array[Button] = []
var _return_to_pause := false
var _pause_note := ""
var _last_toast := ""

var _hint_time := 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()
	_build_modal()
	GameState.message.connect(_on_message)
	if _controls_hint_label != null:
		_controls_hint_label.text = "C Jump  ·  Z Tackle  ·  V Launcher  ·  Shift Sprint  ·  Space Dodge  ·  RMB Parry  ·  F Special  ·  X / Back Throw  ·  Q Lock  ·  F1 Controls"


# ------------------------------------------------------------------ styles

func _flat(bg: Color, border: Color = Color(1, 1, 1, 0.08), bw: int = 1, radius: int = 8, pad: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


func _label(text: String, size: int = 18, color: Color = PARCHMENT, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.025, 0.95))
		l.add_theme_constant_override("outline_size", outline)
	return l


func _bar(fill_color: Color, width: float, height: float = 14.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(width, height)
	b.show_percentage = false
	b.max_value = 100.0
	b.value = 100.0
	b.add_theme_stylebox_override("background", _flat(Color(0.02, 0.03, 0.03, 0.82), Color(1, 1, 1, 0.12), 1, 5, 0))
	var fg := _flat(fill_color, Color(0, 0, 0, 0), 0, 5, 0)
	b.add_theme_stylebox_override("fill", fg)
	return b


func _style_button(btn: Button, primary: bool = false) -> void:
	var bg := Color(0.20, 0.29, 0.24, 0.96) if primary else Color(0.11, 0.15, 0.13, 0.96)
	btn.add_theme_stylebox_override("normal", _flat(bg, Color(0.85, 0.68, 0.38, 0.45), 1, 7, 8))
	btn.add_theme_stylebox_override("hover", _flat(bg.lightened(0.10), Color(1.0, 0.80, 0.45, 0.9), 2, 7, 8))
	btn.add_theme_stylebox_override("pressed", _flat(bg.lightened(0.2), Color(1.0, 0.86, 0.55, 1.0), 2, 7, 8))
	btn.add_theme_stylebox_override("focus", _flat(bg.lightened(0.12), Color(1.0, 0.82, 0.46, 1.0), 2, 7, 8))
	btn.add_theme_stylebox_override("disabled", _flat(Color(0.07, 0.085, 0.075, 0.8), Color(1, 1, 1, 0.08), 1, 7, 8))
	btn.add_theme_color_override("font_color", PARCHMENT)
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_disabled_color", Color(0.5, 0.54, 0.5))
	btn.add_theme_font_size_override("font_size", 18)


func _add_button(parent: Node, text: String, callback: Callable, is_primary: bool = false, disabled: bool = false, min_width: float = 230.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, 44)
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = disabled
	_style_button(b, is_primary)
	if callback.is_valid():
		b.pressed.connect(callback)
	parent.add_child(b)
	if not disabled:
		_focusables.append(b)
	return b


# --------------------------------------------------------------------- HUD

func _build_hud() -> void:
	_hud = Control.new()
	_hud.name = "HUD"
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	# Top-left: location + FPS.
	var tl := VBoxContainer.new()
	tl.position = Vector2(26, 16)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(tl)
	_location_label = _label("BRINDLEWATCH", 20, AMBER, 6)
	tl.add_child(_location_label)
	_fps_label = _label("FPS --", 16, Color(0.82, 0.9, 0.84), 5)
	tl.add_child(_fps_label)

	# Top-center: boss bar.
	_boss_panel = PanelContainer.new()
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -250
	_boss_panel.offset_right = 250
	_boss_panel.offset_top = 14
	_boss_panel.offset_bottom = 172
	_boss_panel.add_theme_stylebox_override("panel", _flat(Color(0.045, 0.06, 0.05, 0.80), Color(0.95, 0.55, 0.32, 0.45), 1, 9, 10))
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.visible = false
	_hud.add_child(_boss_panel)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	_boss_panel.add_child(bv)
	var btop := HBoxContainer.new()
	bv.add_child(btop)
	var bname := _label("BRAMBLETUSK", 24, Color(1.0, 0.82, 0.55), 5)
	btop.add_child(bname)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btop.add_child(spacer)
	var btitle := _label("Tyrant", 14, MUTED, 4)
	btop.add_child(btitle)
	_boss_bar = _bar(Color(0.86, 0.42, 0.22), 470.0, 18.0)
	_boss_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_fill = _boss_bar.get_theme_stylebox("fill") as StyleBoxFlat
	bv.add_child(_boss_bar)
	_boss_status = _label("Tail intact  ·  Calm", 15, Color(0.9, 0.86, 0.76), 4)
	bv.add_child(_boss_status)
	var posture_row := HBoxContainer.new()
	posture_row.add_theme_constant_override("separation", 6)
	bv.add_child(posture_row)
	_posture_label = _label("POSTURE", 12, Color(0.95, 0.75, 0.45), 4)
	_posture_label.custom_minimum_size = Vector2(82, 0)
	posture_row.add_child(_posture_label)
	_posture_bar = _bar(Color(0.95, 0.58, 0.22), 460.0, 9.0)
	_posture_fill = _posture_bar.get_theme_stylebox("fill") as StyleBoxFlat
	posture_row.add_child(_posture_bar)

	# Top-right: quest tracker.
	_quest_panel = PanelContainer.new()
	_quest_panel.anchor_left = 1.0
	_quest_panel.anchor_right = 1.0
	_quest_panel.offset_left = -386
	_quest_panel.offset_right = -24
	_quest_panel.offset_top = 16
	_quest_panel.offset_bottom = 164
	_quest_panel.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.06, 0.05, 0.70), Color(1, 1, 1, 0.09), 1, 9, 12))
	_quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_quest_panel)
	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 2)
	_quest_panel.add_child(qv)
	qv.add_child(_label("CONTRACT", 14, AMBER, 4))
	_quest_title = _label("The Brambletusk Menace", 20, PARCHMENT, 5)
	qv.add_child(_quest_title)
	_quest_status = _label("", 15, MUTED, 4)
	_quest_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_status.custom_minimum_size = Vector2(330, 0)
	qv.add_child(_quest_status)
	_marks_label = _label("Marks: 450", 15, AMBER, 4)
	qv.add_child(_marks_label)

	# Bottom-left: vitals.
	var vitals := PanelContainer.new()
	vitals.anchor_left = 0.0
	vitals.anchor_right = 0.0
	vitals.anchor_top = 1.0
	vitals.anchor_bottom = 1.0
	vitals.offset_left = 24
	vitals.offset_right = 486
	vitals.offset_top = -180
	vitals.offset_bottom = -20
	vitals.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.06, 0.05, 0.74), Color(1, 1, 1, 0.09), 1, 10, 12))
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(vitals)
	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 4)
	vitals.add_child(vv)
	var vtop := HBoxContainer.new()
	vv.add_child(vtop)
	_weapon_label = _label("Mirecleaver", 21, PARCHMENT, 4)
	vtop.add_child(_weapon_label)
	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vtop.add_child(sp1)
	_armor_label = _label("Trailhand Garb", 14, MUTED, 4)
	vtop.add_child(_armor_label)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	vv.add_child(hp_row)
	var hp_tag := _label("HEALTH", 13, Color(0.95, 0.72, 0.66), 4)
	hp_tag.custom_minimum_size = Vector2(72, 0)
	hp_row.add_child(hp_tag)
	_hp_bar = _bar(Color(0.74, 0.26, 0.22), 290.0)
	_hp_fill = _hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	hp_row.add_child(_hp_bar)
	_hp_label = _label("100 / 100", 14, PARCHMENT, 4)
	hp_row.add_child(_hp_label)

	var st_row := HBoxContainer.new()
	st_row.add_theme_constant_override("separation", 8)
	vv.add_child(st_row)
	var st_tag := _label("STAMINA", 13, Color(0.95, 0.86, 0.6), 4)
	st_tag.custom_minimum_size = Vector2(72, 0)
	st_row.add_child(st_tag)
	_stamina_bar = _bar(Color(0.86, 0.72, 0.30), 290.0, 12.0)
	_stamina_fill = _stamina_bar.get_theme_stylebox("fill") as StyleBoxFlat
	st_row.add_child(_stamina_bar)

	# Hunter style and hunter arts get their own row so nothing overlaps.
	var sty_row := HBoxContainer.new()
	sty_row.add_theme_constant_override("separation", 8)
	vv.add_child(sty_row)
	_style_label = _label("GUILD D", 13, Color(0.85, 0.95, 1.0), 4)
	_style_label.custom_minimum_size = Vector2(72, 0)
	sty_row.add_child(_style_label)
	_style_bar = _bar(Color(0.45, 0.85, 1.0), 150.0, 12.0)
	_style_fill = _style_bar.get_theme_stylebox("fill") as StyleBoxFlat
	sty_row.add_child(_style_bar)
	_finisher_label = _label("ARTS 2 READY", 13, AMBER, 4)
	sty_row.add_child(_finisher_label)

	var sh_row := HBoxContainer.new()
	sh_row.add_theme_constant_override("separation", 8)
	vv.add_child(sh_row)
	var sh_tag := _label("SHARPNESS", 13, Color(0.66, 0.92, 0.88), 4)
	sh_tag.custom_minimum_size = Vector2(72, 0)
	sh_row.add_child(sh_tag)
	_sharp_bar = _bar(Color(0.45, 0.95, 0.72), 190.0, 12.0)
	_sharp_fill = _sharp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	sh_row.add_child(_sharp_bar)
	_sharp_label = _label("Keen x1.15 (100%)", 14, PARCHMENT, 4)
	sh_row.add_child(_sharp_label)

	_items_label = _label("", 14, Color(0.86, 0.86, 0.78), 4)
	vv.add_child(_items_label)

	# Bottom-center: interaction prompt.
	_prompt_panel = PanelContainer.new()
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -280
	_prompt_panel.offset_right = 280
	_prompt_panel.offset_top = -244
	_prompt_panel.offset_bottom = -192
	_prompt_panel.add_theme_stylebox_override("panel", _flat(Color(0.06, 0.08, 0.06, 0.88), Color(1.0, 0.8, 0.45, 0.7), 2, 22, 10))
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.visible = false
	_hud.add_child(_prompt_panel)
	_prompt_label = _label("", 20, Color(1.0, 0.92, 0.72), 4)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# Center: crosshair dot + charge bar.
	var dot := _label("+", 20, Color(0.95, 0.95, 0.85, 0.6), 3)
	dot.anchor_left = 0.5
	dot.anchor_right = 0.5
	dot.anchor_top = 0.5
	dot.anchor_bottom = 0.5
	dot.offset_left = -8
	dot.offset_top = -14
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(dot)

	_charge_box = VBoxContainer.new()
	_charge_box.anchor_left = 0.5
	_charge_box.anchor_right = 0.5
	_charge_box.anchor_top = 0.5
	_charge_box.anchor_bottom = 0.5
	_charge_box.offset_left = -150
	_charge_box.offset_right = 150
	_charge_box.offset_top = 52
	_charge_box.offset_bottom = 96
	_charge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charge_box.visible = false
	_hud.add_child(_charge_box)
	_charge_label = _label("BREAKER CHARGE", 16, AMBER, 5)
	_charge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_charge_box.add_child(_charge_label)
	_charge_bar = _bar(Color(1.0, 0.72, 0.3), 300.0, 12.0)
	_charge_box.add_child(_charge_bar)

	_struggle_prompt = _label("", 24, Color(1.0, 0.82, 0.4), 7)
	_struggle_prompt.anchor_left = 0.5
	_struggle_prompt.anchor_right = 0.5
	_struggle_prompt.offset_left = -420
	_struggle_prompt.offset_right = 420
	_struggle_prompt.offset_top = 190
	_struggle_prompt.offset_bottom = 230
	_struggle_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_struggle_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_struggle_prompt.visible = false
	_hud.add_child(_struggle_prompt)

	# Center: mount gauge shown while the hunter rides the monster.
	_mount_box = VBoxContainer.new()
	_mount_box.anchor_left = 0.5
	_mount_box.anchor_right = 0.5
	_mount_box.anchor_top = 1.0
	_mount_box.anchor_bottom = 1.0
	_mount_box.offset_left = -200
	_mount_box.offset_right = 200
	_mount_box.offset_top = -312
	_mount_box.offset_bottom = -260
	_mount_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mount_box.visible = false
	_hud.add_child(_mount_box)
	_mount_label = _label("MOUNT GAUGE", 17, AMBER, 5)
	_mount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mount_box.add_child(_mount_label)
	_mount_bar = _bar(Color(1.0, 0.74, 0.30), 400.0, 16.0)
	_mount_box.add_child(_mount_bar)

	# Toasts, below the boss bar.
	_toast_box = VBoxContainer.new()
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.offset_left = -330
	_toast_box.offset_right = 330
	_toast_box.offset_top = 220
	_toast_box.offset_bottom = 330
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_hud.add_child(_toast_box)

	# Bottom-right hints.
	_controls_hint_label = _label("", 14, Color(0.84, 0.88, 0.82), 4)
	_controls_hint_label.anchor_left = 1.0
	_controls_hint_label.anchor_right = 1.0
	_controls_hint_label.anchor_top = 1.0
	_controls_hint_label.anchor_bottom = 1.0
	_controls_hint_label.offset_left = -500
	_controls_hint_label.offset_right = -24
	_controls_hint_label.offset_top = -42
	_controls_hint_label.offset_bottom = -18
	_controls_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_controls_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_controls_hint_label)

	# Opening hint.
	_hint_label = _label("Brindlewatch: take the contract at the board, then the supply box.", 19, Color(1.0, 0.92, 0.72), 5)
	_hint_label.anchor_left = 0.5
	_hint_label.anchor_right = 0.5
	_hint_label.offset_left = -430
	_hint_label.offset_right = 430
	_hint_label.offset_top = 180
	_hint_label.offset_bottom = 216
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_hint_label)


# ------------------------------------------------------------------- modal

func _build_modal() -> void:
	_modal_layer = Control.new()
	_modal_layer.name = "ModalLayer"
	_modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_layer.visible = false
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_layer)

	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.025, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_layer.add_child(center)

	_modal_panel = PanelContainer.new()
	_modal_panel.custom_minimum_size = Vector2(820, 610)
	_modal_panel.add_theme_stylebox_override("panel", _flat(Color(0.05, 0.072, 0.06, 0.985), Color(0.88, 0.68, 0.36, 0.85), 2, 16, 26))
	center.add_child(_modal_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_modal_panel.add_child(v)
	_modal_title = _label("", 32, Color(1.0, 0.84, 0.54), 0)
	v.add_child(_modal_title)
	_modal_subtitle = _label("", 16, MUTED, 0)
	_modal_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_modal_subtitle)
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.88, 0.68, 0.36, 0.28)
	v.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.name = "ModalScroll"
	scroll.custom_minimum_size = Vector2(760, 340)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(scroll)
	_modal_body = VBoxContainer.new()
	_modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_modal_body)

	_modal_footer = HBoxContainer.new()
	_modal_footer.alignment = BoxContainer.ALIGNMENT_END
	_modal_footer.add_theme_constant_override("separation", 10)
	v.add_child(_modal_footer)


func is_modal_open() -> bool:
	return _modal_layer != null and _modal_layer.visible


func modal_kind() -> String:
	return _modal_kind


func _begin_modal(kind: String, title: String, subtitle: String) -> void:
	_modal_kind = kind
	_modal_title.text = title
	_modal_subtitle.text = subtitle
	_focusables.clear()
	for c in _modal_body.get_children():
		c.queue_free()
	for c in _modal_footer.get_children():
		c.queue_free()
	_hud.visible = false


func _present_modal() -> void:
	var was_open := _modal_layer.visible
	_modal_layer.visible = true
	if not get_tree().paused:
		get_tree().paused = true
	if not was_open:
		modal_changed.emit(true)
	_grab_first_focus.call_deferred()


func _grab_first_focus() -> void:
	for b in _focusables:
		if is_instance_valid(b) and not b.disabled and b.is_visible_in_tree():
			b.grab_focus()
			return


func _card(parent: Node = null) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", _flat(Color(0.085, 0.115, 0.095, 0.92), Color(1, 1, 1, 0.09), 1, 9, 14))
	(parent if parent != null else _modal_body).add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	return v


func _card_label(parent: Node, text: String, size: int = 16, color: Color = PARCHMENT) -> Label:
	var l := _label(text, size, color, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(690, 0)
	parent.add_child(l)
	return l


func _with_close_button(text: String = "Close") -> void:
	_add_button(_modal_footer, text, close_modal, false, false, 180.0)


func close_modal() -> void:
	if not _modal_layer.visible:
		return
	if _return_to_pause:
		_return_to_pause = false
		open_pause()
		return
	_modal_layer.visible = false
	_modal_kind = ""
	_hud.visible = true
	if get_tree().paused:
		get_tree().paused = false
	modal_changed.emit(false)


func _unhandled_input(event: InputEvent) -> void:
	if _modal_layer.visible:
		if event.is_action_pressed("ui_cancel"):
			close_modal()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("controls") and _modal_kind == "controls":
			close_modal()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("pause") and _modal_kind == "pause":
			close_modal()
			get_viewport().set_input_as_handled()
			return
		return
	if event.is_action_pressed("controls"):
		open_controls(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_save"):
		request_save.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_load"):
		request_load.emit()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------ quest board

func open_quest_board() -> void:
	if _modal_layer.visible:
		return
	_return_to_pause = false
	_build_quest_board()
	_present_modal()


func _build_quest_board() -> void:
	_begin_modal("quest_board", "Brindlewatch Quest Board", "Marks: %d   ·   Choose a contract, then close the board with Esc / B." % GameState.marks)
	for qid in GameData.quests:
		var q := GameData.get_quest(qid)
		var status := String(GameState.quests.get(qid, "available"))
		var card := _card()
		_card_label(card, "%s   [%s]" % [String(q.get("title", qid)), String(q.get("rank", ""))], 23, Color(1.0, 0.84, 0.55))
		_card_label(card, String(q.get("description", "")), 16, Color(0.88, 0.88, 0.80))
		_card_label(card, "Objective: %s" % String(q.get("objective", "")), 16, TEAL)
		_card_label(card, "Location: %s. %s" % [String(q.get("zone", "")), String(q.get("location_hint", ""))], 15, MUTED)
		var reward_parts: Array[String] = ["%d marks" % int(q.get("reward_marks", 0))]
		var rewards: Dictionary = q.get("reward_items", {})
		for id in rewards:
			reward_parts.append("%s x%d" % [GameData.item_name(String(id)), int(rewards[id])])
		_card_label(card, "Turn-in reward: " + ", ".join(reward_parts), 15, AMBER)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		match status:
			"available":
				_card_label(card, "Status: Available", 15, GOOD)
				_add_button(row, "Accept Quest", _on_board_action.bind(qid), true, false)
			"active":
				_card_label(card, "Status: In progress. Hunt Brambletusk in Mossfang Glade, then return.", 15, AMBER)
				_add_button(row, "In Progress", Callable(), false, true)
			"complete":
				_card_label(card, "Status: Hunt complete. Claim your reward.", 15, GOOD)
				_add_button(row, "Claim Reward", _on_board_action.bind(qid), true, false)
			"turned_in":
				_card_label(card, "Status: Contract complete.", 15, MUTED)
				_add_button(row, "Contract Complete", Callable(), false, true)
	_with_close_button("Close Board")


func _on_board_action(qid: String) -> void:
	var status := String(GameState.quests.get(qid, "available"))
	if status == "available":
		GameState.accept_quest(qid)
	elif status == "complete":
		GameState.turn_in_quest(qid)
	_build_quest_board()
	_grab_first_focus.call_deferred()


func board_press(qid: String) -> void:
	if _modal_kind == "quest_board":
		_on_board_action(qid)


# ----------------------------------------------------------------- smithy

func open_smithy() -> void:
	if _modal_layer.visible:
		return
	_return_to_pause = false
	_build_smithy()
	_present_modal()


func _build_smithy() -> void:
	var eq_w := GameData.get_weapon(GameState.equipped_weapon)
	var eq_a := GameData.get_armor(GameState.equipped_armor)
	_begin_modal("smithy", "Brindlewatch Smithy", "Marks: %d   ·   Equipped: %s / %s" % [GameState.marks, String(eq_w.get("name", "")), String(eq_a.get("name", ""))])
	for rid in GameData.recipes:
		var recipe := GameData.get_recipe(rid)
		var card := _card()
		_card_label(card, String(recipe.get("name", rid)), 23, Color(1.0, 0.84, 0.55))
		_card_label(card, String(recipe.get("description", "")), 16, Color(0.88, 0.88, 0.80))
		var mats: Dictionary = recipe.get("materials", {})
		var parts: Array[String] = ["%d marks" % int(recipe.get("marks", 0))]
		for id in mats:
			parts.append("%s x%d (have %d)" % [GameData.item_name(String(id)), int(mats[id]), GameState.item_count(String(id))])
		_card_label(card, "Cost: " + ", ".join(parts), 15, MUTED)
		var out_id := String(recipe.get("output", ""))
		var rtype := String(recipe.get("type", ""))
		var owned := (rtype == "weapon" and GameState.owned_weapons.has(out_id)) or (rtype == "armor" and GameState.owned_armors.has(out_id))
		var check := GameState.can_craft(rid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		if owned:
			_card_label(card, "Already forged and in your armoury.", 15, GOOD)
			_add_button(row, "Forged", Callable(), false, true)
		elif bool(check["ok"]):
			_add_button(row, "Forge", _on_smithy_craft.bind(rid), true, false)
		else:
			_card_label(card, "Cannot forge yet: " + String(check["reason"]), 15, Color(0.95, 0.68, 0.42))
			_add_button(row, "Forge", Callable(), false, true)

	var arm_title := _label("Armoury", 23, Color(1.0, 0.84, 0.55), 0)
	_modal_body.add_child(arm_title)
	var wcard := _card()
	_card_label(wcard, "Weapons (equip does not cost stamina or marks)", 15, MUTED)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 10)
	wcard.add_child(wrow)
	for wid in GameState.owned_weapons:
		var wdef := GameData.get_weapon(String(wid))
		var label := "Equipped: %s" % String(wdef.get("name", wid)) if GameState.equipped_weapon == String(wid) else "Equip %s" % String(wdef.get("name", wid))
		_add_button(wrow, label, _on_smithy_equip.bind(String(wid)), false, GameState.equipped_weapon == String(wid), 210.0)
	var acard := _card()
	_card_label(acard, "Armour", 15, MUTED)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 10)
	acard.add_child(arow)
	for aid in GameState.owned_armors:
		var adef := GameData.get_armor(String(aid))
		var label := "Equipped: %s" % String(adef.get("name", aid)) if GameState.equipped_armor == String(aid) else "Equip %s" % String(adef.get("name", aid))
		_add_button(arow, label, _on_smithy_equip.bind(String(aid)), false, GameState.equipped_armor == String(aid), 210.0)
	_with_close_button("Leave Smithy")


func _on_smithy_craft(rid: String) -> void:
	GameState.craft(rid)
	_build_smithy()
	_grab_first_focus.call_deferred()


func _on_smithy_equip(id: String) -> void:
	if GameData.get_weapon(id).size() > 0:
		GameState.equip_weapon(id)
	elif GameData.get_armor(id).size() > 0:
		GameState.equip_armor(id)
	_build_smithy()
	_grab_first_focus.call_deferred()


func smithy_craft_press(rid: String) -> void:
	if _modal_kind == "smithy":
		_on_smithy_craft(rid)


func smithy_equip_press(id: String) -> void:
	if _modal_kind == "smithy":
		_on_smithy_equip(id)


# ------------------------------------------------------------ supply box

func open_supply_box() -> void:
	if _modal_layer.visible:
		return
	_return_to_pause = false
	_build_supply_box()
	_present_modal()


func _build_supply_box() -> void:
	_begin_modal("supply_box", "Brindlewatch Supply Box", "Provisional supplies are free once per contract.")
	var card := _card()
	_card_label(card, "In the box", 22, Color(1.0, 0.84, 0.55))
	var parts: Array[String] = []
	for id in GameData.supplies:
		parts.append("%s x%d" % [GameData.item_name(String(id)), int(GameData.supplies[id])])
	_card_label(card, ", ".join(parts), 17, PARCHMENT)
	_card_label(card, "Herb Poultice heals during a 1.25 s channel. Whetstones take 2.0 s to sharpen. Snare Traps hold a limping Brambletusk; Lull Pods (2) capture it.", 15, MUTED)
	var qid := GameState.supplies_available_for()
	var active_q := GameState.active_quest_id()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	if qid != "":
		_add_button(row, "Take Provisional Supplies", _on_take_supplies, true, false)
	elif active_q == "":
		_card_label(card, "No active contract. Accept a contract at the quest board first.", 16, Color(0.95, 0.68, 0.42))
		_add_button(row, "Take Provisional Supplies", Callable(), false, true)
	else:
		_card_label(card, "Supplies already taken for this contract.", 16, MUTED)
		_add_button(row, "Supplies Taken", Callable(), false, true)
	var held := _card()
	_card_label(held, "Your pack", 22, Color(1.0, 0.84, 0.55))
	var held_parts: Array[String] = []
	for id in ["herb_poultice", "whetstone", "snare_trap", "lull_pod"]:
		held_parts.append("%s x%d" % [GameData.item_name(id), GameState.item_count(id)])
	_card_label(held, ", ".join(held_parts), 17, PARCHMENT)
	_with_close_button("Close Box")


func _on_take_supplies() -> void:
	var given := GameState.take_supplies()
	if not given.is_empty():
		_build_supply_box()
	else:
		_build_supply_box()
	_grab_first_focus.call_deferred()


func supply_take_press() -> void:
	if _modal_kind == "supply_box":
		_on_take_supplies()


# --------------------------------------------------------------- controls

const CONTROLS_BBCODE := "[font_size=22][color=#ffc76b]Gameplay[/color][/font_size]\n" \
	+ "[table=4][cell][color=#ffd98f]Action[/color][/cell][cell][color=#ffd98f]Keyboard / mouse[/color][/cell][cell][color=#ffd98f]Action[/color][/cell][cell][color=#ffd98f]Xbox gamepad[/color][/cell]\n" \
	+ "[cell]Move[/cell][cell]W A S D[/cell][cell]Move[/cell][cell]Left stick[/cell]\n" \
	+ "[cell]Camera[/cell][cell]Mouse[/cell][cell]Camera[/cell][cell]Right stick[/cell]\n" \
	+ "[cell]Sprint (hold)[/cell][cell]Left Shift[/cell][cell]Sprint (hold)[/cell][cell]LB[/cell]\n" \
	+ "[cell]Sprint (double-tap)[/cell][cell]Tap W twice[/cell][cell]Sprint (double-tap)[/cell][cell]Flick left stick forward twice[/cell]\n" \
	+ "[cell]Jump (anytime)[/cell][cell]C[/cell][cell]Jump (anytime)[/cell][cell]Left trigger[/cell]\n" \
	+ "[cell]Dodge (i-frames)[/cell][cell]Space[/cell][cell]Dodge (i-frames)[/cell][cell]B[/cell]\n" \
	+ "[cell]Tackle / clash guard[/cell][cell]Z[/cell][cell]Tackle / clash guard[/cell][cell]Keyboard Z[/cell]\n" \
	+ "[cell]Light attack[/cell][cell]Left mouse[/cell][cell]Light attack[/cell][cell]X[/cell]\n" \
	+ "[cell]Heavy attack[/cell][cell]Right mouse[/cell][cell]Heavy attack[/cell][cell]Y[/cell]\n" \
	+ "[cell]Launcher[/cell][cell]V[/cell][cell]Launcher[/cell][cell]Right trigger[/cell]\n" \
	+ "[cell]Weapon throw / recall[/cell][cell]X[/cell][cell]Weapon throw / recall[/cell][cell]Back (View)[/cell]\n" \
	+ "[cell]Hunter style (Guild / Striker / Aerial / Adept)[/cell][cell]B[/cell][cell]Hunter style[/cell][cell]Paddle 1[/cell]\n" \
	+ "[cell]Charge-and-dash finisher[/cell][cell]Hold / release F[/cell][cell]Charge-and-dash finisher[/cell][cell]Hold / release RB[/cell]\n" \
	+ "[cell]Interact / deathblow / carve / climb / vault[/cell][cell]E[/cell][cell]Interact / deathblow / confirm[/cell][cell]A[/cell]\n" \
	+ "[cell]Swap owned weapon[/cell][cell]Tab[/cell][cell]Swap owned weapon[/cell][cell]L3 (press left stick)[/cell]\n" \
	+ "[cell]Lock-on camera[/cell][cell]Q[/cell][cell]Lock-on camera[/cell][cell]R3 (press right stick)[/cell]\n" \
	+ "[cell]Heal (Herb Poultice)[/cell][cell]R[/cell][cell]Heal[/cell][cell]D-pad Up[/cell]\n" \
	+ "[cell]Sharpen (Whetstone)[/cell][cell]T[/cell][cell]Sharpen[/cell][cell]D-pad Down[/cell]\n" \
	+ "[cell]Place Snare Trap[/cell][cell]G[/cell][cell]Place Snare Trap[/cell][cell]D-pad Left[/cell]\n" \
	+ "[cell]Throw Lull Pod[/cell][cell]H[/cell][cell]Throw Lull Pod[/cell][cell]D-pad Right[/cell]\n" \
	+ "[cell]Controls screen[/cell][cell]F1[/cell][cell]Controls screen[/cell][cell]Share / Pause menu[/cell]\n" \
	+ "[cell]Pause menu[/cell][cell]Esc[/cell][cell]Pause menu[/cell][cell]Start (Menu)[/cell]\n" \
	+ "[cell]Quick save / load[/cell][cell]F5 / F9[/cell][cell]Save / load[/cell][cell]Pause menu[/cell]\n" \
	+ "[/table]\n[font_size=22][color=#ffc76b]Hunt notes[/color][/font_size]\n" \
	+ "• Dodge has i-frames from 0.05 s to 0.40 s. Dodge into an attack, then strike for a counter hit (shown on screen).\n" \
	+ "• Press light or heavy during an attack to buffer it into the next combo move. Dodge cancels an attack from mid-active onward.\n" \
	+ "• Hold the finisher key to charge. Release to dash. The dash has super armour, but you still take damage.\n" \
	+ "• Parry: a heavy attack timed just before a monster hit shows \"Parry!\" and builds posture. Full posture opens a Deathblow (E / A).\n" \
	+ "• Red telegraphs are unblockable by a normal parry. Dodge them, or tackle a heavy or aerial red attack into a struggle. Tackle (Z) into a charge, dash, heavy or aerial attack to start a struggle; press Parry (RMB / Y) or Attack to overpower and counter. Each attack finishes its active swing before the next action; attacks switch to first person so you can aim the hit zone with the mouse or right stick.\n" \
	+ "• Launcher (V / right trigger) lifts the monster. Follow with air light/heavy attacks. Swap weapons in combat with Tab / L3.\n" \
	+ "• Mount: land an air attack on a weak point (head). A mount gauge appears. Press light attack (LMB / X) while the gauge says PRESS ATTACK to fill it. A full gauge is a takedown: heavy damage plus posture. If the gauge empties you are thrown off, and the beast cannot be ridden again for a few seconds.\n" \
	+ "• Hunter styles (B / Paddle 1): Guild is balanced and has two arts. Striker has three arts, a shorter dodge and a longer reach combo. Aerial has one art, a hopping dodge and stronger air attacks with a second air jump. Adept has two arts and a very short dodge whose evade opens a long counter window. The active style is shown in the vitals.\n" \
	+ "• Hunter arts: hold F / RB to charge the finisher (art 1). Tap F / RB for Woundbreaker (art 2, posture burst) when the style has two or more arts. With three arts (Striker), pressing F / RB in the air dives with Skyfang instead of the slam.\n" \
	+ "• Weapon throw (X / Back) hits a nearby target and recalls the weapon. The style rank rises with varied moves.\n" \
	+ "• Jump anytime with C / left trigger. Airborne special becomes a landing slam with shockwave.\n" \
	+ "• Sprint attacks (hold Shift), dash attacks, and jump attacks deal more damage and show feedback.\n" \
	+ "• Charge finishers cost 25 stamina (Mirecleaver) or 20 (Thornhook Pair) and then recharge for 6 s. Every landed hit shaves 0.2 s off that wait. The ART READY tag in the vitals shows when the finisher is up again.\n" \
	+ "• Sharpness: Keen >=60% x1.15, Honed >=30% x1.0, Dull x0.8, Blunt x0.6. Hits spend sharpness.\n" \
	+ "• Heal takes 1.25 s and restores 48 health. Sharpen takes 2.0 s and restores all sharpness. Hits interrupt both.\n" \
	+ "• Head hits deal x1.55, body x1.0, tail x0.8. Break the tail to stop Tail Sweep and carve a bonus shard.\n" \
	+ "• When Brambletusk limps, place a Snare Trap in its path. While it is snared, land two Lull Pods to capture it, or keep attacking to slay it.\n" \
	+ "• Climb the scout ladder in Brindlewatch with Interact, move forward/back to climb, and mantle at the top.\n" \
	+ "• Vault the fallen log on the trail with Interact.\n" \
	+ "[font_size=22][color=#ffc76b]Menus[/color][/font_size]\n" \
	+ "Arrows / left stick or mouse: move focus.  Enter / A or click: confirm.  Esc / B: back or close.\n"


func open_controls(from_pause: bool = false) -> void:
	if _modal_layer.visible:
		return
	_return_to_pause = from_pause
	_begin_modal("controls", "Controls", "Keyboard and mouse, plus Xbox gamepad. Menus: arrows / D-pad to move, Enter / A to confirm, Esc / B to go back.")
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.text = CONTROLS_BBCODE
	rt.custom_minimum_size = Vector2(730, 330)
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rt.add_theme_font_size_override("normal_font_size", 15)
	rt.add_theme_color_override("default_color", PARCHMENT)
	rt.fit_content = false
	rt.scroll_active = true
	_modal_body.add_child(rt)
	_with_close_button("Back")
	_present_modal()


# ------------------------------------------------------------------ pause

func open_pause() -> void:
	_return_to_pause = false
	_begin_modal("pause", "Paused", "Brindlewatch hunt log — your progress is safe at the lodge.")
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_modal_body.add_child(box)
	_add_button(box, "Resume", close_modal, true, false, 520.0)
	_add_button(box, "Save Game", _on_pause_save, false, false, 520.0)
	_add_button(box, "Load Last Save", _on_pause_load, false, false, 520.0)
	_add_button(box, "Controls", _on_pause_controls, false, false, 520.0)
	var fp_toggle := CheckButton.new()
	fp_toggle.text = "First-Person Attack Camera"
	fp_toggle.button_pressed = player != null and is_instance_valid(player) and player.first_person_attack_cam
	fp_toggle.custom_minimum_size = Vector2(520.0, 44.0)
	fp_toggle.focus_mode = Control.FOCUS_ALL
	_style_button(fp_toggle, false)
	fp_toggle.toggled.connect(_on_toggle_first_person_attack_cam)
	box.add_child(fp_toggle)
	_focusables.append(fp_toggle)
	_add_button(box, "Quit to Desktop", _on_pause_quit, false, false, 520.0)
	var note := _label(_pause_note, 15, MUTED, 0)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(520, 0)
	box.add_child(note)
	_with_close_button("Close")
	_present_modal()


func _on_toggle_first_person_attack_cam(enabled: bool) -> void:
	if player != null and is_instance_valid(player) and player.has_method("set_first_person_attack_cam"):
		player.set_first_person_attack_cam(enabled)


func _on_pause_save() -> void:
	request_save.emit()


func set_pause_note(text: String) -> void:
	_pause_note = text
	if _modal_kind == "pause" and _modal_layer.visible:
		open_pause()


func _on_pause_load() -> void:
	close_modal()
	request_load.emit()


func _on_pause_controls() -> void:
	close_modal()
	_return_to_pause = true
	open_controls(true)


func _on_pause_quit() -> void:
	request_quit.emit()


# ------------------------------------------------------------- HUD updates

func _process(delta: float) -> void:
	_hint_time += delta
	if _hud != null and _hint_label != null:
		if _hint_time > 16.0 and _hint_label.visible:
			_hint_label.visible = false
	if player == null or not is_instance_valid(player):
		return
	_fps_label.text = "%d FPS  ·  1280x720  ·  Vulkan" % Engine.get_frames_per_second()
	_location_label.text = _location_text(player.global_position)

	# Vitals.
	_hp_bar.max_value = player.max_hp
	_hp_bar.value = player.hp
	_hp_label.text = "%d / %d" % [int(round(player.hp)), int(round(player.max_hp))]
	_hp_fill.bg_color = Color(0.85, 0.32, 0.24) if player.hp / maxf(player.max_hp, 1.0) < 0.32 else Color(0.74, 0.27, 0.22)
	_stamina_bar.value = player.stamina
	_stamina_fill.bg_color = Color(0.42, 0.42, 0.34) if player.exhausted else Color(0.86, 0.72, 0.30)
	_style_bar.value = player.style
	_style_label.text = "%s %s" % [player.get_style_name().to_upper(), String(player.style_rank)]
	var slots: int = player.get_art_slots()
	var art_text := "ARTS %d READY" % slots if player.get_special_ready() else "ARTS %d · %.1fs" % [slots, player.special_cd]
	if _finisher_label.text != art_text:
		_finisher_label.text = art_text
		_finisher_label.add_theme_color_override("font_color", AMBER if player.get_special_ready() else MUTED)
	_style_fill.bg_color = Color(0.95, 0.62, 0.22) if player.style_rank in ["S", "SS", "SSS"] else Color(0.45, 0.85, 1.0)

	var wdef := GameData.get_weapon(GameState.equipped_weapon)
	_weapon_label.text = String(wdef.get("name", "Weapon"))
	var cls := String(wdef.get("class", ""))
	var cls_label := "Greataxe" if cls == "greataxe" else ("Dual Blades" if cls == "dual_blades" else cls.capitalize())
	_weapon_label.text += "  ·  " + cls_label
	_armor_label.text = String(GameData.get_armor(GameState.equipped_armor).get("name", "Armour"))
	var tier := GameState.sharpness_tier()
	_sharp_bar.value = GameState.sharpness_ratio() * 100.0
	_sharp_fill.bg_color = tier["color"]
	_sharp_label.text = "%s x%.2f  (%d%%)" % [String(tier["label"]), float(tier["mult"]), int(round(GameState.sharpness_ratio() * 100.0))]
	_sharp_label.add_theme_color_override("font_color", tier["color"])
	_items_label.text = "R Poultice x%d   T Whetstone x%d   G Snare Trap x%d   H Lull Pod x%d" % [
		GameState.item_count("herb_poultice"), GameState.item_count("whetstone"),
		GameState.item_count("snare_trap"), GameState.item_count("lull_pod")]

	# Prompt / context hint.
	var prompt := player.get_prompt_text()
	if prompt == "" and player.state == player.S_FREE and monster != null and is_instance_valid(monster):
		if monster.state == Monster.S_TRAPPED and player.global_position.distance_to(monster.global_position) <= 10.5 and GameState.item_count("lull_pod") > 0:
			prompt = "Throw Lull Pod (%d / %d)  [H / D-pad Right]" % [monster.pods_applied, int(monster.data.get("capture_pods", 2))]
	if prompt != "":
		_prompt_panel.visible = true
		_prompt_label.text = ("[E / A]  " + prompt) if not prompt.contains("[") else prompt
	else:
		_prompt_panel.visible = false

	# Struggle prompt.
	if _struggle_prompt != null:
		var struggling: bool = player.has_method("is_struggling") and player.is_struggling()
		_struggle_prompt.visible = struggling
		if struggling:
			var remaining := maxf(0.0, 1.0 - float(player.state_t) / 1.15)
			_struggle_prompt.text = "STRUGGLE!  PARRY (RMB / Y) or ATTACK to overpower  %.1fs" % remaining

	# Mount gauge.
	if _mount_box != null:
		var mounting: bool = player.has_method("is_mounting") and player.is_mounting()
		_mount_box.visible = mounting
		if mounting:
			_mount_bar.value = player.get_mount_ratio() * 100.0
			if player.mount_window_open:
				_mount_label.text = "MOUNT  —  PRESS ATTACK NOW!"
				_mount_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.38))
			else:
				_mount_label.text = "MOUNT GAUGE  %d%%  ·  hold on" % int(round(player.get_mount_ratio() * 100.0))
				_mount_label.add_theme_color_override("font_color", AMBER)

	# Charge bar.
	if player.state == player.S_SPECIAL_CHARGE:
		_charge_box.visible = true
		var move_name := String(player.current_move.get("name", "Finisher")).to_upper()
		_charge_label.text = "%s  —  %d%%  —  RELEASE!" % [move_name, int(round(player.get_charge_ratio() * 100.0))]
		_charge_bar.value = player.get_charge_ratio() * 100.0
	else:
		_charge_box.visible = false

	# Quest tracker.
	var qid := ""
	for q in GameState.quests:
		if String(GameState.quests[q]) != "turned_in":
			qid = String(q)
			break
	if qid == "":
		qid = String(GameState.quests.keys()[0]) if not GameState.quests.is_empty() else ""
	if qid != "":
		var q := GameData.get_quest(qid)
		_quest_title.text = String(q.get("title", qid))
		var status := String(GameState.quests.get(qid, "available"))
		match status:
			"available":
				_quest_status.text = "AVAILABLE — read the quest board in Brindlewatch."
				_quest_status.add_theme_color_override("font_color", MUTED)
			"active":
				var mode_hint := "Slay or capture Brambletusk in Mossfang Glade."
				if monster != null and is_instance_valid(monster):
					if monster.state == Monster.S_DEAD:
						mode_hint = "Carcass ready. Carve it (%d left), then return to Brindlewatch." % monster.carves_left
					elif monster.state == Monster.S_CAPTURED:
						mode_hint = "Captured! Return to the quest board to claim the reward."
				_quest_status.text = "HUNTING — " + mode_hint
				_quest_status.add_theme_color_override("font_color", TEAL)
			"complete":
				_quest_status.text = "READY TO TURN IN — claim the reward at the quest board."
				_quest_status.add_theme_color_override("font_color", GOOD)
			_:
				_quest_status.text = "COMPLETE — forge better gear at the smithy."
				_quest_status.add_theme_color_override("font_color", MUTED)
		_marks_label.text = "Marks: %d" % GameState.marks

	# Boss bar.
	if monster != null and is_instance_valid(monster) and _boss_panel != null:
		var q_active := GameState.active_quest_for_monster(monster.monster_id) != ""
		var dist := player.global_position.distance_to(monster.global_position)
		var show_boss := monster.state != Monster.S_CAPTURED and (q_active or dist < 34.0)
		_boss_panel.visible = show_boss
		if show_boss:
			_boss_bar.max_value = monster.max_hp
			_boss_bar.value = monster.hp
			_boss_fill.bg_color = Color(0.55, 0.88, 0.72) if monster.state == Monster.S_TRAPPED else (Color(0.92, 0.28, 0.18) if monster.enraged else Color(0.86, 0.42, 0.22))
			_posture_bar.max_value = monster.posture_max
			_posture_bar.value = monster.posture
			_posture_fill.bg_color = Color(1.0, 0.3, 0.2) if monster.posture_broken else Color(0.95, 0.58, 0.22)
			_posture_label.text = "BREAK!" if monster.posture_broken else "POSTURE"
			var parts: Array[String] = []
			if monster.posture_broken:
				parts.append("POSTURE BROKEN — DEATHBLOW")
			if monster.tail_broken:
				parts.append("Tail severed")
			else:
				parts.append("Tail %d/%d" % [int(round(monster.tail_hp)), int(round(monster.tail_max_hp))])
			parts.append("ENRAGED" if monster.enraged else "Calm")
			if monster.state == Monster.S_DEAD:
				parts.append("Slain")
			elif monster.state == Monster.S_CAPTURED:
				parts.append("Captured")
			elif monster.state == Monster.S_TRAPPED:
				parts.append("SNARED  Lull Pods %d/%d" % [monster.pods_applied, int(monster.data.get("capture_pods", 2))])
			elif monster.hp / monster.max_hp <= float(monster.data.get("retreat_threshold", 0.22)):
				parts.append("LIMPING")
			elif monster.state == Monster.S_ATTACK:
				parts.append(String(monster.current_attack.get("name", "Attacking")).to_upper() + "!")
			_boss_status.text = "  ·  ".join(parts)
			_boss_status.add_theme_color_override("font_color", DANGER if monster.enraged else Color(0.9, 0.86, 0.76))
		# while the smithy or a menu has hidden the HUD, the modal layer covers it.


func _location_text(pos: Vector3) -> String:
	if pos.z > 5.5:
		return "BRINDLEWATCH"
	if pos.z > -36.5:
		return "THE OLD TRAIL"
	return "MOSSFANG GLADE"


func clear_toasts() -> void:
	if _toast_box == null:
		return
	for child in _toast_box.get_children():
		_toast_box.remove_child(child)
		child.queue_free()
	_last_toast = ""


func _on_message(text: String, color: Color) -> void:
	if _toast_box == null:
		return
	# The mount prompt must be readable on its own; older attack hints would cover it.
	if text.begins_with("MOUNTED!"):
		clear_toasts()
	# Collapse duplicate consecutive messages.
	if text == _last_toast and _toast_box.get_child_count() > 0:
		var last := _toast_box.get_child(_toast_box.get_child_count() - 1)
		if is_instance_valid(last) and last is Label and last.text == text:
			last.modulate.a = 1.0
			return
	_last_toast = text
	while _toast_box.get_child_count() >= 5:
		var old := _toast_box.get_child(0)
		_toast_box.remove_child(old)
		old.queue_free()
	var l := _label(text, 20, color, 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(660, 0)
	l.modulate.a = 1.0
	_toast_box.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 1.4)
	tw.tween_callback(l.queue_free)

