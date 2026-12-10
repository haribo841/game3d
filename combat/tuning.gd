class_name Tuning
extends RefCounted
## Runs many duels per matchup and reports how they turn out, so you can see
## what a change to the numbers does. It also compares the detailed simulation
## with the quick tables: if they disagree a lot, tune QuickTables.

const MATCHUPS := [
	["levy", "levy"],
	["spearman", "levy"],
	["swordsman", "spearman"],
	["swordsman", "axeman"],
	["maceman", "swordsman"],
	["knight", "swordsman"],
	["knight", "berserker"],
	["cutthroat", "swordsman"],
	["berserker", "axeman"],
]


static func duel_series(type_a: String, type_b: String, n: int, detailed: bool, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var r := {"n": n, "wins_a": 0, "wins_b": 0, "draws": 0, "seconds": 0.0, "deaths": 0,
			"sever_fights": 0, "severed": 0, "decapitations": 0, "loser_dead": 0}
	for i in n:
		var a := UnitFactory.make(type_a, 0, rng)
		var b := UnitFactory.make(type_b, 1, rng)
		var battle := Battle.new([a], [b], rng.randi())
		battle.focus_mode = "all" if detailed else "none"
		battle.run()
		var w := battle.winner()
		if w == 0:
			r["wins_a"] += 1
			if not b.alive:
				r["loser_dead"] += 1
		elif w == 1:
			r["wins_b"] += 1
			if not a.alive:
				r["loser_dead"] += 1
		else:
			r["draws"] += 1
		r["seconds"] += battle.seconds()
		r["deaths"] += (0 if a.alive else 1) + (0 if b.alive else 1)
		var sv: int = battle.resolver.stats["severed"]
		r["severed"] += sv
		if sv > 0:
			r["sever_fights"] += 1
		r["decapitations"] += battle.resolver.stats["decapitations"]
		battle.release()
	return r


static func report(bb: bool, n := 100, seed_value := 12345) -> String:
	var headers := ["Red vs Blue", "Red wins (detailed)", "Red wins (quick tables)",
			"Avg length", "Loser killed", "A limb comes off", "Heads off"]
	var rows: Array = []
	for m in MATCHUPS:
		var d := duel_series(m[0], m[1], n, true, seed_value)
		var q := duel_series(m[0], m[1], n, false, seed_value)
		var decided := maxi(1, d["wins_a"] + d["wins_b"])
		rows.append([
			"%s vs %s" % [m[0], m[1]],
			"%d%%" % roundi(100.0 * d["wins_a"] / n),
			"%d%%" % roundi(100.0 * q["wins_a"] / n),
			"%ds" % roundi(d["seconds"] / n),
			"%d%%" % roundi(100.0 * d["loser_dead"] / decided),
			"%d%%" % roundi(100.0 * d["sever_fights"] / n),
			"%d" % d["decapitations"],
		])
	var out := ""
	if bb:
		out += "[table=%d]" % headers.size()
		for h in headers:
			out += "[cell][b]%s[/b]   [/cell]" % h
		for row in rows:
			for c in row:
				out += "[cell]%s   [/cell]" % c
		out += "[/table]"
	else:
		var widths := []
		for i in headers.size():
			var w: int = headers[i].length()
			for row in rows:
				w = maxi(w, str(row[i]).length())
			widths.append(w + 2)
		var line := ""
		for i in headers.size():
			line += str(headers[i]).rpad(widths[i])
		out += line + "\n"
		for row in rows:
			line = ""
			for i in row.size():
				line += str(row[i]).rpad(widths[i])
			out += line + "\n"
	return out


# ============================================================== calibration

const TABLE_ROWS := 7
const ATTACK_TYPES := ["edge", "pierce", "blunt"]


## Runs many detailed duels between random soldiers and measures, for each
## attack type and margin, how often each quick-table outcome happens to a
## blow that lands.
static func calibrate(n_duels := 5000, seed_value := 2024) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var samples: Array = []
	var keys := UnitTypes.TYPES.keys()
	for i in n_duels:
		var a := UnitFactory.make(keys[rng.randi_range(0, keys.size() - 1)], 0, rng)
		var b := UnitFactory.make(keys[rng.randi_range(0, keys.size() - 1)], 1, rng)
		var battle := Battle.new([a], [b], rng.randi())
		battle.resolver.calibration = samples
		battle.run()
		battle.release()

	var tables := {}
	var wounds := {}
	var counts := {}
	for t in ATTACK_TYPES:
		var mine: Array = []
		for smp in samples:
			if smp[5] == t:
				mine.append(smp)
		counts[t] = mine.size()
		tables[t] = _rows(mine)
		wounds[t] = _wounds(mine)
	return {"tables": tables, "wounds": wounds, "counts": counts, "samples": samples.size(), "duels": n_duels}


## Splits samples into rows of equal size by margin and counts the outcomes.
static func _rows(samples: Array) -> Array:
	samples.sort_custom(func(x, y): return x[0] < y[0])
	var rows: Array = []
	if samples.is_empty():
		return rows
	var per_row := maxi(1, floori(samples.size() / float(TABLE_ROWS)))
	for r in TABLE_ROWS:
		var first := r * per_row
		if first >= samples.size():
			break
		var last := samples.size() if r == TABLE_ROWS - 1 else mini((r + 1) * per_row, samples.size())
		var min_margin := -999.0 if r == 0 else snappedf(float(samples[first][0]), 0.5)
		var outcome_counts := {}
		for i in range(first, last):
			var cls: String = samples[i][1]
			outcome_counts[cls] = outcome_counts.get(cls, 0) + 1
		rows.append({"min": min_margin, "count": last - first, "outcomes": outcome_counts})
	return rows


static func _wounds(samples: Array) -> Dictionary:
	var wounds := {}
	for kind in ["light", "serious", "maimed", "down"]:
		wounds[kind] = {"n": 0, "pain": 0.0, "bleed": 0.0, "artery_n": 0, "artery": 0.0}
	for smp in samples:
		var cls: String = smp[1]
		if not wounds.has(cls):
			continue
		var w: Dictionary = wounds[cls]
		w["n"] += 1
		w["pain"] += float(smp[2])
		w["bleed"] += float(smp[3])
		if float(smp[4]) > 0.01:
			w["artery_n"] += 1
			w["artery"] += float(smp[4])
	return wounds


## Turns a calibration into GDScript you can paste into data/quick_tables.gd.
static func calibration_code(result: Dictionary) -> String:
	var out := "# Measured from %d blows that landed in %d detailed duels.\n" % [result["samples"], result["duels"]]
	out += "const TABLES := {\n"
	for t in ATTACK_TYPES:
		out += "\t\"%s\": [   # %d blows\n" % [t, result["counts"][t]]
		out += "\t\t# min margin, nothing, light, serious, maimed, down, killed\n"
		for row in result["tables"][t]:
			var cells: Array[String] = []
			for o in QuickTables.OUTCOMES:
				var pct := 100.0 * float(row["outcomes"].get(o, 0)) / maxf(1.0, float(row["count"]))
				cells.append("%.1f" % pct)
			out += "\t\t[%.1f, %s],\n" % [row["min"], ", ".join(cells)]
		out += "\t],\n"
	out += "}\n\n"
	out += "const WOUNDS := {\n"
	for t in ATTACK_TYPES:
		out += "\t\"%s\": {\n" % t
		var wounds: Dictionary = result["wounds"][t]
		for kind in ["light", "serious", "maimed", "down"]:
			var w: Dictionary = wounds[kind]
			var n := maxf(1.0, float(w["n"]))
			var an := maxf(1.0, float(w["artery_n"]))
			out += "\t\t\"%s\": {\"pain\": %.1f, \"bleed\": %.2f, \"artery_chance\": %.2f, \"artery\": %.2f},\n" % [
					kind, w["pain"] / n, w["bleed"] / n, float(w["artery_n"]) / n, w["artery"] / an]
		out += "\t},\n"
	out += "}\n"
	return out
