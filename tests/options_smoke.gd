extends SceneTree
## Checks the Options screen and the saved options without a window:
## options are saved and load back, broken values are cleaned up, the pixel
## size reaches every 3D view (and the P key remembers it), the turning
## camera follows the on/off switch and the speed, and the menu opens the
## Options screen.
##   godot --headless --path . --script res://tests/options_smoke.gd
## Uses its own save file (user://test_settings.cfg), never your options.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	GameSettings.save_path = "user://test_settings.cfg"
	var file := ProjectSettings.globalize_path(GameSettings.save_path)
	DirAccess.remove_absolute(file)
	GameSettings.forget_loaded()

	# Defaults: what the game looked like before there were options.
	check(GameSettings.pixel_size("close") == 3 and GameSettings.pixel_size("field") == 2, "default pixel sizes 3 and 2")
	check(GameSettings.turn_factor() == 1.0, "the camera turns by itself by default")
	check(GameSettings.value("resolution") == Vector2i(1280, 720) and not GameSettings.value("fullscreen"), "default: a 1280 x 720 window")

	# Saved and loaded back.
	GameSettings.set_value("pixel_close", 5)
	GameSettings.set_value("pixel_field", 1)
	GameSettings.set_value("fullscreen", true)
	GameSettings.set_value("resolution", Vector2i(1600, 900))
	GameSettings.set_value("auto_turn", false)
	GameSettings.set_value("turn_speed", 2.5)
	GameSettings.forget_loaded()
	check(GameSettings.pixel_size("close") == 5 and GameSettings.pixel_size("field") == 1, "pixel sizes load back")
	check(GameSettings.value("fullscreen") == true and GameSettings.value("resolution") == Vector2i(1600, 900), "screen mode and resolution load back")
	check(GameSettings.value("auto_turn") == false and is_equal_approx(GameSettings.value("turn_speed"), 2.5), "camera options load back")
	check(GameSettings.turn_factor() == 0.0, "switched off, the camera does not turn")

	# Broken or hand-edited files don't break anything.
	var cf := ConfigFile.new()
	cf.set_value("options", "pixel_close", 99)
	cf.set_value("options", "pixel_field", "lots")
	cf.set_value("options", "fullscreen", "yes")
	cf.set_value("options", "resolution", Vector2i(10, 10))
	cf.set_value("options", "turn_speed", -4.0)
	cf.save(GameSettings.save_path)
	GameSettings.forget_loaded()
	check(GameSettings.pixel_size("close") == GameSettings.PIXEL_MAX, "too big a pixel size is cut down (%d)" % GameSettings.pixel_size("close"))
	check(GameSettings.pixel_size("field") == 2, "a pixel size that isn't a number falls back to the default")
	check(GameSettings.value("fullscreen") == false, "a broken full screen value falls back to a window")
	check(GameSettings.value("resolution") == Vector2i(640, 360), "a tiny resolution is raised to the smallest allowed")
	check(is_equal_approx(GameSettings.value("turn_speed"), GameSettings.TURN_MIN), "a negative turn speed is raised to the slowest")
	GameSettings.reset()
	check(GameSettings.pixel_size("close") == 3 and GameSettings.turn_factor() == 1.0, "Defaults puts everything back")

	# The resolution list.
	var list := GameSettings.resolutions_for(Vector2i(1920, 1080))
	check(list[0] == GameSettings.NATIVE, "the monitor's own size comes first")
	check(Vector2i(1920, 1080) in list and not Vector2i(2560, 1440) in list, "only sizes that fit the monitor are offered")
	check(GameSettings.resolution_text(GameSettings.NATIVE, Vector2i(1920, 1080)) == "Monitor (1920 x 1080)", "the monitor entry names its size")

	# Pixel sizes reach the 3D views; the P key remembers its choice.
	GameSettings.set_value("pixel_close", 4)
	GameSettings.set_value("pixel_field", 1)
	var v := RetroView.new()
	check(v.pixel_size == 4 and v.stretch_shrink == 4, "a new view uses the close-up pixel size")
	v.kind = "field"
	check(v.pixel_size == 1, "a battlefield view uses the battlefield pixel size")
	v.cycle_pixels()
	check(v.pixel_size == 2 and GameSettings.pixel_size("field") == 2, "P changes the battlefield pixel size and saves it")
	v.kind = "close"
	for i in 3:
		v.cycle_pixels()
	check(v.pixel_size == 1 and GameSettings.pixel_size("close") == 1, "P goes round from 6 back to 1 (%d)" % v.pixel_size)
	v.free()
	GameSettings.reset()

	# The turning camera.
	var cam := OrbitCamera.new()
	root.add_child(cam)
	cam.auto_turn = 10.0
	cam.yaw = 0.0
	cam._process(4.0)       # first 3 s of not touching it: it waits
	var y0 := cam.yaw
	cam._process(1.0)
	check(is_equal_approx(cam.yaw - y0, 10.0), "the camera turns 10 degrees a second (%.2f)" % (cam.yaw - y0))
	GameSettings.set_value("turn_speed", 2.0)
	y0 = cam.yaw
	cam._process(1.0)
	check(is_equal_approx(cam.yaw - y0, 20.0), "at speed 2 it turns twice as fast (%.2f)" % (cam.yaw - y0))
	GameSettings.set_value("auto_turn", false)
	y0 = cam.yaw
	cam._process(1.0)
	check(cam.yaw == y0, "switched off, it stays put")
	cam.queue_free()
	GameSettings.reset()

	# The menu opens the Options screen.
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var opt_button: Button = null
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Options":
			opt_button = b
	check(opt_button != null, "the menu has an Options button")
	menu.queue_free()
	await process_frame

	# The Options screen: every control changes and saves its option.
	var o = load("res://scenes/options.tscn").instantiate()
	root.add_child(o)
	for i in 3:
		await process_frame
	check(o.close_slider.value == 3 and o.field_slider.value == 2 and o.turn_check.button_pressed, "the screen shows the saved options")
	check(o.res_option.item_count >= 2, "the resolution list has entries (%d)" % o.res_option.item_count)
	o.close_slider.value = 6
	check(GameSettings.pixel_size("close") == 6 and o.view.pixel_size == 6, "the pixel slider saves and the arena behind shows it")
	o.field_slider.value = 3
	check(GameSettings.pixel_size("field") == 3, "the battlefield slider saves")
	o.turn_check.button_pressed = false
	check(GameSettings.turn_factor() == 0.0 and not o.speed_slider.editable, "the camera switch saves and greys out the speed")
	o.turn_check.button_pressed = true
	o.speed_slider.value = 0.5
	check(is_equal_approx(GameSettings.turn_factor(), 0.5), "the speed slider saves")
	o.mode_option.select(1)
	o.mode_option.item_selected.emit(1)
	check(GameSettings.value("fullscreen") == true, "picking Full screen saves it")
	check(o.res_hint.text.begins_with("Full screen"), "and the hint explains full screen resolutions")
	o.mode_option.item_selected.emit(0)
	o.res_option.item_selected.emit(1)
	check(GameSettings.value("resolution") == o._res_list[1], "picking a resolution saves it")
	o.defaults()
	check(GameSettings.pixel_size("close") == 3 and o.close_slider.value == 3 and o.view.pixel_size == 3, "Defaults resets the screen too")
	for i in 5:
		o._process(0.05)
	o.queue_free()
	await process_frame

	# New scenes pick the options up.
	GameSettings.set_value("pixel_close", 5)
	GameSettings.set_value("pixel_field", 4)
	var duel = load("res://scenes/duel.tscn").instantiate()
	root.add_child(duel)
	await process_frame
	check(duel.view.pixel_size == 5, "the duel arena uses the close-up pixel size (%d)" % duel.view.pixel_size)
	duel.queue_free()
	var bt = load("res://scenes/battle.tscn").instantiate()
	root.add_child(bt)
	await process_frame
	check(bt.view.pixel_size == 4, "the quick battle uses the battlefield pixel size (%d)" % bt.view.pixel_size)
	bt.queue_free()
	await process_frame
	Engine.time_scale = 1.0

	DirAccess.remove_absolute(file)
	print("OPTIONS SMOKE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)
