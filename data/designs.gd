class_name Designs
extends RefCounted
## Your own regiments, made in the Armoury (the character editor).
##
## A design is a unit type (who the soldiers are: their build and training,
## from UnitTypes) plus the gear you picked for them: one weapon and what it
## is made of, a shield, and one armour piece per slot. Every soldier of a
## design carries exactly that gear; their build, skills, faces and colours
## are still rolled, so a regiment never looks copy-pasted.
##
## Designs are saved by themselves in user://designs.cfg (on Windows
## %APPDATA%\Game3D\designs.cfg). In the campaign shop and the duel lists a
## design is called by its key, "my:<id>".

const SAVE_PATH := "user://designs.cfg"
const KEY_PREFIX := "my:"
const MAX_DESIGNS := 24

## Armour slots, in the order the editor shows them. Each slot holds at most
## one piece; every piece in ArmorData.ARMOR is in exactly one slot.
const ARMOUR_SLOTS := [
	{"id": "head", "name": "Helmet", "pieces": ["leather_cap", "helm", "great_helm"]},
	{"id": "neck", "name": "Coif", "pieces": ["mail_coif"]},
	{"id": "padding", "name": "Padding", "pieces": ["gambeson"]},
	{"id": "body", "name": "Body", "pieces": ["leather_jerkin", "mail_shirt"]},
	{"id": "plate", "name": "Chest plate", "pieces": ["breastplate"]},
	{"id": "forearms", "name": "Forearms", "pieces": ["leather_bracers", "vambraces"]},
	{"id": "hands", "name": "Hands", "pieces": ["gauntlets"]},
	{"id": "legs", "name": "Legs", "pieces": ["mail_leggings"]},
	{"id": "shins", "name": "Shins", "pieces": ["greaves"]},
	{"id": "feet", "name": "Feet", "pieces": ["boots"]},
]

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
static func reload() -> void:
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
			"base": base, "face": face}
	apply_standard_gear(d)
	return d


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
	d["shield"] = ""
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
		armour[slot] = [piece, _likeliest(mats, "iron") if ArmorData.ARMOR[piece]["metal"] else ""]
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
	var sh := str(src.get("shield", ""))
	if not ArmorData.SHIELDS.has(sh) or (w != "" and WeaponData.WEAPONS[w]["two_handed"]):
		sh = ""
	d["shield"] = sh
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
			armour[str(slot)] = [piece, mat]
	d["armour"] = armour
	# The price is kept with the design, together with a stamp of the rules
	# it was measured with (a newer game version measures it again).
	if src.has("cost") and str(src.get("stamp", "")) == rules_stamp():
		d["cost"] = int(src["cost"])
		d["win"] = float(src.get("win", 0.5))
		d["base_win"] = float(src.get("base_win", 0.5))
		d["stamp"] = rules_stamp()
	return d


# ============================================================ soldiers

## The armour list a Soldier wears for this design, outermost first.
static func armour_list(d: Dictionary) -> Array:
	var out: Array = []
	for s in ARMOUR_SLOTS:
		var e = d["armour"].get(s["id"])
		if e == null:
			continue
		var ad: Dictionary = ArmorData.ARMOR[e[0]]
		out.append({"id": e[0], "material": e[1] if ad["metal"] else ad.get("material", "cloth")})
	out.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	return out


## A soldier for the editor's 3D preview: always the same face for the same
## design (its "face" number), whatever gear it wears.
static func preview_soldier(d: Dictionary, side := 0) -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d["face"]) * 7717 + 3
	var s := UnitFactory.make_design(d, side, rng)
	s.id = int(d["face"])
	return s


# ============================================================ texts

static func weapon_text(d: Dictionary) -> String:
	if d["weapon"] == "":
		return "bare hands"
	return "%s %s" % [MaterialData.MATERIALS[d["weapon_material"]]["name"], WeaponData.WEAPONS[d["weapon"]]["name"]]


static func piece_text(piece_id: String, material: String) -> String:
	var ad: Dictionary = ArmorData.ARMOR[piece_id]
	if ad["metal"]:
		return "%s %s" % [MaterialData.MATERIALS[material]["name"], ad["name"]]
	return ad["name"]


## "levies with an iron spear, round shield, helm, gambeson"
static func gear_text(d: Dictionary) -> String:
	var bits: Array[String] = [weapon_text(d)]
	if d["shield"] != "":
		bits.append(ArmorData.SHIELDS[d["shield"]]["name"])
	for s in ARMOUR_SLOTS:
		var e = d["armour"].get(s["id"])
		if e != null:
			bits.append(piece_text(e[0], e[1]))
	if d["armour"].is_empty():
		bits.append("no armour")
	return ", ".join(bits)


## One line for the shop: "Levies in: iron spear, round shield, ..."
static func shop_text(d: Dictionary) -> String:
	return "%s with %s." % [Campaign.UNITS[d["base"]]["name"], gear_text(d)]


# ============================================================ prices

## Changes whenever the rules that decide a design's price change, so prices
## saved by an older version of the game are measured again.
static var _stamp := ""


static func rules_stamp() -> String:
	if _stamp == "":
		_stamp = str(hash(var_to_str([ArmorData.ARMOR, ArmorData.SHIELDS, WeaponData.WEAPONS,
				MaterialData.MATERIALS, UnitTypes.TYPES, UnitTypes.ARMY_MIXES, Campaign.UNITS,
				DesignRater.DUELS, DesignRater.STEEPNESS, BodyData.parts()])))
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
