class_name Company
extends RefCounted
## Your company in the campaign: the soldiers who survive go on from battle to
## battle with their own bodies and their own gear, and between battles the
## smithy mends, sharpens and makes gear (step 3 of "Gradacja ekwipunku").
##
## What it keeps:
##   level       the next battle to fight (Campaign.LEVELS index)
##   gold        the treasury: each battle's pay comes in before you plan it
##   metal       kg of copper, bronze, iron and steel in the stores
##   smiths      [{name, skill 0..10, xp hours, hours left before the battle}]
##   regiments   [{id, key, seed, full, centre (Vector2, or null = in reserve),
##                 new (bought for this battle: sending it home refunds it),
##                 paid, soldiers: [soldier record]}]
##   stores      spare gear: [{kind, item}] (the fallen's gear, what you made,
##               what you took off someone)
##
## A soldier record keeps everything that makes him himself: name, build,
## skills, his gear (as Gear items, worn as they are), his body
## (BodyProfile.to_dict: lost fingers and old wounds), the body areas he lost,
## how many battles and kills. soldier_of() makes a Soldier from it for a
## battle; after a won battle after_battle() writes back what the battle did.
## A lost battle changes nothing: you try it again with the company as it was.
##
## Numbers: data/smithy_data.gd.

const VERSION := 1

static var save_path := "user://company.dat"
static var saving := true
## The company the campaign is playing now (kept while you go to the smithy
## or the Armoury and back).
static var current: Company = null

var level := 0
var paid := -1                        # the battle whose break has begun (hours, market, smiths)
var pay_in := -1                      # the battle whose pay came in (easy, and the first battle)
var difficulty := SmithyData.DEFAULT_DIFFICULTY
var gold := 0
var metal := {}
var market := {}
var smiths: Array = []
var candidates: Array = []
var regiments: Array = []
var stores: Array = []
var next_id := 1
var made := 0
var news: Array = []                  # what the smithy did lately, newest last
var small_change := 0.0               # fractions of a gold piece spent and not yet taken (pay_small)


# ============================================================ a new company

static func fresh(start_level := 0) -> Company:
	var c := Company.new()
	c.level = clampi(start_level, 0, Campaign.LEVELS.size())
	c.metal = SmithyData.START_METAL.duplicate()
	for m in SmithyData.METALS:
		c.metal[m] = float(c.metal.get(m, 0))
	for s in SmithyData.START_SMITHS:
		c.smiths.append({"name": s[0], "skill": int(s[1]), "xp": 0.0, "hours": 0.0})
	return c


## Before planning battle `level`: its pay comes in on easy (once, also if
## you lose and try again; on medium only a new company's first), the smiths have
## their hours, the market its metal, and a few smiths look for work.
func begin_break() -> void:
	if level >= Campaign.LEVELS.size():
		return
	if paid == level:
		_pay_in()
		return
	paid = level
	_pay_in()
	for s in smiths:
		s["hours"] = SmithyData.HOURS_PER_BREAK
	market = {}
	for m in SmithyData.METALS:
		market[m] = float(SmithyData.MARKET_KG[m])
	for r in regiments:
		r["new"] = false
	candidates = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 41000 + level * 37
	for k in SmithyData.CANDIDATES:
		var skill := rng.randi_range(1, 8)
		var nm: String = SmithyData.SMITH_NAMES[rng.randi_range(0, SmithyData.SMITH_NAMES.size() - 1)]
		candidates.append({"name": nm, "skill": skill, "cost": hire_cost(skill)})
	news = []


## The pay for the battle being planned, if it is due and hasn't come in:
## on easy every battle's; on medium only a new company's first (whatever
## battle it starts at: battle 1, or later for a campaign saved before
## companies existed).
func _pay_in() -> void:
	if pay_in == level or level >= Campaign.LEVELS.size():
		return
	if difficulty == "easy" or pay_in < 0:
		pay_in = level
		gold += pay_for(level)


## Changes how gold comes in. Switching to easy while planning a battle pays
## that battle at once (if it hasn't been paid).
func set_difficulty(d: String) -> void:
	if not SmithyData.DIFFICULTIES.has(d):
		return
	difficulty = d
	if paid == level:
		_pay_in()


## What battle n pays before it on easy (and the first battle on medium).
static func pay_for(n: int) -> int:
	if n < 0 or n >= Campaign.LEVELS.size():
		return 0
	return int(Campaign.LEVELS[n]["gold"])


## The gold a won battle n brings on medium.
static func loot_for(n: int) -> int:
	if n < 0 or n >= Campaign.LEVELS.size():
		return 0
	return int(Campaign.LEVELS[n].get("loot", 0))


static func hire_cost(skill: int) -> int:
	return int(round(SmithyData.HIRE_BASE + SmithyData.HIRE_PER_SKILL2 * skill * skill))


func finished() -> bool:
	return level >= Campaign.LEVELS.size()


# ============================================================ regiments

func regiment(id: int) -> Dictionary:
	for r in regiments:
		if int(r["id"]) == id:
			return r
	return {}


func placed() -> Array:
	return regiments.filter(func(r) -> bool: return r["centre"] != null)


func reserve() -> Array:
	return regiments.filter(func(r) -> bool: return r["centre"] == null)


## Buys a new regiment of `key` (a unit type or a design) and puts it at
## centre (null = in reserve). Returns it, or {} without the gold for it.
func recruit(key: String, centre, seed_value: int) -> Dictionary:
	var u := Campaign.unit(key)
	if u.is_empty() or int(u["cost"]) > gold:
		return {}
	gold -= int(u["cost"])
	var r := {"id": next_id, "key": key, "seed": seed_value, "full": int(u["count"]), "centre": centre,
			"new": true, "paid": int(u["cost"]), "added": 0, "soldiers": []}
	next_id += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var keep := UnitFactory._next_id
	for k in int(u["count"]):
		r["soldiers"].append(record_of(UnitFactory.make_any(key, 0, rng)))
	UnitFactory._next_id = keep
	regiments.append(r)
	return r


## Sends a regiment away: a new one (bought for this battle) is refunded,
## one that has fought goes to the reserve.
func send_home(r: Dictionary) -> void:
	if r.get("new", false):
		gold += int(r.get("paid", 0))
		regiments.erase(r)
	else:
		r["centre"] = null


## How many of the regiment can fight in the next battle (the rest are
## still healing and sit it out).
static func fighting(r: Dictionary) -> int:
	var n := 0
	for rec in r["soldiers"]:
		if not rec.get("healing", false):
			n += 1
	return n


func missing(r: Dictionary) -> int:
	return maxi(0, int(r["full"]) - r["soldiers"].size())


## Gold to bring a regiment back to full strength with new recruits.
func reinforce_cost(r: Dictionary) -> int:
	var u := Campaign.unit(r["key"])
	if u.is_empty() or missing(r) == 0:
		return 0
	return int(ceil(float(u["cost"]) * missing(r) / float(u["count"])))


## Fills the regiment up with recruits (their usual new gear). Returns how many came.
func reinforce(r: Dictionary) -> int:
	var n := missing(r)
	var c := reinforce_cost(r)
	if n == 0 or c > gold:
		return 0
	gold -= c
	if r.get("new", false):
		r["paid"] = int(r.get("paid", 0)) + c
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r["seed"]) * 31 + 977 * (int(r.get("added", 0)) + 1)
	var keep := UnitFactory._next_id
	for k in n:
		r["soldiers"].append(record_of(UnitFactory.make_any(r["key"], 0, rng)))
	UnitFactory._next_id = keep
	r["added"] = int(r.get("added", 0)) + n
	return n


## A regiment of a design deleted in the Armoury carries on as its soldiers'
## own unit type (new recruits for it come from there).
func check_keys() -> void:
	for r in regiments:
		if not Campaign.has_unit(str(r["key"])) and not r["soldiers"].is_empty():
			r["key"] = str(r["soldiers"][0]["unit_type"])


func name_of(r: Dictionary) -> String:
	var u := Campaign.unit(r["key"])
	return str(u.get("name", r["key"]))


# ============================================================ soldiers

## A record of a soldier, to keep between battles.
static func record_of(s: Soldier) -> Dictionary:
	var armour: Array = []
	for p in s.armor:
		armour.append(Gear.clean("armour", p))
	return {
		"name": s.name, "unit_type": s.unit_type,
		"strength": s.strength, "agility": s.agility, "toughness": s.toughness,
		"skills": s.skills.duplicate(),
		"weapon": Gear.clean("weapon", s.weapon) if not s.weapon.is_empty() else {},
		"shield": Gear.clean("shield", s.shield) if not s.shield.is_empty() else {},
		"armor": armour,
		"body": s.body.to_dict(), "lost": Array(s.lost_parts), "small": s.injuries.small.keys(),
		"battles": 0, "kills": 0,
	}


## A Soldier for a battle, from a record. His gear is a copy (the battle
## wears the copy; a won battle writes it back). Gear he can't use (a
## weapon or shield that is broken, a piece whose straps snapped) stays in
## the record until it is mended.
static func soldier_of(rec: Dictionary, side := 0) -> Soldier:
	var s := Soldier.new()
	s.id = UnitFactory._next_id
	UnitFactory._next_id += 1
	s.side = side
	s.unit_type = rec["unit_type"]
	var t: Dictionary = UnitTypes.TYPES.get(s.unit_type, UnitTypes.TYPES["levy"])
	s.unit_name = t["name"]
	s.ruthless = t.get("ruthless", 0.5)
	s.name = rec["name"]
	s.strength = float(rec["strength"])
	s.agility = float(rec["agility"])
	s.toughness = float(rec["toughness"])
	s.skills = (rec["skills"] as Dictionary).duplicate()
	var w: Dictionary = rec.get("weapon", {})
	if not w.is_empty() and usable("weapon", w):
		s.weapon = w.duplicate(true)
	var sh: Dictionary = rec.get("shield", {})
	if not sh.is_empty() and usable("shield", sh):
		s.shield = sh.duplicate(true)
	for p in rec.get("armor", []):
		if usable("armour", p):
			s.armor.append((p as Dictionary).duplicate(true))
	s.armor.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	if rec.has("body"):
		s.body = BodyProfile.from_dict(rec["body"])
		s.body.alive = true
		s.body.keeps_history = true
		s.body.changed = {}
	for area in rec.get("lost", []):
		if s.parts.has(area) and not s.parts[area]["severed"]:
			s.sever(area)
			s.injuries.parts[area] = {"state": "joint", "event": -1, "tick": 0}
	for id in rec.get("small", []):
		s.injuries.small[id] = {"event": -1, "tick": 0}
	s.max_blood = 100.0
	# Still healing from the last battle: less blood, some pain.
	s.blood = s.max_blood * clampf(s.body.blood, 0.4, 1.0)
	s.pain = s.body.pain
	s.body_changed()
	s.compute_quick_armor()
	return s


## Can this be taken into battle? (A broken weapon or shield, or a piece
## whose straps snapped, can't until it is mended.)
static func usable(kind: String, item: Dictionary) -> bool:
	if item.is_empty():
		return false
	match kind:
		"weapon":
			return not Gear.weapon_broken(item)
		"shield":
			return not Gear.shield_broken(item)
		_:
			return not Gear.fallen_off(item)


## The placed regiments as soldiers: {"soldiers", "plan", "owners"}.
## owners[i] = [regiment id, index of the record, Soldier, {weapon, shield,
## armor: the copies he was given}], so after_battle() can find everything again.
func build(side := 0) -> Dictionary:
	var soldiers: Array[Soldier] = []
	var plan: Array = []
	var owners: Array = []
	for r in placed():
		var n := 0
		for k in r["soldiers"].size():
			if r["soldiers"][k].get("healing", false):
				continue          # still healing: sits this battle out
			var s := soldier_of(r["soldiers"][k], side)
			soldiers.append(s)
			owners.append([int(r["id"]), k, s, {"weapon": s.weapon, "shield": s.shield, "armor": s.armor.duplicate()}])
			n += 1
		if n > 0:
			plan.append({"count": n, "centre": r["centre"]})
	return {"soldiers": soldiers, "plan": plan, "owners": owners}


# ============================================================ after a battle

## After a won battle: the dead are buried and their gear goes to the
## stores; then everybody's wounds heal for SmithyData.BREAK_DAYS days (some
## die of them, lost parts stay lost, some things stay for good); those who
## can no longer hold a weapon, walk or see go home and leave their gear, or
## sit out the next battle if they will heal well enough; gear whose blade or
## head snapped is melted down; the enemy's metal is brought home.
## Returns a report about those who fought: {dead (died_of_wounds of them
## after the battle), home, survivors (sitting_out of them sit out the next
## battle), healed (were wounded)}; and about those who didn't fight (in the
## reserve or sitting out): {stayed, back (fit again), rest_died, rest_home};
## and {scrapped, to_stores, loot {metal: kg}, gold (the battle's loot in
## gold, on medium), gone_regiments, lines}.
func after_battle(owners: Array, enemies: Array) -> Dictionary:
	var rep := {"dead": 0, "home": 0, "survivors": 0, "healed": 0, "scrapped": 0, "to_stores": 0,
			"died_of_wounds": 0, "sitting_out": 0, "stayed": 0, "back": 0, "rest_died": 0, "rest_home": 0,
			"loot": {}, "gold": 0, "gone_regiments": [], "lines": []}
	var drop := {}                       # regiment id -> record indexes to remove
	var fought := {}                     # "regiment id:index" of the records that were in this battle
	for o in owners:
		fought["%d:%d" % [int(o[0]), int(o[1])]] = true
	for o in owners:
		var r := regiment(int(o[0]))
		if r.is_empty():
			continue
		var rec: Dictionary = r["soldiers"][int(o[1])]
		var s: Soldier = o[2]
		var given: Dictionary = o[3]
		var kit := {"weapon": given["weapon"], "shield": given["shield"], "armor": given["armor"]}
		# Kit he couldn't take into battle is still his.
		_keep_unused(rec, kit)
		if not s.alive:
			rep["dead"] += 1
			_kit_to_stores(kit, rep)
			drop[int(o[0])] = drop.get(int(o[0]), []) + [int(o[1])]
			continue
		# The weeks in camp.
		if s.body.seed_value == 0:
			s.body.seed_value = hash([s.name, int(r["seed"]), int(o[1])])
		s.body.take_fight_state(s)
		if heal(s.body):
			rep["healed"] += 1
		if not s.body.alive:
			rep["dead"] += 1
			rep["died_of_wounds"] += 1
			_kit_to_stores(kit, rep)
			drop[int(o[0])] = drop.get(int(o[0]), []) + [int(o[1])]
			rep["lines"].append("%s (%s) died of his wounds after the battle (%s)." % [s.name, s.unit_name,
					s.body.cause_of_death])
			continue
		rec.erase("healing")
		var next := next_battle(s.body)
		if next == "home":
			rep["home"] += 1
			_kit_to_stores(kit, rep)
			drop[int(o[0])] = drop.get(int(o[0]), []) + [int(o[1])]
			rep["lines"].append("%s (%s) can't fight any more and goes home." % [s.name, s.unit_name])
			continue
		if next == "rest":
			rec["healing"] = true
			rep["sitting_out"] += 1
			rep["lines"].append("%s (%s) is still healing and sits out the next battle." % [s.name, s.unit_name])
		rep["survivors"] += 1
		_scrap_broken(kit, rep)
		rec["weapon"] = Gear.clean("weapon", kit["weapon"]) if not kit["weapon"].is_empty() else {}
		rec["shield"] = Gear.clean("shield", kit["shield"]) if not kit["shield"].is_empty() else {}
		var armour: Array = []
		for p in kit["armor"]:
			armour.append(Gear.clean("armour", p))
		rec["armor"] = armour
		rec["body"] = s.body.to_dict()
		rec["lost"] = Array(s.lost_parts)
		rec["small"] = s.injuries.small.keys()
		rec["battles"] = int(rec.get("battles", 0)) + 1
		rec["kills"] = int(rec.get("kills", 0)) + s.kills
	# Those who didn't fight (in the reserve, or still healing) heal too.
	for r in regiments:
		for k in r["soldiers"].size():
			var rec: Dictionary = r["soldiers"][k]
			if fought.has("%d:%d" % [int(r["id"]), k]):
				continue
			var b := BodyProfile.from_dict(rec.get("body", {})) if rec.has("body") else BodyProfile.new()
			if b.seed_value == 0:
				b.seed_value = hash([str(rec["name"]), int(r["seed"]), k])
			heal(b)
			var who := "%s (%s)" % [rec["name"], name_of(r)]
			var kit := {"weapon": rec.get("weapon", {}), "shield": rec.get("shield", {}), "armor": rec.get("armor", [])}
			if not b.alive:
				rep["rest_died"] += 1
				_kit_to_stores(kit, rep)
				drop[int(r["id"])] = drop.get(int(r["id"]), []) + [k]
				rep["lines"].append("%s died of his wounds in camp (%s)." % [who, b.cause_of_death])
				continue
			rec["body"] = b.to_dict()
			var next := next_battle(b)
			if next == "home":
				rep["rest_home"] += 1
				_kit_to_stores(kit, rep)
				drop[int(r["id"])] = drop.get(int(r["id"]), []) + [k]
				rep["lines"].append("%s won't be fit to fight again and goes home." % who)
				continue
			if next == "fight":
				if rec.get("healing", false):
					rep["back"] += 1
					rep["lines"].append("%s has healed and fights again." % who)
				rec.erase("healing")
			else:
				rec["healing"] = true
			rep["stayed"] += 1
	for id in drop:
		var r := regiment(id)
		var idx: Array = drop[id]
		idx.sort()
		for k in range(idx.size() - 1, -1, -1):
			r["soldiers"].remove_at(idx[k])
	for r in regiments.duplicate():
		if r["soldiers"].is_empty():
			rep["gone_regiments"].append(name_of(r))
			regiments.erase(r)
	# The enemy's metal.
	var loot := {}
	for s in enemies:
		for pair in [["weapon", s.weapon], ["shield", s.shield]]:
			_add_metal(loot, metal_in(pair[0], pair[1]), SmithyData.LOOT_SHARE)
		for p in s.armor:
			_add_metal(loot, metal_in("armour", p), SmithyData.LOOT_SHARE)
	for m in loot:
		loot[m] = snappedf(loot[m], 0.1)
		metal[m] = float(metal.get(m, 0.0)) + loot[m]
	rep["loot"] = loot
	for r in regiments:
		r["new"] = false
	rep["gold"] = loot_for(level) if difficulty == "medium" else 0
	gold += int(rep["gold"])
	level += 1
	return rep


## Kit the soldier carried in his record but couldn't use (a broken sword
## left in camp) goes back into the kit he comes home with.
func _keep_unused(rec: Dictionary, kit: Dictionary) -> void:
	var w: Dictionary = rec.get("weapon", {})
	if kit["weapon"].is_empty() and not w.is_empty() and not usable("weapon", w):
		kit["weapon"] = w.duplicate(true)
	var sh: Dictionary = rec.get("shield", {})
	if kit["shield"].is_empty() and not sh.is_empty() and not usable("shield", sh):
		kit["shield"] = sh.duplicate(true)
	for p in rec.get("armor", []):
		if not usable("armour", p):
			kit["armor"].append((p as Dictionary).duplicate(true))


func _kit_to_stores(kit: Dictionary, rep: Dictionary) -> void:
	_scrap_broken(kit, rep)
	if not kit["weapon"].is_empty():
		stores.append({"kind": "weapon", "item": Gear.clean("weapon", kit["weapon"])})
		rep["to_stores"] += 1
	if not kit["shield"].is_empty():
		stores.append({"kind": "shield", "item": Gear.clean("shield", kit["shield"])})
		rep["to_stores"] += 1
	for p in kit["armor"]:
		if not keeps(p["id"]):
			continue
		stores.append({"kind": "armour", "item": Gear.clean("armour", p)})
		rep["to_stores"] += 1


## Is an armour piece worth keeping in the stores? (Metal armour, and the
## padded and leather armour the smithy makes; not shirts and trousers.)
static func keeps(piece_id: String) -> bool:
	var ad: Dictionary = ArmorData.ARMOR.get(piece_id, {})
	return not ad.is_empty() and (ad["metal"] or SmithyData.MAKE_HOURS.has(piece_id))


## A weapon whose blade or head snapped can't be mended: it is melted down.
func _scrap_broken(kit: Dictionary, rep: Dictionary) -> void:
	var w: Dictionary = kit["weapon"]
	if not w.is_empty() and not mendable("weapon", w):
		_add_metal(metal, metal_in("weapon", w), SmithyData.MELT_BACK)
		kit["weapon"] = {}
		rep["scrapped"] += 1


# ============================================================ healing

## The weeks between two battles for one body: its wounds go their course
## (body/healing.gd) with the camp's care and light duties. They swell, may
## get infected, heal fully or leave something for good; a few kill. Lost
## parts stay lost. Returns true if there was anything to heal.
static func heal(b: BodyProfile, days := SmithyData.BREAK_DAYS) -> bool:
	if not b.alive:
		return false
	b.care = SmithyData.CAMP_CARE
	b.activity = SmithyData.CAMP_ACTIVITY
	Healing.take_in(b)
	var any := not b.healing.is_empty() or b.blood < 0.999 or b.bleeding + b.artery + b.inner > 0.0
	Healing.advance(b, days)
	b.fatigue = 0.0
	return any


## Is this body ready for battle (SmithyData.READY_IF)?
static func ready(b: BodyProfile) -> bool:
	var caps := BodyFunctions.combat_caps(b)
	for k in SmithyData.READY_IF:
		if float(caps.get(k, 1.0)) < float(SmithyData.READY_IF[k]):
			return false
	return true


## The body once its wounds have healed (in a year, without the dice).
static func healed_later(b: BodyProfile) -> BodyProfile:
	var later := BodyProfile.from_dict(b.to_dict())
	Healing.advance(later, 365.0, false, 24.0)
	return later


## After the break: "fight" in the next battle, "rest" (sit it out and heal
## on: not ready yet, but will be), or "home" (never fit to fight again).
static func next_battle(b: BodyProfile) -> String:
	if ready(b):
		return "fight"
	var later := healed_later(b)
	if not later.alive or not fit(later):
		return "home"
	if ready(later) or not fit(b):
		return "rest"
	return "fight"           # as good as he will get: he fights as he is


## Can this body still fight (hold a one-handed weapon, walk)?
static func fit(b: BodyProfile) -> bool:
	var caps := BodyFunctions.combat_caps(b)
	for k in SmithyData.HOME_IF_BELOW:
		if float(caps.get(k, 1.0)) < float(SmithyData.HOME_IF_BELOW[k]):
			return false
	return true


# ============================================================ metal

## kg of each metal in an item.
static func metal_in(kind: String, item: Dictionary) -> Dictionary:
	var out := {}
	if item.is_empty():
		return out
	var ps := Gear.parts(kind, item)
	for p in ps:
		var pd: Dictionary = ps[p]
		if not pd["mat"] in ["item", "rim"]:
			continue
		var m := Gear.part_material(item, pd)
		if not m in SmithyData.METALS:
			continue
		out[m] = float(out.get(m, 0.0)) + float(pd["kg"]) * float(MaterialData.MATERIALS[m]["mass"])
	return out


## kg of cloth, leather and wood in an item (bought with gold when it is made or mended).
static func soft_in(kind: String, item: Dictionary) -> float:
	var kg := 0.0
	var ps := Gear.parts(kind, item)
	for p in ps:
		var pd: Dictionary = ps[p]
		var m := Gear.part_material(item, pd)
		if m == "" or m in SmithyData.METALS:
			continue
		kg += float(pd["kg"])
	return kg


static func _add_metal(into: Dictionary, kg: Dictionary, share: float) -> void:
	for m in kg:
		into[m] = float(into.get(m, 0.0)) + float(kg[m]) * share


func buy_metal(m: String, kg := float(SmithyData.LOT_KG)) -> bool:
	kg = minf(kg, float(market.get(m, 0.0)))
	if kg <= 0.0:
		return false
	var cost := metal_price(m, kg)
	if cost > gold:
		return false
	gold -= cost
	market[m] = float(market[m]) - kg
	metal[m] = float(metal.get(m, 0.0)) + kg
	return true


static func metal_price(m: String, kg: float) -> int:
	return int(ceil(kg * float(SmithyData.METAL_PRICE[m]) - 0.0001))


func has_metal(need: Dictionary) -> bool:
	for m in need:
		if float(metal.get(m, 0.0)) + 0.0001 < float(need[m]):
			return false
	return true


func _take_metal(need: Dictionary) -> void:
	for m in need:
		metal[m] = maxf(0.0, float(metal.get(m, 0.0)) - float(need[m]))


# ============================================================ smiths and hours

func hours_left() -> float:
	var h := 0.0
	for s in smiths:
		h += float(s["hours"])
	return h


func hours_total() -> float:
	return SmithyData.HOURS_PER_BREAK * smiths.size()


## Spends hours of work, the least skilled smiths first (masters are kept
## for making things). Each smith gets better with work.
func _spend(h: float) -> bool:
	if h > hours_left() + 0.0001:
		return false
	var order := range(smiths.size())
	order.sort_custom(func(a, b) -> bool: return int(smiths[a]["skill"]) < int(smiths[b]["skill"]))
	var left := h
	for i in order:
		var s: Dictionary = smiths[i]
		var take := minf(left, float(s["hours"]))
		if take <= 0.0:
			continue
		s["hours"] = float(s["hours"]) - take
		_practice(s, take)
		left -= take
		if left <= 0.0001:
			break
	return true


func _practice(s: Dictionary, h: float) -> void:
	s["xp"] = float(s.get("xp", 0.0)) + h
	while float(s["xp"]) >= SmithyData.HOURS_PER_SKILL and int(s["skill"]) < 10:
		s["xp"] = float(s["xp"]) - SmithyData.HOURS_PER_SKILL
		s["skill"] = int(s["skill"]) + 1
		news.append("%s is now a better smith (skill %d)." % [s["name"], s["skill"]])


func hire(i: int) -> bool:
	if i < 0 or i >= candidates.size() or smiths.size() >= SmithyData.MAX_SMITHS:
		return false
	var c: Dictionary = candidates[i]
	if int(c["cost"]) > gold:
		return false
	gold -= int(c["cost"])
	smiths.append({"name": c["name"], "skill": int(c["skill"]), "xp": 0.0, "hours": SmithyData.HOURS_PER_BREAK})
	candidates.remove_at(i)
	news.append("%s joins the smithy (skill %d)." % [c["name"], c["skill"]])
	return true


## The quality a smith of this skill makes most of the time.
static func usual_quality(skill: int) -> int:
	for q in range(GearQuality.MAX, -1, -1):
		if skill >= int(GearQuality.LEVELS[q]["skill"][0]):
			return q
	return 0


# ============================================================ mending

## Can it be mended at all? (A snapped blade or a broken mace head can't.)
static func mendable(kind: String, item: Dictionary) -> bool:
	if item.is_empty():
		return false
	var ps := Gear.parts(kind, item)
	for p in ps:
		if ps[p]["role"] in SmithyData.NO_MEND_AT_ZERO and Gear.has_part(kind, item, p) \
				and Gear.points(kind, item, p) <= 0.0:
			return false
	return true


## What mending an item back to new takes: {"hours", "metal" {m: kg}, "gold"}.
## Leather and wood parts (straps, grips, hafts, shield boards) are made new;
## metal and cloth are mended by how many points are missing.
static func mend_cost(kind: String, item: Dictionary) -> Dictionary:
	var out := {"hours": 0.0, "metal": {}, "gold": 0.0}
	if item.is_empty() or not item.has("hp"):
		return out
	var ps := Gear.parts(kind, item)
	var hp: Dictionary = item["hp"]
	for key in hp:
		var part := str(key)
		if not ps.has(part):
			part = Gear.cover_part(item) if kind == "armour" else ""
		if part == "" or not ps.has(part):
			continue
		var pd: Dictionary = ps[part]
		var lost := Gear.max_points(kind, item, part) - float(hp[key])
		if lost <= 0.0:
			continue
		var role: String = pd["role"]
		var mat := Gear.part_material(item, pd)
		if SmithyData.REPLACE_HOURS.has(role) and not mat in SmithyData.METALS:
			out["hours"] += float(SmithyData.REPLACE_HOURS[role])
			out["gold"] += float(pd["kg"]) * SmithyData.SOFT_PRICE
			continue
		var share := lost / 100.0
		out["hours"] += share * float(SmithyData.MEND_HOURS[_mend_class(kind, item, part, pd)])
		if mat in SmithyData.METALS:
			# A cover is kept per body area: each area's patch is a share of the whole piece.
			var kg := float(pd["kg"]) * float(MaterialData.MATERIALS[mat]["mass"])
			if role == "cover":
				kg /= maxf(1.0, Gear.zones(item["id"]).size())
			out["metal"][mat] = float(out["metal"].get(mat, 0.0)) + share * kg * SmithyData.MEND_METAL
		else:
			out["gold"] += share * float(pd["kg"]) * SmithyData.SOFT_PRICE
	return out


static func _mend_class(kind: String, item: Dictionary, part: String, pd: Dictionary) -> String:
	var mat := Gear.part_material(item, pd)
	if not mat in SmithyData.METALS:
		return "wood" if mat == "wood" else "soft"
	match pd["role"]:
		"edge":
			return "metal_edge"
		"head":
			return "metal_head"
		"rim":
			return "metal_rim"
	return "metal_mail" if part == "rings" else "metal_plate"


static func needs_mending(kind: String, item: Dictionary) -> bool:
	return not item.is_empty() and item.has("hp") and float(mend_cost(kind, item)["hours"]) > 0.0


static func needs_sharpening(kind: String, item: Dictionary) -> bool:
	return kind == "weapon" and not item.is_empty() and Gear.sharpness(item) < 0.995 \
			and Gear.role_part("weapon", item, "edge") != ""


# ============================================================ the kit of a regiment

## Every item a regiment's soldiers have, grouped by what it is:
## [{kind, id, label, n, usable, metals {m: n}, cond (average 0..1),
##   sharp (average, weapons with an edge), without (soldiers who have none),
##   mend {n, hours, metal, gold}, sharpen {n, hours}}]
func kit_rows(r: Dictionary) -> Array:
	var rows := {}
	var order: Array = []
	var no_weapon := 0
	for rec in r["soldiers"]:
		if rec.get("weapon", {}).is_empty():
			no_weapon += 1
		for e in _items_of(rec):
			var key: String = e[0] + ":" + str(e[1]["id"])
			if not rows.has(key):
				rows[key] = {"kind": e[0], "id": str(e[1]["id"]), "label": group_label(e[0], str(e[1]["id"])),
						"n": 0, "usable": 0, "metals": {}, "cond": 0.0, "sharp": 0.0, "sharp_n": 0, "without": 0,
						"mend": {"n": 0, "hours": 0.0, "metal": {}, "gold": 0.0}, "sharpen": {"n": 0, "hours": 0.0}}
				order.append(key)
			var row: Dictionary = rows[key]
			var item: Dictionary = e[1]
			row["n"] += 1
			if usable(e[0], item):
				row["usable"] += 1
			var mat := str(item.get("material", ""))
			if mat in SmithyData.METALS:
				row["metals"][mat] = int(row["metals"].get(mat, 0)) + 1
			row["cond"] += condition_of(e[0], item)
			if Gear.role_part(e[0], item, "edge") != "" and e[0] == "weapon":
				row["sharp"] += Gear.sharpness(item)
				row["sharp_n"] += 1
			if needs_mending(e[0], item):
				var mc := mend_cost(e[0], item)
				var m: Dictionary = row["mend"]
				m["n"] += 1
				m["hours"] += mc["hours"]
				m["gold"] += mc["gold"]
				_add_metal(m["metal"], mc["metal"], 1.0)
			if needs_sharpening(e[0], item):
				row["sharpen"]["n"] += 1
				row["sharpen"]["hours"] += SmithyData.SHARPEN_HOURS
	var out: Array = []
	for key in order:
		var row: Dictionary = rows[key]
		row["cond"] = row["cond"] / maxf(1.0, row["n"])
		row["sharp"] = row["sharp"] / maxf(1.0, row["sharp_n"]) if row["sharp_n"] > 0 else 1.0
		row["without"] = r["soldiers"].size() - int(row["n"])
		out.append(row)
	if no_weapon > 0:
		out.push_front({"kind": "weapon", "id": "", "label": "no weapon", "n": 0, "usable": 0, "metals": {},
				"cond": 0.0, "sharp": 1.0, "sharp_n": 0, "without": no_weapon,
				"mend": {"n": 0, "hours": 0.0, "metal": {}, "gold": 0.0}, "sharpen": {"n": 0, "hours": 0.0}})
	return out


## [[kind, item], ...] everything a record carries.
static func _items_of(rec: Dictionary) -> Array:
	var out: Array = []
	if not rec.get("weapon", {}).is_empty():
		out.append(["weapon", rec["weapon"]])
	if not rec.get("shield", {}).is_empty():
		out.append(["shield", rec["shield"]])
	for p in rec.get("armor", []):
		out.append(["armour", p])
	return out


## Average condition of an item's parts (armour: over the places it covers), 0..1.
static func condition_of(kind: String, item: Dictionary) -> float:
	if item.is_empty():
		return 0.0
	if not item.has("hp"):
		return 1.0
	var total := 0.0
	var n := 0
	var ps := Gear.parts(kind, item)
	for p in ps:
		if not Gear.has_part(kind, item, p):
			continue
		if ps[p]["role"] == "cover":
			for z in Gear.zones(item["id"]):
				total += Gear.condition(kind, item, p, z)
				n += 1
		else:
			total += Gear.condition(kind, item, p)
			n += 1
	return total / maxf(1.0, n)


static func group_label(kind: String, id: String) -> String:
	var nm := ""
	match kind:
		"weapon":
			nm = str(WeaponData.WEAPONS.get(id, {}).get("name", id))
		"shield":
			nm = str(ArmorData.SHIELDS.get(id, {}).get("name", id))
		_:
			nm = str(ArmorData.ARMOR.get(id, {}).get("name", id))
	return nm if nm.ends_with("s") else nm + "s"


## "1 sword", "3 swords", "2 leather bracers".
static func count_label(kind: String, id: String, n: int) -> String:
	if n != 1:
		return "%d %s" % [n, group_label(kind, id).to_lower()]
	var nm := ""
	match kind:
		"weapon":
			nm = str(WeaponData.WEAPONS.get(id, {}).get("name", id))
		"shield":
			nm = str(ArmorData.SHIELDS.get(id, {}).get("name", id))
		_:
			nm = str(ArmorData.ARMOR.get(id, {}).get("name", id))
	return "1 " + nm.to_lower()


## Mending costs fractions of a gold piece (a new strap, a patch of cloth).
## They add up in small_change and whole coins leave the treasury as they
## add up, so a hundred small jobs cost what they cost, not a coin each.
func can_pay_small(amount: float) -> bool:
	return small_change + amount <= float(gold) + 0.0001


func pay_small(amount: float) -> void:
	small_change += amount
	var whole := int(floor(small_change + 0.0001))
	gold -= whole
	small_change = maxf(0.0, small_change - whole)


## Mends (job "mend") or sharpens (job "sharpen") the regiment's items of one
## kind and id, worst first, as far as hours, metal and gold go. Returns how
## many items were done.
func work(r: Dictionary, kind: String, id: String, job: String) -> int:
	var items: Array = []
	for rec in r["soldiers"]:
		for e in _items_of(rec):
			if e[0] == kind and str(e[1]["id"]) == id:
				items.append(e[1])
	items.sort_custom(func(a, b) -> bool: return condition_of(kind, a) < condition_of(kind, b))
	var done := 0
	for item in items:
		if job == "sharpen":
			if not needs_sharpening(kind, item):
				continue
			if not _spend(SmithyData.SHARPEN_HOURS):
				break
			Gear.sharpen(item)
			done += 1
		else:
			if not needs_mending(kind, item):
				continue
			var mc := mend_cost(kind, item)
			if not has_metal(mc["metal"]) or not can_pay_small(mc["gold"]) or mc["hours"] > hours_left() + 0.0001:
				continue
			_spend(mc["hours"])
			_take_metal(mc["metal"])
			pay_small(mc["gold"])
			item.erase("hp")
			Gear.forget(item)
			done += 1
	if done > 0:
		news.append("%s %s of the %s." % ["Sharpened" if job == "sharpen" else "Mended",
				count_label(kind, id, done), name_of(r).to_lower()])
	return done


## Every job on every regiment, as far as hours, metal and gold go (the
## smithy's "Do it all" button, and the campaign tests). Sharpening first: it
## is quick and matters most.
func work_all() -> int:
	var done := 0
	for job in ["sharpen", "mend"]:
		for r in regiments:
			for row in kit_rows(r):
				if row["id"] != "" and row[job]["n"] > 0:
					done += work(r, row["kind"], row["id"], job)
	return done


# ============================================================ making new gear

## What making an item takes when smith i makes it: {"hours", "metal", "gold",
## "quality" (the quality he usually makes)}.
func make_cost(kind: String, id: String, material: String, smith_i: int) -> Dictionary:
	var item := new_item(kind, id, material, 0)
	var skill := int(smiths[smith_i]["skill"]) if smith_i >= 0 and smith_i < smiths.size() else 0
	var q := usual_quality(skill)
	var need := {}
	_add_metal(need, metal_in(kind, item), SmithyData.FORGE_WASTE)
	for m in need:
		need[m] = snappedf(need[m], 0.1)
	return {"hours": float(SmithyData.MAKE_HOURS.get(id, SmithyData.DEFAULT_MAKE_HOURS)) * float(GearQuality.LEVELS[q]["work"]),
			"metal": need, "gold": int(ceil(soft_in(kind, item) * SmithyData.SOFT_PRICE - 0.0001)), "quality": q}


## A new item: weapons and armour of `material`; a shield's material is its
## rim ("" = no rim). Soft armour and clothes keep their own material.
static func new_item(kind: String, id: String, material: String, q: int) -> Dictionary:
	match kind:
		"weapon":
			return {"id": id, "material": material, "quality": q}
		"shield":
			return {"id": id, "rim": material if material in SmithyData.METALS else "", "quality": q}
	var ad: Dictionary = ArmorData.ARMOR[id]
	return {"id": id, "material": material if ad["metal"] else str(ad.get("material", "cloth")), "quality": q}


## Smith i makes one item; it goes to the stores. Its quality is the one his
## skill usually makes, sometimes one worse or one better. Returns the item,
## or {} without the hours, metal or gold.
func make(kind: String, id: String, material: String, smith_i: int) -> Dictionary:
	if smith_i < 0 or smith_i >= smiths.size():
		return {}
	var c := make_cost(kind, id, material, smith_i)
	var s: Dictionary = smiths[smith_i]
	if float(s["hours"]) + 0.0001 < float(c["hours"]) or not has_metal(c["metal"]) or int(c["gold"]) > gold:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + made * 131 + level * 7
	made += 1
	var q: int = c["quality"]
	var roll := rng.randf()
	if roll < SmithyData.WORSE_CHANCE:
		q -= 1
	elif roll > 1.0 - SmithyData.BETTER_CHANCE:
		q += 1
	q = clampi(q, 0, GearQuality.MAX)
	s["hours"] = float(s["hours"]) - float(c["hours"])
	_practice(s, float(c["hours"]))
	_take_metal(c["metal"])
	gold -= int(c["gold"])
	var item := new_item(kind, id, material, q)
	stores.append({"kind": kind, "item": item})
	news.append("%s made a %s." % [s["name"], Soldier.item_name(kind, item)])
	return item


## What a smith can make: [[kind, id], ...] (metal gear, shields, and the
## padded and leather armour).
static func makeable() -> Array:
	var out: Array = []
	for w in WeaponData.WEAPONS:
		out.append(["weapon", w])
	for sh in ArmorData.SHIELDS:
		out.append(["shield", sh])
	for p in ArmorData.ARMOR:
		if ArmorData.ARMOR[p]["metal"] or SmithyData.MAKE_HOURS.has(p):
			out.append(["armour", p])
	return out


## The materials an item can be made of ("" for a shield = no rim).
static func materials_for(kind: String, id: String) -> Array:
	match kind:
		"weapon":
			return ["wood"] if id == "club" else SmithyData.METALS.duplicate()
		"shield":
			return [""] + SmithyData.METALS
	return SmithyData.METALS.duplicate() if ArmorData.ARMOR[id]["metal"] else [str(ArmorData.ARMOR[id].get("material", "cloth"))]


# ============================================================ the stores

## The stores grouped: [{key, kind, id, material, quality, n, cond, label}],
## best first within a kind.
func store_groups() -> Array:
	var groups := {}
	for e in stores:
		var item: Dictionary = e["item"]
		var mat := str(item.get("rim", "")) if e["kind"] == "shield" else str(item.get("material", ""))
		var key := "%s|%s|%s|%d|%d" % [e["kind"], item["id"], mat, Gear.quality(item), 1 if usable(e["kind"], item) else 0]
		if not groups.has(key):
			groups[key] = {"key": key, "kind": e["kind"], "id": str(item["id"]), "material": mat,
					"quality": Gear.quality(item), "usable": usable(e["kind"], item), "n": 0, "cond": 0.0,
					"label": store_label(e["kind"], item)}
		groups[key]["n"] += 1
		groups[key]["cond"] += condition_of(e["kind"], item)
	var out: Array = groups.values()
	for g in out:
		g["cond"] = g["cond"] / maxf(1.0, g["n"])
	out.sort_custom(func(a, b) -> bool:
		if a["kind"] != b["kind"]:
			return a["kind"] > b["kind"]
		return a["label"] < b["label"])
	return out


## "fine iron sword", "round shield, steel rim", "+ (needs mending)".
static func store_label(kind: String, item: Dictionary) -> String:
	var t := Soldier.item_name(kind, item)
	if kind == "shield":
		var rim := str(item.get("rim", ""))
		t += ", %s rim" % MaterialData.MATERIALS[rim]["name"] if rim != "" else ", no rim"
	return t + ("" if usable(kind, item) else " (needs mending)")


func _store_items(key: String) -> Array:
	return stores.filter(func(e) -> bool:
		var item: Dictionary = e["item"]
		var mat := str(item.get("rim", "")) if e["kind"] == "shield" else str(item.get("material", ""))
		return "%s|%s|%s|%d|%d" % [e["kind"], item["id"], mat, Gear.quality(item), 1 if usable(e["kind"], item) else 0] == key)


## Melts the items of a store group down into metal. Returns how many.
func melt(key: String) -> int:
	var items := _store_items(key)
	for e in items:
		_add_metal(metal, metal_in(e["kind"], e["item"]), SmithyData.MELT_BACK)
		stores.erase(e)
	if not items.is_empty():
		news.append("Melted down %d %s." % [items.size(), Soldier.item_name(items[0]["kind"], items[0]["item"])])
	return items.size()


## Mends every item of a store group (as far as hours and metal go).
func mend_stores(key: String) -> int:
	var done := 0
	for e in _store_items(key):
		var item: Dictionary = e["item"]
		if not needs_mending(e["kind"], item) or not mendable(e["kind"], item):
			continue
		var mc := mend_cost(e["kind"], item)
		if not has_metal(mc["metal"]) or not can_pay_small(mc["gold"]) or mc["hours"] > hours_left() + 0.0001:
			break
		_spend(mc["hours"])
		_take_metal(mc["metal"])
		pay_small(mc["gold"])
		item.erase("hp")
		item.erase("sharp")
		done += 1
	return done


## How good an item is for the soldier who'd carry it (for handing out the
## stores): usable first, then the metal, then the quality, then its state.
static func score(kind: String, item: Dictionary) -> float:
	if item.is_empty():
		return -1.0
	var mat := str(item.get("rim", "")) if kind == "shield" else str(item.get("material", ""))
	var m: Dictionary = MaterialData.MATERIALS.get(mat, {})
	var f := 0.3
	if kind == "weapon":
		f = float(m.get("edge", 0.5))
	elif kind == "armour" and ArmorData.ARMOR[item["id"]]["metal"]:
		f = float(m.get("armor", 0.5))
	elif kind == "shield":
		f = 0.5 + 0.2 * float(m.get("armor", 0.0))
	return (100.0 if usable(kind, item) else 0.0) + f * 10.0 + Gear.quality(item) + 3.0 * condition_of(kind, item)


## Hands the items of a store group out to regiment r: soldiers who have
## nothing in that place get one first, then those whose own is worse (theirs
## goes back to the stores). Weapons only go to soldiers trained with that kind
## of weapon. Returns how many were handed out.
func issue(key: String, r: Dictionary) -> int:
	var items := _store_items(key)
	if items.is_empty():
		return 0
	items.sort_custom(func(a, b) -> bool: return condition_of(a["kind"], a["item"]) > condition_of(b["kind"], b["item"]))
	var kind: String = items[0]["kind"]
	var id := str(items[0]["item"]["id"])
	var given := 0
	# Who could take one, worst off first.
	var takers: Array = []
	for rec in r["soldiers"]:
		var cur = _current(rec, kind, id)
		if cur == null:
			continue
		takers.append([rec, score(kind, cur)])
	takers.sort_custom(func(a, b) -> bool: return a[1] < b[1])
	for t in takers:
		if items.is_empty():
			break
		var e: Dictionary = items[0]
		if score(kind, e["item"]) <= float(t[1]) + 0.5:
			break
		var rec: Dictionary = t[0]
		var old = _current(rec, kind, id)
		_put(rec, kind, e["item"])
		stores.erase(e)
		items.remove_at(0)
		if not (old as Dictionary).is_empty():
			stores.append({"kind": kind, "item": old})
		given += 1
	if given > 0:
		news.append("Handed out %s to the %s." % [count_label(kind, id, given), name_of(r).to_lower()])
	return given


## What the soldier has in the place this item would go ({} = nothing there),
## or null if he can't take it (a weapon he isn't trained for, a two-handed
## weapon while he has a shield, a shield with a two-handed weapon).
static func _current(rec: Dictionary, kind: String, id: String):
	match kind:
		"weapon":
			var wd: Dictionary = WeaponData.WEAPONS[id]
			if not (rec["skills"] as Dictionary).has(wd["skill"]):
				return null
			if wd["two_handed"] and not rec.get("shield", {}).is_empty():
				return null
			return rec.get("weapon", {})
		"shield":
			var w: Dictionary = rec.get("weapon", {})
			if not w.is_empty() and WeaponData.WEAPONS[w["id"]]["two_handed"]:
				return null
			return rec.get("shield", {})
	var slot := Designs.slot_of(id)
	for p in rec.get("armor", []):
		if p["id"] == id or (slot != "" and Designs.slot_of(p["id"]) == slot):
			return p
	return {}


static func _put(rec: Dictionary, kind: String, item: Dictionary) -> void:
	match kind:
		"weapon":
			rec["weapon"] = item
		"shield":
			rec["shield"] = item
		_:
			var slot := Designs.slot_of(item["id"])
			var list: Array = rec.get("armor", [])
			for k in list.size():
				if list[k]["id"] == item["id"] or (slot != "" and Designs.slot_of(list[k]["id"]) == slot):
					list[k] = item
					return
			list.append(item)
			rec["armor"] = list


# ============================================================ texts

func metal_text() -> String:
	var bits: Array[String] = []
	for m in SmithyData.METALS:
		bits.append("%s %d kg" % [m, int(floor(float(metal.get(m, 0.0))))])
	return ", ".join(bits)


## "14 of 20, gear 82 %" for the shop and the smithy.
func summary(r: Dictionary) -> String:
	var n: int = r["soldiers"].size()
	var cond := 0.0
	var items := 0
	for rec in r["soldiers"]:
		for e in _items_of(rec):
			cond += condition_of(e[0], e[1])
			items += 1
	var healing := 0
	for rec in r["soldiers"]:
		if rec.get("healing", false):
			healing += 1
	return "%d of %d%s, gear %d%%" % [n, int(r["full"]), " (%d healing)" % healing if healing > 0 else "",
			int(round(100.0 * cond / maxf(1.0, items)))]


# ============================================================ saving

func to_dict() -> Dictionary:
	var regs: Array = []
	for r in regiments:
		var c = r["centre"]
		var soldiers: Array = []
		for rec in r["soldiers"]:
			soldiers.append(_clean_record(rec))
		regs.append({"id": r["id"], "key": r["key"], "seed": r["seed"], "full": r["full"],
				"centre": [c.x, c.y] if c != null else null, "new": r.get("new", false),
				"paid": r.get("paid", 0), "added": r.get("added", 0), "soldiers": soldiers})
	var st: Array = []
	for e in stores:
		st.append({"kind": e["kind"], "item": Gear.clean(e["kind"], e["item"])})
	return {"version": VERSION, "level": level, "paid": paid, "pay_in": pay_in, "difficulty": difficulty,
			"gold": gold, "small_change": small_change, "metal": metal.duplicate(),
			"market": market.duplicate(), "smiths": smiths.duplicate(true), "candidates": candidates.duplicate(true),
			"regiments": regs, "stores": st, "next_id": next_id, "made": made}


static func _clean_record(rec: Dictionary) -> Dictionary:
	var out := rec.duplicate(true)
	out["weapon"] = Gear.clean("weapon", rec["weapon"]) if not rec.get("weapon", {}).is_empty() else {}
	out["shield"] = Gear.clean("shield", rec["shield"]) if not rec.get("shield", {}).is_empty() else {}
	var armour: Array = []
	for p in rec.get("armor", []):
		if ArmorData.ARMOR.has(str(p.get("id", ""))):
			armour.append(Gear.clean("armour", p))
	out["armor"] = armour
	return out


static func from_dict(d: Dictionary) -> Company:
	var c := Company.fresh(int(d.get("level", 0)))
	c.paid = int(d.get("paid", -1))
	# Saved before difficulties: played on easy, and its pay came in with the break.
	c.pay_in = int(d.get("pay_in", c.paid))
	c.difficulty = str(d.get("difficulty", "easy"))
	if not SmithyData.DIFFICULTIES.has(c.difficulty):
		c.difficulty = SmithyData.DEFAULT_DIFFICULTY
	c.gold = maxi(0, int(d.get("gold", 0)))
	c.small_change = clampf(float(d.get("small_change", 0.0)), 0.0, 1.0)
	var m = d.get("metal", {})
	if m is Dictionary:
		for k in SmithyData.METALS:
			c.metal[k] = maxf(0.0, float(m.get(k, 0.0)))
	var mk = d.get("market", {})
	c.market = {}
	if mk is Dictionary:
		for k in SmithyData.METALS:
			c.market[k] = maxf(0.0, float(mk.get(k, 0.0)))
	var sm = d.get("smiths", [])
	if sm is Array and not sm.is_empty():
		c.smiths = []
		for s in sm:
			c.smiths.append({"name": str(s.get("name", "smith")), "skill": clampi(int(s.get("skill", 0)), 0, 10),
					"xp": float(s.get("xp", 0.0)), "hours": maxf(0.0, float(s.get("hours", 0.0)))})
	var cd = d.get("candidates", [])
	if cd is Array:
		c.candidates = cd.duplicate(true)
	c.next_id = int(d.get("next_id", 1))
	c.made = int(d.get("made", 0))
	for r in d.get("regiments", []):
		var cen = r.get("centre")
		var soldiers: Array = []
		for rec in r.get("soldiers", []):
			if UnitTypes.TYPES.has(str(rec.get("unit_type", ""))):
				soldiers.append(_clean_record(rec))
		if soldiers.is_empty():
			continue
		# A regiment of a design you have since deleted carries on as its
		# soldiers' own unit type (new recruits for it come from there).
		var key := str(r.get("key", ""))
		if not Campaign.has_unit(key):
			key = str(soldiers[0]["unit_type"])
		c.regiments.append({"id": int(r.get("id", 0)), "key": key, "seed": int(r.get("seed", 1)),
				"full": int(r.get("full", soldiers.size())),
				"centre": Vector2(float(cen[0]), float(cen[1])) if cen is Array and cen.size() == 2 else null,
				"new": bool(r.get("new", false)), "paid": int(r.get("paid", 0)), "added": int(r.get("added", 0)),
				"soldiers": soldiers})
		c.next_id = maxi(c.next_id, int(r.get("id", 0)) + 1)
	for e in d.get("stores", []):
		var kind := str(e.get("kind", ""))
		var item = e.get("item", {})
		if not item is Dictionary:
			continue
		var id := str(item.get("id", ""))
		var ok := (kind == "weapon" and WeaponData.WEAPONS.has(id)) or (kind == "shield" and ArmorData.SHIELDS.has(id)) \
				or (kind == "armour" and ArmorData.ARMOR.has(id))
		if ok:
			c.stores.append({"kind": kind, "item": Gear.clean(kind, item)})
	return c


## Saved with store_var (binary), so every number comes back exactly as it
## was and a loaded company fights exactly as the one in memory would.
func save() -> void:
	if not saving:
		return
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_warning("can't save the company to %s" % save_path)
		return
	f.store_var(to_dict())
	f.close()


## The saved company, or null if there is none.
static func load_saved() -> Company:
	if not FileAccess.file_exists(save_path):
		return null
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return null
	var d = f.get_var()
	f.close()
	if not d is Dictionary:
		return null
	return from_dict(d)


static func forget_saved() -> void:
	if saving and FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
