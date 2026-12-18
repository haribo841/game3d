class_name Healing
extends RefCounted
## The course of injuries over time (stage 2 of the full character model):
## a wound swells, may get infected and worse, then heals, fully or with
## something left for good (a scar, a stiff joint, a badly set bone, a numb
## finger, chronic pain). Care and rest change the course.
##
##   Healing.advance(body, 7.0)        # a week goes by
##
## The body's own `care` ("none", "basic", "healer") and `activity` ("rest",
## "light", "normal", "hard") decide how it goes. Every number is in
## data/healing_data.gd.
##
## How it works:
## - Each hurt tissue of each part that is still healing has a healing state
##   (BodyProfile.healing). It is made the first time time passes after the
##   injury, from the injury's record: a combat wound, an accident, a slider
##   on the character sheet, or damage nobody wrote down (a big battle).
## - The state's "base" climbs towards a "target" at the tissue's speed. The
##   target is how much of the damage comes back: it depends on the tissue,
##   how bad the injury was, and the best care it got.
## - What the body uses (BodyProfile.tissue) is the base minus the swelling,
##   so a twisted ankle is worse the morning after than right away.
## - An open wound (skin or a pierced gut) may get infected: then the part
##   stops healing and loses ground, fever rises, and it can spread to the
##   blood and kill. Care makes it rarer; a healer fights it.
## - Bleeding left over from a fight goes on for some hours; blood comes back
##   over days.
## - When a state reaches its target it is finished: the records are marked
##   healed (or "lasting" with what was left), a deep skin wound leaves a
##   scar, a joint or nerve that never healed fully leaves chronic pain.
##
## Everything is the same every time for the same body (the dice come from
## the body's seed and the time). Pass chance = false to leave the dice out
## (no infections or setbacks: the forecast on the sheet does that).

const STEP_HOURS := 6.0


## Lets `days` go by. Returns what happened worth telling: [[day, text], ...].
static func advance(b: BodyProfile, days: float, chance := true, step_hours := STEP_HOURS) -> Array:
	var notes := []
	if not b.alive or days <= 0.0:
		return notes
	take_in(b, notes)
	var end := b.day + days
	while b.day < end - 0.0001 and b.alive:
		if _settled(b):
			# Nothing left to heal: the rest of the time just passes.
			b.blood = 1.0
			b.pain = b.chronic_pain
			b.fever = 0.0
			b.fatigue = clampf(b.fatigue + float(HealingData.FATIGUE[maxi(0, HealingData.ACTIVITY.find(b.activity))])
					* (end - b.day), 0.0, 1.0)
			b.day = end
			break
		var hours := step_hours
		if b.bleeding + b.artery + b.inner > 0.0005:
			hours = 1.0          # bleeding: hour by hour
		hours = minf(hours, (end - b.day) * 24.0)
		_step(b, hours / 24.0, chance, notes)
	return notes


## Nothing healing, bleeding or missing (blood): time changes nothing.
static func _settled(b: BodyProfile) -> bool:
	return b.healing.is_empty() and b.bleeding + b.artery + b.inner <= 0.0 and b.blood >= 0.999 and b.fever <= 0.0


## Makes healing states for injuries that don't have one yet.
static func take_in(b: BodyProfile, notes := []) -> void:
	var an := b.anatomy()
	var covered := _accounted(b)
	# How much the new injuries took off each tissue: what it was before them
	# is as far as it can heal back (a badly set bone broken again).
	var fresh_loss := {}
	for e in b.history:
		for inj in e["injuries"]:
			if inj["status"] == "fresh" and inj["tissue"] != "":
				var key: String = inj["part"] + "|" + inj["tissue"]
				fresh_loss[key] = float(fresh_loss.get(key, 0.0)) + float(inj["severity"])
	for e in b.history:
		for inj in e["injuries"]:
			var pid: String = inj["part"]
			var t: String = inj["tissue"]
			if t == "" and inj.get("stump", false):
				# A lost part never comes back. The stump of a cut-off part is an
				# open wound on what it hung from.
				inj.erase("stump")
				inj["status"] = "permanent"
				var p: Dictionary = an.part(pid)
				var parent: String = p["parent"]
				if int(p["count"]) == 0 and parent != "" and not p["internal"] and not b.is_missing(parent) \
						and an.part(parent)["tissue_ids"].has("skin"):
					var was_skin := b.condition(parent, "skin")
					var c := minf(was_skin, 0.5)
					b.set_condition(parent, "skin", c)
					var stump := {"part": parent, "tissue": "skin", "kind": "stump", "severity": snappedf(1.0 - c, 0.01),
							"precision": inj["precision"], "status": "healing", "note": "",
							"side": an.part(parent)["side"]}
					e["injuries"].append(stump)
					_state_for(b, parent, "skin", stump, e, was_skin)
				continue
			if inj["status"] != "fresh":
				continue
			if t == "" or b.is_missing(pid):
				inj["status"] = "permanent"
				continue
			var key: String = pid + "|" + t
			_state_for(b, pid, t, inj, e, b.condition(pid, t) + float(fresh_loss.get(key, 0.0)))
			inj["status"] = "healing"
	# Damage nobody wrote down (big battles keep no history): one event for it.
	var unknown := []
	for pid in b.tissue:
		for t in b.tissue[pid]:
			var key: String = pid + "|" + t
			if not b.healing.has(key) and float(b.tissue[pid][t]) < float(covered.get(key, 1.0)) - 0.01:
				unknown.append([pid, t])
	if unknown.is_empty():
		return
	var was := b.keeps_history
	b.keeps_history = true
	var ev_id := b.begin_event("wounds from a big fight (only the body area is known)", "day %d" % floori(b.day))
	b.keeps_history = was
	var e := b.event(ev_id)
	for pair in unknown:
		var c := b.condition(pair[0], pair[1])
		var inj := {"part": pair[0], "tissue": pair[1], "kind": "wound", "severity": snappedf(1.0 - c, 0.01),
				"precision": "region", "status": "healing", "note": "", "side": an.part(pair[0])["side"]}
		e["injuries"].append(inj)
		_state_for(b, pair[0], pair[1], inj, e, float(covered.get(pair[0] + "|" + pair[1], 1.0)))


## What finished injuries left of each tissue ("part|tissue" -> the lowest
## condition they explain; records note it in "left" when they end). Damage
## below that is new.
static func _accounted(b: BodyProfile) -> Dictionary:
	var out := {}
	for e in b.history:
		for inj in e["injuries"]:
			if inj["tissue"] == "" or inj["status"] in ["fresh", "healing"] or not inj.has("left"):
				continue
			var key: String = inj["part"] + "|" + inj["tissue"]
			out[key] = minf(float(out.get(key, 1.0)), float(inj["left"]))
	return out


## Makes or updates the healing state of one tissue of one part. before: what
## the tissue was before this injury (it heals back that far at most).
static func _state_for(b: BodyProfile, pid: String, t: String, inj: Dictionary, e: Dictionary,
		before := 1.0) -> void:
	var key := pid + "|" + t
	var c := b.condition(pid, t)
	var kind: String = inj["kind"]
	var open := false
	if (t == "skin" or t == "mucosa") and not kind in HealingData.CLOSED_KINDS and 1.0 - c >= HealingData.OPEN_DAMAGE:
		open = true
	if t == "organ" and not kind in HealingData.CLOSED_KINDS and kind != "bruise" \
			and HealingData.INFECTION["organs"].has(b.anatomy().part(pid)["template"]):
		open = true
	var td: Dictionary = HealingData.TISSUES.get(t, HealingData.TISSUES["muscle"])
	var extra: Dictionary = inj.get("extra", {})
	if not b.healing.has(key):
		var cap := clampf(before, c, 1.0)
		b.healing[key] = {"part": pid, "tissue": t, "start": c, "base": c, "since": b.day, "cap": cap,
				"swell": float(td["swell"]) * (1.0 - c), "open": open, "infection": 0.0, "turned": false,
				"care": HealingData.CARE.find(b.care), "kind": kind, "event": int(e["id"]),
				"worsen": extra.get("worsen", []), "overuse": extra.get("overuse", false)}
		return
	# Hurt again while it was healing: start again from where it is now.
	var st: Dictionary = b.healing[key]
	var now := float(st["base"]) - swelling(st, b.day)
	var base := clampf(float(st["base"]) - maxf(0.0, now - c), 0.0, 1.0)
	st["base"] = base
	st["start"] = minf(float(st["start"]), base)
	st["since"] = b.day
	st["swell"] = maxf(swelling(st, b.day), float(td["swell"]) * (1.0 - c))
	st["open"] = bool(st["open"]) or open
	st["event"] = int(e["id"])


## How much swelling takes off a tissue now (0 = none).
static func swelling(st: Dictionary, day: float) -> float:
	var s := float(st["swell"])
	if s <= 0.0:
		return 0.0
	var t := day - float(st["since"])
	if t < HealingData.SWELL_PEAK_DAY:
		return s * (0.5 + 0.5 * t / HealingData.SWELL_PEAK_DAY)
	if t >= HealingData.SWELL_GONE_DAY:
		return 0.0
	return s * (1.0 - (t - HealingData.SWELL_PEAK_DAY) / (HealingData.SWELL_GONE_DAY - HealingData.SWELL_PEAK_DAY))


## Where a healing tissue will end up with the care it has had.
static func target_of(b: BodyProfile, st: Dictionary) -> float:
	var td: Dictionary = HealingData.TISSUES.get(st["tissue"], HealingData.TISSUES["muscle"])
	var start := float(st["start"])
	if start < HealingData.DESTROYED_BELOW and st["tissue"] in HealingData.NO_REGROW:
		return start
	var cap := float(st.get("cap", 1.0))
	var damage := maxf(0.0, cap - start)
	var row: Array = td["regain"][1 if damage >= float(td["severe"]) else 0]
	var care := int(st["care"])
	return clampf(start + damage * float(row[care]), 0.0, 1.0)


static func _step(b: BodyProfile, dt: float, chance: bool, notes: Array) -> void:
	var an := b.anatomy()
	var care := maxi(0, HealingData.CARE.find(b.care))
	var act := maxi(0, HealingData.ACTIVITY.find(b.activity))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([b.seed_value, roundi(b.day * 96.0)])
	var speed := float(HealingData.HEAL_SPEED[act]) * (0.5 + 0.5 * clampf(b.blood, 0.0, 1.0)) \
			* (1.0 - 0.5 * clampf(b.fever, 0.0, 1.0))
	if b.age > HealingData.AGE_SLOWS:
		speed *= maxf(0.5, 1.0 - 0.01 * (b.age - HealingData.AGE_SLOWS))
	var immunity := BodyFunctions.quick_function(b, "immunity")
	# Infections live on the open wound; the whole part stops healing.
	var infected := {}
	for key in b.healing:
		var st: Dictionary = b.healing[key]
		if float(st["infection"]) > 0.0:
			infected[st["part"]] = maxf(float(infected.get(st["part"], 0.0)), float(st["infection"]))
	var pain := b.chronic_pain
	var fever := 0.0
	var done := []
	for key in b.healing.keys():
		var st: Dictionary = b.healing[key]
		var pid: String = st["part"]
		var t: String = st["tissue"]
		if b.is_missing(pid):
			done.append(key)
			continue
		var td: Dictionary = HealingData.TISSUES.get(t, HealingData.TISSUES["muscle"])
		var since := b.day - float(st["since"])
		# The best care it has had counts (for a bone, only in the first days).
		if care > int(st["care"]) and (t != "bone" or since <= HealingData.SPLINT_DAYS):
			st["care"] = care
		var target := target_of(b, st)
		var base := float(st["base"])
		var worsen: Array = st["worsen"]
		if not worsen.is_empty() and since < float(worsen[0]):
			base -= float(worsen[1]) * dt
		elif st["overuse"] and act >= 2:
			base -= 0.01 * (act - 1) * dt
		elif infected.has(pid):
			base -= float(HealingData.INFECTION["loss"]) * float(infected[pid]) * dt
		elif base < target and float(td["days"]) > 0.0:
			base = minf(target, base + speed * dt / float(td["days"]))
		# Hard work on something not yet mended can tear it again.
		if chance and act == 3 and t in HealingData.LOAD_TISSUES and base < 0.8 \
				and rng.randf() < 1.0 - pow(1.0 - HealingData.SETBACK_CHANCE, dt):
			base -= HealingData.SETBACK_LOSS
			_note(b, st, notes, "gave way again under hard work")
		base = clampf(base, 0.0, 1.0)
		if base < float(st["start"]):
			st["start"] = base
		st["base"] = base
		# Infection.
		if st["open"]:
			var closes := HealingData.OPEN_BELOW if t != "organ" else 0.7
			if base >= closes and float(st["infection"]) <= 0.0:
				st["open"] = false
			elif chance and float(st["infection"]) <= 0.0:
				var risk: float = HealingData.INFECTION["wound"][care]
				if t == "organ":
					risk = float(HealingData.INFECTION["organs"].get(an.part(pid)["template"], 0.05)) \
							* float(HealingData.INFECTION["organ_care"][care])
				if rng.randf() < 1.0 - pow(1.0 - risk, dt):
					st["infection"] = 0.1
					_note(b, st, notes, "got infected")
		var inf := float(st["infection"])
		if inf > 0.0:
			var turns := float(HealingData.INFECTION["organ_turns" if t == "organ" else "turns"])
			if not st["turned"] and chance and rng.randf() < 1.0 - pow(1.0 - turns, dt):
				st["turned"] = true
			var grow: float = HealingData.INFECTION["organ_grow" if t == "organ" else "grow"][care]
			grow += 0.1 * (1.0 - immunity) - 0.05 * (b.toughness - 1.0)
			if st["turned"]:
				grow = minf(grow, -float(HealingData.INFECTION["heal"]))
			inf = clampf(inf + grow * dt, 0.0, 1.0)
			if inf <= 0.0:
				st["turned"] = false
				_note(b, st, notes, "the infection is gone")
			st["infection"] = inf
			fever = maxf(fever, inf)
			pain += float(HealingData.INFECTION["pain"]) * inf
		var sw := swelling(st, b.day)
		var now := clampf(base - sw, 0.0, 1.0)
		b.set_condition(pid, t, now)
		pain += (1.0 - now) * float(an.tissues[t]["pain"]) * HealingData.PAIN_PER_DAMAGE
		if base >= target - 0.0005 and since >= HealingData.SWELL_GONE_DAY and not st["open"] and inf <= 0.0 \
				and (worsen.is_empty() or since >= float(worsen[0])) and not (st["overuse"] and act >= 2):
			_finish(b, st, target, notes)
			done.append(key)
	for key in done:
		b.healing.erase(key)
	# Bleeding left over from a fight, and blood coming back.
	var hours := dt * 24.0
	if b.bleeding + b.artery + b.inner > 0.0:
		var lost := b.inner * hours
		if care >= 1:
			# Pressure, a bandage or a tourniquet stops the outside bleeding in minutes.
			lost += (b.bleeding + b.artery) * minf(hours, float(HealingData.BLEEDING["stop_hours"]))
			b.bleeding = 0.0
			b.artery = 0.0
		else:
			lost += (b.bleeding + b.artery) * hours
			b.bleeding *= pow(float(HealingData.BLEEDING["clot"]), hours)
		b.blood -= lost
		var keep: float = HealingData.BLEEDING["inner_hard"] if act == 3 else float(HealingData.BLEEDING["inner"][care])
		b.inner *= pow(keep, hours)
		for v in ["bleeding", "artery", "inner"]:
			if float(b.get(v)) < 0.0005:
				b.set(v, 0.0)
	else:
		b.blood = minf(1.0, b.blood + float(HealingData.BLEEDING["regrow"]) * dt * (1.2 if act == 0 else 1.0))
	b.pain = minf(pain, HealingData.PAIN_MAX)
	b.fever = fever
	b.fatigue = clampf(b.fatigue + (float(HealingData.FATIGUE[act]) + 0.3 * fever) * dt, 0.0, 1.0)
	b.day += dt
	# Death.
	if b.blood <= float(HealingData.BLEEDING["die"]):
		_die(b, "bled to death after the fight", notes)
	elif fever >= float(HealingData.INFECTION["blood"]) and chance \
			and rng.randf() < 1.0 - pow(1.0 - float(HealingData.INFECTION["death"][care]), dt):
		_die(b, "blood poisoning from an infected wound", notes)
	else:
		for fid in ["consciousness", "circulation", "breathing"]:
			if BodyFunctions.quick_function(b, fid) <= 0.1:
				_die(b, "%s failed" % an.functions[fid]["name"], notes)
				break


## A tissue reached its target: write how it ended.
static func _finish(b: BodyProfile, st: Dictionary, target: float, notes: Array) -> void:
	var t: String = st["tissue"]
	var pid: String = st["part"]
	var td: Dictionary = HealingData.TISSUES.get(t, HealingData.TISSUES["muscle"])
	var damage := 1.0 - float(st["start"])
	var outcome := ""
	var cap := float(st.get("cap", 1.0))
	if target < cap - HealingData.WHOLE_WITHIN:
		outcome = td["lasting"]
		b.chronic_pain += float(td.get("chronic", 0.0)) * (cap - target) * 10.0
	if t == "skin" and damage >= HealingData.SCAR_DAMAGE:
		b.add_scar(pid, "skin", snappedf(damage, 0.01), int(st["event"]))
		outcome = "scarred"
	_note(b, st, notes, "healed" + (" (%s)" % outcome if outcome != "" else ""))
	for e in b.history:
		for inj in e["injuries"]:
			if inj["part"] == pid and inj["tissue"] == t and inj["status"] == "healing":
				inj["status"] = "lasting" if outcome != "" and outcome != "scarred" else "healed"
				inj["left"] = snappedf(target, 0.001)
				if outcome != "":
					inj["outcome"] = outcome


static func _die(b: BodyProfile, cause: String, notes: Array) -> void:
	b.alive = false
	b.cause_of_death = cause
	notes.append([b.day, "died: " + cause])


## Writes a line in the course of the injury records, and in the notes.
static func _note(b: BodyProfile, st: Dictionary, notes: Array, text: String) -> void:
	var day := floori(b.day)
	for e in b.history:
		for inj in e["injuries"]:
			if inj["part"] == st["part"] and inj["tissue"] == st["tissue"] and inj["status"] in ["healing", "fresh"]:
				if not inj.has("course"):
					inj["course"] = []
				inj["course"].append([day, text])
	var label := BodyFunctions.tissue_label(b, st["part"], st["tissue"])
	notes.append([b.day, "%s, %s: %s" % [b.anatomy().part(st["part"])["name"], label, text]])


# ================================================================ accidents

## Something happens to them outside a fight (see HealingData.ACCIDENTS).
## side: which side for "any" accidents. Returns the event id.
static func accident(b: BodyProfile, accident_id: String, side := "") -> int:
	var acc: Dictionary = HealingData.ACCIDENTS[accident_id]
	var an := b.anatomy()
	var s := side
	match acc["side"]:
		"main":
			s = b.main_side()
		"off":
			s = b.off_side()
	if s == "":
		s = b.main_side()
	var other := "left" if s == "right" else "right"
	var was := b.keeps_history
	b.keeps_history = true
	var ev_id := b.begin_event(acc["name"], "day %d" % floori(b.day))
	b.keeps_history = was
	var bleed: Array = acc.get("bleed", [0.0, 0.0, 0.0])
	b.bleeding += float(bleed[0])
	b.artery += float(bleed[1])
	b.inner += float(bleed[2])
	for inj in acc["injuries"]:
		var template: String = inj[0]
		var side_here := s
		if template.begins_with("other:"):
			template = template.substr(6)
			side_here = other
		var pid := an.sided(template, side_here) if an.has_part(an.sided(template, side_here)) else template
		if not an.has_part(pid) or b.is_missing(pid):
			continue
		var c := minf(b.condition(pid, inj[1]), float(inj[2]))
		b.injure(pid, inj[1], c, inj[3], ev_id, "tissue")
		if inj.size() > 4:
			var rec: Dictionary = b.event(ev_id)["injuries"].back()
			rec["extra"] = inj[4]
	return ev_id


# ================================================================ reading it

## What the sheet says about one healing tissue: "healing: 40% now, mends to
## 93% in about 30 days", "infected!", "swollen". Empty if it isn't healing.
static func state_text(b: BodyProfile, pid: String, t: String) -> String:
	var st: Dictionary = b.healing.get(pid + "|" + t, {})
	if st.is_empty():
		return ""
	var target := target_of(b, st)
	var base := float(st["base"])
	var td: Dictionary = HealingData.TISSUES.get(t, HealingData.TISSUES["muscle"])
	var bits: Array[String] = []
	if float(st["infection"]) > 0.0:
		return "infected (%d%%): it gets worse, not better, until the infection is gone" % roundi(100.0 * float(st["infection"]))
	if swelling(st, b.day) > 0.01:
		bits.append("swollen")
	if st["open"] and float(st["infection"]) <= 0.0:
		bits.append("open")
	var days := 0.0
	if float(td["days"]) > 0.0 and target > base:
		days = (target - base) * float(td["days"]) / maxf(0.05, float(HealingData.HEAL_SPEED[maxi(0, HealingData.ACTIVITY.find(b.activity))]))
	var cap := float(st.get("cap", 1.0))
	var end := "%d%% (%s)" % [roundi(100.0 * target), td["lasting"]]
	if target >= cap - HealingData.WHOLE_WITHIN:
		end = "whole again" if cap >= 0.97 else "%d%%, as before" % roundi(100.0 * cap)
	if days >= 1.0:
		bits.append("mends to %s in about %d days" % [end, ceili(days)])
	elif target < cap - HealingData.WHOLE_WITHIN:
		bits.append("stays at %s" % end)
	return ", ".join(bits)


## How likely the open wounds are to get infected: "", "low", "some", "high".
static func infection_risk(body: BodyProfile) -> String:
	var b := body
	if _has_fresh(b):
		# Wounds that time hasn't touched yet: look at them on a copy.
		b = BodyProfile.from_dict(body.to_dict())
		take_in(b)
	var care := maxi(0, HealingData.CARE.find(b.care))
	var worst := 0.0
	for key in b.healing:
		var st: Dictionary = b.healing[key]
		if not st["open"] or float(st["infection"]) > 0.0:
			continue
		var risk: float = HealingData.INFECTION["wound"][care]
		if st["tissue"] == "organ":
			risk = float(HealingData.INFECTION["organs"].get(b.anatomy().part(st["part"])["template"], 0.05)) \
					* float(HealingData.INFECTION["organ_care"][care])
		worst = maxf(worst, risk)
	if worst <= 0.0:
		return ""
	if worst >= 0.1:
		return "high"
	if worst >= 0.03:
		return "some"
	return "low"


static func _has_fresh(b: BodyProfile) -> bool:
	for e in b.history:
		for inj in e["injuries"]:
			if inj["status"] == "fresh":
				return true
	return false


## A look ahead without the dice (no infections or setbacks): the same body
## after each of `days`, with what it can do then.
## [{"day", "alive", "result" (BodyFunctions.evaluate)}, ...]
static func forecast(b: BodyProfile, days: Array) -> Array:
	var copy := BodyProfile.from_dict(b.to_dict())
	var out := []
	var at := 0.0
	for d in days:
		advance(copy, float(d) - at, false, 24.0 if float(d) - at > 3.0 else STEP_HOURS)
		at = float(d)
		out.append({"day": d, "alive": copy.alive, "result": BodyFunctions.evaluate(copy)})
	return out
