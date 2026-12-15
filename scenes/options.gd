extends Control
## The Options screen (from the main menu): screen mode and resolution, how
## chunky the pixels are, and whether the camera turns by itself. Every change
## is used at once and saved (see ui/game_settings.gd). The arena behind the
## panel shows the pixel size and the turning camera as you change them.

const GOLD := Color("#e0a44a")
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")

var view: RetroView
var cam: OrbitCamera
var models: Array[FighterModel] = []
var _clock := 0.0
var _screen := Vector2i.ZERO
var _res_list: Array[Vector2i] = []

var mode_option: OptionButton
var res_option: OptionButton
var res_hint: Label
var close_slider: HSlider
var close_value: Label
var field_slider: HSlider
var field_value: Label
var turn_check: CheckBox
var speed_slider: HSlider
var speed_value: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Engine.time_scale = 1.0
	view = RetroView.new()
	add_child(view)
	var world := Node3D.new()
	view.viewport.add_child(world)
	world.add_child(Arena.new())
	cam = OrbitCamera.new()
	world.add_child(cam)
	cam.distance = 4.6
	cam.pitch = -8.0
	cam.yaw = 40.0
	cam.auto_turn = 14.0
	cam.target = Vector3(0.7, 1.0, 0)
	cam.make_current()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var types := ["swordsman", "berserker"]
	for i in 2:
		var s := UnitFactory.make(types[i], i, rng)
		var m := FighterModel.new()
		world.add_child(m)
		m.build(s)
		m.position = Vector3(-0.2 + 1.8 * i, 0, 0)
		m.look_at(Vector3(1.6 - 1.8 * i, 0, 0), Vector3.UP)
		models.append(m)
	_screen = DisplayServer.screen_get_size(get_window().current_screen)
	_build_ui()
	show_values()


# ============================================================ changing options

func set_fullscreen(on: bool) -> void:
	GameSettings.set_value("fullscreen", on)
	GameSettings.apply_window(get_window())
	show_values()


func set_resolution(r: Vector2i) -> void:
	GameSettings.set_value("resolution", r)
	GameSettings.apply_window(get_window())
	show_values()


## kind: "close" or "field". The arena behind shows that pixel size.
func set_pixels(kind: String, size: int) -> void:
	GameSettings.set_pixel_size(kind, size)
	view.pixel_size = GameSettings.pixel_size(kind)
	show_values()


func set_auto_turn(on: bool) -> void:
	GameSettings.set_value("auto_turn", on)
	show_values()


func set_turn_speed(v: float) -> void:
	GameSettings.set_value("turn_speed", v)
	show_values()


func defaults() -> void:
	var was_full: bool = GameSettings.value("fullscreen")
	var was_res: Vector2i = GameSettings.value("resolution")
	GameSettings.reset()
	if was_full != bool(GameSettings.value("fullscreen")) or was_res != GameSettings.value("resolution"):
		GameSettings.apply_window(get_window())
	view.pixel_size = GameSettings.pixel_size("close")
	show_values()


func go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# ============================================================ showing them

## Sets every control to the saved options (without sending change signals).
func show_values() -> void:
	var full: bool = GameSettings.value("fullscreen")
	mode_option.select(1 if full else 0)
	_res_list = GameSettings.resolutions_for(_screen)
	res_option.clear()
	for r in _res_list:
		res_option.add_item(GameSettings.resolution_text(r, _screen))
	res_option.select(maxi(0, _res_list.find(GameSettings.value("resolution"))))
	if full:
		res_hint.text = "Full screen draws the game at this size and stretches it to fit your monitor. Monitor is the sharpest; smaller sizes make the buttons and text bigger and run faster."
	else:
		res_hint.text = "The size of the game window. F11 or Alt+Enter switches to full screen at any time."
	var pc := GameSettings.pixel_size("close")
	var pf := GameSettings.pixel_size("field")
	close_slider.set_value_no_signal(pc)
	field_slider.set_value_no_signal(pf)
	close_value.text = _pixel_text(pc)
	field_value.text = _pixel_text(pf)
	var on: bool = GameSettings.value("auto_turn")
	turn_check.set_pressed_no_signal(on)
	var sp := float(GameSettings.value("turn_speed"))
	speed_slider.set_value_no_signal(sp)
	speed_slider.editable = on
	speed_value.text = ("%sx" % str(snappedf(sp, 0.01))) if on else "off"
	speed_value.add_theme_color_override("font_color", TEXT if on else DIM)


static func _pixel_text(n: int) -> String:
	if n == 1:
		return "1 (sharp)"
	return "%d (%dx%d)" % [n, n, n]


# ============================================================ building the screen

func _build_ui() -> void:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.055, 0.045, 0.88)
	sb.border_color = Color(0.3, 0.22, 0.14, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(40, 30)
	panel.custom_minimum_size = Vector2(500, 0)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	panel.add_child(box)
	var title := _label(box, "OPTIONS", GOLD, 40)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	_hint(box, "Changes are used at once and saved for next time.")

	_heading(box, "Screen")
	mode_option = OptionButton.new()
	mode_option.add_item("Window")
	mode_option.add_item("Full screen")
	mode_option.item_selected.connect(func(i: int) -> void: set_fullscreen(i == 1))
	_row(box, "Display", mode_option, null)
	res_option = OptionButton.new()
	res_option.item_selected.connect(func(i: int) -> void: set_resolution(_res_list[i]))
	_row(box, "Resolution", res_option, null)
	res_hint = _hint(box, "")

	_heading(box, "Pixels")
	close_slider = _slider(GameSettings.PIXEL_MIN, GameSettings.PIXEL_MAX, 1)
	close_slider.value_changed.connect(func(v: float) -> void: set_pixels("close", int(v)))
	close_value = _value_label()
	_row(box, "Arena, menu, Armoury", close_slider, close_value)
	field_slider = _slider(GameSettings.PIXEL_MIN, GameSettings.PIXEL_MAX, 1)
	field_slider.value_changed.connect(func(v: float) -> void: set_pixels("field", int(v)))
	field_value = _value_label()
	_row(box, "Battlefield", field_slider, field_value)
	_hint(box, "How big each game pixel is on screen: 1 is sharp, 6 is very chunky. The P key changes it in any scene too.")

	_heading(box, "Camera")
	turn_check = CheckBox.new()
	turn_check.text = "Camera turns by itself"
	turn_check.focus_mode = Control.FOCUS_NONE
	turn_check.add_theme_color_override("font_color", TEXT)
	turn_check.toggled.connect(set_auto_turn)
	box.add_child(turn_check)
	speed_slider = _slider(GameSettings.TURN_MIN, GameSettings.TURN_MAX, 0.25)
	speed_slider.value_changed.connect(set_turn_speed)
	speed_value = _value_label()
	_row(box, "Turn speed", speed_slider, speed_value)
	_hint(box, "In the menu, the duel arena and the Armoury the camera slowly circles the fighters while you leave the mouse alone.")

	box.add_child(_gap(6))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	for spec in [["Back", go_back], ["Defaults", defaults]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(140, 36)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(spec[1])
		buttons.add_child(b)


func _heading(parent: Control, text: String) -> void:
	parent.add_child(_gap(4))
	_label(parent, text, GOLD, 20)


func _row(parent: Control, text: String, control: Control, value: Label) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var l := _label(row, text, TEXT, 15)
	l.custom_minimum_size = Vector2(170, 0)
	control.custom_minimum_size = Vector2(210, 0)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.focus_mode = Control.FOCUS_NONE
	row.add_child(control)
	if value != null:
		row.add_child(value)


func _slider(lo: float, hi: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.tick_count = int(round((hi - lo) / step)) + 1 if (hi - lo) / step <= 12 else 0
	s.ticks_on_borders = true
	return s


func _value_label() -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", TEXT)
	l.add_theme_font_size_override("font_size", 15)
	l.custom_minimum_size = Vector2(80, 0)
	return l


func _label(parent: Control, text: String, colour: Color, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _hint(parent: Control, text: String) -> Label:
	var l := _label(parent, text, DIM, 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(468, 0)
	return l


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _process(delta: float) -> void:
	_clock += delta
	for m in models:
		m.update(_clock, delta)


func _gui_input(event: InputEvent) -> void:
	if cam.handle_input(event):
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		go_back()
