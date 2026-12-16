class_name UnitFactory
extends RefCounted
## Rolls unique soldiers from the templates in UnitTypes.

const NAME_START := ["Al", "Bran", "Cor", "Dag", "Ed", "Fen", "Gar", "Hal", "Ing", "Jor",
		"Kel", "Lor", "Mor", "Nor", "Os", "Per", "Ran", "Sig", "Tor", "Ul", "Var", "Wen",
		"Yr", "Zor", "Ast", "Bel", "Cyn", "Dra", "Ev", "Grim"]
const NAME_END := ["ric", "win", "da", "mar", "ek", "a", "ulf", "wyn", "dis", "o", "an",
		"eth", "rid", "gar", "is", "mund", "ara", "en", "ild", "ot"]

static var _next_id := 1


static func make(type_id: String, side: int, rng: RandomNumberGenerator) -> Soldier:
	var t: Dictionary = UnitTypes.TYPES[type_id]
	var s := Soldier.new()
	s.id = _next_id
	_next_id += 1
	s.side = side
	s.unit_type = type_id
	s.unit_name = t["name"]
	s.ruthless = t.get("ruthless", 0.5)
	s.name = random_name(rng)

	var st: Dictionary = t["stats"]
	s.strength = _frange(rng, st["strength"])
	s.agility = _frange(rng, st["agility"])
	s.toughness = _frange(rng, st["toughness"])

	# Weapon and the skill to use it.
	var w: Array = t["weapons"][_pick_index(rng, t["weapons"], 1)]
	s.weapon = {"id": w[0], "material": _pick_key(rng, w[2])}
	var wd: Dictionary = WeaponData.WEAPONS[w[0]]
	var sk: Dictionary = t["skills"]
	s.skills[wd["skill"]] = _irange(rng, sk["weapon"])
	s.skills["dodge"] = _irange(rng, sk["dodge"])
	s.skills["shield"] = _irange(rng, sk["shield"])
	s.skills["unarmed"] = rng.randi_range(0, 2)

	# Shield, only with a free hand.
	var sh: Array = t["shield"]
	if not wd["two_handed"] and rng.randf() < float(sh[0]):
		s.shield = {"id": _pick_key(rng, sh[1])}

	# Armour: every entry is rolled on its own.
	for entry in t["armor"]:
		if rng.randf() >= float(entry[1]):
			continue
		var piece_id = entry[0]
		if piece_id is Array:
			piece_id = piece_id[rng.randi_range(0, piece_id.size() - 1)]
		var ad: Dictionary = ArmorData.ARMOR[piece_id]
		var material: String = ad.get("material", "iron")
		if ad["metal"]:
			material = "iron"
			if entry.size() > 2:
				material = _pick_key(rng, entry[2])
		s.armor.append({"id": piece_id, "material": material})
	# Clothes under it all (no dice, so the same soldiers come out as before
	# clothes were items).
	for piece_id in UnitTypes.clothes_of(type_id):
		s.armor.append({"id": piece_id, "material": ArmorData.ARMOR[piece_id].get("material", "cloth")})
	# Outermost layer first, because that is the order a blow meets them.
	s.armor.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])

	s.max_blood = 100.0
	s.blood = s.max_blood
	s.compute_quick_armor()
	return s


## Rolls a soldier of one of your own designs (see Designs): skills come from
## the design's unit type, the build is rolled close to the design's build
## numbers, the gear is exactly what the design says (its metal and quality),
## new. Soldiers of the standard unit types carry ordinary (Q0) gear.
static func make_design(d: Dictionary, side: int, rng: RandomNumberGenerator) -> Soldier:
	var t: Dictionary = UnitTypes.TYPES[d["base"]]
	var s := Soldier.new()
	s.id = _next_id
	_next_id += 1
	s.side = side
	s.unit_type = d["base"]
	s.unit_name = t["name"]
	s.ruthless = t.get("ruthless", 0.5)
	s.name = random_name(rng)

	# Build: close to the design's numbers (the unit type's usual build if it has none).
	var build: Dictionary = d.get("build", Designs.usual_build(d["base"]))
	s.strength = _around(rng, float(build["strength"]), Designs.build_spread(d["base"], "strength"))
	s.agility = _around(rng, float(build["agility"]), Designs.build_spread(d["base"], "agility"))
	s.toughness = _around(rng, float(build["toughness"]), Designs.build_spread(d["base"], "toughness"))

	# Trained with whatever weapon the design gives them.
	var sk: Dictionary = t["skills"]
	var weapon_skill := _irange(rng, sk["weapon"])
	s.skills["dodge"] = _irange(rng, sk["dodge"])
	s.skills["shield"] = _irange(rng, sk["shield"])
	s.skills["unarmed"] = rng.randi_range(0, 2)
	if d["weapon"] != "":
		s.weapon = Designs.weapon_item(d)
		s.skills[WeaponData.WEAPONS[d["weapon"]]["skill"]] = weapon_skill
		if not WeaponData.WEAPONS[d["weapon"]]["two_handed"] and d["shield"] != "":
			s.shield = Designs.shield_item(d)
	elif d["shield"] != "":
		s.shield = Designs.shield_item(d)
	s.armor = Designs.armour_list(d)

	s.max_blood = 100.0
	s.blood = s.max_blood
	s.compute_quick_armor()
	return s


## A soldier of a unit type ("levy") or of one of your designs ("my:3").
static func make_any(key: String, side: int, rng: RandomNumberGenerator) -> Soldier:
	if Designs.is_key(key):
		var d := Designs.find(key)
		if not d.is_empty():
			return make_design(d, side, rng)
		key = "levy"
	return make(key, side, rng)


## Builds an army. mix = {unit type: share}. Shares don't need to add up to 100.
static func make_army(mix: Dictionary, size: int, side: int, rng: RandomNumberGenerator) -> Array[Soldier]:
	var army: Array[Soldier] = []
	var keys := mix.keys()
	var weights := []
	for k in keys:
		weights.append(float(mix[k]))
	for i in size:
		var type_id: String = keys[_pick_index_from_weights(rng, weights)]
		army.append(make(type_id, side, rng))
	return army


static func random_name(rng: RandomNumberGenerator) -> String:
	return NAME_START[rng.randi_range(0, NAME_START.size() - 1)] + NAME_END[rng.randi_range(0, NAME_END.size() - 1)]


static func _frange(rng: RandomNumberGenerator, r: Array) -> float:
	return rng.randf_range(float(r[0]), float(r[1]))


## A number within `spread` of `centre`.
static func _around(rng: RandomNumberGenerator, centre: float, spread: float) -> float:
	return rng.randf_range(centre - spread, centre + spread)


static func _irange(rng: RandomNumberGenerator, r: Array) -> int:
	return rng.randi_range(int(r[0]), int(r[1]))


static func _pick_key(rng: RandomNumberGenerator, weighted: Dictionary) -> String:
	var keys := weighted.keys()
	var weights := []
	for k in keys:
		weights.append(float(weighted[k]))
	return keys[_pick_index_from_weights(rng, weights)]


static func _pick_index(rng: RandomNumberGenerator, rows: Array, weight_column: int) -> int:
	var weights := []
	for row in rows:
		weights.append(float(row[weight_column]))
	return _pick_index_from_weights(rng, weights)


static func _pick_index_from_weights(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += w
	var r := rng.randf() * total
	for i in weights.size():
		r -= weights[i]
		if r <= 0.0:
			return i
	return weights.size() - 1
