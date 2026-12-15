extends SceneTree
## The 72 gear grades of the first rollout step, side by side:
##   sword (swordsman, the rest of his usual gear),
##   mail shirt (swordsman, the rest of his usual gear),
##   breastplate over a gambeson (swordsman with no mail shirt),
## each in copper, bronze, iron and steel at quality Q0..Q5 = 3 x 4 x 6.
##
## For every grade:
##   quick   - the 300 practice duels the Armoury prices designs with (quick
##             tables, against the mixed army): share won and the price;
##   detail  - the same opponents again with the detailed dice: share won,
##             how blows went through the armour (or how the sword's blows
##             went through the enemy's), and the state of the item afterwards.
## Then the bronze-or-steel question: ten fights in a row with the same
## gear, without repairs and with repairs between fights.
##
## Run:  godot --headless --path . --script res://tests/gear_grades.gd [-- write] [-- quick]
##   write: also save the report to docs/GEAR_GRADES.txt
##   quick: 100 detailed duels -> 40 and 120 series -> 40 (a fast look)
## Takes about 3-4 minutes in full.

const METALS := ["copper", "bronze", "iron", "steel"]
const GROUPS := [
	{"id": "sword", "title": "SWORD (swordsman with his usual gear)"},
	{"id": "mail", "title": "MAIL SHIRT (swordsman with his usual gear)"},
	{"id": "plate", "title": "BREASTPLATE over a gambeson (swordsman, no mail shirt)"},
]
const BASE := "swordsman"

var detail_duels := 100
var series_count := 120
var lines: PackedStringArray = []
var base_win := 0.0
var base_price := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "quick" in args:
		detail_duels = 40
		series_count = 40
	var t0 := Time.get_ticks_msec()
	base_win = DesignRater.base_win_of(BASE)
	base_price = int(Campaign.UNITS[BASE]["cost"])
	out("GEAR GRADES - %s, %d quick duels and %d detailed duels per grade (same opponents for every grade)" % [
			Time.get_date_string_from_system(), DesignRater.DUELS, detail_duels])
	out("Standard swordsmen win %.1f%% of the quick duels; shop price %d gold. Price = the Armoury's rule." % [100.0 * base_win, base_price])
	out("")
	var keep := {}
	for g in GROUPS:
		keep[g["id"]] = _group(g)
	_summary(keep)
	_series()
	out("")
	out("Done in %.0f s." % ((Time.get_ticks_msec() - t0) / 1000.0))
	if "write" in args:
		var f := FileAccess.open("res://docs/GEAR_GRADES.txt", FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		print("Saved docs/GEAR_GRADES.txt")
	quit()


func out(s: String) -> void:
	lines.append(s)
	print(s)


# ------------------------------------------------------------------ designs

func design(group: String, metal: String, q: int) -> Dictionary:
	var d := Designs.standard(BASE)
	match group:
		"sword":
			d["weapon"] = "sword"
			d["weapon_material"] = metal
			d["weapon_quality"] = q
		"mail":
			d["armour"]["body"] = ["mail_shirt", metal, q]
		"plate":
			d["armour"].erase("body")
			d["armour"]["padding"] = ["gambeson", "", 0]
			d["armour"]["plate"] = ["breastplate", metal, q]
	return d


## The item being compared, on a soldier.
func item_of(group: String, s: Soldier) -> Dictionary:
	if group == "sword":
		return s.weapon
	var want := "mail_shirt" if group == "mail" else "breastplate"
	for p in s.armor:
		if p["id"] == want:
			return p
	return {}


## 0..1: how sound the item is (armour: average over the places it covers).
func soundness(group: String, item: Dictionary) -> float:
	if item.is_empty():
		return 0.0
	if group == "sword":
		return Gear.condition("weapon", item, Gear.role_part("weapon", item, "edge"))
	var total := 0.0
	var zs := Gear.zones(item["id"])
	for z in zs:
		total += Gear.condition("armour", item, Gear.cover_part(item), z)
	return total / zs.size()


# ------------------------------------------------------------------ one grade

func _fight(i: int, d: Dictionary, detailed: bool, group := "") -> Dictionary:
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = DesignRater.SEED + i * 2
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = DesignRater.SEED + i * 2 + 1
	var a := UnitFactory.make_design(d, 0, rng_a)
	var b: Soldier = UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], 1, 1, rng_b)[0]
	# The tested item, kept before the fight: a sword that breaks or a piece
	# that falls off leaves the soldier but is still this same dictionary.
	var item := item_of(group, a) if group != "" else {}
	var f := _run(a, b, DesignRater.SEED * 3 + i, detailed)
	f["item"] = item
	return f


func _run(a: Soldier, b: Soldier, seed_value: int, detailed: bool) -> Dictionary:
	var aa: Array[Soldier] = [a]
	var bb: Array[Soldier] = [b]
	var bt := Battle.new(aa, bb, seed_value)
	bt.focus_mode = "all" if detailed else "none"
	while bt.step():
		pass
	bt.release()
	var score := 0.5
	if a.is_active() and not b.is_active():
		score = 1.0
	elif b.is_active() and not a.is_active():
		score = 0.0
	return {"score": score, "a": a, "b": b, "events": bt.resolver.events}


func _grade(group: String, metal: String, q: int) -> Dictionary:
	var d := design(group, metal, q)
	var r := {"metal": metal, "q": q}
	var keep_id := UnitFactory._next_id
	# Quick: the pricing duels.
	var wins := 0.0
	var sound := 0.0
	var sharp := 0.0
	var gone := 0
	for i in DesignRater.DUELS:
		var f := _fight(i, d, false, group)
		wins += f["score"]
		var a: Soldier = f["a"]
		var it: Dictionary = f["item"]
		sound += soundness(group, it)
		if group == "sword":
			sharp += Gear.sharpness(it)
			gone += 1 if Gear.weapon_broken(it) else 0
		else:
			gone += 1 if item_of(group, a).is_empty() else 0
	r["q_win"] = wins / DesignRater.DUELS
	r["price"] = DesignRater.price(BASE, r["q_win"], base_win)
	r["q_sound"] = sound / DesignRater.DUELS
	r["q_sharp"] = sharp / DesignRater.DUELS
	r["q_gone"] = gone
	# Detailed: the same opponents with the detailed dice.
	wins = 0.0
	sound = 0.0
	sharp = 0.0
	gone = 0
	var torn := 0
	var steps := {"gap": 0, "penetrated": 0, "deflected": 0, "absorbed": 0}
	var swings := 0
	var landed := 0
	var name_part := "mail shirt" if group == "mail" else "breastplate"
	for i in detail_duels:
		var f := _fight(i, d, true, group)
		wins += f["score"]
		var a: Soldier = f["a"]
		var it: Dictionary = f["item"]
		sound += soundness(group, it)
		if group == "sword":
			sharp += Gear.sharpness(it)
			gone += 1 if Gear.weapon_broken(it) else 0
		else:
			gone += 1 if item_of(group, a).is_empty() else 0
			for z in Gear.zones(it["id"]):
				if Gear.points("armour", it, Gear.cover_part(it), z) <= 0.0:
					torn += 1
		for ev in f["events"]:
			if ev.kind != CombatEvent.Kind.ATTACK:
				continue
			if group == "sword":
				if ev.attacker != a or ev.weapon_text.contains("fist"):
					continue
				swings += 1
				if ev.outcome == "hit":
					landed += 1
				for st in ev.armor_steps:
					if st["metal"]:
						steps[st["result"]] += 1
			else:
				if ev.defender != a:
					continue
				for st in ev.armor_steps:
					if str(st["name"]).contains(name_part):
						steps[st["result"]] += 1
	r["d_win"] = wins / detail_duels
	r["d_sound"] = sound / detail_duels
	r["d_sharp"] = sharp / detail_duels
	r["d_gone"] = gone
	r["d_torn"] = torn
	r["steps"] = steps
	r["landed"] = float(landed) / maxi(1, swings)
	UnitFactory._next_id = keep_id
	return r


# ------------------------------------------------------------------ tables

func _group(g: Dictionary) -> Array:
	var group: String = g["id"]
	out(g["title"])
	if group == "sword":
		out("  grade             price | quick: won  edge  sharp broke | detailed: won  blows land  vs metal: through stopped | edge  sharp broke")
	else:
		out("  grade             price | quick: won  sound  off | detailed: won  blows at it: gap through stopped soaked | sound torn off")
	var rows: Array = []
	for metal in METALS:
		for q in GearQuality.MAX + 1:
			var r := _grade(group, metal, q)
			rows.append(r)
			var label := "%-7s Q%d %-11s" % [metal, q, GearQuality.LEVELS[q]["name"]]
			var st: Dictionary = r["steps"]
			if group == "sword":
				var hard: int = st["penetrated"] + st["deflected"]
				out("  %s %4d | %9.1f%% %4.0f%% %4.0f%% %4d | %12.1f%% %8.0f%%  %13.0f%% %6.0f%% | %3.0f%% %4.0f%% %4d" % [
						label, r["price"], 100.0 * r["q_win"], 100.0 * r["q_sound"], 100.0 * r["q_sharp"], r["q_gone"],
						100.0 * r["d_win"], 100.0 * r["landed"],
						100.0 * st["penetrated"] / maxi(1, hard), 100.0 * st["deflected"] / maxi(1, hard),
						100.0 * r["d_sound"], 100.0 * r["d_sharp"], r["d_gone"]])
			else:
				var n: int = st["gap"] + st["penetrated"] + st["deflected"] + st["absorbed"]
				out("  %s %4d | %9.1f%% %5.0f%% %4d | %12.1f%% %11d%% %6.0f%% %6.0f%% %6.0f%% | %4.0f%% %4d %3d" % [
						label, r["price"], 100.0 * r["q_win"], 100.0 * r["q_sound"], r["q_gone"],
						100.0 * r["d_win"], roundi(100.0 * st["gap"] / maxi(1, n)),
						100.0 * st["penetrated"] / maxi(1, n), 100.0 * st["deflected"] / maxi(1, n), 100.0 * st["absorbed"] / maxi(1, n),
						100.0 * r["d_sound"], r["d_torn"], r["d_gone"]])
		out("")
	return rows


func _summary(keep: Dictionary) -> void:
	out("SUMMARY - the spec's example and the bronze-or-steel question")
	for group in ["sword", "mail", "plate"]:
		var rows: Array = keep[group]
		var pick := func(metal: String, q: int) -> Dictionary:
			for r in rows:
				if r["metal"] == metal and r["q"] == q:
					return r
			return {}
		var parts: PackedStringArray = []
		for c in [["bronze", 5], ["iron", 0], ["steel", 0], ["steel", 5]]:
			var r: Dictionary = pick.call(c[0], c[1])
			parts.append("%s Q%d: %d gold, quick %.0f%% / detailed %.0f%%" % [c[0], c[1], r["price"], 100.0 * r["q_win"], 100.0 * r["d_win"]])
		out("  %-6s %s" % [group, "; ".join(parts)])
		var cheap: Dictionary = pick.call("copper", 0)
		var best: Dictionary = pick.call("steel", 5)
		out("         range: copper Q0 %d gold (%.0f%%) .. steel Q5 %d gold (%.0f%%)" % [cheap["price"], 100.0 * cheap["q_win"], best["price"], 100.0 * best["q_win"]])
	out("")


# ------------------------------------------------------------------ series

## Ten fights in a row: the same sword or breastplate goes to a fresh
## soldier of the design for each fight (a regiment's kit is handed on), each
## time against a new soldier of the mixed army, with the quick tables.
## Without repairs the kit stays as the fights left it (a piece whose straps
## snapped is gone); with repairs it is mended and sharpened between fights,
## so it is as good as new. Both runs meet the same opponents with the same
## dice, so the difference in fights 5 and 10 is the wear alone.
const SERIES_FIGHTS := 10
const SERIES_AT := [4, 9]

func _series() -> void:
	out("SERIES - %d quick fights in a row with the same kit, %d series per kit (same opponents with and without repairs)" % [SERIES_FIGHTS, series_count])
	out("  kit                    price | fight 5: repaired  worn  (worn kit is sound) | fight 10: repaired  worn  (worn kit is sound)  lost")
	for group in ["plate", "sword"]:
		for c in [["bronze", 5], ["iron", 0], ["steel", 0]]:
			var d := design(group, c[0], c[1])
			var res := {}
			for repair in [false, true]:
				var won := {}
				var sound := {}
				var sharp := {}
				var lost := 0
				for at in SERIES_AT:
					won[at] = 0.0
					sound[at] = 0.0
					sharp[at] = 0.0
				for k in series_count:
					var kit := {}
					for fight in SERIES_FIGHTS:
						var rng_a := RandomNumberGenerator.new()
						rng_a.seed = 90000 + k * 20 + fight
						var rng_b := RandomNumberGenerator.new()
						rng_b.seed = 70000 + k * 20 + fight
						var a := UnitFactory.make_design(d, 0, rng_a)
						if fight > 0:
							_hand_on(group, a, kit, repair)
						var it := item_of(group, a)
						if fight in SERIES_AT:
							sound[fight] += soundness(group, it)
							if group == "sword" and not it.is_empty():
								sharp[fight] += Gear.sharpness(it)
						var b: Soldier = UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], 1, 1, rng_b)[0]
						var f := _run(a, b, 50000 + k * 20 + fight, false)
						if fight in SERIES_AT:
							won[fight] += f["score"]
						# A piece that fell off or a sword that broke is still the same dictionary.
						kit = {"item": it, "fell": item_of(group, a).is_empty()}
						if fight == SERIES_FIGHTS - 1:
							# Lost for good: a broken sword, or a piece whose straps snapped.
							# (A sword dropped from a hurt hand is picked up again.)
							if it.is_empty() or (Gear.weapon_broken(it) if group == "sword" else kit["fell"]):
								lost += 1
				res[repair] = {"won": won, "sound": sound, "sharp": sharp, "lost": lost}
			var r0: Dictionary = res[false]
			var r1: Dictionary = res[true]
			var label := "%s %s Q%d" % [group, c[0], c[1]]
			var n := float(series_count)
			var s5 := "%.0f%%" % (100.0 * r0["sound"][4] / n)
			var s10 := "%.0f%%" % (100.0 * r0["sound"][9] / n)
			if group == "sword":
				s5 += ", sharp %.0f%%" % (100.0 * r0["sharp"][4] / n)
				s10 += ", sharp %.0f%%" % (100.0 * r0["sharp"][9] / n)
			out("  %-20s %6d | %17.0f%% %4.0f%%  %17s | %18.0f%% %4.0f%%  %17s %5d" % [label, DesignRater.price(BASE, _quick_win(d), base_win),
					100.0 * r1["won"][4] / n, 100.0 * r0["won"][4] / n, s5,
					100.0 * r1["won"][9] / n, 100.0 * r0["won"][9] / n, s10, r0["lost"]])


var _quick_cache := {}
func _quick_win(d: Dictionary) -> float:
	var key := str(d)
	if not _quick_cache.has(key):
		var wins := 0.0
		for i in DesignRater.DUELS:
			wins += _fight(i, d, false)["score"]
		_quick_cache[key] = wins / DesignRater.DUELS
	return _quick_cache[key]


## Gives the kit from the last fight to soldier a.
func _hand_on(group: String, a: Soldier, kit: Dictionary, repair: bool) -> void:
	var it: Dictionary = kit.get("item", {})
	if it.is_empty():
		return
	it = it.duplicate(true)
	if repair:
		Gear.repair(it)
	elif kit.get("fell", false) and group != "sword":
		# Straps snapped: the piece lies on the field, unmended.
		for i in range(a.armor.size() - 1, -1, -1):
			if a.armor[i]["id"] == it["id"]:
				a.armor.remove_at(i)
		a.compute_quick_armor()
		return
	if group == "sword":
		if not repair and Gear.weapon_broken(it):
			a.weapon = {}
		else:
			a.weapon = it
	else:
		for i in a.armor.size():
			if a.armor[i]["id"] == it["id"]:
				a.armor[i] = it
	a.compute_quick_armor()
