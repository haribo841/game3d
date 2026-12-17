extends SceneTree
## Screenshots of the Armoury (needs a display, e.g. xvfb-run).
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_armoury.gd -- <folder>
## Uses its own save file (user://shot_designs.cfg), never your designs.

var out := "/tmp/shots5"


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

	var a = load("res://scenes/armoury.tscn").instantiate()
	root.add_child(a)
	await frames(5)
	a.cam.auto_turn = 0.0
	a.cam.yaw = 205.0
	a.finish_rating()
	a.design["name"] = "My swordsmen"
	await frames(40)
	await shot("armoury_start")

	# A heavy design: swordsmen in steel with a great axe.
	a.set_weapon("great_axe")
	a.set_weapon_material("steel")
	a.set_piece("head", "great_helm")
	a.set_piece_material("head", "steel")
	a.set_piece("plate", "breastplate")
	a.set_piece_material("plate", "steel")
	a.set_piece("forearms", "vambraces")
	a.set_piece_material("forearms", "steel")
	a.set_piece("shins", "greaves")
	a.set_piece_material("shins", "steel")
	a.name_edit.text = "Steel axes"
	a.name_edit.text_changed.emit("Steel axes")
	a.finish_rating()
	await frames(40)
	await shot("armoury_heavy")
	a.swing()
	await frames(9)
	await shot("armoury_swing")
	await frames(30)

	# Quality: a masterwork sword, a superior breastplate, a shield with a bronze rim.
	a.set_weapon("sword")
	a.set_weapon_quality(5)
	a.set_shield("round_shield")
	a.set_shield_rim("bronze")
	a.set_shield_quality(2)
	a.set_piece_quality("plate", 3)
	a.finish_rating()
	await frames(30)
	await shot("armoury_quality")

	# Cheap levies with copper hatchets, measured on screen.
	a.new_design()
	a.set_base("levy")
	a.set_weapon("hatchet")
	a.set_weapon_material("copper")
	a.set_shield("")
	for s in Designs.ARMOUR_SLOTS:
		a.set_piece(s["id"], "")
	a.set_piece("padding", "gambeson")
	a.set_piece("feet", "boots")
	a.cam.yaw = 160.0
	await frames(12)
	await shot("armoury_measuring")
	a.finish_rating()
	await frames(30)
	await shot("armoury_levies")
	a.queue_free()
	await frames(2)

	# The campaign shop with the designs tab.
	Company.saving = false
	Company.current = Company.fresh(2)
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	await frames(2)
	c.unlocked = 3
	c.start_plan(2)
	var designs := Designs.all()
	var keys: Array = [Designs.key_of(designs[0]), "spearman", Designs.key_of(designs[1])]
	for p in Campaign.line_up(keys):
		c.place(p["type"], p["centre"])
	c.show_shop_tab(1)
	await frames(30)
	await shot("campaign_designs_tab")
	c.start_fight()
	c.speed = 2.0
	for i in 240:
		await process_frame
		if i == 120:
			var g = c._busiest_point()
			if g != null:
				c.cam.target = g
				c.cam.distance = 10.0
	await shot("campaign_designs_fight")
	c.queue_free()
	await frames(2)

	# A duel: your design against a random soldier.
	Designs.duel_request = [Designs.key_of(designs[0]), "knight"]
	Designs.from_armoury = true
	var duel = load("res://scenes/duel.tscn").instantiate()
	root.add_child(duel)
	await frames(150)
	await shot("duel_design")
	duel.queue_free()
	Designs.from_armoury = false
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	quit()
