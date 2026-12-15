extends SceneTree
## Screenshots of the Options screen and of the Armoury's build sliders
## (needs a display, e.g. xvfb-run).
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_options.gd -- <folder>
## Uses its own save files, never your options or designs.

var out := "/tmp/shots_options"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await process_frame
	GameSettings.save_path = "user://shot_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.save_path))
	GameSettings.forget_loaded()
	Designs.save_path = "user://shot_designs.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	Designs.forget_loaded()
	Designs.resume_level = -1

	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await frames(20)
	await shot("menu")
	menu.queue_free()
	await frames(2)

	var o = load("res://scenes/options.tscn").instantiate()
	root.add_child(o)
	await frames(30)
	await shot("options")
	o.close_slider.value = 6
	o.turn_check.button_pressed = false
	await frames(10)
	await shot("options_chunky")
	o.close_slider.value = 1
	await frames(10)
	await shot("options_sharp")
	o.defaults()
	o.queue_free()
	await frames(2)

	var a = load("res://scenes/armoury.tscn").instantiate()
	root.add_child(a)
	await frames(5)
	a.cam.auto_turn = 0.0
	a.cam.yaw = 200.0
	a.finish_rating()
	await frames(30)
	await shot("armoury_usual_build")
	a.set_stat("strength", 1.5)
	a.set_stat("toughness", 1.45)
	a.set_stat("agility", 0.85)
	a.finish_rating()
	await frames(30)
	await shot("armoury_strong")
	a.set_stat("strength", 0.7)
	a.set_stat("toughness", 0.75)
	a.set_stat("agility", 1.5)
	a.finish_rating()
	await frames(30)
	await shot("armoury_quick")
	a.queue_free()
	await frames(2)

	# Four builds side by side, all with the same gear and face.
	var lineup := _lineup()
	root.add_child(lineup)
	await frames(30)
	await shot("builds_lineup")
	lineup.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.save_path))
	quit()


## weak, average, strong and tough, quick: [label, strength, agility, toughness]
func _lineup() -> Control:
	var builds := [["weak, frail", 0.7, 0.95, 0.7], ["average", 1.0, 1.0, 1.0],
			["very strong, very tough", 1.5, 0.9, 1.5], ["very quick", 0.95, 1.5, 0.9]]
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var view := RetroView.new()
	c.add_child(view)
	var world := Node3D.new()
	view.viewport.add_child(world)
	world.add_child(Arena.new())
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.fov = 50.0
	cam.transform = Transform3D.IDENTITY.looking_at(Vector3(0, -0.15, -4.4), Vector3.UP).translated(Vector3(0, 1.1, 4.4))
	cam.make_current()
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.0, 2.5)
	lamp.omni_range = 8.0
	lamp.light_energy = 1.2
	world.add_child(lamp)
	var d := Designs.standard("swordsman", 5)
	d["shield"] = ""
	d["armour"] = {"feet": ["boots", ""]}
	for i in builds.size():
		var b: Array = builds[i]
		d["build"] = {"strength": b[1], "agility": b[2], "toughness": b[3]}
		var s := Designs.preview_soldier(d)
		var m := FighterModel.new()
		world.add_child(m)
		m.build(s)
		m.position = Vector3(-2.1 + 1.4 * i, 0, 0)
		m.rotation.y = PI
		m.update(0.0, 0.0)
		var l := Label.new()
		l.text = b[0]
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_color_override("font_color", Color("#e0a44a"))
		l.add_theme_color_override("font_shadow_color", Color.BLACK)
		l.position = Vector2(110 + 290 * i, 640)
		c.add_child(l)
	return c
