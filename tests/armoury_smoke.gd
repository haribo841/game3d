extends SceneTree
## Opens the Armoury (the character editor) without a window and checks it:
## gear changes redress the 3D fighter, two-handed weapons drop the shield,
## the build sliders change the numbers, the body and the price,
## prices are measured and saved, quality is picked apart from the metal
## (and old designs load as Q0), designs load back from disk, and a design
## can be bought and placed in the campaign, fights there with its gear, and
## fights in the duel arena.
##   godot --headless --path . --script res://tests/armoury_smoke.gd
## Uses its own save file (user://test_designs.cfg), never your designs.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	Designs.save_path = "user://test_designs.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	Designs.forget_loaded()
	Designs.resume_level = -1

	# Every armour piece is in exactly one slot.
	for piece in ArmorData.ARMOR:
		var n := 0
		for s in Designs.ARMOUR_SLOTS:
			if piece in s["pieces"]:
				n += 1
		check(n == 1, "%s is in exactly one armour slot (%d)" % [piece, n])

	# The usual gear of every unit type is a valid design.
	for t in UnitTypes.TYPES:
		var d := Designs.standard(t)
		check(Designs.sanitize(d)["armour"].size() == d["armour"].size(), "%s: the usual gear is all valid" % t)

	var a = load("res://scenes/armoury.tscn").instantiate()
	root.add_child(a)
	for i in 3:
		await process_frame
	check(Designs.all().size() == 1, "a first design is made when there are none")
	check(a.model != null and a.model.weapon_id == "sword", "the fighter holds the swordsmen's sword")
	a.finish_rating()
	check(a.design.has("cost"), "the first design gets a price")
	var std := int(a.design["cost"])
	print("swordsmen with their usual gear: %d gold (shop: %d), duels won %.2f (standard %.2f)" % [
			std, Campaign.UNITS["swordsman"]["cost"], a.design["win"], a.design["base_win"]])
	check(absi(std - int(Campaign.UNITS["swordsman"]["cost"])) <= 25, "the usual gear costs about the shop price")

	# A two-handed weapon takes the shield away; the fighter is redressed.
	check(a.design["shield"] != "", "swordsmen start with a shield")
	a.set_weapon("great_axe")
	check(a.design["shield"] == "", "a two-handed weapon takes the shield away")
	check(a.shield_option.disabled, "the shield list is greyed out with a two-handed weapon")
	await process_frame
	check(a.model.weapon_id == "great_axe" and not a.model.has_shield(), "the fighter now holds a great axe, no shield")
	check(not a.design.has("cost"), "changing gear forgets the old price")

	# Armour pieces and their metal.
	a.set_piece("plate", "breastplate")
	a.set_piece_material("plate", "steel")
	a.set_piece("head", "great_helm")
	a.set_piece("hands", "gauntlets")
	var found := false
	for p in a.soldier.armor:
		if p["id"] == "breastplate" and p["material"] == "steel":
			found = true
	check(found, "the soldier wears a steel breastplate")
	check(a.soldier.armor[0]["id"] in ["breastplate", "great_helm", "gauntlets"], "outermost armour comes first")
	var tiles: Dictionary = a.model.look["tiles"]
	check(tiles["upper_body"]["front"] == "plate_front", "the 3D chest shows plate (%s)" % tiles["upper_body"]["front"])
	check(tiles["head"]["front"] == "face_great", "the 3D head shows the great helm")
	check(tiles["hand"]["all"] == "hand_gauntlet", "the 3D hands show gauntlets")
	# The level of detail button: LOD0 to LOD3 and back, fewer triangles each time.
	var tris := []
	for k in 4:
		tris.append(a.model.triangles())
		check(a.lod_button.text.begins_with("LOD%d" % k), "the LOD button says LOD%d (%s)" % [k, a.lod_button.text])
		a.cycle_lod()
	check(tris[0] > tris[1] and tris[1] > tris[2] and tris[2] > tris[3], "each level has fewer triangles %s" % [tris])
	check(a.preview_lod == 0 and a.model.lod == 0, "after LOD3 it is back at LOD0")
	a.set_piece("hands", "")
	check(not a.design["armour"].has("hands") and a.model.look["tiles"]["hand"]["all"] == "hand_skin", "taking gauntlets off shows bare hands")

	# The price is measured over a few frames, like on screen.
	var frames := 0
	while a.rater != null and not a.rater.done and frames < 2000:
		a._process(0.016)
		frames += 1
	check(a.design.has("cost"), "the price is measured within %d frames" % frames)
	var heavy := int(a.design["cost"])
	print("swordsmen with a great axe, steel breastplate and great helm: %d gold after %d frames" % [heavy, frames])
	check(heavy > std, "more armour costs more (%d > %d)" % [heavy, std])

	# Swing and block play without errors.
	a.swing()
	for i in 30:
		a._process(0.03)
	a.block()
	for i in 20:
		a._process(0.03)

	# Build sliders: the numbers, the body and the price.
	var first_key: String = Designs.key_of(a.design)
	var usual := Designs.usual_build("swordsman")
	for k in Designs.STATS:
		check(is_equal_approx(float(a.design["build"][k]), float(usual[k])), "the design starts with the swordsmen's usual %s" % k)
		check(absf(a.build_sliders[k].value - float(usual[k])) <= 0.011, "the %s slider shows it" % k)
	var shoulder0: float = a.model.joints["shoulder_r"].position.x
	var arm0: float = a.model._attached("right_upper_arm").data.volume()
	var neck0: float = a.model._attached("neck").data.volume()
	var hips0: float = a.model.rest["hips"].y
	a.build_sliders["strength"].value = 1.5          # like dragging the slider
	check(is_equal_approx(float(a.design["build"]["strength"]), 1.5), "the strength slider sets the design's strength")
	check(is_equal_approx(a.soldier.strength, 1.5), "the fighter shown has exactly the strength on the slider")
	check(not a.design.has("cost") and a.rater != null, "a new build is priced again")
	check(a.model.joints["shoulder_r"].position.x > shoulder0 * 1.15, "strong: broader shoulders (%.3f -> %.3f)" % [shoulder0, a.model.joints["shoulder_r"].position.x])
	var arm1: float = a.model._attached("right_upper_arm").data.volume()
	check(arm1 > arm0 * 1.4, "strong: thicker arms (volume %.5f -> %.5f)" % [arm0, arm1])
	a.set_stat("toughness", 1.5)
	check(a.model._attached("neck").data.volume() > neck0 * 1.5, "tough: a thicker neck")
	a.finish_rating()
	var strong_cost := int(a.design["cost"])
	check(Designs.shop_text(a.design).contains("very strong, very tough"), "the shop says how they are built (%s)" % Designs.shop_text(a.design))
	a.set_stat("strength", 0.7)
	a.set_stat("toughness", 0.7)
	check(a.model._attached("right_upper_arm").data.volume() < arm0 * 0.8, "weak: thinner arms")
	a.finish_rating()
	var weak_cost := int(a.design["cost"])
	print("swordsmen with that gear: weak and frail %d gold, as usual %d gold, very strong and very tough %d gold" % [weak_cost, heavy, strong_cost])
	check(strong_cost > heavy and weak_cost < heavy, "strong and tough soldiers cost more, weak and frail ones less")
	a.set_stat("agility", 1.5)
	check(a.model.rest["hips"].y > hips0 * 1.03, "quick: longer legs (hips at %.3f -> %.3f)" % [hips0, a.model.rest["hips"].y])
	a.usual_build()
	check(Designs.has_usual_build(a.design) and a.model.joints["shoulder_r"].position.x == shoulder0, "Usual build puts the numbers and the body back")
	check(Designs.shop_text(a.design).begins_with("Swordsmen with"), "the usual build is not mentioned in the shop")
	a.set_stat("agility", 1.4)
	a.set_stat("strength", 1.2)
	# Soldiers of the design are rolled close to its build.
	var rng := RandomNumberGenerator.new()
	var inside := 0
	for i in 200:
		rng.seed = i
		var sd := UnitFactory.make_design(a.design, 0, rng)
		if absf(sd.agility - 1.4) <= Designs.build_spread("swordsman", "agility") + 0.0001 and absf(sd.strength - 1.2) <= Designs.build_spread("swordsman", "strength") + 0.0001:
			inside += 1
	check(inside == 200, "every soldier of the design is built close to its numbers (%d of 200)" % inside)

	# Levies in full steel and levies in nothing.
	a.new_design()
	check(Designs.all().size() == 2, "New adds a design")
	a.set_base("levy")
	check(a.design["name"].begins_with("My levies") or a.design["name"].begins_with("My swordsmen"), "the name follows the unit type (%s)" % a.design["name"])
	check(Designs.has_usual_build(a.design) and is_equal_approx(a.soldier.strength, float(Designs.usual_build("levy")["strength"])), "a new unit type brings its usual build")
	a.set_weapon("spear")
	a.set_weapon_material("steel")
	a.set_shield("kite_shield")
	for e in [["head", "helm"], ["body", "mail_shirt"], ["plate", "breastplate"], ["legs", "mail_leggings"], ["shins", "greaves"]]:
		a.set_piece(e[0], e[1])
		a.set_piece_material(e[0], "steel")
	a.finish_rating()
	var steel_levies := int(a.design["cost"])
	a.name_edit.text = "Iron wall"
	a.name_edit.text_changed.emit("Iron wall")
	var steel_key: String = Designs.key_of(a.design)
	a.copy_design()
	a.set_weapon("")
	a.set_shield("")
	for s in Designs.ARMOUR_SLOTS:
		a.set_piece(s["id"], "")
	a.finish_rating()
	var naked := int(a.design["cost"])
	print("levies in steel: %d gold, levies with bare hands and no armour: %d gold (shop levies: %d)" % [
			steel_levies, naked, Campaign.UNITS["levy"]["cost"]])
	check(steel_levies > int(Campaign.UNITS["levy"]["cost"]) and naked < int(Campaign.UNITS["levy"]["cost"]), "steel costs more than the shop levies, nothing costs less")
	check(Designs.all().size() == 3, "Copy adds a design")
	var naked_key: String = Designs.key_of(a.design)
	a.delete_design()
	check(Designs.all().size() == 3, "one click on Delete does not delete yet")
	a.delete_design()
	check(Designs.all().size() == 2 and Designs.find(naked_key).is_empty(), "a second click deletes")

	# Quality: picked apart from the metal, carried into battle, priced.
	a.select(steel_key)
	a.copy_design()
	var q0_cost := int(a.design["cost"]) if a.design.has("cost") else steel_levies
	a.set_all_quality(5)
	check(int(a.design["weapon_quality"]) == 5 and int(a.design["shield_quality"]) == 5, "All gear: Q5 sets the weapon and shield")
	var all5 := true
	for slot in a.design["armour"]:
		all5 = all5 and int(a.design["armour"][slot][2]) == 5
	check(all5, "and every armour piece")
	var plate_metal: String = a.design["armour"].get("plate", ["", ""])[1]
	a.set_piece_quality("plate", 3)
	check(a.design["armour"].get("plate", ["", "", 0])[1] == plate_metal, "quality does not change the metal")
	a.set_shield_rim("bronze")
	check(a.slot_qs["plate"].visible == a.design["armour"].has("plate") and a.weapon_q.visible, "quality lists show where there is a piece")
	a.finish_rating()
	var q5_cost := int(a.design["cost"])
	print("levies in steel: Q0 %d gold; Q5 (chest plate Q3, bronze shield rim) %d gold" % [q0_cost, q5_cost])
	check(q5_cost > q0_cost, "better-made gear costs more (%d > %d)" % [q5_cost, q0_cost])
	var qrng := RandomNumberGenerator.new()
	qrng.seed = 3
	var qs := UnitFactory.make_design(a.design, 0, qrng)
	var plate_q := -1
	for piece in qs.armor:
		if piece["id"] == "breastplate":
			plate_q = int(piece["quality"])
	check(int(qs.weapon["quality"]) == 5 and qs.shield.get("rim", "") == "bronze" and (plate_q == 3 or not a.design["armour"].has("plate")),
			"soldiers carry the design's quality and rim")
	check(qs.weapon_text().begins_with("masterwork"), "and the log names it (%s)" % qs.weapon_text())
	var q_key: String = Designs.key_of(a.design)
	Designs.forget_loaded()
	var qback := Designs.find(q_key)
	check(not qback.is_empty() and int(qback["weapon_quality"]) == 5 and qback["shield_rim"] == "bronze", "quality and rim load back from disk")
	a.select(q_key)
	a.delete_design()
	a.delete_design()
	check(Designs.all().size() == 2, "the quality test design is deleted again")

	# Everything is on disk.
	Designs.forget_loaded()
	var back := Designs.find(steel_key)
	check(not back.is_empty() and back["name"] == "Iron wall", "designs load back from disk with their names")
	check(not back.is_empty() and back["armour"].get("plate", []) == ["breastplate", "steel", 0], "and with their gear")
	check(not back.is_empty() and int(back.get("cost", -1)) == steel_levies, "and with their price")
	var first := Designs.find(first_key)
	check(not first.is_empty() and is_equal_approx(float(first["build"]["agility"]), 1.4) and is_equal_approx(float(first["build"]["strength"]), 1.2), "and with their build")
	a.queue_free()
	await process_frame

	# Damaged or old save files don't break anything.
	var bad := Designs.sanitize({"base": "levy", "weapon": "great_axe", "shield": "kite_shield",
			"armour": {"head": ["breastplate", "steel"], "feet": ["boots", "steel"], "body": ["laser", ""]}})
	check(bad["shield"] == "" and not bad["armour"].has("head") and bad["armour"]["feet"] == ["boots", "", 0] and not bad["armour"].has("body"),
			"broken designs are cleaned up")
	var old := Designs.sanitize({"base": "swordsman", "weapon": "sword", "weapon_material": "steel", "shield": "round_shield",
			"armour": {"body": ["mail_shirt", "iron"], "plate": ["breastplate", "steel"]}})
	check(old["weapon_quality"] == 0 and old["shield_quality"] == 0 and old["shield_rim"] == "" and old["armour"]["body"] == ["mail_shirt", "iron", 0],
			"designs saved before quality existed get Q0 everywhere")
	var odd_q := Designs.sanitize({"base": "levy", "weapon": "spear", "weapon_material": "iron", "weapon_quality": 99,
			"shield": "round_shield", "shield_rim": "gold", "armour": {"feet": ["boots", "", "Q9"]}})
	check(odd_q["weapon_quality"] == 5 and odd_q["shield_rim"] == "" and odd_q["armour"]["feet"] == ["boots", "", 0], "broken quality numbers are cleaned up")
	check(Designs.sanitize({"base": "dragon"}).is_empty(), "unknown unit types are refused")
	check(Designs.sanitize({"base": "knight"})["build"] == Designs.usual_build("knight"), "designs saved before the build sliders get the usual build")
	var odd: Dictionary = Designs.sanitize({"base": "levy", "build": {"strength": 9, "agility": "fast"}})["build"]
	check(is_equal_approx(odd["strength"], Designs.STAT_MAX) and is_equal_approx(odd["agility"], float(Designs.usual_build("levy")["agility"])), "broken build numbers are cleaned up")

	# The campaign: buy and place the steel levies (a company that has won
	# the first battle, with nobody left).
	Company.saving = false
	Company.current = Company.fresh(1)
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	await process_frame
	c.set_process(false)
	c.start_plan(1)
	c.clear_army()
	check(c.shop_buttons.has(steel_key), "the design is in the campaign shop")
	c.show_shop_tab(1)
	check(c.shop_pages[1].visible and not c.shop_pages[0].visible, "the designs tab shows")
	var gold0: int = c.gold_left
	var spots := Campaign.line_up([steel_key, "spearman"])
	check(c.place(steel_key, spots[0]["centre"]), "a design regiment can be placed")
	check(c.place("spearman", spots[1]["centre"]), "next to a normal regiment")
	check(c.gold_left == gold0 - steel_levies - int(Campaign.UNITS["spearman"]["cost"]), "the design costs its price")
	var planned: Dictionary = c.company.to_dict()
	c.start_fight()
	var mine := 0
	var right_gear := 0
	var pieces := Designs.armour_list(Designs.find(steel_key)).size()
	for s in c.fb.soldiers:
		if s.side == 0 and s.unit_type == "levy":
			mine += 1
			if s.weapon.get("id", "") == "spear" and s.weapon.get("material", "") == "steel" and s.shield.get("id", "") == "kite_shield" and s.armor.size() == pieces:
				right_gear += 1
	check(mine == int(Campaign.UNITS["levy"]["count"]), "the regiment has %d soldiers (%d)" % [Campaign.UNITS["levy"]["count"], mine])
	check(right_gear == mine, "every one of them carries the design's gear (%d of %d)" % [right_gear, mine])
	c.speed = 4.0
	var guard := 0
	while not c.result_panel.visible and guard < 30000:
		c._process(0.05)
		guard += 1
		if guard % 10 == 0:
			await process_frame
	check(c.result_panel.visible, "the battle with a design plays to the end")
	print("campaign battle 2 with steel levies + spearmen: %s after %.0f s" % ["won" if c.fb.result == 0 else "lost", c.fb.time])
	# Going to the Armoury (from planning) and back keeps the army.
	c.queue_free()
	await process_frame
	Company.current = Company.from_dict(planned)
	Designs.resume_level = 1
	var c2 = load("res://scenes/campaign.tscn").instantiate()
	c2.save_enabled = false
	root.add_child(c2)
	await process_frame
	c2.set_process(false)
	check(c2.phase == c2.Phase.PLAN and c2.level == 1, "back from the Armoury opens the same battle's planning")
	check(c2.placed.size() == 2 and c2.gold_left == gold0 - steel_levies - int(Campaign.UNITS["spearman"]["cost"]),
			"with the same army and gold (%d placed)" % c2.placed.size())
	check(Designs.resume_level == -1, "and only once")
	c2.queue_free()
	await process_frame

	# The duel arena: your design against a random soldier.
	Designs.duel_request = [steel_key, "random"]
	Designs.from_armoury = true
	var duel = load("res://scenes/duel.tscn").instantiate()
	root.add_child(duel)
	await process_frame
	check(duel.picks[0] == steel_key, "the duel picks your design for Red")
	var red_gear: String = duel.gear_labels[0].text     # written before the fight (gear can be dropped)
	check(red_gear.contains("steel spear") and red_gear.contains("kite shield"), "Red carries the design's gear (%s)" % red_gear)
	var g2 := 0
	while not duel.finished and g2 < 4000:
		duel._process(0.1)
		g2 += 1
		if g2 % 50 == 0:
			await process_frame
	check(duel.finished, "the duel plays to the end")
	duel.queue_free()
	Designs.from_armoury = false
	Engine.time_scale = 1.0
	await process_frame

	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	print("ARMOURY SMOKE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)
