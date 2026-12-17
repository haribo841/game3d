extends SceneTree
## Plays the whole campaign with one company, the way a simple player would,
## to see that it can be won when the survivors and their gear go on from
## battle to battle (step 3 of "Gradacja ekwipunku"):
##   before each battle: the smithy mends and sharpens what it can and hands
##   out the stores, depleted regiments are filled up, the rest of the gold
##   buys new regiments (a mix), and everyone is lined up;
##   a lost battle is tried again (new dice) with the company as it was.
## Quick tables, like an unwatched battle.
##   godot --headless --path . --script res://tests/campaign_run.gd -- [tries per battle] [nosmithy]

const MIX := ["spearman", "swordsman", "maceman", "axeman", "knight"]

var failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var tries := int(args[0]) if args.size() > 0 and args[0].is_valid_int() else 4
	var smithy := not "nosmithy" in args
	Company.saving = false
	var t0 := Time.get_ticks_msec()
	var c := Company.fresh(0)
	var total_tries := 0
	while not c.finished():
		var lv := c.level
		c.begin_break()
		var gold_in := c.gold
		var hours_before := c.hours_left()
		var worked := 0
		var handed := 0
		if smithy:
			worked = c.work_all()
			for g in c.store_groups():
				if not g["usable"]:
					continue
				for r in c.regiments:
					handed += c.issue(g["key"], r)
		var reinforced := 0
		for r in c.regiments:
			reinforced += c.reinforce(r)
		_buy(c)
		_line_up(c)
		var won := false
		var rep := {}
		var placed_n := 0
		for t in tries:
			total_tries += 1
			var r := _fight(c, lv, t)
			placed_n = r["mine"]
			if r["won"]:
				won = true
				rep = c.after_battle(r["owners"], r["enemies"])
				break
		print("Battle %d %-24s pay %4d, gold %4d -> %3d left; %2d regiments, %3d soldiers (%d new recruits in old regiments); smithy %3d jobs, %2d handed out, %3.0f of %3.0f h" % [
				lv + 1, Campaign.LEVELS[lv]["name"], Company.pay_for(lv), gold_in, c.gold, c.placed().size(), placed_n,
				reinforced, worked, handed, hours_before - c.hours_left(), hours_before])
		if not won:
			print("   LOST %d times in a row: the campaign stops here" % tries)
			failures += 1
			break
		print("   won: %d survive, %d dead, %d go home, %d healed, %d to the stores, %d weapons melted; loot %s; stores now %d items, metal %s" % [
				rep["survivors"], rep["dead"], rep["home"], rep["healed"], rep["to_stores"], rep["scrapped"],
				_kg(rep["loot"]), c.stores.size(), c.metal_text()])
	print("Campaign %s after %d battles fought, %.0f s." % ["WON" if c.finished() else "not won", total_tries, (Time.get_ticks_msec() - t0) / 1000.0])
	print("CAMPAIGN RUN: %s" % ("ok" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)


func _kg(d: Dictionary) -> String:
	var bits: Array[String] = []
	for m in d:
		bits.append("%s %.0f kg" % [m, d[m]])
	return ", ".join(bits) if not bits.is_empty() else "none"


## Spends the gold on new regiments, a mix, while they still fit on the field.
func _buy(c: Company) -> void:
	var k := 0
	var misses := 0
	while misses < MIX.size():
		var t: String = MIX[k % MIX.size()]
		k += 1
		if int(Campaign.UNITS[t]["cost"]) > c.gold:
			misses += 1
			continue
		var r := c.recruit(t, null, 900 + c.level * 100 + k)
		if r.is_empty():
			misses += 1
			continue
		if not _fits_all(c):
			c.send_home(r)
			misses += 1
			continue
		misses = 0


func _entries(c: Company) -> Array:
	var list: Array = []
	for r in c.regiments:
		list.append({"type": r["key"], "count": r["soldiers"].size(), "reg": r})
	return list


func _fits_all(c: Company) -> bool:
	var placed := Campaign.line_up(_entries(c))
	for k in placed.size():
		if not Campaign.fits(placed[k]["type"], placed[k]["centre"], placed, k, int(placed[k]["count"])):
			return false
	return true


## Lines up every regiment that fits; the rest wait in reserve.
func _line_up(c: Company) -> void:
	var placed := Campaign.line_up(_entries(c))
	var ok: Array = []
	for k in placed.size():
		var o: Dictionary = placed[k]
		if Campaign.fits(o["type"], o["centre"], ok, -1, int(o["count"])):
			ok.append(o)
			o["reg"]["centre"] = o["centre"]
		else:
			o["reg"]["centre"] = null


func _fight(c: Company, level: int, attempt: int) -> Dictionary:
	UnitFactory._next_id = 1
	var mine := c.build(0)
	var theirs := Campaign.build(Campaign.enemy_regiments(level), 1)
	var fb := FieldBattle.new(mine["soldiers"], theirs["soldiers"], 1000 + level * 977 + attempt * 31,
			{0: mine["plan"], 1: theirs["plan"]})
	fb.keep_events = false
	while fb.step():
		pass
	var out := {"won": fb.result == 0, "owners": mine["owners"], "enemies": theirs["soldiers"],
			"mine": mine["soldiers"].size()}
	fb.release()
	return out
