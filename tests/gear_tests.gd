extends SceneTree
## Checks gear quality and wear (data/gear_quality.gd, data/gear_parts.gd,
## combat/gear.gd and how the combat rules use them):
##   godot --headless --path . --script res://tests/gear_tests.gd

var failures := 0
var checks := 0


func _init() -> void:
	_data()
	_numbers()
	_old_items()
	_armour_wear()
	_failures()
	_weapons()
	_both_paths()
	_series()
	print("GEAR TESTS: %d checks, %d failed" % [checks, failures])
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL  ", what)


func _near(a: float, b: float, eps := 0.01) -> bool:
	return absf(a - b) <= eps


# ------------------------------------------------------------------ data

func _data() -> void:
	print("Construction data")
	for w in WeaponData.WEAPONS:
		var c := GearParts.of("weapon", w)
		check(not c.is_empty(), "%s has a construction" % w)
		var roles := {}
		for p in c.get("parts", {}):
			roles[c["parts"][p]["role"]] = true
			check(c["parts"][p]["words"].size() == 3, "%s %s has 3 words" % [w, p])
		check(roles.has("edge") or roles.has("head"), "%s has an edge or a head" % w)
	for a in ArmorData.ARMOR:
		var c := GearParts.of("armour", a)
		var covers := 0
		for p in c.get("parts", {}):
			if c["parts"][p]["role"] == "cover":
				covers += 1
		check(covers == 1, "%s has exactly one cover part" % a)
	for s in ArmorData.SHIELDS:
		var c := GearParts.of("shield", s)
		check(c.get("parts", {}).has("board") and c["parts"].has("grip"), "%s has a board and a grip" % s)
	for m in MaterialData.MATERIALS:
		var md: Dictionary = MaterialData.MATERIALS[m]
		check(md.has("durability") and md.has("mass") and md.has("hardness") and not md.has("quality"),
				"%s: durability, mass, hardness (and no old quality field)" % m)
	check(GearQuality.LEVELS.size() == 6, "six qualities Q0..Q5")
	var dur := [1.0, 1.05, 1.1, 1.18, 1.25, 1.35]
	for q in 6:
		check(_near(float(GearQuality.LEVELS[q]["durability"]), dur[q]) and _near(float(GearQuality.LEVELS[q]["bonus"]), 0.01 * q, 0.0001),
				"Q%d: durability x%.2f, bonus %d points" % [q, dur[q], q])
	check(GearQuality.factor(1.0) == 1.0 and GearQuality.factor(0.7) == 1.0 and _near(GearQuality.factor(0.69), 0.85)
			and _near(GearQuality.factor(0.3), 0.85) and _near(GearQuality.factor(0.29), 0.6) and _near(GearQuality.factor(0.001), 0.6)
			and GearQuality.factor(0.0) == 0.0, "condition steps: 100% / 85% / 60% / 0")


# ------------------------------------------------------------------ the example from the spec

func _plate(mat: String, q: int) -> Dictionary:
	return {"id": "breastplate", "material": mat, "quality": q}


func _resist(piece: Dictionary, kind: String, area := "upper_body") -> float:
	var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
	return float(ad[kind]) * float(MaterialData.MATERIALS[piece["material"]]["armor"]) * Gear.zone_factor(piece, area)


func _numbers() -> void:
	print("Numbers (breastplate example)")
	var b5 := _plate("bronze", 5)
	var i0 := _plate("iron", 0)
	var s0 := _plate("steel", 0)
	check(_near(_resist(b5, "cut"), 33.75) and _near(_resist(b5, "pierce"), 27.0), "bronze Q5: cut 33.75, pierce 27")
	check(_near(_resist(i0, "cut"), 36.0) and _near(_resist(i0, "pierce"), 28.8), "iron Q0: cut 36, pierce 28.8")
	check(_near(_resist(s0, "cut"), 45.0) and _near(_resist(s0, "pierce"), 36.0), "steel Q0: cut 45, pierce 36")
	check(_near(Gear.max_points("armour", b5, "plate"), 121.5) and _near(Gear.max_points("armour", i0, "plate"), 100.0)
			and _near(Gear.max_points("armour", s0, "plate"), 135.0), "durability 121.5 / 100 / 135")
	check(40.0 > _resist(b5, "cut") and 40.0 > _resist(i0, "cut") and 40.0 <= _resist(s0, "cut"),
			"a cut of 40 goes through bronze and iron, steel stops it")
	var ad: Dictionary = ArmorData.ARMOR["breastplate"]
	check(_near(Gear.cover(s0, ad, "upper_body", "upper_body"), 0.95) and _near(Gear.cover(b5, ad, "upper_body", "upper_body"), 1.0)
			and _near(Gear.cover(b5, ad, "lower_body", "lower_body"), 0.55) and Gear.cover(b5, ad, "head", "head") == 0.0,
			"quality fit: 95% -> 100%, 50% -> 55%, uncovered stays uncovered")
	var copper_mail := {"id": "mail_shirt", "material": "copper"}
	check(_near(Gear.load_factor("armour", copper_mail), 1.14, 0.005) and _near(Gear.load_factor("armour", {"id": "mail_shirt", "material": "steel"}), 1.0),
			"a copper mail shirt weighs 1.14 x the steel one")
	check(_near(Gear.mass("weapon", {"id": "sword", "material": "steel"}), float(WeaponData.WEAPONS["sword"]["weight"]), 0.05),
			"the sword's parts weigh what the sword weighs")


# ------------------------------------------------------------------ old gear

func _old_items() -> void:
	print("Gear from before quality existed")
	var old := {"id": "mail_shirt", "material": "iron"}
	check(Gear.quality(old) == 0 and Gear.condition("armour", old, "rings", "upper_body") == 1.0 and Gear.zone_factor(old, "upper_body") == 1.0,
			"an old item is Q0 in full condition")
	var cl := Gear.clean("armour", old)
	check(cl["quality"] == 0 and not cl.has("hp"), "cleaning an old item gives Q0, as new")
	var worn := Gear.clean("armour", {"id": "breastplate", "material": "steel", "quality": 9,
			"hp": {"upper_body": 50.0, "straps": 999, "nonsense": 3, "plate": 1}, "sharp": 4})
	check(worn["quality"] == 5 and _near(float(worn["hp"]["upper_body"]), 50.0) and _near(float(worn["hp"]["straps"]), 54.0)
			and not worn["hp"].has("nonsense") and not worn["hp"].has("plate") and worn["sharp"] == 1.0, "a saved item is cleaned (quality, points, sharpness clamped)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var s := UnitFactory.make("knight", 0, rng)
	var all_q0 := Gear.quality(s.weapon) == 0
	for p in s.armor:
		all_q0 = all_q0 and Gear.quality(p) == 0 and not p.has("hp")
	check(all_q0, "standard soldiers carry ordinary (Q0) gear, as new")


# ------------------------------------------------------------------ armour wear

func _armour_wear() -> void:
	print("Armour wear")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var s := UnitFactory.make("swordsman", 0, rng)
	s.armor = [{"id": "breastplate", "material": "steel"}, {"id": "gambeson", "material": "cloth"}]
	s.compute_quick_armor()
	var plate: Dictionary = s.armor[0]
	var fresh: float = s.quick_armor["edge"]
	var out: Array = []
	# 135 points; wear 50 -> 63 % (damaged)
	Gear.wear("armour", plate, "plate", "upper_body", 50.0, out)
	check(out.size() == 1 and out[0]["old"] == 0 and out[0]["new"] == 1, "crossing 70% is reported (sound -> damaged)")
	check(_near(Gear.zone_factor(plate, "upper_body"), 0.85) and Gear.zone_factor(plate, "lower_body") == 1.0, "only the worn spot is damaged")
	out.clear()
	Gear.wear("armour", plate, "plate", "upper_body", 1.0, out)
	check(out.is_empty(), "small wear inside a step reports nothing")
	s.compute_quick_armor()
	check(s.quick_armor["edge"] < fresh, "damaged armour lowers the average protection (%.1f < %.1f)" % [s.quick_armor["edge"], fresh])
	Gear.wear("armour", plate, "plate", "upper_body", 500.0, out)
	var ad: Dictionary = ArmorData.ARMOR["breastplate"]
	check(Gear.cover(plate, ad, "upper_body", "upper_body") == 0.0 and Gear.cover(plate, ad, "lower_body", "lower_body") > 0.0,
			"split open at the chest: the chest is bare, the belly still covered")
	check(Gear.wear_text("armour", plate).contains("chest 0%"), "wear text names the spot (%s)" % Gear.wear_text("armour", plate))
	Gear.repair(plate)
	check(Gear.cover(plate, ad, "upper_body", "upper_body") > 0.9 and Gear.wear_text("armour", plate) == "", "repair makes it as new")
	# A detailed blow wears the exact piece and spot it met.
	var res := CombatResolver.new(rng)
	var ev := CombatEvent.new()
	var r := res._apply_armor(s, "upper_body", "edge", 30.0, false, ev)
	var worn_any := false
	for w in r["worn"]:
		worn_any = worn_any or float(w[1]) > 0.0
	check(r.has("worn") and (worn_any or ev.armor_steps.is_empty() or ev.armor_steps[0]["result"] == "gap"), "the armour step lists what soaked the blow")


# ------------------------------------------------------------------ failures

func _failures() -> void:
	print("Broken parts")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var res := CombatResolver.new(rng)
	var s := UnitFactory.make("knight", 0, rng)
	s.armor = [{"id": "breastplate", "material": "steel"}, {"id": "mail_shirt", "material": "steel"}]
	s.compute_quick_armor()
	var before: float = s.quick_armor["edge"]
	var ev := CombatEvent.new()
	ev.detailed = true
	var out: Array = []
	Gear.wear("armour", s.armor[0], "straps", "", 1000.0, out)
	res._gear_changes(s, out, ev)
	check(s.armor.size() == 1 and s.armor[0]["id"] == "mail_shirt", "straps at 0: the breastplate falls off")
	check(s.dropped.size() == 1 and s.dropped[0].contains("breastplate"), "and is among the dropped things")
	check(s.quick_armor["edge"] < before, "the average protection is worked out again")
	var fell := false
	for e in res.events:
		if e.status == "armour_falls" and e.detail == "breastplate":
			fell = true
			check(Narrator.line(e, false).contains("falls off"), "the log says it falls off: " + Narrator.line(e, false))
	check(fell, "an armour_falls event is written")
	# The weapon's blade.
	s.weapon = {"id": "sword", "material": "copper"}
	out.clear()
	Gear.wear("weapon", s.weapon, "blade", "", 1000.0, out)
	res._gear_changes(s, out, ev)
	check(s.weapon.is_empty() and s.dropped[-1].begins_with("broken"), "blade at 0: the sword breaks and is dropped")
	# A haft.
	s.weapon = {"id": "mace", "material": "iron"}
	out.clear()
	Gear.wear("weapon", s.weapon, "haft", "", 1000.0, out)
	res._gear_changes(s, out, ev)
	check(s.weapon.is_empty(), "haft at 0: the mace can't be used")
	# A shield's grip and board.
	s.shield = {"id": "round_shield", "rim": "iron"}
	check(Gear.has_part("shield", s.shield, "rim") and not Gear.has_part("shield", {"id": "round_shield"}, "rim"), "a rim only when one is picked")
	out.clear()
	Gear.block_wear(s.shield, 30.0, "edge", out)
	var rim_used := Gear.condition("shield", s.shield, "rim") < 1.0
	check(rim_used and Gear.condition("shield", s.shield, "board") > Gear.condition("shield", {"id": "round_shield", "hp": {"board": 120.0 - 30.0 * 0.25}}, "board") - 0.001,
			"the rim takes part of the board's wear")
	Gear.wear("shield", s.shield, "board", "", 80.0, out)
	check(_near(Gear.shield_factor(s.shield), 0.6) or _near(Gear.shield_factor(s.shield), 0.85), "a worn board blocks less (x%.2f)" % Gear.shield_factor(s.shield))
	out.clear()
	Gear.wear("shield", s.shield, "grip", "", 1000.0, out)
	res._gear_changes(s, out, ev)
	check(s.shield.is_empty(), "grip at 0: the shield is dropped")
	var lines := 0
	for e in res.events:
		if e.status in ["weapon_breaks", "shield_breaks"]:
			lines += 1
			check(Narrator.line(e, true) != "", "gear lines read cleanly")
	check(lines == 3, "three breaking events (sword, mace, shield): %d" % lines)


# ------------------------------------------------------------------ weapons

func _weapons() -> void:
	print("Edges and sharpness")
	var out: Array = []
	var steel := {"id": "sword", "material": "steel"}
	var copper := {"id": "sword", "material": "copper"}
	var steel5 := {"id": "sword", "material": "steel", "quality": 5}
	for w in [steel, copper, steel5]:
		Gear.weapon_contact(w, 30.0, 1.0, "edge", true, out)
	check(Gear.sharpness(copper) < Gear.sharpness(steel) and Gear.sharpness(steel) < Gear.sharpness(steel5),
			"copper dulls faster than steel, masterwork slowest (%.3f %.3f %.3f)" % [Gear.sharpness(copper), Gear.sharpness(steel), Gear.sharpness(steel5)])
	check(Gear.edge_factor(copper) < 1.0 and Gear.edge_factor({"id": "sword", "material": "iron"}) == 1.0, "a dull edge cuts less; a new one fully")
	var cut0 := Gear.condition("weapon", copper, "hilt")
	check(cut0 < 1.0, "the hilt takes the shock")
	var mace := {"id": "mace", "material": "iron"}
	Gear.weapon_contact(mace, 30.0, 1.0, "blunt", true, out)
	check(not mace.has("sharp") and Gear.condition("weapon", mace, "head") < 1.0, "a mace head wears but has no edge to dull")
	Gear.sharpen(copper)
	check(Gear.sharpness(copper) == 1.0 and Gear.condition("weapon", copper, "hilt") < 1.0, "sharpening brings back the edge, not the hilt")
	# Quality in the rolls: a masterwork weapon misses less, a masterwork shield blocks more.
	var rng := RandomNumberGenerator.new()
	var misses := [0, 0]
	var blocks := [0, 0]
	for q in [0, 1]:
		rng.seed = 77
		var res := CombatResolver.new(rng)
		var a := UnitFactory.make("levy", 0, rng)
		var d := UnitFactory.make("levy", 1, rng)
		a.weapon = {"id": "spear", "material": "iron", "quality": q * 5}
		d.shield = {"id": "round_shield", "quality": q * 5}
		d.weapon = {}
		for i in 4000:
			var o := res._roll_defense(a, d, "spear")
			if o == "miss":
				misses[q] += 1
			elif o == "block":
				blocks[q] += 1
	check(misses[1] < misses[0], "Q5 misses less (%d < %d of 4000)" % [misses[1], misses[0]])
	check(blocks[1] > blocks[0], "a Q5 shield blocks more (%d > %d)" % [blocks[1], blocks[0]])


# ------------------------------------------------------------------ both paths

func _duel(seed_value: int, detailed: bool, red_gear: Callable) -> Array[Soldier]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var a := UnitFactory.make("swordsman", 0, rng)
	red_gear.call(a)
	a.compute_quick_armor()
	var b := UnitFactory.make("knight", 1, rng)
	var aa: Array[Soldier] = [a]
	var bb: Array[Soldier] = [b]
	var bt := Battle.new(aa, bb, seed_value)
	bt.focus_mode = "all" if detailed else "none"
	bt.run()
	bt.release()
	return [a, b]


func _both_paths() -> void:
	print("Detailed and quick fights wear the same state")
	var wear_d := 0.0
	var wear_q := 0.0
	var dull_d := 0.0
	var dull_q := 0.0
	var gear_d := 0
	var gear_q := 0
	var n := 120
	var plate_gear := func(s: Soldier) -> void:
		s.armor = [{"id": "breastplate", "material": "iron"}, {"id": "gambeson", "material": "cloth"}]
	for i in n:
		var d := _duel(1000 + i, true, plate_gear)
		var q := _duel(1000 + i, false, plate_gear)
		for pair in [[d, true], [q, false]]:
			var who: Array = pair[0]
			var red: Soldier = who[0]
			var blue: Soldier = who[1]
			var lost := 0.0
			for p in red.armor:
				if p["id"] == "breastplate":
					lost = 1.0 - Gear.condition("armour", p, "plate", "upper_body")
			if red.armor.is_empty() or red.armor[0]["id"] != "breastplate":
				lost = 1.0
			var dull := 1.0 - Gear.sharpness(blue.weapon) if not blue.weapon.is_empty() else 0.0
			if pair[1]:
				wear_d += lost
				dull_d += dull
				gear_d += 1 if red.armor[0].has("hp") else 0
			else:
				wear_q += lost
				dull_q += dull
				gear_q += 1 if red.armor[0].has("hp") else 0
	print("    iron breastplate, chest worn on average: detailed %.1f%%, quick %.1f%%; knight's edge dulled: detailed %.1f%%, quick %.1f%%" % [
			100.0 * wear_d / n, 100.0 * wear_q / n, 100.0 * dull_d / n, 100.0 * dull_q / n])
	check(gear_d > n / 3 and gear_q > n / 4, "both kinds of fight wear the armour (%d and %d of %d)" % [gear_d, gear_q, n])
	check(wear_d > 0.0 and wear_q > 0.0 and wear_q / wear_d > 0.5 and wear_q / wear_d < 2.0, "by about the same amount")
	check(dull_d > 0.0 and dull_q > 0.0 and dull_q / dull_d > 0.4 and dull_q / dull_d < 2.5, "and dull the edge about the same")


# ------------------------------------------------------------------ several fights

func _series() -> void:
	print("Gear carried through several fights")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var d := Designs.standard("knight")
	var s := UnitFactory.make_design(d, 0, rng)
	var kept: Array = s.armor.duplicate()
	var first_cond := -1.0
	for fight in 4:
		var a := UnitFactory.make_design(d, 0, rng)
		a.armor = kept.duplicate()
		a.compute_quick_armor()
		var b := UnitFactory.make("swordsman", 1, rng)
		var aa: Array[Soldier] = [a]
		var bb: Array[Soldier] = [b]
		var bt := Battle.new(aa, bb, 500 + fight)
		bt.focus_mode = "none"
		bt.run()
		bt.release()
		kept = a.armor.duplicate()
		var total := 0.0
		for p in kept:
			for area in Gear.zones(p["id"]):
				total += Gear.condition("armour", p, Gear.cover_part(p), area)
		if fight == 0:
			first_cond = total
		if fight == 3:
			check(total < first_cond or kept.size() < s.armor.size(), "armour keeps wearing over fights (%.2f -> %.2f)" % [first_cond, total])
