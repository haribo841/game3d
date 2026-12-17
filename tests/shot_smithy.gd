extends SceneTree
## Screenshots of the campaign's company and the smithy (needs a display,
## e.g. xvfb-run):
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_smithy.gd -- <folder>
## Plays battle 1 in the campaign scene, shows the result with what happened
## to the company, the company tab while planning battle 2, and the smithy.

var out := "/tmp/shots_smithy"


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
	Company.saving = false
	Company.current = Company.fresh(0)
	Designs.resume_level = -1
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	current_scene = c
	await frames(2)
	c.start_plan(0)
	for t in ["spearman", "swordsman"]:
		c.company.recruit(t, null, 600 + c.company.regiments.size())
	c.line_up_all()
	c.start_fight()
	c.set_process(false)
	c.speed = 4.0
	var guard := 0
	while not c.result_panel.visible and guard < 30000:
		c._process(0.05)
		guard += 1
	c.set_process(true)
	c.cam.target = Vector3(0, 0, 10)
	c.cam.distance = 45.0
	await frames(20)
	await shot("smithy_1_battle_report")
	c.show_levels()
	await frames(20)
	await shot("smithy_0_battle_list")

	# Planning battle 2: the company tab.
	c.start_plan()
	c.show_shop_tab(2)
	await frames(30)
	await shot("smithy_2_company_tab")

	# The smithy.
	c.open_smithy()
	await frames(10)
	var s = current_scene
	await frames(10)
	await shot("smithy_3_smithy")
	# Show the stores and the make box working: hire, buy, make.
	s.company.gold += 100
	s.buy("steel")
	s.pick_make("weapon", "sword", "steel", 0)
	s.make_one()
	s.do_all()
	await frames(10)
	await shot("smithy_4_after_work")
	quit()
