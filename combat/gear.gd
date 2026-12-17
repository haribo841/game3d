class_name Gear
extends RefCounted
## The gear a soldier carries, as things that are made well or badly and wear out.
##
## A weapon, a shield or an armour piece is a Dictionary:
##   id        key in WeaponData.WEAPONS, ArmorData.SHIELDS or ArmorData.ARMOR
##   material  what it is made of (weapons and armour)
##   rim       shields only: the metal of its rim, "" = no rim
##   quality   0..5, how well it was made (missing = 0, ordinary)
##   hp        {part id, or for armour cover the body area: points left}.
##             A part that is not listed is as good as new.
##   sharp     sharpness of the edge, 0..1 (missing = 1, freshly sharpened)
## So gear from before quality existed counts as Q0 in full condition.
##
## kind is "weapon", "shield" or "armour". The combat rules call the wear_
## and _contact functions; they return the changes that crossed a condition
## step (sound, damaged, badly damaged, broken) so the rules can tell the log,
## update the soldier's average protection, or drop what broke.
##
## Construction, wear numbers: data/gear_parts.gd. Quality and condition
## steps: data/gear_quality.gd.

const ZONE_NAMES := {"upper_body": "chest", "lower_body": "belly"}
const STEP_1: float = GearQuality.CONDITION[0][0]   # 0.7
const STEP_2: float = GearQuality.CONDITION[1][0]   # 0.3


# ============================================================ basics

static func quality(item: Dictionary) -> int:
	return clampi(int(item.get("quality", 0)), 0, GearQuality.MAX)


static func parts(kind: String, item: Dictionary) -> Dictionary:
	return GearParts.of(kind, str(item.get("id", ""))).get("parts", {})


## What a part is made of ("" = the part isn't there, such as a shield without a rim).
static func part_material(item: Dictionary, pd: Dictionary) -> String:
	var m: String = pd["mat"]
	if m == "item":
		return str(item.get("material", "iron"))
	if m == "rim":
		return str(item.get("rim", ""))
	return m


## Numbers worked out once per item and kept in it under "_c" (fights look
## them up for every blow): each part's points when new ("max") and its
## material x quality multiplier ("dur"), and which part plays which role
## ("roles": {"cover": "plate", "strap": "straps"}). An item's material and
## quality don't change once it is made; call forget() if they do.
static func info(kind: String, item: Dictionary) -> Dictionary:
	var c = item.get("_c")
	if c != null:
		return c
	var ps := parts(kind, item)
	var q_dur := float(GearQuality.level(quality(item))["durability"])
	var mx := {}
	var dur := {}
	var roles := {}
	for p in ps:
		var pd: Dictionary = ps[p]
		var mat := part_material(item, pd)
		if mat == "" or not MaterialData.MATERIALS.has(mat):
			continue
		var d := float(MaterialData.MATERIALS[mat]["durability"]) * q_dur
		dur[p] = d
		mx[p] = float(pd["hp"]) * d
		if not roles.has(pd["role"]):
			roles[pd["role"]] = p
	c = {"max": mx, "dur": dur, "roles": roles}
	item["_c"] = c
	return c


## Forgets the worked-out numbers (after changing an item's material or quality).
static func forget(item: Dictionary) -> void:
	item.erase("_c")
	item.erase("load")


## The part with this role ("" if none, or if it isn't there, like a missing rim).
static func role_part(kind: String, item: Dictionary, role: String) -> String:
	return info(kind, item)["roles"].get(role, "")


static func has_part(kind: String, item: Dictionary, part: String) -> bool:
	return info(kind, item)["max"].has(part)


## Material x quality: how much tougher than its base points a part is.
static func durability(kind: String, item: Dictionary, part: String) -> float:
	return float(info(kind, item)["dur"].get(part, 0.0))


## Durability points of a part when new.
static func max_points(kind: String, item: Dictionary, part: String) -> float:
	return float(info(kind, item)["max"].get(part, 0.0))


## Points left. key = the body area for armour cover, else "" (the part itself).
static func points(kind: String, item: Dictionary, part: String, key := "") -> float:
	var k := part if key == "" else key
	var hp = item.get("hp")
	if hp != null and (hp as Dictionary).has(k):
		return float(hp[k])
	return max_points(kind, item, part)


## Share of points left, 0..1.
static func condition(kind: String, item: Dictionary, part: String, key := "") -> float:
	var m := max_points(kind, item, part)
	if m <= 0.0:
		return 1.0
	return clampf(points(kind, item, part, key) / m, 0.0, 1.0)


static func step(kind: String, item: Dictionary, part: String, key := "") -> int:
	return GearQuality.step_of(condition(kind, item, part, key))


## Takes points off a part. When the part moves to another condition step,
## adds {kind, item, part, key, old, new} to `out`.
static func wear(kind: String, item: Dictionary, part: String, key: String, amount: float, out: Array) -> void:
	if amount <= 0.0:
		return
	var c = item.get("_c")
	if c == null:
		c = info(kind, item)
	var m: float = c["max"].get(part, 0.0)
	if m <= 0.0:
		return
	var k := part if key == "" else key
	var hp = item.get("hp")
	if hp == null:
		hp = {}
		item["hp"] = hp
	var before := float(hp.get(k, m))
	if before <= 0.0:
		return
	var after := maxf(0.0, before - amount)
	hp[k] = after
	# Only work out the steps when a threshold (70 %, 30 %, 0) was crossed.
	var t1 := m * STEP_1
	var t2 := m * STEP_2
	if after > 0.0 and (before >= t1) == (after >= t1) and (before >= t2) == (after >= t2):
		return
	out.append({"kind": kind, "item": item, "part": part, "key": key,
			"old": GearQuality.step_of(before / m), "new": GearQuality.step_of(after / m)})


## Puts every part back to new and sharpens the edge.
static func repair(item: Dictionary) -> void:
	item.erase("hp")
	item.erase("sharp")


static func sharpen(item: Dictionary) -> void:
	item.erase("sharp")


# ============================================================ armour

static func cover_part(piece: Dictionary) -> String:
	return role_part("armour", piece, "cover")


## Chance the piece is in the way of a blow at body area `area` (of the 16;
## template = its kind, such as "upper_arm"): the piece's coverage, plus the
## quality bonus where it covers at all, and 0 where its cover is torn open.
static func cover(piece: Dictionary, ad: Dictionary, template: String, area: String) -> float:
	var c: float = ad["covers"].get(template, 0.0)
	if c <= 0.0:
		return 0.0
	var hp = piece.get("hp")
	if hp != null and (hp as Dictionary).has(area) and float(hp[area]) <= 0.0:
		return 0.0
	var q := quality(piece)
	if q > 0:
		c = minf(1.0, c + float(GearQuality.LEVELS[q]["bonus"]))
	return c


## Share of the piece's protection left at body area `area` (1, 0.85, 0.6; 0 if torn open).
static func zone_factor(piece: Dictionary, area: String) -> float:
	var hp = piece.get("hp")
	if hp == null or not (hp as Dictionary).has(area):
		return 1.0
	return GearQuality.factor(condition("armour", piece, cover_part(piece), area))


## A piece soaked up `soaked` force of an a_type blow ("edge", "pierce",
## "blunt") at body area `area`. through: the blow went on through it.
## strap: how much of the strain its straps take as well (1 = all of it,
## 0 = none; the quick tables pass the average share).
static func wear_armour(piece: Dictionary, area: String, soaked: float, a_type: String, through: bool, strap: float, out: Array) -> void:
	var w := soaked * float(GearParts.WEAR["armour"][a_type]) * (float(GearParts.WEAR["through"]) if through else 1.0)
	var roles: Dictionary = info("armour", piece)["roles"]
	wear("armour", piece, roles.get("cover", ""), area, w, out)
	if strap > 0.0 and roles.has("strap"):
		wear("armour", piece, roles["strap"], "", w * strap, out)


static func has_strap(piece: Dictionary) -> bool:
	return info("armour", piece)["roles"].has("strap")


## True if the piece has fallen off (its straps are gone).
static func fallen_off(piece: Dictionary) -> bool:
	var sp := role_part("armour", piece, "strap")
	return sp != "" and points("armour", piece, sp) <= 0.0


## Body areas (of the 16) a piece covers: where its cover is kept.
static func zones(piece_id: String) -> Array[String]:
	var out: Array[String] = []
	var covers: Dictionary = ArmorData.ARMOR[piece_id]["covers"]
	for pid in BodyData.parts():
		if covers.has(BodyData.part(pid)["template"]):
			out.append(pid)
	return out


# ============================================================ weapons

## How well the weapon's edge cuts now (x the material's edge): 1 when sharp.
static func edge_factor(weapon: Dictionary) -> float:
	if weapon.is_empty() or not weapon.has("sharp"):
		return 1.0
	return GearQuality.sharp_factor(float(weapon["sharp"]))


static func sharpness(weapon: Dictionary) -> float:
	return clampf(float(weapon.get("sharp", 1.0)), 0.0, 1.0)


## The weapon met something of this hardness with this much force.
## a_type: a blunt blow wears a mace head but not an edge (nor its
## sharpness); haft: the grip or shaft takes the shock too.
static func weapon_contact(weapon: Dictionary, force: float, hardness: float, a_type: String, haft: bool, out: Array) -> void:
	if weapon.is_empty() or force <= 0.0:
		return
	var c := info("weapon", weapon)
	var roles: Dictionary = c["roles"]
	var wr: Dictionary = GearParts.WEAR
	if a_type != "blunt" and roles.has("edge"):
		var p: String = roles["edge"]
		wear("weapon", weapon, p, "", force * hardness * float(wr["edge_on_hard"]), out)
		var dur := maxf(float(c["dur"][p]), 0.1)
		weapon["sharp"] = maxf(0.0, sharpness(weapon) - float(wr["sharp"]) * force / 25.0 * hardness / dur)
	elif a_type == "blunt" and roles.has("head"):
		wear("weapon", weapon, roles["head"], "", force * hardness * float(wr["edge_on_hard"]), out)
	if haft and hardness >= 0.1 and roles.has("haft"):
		wear("weapon", weapon, roles["haft"], "", force * float(wr["haft"]), out)


## Both at once, for the quick tables: hard_force = force x hardness of all
## the edge met, haft_force = the shock on the haft.
static func weapon_wear(weapon: Dictionary, hard_force: float, haft_force: float, a_type: String, out: Array) -> void:
	var c = weapon.get("_c")
	if c == null:
		c = info("weapon", weapon)
	var roles: Dictionary = c["roles"]
	var wr: Dictionary = GearParts.WEAR
	if hard_force > 0.0:
		if a_type != "blunt":
			var p = roles.get("edge")
			if p != null:
				wear("weapon", weapon, p, "", hard_force * float(wr["edge_on_hard"]), out)
				weapon["sharp"] = maxf(0.0, float(weapon.get("sharp", 1.0)) - float(wr["sharp"]) * hard_force / 25.0 / maxf(float(c["dur"][p]), 0.1))
		else:
			var p = roles.get("head")
			if p != null:
				wear("weapon", weapon, p, "", hard_force * float(wr["edge_on_hard"]), out)
	if haft_force > 0.0:
		var p = roles.get("haft")
		if p != null:
			wear("weapon", weapon, p, "", haft_force * float(wr["haft"]), out)


## The shock of a blow on the grip or shaft alone.
static func haft_shock(weapon: Dictionary, force: float, out: Array) -> void:
	var p: String = info("weapon", weapon)["roles"].get("haft", "")
	if p != "":
		wear("weapon", weapon, p, "", force * float(GearParts.WEAR["haft"]), out)


## Blade on blade: a parry. Both weapons wear (the other one's hardness counts).
static func parry_contact(weapon: Dictionary, other: Dictionary, force: float, out: Array) -> void:
	if weapon.is_empty():
		return
	var h := hardness_of(other) if not other.is_empty() else GearParts.FLESH_HARDNESS
	var c := info("weapon", weapon)
	var roles: Dictionary = c["roles"]
	var p: String = roles.get("edge", roles.get("head", ""))
	if p != "":
		wear("weapon", weapon, p, "", force * h * float(GearParts.WEAR["parry"]), out)
		if roles.has("edge"):
			var dur := maxf(float(c["dur"][p]), 0.1)
			weapon["sharp"] = maxf(0.0, sharpness(weapon) - float(GearParts.WEAR["sharp"]) * force / 25.0 * h / dur)
	if roles.has("haft"):
		wear("weapon", weapon, roles["haft"], "", force * float(GearParts.WEAR["haft"]), out)


## Hardness of a weapon's striking part (its material).
static func hardness_of(weapon: Dictionary) -> float:
	var mat := str(weapon.get("material", "iron"))
	return float(MaterialData.MATERIALS.get(mat, MaterialData.MATERIALS["iron"])["hardness"])


## Share of the weapon's parrying left: its worst part's condition.
static func weapon_factor(weapon: Dictionary) -> float:
	if weapon.is_empty() or not weapon.has("hp"):
		return 1.0
	var f := 1.0
	for p in info("weapon", weapon)["max"]:
		f = minf(f, GearQuality.factor(condition("weapon", weapon, p)))
	return f


## True if a part the weapon can't work without is gone.
static func weapon_broken(weapon: Dictionary) -> bool:
	if weapon.is_empty() or not weapon.has("hp"):
		return false
	for p in info("weapon", weapon)["max"]:
		if points("weapon", weapon, p) <= 0.0:
			return true
	return false


# ============================================================ shields

## Share of the shield's blocking left (its board's condition).
static func shield_factor(shield: Dictionary) -> float:
	if shield.is_empty() or not shield.has("hp"):
		return 1.0
	return GearQuality.factor(condition("shield", shield, "board"))


## A blocked blow of `force`: the board (and rim, if it has one that holds)
## and the grip wear.
static func block_wear(shield: Dictionary, force: float, a_type: String, out: Array) -> void:
	if shield.is_empty() or force <= 0.0:
		return
	var w := force * float(GearParts.WEAR["board"].get(a_type, 0.25))
	if has_part("shield", shield, "rim") and points("shield", shield, "rim") > 0.0:
		var share := float(GearParts.WEAR["rim_share"])
		wear("shield", shield, "rim", "", w * share, out)
		w *= 1.0 - share
	wear("shield", shield, "board", "", w, out)
	wear("shield", shield, "grip", "", force * float(GearParts.WEAR["grip"]), out)


## What an edge meets on a shield: wood, or a metal rim that still holds.
static func shield_hardness(shield: Dictionary) -> float:
	var h := float(MaterialData.MATERIALS["wood"]["hardness"])
	if has_part("shield", shield, "rim") and points("shield", shield, "rim") > 0.0:
		h = (h + float(MaterialData.MATERIALS[str(shield["rim"])]["hardness"])) * 0.5
	return h


static func shield_broken(shield: Dictionary) -> bool:
	if shield.is_empty() or not shield.has("hp"):
		return false
	return points("shield", shield, "board") <= 0.0 or points("shield", shield, "grip") <= 0.0


# ============================================================ weight

## Weight in kg.
static func mass(kind: String, item: Dictionary) -> float:
	var total := 0.0
	var ps := parts(kind, item)
	for p in ps:
		var pd: Dictionary = ps[p]
		var mat := part_material(item, pd)
		if mat == "":
			continue
		var kg := float(pd["kg"])
		if pd["mat"] in ["item", "rim"]:
			kg *= float(MaterialData.MATERIALS[mat]["mass"])
		total += kg
	return total


## Weight compared with the same item in steel: a copper mail shirt hinders
## dodging 14 % more, a copper sword recovers a little slower. Kept in the
## item ("load") once worked out.
static func load_factor(kind: String, item: Dictionary) -> float:
	if item.has("load"):
		return float(item["load"])
	var f := 1.0
	var ps := parts(kind, item)
	if not ps.is_empty():
		var steel := item.duplicate()
		if str(item.get("material", "")) in Designs.METALS:
			steel["material"] = "steel"
		if str(item.get("rim", "")) != "":
			steel["rim"] = "steel"
		var base := mass(kind, steel)
		if base > 0.0:
			f = mass(kind, item) / base
	item["load"] = f
	return f


# ============================================================ saving

## A clean copy of an item for saving (and from loading: unknown parts are
## dropped, numbers clamped; gear saved before quality existed comes back as
## Q0 in full condition).
static func clean(kind: String, src: Dictionary) -> Dictionary:
	var out := {"id": str(src.get("id", ""))}
	if src.has("material"):
		out["material"] = str(src["material"])
	if kind == "shield":
		var rim := str(src.get("rim", ""))
		out["rim"] = rim if rim in Designs.METALS else ""
	out["quality"] = clampi(int(src.get("quality", 0)), 0, GearQuality.MAX)
	var ps := parts(kind, out)
	var raw = src.get("hp", {})
	if raw is Dictionary and not ps.is_empty():
		var hp := {}
		var zone_list: Array[String] = []
		if kind == "armour" and ArmorData.ARMOR.has(out["id"]):
			zone_list = zones(out["id"])
		var cp := cover_part(out) if kind == "armour" else ""
		for k in raw:
			var key := str(k)
			var part := key
			if key in zone_list:
				part = cp
			elif not ps.has(key) or ps[key]["role"] == "cover":
				continue
			var v = raw[k]
			if v is float or v is int:
				hp[key] = clampf(float(v), 0.0, max_points(kind, out, part))
		if not hp.is_empty():
			out["hp"] = hp
	if src.has("sharp"):
		var sv = src["sharp"]
		if sv is float or sv is int:
			out["sharp"] = clampf(float(sv), 0.0, 1.0)
	out.erase("_c")
	return out


# ============================================================ texts

static func zone_name(area: String) -> String:
	return ZONE_NAMES.get(area, BodyData.part(area)["name"])


## "masterwork steel sword" from "steel sword" (Q0 adds nothing).
static func with_quality(text: String, item: Dictionary) -> String:
	var q := quality(item)
	return text if q == 0 else GearQuality.name_of(q) + " " + text


## How worn an item is: "" if it is like new, else "plate damaged (chest 52%),
## edge dull (40%)". Body areas whose cover is still sound are left out.
static func wear_text(kind: String, item: Dictionary) -> String:
	if item.is_empty() or (not item.has("hp") and not item.has("sharp")):
		return ""
	var bits: Array[String] = []
	var ps := parts(kind, item)
	for p in ps:
		var pd: Dictionary = ps[p]
		if part_material(item, pd) == "":
			continue
		var name: String = pd["label"] if pd["label"] != "" else p
		if pd["role"] == "cover":
			var spots: Array[String] = []
			var worst := 0
			for area in zones(item["id"]):
				var st := step(kind, item, p, area)
				if st > 0:
					worst = maxi(worst, st)
					spots.append("%s %d%%" % [zone_name(area), int(round(condition(kind, item, p, area) * 100.0))])
			if not spots.is_empty():
				bits.append("%s %s (%s)" % [name, GearQuality.step_word(worst), ", ".join(spots)])
		else:
			var st := step(kind, item, p)
			if st > 0:
				bits.append("%s %s (%d%%)" % [name, GearQuality.step_word(st), int(round(condition(kind, item, p) * 100.0))])
	if item.has("sharp") and sharpness(item) < 0.995:
		bits.append("edge %s (%d%%)" % [GearQuality.sharp_word(sharpness(item)), int(round(sharpness(item) * 100.0))])
	return ", ".join(bits)
