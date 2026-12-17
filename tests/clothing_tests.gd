extends SceneTree
## Checks the clothes and light armour (the first batch from Dwarf Fortress's
## clothing chart): every piece has its numbers, wear parts, slot and look;
## the layers put things in the right order; ordinary soldiers wear a tunic
## and trousers and look exactly as before; designs saved before clothes were
## items get them; hoods and turbans hide long hair; the Armoury's tabs.
##   godot --headless --path . --script res://tests/clothing_tests.gd
## Uses its own save file (user://test_clothes.cfg), never your designs.

var failures := 0
var checks := 0

const NEW := ["shirt", "tunic", "vest", "coat", "loincloth", "braies", "trousers", "leggings", "socks",
		"sandals", "shoes", "high_boots", "chausses", "gloves", "mittens", "hood", "turban"]


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


func _run() -> void:
	await process_frame
	_test_data()
	_test_layers()
	_test_soldiers()
	_test_looks()
	_test_designs()
	await _test_armoury()
	print("CLOTHING TESTS: %d checks, %d failures" % [checks, failures])
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _test_data() -> void:
	print("Every piece is complete")
	for id in NEW:
		check(ArmorData.ARMOR.has(id), "%s is in ArmorData" % id)
	for id in ArmorData.ARMOR:
		var ad: Dictionary = ArmorData.ARMOR[id]
		var ok: bool = ad.has_all(["name", "metal", "layer", "cut", "pierce", "blunt_absorb", "dodge_penalty", "covers"])
		ok = ok and (ad["metal"] or MaterialData.MATERIALS.has(ad.get("material", "")))
		check(ok, "%s has all its numbers" % id)
		check(GearParts.ARMOUR.has(id) and Gear.cover_part({"id": id, "material": ad.get("material", "iron")}) != "",
				"%s has wear parts with a cover" % id)
		check(Designs.slot_of(id) != "", "%s has a slot in the Armoury" % id)
		check(FighterLook.LOOKS.has(id), "%s has a look" % id)
		for tmpl in FighterLook.LOOKS.get(id, {}):
			check(ad["covers"].has(tmpl), "%s: looks only where it covers (%s)" % [id, tmpl])
		check(Gear.mass("armour", {"id": id, "material": ad.get("material", "iron")}) > 0.0, "%s weighs something" % id)
	# Clothes stop little, armour a lot.
	for id in ["shirt", "tunic", "trousers", "braies", "loincloth", "socks"]:
		check(float(ArmorData.ARMOR[id]["cut"]) <= 1.5, "%s stops very little (cut %.1f)" % [id, ArmorData.ARMOR[id]["cut"]])
	check(float(ArmorData.ARMOR["chausses"]["cut"]) == float(ArmorData.ARMOR["mail_leggings"]["cut"]),
			"mail chausses stop as much as mail leggings")
	for r in Designs.REGIONS:
		var n := 0
		for s in Designs.ARMOUR_SLOTS:
			n += 1 if s["region"] == r[0] else 0
		check(n >= 2, "tab %s has %d slots" % [r[1], n])


func _test_layers() -> void:
	print("Layers: what is worn over what")
	var L := func(id: String) -> float: return float(ArmorData.ARMOR[id]["layer"])
	for pair in [["tunic", "trousers"], ["tunic", "shirt"], ["vest", "tunic"], ["coat", "tunic"], ["gambeson", "coat"],
			["mail_shirt", "gambeson"], ["breastplate", "mail_shirt"], ["trousers", "braies"], ["boots", "socks"],
			["high_boots", "trousers"], ["high_boots", "leggings"], ["high_boots", "chausses"], ["greaves", "high_boots"],
			["helm", "hood"], ["leather_cap", "hood"], ["mail_coif", "hood"], ["gauntlets", "mittens"]]:
		check(L.call(pair[0]) > L.call(pair[1]), "%s is worn over %s" % pair)
	var s := _soldier(["shirt", "greaves", "tunic", "trousers", "coat", "braies"])
	var order: Array = s.armor.map(func(p): return p["id"])
	check(order[0] == "greaves" and order.back() in ["shirt", "braies"], "a soldier's list is outermost first %s" % [order])


func _test_soldiers() -> void:
	print("Ordinary soldiers")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for t in UnitTypes.TYPES:
		var s := UnitFactory.make(t, 0, rng)
		var ids: Array = s.armor.map(func(p): return p["id"])
		check("tunic" in ids and "trousers" in ids, "a %s wears a tunic and trousers" % t)
		check(ids[0] != "tunic" or ids.size() == 2 or ids[1] == "trousers", "...under the armour %s" % [ids])
	# The clothes take no dice: the same soldiers come out with or without them.
	var r1 := RandomNumberGenerator.new()
	r1.seed = 77
	var a := UnitFactory.make("knight", 0, r1)
	var after := r1.randi()
	var r2 := RandomNumberGenerator.new()
	r2.seed = 77
	var b := UnitFactory.make("knight", 0, r2)
	check(a.name == b.name and r2.randi() == after, "making soldiers uses the same random numbers")
	var bare := _soldier(["helm"])
	var dressed := _soldier(["helm", "tunic", "trousers"])
	check(dressed.quick_armor["edge"] > bare.quick_armor["edge"], "clothes add a little protection (%.2f > %.2f)" % [
			dressed.quick_armor["edge"], bare.quick_armor["edge"]])
	check(dressed.quick_armor["edge"] - bare.quick_armor["edge"] < 2.0, "...but only a little")
	check(dressed.armor_dodge_penalty() == bare.armor_dodge_penalty(), "a tunic and trousers don't slow dodging")


func _test_looks() -> void:
	print("How they look")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var s := UnitFactory.make("levy", 0, rng)
	var tiles: Dictionary = FighterLook.make(s)["tiles"]
	var gambeson: bool = s.armor.any(func(p): return p["id"] == "gambeson")
	check(tiles["upper_body"]["front"] == ("gambeson_front" if gambeson else "tunic_front"), "a levy's chest: tunic or gambeson as always")
	check(tiles["upper_leg"]["all"] == "leg_trousers" and tiles["lower_leg"]["all"] == "shin_trousers", "...and trousers")
	var naked := FighterLook._tiles({}, false)
	check(naked["upper_body"]["front"] == "skin_front" and naked["foot"]["all"] == "foot_bare", "nothing worn: bare skin")
	var t := FighterLook._tiles(FighterLook.outer_cover(_soldier(["shirt", "braies", "sandals", "hood"])), false)
	check(t["upper_body"]["front"] == "shirt_front" and t["upper_arm"]["all"] == "sleeve_shirt", "a shirt shows on chest and arms")
	check(t["lower_body"]["all"] == "braies_lower" and t["upper_leg"]["all"] == "leg_braies" and t["lower_leg"]["all"] == "leg_skin",
			"braies: hips and thighs, bare shins")
	check(t["foot"]["all"] == "sandal" and t["head"]["front"] == "face_hood" and t["neck"]["all"] == "neck_hood", "sandals and a hood")
	t = FighterLook._tiles(FighterLook.outer_cover(_soldier(["tunic", "vest", "trousers", "high_boots"])), false)
	check(t["upper_body"]["front"] == "vest_front" and t["upper_arm"]["all"] == "sleeve_tunic" and t["lower_body"]["all"] == "tunic_lower",
			"a vest over a tunic: the tunic's sleeves and skirt still show")
	check(t["lower_leg"]["all"] == "shin_boot" and t["upper_leg"]["all"] == "leg_trousers", "high boots over the trousers' shins")
	t = FighterLook._tiles(FighterLook.outer_cover(_soldier(["shirt", "coat", "trousers", "chausses", "shoes"])), false)
	check(t["upper_body"]["back"] == "coat_back" and t["lower_arm"]["all"] == "sleeve_coat", "a coat with long sleeves")
	check(t["foot"]["all"] == "shoe" and t["lower_leg"]["all"] == "shin_mail", "shoes over mail chausses")
	# Hoods and turbans hide long hair.
	var long_hair := 0
	var hidden := 0
	for k in 60:
		var h := _soldier(["hood"])
		h.name = "Hair%d" % k
		h.id = 100 + k
		var plain := _soldier([])
		plain.name = h.name
		plain.id = h.id
		if FighterLook.make(plain)["hair_style"] == "long":
			long_hair += 1
			hidden += 1 if FighterLook.make(h)["hair_style"] == "" else 0
	check(long_hair > 0 and hidden == long_hair, "a hood hides long hair (%d of %d)" % [hidden, long_hair])
	var under := _soldier(["helm", "hood"])
	var lk := FighterLook.make(under)
	check(lk["tiles"]["head"]["front"].begins_with("face_helm") and lk["tiles_under"]["head"]["front"].begins_with("face_hood"),
			"a hood under a helm: the helm far away, the hood under the helm close up")
	for id in ArmorData.ARMOR:
		var one := FighterLook.make(_soldier([id]))
		var missing: Array = []
		for key in ["tiles", "tiles_under"]:
			for tmpl in one[key]:
				for f in one[key][tmpl]:
					var v = one[key][tmpl][f]
					var n: String = v[0] if v is Array else v
					if not AtlasLayout.TILES.has(n):
						missing.append(n)
		check(missing.is_empty(), "%s: every tile is on the atlas %s" % [id, missing])


func _test_designs() -> void:
	print("Designs")
	for t in UnitTypes.TYPES:
		var d := Designs.standard(t)
		check(d["armour"].get("tunic", [""])[0] == "tunic" and d["armour"].get("trousers", [""])[0] == "trousers",
				"%s: the usual gear has a tunic and trousers" % t)
	# Saved before clothes were items (no "v"): they get a tunic and trousers.
	var old := Designs.sanitize({"id": 3, "base": "swordsman", "name": "Old", "weapon": "sword",
			"weapon_material": "iron", "shield": "", "armour": {"body": ["mail_shirt", "iron"]}})
	check(old["armour"].has("tunic") and old["armour"].has("trousers") and old["armour"].has("body"),
			"an old design gets a tunic and trousers %s" % [old["armour"].keys()])
	check(int(old["v"]) == Designs.VERSION, "...and is marked as the new version")
	# A new design without them keeps them off.
	old["armour"].erase("tunic")
	var again := Designs.sanitize(old)
	check(not again["armour"].has("tunic"), "taking the tunic off sticks")
	var list := Designs.armour_list(again)
	check(list[0]["id"] == "mail_shirt" and list.back()["id"] == "trousers", "the design's list is outermost first")


func _test_armoury() -> void:
	print("The Armoury's tabs")
	Designs.save_path = "user://test_clothes.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	Designs.forget_loaded()
	Designs.resume_level = -1
	var a = load("res://scenes/armoury.tscn").instantiate()
	root.add_child(a)
	for i in 3:
		await process_frame
	check(a.region_buttons.size() == Designs.REGIONS.size(), "one tab per body region")
	for r in Designs.REGIONS:
		a.show_region(r[0])
		var shown := 0
		var wrong := 0
		for s in Designs.ARMOUR_SLOTS:
			if a.slot_rows[s["id"]].visible:
				shown += 1
				wrong += 0 if s["region"] == r[0] else 1
		check(shown > 0 and wrong == 0 and a.region_buttons[r[0]].button_pressed, "tab %s shows only its %d rows" % [r[1], shown])
	check(a.region_buttons["body"].text.begins_with("Body ") and a.region_buttons["legs"].text.begins_with("Legs "),
			"tabs count what is worn there (%s, %s)" % [a.region_buttons["body"].text, a.region_buttons["legs"].text])
	a.set_piece("tunic", "")
	a.set_piece("shirt", "")
	a.set_piece("coat", "")
	a.set_piece("padding", "")
	a.set_piece("body", "")
	a.set_piece("plate", "")
	await process_frame
	check(a.region_buttons["body"].text == "Body", "a bare body: no count on the tab")
	check(a.model.look["tiles"]["upper_body"]["front"] == "skin_front", "...and the fighter shows a bare chest")
	a.set_piece("coat", "coat")
	a.set_piece("feet", "high_boots")
	await process_frame
	check(a.model.look["tiles"]["upper_body"]["front"] == "coat_front", "putting on a coat redresses the fighter")
	var shafts := 0
	for p in a.model.pieces:
		if p.gear_id == "high_boots":
			shafts += 1
	check(shafts == 4, "high boots are solids close up: a boot and a shaft on each leg (%d)" % shafts)
	a.set_piece("shins", "greaves")
	await process_frame
	shafts = 0
	for p in a.model.pieces:
		if p.gear_id == "high_boots":
			shafts += 1
	check(shafts == 2, "under greaves only the boots are left (the greave hides the shaft): %d" % shafts)
	# So the most armour (knight's, with high boots) stays within the table.
	var k := _soldier(["great_helm", "breastplate", "vambraces", "gauntlets", "greaves", "high_boots"])
	var tris := []
	for lod in 2:
		var m := FighterModel.new()
		m.build(k, lod)
		tris.append(m.triangles("armor"))
		m.free()
	check(tris == [272, 144], "the most armour with high boots is still 272 / 144 triangles %s" % [tris])
	a.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))


func _soldier(ids: Array) -> Soldier:
	var s := Soldier.new()
	s.name = "Dressed"
	s.id = 4
	for id in ids:
		var ad: Dictionary = ArmorData.ARMOR[id]
		s.armor.append({"id": id, "material": "iron" if ad["metal"] else ad.get("material", "cloth")})
	s.armor.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	s.compute_quick_armor()
	return s
