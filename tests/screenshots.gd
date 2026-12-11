extends SceneTree
## Takes screenshots of the Step 2 scenes (needs a display, e.g. xvfb-run).
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/screenshots.gd -- <folder>

var out := "/tmp/shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	print("saved ", name)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await process_frame
	# Menu.
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await frames(40)
	await shot("menu")
	menu.queue_free()
	await frames(2)

	# Find a duel where a limb comes off.
	var duel = load("res://scenes/duel.tscn").instantiate()
	root.add_child(duel)
	await frames(2)
	var found := false
	var types := ["swordsman", "axeman", "berserker", "knight", "levy", "cutthroat", "maceman", "spearman"]
	for n in 60:
		duel.seed_value = 500 + n * 11
		duel.picks = [types[n % types.size()], types[(n * 3 + 1) % types.size()]]
		duel.start_duel()
		for ev in duel.events:
			if ev.severed != "":
				found = true
		if found:
			break
	print("duel seed ", duel.seed_value, " ", duel.picks, " sever: ", found)
	duel.start_duel()
	# Walking in.
	_advance(duel, 1.2)
	await frames(3)
	await shot("duel_intro")
	# First swing that lands.
	var first_hit := -1.0
	var sever_time := -1.0
	for i in duel.events.size():
		var ev: CombatEvent = duel.events[i]
		if ev.kind == CombatEvent.Kind.ATTACK and first_hit < 0.0:
			first_hit = duel.times[i]
		if ev.severed != "" and sever_time < 0.0:
			sever_time = duel.times[i]
	_advance(duel, first_hit - 0.08)
	await frames(3)
	await shot("duel_swing")
	if sever_time > 0.0:
		_advance(duel, sever_time + 0.02)
		await frames(20)
		await shot("duel_sever")
		await frames(50)
		await shot("duel_sever_later")
	_advance(duel, duel.fight_end + 0.1)
	await frames(30)
	await shot("duel_end")
	duel.queue_free()
	await frames(2)
	Engine.time_scale = 1.0

	# Blade mode.
	var blade = load("res://scenes/blade.tscn").instantiate()
	root.add_child(blade)
	await frames(10)
	await shot("blade_start")
	var w: float = blade.view.size.x
	var h: float = blade.view.size.y
	blade.slice_screen_line(Vector2(0, h * 0.42), Vector2(w, h * 0.47))
	await frames(4)
	blade.slice_screen_line(Vector2(w * 0.3, 0), Vector2(w * 0.62, h))
	await frames(4)
	blade.slice_screen_line(Vector2(0, h * 0.72), Vector2(w, h * 0.64))
	await frames(12)
	await shot("blade_cut")
	await frames(70)
	await shot("blade_fallen")
	blade.cam.distance = 2.6
	blade.cam.pitch = -32.0
	await frames(30)
	await shot("blade_close")
	quit()


## Steps the duel clock forward to `to` without drawing every frame.
func _advance(duel, to: float) -> void:
	while duel.t < to:
		duel._process(minf(0.05, to - duel.t + 0.0001))
