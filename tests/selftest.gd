extends Node
## A check that runs inside an exported game (exported games can't run the
## other tests/*.gd scripts). The menu opens this scene when the game is
## started with:   Game3D --headless -- --selftest
## (without --headless it also saves screenshots to the folder given after
## --selftest). Plays a campaign battle and a duel and opens the Armoury, then quits with exit code 0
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
	duel.queue_free()
	Engine.time_scale = 1.0
	await get_tree().process_frame
	# The Armoury, with its own save file.
	Designs.save_path = "user://selftest_designs.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	Designs.reload()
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
	a.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	print("SELFTEST: %s" % ("ok" if failures == 0 else "FAIL (%d)" % failures))
	get_tree().quit(0 if failures == 0 else 1)
