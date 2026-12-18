extends SceneTree
## Opens the campaign without a window and plays it through quickly with one
## company: places regiments (also by "clicking"), fights, checks the result
## screen, the medal, what the battle did to the company (survivors go on,
## the fallen's gear goes to the stores), that a lost battle changes nothing,
## that "Watch again" doesn't count a battle twice, reinforcements, the
## reserve, and the way back to planning.
##   godot --headless --path . --script res://tests/campaign_smoke.gd -- [battles to play]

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
	Company.saving = false
	Company.current = Company.fresh(0)
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	await process_frame
	c.set_process(false)
	check(c.company == Company.current and c.company.level == 0, "the campaign plays the current company")
	check(c.phase == c.Phase.LEVELS and c.levels_panel.visible, "the campaign opens on the battle list")
	check(_battle_button(c, 0) != null and not _battle_button(c, 0).disabled, "the first battle can be picked")
	check(_battle_button(c, 1) != null and _battle_button(c, 1).disabled, "the second can't yet")

	# Planning by hand: pick a unit, "click" the middle of the zone.
	c.start_plan(0)
	check(c.phase == c.Phase.PLAN and c.shop_panel.visible, "picking a battle opens the planning screen")
	var gold0: int = c.gold_left
	check(gold0 == Campaign.LEVELS[0]["gold"] and c.company.gold == gold0, "a new company has the first battle's pay")
	c.start_plan(0)
	check(c.company.gold == gold0, "the pay comes in once")
	c.cam._process(0.016)     # put the camera where it should be
	c.select_unit("spearman")
	var vcam: Camera3D = c.view.viewport.get_camera_3d()
	var spot := Vector3(0, 0, 30)
	var screen: Vector2 = vcam.unproject_position(spot) * float(c.view.stretch_shrink) + c.view.global_position
	c._left_click(screen)
	check(c.placed.size() == 1 and c.company.regiments.size() == 1, "a click inside the zone buys and places a regiment (placed %d)" % c.placed.size())
	check(c.gold_left == gold0 - Campaign.UNITS["spearman"]["cost"], "placing costs gold")
	check(c.held != null, "you keep holding the unit while there is gold for another")
	c._right_click(screen)
	check(c.held == null, "a right click puts the unit back")
	c._right_click(screen)
	check(c.placed.is_empty() and c.gold_left == gold0 and c.company.regiments.is_empty(),
			"a right click on a new regiment sends it home and refunds the gold")
	check(not c.place("knight", Vector2(0, -10)), "you can't place outside your zone")
	c.show_shop_tab(2)
	check(c.company_box.get_child_count() >= 1, "the company tab shows something")
	c.show_shop_tab(0)

	var lost_once := false
	for n in levels:
		c.start_plan()
		check(c.level == n and c.company.level == n, "battle %d is the company's next battle" % (n + 1))
		var veterans: int = c.company.regiments.size()
		var vet_soldiers := 0
		for r in c.company.regiments:
			vet_soldiers += r["soldiers"].size()
		if n == 1 and not lost_once:
			# One lonely levy regiment, in front of everybody else: it loses,
			# and a loss changes nothing.
			c.clear_army()
			check(c.placed.is_empty(), "Clear army empties the field")
			check(c.company.reserve().size() == veterans, "...and the veterans wait in the reserve")
			check(c.place("levy", Vector2(0, 30)), "a levy regiment can be placed")
			var before := JSON.stringify(c.company.to_dict())
			await _fight(c)
			if c.fb.result != 0:
				lost_once = true
				check(JSON.stringify(c.company.to_dict()) == before, "a lost battle changes nothing in the company")
				check(c.change_button.visible and not c.next_button.visible, "after a loss: Change army, no Next battle")
				c.back_to_plan()
				check(c.phase == c.Phase.PLAN and c.placed.size() == 1, "Change army goes back to planning with the same army")
			else:
				print("(the lonely levies won; no loss to check)")
				c.start_plan()
		# Fill up what fought before, buy a mix with the rest, line everybody up.
		var filled := 0
		for r in c.company.regiments:
			if c.company.missing(r) > 0 and c.company.reinforce_cost(r) <= c.company.gold:
				var want: int = c.company.missing(r)
				c.reinforce(int(r["id"]))
				check(c.company.missing(r) == 0, "reinforcing fills a regiment up (%d wanted)" % want)
				filled += 1
		var mix := ["spearman", "swordsman", "axeman", "maceman", "knight"]
		var k := 0
		var misses := 0
		while misses < mix.size():
			var t: String = mix[k % mix.size()]
			k += 1
			if int(Campaign.UNITS[t]["cost"]) > c.company.gold:
				misses += 1
				continue
			var r: Dictionary = c.company.recruit(t, null, 300 + n * 50 + k)
			c.line_up_all()
			if not c.company.reserve().is_empty():
				c.company.send_home(r)
				c.line_up_all()
				misses += 1
		c.line_up_all()
		check(c.company.reserve().is_empty() and c.placed.size() == c.company.regiments.size(), "battle %d: everybody fits" % (n + 1))
		var before_level: int = c.company.level
		var gold_before: int = c.company.gold
		var t0 := Time.get_ticks_msec()
		await _fight(c)
		var won: bool = c.fb.result == 0
		print("battle %d (%s): %s after %.0f s, medal %d, census %s, %d regiments (%d veterans with %d soldiers, %d filled up), %.1f s to run" % [
				n + 1, Campaign.LEVELS[n]["name"], "won" if won else "lost", c.fb.time, c.last_medal, str(c.fb.census()),
				c.placed.size(), veterans, vet_soldiers, filled, (Time.get_ticks_msec() - t0) / 1000.0])
		check(c.result_panel.visible, "battle %d: the result screen shows" % (n + 1))
		if not won:
			print("(lost: trying the same battle again is all a player can do; the smoke test stops here)")
			break
		check(c.last_medal >= 1, "a win earns a medal")
		check(c.company.level == before_level + 1, "a win moves the company on")
		var rep: Dictionary = c.last_report
		check(rep.get("gold", -1) == Company.loot_for(n) and c.company.gold == gold_before + Company.loot_for(n),
				"on medium a win brings its loot (%d gold)" % rep.get("gold", -1))
		var standing := 0
		for r in c.company.regiments:
			standing += r["soldiers"].size()
		var census: Array = c.fb.census()
		check(rep.get("survivors", -1) + rep.get("stayed", 0) == standing, "the report's survivors (%d) and those who waited (%d) are the company's soldiers (%d)" % [
				rep.get("survivors", -1), rep.get("stayed", 0), standing])
		check(rep.get("survivors", 0) + rep.get("dead", 0) + rep.get("home", 0) == census[0][0] + census[0][1] + census[0][2],
				"everybody who fought is accounted for")
		check(c.next_button.visible == not c.company.finished(), "Next battle shows after a win")
		c.start_fight(false)
		var g := 0
		while not c.result_panel.visible and g < 30000:
			c._process(0.05)
			g += 1
		check(c.company.level == before_level + 1, "Watch again doesn't count the battle twice")
		c.back_to_plan()
		check(c.phase == c.Phase.PLAN, "back to planning")
	c.show_levels()
	check(c.phase == c.Phase.LEVELS, "back to the battle list")
	var next: int = c.company.level
	check(c.company.difficulty == "medium", "a new campaign is on medium")
	if next < Campaign.LEVELS.size() and next > 0:
		var g_list: int = c.company.gold
		c.set_difficulty("easy")
		c.start_plan()
		check(c.company.gold == g_list + int(Campaign.LEVELS[next]["gold"]), "on easy the next battle pays its gold")
		c.show_levels()
	if next < Campaign.LEVELS.size():
		check(not _battle_button(c, next).disabled, "the company's next battle can be picked")
		if next > 0:
			check(_battle_button(c, next - 1).disabled, "a battle already won can't be fought again")
	c.queue_free()
	await process_frame
	print("CAMPAIGN SMOKE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)


func _fight(c) -> void:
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


## The battle list's button for battle n.
func _battle_button(c, n: int) -> Button:
	for row in c.levels_box.get_children():
		if row is HBoxContainer and row.get_child_count() > 0 and row.get_child(0) is Button \
				and (row.get_child(0) as Button).text.begins_with("%d. " % (n + 1)):
			return row.get_child(0)
	return null
