extends SceneTree
## How much is each unit type worth in a field battle? For every type, finds
## how many of them it takes to beat a mixed army of 150 half the time (quick
## tables, everyone lined up automatically). The gold costs in data/campaign.gd
## come from this: the fewer it takes, the more each soldier costs.
##   godot --headless --path . --script res://tests/price_units.gd

const TYPES := ["levy", "spearman", "swordsman", "axeman", "maceman", "knight", "berserker", "cutthroat"]
const REF := 150
const SEEDS := [11, 23, 37, 51, 64, 78]


func _initialize() -> void:
	var needed := {}
	for t in TYPES:
		var lo := 15
		var hi := 600
		while hi - lo > 3:
			var mid := (lo + hi) / 2
			var wins := 0
			for sd in SEEDS:
				if _fight(t, mid, sd) == 0:
					wins += 1
			if wins * 2 >= SEEDS.size():
				hi = mid
			else:
				lo = mid
		needed[t] = hi
		print("%-10s about %3d beat a mixed army of %d" % [t, hi, REF])
	print("Gold per soldier if a swordsman costs 4:")
	for t in TYPES:
		print("   %-10s %.2f" % [t, 4.0 * needed["swordsman"] / needed[t]])
	quit()


func _fight(t: String, n: int, sd: int) -> int:
	UnitFactory._next_id = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var a := UnitFactory.make_army({t: 1}, n, 0, rng)
	var b := UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], REF, 1, rng)
	var fb := FieldBattle.new(a, b, sd * 31 + n)
	fb.keep_events = false
	while fb.step():
		pass
	var r := fb.result
	fb.release()
	return r
