extends SceneTree
## Screenshots of the Step 4 campaign (needs a display, e.g. xvfb-run).
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_campaign.gd -- <folder> [level]

var out := "/tmp/shots4"
var c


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
	var args := OS.get_cmdline_user_args()
	var level := int(args[1]) if args.size() > 1 else 2
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await frames(20)
	await shot("menu")
	menu.queue_free()
	await frames(2)
	Company.saving = false
	Company.current = Company.fresh(level)
	c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	await frames(2)
	c.unlocked = level + 1
	c.medals = {0: 3, 1: 2}
	c._fill_levels()
	await frames(30)
	await shot("campaign_levels")
	c.start_plan(level)
	await frames(30)
	await shot("campaign_plan_empty")
	# An army: spearmen in front, swordsmen and axemen, knights on a wing.
	var plan := [["spearman", -11.0, 26.0], ["spearman", -1.0, 26.0], ["axeman", 9.0, 26.0],
			["knight", 19.0, 26.5]]
	for p in plan:
		c.place(p[0], Vector2(p[1], p[2]))
	c.select_unit("maceman")
	# Point the "mouse" at a free spot so the green ghost shows.
	var vcam: Camera3D = c.view.viewport.get_camera_3d()
	await frames(20)
	var spot: Vector2 = vcam.unproject_position(Vector3(2, 0, 34)) * float(c.view.stretch_shrink) + c.view.global_position
	Input.warp_mouse(spot)
	await frames(10)
	await shot("campaign_plan")
	c.held = null
	c.start_fight()
	c.set_process(false)
	for i in 30 * 12:
		c._process(1.0 / 30.0)
		if i % 6 == 0:
			await process_frame
	await frames(3)
	await shot("campaign_fight")
	var guard0 := 0
	while c._busiest_point() == null and guard0 < 3000:
		c._process(1.0 / 30.0)
		guard0 += 1
	for i in 30 * 4:
		c._process(1.0 / 30.0)
	var goal = c._busiest_point()
	if goal != null:
		c.cam.target = goal
		c.cam.distance = 11.0
		c.cam.pitch = -20.0
		c._detail_timer = 0.0
	for i in 30 * 3:
		c._process(1.0 / 30.0)
		if i % 3 == 0:
			await process_frame
	await shot("campaign_fight_close")
	c.speed = 4.0
	var guard := 0
	while not c.result_panel.visible and guard < 40000:
		c._process(1.0 / 30.0)
		guard += 1
	c.cam.target = Vector3(0, 0, 0)
	c.cam.distance = 50.0
	c.cam.pitch = -40.0
	await frames(10)
	await shot("campaign_result")
	print("SHOTS DONE")
	quit()
