extends SceneTree
## Opens the smithy without a window with a company that has fought one
## battle, presses its buttons (sharpen, mend, do it all, buy metal, hire,
## give out, melt, make) and goes back to the campaign.
##   godot --headless --path . --script res://tests/smithy_smoke.gd

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	Company.saving = false
	var c := _veterans()
	Company.current = c
	Designs.resume_level = c.level
	var s = load("res://scenes/smithy.tscn").instantiate()
	root.add_child(s)
	await process_frame
	check(s.company == c, "the smithy works on the campaign's company")
	check(s.title_label.text.contains("battle 2"), "it says which battle is next (%s)" % s.title_label.text)
	check(s.reg_option.item_count == c.regiments.size(), "every regiment is in the list")
	check(s.kit_grid.get_child_count() > 4, "the regiment's gear is listed")
	check(s.stores_grid.get_child_count() >= 4, "the stores are listed")
	print("company after battle 1: %d regiments, %d in the stores, %s, %.0f smith hours" % [c.regiments.size(), c.stores.size(), c.metal_text(), c.hours_left()])

	# Sharpen and mend one kind of item of the first regiment.
	var row := _row_needing(c, "sharpen")
	if not row.is_empty():
		s.select_regiment(c.regiments.find(row["reg"]))
		var h0 := c.hours_left()
		var n: int = s.work(row["kind"], row["id"], "sharpen")
		check(n == row["sharpen"]["n"] and c.hours_left() < h0, "Sharpen sharpens them all (%d of %d) and takes hours" % [n, row["sharpen"]["n"]])
	else:
		print("(nothing needed sharpening)")
	row = _row_needing(c, "mend")
	if not row.is_empty():
		s.select_regiment(c.regiments.find(row["reg"]))
		var n2: int = s.work(row["kind"], row["id"], "mend")
		check(n2 > 0, "Mend mends some (%d of %d)" % [n2, row["mend"]["n"]])
	else:
		print("(nothing needed mending)")
	var left0 := c.hours_left()
	s.do_all()
	check(c.hours_left() <= left0, "Do all the work spends hours")

	# Metal, smiths.
	c.gold += 500
	var iron0 := float(c.metal["iron"])
	check(s.buy("iron") and float(c.metal["iron"]) == iron0 + SmithyData.LOT_KG, "Buy brings %d kg" % SmithyData.LOT_KG)
	var n_smiths := c.smiths.size()
	check(s.hire(0) and c.smiths.size() == n_smiths + 1, "Hire brings a smith")
	check(s.make_smith.item_count == c.smiths.size(), "the new smith can make things")

	# Make a steel sword with the new smith, give it out, melt something.
	c.metal["steel"] = 50.0
	s.pick_make("weapon", "sword", "steel", c.smiths.size() - 1)
	check(not s.make_button.disabled, "a fresh smith has the hours for a sword (%s)" % s.make_label.text)
	var stores0 := c.stores.size()
	var made: Dictionary = s.make_one()
	check(not made.is_empty() and made["material"] == "steel" and c.stores.size() == stores0 + 1, "Make one makes a steel sword into the stores")
	var key := ""
	for g in c.store_groups():
		if g["id"] == "sword" and g["material"] == "steel":
			key = g["key"]
	var swords := -1
	for i in c.regiments.size():
		if c.regiments[i]["key"] == "swordsman":
			swords = i
	if swords >= 0 and key != "":
		s.select_regiment(swords)
		check(s.give(key) >= 1, "Give hands the new sword to a swordsman")
	var groups := c.store_groups()
	if not groups.is_empty():
		var n_before := c.stores.size()
		var melted: int = s.melt_store(groups[0]["key"])
		check(melted >= 0 and c.stores.size() == n_before - melted, "Melt takes them out of the stores")
	s.refresh()
	check(s.note_label != null, "the screen still draws")

	# Back to the campaign: planning the next battle.
	s.go_back()
	for i in 4:
		await process_frame
	var cur = current_scene
	check(cur != null and cur.has_method("start_plan"), "Back goes to the campaign")
	if cur != null and cur.has_method("start_plan"):
		check(cur.phase == cur.Phase.PLAN and cur.level == c.level and cur.company == c, "...planning the company's next battle")
		cur.set_process(false)
		cur.queue_free()
		await process_frame
	print("SMITHY SMOKE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)


## A company that has won battle 1 (fought quickly, without a scene).
func _veterans() -> Company:
	var c := Company.fresh(0)
	c.begin_break()
	var spots := Campaign.line_up(["swordsman", "spearman"])
	c.recruit("swordsman", spots[0]["centre"], 501)
	c.recruit("spearman", spots[1]["centre"], 502)
	for attempt in 4:
		UnitFactory._next_id = 1
		var mine := c.build(0)
		var theirs := Campaign.build(Campaign.enemy_regiments(0), 1)
		var fb := FieldBattle.new(mine["soldiers"], theirs["soldiers"], 1000 + attempt * 31, {0: mine["plan"], 1: theirs["plan"]})
		fb.keep_events = false
		while fb.step():
			pass
		fb.release()
		if fb.result == 0:
			c.after_battle(mine["owners"], theirs["soldiers"])
			break
	check(c.level == 1, "the company won battle 1")
	c.begin_break()
	return c


func _row_needing(c: Company, job: String) -> Dictionary:
	for r in c.regiments:
		for row in c.kit_rows(r):
			if row["id"] != "" and row[job]["n"] > 0:
				row["reg"] = r
				return row
	return {}
