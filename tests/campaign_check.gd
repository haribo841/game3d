extends SceneTree
## Can every campaign battle be won with its gold, and does the choice of army
## matter? Tries a few simple armies per level (all of one type, and mixes),
## lined up in rows, over several seeds (quick tables, like an unwatched battle).
##   godot --headless --path . --script res://tests/campaign_check.gd -- [first level] [last level]

const SEEDS := [1, 2, 3]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var first := int(args[0]) if args.size() > 0 else 0
	var last := int(args[1]) if args.size() > 1 else Campaign.LEVELS.size() - 1
	var failures := 0
	for level in range(first, last + 1):
		var gold: int = Campaign.LEVELS[level]["gold"]
		print("Level %d %s: %d gold, enemy worth %d" % [level + 1, Campaign.LEVELS[level]["name"], gold, Campaign.enemy_value(level)])
		var best := 0.0
		var rates: Array = []
		for cand in _candidates(gold):
			var placed := Campaign.line_up(cand[1])
			var fits := true
			for k in placed.size():
				if not Campaign.fits(placed[k]["type"], placed[k]["centre"], placed, k):
					fits = false
			var wins := 0
			var left := 0.0
			for sd in SEEDS:
				var r := _fight(level, placed, sd)
				if r[0] == 0:
					wins += 1
					left += r[1]
			var rate := float(wins) / SEEDS.size()
			rates.append(rate)
			best = maxf(best, rate)
			print("   %-28s %2d regiments%s  wins %d/%d%s" % [cand[0], placed.size(), "" if fits else " (too many to fit)",
					wins, SEEDS.size(), "  (%.0f%% left standing)" % (100.0 * left / wins) if wins > 0 else ""])
		rates.sort()
		print("   best %.0f%%, median %.0f%%" % [best * 100, rates[rates.size() / 2] * 100])
		if best < 0.6:
			failures += 1
			print("   FAIL: no simple army wins this level often enough")
	print("CAMPAIGN CHECK: %s" % ("ok" if failures == 0 else "%d levels too hard" % failures))
	quit()


## [label, [unit type per regiment]] armies that spend the gold.
func _candidates(gold: int) -> Array:
	var out: Array = []
	for t in Campaign.UNITS:
		var n := gold / int(Campaign.UNITS[t]["cost"])
		var list: Array = []
		for k in n:
			list.append(t)
		out.append(["all " + t, list])
	for mix in [["spearman", "swordsman", "maceman", "axeman", "knight"], ["levy", "spearman"],
			["knight", "levy"], ["maceman", "berserker", "cutthroat"]]:
		var list: Array = []
		var left := gold
		var k := 0
		var misses := 0
		while misses < mix.size():
			var t: String = mix[k % mix.size()]
			var c: int = Campaign.UNITS[t]["cost"]
			if c <= left:
				list.append(t)
				left -= c
				misses = 0
			else:
				misses += 1
			k += 1
		out.append(["mix " + "/".join(mix), list])
	return out


## [result, share of my soldiers still standing]
func _fight(level: int, placed: Array, sd: int) -> Array:
	UnitFactory._next_id = 1
	var mine := Campaign.build(placed, 0)
	var theirs := Campaign.build(Campaign.enemy_regiments(level), 1)
	var fb := FieldBattle.new(mine["soldiers"], theirs["soldiers"], sd * 7919 + level, {0: mine["plan"], 1: theirs["plan"]})
	fb.keep_events = false
	while fb.step():
		pass
	var c := fb.census()
	var n: int = mine["soldiers"].size()
	var out := [fb.result, float(c[0][0]) / maxi(n, 1)]
	fb.release()
	return out
