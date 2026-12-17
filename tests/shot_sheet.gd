extends SceneTree
## Screenshots of the character sheet (needs a display, e.g. xvfb-run).
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_sheet.gd -- <folder>

var out := "/tmp/shots_sheet"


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
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await frames(20)
	await shot("menu")
	menu.queue_free()
	await frames(2)
	# A fighter from a real duel, and a random person.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var found: Soldier = null
	for i in 40:
		var x: Array[Soldier] = [UnitFactory.make("swordsman", 0, rng)]
		var y: Array[Soldier] = [UnitFactory.make("axeman", 1, rng)]
		var b := Battle.new(x, y, 300 + i)
		b.run()
		b.release()
		for s in [x[0], y[0]]:
			if s.alive and not s.body.missing.is_empty():
				found = s
		if found != null:
			break
	BodyProfile.to_show = [BodyProfile.random(12)]
	if found != null:
		BodyProfile.to_show.push_front(BodyProfile.from_soldier(found))
	var sheet = load("res://scenes/character_sheet.tscn").instantiate()
	root.add_child(sheet)
	await frames(10)
	await shot("sheet_duel_fighter")
	sheet.show_person(sheet.people.size() - 1)
	sheet.select_part("right_finger_index")
	sheet.cut_selected()
	sheet.pick_meter("grip_precision:right")
	await frames(5)
	await shot("sheet_finger")
	sheet.pick_meter("act:fine_work")
	sheet.select_part("spine_upper")
	sheet.set_tissue("cord", 0.1)
	sheet.set_map_mode("nerves")
	await frames(5)
	await shot("sheet_nerves")
	sheet.set_map_mode("skeleton")
	sheet.select_part("left_shin")
	sheet.set_tissue("bone", 0.2)
	await frames(5)
	await shot("sheet_skeleton")
	sheet.set_map_mode("organs")
	sheet.select_part("left_lung")
	await frames(5)
	await shot("sheet_organs")
	for t in [0, 2, 4, 5]:
		sheet.show_tab(t)
		await frames(4)
		await shot("sheet_tab_%d" % t)
	# Stage 2: an injury over time.
	sheet.show_tab(1)
	sheet.set_map_mode("body")
	sheet.new_person(12)
	sheet.person.dominant = "right"
	sheet.select_part("right_forearm")
	sheet.happen("open_fracture")
	sheet.pick_meter("grip_power:right")
	await frames(5)
	await shot("course_day0")
	sheet.set_care(1)
	sheet.pass_time(1.0)
	await frames(5)
	await shot("course_day1")
	sheet.pass_time(30.0)
	await frames(5)
	await shot("course_month")
	sheet.show_tab(4)
	await frames(4)
	await shot("course_history")
	sheet.show_tab(1)
	# A stab in the belly without care: it gets infected.
	sheet.new_person(31)
	sheet.select_part("belly")
	sheet.happen("belly_stab")
	for i in 12:
		sheet.pass_time(1.0)
		var infected := false
		for key in sheet.person.healing:
			if float(sheet.person.healing[key]["infection"]) > 0.2:
				infected = true
		if infected or not sheet.person.alive:
			break
	sheet.select_part("guts")
	sheet.set_map_mode("organs")
	await frames(5)
	await shot("course_infected")
	sheet.show_tab(0)
	await frames(4)
	await shot("course_profile")
	quit()
