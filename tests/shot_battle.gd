extends SceneTree
## Screenshots of the Step 3 battle (needs a display, e.g. xvfb-run).
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_battle.gd -- <folder> [soldiers per side] [seed]

var out := "/tmp/shots3"
var scene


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
	print("saved %s at %.1f s (%d in detail)" % [name, scene.clock if scene != null else 0.0, scene.detail.size() if scene != null else 0])


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Plays the battle forward by `seconds`, drawing a frame every `every` calls.
func play(seconds: float, every := 0) -> void:
	var t := 0.0
	var k := 0
	while t < seconds and not scene.finished:
		scene._process(1.0 / 30.0)
		t += 1.0 / 30.0
		k += 1
		if every > 0 and k % every == 0:
			await process_frame


func aim(goal: Vector3, dist: float, pitch: float, yaw: float) -> void:
	scene.cam.target = goal
	scene.cam.distance = dist
	scene.cam.pitch = pitch
	scene.cam.yaw = yaw
	scene._detail_timer = 0.0


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var per_side := int(args[1]) if args.size() > 1 else 500
	var seed_value := int(args[2]) if args.size() > 2 else 4242
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await frames(30)
	await shot("menu")
	menu.queue_free()
	await frames(2)

	scene = load("res://scenes/battle.tscn").instantiate()
	scene.seed_value = seed_value
	var idx := maxi(0, [50, 100, 200, 300, 500, 750, 1000, 1500].find(per_side))
	scene.choices = [[idx, 0], [idx, 1]]
	root.add_child(scene)
	await frames(2)
	scene.set_process(false)
	# The two armies lined up.
	await play(1.5, 3)
	await frames(4)
	await shot("battle_start")
	scene.cam.yaw = 35.0
	scene.cam.pitch = -16.0
	scene.cam.distance = 22.0
	scene.cam.target = Vector3(-6, 0, scene.fb.pos[0].y * 0.0 + 18.0)
	await play(1.0, 2)
	await frames(3)
	await shot("battle_ranks")
	# Until the lines meet.
	var guard := 0
	while scene._busiest_point() == null and guard < 3000:
		await play(0.5)
		guard += 1
	await play(6.0)
	var goal = scene._busiest_point()
	aim(goal, 40.0, -30.0, 20.0)
	await play(1.0, 2)
	await frames(3)
	await shot("battle_clash_wide")
	# Close up in the thick of it, until a limb flies off someone drawn in full.
	aim(scene._busiest_point(), 10.0, -20.0, 30.0)
	var cuts: int = scene.severs_cut
	var waited := 0.0
	while scene.severs_cut == cuts and waited < 60.0 and not scene.finished:
		scene._process(1.0 / 30.0)
		waited += 1.0 / 30.0
		if int(waited * 30.0) % 4 == 0:
			await process_frame
		if int(waited * 30.0) % 120 == 0:
			var g = scene._busiest_point()
			if g != null:
				aim(g, 10.0, -20.0, scene.cam.yaw + 25.0)
	print("detail cut after %.1f s of looking" % waited)
	if scene.hotspot != null:
		scene.cam.target = scene.hotspot
		scene.cam.distance = 6.5
		scene.cam.pitch = -17.0
	await play(0.12, 1)
	await frames(2)
	await shot("battle_close")
	await play(1.2, 1)
	await shot("battle_close_after")
	await play(20.0)
	var g2 = scene._busiest_point()
	if g2 != null:
		aim(g2, 26.0, -34.0, 120.0)
	await play(1.0, 2)
	await frames(3)
	await shot("battle_later")
	await play(900.0)
	aim(Vector3.ZERO, 55.0, -40.0, 60.0)
	for i in 90:                             # the result shows 1.5 s after the end
		scene._process(1.0 / 30.0)
		if i % 3 == 0:
			await process_frame
	await frames(5)
	await shot("battle_end")
	print("SHOTS DONE")
	quit()
