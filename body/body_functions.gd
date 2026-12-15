class_name BodyFunctions
extends RefCounted
## Works out what a body can do: every body function (power grip, sight,
## breathing...) and every activity (walk, fight with a two-handed weapon,
## fine handwork...) as a number from 0 to 1, each with the reasons it is
## lower than it could be, so the character sheet can lead from "weak
## precision grip" to "lost right index finger".
##
## How a function is worked out (the numbers are in the species data file):
##  1. Each part doing the work gets a capacity: every tissue that matters
##     takes away weight x (1 - its condition); a lost part has none.
##  2. If the function needs the brain's signal, the weakest nerve on the
##     part's way to the brain lowers it too ("functional dependence").
##  3. The parts' capacities are added up by their shares. "spare" lets the
##     best one cover for the rest (one eye still sees fairly well).
##  4. Links of a chain ("chain": the bones of a leg) and parts it can't do
##     without ("needs") take away their own share from the whole: a broken
##     shin bone stops the leg bearing weight, not just a sixth of it.
##
## Activities mix functions: the average, pulled towards the weakest by
## "strict" (the weakest counts as much as it matters); some need a function to reach a minimum (a two-handed weapon
## needs a usable grip in both hands). Pain, tiredness, fever and blood loss
## then lower what the person can do today (BodyProfile.readiness()).


## Everything at once: {"functions": {id: result}, "activities": {id: result},
## "readiness": {...}}. A result is {"value", "reasons"}; activities also have
## "today" (after pain and tiredness) and "blocked" (the function that is too weak).
static func evaluate(b: BodyProfile) -> Dictionary:
	var a := b.anatomy()
	var funcs := {}
	for fid in a.function_order:
		funcs[fid] = function_value(b, fid)
	var ready := b.readiness()
	var acts := {}
	for aid in a.activities:
		acts[aid] = activity_value(b, aid, funcs, ready)
	return {"functions": funcs, "activities": acts, "readiness": ready}


## One body function. A reason is {"part", "tissue", "kind", "condition",
## "amount", "via"}: kind "missing" (the part is gone), "tissue" (a tissue is
## hurt), "signal" (the nerve signal is weak on the way: "part" is where) or
## "needed" (a part it needs is hurt). amount = how much of the 0..1 it costs.
static func function_value(b: BodyProfile, fid: String, with_reasons := true) -> Dictionary:
	var a := b.anatomy()
	var f: Dictionary = a.functions[fid]
	var tw: Dictionary = f["tissues"]
	var raw := []
	var sum := 0.0
	var best := 0.0
	var caps := {}
	for pid in f["parts"]:
		var share: float = float(f["parts"][pid]) / float(f["total"])
		var cap := part_capacity(b, pid, tw, f["nerve"])
		caps[pid] = cap
		sum += share * float(cap["value"])
		best = maxf(best, float(cap["value"]))
		if with_reasons and float(cap["value"]) < 0.999:
			var r: Dictionary = cap["cause"]
			r["amount"] = share * (1.0 - float(cap["value"]))
			raw.append(r)
	var v := sum
	if float(f["spare"]) > 0.0:
		v = sum + float(f["spare"]) * (best - sum)
	if float(f["floor"]) > 0.0:
		v = float(f["floor"]) + (1.0 - float(f["floor"])) * v
	for pid in f["chain"]:
		var cap: Dictionary = caps[pid]
		var factor := 1.0 - float(f["chain"][pid]) * (1.0 - float(cap["value"]))
		if with_reasons and factor < 0.999:
			var r: Dictionary = cap["cause"].duplicate()
			r["amount"] = v * (1.0 - factor)
			raw.append(r)
		v *= factor
	for pid in f["needs"]:
		var need: Dictionary = f["needs"][pid]
		var ntw: Dictionary = need["tissues"] if not need["tissues"].is_empty() else tw
		var cap := part_capacity(b, pid, ntw, false)
		var factor := 1.0 - float(need["w"]) * (1.0 - float(cap["value"]))
		if with_reasons and factor < 0.999:
			var r: Dictionary = cap["cause"]
			if r["kind"] == "tissue":
				r["kind"] = "needed"
			r["amount"] = v * (1.0 - factor)
			raw.append(r)
		v *= factor
	v = clampf(v, 0.0, 1.0)
	return {"value": v, "reasons": _merge(raw, 1.0 - v) if with_reasons else []}


## How well one part can do a kind of work (0..1) and the main thing holding
## it back: {"value", "cause"}.
static func part_capacity(b: BodyProfile, pid: String, tw: Dictionary, use_nerve: bool) -> Dictionary:
	var a := b.anatomy()
	if b.is_missing(pid):
		return {"value": 0.0, "cause": {"part": pid, "tissue": "", "kind": "missing", "condition": 0.0,
				"lost_with": b.missing[pid]}}
	var p: Dictionary = a.part(pid)
	var prod := 1.0
	var worst_t := ""
	var worst_loss := 0.0
	for layer in p["tissues"]:
		var t: String = layer[0]
		var w := float(tw.get(t, 0.0))
		if w <= 0.0:
			continue
		var c := b.working(pid, t)
		var factor := 1.0 - w * (1.0 - c)
		prod *= factor
		if 1.0 - factor > worst_loss:
			worst_loss = 1.0 - factor
			worst_t = t
	var nerve_f := 1.0
	var blocker := ""
	var path_c := 1.0
	if use_nerve:
		for q in a.nerve_path(pid):
			var st := a.signal_tissue(q)
			if st == "":
				continue
			var c := b.condition(q, st)
			if c < path_c - 0.0001:
				path_c = c
				blocker = q
		nerve_f = 1.0 - float(tw.get("nerve", 1.0)) * (1.0 - path_c)
	var value := prod * nerve_f
	var cause := {}
	if 1.0 - prod >= 1.0 - nerve_f:
		cause = {"part": pid, "tissue": worst_t, "kind": "tissue",
				"condition": b.working(pid, worst_t) if worst_t != "" else 1.0}
	else:
		cause = {"part": blocker, "tissue": a.signal_tissue(blocker), "kind": "signal", "condition": path_c,
				"via": pid}
	return {"value": value, "cause": cause}


## Adds up reasons that are the same thing (the same blocked nerve under five
## fingers) and scales them so they add up to what was really lost.
static func _merge(raw: Array, lost: float) -> Array:
	var by_key := {}
	var keys := []
	var total := 0.0
	for r in raw:
		var k := "%s|%s|%s" % [r["part"], r["tissue"], r["kind"]]
		if not by_key.has(k):
			by_key[k] = r.duplicate()
			by_key[k]["via"] = [r["via"]] if r.has("via") else []
			keys.append(k)
		else:
			by_key[k]["amount"] = float(by_key[k]["amount"]) + float(r["amount"])
			if r.has("via"):
				by_key[k]["via"].append(r["via"])
		total += float(r["amount"])
	var out := []
	for k in keys:
		var r: Dictionary = by_key[k]
		if total > 0.0:
			r["amount"] = float(r["amount"]) * lost / total
		if float(r["amount"]) >= 0.004:
			out.append(r)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["amount"]) > float(y["amount"]))
	return out


## The functions and activities the combat rules ask about.
const COMBAT_FUNCTIONS := ["grip_power:left", "grip_power:right", "arm_move:left", "arm_move:right",
		"brace:left", "brace:right", "support:left", "support:right", "stride:left", "stride:right",
		"balance", "sight"]
const COMBAT_ACTIVITIES := ["weapon_one", "weapon_two", "shield", "walk"]
const _NONE := {}


## What the combat rules need to know, as plain numbers: {id: 0..1} for
## COMBAT_FUNCTIONS and COMBAT_ACTIVITIES (body only, before pain).
## Pass the last answer and the parts changed since (BodyProfile.changed) to
## work out only what those parts touch.
static func combat_caps(b: BodyProfile, old := {}, changed := {}) -> Dictionary:
	var a := b.anatomy()
	var out := old if not old.is_empty() else {}
	var any := old.is_empty()
	for fid in COMBAT_FUNCTIONS:
		var f: Dictionary = a.functions[fid]["fast"]
		if not old.is_empty():
			var touched := false
			for pid in changed:
				if f["deps"].has(pid):
					touched = true
					break
			if not touched:
				continue
		out[fid] = fast_value(b, f)
		any = true
	if any:
		for aid in COMBAT_ACTIVITIES:
			out[aid] = fast_activity(a.activities_fast[aid][b.dominant], out)
	return out


## A function's value, quickly (no reasons): the same sums as
## function_value, from the arrays Anatomy._compile made.
static func fast_value(b: BodyProfile, f: Dictionary) -> float:
	var miss := b.missing
	var tis := b.tissue
	# Nothing it depends on is hurt: whole.
	if b.lost_count.is_empty():
		var hurt := false
		for pid in f["deps"]:
			if tis.has(pid) or miss.has(pid):
				hurt = true
				break
		if not hurt:
			return 1.0
	var plist: Array = f["parts"]
	var caps := PackedFloat32Array()
	caps.resize(plist.size())
	var sum := 0.0
	var best := 0.0
	var nerve_w: float = f["nerve_w"]
	# Signals can only be weak on the way if a nerve was hurt or a part is gone.
	var paths := b.nerves_hurt or not miss.is_empty()
	for i in plist.size():
		var c: Array = plist[i]
		var cap := _fast_cap(b, c[0], c[2], c[3], c[4])
		if cap > 0.0 and paths:
			var path_ids: PackedStringArray = c[5]
			if not path_ids.is_empty():
				var path_sig: PackedStringArray = c[6]
				var pc := 1.0
				for k in path_ids.size():
					var q: String = path_ids[k]
					if miss.has(q):
						pc = 0.0
						break
					var td: Dictionary = tis.get(q, _NONE)
					pc = minf(pc, float(td.get(path_sig[k], 1.0)))
				cap *= 1.0 - nerve_w * (1.0 - pc)
		caps[i] = cap
		sum += float(c[1]) * cap
		best = maxf(best, cap)
	var v := sum
	if float(f["spare"]) > 0.0:
		v = v + float(f["spare"]) * (best - v)
	if float(f["floor"]) > 0.0:
		v = float(f["floor"]) + (1.0 - float(f["floor"])) * v
	for link in f["chain"]:
		v *= 1.0 - float(link[1]) * (1.0 - caps[int(link[0])])
	for n in f["needs"]:
		var cap := _fast_cap(b, n[0], n[2], n[3], n[4])
		v *= 1.0 - float(n[1]) * (1.0 - cap)
	return clampf(v, 0.0, 1.0)


## One part's capacity from its tissues (no nerve path).
static func _fast_cap(b: BodyProfile, pid: String, tids: PackedStringArray, tws: PackedFloat32Array, pieces: int) -> float:
	if b.missing.has(pid):
		return 0.0
	var td: Dictionary = b.tissue.get(pid, _NONE)
	var left := 1.0
	if pieces > 0:
		left = float(pieces - int(b.lost_count.get(pid, 0))) / float(pieces)
	if td.is_empty() and left >= 1.0:
		return 1.0
	var cap := 1.0
	for k in tids.size():
		var c := float(td.get(tids[k], 1.0)) * left
		cap *= 1.0 - tws[k] * (1.0 - c)
	return cap


## An activity's value from function values, quickly.
static func fast_activity(act: Dictionary, vals: Dictionary) -> float:
	var total := 0.0
	var sum := 0.0
	var worst := 1.0
	var top: float = act["top"]
	for u in act["uses"]:
		var v := float(vals[u[0]])
		var w := float(u[1])
		total += w
		sum += w * v
		worst = minf(worst, 1.0 - (1.0 - v) * w / top)
	for r in act["requires"]:
		if float(vals[r[0]]) < float(r[1]):
			return 0.0
	var strict: float = act["strict"]
	return clampf((1.0 - strict) * (sum / total) + strict * worst, 0.0, 1.0)


## One function's value, quickly (for the combat rules).
static func quick_function(b: BodyProfile, fid: String) -> float:
	return fast_value(b, b.anatomy().functions[fid]["fast"])


## The function id an activity means: "grip_power:main" -> "grip_power:right"
## for a right-handed person.
static func resolve_key(b: BodyProfile, key: String) -> String:
	return key.replace(":main", ":" + b.main_side()).replace(":off", ":" + b.off_side())


## One activity. Reasons are {"function", "amount"}.
static func activity_value(b: BodyProfile, aid: String, funcs: Dictionary, ready: Dictionary) -> Dictionary:
	var act: Dictionary = b.anatomy().activities[aid]
	var total := 0.0
	var sum := 0.0
	var worst := 1.0
	var raw := []
	var top := 0.0
	for key in act["uses"]:
		top = maxf(top, float(act["uses"][key]))
	for key in act["uses"]:
		var fid := resolve_key(b, key)
		var w := float(act["uses"][key])
		var v := float(funcs[fid]["value"])
		total += w
		sum += w * v
		# The weakest link counts as much as it matters: a weak off hand
		# spoils fine work less than a weak main hand.
		worst = minf(worst, 1.0 - (1.0 - v) * w / top)
		if v < 0.999:
			raw.append({"function": fid, "amount": w * (1.0 - v)})
	var strict := float(act.get("strict", 0.5))
	var value := (1.0 - strict) * (sum / total) + strict * worst
	var blocked := ""
	for key in act.get("requires", {}):
		var fid := resolve_key(b, key)
		if float(funcs[fid]["value"]) < float(act["requires"][key]):
			blocked = fid
			value = 0.0
	var raw_total := 0.0
	for r in raw:
		raw_total += float(r["amount"])
	var reasons := []
	for r in raw:
		var amt := float(r["amount"]) * (1.0 - value) / raw_total if raw_total > 0.0 else 0.0
		if amt >= 0.004 or r["function"] == blocked:
			reasons.append({"function": r["function"], "amount": amt})
	reasons.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["amount"]) > float(y["amount"]))
	return {"value": clampf(value, 0.0, 1.0), "today": clampf(value * float(ready["value"]), 0.0, 1.0),
			"reasons": reasons, "blocked": blocked}


## What is limited now, worst first: [{"key", "label", "value", "reason"}].
## Keys are function ids, or "act:<id>" for activities.
static func limitations(b: BodyProfile, result: Dictionary, below := 0.97) -> Array:
	var a := b.anatomy()
	var out := []
	for fid in a.function_order:
		var r: Dictionary = result["functions"][fid]
		if float(r["value"]) < below:
			out.append({"key": fid, "label": a.functions[fid]["label"], "value": float(r["value"]),
					"reason": r["reasons"][0] if not r["reasons"].is_empty() else {}})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["value"]) < float(y["value"]))
	return out


# ================================================================ text

## "lost right index finger", "right forearm: tendons at 40%"...
static func reason_text(b: BodyProfile, r: Dictionary) -> String:
	var a := b.anatomy()
	if r.has("function"):
		return a.functions[r["function"]]["label"]
	if r.is_empty() or r.get("part", "") == "":
		return ""
	var p: Dictionary = a.part(r["part"])
	match r["kind"]:
		"missing":
			var with: String = r.get("lost_with", r["part"])
			if with != r["part"] and a.has_part(with):
				return "%s lost (with the %s)" % [p["name"], a.part(with)["name"]]
			return "lost %s" % p["name"]
		"signal":
			return "weak nerve signal (%s: %s at %d%%)" % [p["name"], tissue_label(b, r["part"], r["tissue"]),
					roundi(100.0 * float(r["condition"]))]
		_:
			if r["tissue"] == "":
				return p["name"]
			var t := tissue_label(b, r["part"], r["tissue"])
			if int(p["count"]) > 0 and int(b.lost_count.get(r["part"], 0)) > 0:
				return "%s: %d of %d lost" % [p["name"], int(b.lost_count[r["part"]]), int(p["count"])]
			return "%s: %s at %d%%" % [p["name"], t, roundi(100.0 * float(r["condition"]))]


## What the part calls one of its tissues ("forearm tendons").
static func tissue_label(b: BodyProfile, pid: String, tissue_id: String) -> String:
	var p: Dictionary = b.anatomy().part(pid)
	if p["tissue_ids"].has(tissue_id):
		return p["tissues"][p["tissue_ids"][tissue_id]][2]
	return b.anatomy().tissues.get(tissue_id, {}).get("name", tissue_id)
