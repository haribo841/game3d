extends SceneTree
## Opens the Step 4 campaign without a window and plays it through quickly:
## places armies (also by "clicking"), fights, checks the result screen, the
## medal and the unlocking, and the way back to planning.
##   godot --headless --path . --script res://tests/campaign_smoke.gd -- [levels to play]

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var levels := int(args[0]) if args.size() > 0 else 2
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	await process_frame
	c.set_process(false)
	c.unlocked = 1
	c.medals = {}
	c.saved_plans = {}
	c._fill_levels()
	check(c.phase == c.Phase.LEVELS and c.levels_panel.visible, "the campaign opens on the battle list")

	# Planning by hand: pick a unit, "click" the middle of the zone.
	c.start_plan(0)
	check(c.phase == c.Phase.PLAN and c.shop_panel.visible, "picking a battle opens the planning screen")
	var gold0: int = c.gold_left
	check(gold0 == Campaign.LEVELS[0]["gold"], "you start with the battle's gold")
	c.cam._process(0.016)     # put the camera where it should be
	c.select_unit("spearman")
	var vcam: Camera3D = c.view.viewport.get_camera_3d()
	var spot := Vector3(0, 0, 30)
	var screen: Vector2 = vcam.unproject_position(spot) * float(c.view.stretch_shrink) + c.view.global_position
	c._left_click(screen)
	check(c.placed.size() == 1, "a click inside the zone places a regiment (placed %d)" % c.placed.size())
	check(c.gold_left == gold0 - Campaign.UNITS["spearman"]["cost"], "placing costs gold")
	check(c.held != null, "you keep holding the unit while there is gold for another")
	c._right_click(screen)
	check(c.held == null, "a right click puts the unit back")
	c._right_click(screen)
	check(c.placed.is_empty() and c.gold_left == gold0, "a right click on a regiment sends it home and refunds the gold")
	check(not c.place("knight", Vector2(0, -10)), "you can't place outside your zone")

	for n in levels:
		c.start_plan(n)
		c.clear_army()
		# Spend the gold on a sensible mix, lined up by the helper.
		var types: Array = []
		var left: int = c.gold_left
		var mix := ["spearman", "swordsman", "axeman", "maceman", "knight"]
		var k := 0
		var misses := 0
		while misses < mix.size():
			var t: String = mix[k % mix.size()]
			if int(Campaign.UNITS[t]["cost"]) <= left:
				types.append(t)
				left -= int(Campaign.UNITS[t]["cost"])
				misses = 0
			else:
				misses += 1
			k += 1
		var ok_all := true
		for p in Campaign.line_up(types):
			if not c.place(p["type"], p["centre"]):
				ok_all = false
		check(ok_all, "level %d: the lined-up army fits and is affordable" % (n + 1))
		var t0 := Time.get_ticks_msec()
		c.start_fight()
		check(c.phase == c.Phase.FIGHT and c.fb != null, "Fight starts the battle")
		c.speed = 4.0
		var guard := 0
		while not c.result_panel.visible and guard < 30000:
			c._process(0.05)
			guard += 1
			if guard % 25 == 0:
				var goal = c._busiest_point()
				if goal != null:
					c.cam.target = goal
					c.cam.distance = 12.0
			if guard % 10 == 0:
				await process_frame
		var won: bool = c.fb.result == 0
		print("level %d (%s): %s after %.0f s of battle, medal %d, census %s, %.1f s to run" % [n + 1, Campaign.LEVELS[n]["name"],
				"won" if won else "lost", c.fb.time, c.last_medal, str(c.fb.census()), (Time.get_ticks_msec() - t0) / 1000.0])
		check(c.result_panel.visible, "level %d: the result screen shows" % (n + 1))
		if won:
			check(c.unlocked >= mini(n + 2, Campaign.LEVELS.size()), "winning opens the next battle")
			check(c.last_medal >= 1, "a win earns a medal")
		var army_size: int = c.placed.size()
		c.back_to_plan()
		check(c.phase == c.Phase.PLAN and c.placed.size() == army_size, "Change army goes back to planning with the same army")
	c.show_levels()
	check(c.phase == c.Phase.LEVELS, "back to the battle list")
	c.queue_free()
	await process_frame
	print("CAMPAIGN SMOKE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)
