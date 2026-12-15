extends Control
## Title screen. The arena turns slowly in the background.

const CONCEPT := preload("res://art/concept_levy.jpg")

var view: RetroView
var cam: OrbitCamera
var models: Array[FighterModel] = []
var _clock := 0.0


func _ready() -> void:
	# "-- --selftest" on the command line: run the built-in check instead
	# (only builds that include tests/ have it, see tests/selftest.gd).
	if OS.get_cmdline_user_args().has("--selftest") and ResourceLoader.exists("res://tests/selftest.tscn"):
		get_tree().change_scene_to_file.call_deferred("res://tests/selftest.tscn")
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Engine.time_scale = 1.0
	Designs.resume_level = -1
	Designs.from_armoury = false
	view = RetroView.new()
	add_child(view)
	var world := Node3D.new()
	view.viewport.add_child(world)
	world.add_child(Arena.new())
	cam = OrbitCamera.new()
	world.add_child(cam)
	cam.distance = 5.5
	cam.pitch = -10.0
	cam.auto_turn = 7.0
	cam.target = Vector3(0, 1.0, 0)
	cam.make_current()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var types := ["levy", "knight"]
	for i in 2:
		var s := UnitFactory.make(types[i], i, rng)
		var m := FighterModel.new()
		world.add_child(m)
		m.build(s)
		m.position = Vector3(-0.9 + 1.8 * i, 0, 0)
		m.look_at(Vector3(0.9 - 1.8 * i, 0, 0), Vector3.UP)
		models.append(m)
	_build_ui()


func _build_ui() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 545.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var box := VBoxContainer.new()
	box.position = Vector2(56, 40)
	box.add_theme_constant_override("separation", 9)
	add_child(box)
	var title := Label.new()
	title.text = "GAME3D"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("#e0a44a"))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_x", 4)
	title.add_theme_constant_override("shadow_offset_y", 4)
	box.add_child(title)
	var sub := Label.new()
	sub.text = "An autobattler: buy an army, place it, and watch the dice decide"
	sub.add_theme_color_override("font_color", Color("#dccfb4"))
	box.add_child(sub)
	box.add_child(_gap(10))
	_button(box, "Campaign", "Eight battles. Buy regiments with your gold, place them, fight, try again.",
			"res://scenes/campaign.tscn")
	_button(box, "Armoury", "The character editor: give your own regiments weapons, shields and armour.",
			"res://scenes/armoury.tscn")
	_button(box, "Quick battle", "Two armies of up to 1500 a side. Pick the sizes and units and watch.",
			"res://scenes/battle.tscn")
	_button(box, "Watch a duel", "Two soldiers fight. Every blow and every cut comes from the combat dice.",
			"res://scenes/duel.tscn")
	_button(box, "Blade mode", "Drag the mouse to cut anything along a line, at any angle.",
			"res://scenes/blade.tscn")
	_button(box, "Combat simulator (text)", "The Step 1 fight-log simulator: duels, skirmishes, big battles.",
			"res://ui/main.tscn")
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 8)
	box.add_child(last)
	var sheet := Button.new()
	sheet.text = "Character sheet"
	sheet.tooltip_text = "A person's card: their whole body, every wound, and what they can still do. Try cutting off a finger."
	sheet.custom_minimum_size = Vector2(156, 36)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.focus_mode = Control.FOCUS_NONE
	sheet.pressed.connect(func() -> void:
		BodyProfile.to_show = []
		BodyProfile.back_to = ""
		get_tree().change_scene_to_file("res://scenes/character_sheet.tscn"))
	last.add_child(sheet)
	var options := Button.new()
	options.text = "Options"
	options.tooltip_text = "Screen size, full screen, pixel size and the turning camera."
	options.custom_minimum_size = Vector2(100, 36)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.focus_mode = Control.FOCUS_NONE
	options.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/options.tscn"))
	last.add_child(options)
	var quit := Button.new()
	quit.text = "Quit"
	quit.custom_minimum_size = Vector2(100, 36)
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit.focus_mode = Control.FOCUS_NONE
	quit.pressed.connect(func() -> void: get_tree().quit())
	last.add_child(quit)
	# The concept art in the corner.
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	frame.position = Vector2(-250, -250)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.055, 0.045, 0.85)
	sb.set_content_margin_all(6)
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)
	var fbox := VBoxContainer.new()
	frame.add_child(fbox)
	var pic := TextureRect.new()
	pic.texture = CONCEPT
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(228, 190)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fbox.add_child(pic)
	var cap := Label.new()
	cap.text = "Concept art: the levy"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_color_override("font_color", Color("#8a8072"))
	cap.add_theme_font_size_override("font_size", 12)
	fbox.add_child(cap)


func _button(parent: Control, text: String, hint: String, scene: String) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 40)
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: get_tree().change_scene_to_file(scene))
	parent.add_child(b)
	var l := Label.new()
	l.text = hint
	l.add_theme_color_override("font_color", Color("#8a8072"))
	l.add_theme_font_size_override("font_size", 13)
	parent.add_child(l)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _process(delta: float) -> void:
	_clock += delta
	for m in models:
		m.update(_clock, delta)
