extends Node
## A check that runs inside an exported game (exported games can't run the
## other tests/*.gd scripts). The menu opens this scene when the game is
## started with:   Game3D --headless -- --selftest
## (without --headless it also saves screenshots to the folder given after
## --selftest). Plays a campaign battle and a duel, opens the fighters' health cards, the Armoury and the Options, then quits with exit code 0
## if everything worked. Only the Linux test build carries it.

var failures := 0
var out := ""


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var k := args.find("--selftest")
	if k >= 0 and k + 1 < args.size():
		out = args[k + 1]
		DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func shot(name: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("saved ", name)


func _run() -> void:
	print("selftest: exported game, Godot %s, display %s" % [Engine.get_version_info()["string"], DisplayServer.get_name()])
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	add_child(c)
	await get_tree().process_frame
	c.set_process(false)
	c.unlocked = 8
	c.start_plan(0)
	c.clear_army()
	for p in Campaign.line_up(["spearman", "swordsman"]):
		check(c.place(p["type"], p["centre"]), "placing a regiment")
	for i in 5:
		await get_tree().process_frame
	await shot("selftest_plan")
	c.start_fight()
	c.speed = 4.0
	var guard := 0
	while not c.result_panel.visible and guard < 20000:
		c._process(0.05)
		guard += 1
		if guard == 60:
			var g = c._busiest_point()
			if g != null:
				c.cam.target = g
				c.cam.distance = 12.0
		if guard % 10 == 0:
			await get_tree().process_frame
		if guard == 120:
			await shot("selftest_fight")
	check(c.result_panel.visible, "the battle ended and showed its result")
	print("selftest: battle %s after %.0f s" % ["won" if c.fb.result == 0 else "lost", c.fb.time])
	await shot("selftest_result")
	c.queue_free()
	await get_tree().process_frame
	var duel = load("res://scenes/duel.tscn").instantiate()
	add_child(duel)
	await get_tree().process_frame
	duel.seed_value = 77
	duel.start_duel()
	var g2 := 0
	while not duel.finished and g2 < 4000:
		duel._process(0.1)
		g2 += 1
		if g2 % 50 == 0:
			await get_tree().process_frame
	check(duel.finished, "a duel plays to the end")
	await shot("selftest_duel")
	# The health cards of both fighters (the duel's "Health cards" button).
	BodyProfile.to_show = [BodyProfile.from_soldier(duel.soldiers[0]), BodyProfile.from_soldier(duel.soldiers[1])]
	BodyProfile.back_to = ""
	duel.queue_free()
	Engine.time_scale = 1.0
	await get_tree().process_frame
	var sheet = load("res://scenes/character_sheet.tscn").instantiate()
	add_child(sheet)
	for i in 3:
		await get_tree().process_frame
	check(sheet.people.size() == 2, "the health cards show both fighters")
	sheet.select_part("right_finger_index")
	sheet.cut_selected()
	sheet.pick_meter("grip_precision:right")
	check(sheet.person.is_missing("right_finger_index"), "the character sheet cuts off a finger")
	sheet.set_care(1)
	var day_before: float = sheet.person.day
	sheet.pass_time(7.0)
	check(sheet.person.day > day_before or not sheet.person.alive, "a week goes by on the character sheet")
	for i in 5:
		await get_tree().process_frame
	await shot("selftest_sheet")
	sheet.queue_free()
	BodyProfile.to_show = []
	await get_tree().process_frame
	# The Armoury, with its own save file.
	Designs.save_path = "user://selftest_designs.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	Designs.forget_loaded()
	var a = load("res://scenes/armoury.tscn").instantiate()
	add_child(a)
	for i in 3:
		await get_tree().process_frame
	a.set_weapon("war_hammer")
	a.set_piece("plate", "breastplate")
	a.finish_rating()
	check(a.model != null and a.model.weapon_id == "war_hammer", "the Armoury fighter holds the new weapon")
	check(a.design.has("cost") and int(a.design["cost"]) > 0, "the Armoury prices a design")
	print("selftest: armoury design costs %d gold" % int(a.design.get("cost", 0)))
	for i in 10:
		await get_tree().process_frame
	await shot("selftest_armoury")
	a.set_stat("strength", 1.4)
	check(is_equal_approx(a.soldier.strength, 1.4), "the Armoury build slider changes the fighter")
	a.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	# The Options screen, with its own save file.
	GameSettings.save_path = "user://selftest_settings.cfg"
	GameSettings.forget_loaded()
	var o = load("res://scenes/options.tscn").instantiate()
	add_child(o)
	for i in 3:
		await get_tree().process_frame
	o.close_slider.value = 4
	check(GameSettings.pixel_size("close") == 4 and o.view.pixel_size == 4, "the Options pixel slider works")
	for i in 10:
		await get_tree().process_frame
	await shot("selftest_options")
	o.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.save_path))
	print("SELFTEST: %s" % ("ok" if failures == 0 else "FAIL (%d)" % failures))
	get_tree().quit(0 if failures == 0 else 1)
