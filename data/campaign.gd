class_name Campaign
extends RefCounted
## The autobattler campaign: what each regiment costs and the battles to win.
##
## Prices come from tests/price_units.gd, which measures how many soldiers of
## each type it takes to beat a mixed army of 150 in a field battle (64 knights
## do it, or 148 swordsmen, or 238 levies; measured again when everyone got
## real clothes, 2026-12-15: they soften every blow a little, which helps the
## hard hitters, so axemen, macemen, berserkers and knights went up by 5),
## rounded to friendly numbers. The
## gold for each battle is a little more than its enemy army would cost (more
## in the first battles, about the same in the last ones).
## tests/campaign_check.gd checks that every battle can be won with its gold.

## Where you may put your regiments: x from -45 to 45, z from 20 to 56 (Red's
## side; the enemy stands at negative z and faces you).
const ZONE := Rect2(-45.0, 20.0, 90.0, 36.0)
const GAP := 1.5                     # metres kept free between two regiments

## One shop entry per unit type: a regiment of `count` soldiers for `cost` gold.
const UNITS := {
	"levy": {"count": 30, "cost": 75, "name": "Levies",
			"text": "Farmers with spears, hatchets and pitchforks. Cheap, many, untrained."},
	"spearman": {"count": 20, "cost": 90, "name": "Spearmen",
			"text": "Long reach, so they strike first. Shields and padded coats."},
	"swordsman": {"count": 20, "cost": 80, "name": "Swordsmen",
			"text": "Mail shirts, shields and good blade work. The all-rounders."},
	"axeman": {"count": 20, "cost": 75, "name": "Axemen",
			"text": "Big and tough. Their axes take limbs off. Light armour."},
	"maceman": {"count": 20, "cost": 80, "name": "Macemen",
			"text": "Maces and hammers that crush through armour. Mail and helmets."},
	"cutthroat": {"count": 20, "cost": 70, "name": "Cutthroats",
			"text": "Quick and hard to hit; daggers find the gaps. Hardly any armour."},
	"berserker": {"count": 15, "cost": 60, "name": "Berserkers",
			"text": "Huge, fearless, great axes. No armour and no mercy."},
	"knight": {"count": 10, "cost": 90, "name": "Knights",
			"text": "Steel from head to toe and the best training. Few and costly."},
}

## The battles, in order. enemy = regiments [unit type, x, z] (z < 0: the far
## side). Each regiment has the size from UNITS.
## gold: what the battle pays before you plan it on the easy difficulty (and
##       what a new company starts with on medium: the first battle's gold);
## loot: the gold a won battle brings on medium (gold only from loot). Chosen
##       with tests/campaign_run.gd -- 4 medium dice=0 ... dice=11: a simple
##       player wins 11 campaigns of 12 (docs/CAMPAIGN_COMPANY.md, section 2).
const LEVELS := [
	{
		"name": "A village quarrel",
		"text": "Angry farmers block the road: two regiments of levies. Buy a few regiments, put them on your side of the field and press Fight.",
		"gold": 210,
		"loot": 320,
		"enemy": [["levy", -6.0, -24.0], ["levy", 6.0, -24.0]],
	},
	{
		"name": "The spear wall",
		"text": "Spearmen strike first with their long reach. Levies wait behind them.",
		"gold": 410,
		"loot": 310,
		"enemy": [["spearman", -10.0, -24.0], ["spearman", 0.0, -24.0], ["spearman", 10.0, -24.0],
				["levy", 0.0, -33.0]],
	},
	{
		"name": "Hired blades",
		"text": "Swordsmen hold the middle; quick cutthroats wait on the flanks.",
		"gold": 440,
		"loot": 260,
		"enemy": [["swordsman", -10.0, -24.0], ["swordsman", 0.0, -24.0], ["swordsman", 10.0, -24.0],
				["cutthroat", -21.0, -24.0], ["cutthroat", 21.0, -24.0]],
	},
	{
		"name": "Raiders from the north",
		"text": "Axemen in a line and berserkers on both wings. Expect to lose some arms.",
		"gold": 460,
		"loot": 300,
		"enemy": [["axeman", -15.0, -24.0], ["axeman", -5.0, -24.0], ["axeman", 5.0, -24.0],
				["axeman", 15.0, -24.0], ["berserker", -25.0, -26.0], ["berserker", 25.0, -26.0]],
	},
	{
		"name": "The baron's men",
		"text": "Two regiments of knights in the centre, spearmen beside them, levies in reserve.",
		"gold": 500,
		"loot": 550,
		"enemy": [["knight", -4.0, -24.0], ["knight", 4.0, -24.0], ["spearman", -14.0, -24.0],
				["spearman", 14.0, -24.0], ["levy", -7.0, -34.0], ["levy", 7.0, -34.0]],
	},
	{
		"name": "Iron and oak",
		"text": "A proper army: a long line of swordsmen and macemen, knights in the middle, spears and levies behind.",
		"gold": 820,
		"loot": 420,
		"enemy": [["maceman", -25.0, -24.0], ["swordsman", -15.0, -24.0], ["swordsman", -5.0, -24.0],
				["knight", 4.0, -24.0], ["swordsman", 12.0, -24.0], ["maceman", 22.0, -24.0],
				["spearman", -10.0, -34.0], ["spearman", 10.0, -34.0], ["levy", -24.0, -35.0],
				["levy", 24.0, -35.0]],
	},
	{
		"name": "The holy order",
		"text": "Eighty knights in shining steel. Find something that can get through their armour.",
		"gold": 680,
		"loot": 1500,
		"enemy": [["knight", -18.0, -24.0], ["knight", -10.0, -24.0], ["knight", -2.0, -24.0],
				["knight", 6.0, -24.0], ["knight", 14.0, -24.0], ["knight", -10.0, -31.0],
				["knight", -2.0, -31.0], ["knight", 6.0, -31.0]],
	},
	{
		"name": "The king's host",
		"text": "The whole royal army, almost six hundred strong. This is the big one.",
		"gold": 2030,
		"loot": 1500,
		"enemy": [
			["levy", -38.0, -24.0], ["spearman", -27.0, -24.0], ["swordsman", -18.0, -24.0],
			["swordsman", -9.0, -24.0], ["knight", -1.0, -24.0], ["knight", 6.0, -24.0],
			["swordsman", 14.0, -24.0], ["swordsman", 23.0, -24.0], ["spearman", 32.0, -24.0],
			["levy", 42.0, -24.0],
			["berserker", -32.0, -33.0], ["axeman", -22.0, -33.0], ["maceman", -12.0, -33.0],
			["knight", -2.0, -33.0], ["maceman", 8.0, -33.0], ["axeman", 18.0, -33.0],
			["berserker", 28.0, -33.0],
			["levy", -30.0, -43.0], ["spearman", -18.0, -43.0], ["cutthroat", -8.0, -43.0],
			["spearman", 2.0, -43.0], ["cutthroat", 12.0, -43.0], ["spearman", 22.0, -43.0],
			["levy", 34.0, -43.0], ["axeman", -42.0, -33.0], ["levy", 0.0, -52.0],
			["levy", 16.0, -52.0],
		],
	},
]


## Shop entry ({count, cost, name, text}) for a unit type or for one of your
## own designs from the Armoury ("my:3"). {} if there is no such unit.
static func unit(key: String) -> Dictionary:
	if Designs.is_key(key):
		var d := Designs.find(key)
		return {} if d.is_empty() else Designs.unit_entry(d)
	return UNITS.get(key, {})


static func has_unit(key: String) -> bool:
	return not unit(key).is_empty()


## Gold the enemy army of a level would cost with the shop prices.
static func enemy_value(level: int) -> int:
	var v := 0
	for e in LEVELS[level]["enemy"]:
		v += int(UNITS[e[0]]["cost"])
	return v


## Width and depth (m) of one regiment of a unit type (or design) on the ground.
## count: how many soldiers it has now (-1 = a full regiment).
static func footprint(type_id: String, count := -1) -> Vector2:
	var n := count if count > 0 else int(unit(type_id).get("count", 20))
	return FieldBattle.block_size(n) + Vector2(1.0, 1.0)


## The footprint of a placement ({type, centre, count (optional)}).
static func footprint_of(o: Dictionary) -> Vector2:
	return footprint(o["type"], int(o.get("count", -1)))


## The enemy of a level as placements: [{type, centre, seed}].
static func enemy_regiments(level: int) -> Array:
	var out: Array = []
	var k := 0
	for e in LEVELS[level]["enemy"]:
		out.append({"type": e[0], "centre": Vector2(e[1], e[2]), "seed": 7000 + level * 101 + k * 13})
		k += 1
	return out


## Builds soldiers for placed regiments. Each regiment rolls its soldiers from
## its own seed, so they look the same however often the army is rebuilt.
## Returns {"soldiers": Array[Soldier], "plan": [{count, centre}]}.
static func build(regiments: Array, side: int) -> Dictionary:
	var soldiers: Array[Soldier] = []
	var plan: Array = []
	for r in regiments:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(r["seed"])
		var n: int = unit(r["type"])["count"]
		for k in n:
			soldiers.append(UnitFactory.make_any(r["type"], side, rng))
		plan.append({"count": n, "centre": r["centre"]})
	return {"soldiers": soldiers, "plan": plan}


## Lines regiments up across your zone, front rows first (for tests and a
## quick start): types = unit type per regiment, or placements
## ({type, count, ...}: their other keys are kept). Returns placements.
static func line_up(types: Array, seed_base := 100) -> Array:
	var out: Array = []
	var rows: Array = [[]]
	var width := 0.0
	var entries: Array = []
	for t in types:
		entries.append(t if t is Dictionary else {"type": t})
	for e in entries:
		var w := footprint_of(e).x + GAP
		if width + w > ZONE.size.x and not rows[rows.size() - 1].is_empty():
			rows.append([])
			width = 0.0
		rows[rows.size() - 1].append(e)
		width += w
	var z := ZONE.position.y + 2.5
	var k := 0
	for row in rows:
		var total := 0.0
		var depth := 0.0
		for e in row:
			total += footprint_of(e).x + GAP
			depth = maxf(depth, footprint_of(e).y)
		var x := -total * 0.5
		for e in row:
			var fp := footprint_of(e)
			var o: Dictionary = (e as Dictionary).duplicate()
			o["centre"] = Vector2(x + (fp.x + GAP) * 0.5, z + fp.y * 0.5)
			if not o.has("seed"):
				o["seed"] = seed_base + k * 17
			out.append(o)
			x += fp.x + GAP
			k += 1
		z += depth + 3.0
	return out


## Does a regiment of type_id centred at c fit in the zone without touching
## the others (placements, skipping index `skip`)?
## count: its soldiers (-1 = a full regiment).
static func fits(type_id: String, c: Vector2, placed: Array, skip := -1, count := -1) -> bool:
	var fp := footprint(type_id, count)
	var r := Rect2(c - fp * 0.5, fp)
	if not ZONE.encloses(r):
		return false
	for k in placed.size():
		if k == skip:
			continue
		var o: Dictionary = placed[k]
		var ofp := footprint_of(o)
		var orr := Rect2((o["centre"] as Vector2) - ofp * 0.5, ofp).grow(GAP * 0.5 - 0.01)
		if orr.intersects(r.grow(GAP * 0.5 - 0.01)):
			return false
	return true


## The placed regiment whose ground rectangle contains point p, or -1.
static func regiment_at(p: Vector2, placed: Array) -> int:
	for k in range(placed.size() - 1, -1, -1):
		var o: Dictionary = placed[k]
		var fp := footprint_of(o)
		if Rect2((o["centre"] as Vector2) - fp * 0.5, fp).grow(0.5).has_point(p):
			return k
	return -1


## Total gold of placed regiments.
static func cost_of(placed: Array) -> int:
	var c := 0
	for o in placed:
		c += int(unit(o["type"])["cost"])
	return c
