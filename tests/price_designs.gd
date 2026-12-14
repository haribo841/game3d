extends SceneTree
## Checks the Armoury's prices (combat/design_rater.gd).
##   godot --headless --path . --script res://tests/price_designs.gd            (about 10 s)
##   godot --headless --path . --script res://tests/price_designs.gd -- field   (about 10 minutes)
##
## 1. For the eight unit types: the share of practice duels their standard
##    soldiers win, and the log-odds slope that best matches the shop prices
##    (DesignRater.STEEPNESS should be close to it).
## 2. With "field": a few very different designs fight real field battles the
##    way tests/price_units.gd priced the shop (how many it takes to beat a
##    mixed army of 150), and the gold that gives is printed next to the
##    Armoury's price.

const TYPES := ["levy", "spearman", "swordsman", "axeman", "maceman", "knight", "berserker", "cutthroat"]
const REF := 150
const SEEDS := [11, 23, 37, 51, 64, 78]
const SWORDSMEN_NEEDED := 148    # from tests/price_units.gd: a swordsman is 4 gold

const TEST_DESIGNS := [
	{"name": "levies in full steel", "base": "levy", "weapon": "spear", "weapon_material": "steel",
		"shield": "kite_shield", "armour": {"head": ["helm", "steel"], "padding": ["gambeson", ""],
		"body": ["mail_shirt", "steel"], "plate": ["breastplate", "steel"], "forearms": ["vambraces", "steel"],
		"legs": ["mail_leggings", "steel"], "shins": ["greaves", "steel"], "feet": ["boots", ""]}},
	{"name": "knights in rags", "base": "knight", "weapon": "club", "weapon_material": "wood",
		"shield": "", "armour": {}},
	{"name": "swordsmen in plate", "base": "swordsman", "weapon": "sword", "weapon_material": "steel",
		"shield": "kite_shield", "armour": {"head": ["great_helm", "steel"], "padding": ["gambeson", ""],
		"body": ["mail_shirt", "steel"], "plate": ["breastplate", "steel"], "feet": ["boots", ""]}},
	{"name": "berserkers in mail", "base": "berserker", "weapon": "great_axe", "weapon_material": "steel",
		"shield": "", "armour": {"head": ["helm", "iron"], "body": ["mail_shirt", "iron"], "feet": ["boots", ""]}},
	{"name": "cutthroats with spears", "base": "cutthroat", "weapon": "spear", "weapon_material": "iron",
		"shield": "round_shield", "armour": {"body": ["leather_jerkin", ""], "feet": ["boots", ""]}},
	{"name": "levies with copper", "base": "levy", "weapon": "hatchet", "weapon_material": "copper",
		"shield": "", "armour": {}},
]


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	print("Practice duels (%d each) against the mixed army:" % DesignRater.DUELS)
	var xs: Array[float] = []
	var ys: Array[float] = []
	for t in TYPES:
		var w := DesignRater.base_win_of(t)
		var per := float(Campaign.UNITS[t]["cost"]) / float(Campaign.UNITS[t]["count"])
		print("   %-10s wins %.3f   shop price %.2f gold per soldier" % [t, w, per])
		xs.append(DesignRater.logit(w))
		ys.append(log(per))
	print("   best slope, all types:        %.3f" % _slope(xs, ys))
	var xs2 := xs.slice(0, 7)
	var ys2 := ys.slice(0, 7)
	print("   best slope, without cutthroat: %.3f" % _slope(xs2, ys2))
	print("   STEEPNESS in use:             %.3f" % DesignRater.STEEPNESS)
	print("(%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))

	if not OS.get_cmdline_user_args().has("field"):
		quit()
		return
	print("\nField battles (how many it takes to beat %d of the mixed army):" % REF)
	for src in TEST_DESIGNS:
		var d := Designs.sanitize(src)
		var price := DesignRater.rate_now(d)
		var count: int = Campaign.UNITS[d["base"]]["count"]
		var needed := _needed(d)
		var measured := 4.0 * SWORDSMEN_NEEDED / needed * count
		print("   %-24s duels %.2f (standard %.2f)  Armoury price %3d   field battles say %5.1f  (%d needed)  %.0f s" % [
				d["name"], d["win"], d["base_win"], price, measured, needed, (Time.get_ticks_msec() - t0) / 1000.0])
	quit()


static func _slope(xs: Array, ys: Array) -> float:
	var n := xs.size()
	var mx := 0.0
	var my := 0.0
	for i in n:
		mx += xs[i]
		my += ys[i]
	mx /= n
	my /= n
	var sxy := 0.0
	var sxx := 0.0
	for i in n:
		sxy += (xs[i] - mx) * (ys[i] - my)
		sxx += (xs[i] - mx) * (xs[i] - mx)
	return sxy / sxx


func _needed(d: Dictionary) -> int:
	var lo := 10
	var hi := 900
	while hi - lo > 3:
		var mid := (lo + hi) / 2
		var wins := 0
		for sd in SEEDS:
			if _fight(d, mid, sd) == 0:
				wins += 1
		if wins * 2 >= SEEDS.size():
			hi = mid
		else:
			lo = mid
	return hi


func _fight(d: Dictionary, n: int, sd: int) -> int:
	UnitFactory._next_id = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var a: Array[Soldier] = []
	for i in n:
		a.append(UnitFactory.make_design(d, 0, rng))
	var b := UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], REF, 1, rng)
	var fb := FieldBattle.new(a, b, sd * 31 + n)
	fb.keep_events = false
	while fb.step():
		pass
	var r := fb.result
	fb.release()
	return r
