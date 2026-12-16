extends SceneTree
## Checks for the body model (stage 1 of the full character model): the human
## body plan, a person's own body, and what they can do with it.
##   godot --headless --path . --script res://tests/body_tests.gd
## Add "-- report" to also print every function and activity of a few bodies.

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_test_plan()
	_test_healthy()
	_test_finger()
	_test_hand_and_handedness()
	_test_senses_and_organs()
	_test_nerves()
	_test_teeth()
	_test_people()
	_test_save()
	_test_soldier_bridge()
	_test_readiness()
	if ResourceLoader.exists("res://scenes/character_sheet.tscn"):
		await _test_sheet()
	if OS.get_cmdline_user_args().has("report"):
		_report()
	print("body tests took %d ms, %d checks" % [Time.get_ticks_msec() - t0, checks])
	if checks < 100:
		failures += 1
		print("  FAIL  only %d checks ran (a script error stopped the rest)" % checks)
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _value(b: BodyProfile, fid: String) -> float:
	return float(BodyFunctions.function_value(b, fid)["value"])


func _activity(b: BodyProfile, aid: String) -> float:
	var r := BodyFunctions.evaluate(b)
	return float(r["activities"][aid]["value"])


func _test_plan() -> void:
	print("Human body plan")
	var a := Anatomy.of("human")
	var problems := a.problems()
	for p in problems:
		print("    problem: ", p)
	check(problems.is_empty(), "the data file has no mistakes")
	check(a.parts.size() == 79, "79 body parts (got %d)" % a.parts.size())
	for side in ["left", "right"]:
		for t in ["eye", "ear", "lung", "kidney", "hand", "thumb", "finger_index", "finger_little", "big_toe", "toe_5"]:
			if not a.has_part(side + "_" + t):
				check(false, "%s_%s exists" % [side, t])
	check(a.has_part("left_toe_5") and a.has_part("right_finger_little"), "both sides have every finger and toe")
	check(a.descendants("right_hand").size() == 5, "the right hand carries 5 fingers")
	check(a.descendants("right_forearm").has("right_finger_index"), "the index finger hangs from the forearm (via wrist and hand)")
	check(not a.descendants("right_forearm").has("left_hand"), "the right forearm doesn't carry the left hand")
	check(a.descendants("neck").has("brain"), "the brain is lost with the neck (inside the skull, on the head)")
	var path := a.nerve_path("left_finger_index")
	check(path.has("left_upper_arm") and path.has("spine_neck") and path[path.size() - 1] == "brain",
			"the left index finger's nerves run up the left arm and the neck spine to the brain")
	check(not path.has("right_upper_arm"), "...and not through the right arm")
	check(a.nerve_path("right_big_toe").has("spine_lower"), "the toes' nerves come through the lower back")
	check(a.functions.has("grip_power:left") and a.functions.has("grip_power:right"), "power grip exists for each hand")
	check(a.functions["sight"]["parts"].size() == 2, "sight is made of two eyes")
	check(a.region_main("left_lower_arm") == "left_forearm", "combat part left lower arm = left forearm")
	check(a.regions.size() == 16, "all 16 combat parts are mapped")


func _test_healthy() -> void:
	print("A healthy body")
	var b := BodyProfile.new()
	var r := BodyFunctions.evaluate(b)
	var all_full := true
	for fid in r["functions"]:
		if absf(float(r["functions"][fid]["value"]) - 1.0) > 0.0001:
			all_full = false
			print("    not full: ", fid, " ", r["functions"][fid]["value"])
	check(all_full, "every function is at 100%")
	var acts_full := true
	for aid in r["activities"]:
		if absf(float(r["activities"][aid]["value"]) - 1.0) > 0.0001:
			acts_full = false
	check(acts_full, "every activity is at 100%")
	check(BodyFunctions.limitations(b, r).is_empty(), "no limitations")


func _test_finger() -> void:
	print("Losing one finger (the stage 1 check)")
	var b := BodyProfile.new()
	var before := BodyFunctions.evaluate(b)
	var ev := b.begin_event("test: a saw", "today")
	b.lose_part("right_finger_index", ev, "tissue", "cut off")
	var after := BodyFunctions.evaluate(b)
	var fr: Dictionary = after["functions"]
	var prec := float(fr["grip_precision:right"]["value"])
	var power := float(fr["grip_power:right"]["value"])
	var brace := float(fr["brace:right"]["value"])
	print("    right hand: precision %d%%, power %d%%, leaning %d%%, feeling %d%%" % [
			roundi(prec * 100), roundi(power * 100), roundi(brace * 100), roundi(float(fr["touch:right"]["value"]) * 100)])
	check(prec < 0.8, "the right precision grip drops clearly")
	check(power < 0.95 and power > 0.75, "the right power grip drops a little")
	check(float(fr["grip_power:left"]["value"]) > 0.9999, "the left power grip is untouched")
	check(brace > 0.93, "the right hand can still be leaned on")
	var left_same := true
	for fid in fr:
		if fid.ends_with(":left") and absf(float(fr[fid]["value"]) - float(before["functions"][fid]["value"])) > 0.0001:
			left_same = false
	check(left_same, "every left-hand and left-leg function is exactly as before")
	check(float(fr["grip_precision:left"]["value"]) == 1.0, "the left precision grip is still 100%")
	var top: Dictionary = fr["grip_precision:right"]["reasons"][0]
	check(top["part"] == "right_finger_index" and top["kind"] == "missing", "the reason given is the lost right index finger")
	check(BodyFunctions.reason_text(b, top) == "lost right index finger", "reason reads \"%s\"" % BodyFunctions.reason_text(b, top))
	check(b.injuries_of("right_finger_index").size() == 1, "the loss is written in the history")
	var acts: Dictionary = after["activities"]
	check(float(acts["fine_work"]["value"]) < 0.9, "fine handwork gets harder for a right-handed person")
	check(float(acts["walk"]["value"]) > 0.9999, "walking is not affected")
	# A damaged (not lost) finger: only its tendon.
	var c := BodyProfile.new()
	c.injure("left_finger_middle", "tendon", 0.0, "torn", c.begin_event("test", "today"))
	var cp := _value(c, "grip_precision:left")
	check(cp < 0.97 and cp > _value(b, "grip_precision:right"), "a torn middle-finger tendon weakens the grip less than a lost index finger")
	check(_value(c, "grip_precision:right") == 1.0, "...and only on the left")


func _test_hand_and_handedness() -> void:
	print("A lost hand, and which hand is the main one")
	var b := BodyProfile.new()
	b.lose_part("left_hand", b.begin_event("test", "today"), "part", "cut off")
	check(b.is_missing("left_thumb") and b.missing["left_thumb"] == "left_hand", "the left thumb is lost with the left hand")
	check(_value(b, "grip_power:left") == 0.0, "no left power grip")
	check(_value(b, "grip_power:right") == 1.0, "the right hand is untouched")
	var r := BodyFunctions.evaluate(b)
	check(float(r["activities"]["weapon_two"]["value"]) == 0.0 and r["activities"]["weapon_two"]["blocked"] == "grip_power:left",
			"a two-handed weapon is impossible (needs a grip in both hands)")
	check(float(r["activities"]["weapon_one"]["value"]) > 0.85, "a one-handed weapon in the right hand still works")
	check(float(r["activities"]["shield"]["value"]) == 0.0, "a shield in the left hand doesn't")
	# The same injury hurts a left-handed person's main hand.
	var righty := BodyProfile.new()
	var lefty := BodyProfile.new()
	lefty.dominant = "left"
	for p in [righty, lefty]:
		p.lose_part("right_thumb", p.begin_event("test", "today"))
	var fr := _activity(righty, "fine_work")
	var fl := _activity(lefty, "fine_work")
	print("    fine handwork without the right thumb: right-handed %d%%, left-handed %d%%" % [roundi(fr * 100), roundi(fl * 100)])
	check(fl > fr + 0.2, "losing the right thumb hurts a right-handed person's fine work much more")
	# A limp: walking slower, seated work unaffected.
	var limp := BodyProfile.new()
	limp.injure("left_knee", "ligament", 0.2, "torn", limp.begin_event("test", "today"))
	var w := _activity(limp, "walk")
	check(w < 0.95 and w > 0.5, "a torn knee ligament makes walking slower (%d%%)" % roundi(w * 100))
	check(_activity(limp, "seated_work") > 0.9999, "seated work is not affected by the knee")
	var one_leg := BodyProfile.new()
	one_leg.lose_part("right_thigh", one_leg.begin_event("test", "today"))
	print("    with one leg: walk %d%%, run %d%%" % [roundi(100 * _activity(one_leg, "walk")), roundi(100 * _activity(one_leg, "run"))])
	check(_activity(one_leg, "run") == 0.0 and _activity(one_leg, "walk") < 0.3, "with one leg: no running, walking only a little")


func _test_senses_and_organs() -> void:
	print("Senses and organs")
	var b := BodyProfile.new()
	b.lose_part("left_eye", b.begin_event("test", "today"))
	var s1 := _value(b, "sight")
	check(s1 > 0.5 and s1 < 0.8, "one eye still sees fairly well (%d%%)" % roundi(s1 * 100))
	b.injure("right_eye", "eye", 0.5, "scratched", b.begin_event("test", "today"))
	check(_value(b, "sight") < s1, "the other eye adds its own share")
	b.lose_part("right_eye", b.begin_event("test", "today"))
	check(_value(b, "sight") == 0.0, "no eyes, no sight")
	var k := BodyProfile.new()
	k.injure("left_kidney", "organ", 0.0, "destroyed", k.begin_event("test", "today"))
	check(_value(k, "filtering") > 0.75, "one kidney is nearly enough")
	var lung := BodyProfile.new()
	lung.injure("throat", "cartilage", 0.0, "crushed", lung.begin_event("test", "today"))
	check(_value(lung, "breathing") < 0.05, "a crushed windpipe stops breathing even with healthy lungs")
	check(_value(lung, "speech") < 0.8, "...and speech")
	var sp := BodyProfile.new()
	sp.lose_part("spleen", sp.begin_event("test", "today"))
	check(absf(_value(sp, "immunity") - 0.6) < 0.01, "without a spleen other organs still fight sickness a little")


func _test_nerves() -> void:
	print("Nerves: functional dependence")
	var b := BodyProfile.new()
	b.injure("right_upper_arm", "nerve", 0.0, "cut", b.begin_event("test", "today"))
	check(_value(b, "grip_power:right") < 0.01, "a cut nerve in the upper arm stops the right hand gripping")
	check(_value(b, "touch:right") < 0.01, "...and feeling")
	check(b.control("right_finger_middle") == 0.0 and b.control("right_shoulder") == 1.0,
			"the fingers lose the brain's signal, the shoulder keeps it")
	var reason: Dictionary = BodyFunctions.function_value(b, "grip_power:right")["reasons"][0]
	check(reason["kind"] == "signal" and reason["part"] == "right_upper_arm", "the reason points at the upper arm's nerve")
	check(_value(b, "grip_power:left") == 1.0, "the left hand is untouched")
	var c := BodyProfile.new()
	c.injure("spine_lower", "cord", 0.0, "cut", c.begin_event("test", "today"))
	check(_value(c, "stride:left") < 0.01 and _value(c, "stride:right") < 0.01, "a cut cord in the lower back stops both legs")
	check(_value(c, "grip_power:right") == 1.0, "...but not the hands")
	var d := BodyProfile.new()
	d.injure("spine_neck", "cord", 0.0, "cut", d.begin_event("test", "today"))
	check(_value(d, "grip_power:right") < 0.01 and _value(d, "stride:left") < 0.01 and _value(d, "breathing") < 0.05,
			"a cut cord in the neck stops arms, legs and breathing")
	check(_value(d, "sight") == 1.0, "...but not sight (the eyes' nerves go straight to the brain)")


func _test_teeth() -> void:
	print("Teeth")
	var b := BodyProfile.new()
	b.lose_pieces("teeth_upper", 8, b.begin_event("test", "today"))
	var ch := _value(b, "chewing")
	check(ch < 0.9 and ch > 0.6, "8 lost upper teeth make chewing harder (%d%%)" % roundi(ch * 100))
	b.lose_pieces("teeth_upper", 20, b.begin_event("test", "today"))
	check(int(b.lost_count["teeth_upper"]) == 16, "can't lose more teeth than there are")


func _test_people() -> void:
	print("People made from a seed")
	var a := BodyProfile.random(12345)
	var b := BodyProfile.random(12345)
	check(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "the same seed makes the same person")
	var lefties := 0
	var with_past := 0
	var heights := []
	for i in 400:
		var p := BodyProfile.random(i)
		if p.dominant == "left":
			lefties += 1
		if not p.history.is_empty():
			with_past += 1
		heights.append(p.height_cm)
	heights.sort()
	print("    400 people: %d left-handed, %d with old injuries, heights %d-%d cm (middle %d)" % [
			lefties, with_past, heights[0], heights[399], heights[200]])
	check(lefties > 20 and lefties < 80, "about one in ten is left-handed")
	check(with_past > 100 and with_past < 350, "many but not all have an old injury")
	check(heights[0] >= 148 and heights[399] <= 205, "heights are believable")
	var strong := BodyProfile.new()
	strong.strength = 1.4
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	strong._size_from_build(rng)
	check(strong.mass_kg > 80, "a very strong person is heavy (%d kg)" % int(strong.mass_kg))


func _test_save() -> void:
	print("Saving and loading")
	var b := BodyProfile.random(777)
	var ev := b.begin_event("test: a fall", "today")
	b.lose_part("left_finger_ring", ev)
	b.injure("right_ankle", "ligament", 0.3, "sprain", ev)
	b.lose_pieces("teeth_lower", 2, ev)
	b.pain = 22.0
	var text := JSON.stringify(b.to_dict())
	var c := BodyProfile.from_dict(JSON.parse_string(text))
	check(JSON.stringify(c.to_dict()) == text, "a saved body loads exactly the same (through JSON text)")
	var rb := BodyFunctions.evaluate(b)
	var rc := BodyFunctions.evaluate(c)
	var same := true
	for fid in rb["functions"]:
		if absf(float(rb["functions"][fid]["value"]) - float(rc["functions"][fid]["value"])) > 0.0001:
			same = false
	check(same, "...and can do exactly the same")
	check(c.event(ev)["injuries"].size() == 3, "...and keeps the history in order")
	var e2 := c.begin_event("after loading", "later")
	check(e2 > ev, "new events get new numbers after loading")


func _test_soldier_bridge() -> void:
	print("Combat writes its wounds on the body")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	# Wounds put straight on a soldier's body change what they can do.
	var s := UnitFactory.make("swordsman", 0, rng)
	s.name = "Testric"
	check(s.can_use_weapon() and s.legs_work(), "a fresh soldier can fight and stand")
	var ev_id := s.body_event("a test")
	s.body.lose_part("right_finger_little", ev_id)
	s.body_changed()
	check(s.can_use_weapon(), "without the little finger the sword still works")
	check(s.effective_skill(s.weapon_skill()) < float(s.skill_level(s.weapon_skill())),
			"...but a little worse (%.2f of %d)" % [s.effective_skill(s.weapon_skill()), s.skill_level(s.weapon_skill())])
	s.body.injure("right_shin", "bone", 0.2, "broken bone", ev_id)
	s.body_changed()
	check(not s.leg_works("right") and s.leg_works("left"), "a broken right shin: only the right leg fails")
	s.body.lose_part("right_hand", ev_id)
	s.body_changed()
	check(not s.can_use_weapon(), "without the right hand the sword can't be held")
	s.blood = s.max_blood * 0.7
	var b := BodyProfile.from_soldier(s)
	check(b.is_missing("right_hand") and b.is_missing("right_finger_index"), "the health card gets the lost hand with its fingers")
	check(b.condition("right_shin", "bone") < 0.5, "...and the broken shin")
	check(absf(b.blood - 0.7) < 0.001, "...and the blood loss")
	b.set_condition("left_thigh", "muscle", 0.0)
	check(s.body.condition("left_thigh", "muscle") > 0.9999, "the card's copy can be changed without hurting the soldier")
	# Real duels (every blow detailed): wounds are known down to the tissue.
	var keys := UnitTypes.TYPES.keys()
	var ok := true
	var precise := true
	var wounds := 0
	var lost := 0
	for i in 60:
		var x: Array[Soldier] = [UnitFactory.make(keys[i % keys.size()], 0, rng)]
		var y: Array[Soldier] = [UnitFactory.make(keys[(i * 3 + 1) % keys.size()], 1, rng)]
		var battle := Battle.new(x, y, 900 + i)
		battle.run()
		for sol in [x[0], y[0]]:
			for e in sol.body.history:
				for inj in e["injuries"]:
					wounds += 1
					if inj["precision"] == "region":
						precise = false
			if sol.lost_parts.size() > 0:
				lost += 1
				if sol.body.missing.is_empty():
					ok = false
			BodyFunctions.evaluate(sol.body)
		battle.release()
	print("    60 duels: %d wounds written on bodies, %d soldiers lost body areas" % [wounds, lost])
	check(wounds > 50, "wounds from real duels land on the body")
	check(precise, "...known to the tissue, not just the area")
	check(ok, "every limb cut off in a duel is missing from the body")
	# A big off-screen fight (quick tables): only the body area is known.
	var red: Array[Soldier] = []
	var blue: Array[Soldier] = []
	for i in 20:
		red.append(UnitFactory.make("swordsman", 0, rng))
		blue.append(UnitFactory.make("axeman", 1, rng))
	var fight := Battle.new(red, blue, 77)
	fight.focus_mode = "none"
	fight.run()
	var quick := 0
	var region := true
	for sol in red + blue:
		for e in sol.body.history:
			for inj in e["injuries"]:
				quick += 1
				if inj["precision"] != "region":
					region = false
	fight.release()
	print("    20 v 20 off screen: %d wounds written" % quick)
	check(quick > 20 and region, "off-screen wounds go on the body area's main part, marked 'region'")


func _test_readiness() -> void:
	print("Pain, tiredness, fever and blood today")
	var b := BodyProfile.new()
	b.pain = 60.0
	b.fatigue = 0.5
	var r := BodyFunctions.evaluate(b)
	check(float(r["readiness"]["value"]) < 0.65, "pain and tiredness lower what they can do today")
	check(float(r["activities"]["walk"]["value"]) > 0.9999 and float(r["activities"]["walk"]["today"]) < 0.65,
			"...while the body itself is still whole")
	b.blood = 0.3
	check(float(b.readiness()["value"]) == 0.0, "too little blood: nothing today")


func _test_sheet() -> void:
	print("The character sheet screen")
	var sheet = load("res://scenes/character_sheet.tscn").instantiate()
	root.add_child(sheet)
	for i in 3:
		await process_frame
	# The sheet opens on a random person, who is left-handed one time in nine:
	# the checks below are for a right-hander.
	sheet.person.dominant = "right"
	sheet.select_part("right_finger_index")
	check(sheet.selected == "right_finger_index", "a part can be picked")
	sheet.cut_selected()
	check(sheet.person.is_missing("right_finger_index"), "the Cut off button removes the finger")
	check(float(sheet.result["functions"]["grip_precision:right"]["value"]) < 0.8, "the sheet's numbers follow")
	sheet.pick_meter("grip_precision:right")
	check(sheet.why_label.get_parsed_text().contains("lost right index finger"), "the Why box names the lost finger")
	sheet.select_part("left_finger_index")
	sheet.set_tissue("tendon", 0.2)
	check(sheet.person.condition("left_finger_index", "tendon") < 0.25, "a tissue slider changes the tissue")
	check(sheet.person.injuries_of("left_finger_index").size() == 1, "...and is written down once")
	sheet.set_tissue("tendon", 0.1)
	check(sheet.person.injuries_of("left_finger_index").size() == 1, "...and moving it again updates the same record")
	for mode in ["body", "skeleton", "organs", "nerves"]:
		sheet.set_map_mode(mode)
		await process_frame
	# Clicking on the map picks what is drawn there.
	var r: Rect2 = sheet.body_map.part_rect("left_finger_middle")
	check(r.size.x > 0 and sheet.body_map.part_at(r.get_center()) == "left_finger_middle",
			"clicking the drawn left middle finger picks it")
	sheet.set_map_mode("organs")
	r = sheet.body_map.part_rect("heart")
	check(sheet.body_map.part_at(r.get_center()) == "heart", "in the organ view the heart can be clicked")
	sheet.set_map_mode("body")
	check(sheet.overall_health() < 1.0, "the overall health bar drops")
	sheet.show_tab(4)
	check(sheet.history_label.get_parsed_text().contains("Tried on the character sheet")
			and sheet.history_label.get_parsed_text().contains("cut off"), "the History tab lists what was tried")
	sheet.show_tab(1)
	sheet.select_part("right_finger_index")
	sheet.heal_selected()
	check(not sheet.person.is_missing("right_finger_index"), "Heal gives the finger back")
	sheet.select_part("right_forearm")
	sheet.cut_selected()
	check(sheet.person.is_missing("right_hand") and float(sheet.result["activities"]["weapon_one"]["value"]) == 0.0,
			"without the right forearm a right-hander can't hold a one-handed weapon")
	sheet.pick_meter("act:weapon_one")
	check(sheet.why_label.get_parsed_text().contains("Impossible"), "...and the Why box says it's impossible")
	sheet.reset_body()
	check(not sheet.person.is_missing("right_finger_index") and not sheet.person.is_missing("right_hand"),
			"Reset body undoes the tests")
	sheet.new_person(4242)
	check(sheet.person.seed_value == 4242, "New person makes someone else")
	for tab in 6:
		sheet.show_tab(tab)
		await process_frame
	sheet.queue_free()
	await process_frame
	# Opened from a duel: both fighters.
	var s := Soldier.new()
	s.name = "Duelric"
	s.body.lose_part("right_forearm", s.body_event("a duel"))
	BodyProfile.to_show = [BodyProfile.from_soldier(s), BodyProfile.random(5)]
	BodyProfile.back_to = ""
	var sheet2 = load("res://scenes/character_sheet.tscn").instantiate()
	root.add_child(sheet2)
	for i in 3:
		await process_frame
	check(sheet2.people.size() == 2 and sheet2.person.name == "Duelric", "the sheet shows the fighters it was given")
	check(sheet2.person.is_missing("right_hand"), "...with their wounds")
	sheet2.queue_free()
	BodyProfile.to_show = []
	await process_frame


func _report() -> void:
	for seed_number in [1, 2, 3]:
		var b := BodyProfile.random(seed_number)
		var r := BodyFunctions.evaluate(b)
		print("\n%s, %d, %s, %d cm, %d kg, %s" % [b.name, b.age, b.hand_text(), b.height_cm, b.mass_kg, b.build_text()])
		for e in b.history:
			print("   past: %s (%s): %d injuries" % [e["cause"], e["when"], e["injuries"].size()])
		for l in BodyFunctions.limitations(b, r):
			print("   %-28s %3d%%  %s" % [l["label"], roundi(100 * float(l["value"])), BodyFunctions.reason_text(b, l["reason"])])
