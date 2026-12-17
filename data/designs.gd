class_name Designs
extends RefCounted
## Your own regiments, made in the Armoury (the character editor).
##
## A design is a unit type (who the soldiers are: their training, from
## UnitTypes), their build (strength, agility and toughness, set with the
## sliders; it starts at the unit type's usual build) plus the gear you picked
## for them: one weapon and what it is made of, a shield and its rim, and one
## armour piece per slot. Every piece also has its quality, Q0 (ordinary) to
## Q5 (masterwork), picked apart from its metal (data/gear_quality.gd).
## Every soldier of a design carries exactly that gear, new; their build
## is rolled close to the design's numbers, and skills, faces and colours are
## rolled too, so a regiment never looks copy-pasted.
##
## Designs are saved by themselves in user://designs.cfg (on Windows
## %APPDATA%\Game3D\designs.cfg). In the campaign shop and the duel lists a
## design is called by its key, "my:<id>".
##
## Saved fields: id, name, base, face, build, weapon, weapon_material,
## weapon_quality, shield, shield_rim, shield_quality, armour {slot: [piece,
## metal, quality]}, and the measured price (cost, win, base_win, stamp).
## Designs saved before quality existed load with every piece at Q0.

const SAVE_PATH := "user://designs.cfg"
const KEY_PREFIX := "my:"
const MAX_DESIGNS := 24

## Armour and clothes slots, in the order the editor shows them, grouped by
## where they are worn (the editor's tabs, like Dwarf Fortress's headwear,
## bodywear, handwear, legwear and footwear). Each slot holds at most one
## piece; every piece in ArmorData.ARMOR is in exactly one slot.
const REGIONS := [["head", "Head"], ["body", "Body"], ["arms", "Arms"], ["legs", "Legs"], ["feet", "Feet"]]
const ARMOUR_SLOTS := [
	{"id": "head", "region": "head", "name": "Headgear", "pieces": ["leather_cap", "helm", "great_helm", "turban"]},
	{"id": "hood", "region": "head", "name": "Hood", "pieces": ["hood"]},
	{"id": "neck", "region": "head", "name": "Coif", "pieces": ["mail_coif"]},
	{"id": "shirt", "region": "body", "name": "Shirt", "pieces": ["shirt"]},
	{"id": "tunic", "region": "body", "name": "Tunic, dress", "pieces": ["tunic", "dress"]},
	{"id": "coat", "region": "body", "name": "Coat, robe", "pieces": ["vest", "coat", "robe", "toga"]},
	{"id": "padding", "region": "body", "name": "Padding", "pieces": ["gambeson"]},
	{"id": "body", "region": "body", "name": "Armour", "pieces": ["leather_jerkin", "mail_shirt"]},
	{"id": "plate", "region": "body", "name": "Chest plate", "pieces": ["breastplate"]},
	{"id": "cloak", "region": "body", "name": "Cloak", "pieces": ["cape", "cloak"]},
	{"id": "forearms", "region": "arms", "name": "Forearms", "pieces": ["leather_bracers", "vambraces"]},
	{"id": "hands", "region": "arms", "name": "Hands", "pieces": ["gloves", "mittens", "gauntlets"]},
	{"id": "underwear", "region": "legs", "name": "Underwear", "pieces": ["loincloth", "braies"]},
	{"id": "trousers", "region": "legs", "name": "Trousers", "pieces": ["trousers"]},
	{"id": "skirt", "region": "legs", "name": "Skirt", "pieces": ["short_skirt", "skirt", "long_skirt"]},
	{"id": "legs", "region": "legs", "name": "Leggings", "pieces": ["leggings", "mail_leggings"]},
	{"id": "shins", "region": "legs", "name": "Shins", "pieces": ["greaves"]},
	{"id": "socks", "region": "feet", "name": "Socks", "pieces": ["socks"]},
	{"id": "feet", "region": "feet", "name": "Footwear", "pieces": ["sandals", "shoes", "boots", "high_boots"]},
	{"id": "chausses", "region": "feet", "name": "Chausses", "pieces": ["chausses"]},
]
## Designs saved before clothes were items (version 1) get the clothes every
## soldier wore then: a tunic and trousers.
const VERSION := 2

## The build sliders: strength, agility, toughness (1.0 = an average person).
const STATS := ["strength", "agility", "toughness"]
const STAT_MIN := 0.7
const STAT_MAX := 1.5

## What metal armour and weapons can be made of, worst first.
const METALS := ["copper", "bronze", "iron", "steel"]
## Weapons that only come in one material.
const WEAPON_MATERIALS := {"club": ["wood"]}

## Path of the save file (the tests point it somewhere else).
static var save_path := SAVE_PATH
## Set before opening the duel scene from the Armoury: [red key, blue key].
static var duel_request: Array = []
## True while the duel was opened from the Armoury (its Menu button goes back there).
static var from_armoury := false
## Campaign battle to go back to when leaving the Armoury (-1: back to the menu).
static var resume_level := -1

static var _list: Array = []
static var _loaded := false


# ============================================================ the list

## All saved designs (loaded from disk the first time).
static func all() -> Array:
	if not _loaded:
		load_all()
	return _list


static func load_all() -> void:
	_loaded = true
	_list = []
	var cf := ConfigFile.new()
	if cf.load(save_path) != OK:
		return
	var raw = cf.get_value("designs", "list", [])
	if not raw is Array:
		return
	for d in raw:
		if d is Dictionary:
			var clean := sanitize(d)
			if not clean.is_empty():
				_list.append(clean)


static func save_all() -> void:
	var cf := ConfigFile.new()
	cf.set_value("designs", "list", _list)
	cf.save(save_path)


## Forgets what was loaded, so the next all() reads the file again (tests).
## (Not called reload(): that name is the script's own reload, which would
## also put save_path back.)
static func forget_loaded() -> void:
	_loaded = false
	_list = []


static func key_of(d: Dictionary) -> String:
	return KEY_PREFIX + str(d["id"])


static func is_key(key: String) -> bool:
	return key.begins_with(KEY_PREFIX)


## The design with this key ("my:3"), or {} if there is none.
static func find(key: String) -> Dictionary:
	if not is_key(key):
		return {}
	var id := int(key.substr(KEY_PREFIX.length()))
	for d in all():
		if int(d["id"]) == id:
			return d
	return {}


## Adds a design (gives it a new id) and saves. Returns it.
static func add(d: Dictionary) -> Dictionary:
	var top := 0
	for o in all():
		top = maxi(top, int(o["id"]))
	var nd := sanitize(d)
	nd["id"] = top + 1
	_list.append(nd)
	save_all()
	return nd


## Saves the changes to a design that is already in the list.
static func store(d: Dictionary) -> void:
	var clean := sanitize(d)
	for k in all().size():
		if int(_list[k]["id"]) == int(clean["id"]):
			_list[k] = clean
			save_all()
			return
	_list.append(clean)
	save_all()


static func remove(key: String) -> void:
	var d := find(key)
	if not d.is_empty():
		_list.erase(d)
		save_all()


# ============================================================ making designs

## A new design for unit type `base` with that type's usual gear.
static func standard(base: String, face := 1) -> Dictionary:
	var d := {"id": 0, "name": "My " + str(Campaign.UNITS[base]["name"]).to_lower(),
			"base": base, "face": face, "build": usual_build(base), "v": VERSION}
	apply_standard_gear(d)
	return d


## The middle of a unit type's build: {"strength": 1.15, ...}.
static func usual_build(base: String) -> Dictionary:
	var st: Dictionary = UnitTypes.TYPES[base]["stats"]
	var out := {}
	for k in STATS:
		out[k] = (float(st[k][0]) + float(st[k][1])) * 0.5
	return out


## How far a design's soldiers may differ from its build numbers: half the
## spread of the unit type, so a design with the usual build rolls exactly
## like the unit type does.
static func build_spread(base: String, stat: String) -> float:
	var r: Array = UnitTypes.TYPES[base]["stats"][stat]
	return (float(r[1]) - float(r[0])) * 0.5


## True if a design has its unit type's usual build.
static func has_usual_build(d: Dictionary) -> bool:
	var u := usual_build(d["base"])
	var b: Dictionary = d.get("build", u)
	for k in STATS:
		if absf(float(b[k]) - float(u[k])) > 0.004:
			return false
	return true


## Gives a design the gear its unit type most often carries: its likeliest
## weapon and material, a shield if most of them have one, and every armour
## piece that at least half of them wear.
static func apply_standard_gear(d: Dictionary) -> void:
	var t: Dictionary = UnitTypes.TYPES[d["base"]]
	var best: Array = t["weapons"][0]
	for w in t["weapons"]:
		if float(w[1]) > float(best[1]):
			best = w
	d["weapon"] = best[0]
	d["weapon_material"] = _likeliest(best[2], "iron")
	d["weapon_quality"] = 0
	d["shield"] = ""
	d["shield_rim"] = ""
	d["shield_quality"] = 0
	var sh: Array = t["shield"]
	if float(sh[0]) >= 0.5 and not WeaponData.WEAPONS[best[0]]["two_handed"]:
		d["shield"] = _likeliest(sh[1], "")
	var armour := {}
	for entry in t["armor"]:
		if float(entry[1]) < 0.5:
			continue
		var piece = entry[0]
		if piece is Array:
			piece = piece[piece.size() - 1]      # the better of the choices
		var mats: Dictionary = entry[2] if entry.size() > 2 else {}
		var slot := slot_of(piece)
		armour[slot] = [piece, _likeliest(mats, "iron") if ArmorData.ARMOR[piece]["metal"] else "", 0]
	for piece in UnitTypes.clothes_of(d["base"]):
		armour[slot_of(piece)] = [piece, "", 0]
	d["armour"] = armour
	d.erase("cost")


static func _likeliest(weighted: Dictionary, fallback: String) -> String:
	var best := fallback
	var bw := -1.0
	for k in weighted:
		if float(weighted[k]) > bw:
			bw = float(weighted[k])
			best = k
	return best


## Which slot an armour piece goes in.
static func slot_of(piece_id: String) -> String:
	for s in ARMOUR_SLOTS:
		if piece_id in s["pieces"]:
			return s["id"]
	return ""


## Materials a weapon can be made of.
static func weapon_materials(weapon_id: String) -> Array:
	if weapon_id == "":
		return []
	return WEAPON_MATERIALS.get(weapon_id, METALS)


## Makes a design safe to use: unknown ids are dropped, a two-handed weapon
## loses its shield, materials are ones the piece can have. Returns {} if the
## design can't be used at all (unknown unit type).
static func sanitize(src: Dictionary) -> Dictionary:
	var base := str(src.get("base", ""))
	if not UnitTypes.TYPES.has(base):
		return {}
	var d := {"id": int(src.get("id", 0)), "base": base, "face": int(src.get("face", 1))}
	# Build: the usual one for designs saved before the sliders existed.
	var build := usual_build(base)
	var raw_build = src.get("build", {})
	if raw_build is Dictionary:
		for k in STATS:
			var v = raw_build.get(k)
			if v is float or v is int:
				build[k] = clampf(float(v), STAT_MIN, STAT_MAX)
	d["build"] = build
	var name := str(src.get("name", "")).strip_edges().left(28)
	d["name"] = name if name != "" else "My " + str(Campaign.UNITS[base]["name"]).to_lower()
	var w := str(src.get("weapon", ""))
	if w != "" and not WeaponData.WEAPONS.has(w):
		w = ""
	d["weapon"] = w
	var wm := str(src.get("weapon_material", ""))
	var allowed := weapon_materials(w)
	if not allowed.is_empty() and not wm in allowed:
		wm = "iron" if "iron" in allowed else allowed[0]
	d["weapon_material"] = wm if w != "" else ""
	d["weapon_quality"] = _quality(src.get("weapon_quality", 0)) if w != "" else 0
	var sh := str(src.get("shield", ""))
	if not ArmorData.SHIELDS.has(sh) or (w != "" and WeaponData.WEAPONS[w]["two_handed"]):
		sh = ""
	d["shield"] = sh
	var rim := str(src.get("shield_rim", ""))
	d["shield_rim"] = rim if sh != "" and rim in METALS else ""
	d["shield_quality"] = _quality(src.get("shield_quality", 0)) if sh != "" else 0
	var armour := {}
	var raw = src.get("armour", {})
	if raw is Dictionary:
		for slot in raw:
			var e = raw[slot]
			if not e is Array or e.size() < 1:
				continue
			var piece := str(e[0])
			if not ArmorData.ARMOR.has(piece) or slot_of(piece) != str(slot):
				continue
			var mat := str(e[1]) if e.size() > 1 else ""
			if ArmorData.ARMOR[piece]["metal"]:
				if not mat in METALS:
					mat = "iron"
			else:
				mat = ""
			armour[str(slot)] = [piece, mat, _quality(e[2] if e.size() > 2 else 0)]
	# Saved before clothes were items: the tunic and trousers they wore then.
	if int(src.get("v", 1)) < 2:
		for piece in UnitTypes.CLOTHES:
			if not armour.has(slot_of(piece)):
				armour[slot_of(piece)] = [piece, "", 0]
	d["v"] = VERSION
	d["armour"] = armour
	# The price is kept with the design, together with a stamp of the rules
	# it was measured with (a newer game version measures it again).
	if src.has("cost") and str(src.get("stamp", "")) == rules_stamp():
		d["cost"] = int(src["cost"])
		d["win"] = float(src.get("win", 0.5))
		d["base_win"] = float(src.get("base_win", 0.5))
		d["stamp"] = rules_stamp()
	return d


## A quality number 0..5 from whatever was saved (anything else is Q0).
static func _quality(v) -> int:
	if v is int or v is float:
		return clampi(int(v), 0, GearQuality.MAX)
	return 0


# ============================================================ soldiers

## The armour list a Soldier wears for this design, outermost first.
static func armour_list(d: Dictionary) -> Array:
	var out: Array = []
	for s in ARMOUR_SLOTS:
		var e = d["armour"].get(s["id"])
		if e == null:
			continue
		var ad: Dictionary = ArmorData.ARMOR[e[0]]
		out.append({"id": e[0], "material": e[1] if ad["metal"] else ad.get("material", "cloth"),
				"quality": int(e[2]) if e.size() > 2 else 0})
	out.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	return out


## A soldier for the editor's 3D preview: always the same face for the same
## design (its "face" number), whatever gear it wears, and exactly the
## design's build.
static func preview_soldier(d: Dictionary, side := 0) -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d["face"]) * 7717 + 3
	var s := UnitFactory.make_design(d, side, rng)
	s.id = int(d["face"])
	# Exactly the build on the sliders, so what you set is what you see.
	var build: Dictionary = d.get("build", usual_build(d["base"]))
	s.strength = float(build["strength"])
	s.agility = float(build["agility"])
	s.toughness = float(build["toughness"])
	return s


# ============================================================ texts

static func weapon_text(d: Dictionary) -> String:
	if d["weapon"] == "":
		return "bare hands"
	return Soldier.item_name("weapon", weapon_item(d))


static func piece_text(piece_id: String, material: String, quality := 0) -> String:
	var ad: Dictionary = ArmorData.ARMOR[piece_id]
	return Soldier.item_name("armour", {"id": piece_id, "material": material if ad["metal"] else ad.get("material", "cloth"),
			"quality": quality})


## "fine round shield with an iron rim" ("" without a shield).
static func shield_text(d: Dictionary) -> String:
	if d["shield"] == "":
		return ""
	var t := Soldier.item_name("shield", shield_item(d))
	if d.get("shield_rim", "") != "":
		t += " with %s rim" % Soldier.with_article(MaterialData.MATERIALS[d["shield_rim"]]["name"])
	return t


## The design's weapon and shield as the items a soldier carries (new).
static func weapon_item(d: Dictionary) -> Dictionary:
	return {"id": d["weapon"], "material": d["weapon_material"], "quality": int(d.get("weapon_quality", 0))}


static func shield_item(d: Dictionary) -> Dictionary:
	return {"id": d["shield"], "rim": str(d.get("shield_rim", "")), "quality": int(d.get("shield_quality", 0))}


## "levies with an iron spear, round shield, helm, gambeson"
static func gear_text(d: Dictionary) -> String:
	var bits: Array[String] = [weapon_text(d)]
	if d["shield"] != "":
		bits.append(shield_text(d))
	for s in ARMOUR_SLOTS:
		var e = d["armour"].get(s["id"])
		if e != null:
			bits.append(piece_text(e[0], e[1], int(e[2]) if e.size() > 2 else 0))
	if d["armour"].is_empty():
		bits.append("no armour")
	return ", ".join(bits)


## "very strong, quick" for a design whose build isn't the usual one ("" if
## it is, or if the numbers are too close to average to have a word).
static func build_text(d: Dictionary) -> String:
	if has_usual_build(d):
		return ""
	var b: Dictionary = d.get("build", usual_build(d["base"]))
	var words: Array[String] = []
	for g in [["strength", "very strong", "strong", "weak"], ["agility", "very quick", "quick", "clumsy"],
			["toughness", "very tough", "tough", "frail"]]:
		var w := Soldier._grade(float(b[g[0]]), g[1], g[2], g[3])
		if w != "":
			words.append(w)
	return ", ".join(words) if not words.is_empty() else "average build"


## One line for the shop: "Levies (strong, quick) with iron spear, round shield, ..."
static func shop_text(d: Dictionary) -> String:
	var bt := build_text(d)
	var who: String = Campaign.UNITS[d["base"]]["name"]
	if bt != "":
		who += " (%s)" % bt
	return "%s with %s." % [who, gear_text(d)]


# ============================================================ prices

## Changes whenever the rules that decide a design's price change, so prices
## saved by an older version of the game are measured again.
static var _stamp := ""


static func rules_stamp() -> String:
	if _stamp == "":
		_stamp = str(hash(var_to_str([ArmorData.ARMOR, ArmorData.SHIELDS, WeaponData.WEAPONS,
				MaterialData.MATERIALS, UnitTypes.TYPES, UnitTypes.ARMY_MIXES, Campaign.UNITS,
				DesignRater.DUELS, DesignRater.STEEPNESS, BodyData.parts(), QuickTables.TABLES,
				QuickTables.WOUNDS, HumanAnatomy.TISSUES, HumanAnatomy.PARTS, HumanAnatomy.FUNCTIONS,
				HumanAnatomy.ACTIVITIES, GearQuality.LEVELS, GearQuality.CONDITION, GearQuality.SHARP_MIN,
				GearParts.WEAPONS, GearParts.ARMOUR, GearParts.SHIELDS, GearParts.WEAR])))
	return _stamp


## The design's regiment price, measured now if it isn't known yet.
static func cost_of(d: Dictionary) -> int:
	if not d.has("cost"):
		DesignRater.rate_now(d)
		save_all()
	return int(d["cost"])


## Shop entry for a design, shaped like Campaign.UNITS entries.
static func unit_entry(d: Dictionary) -> Dictionary:
	return {"count": Campaign.UNITS[d["base"]]["count"], "cost": cost_of(d), "name": d["name"],
			"text": shop_text(d)}
