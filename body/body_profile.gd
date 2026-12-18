class_name BodyProfile
extends RefCounted
## One person's own body, for life: who they are, how they are built, which
## hand they favour, and the state of every tissue of every body part, with
## the history of what happened to it. The body plan itself (which parts
## exist, what they are made of) comes from their species' Anatomy.
##
## Tissue condition goes from 1.0 (healthy) to 0.0 (destroyed). Only changed
## tissues are stored, so a healthy body is an empty dictionary.
##
## Every change to the body is written down as an injury inside an event (one
## fall or one blow can leave several injuries): when, what caused it, the
## part and side, the tissue, the kind and how bad, and how precisely it is
## known ("tissue" when watched up close, "region" when it came from a big
## battle off-screen, where only the body area is known).
##
## Every soldier has one (Soldier.body): the combat rules write their wounds
## here. Stage 1 only records injuries; how they heal, worsen or scar is
## stage 2.

const NAME_START := ["Al", "Bran", "Ced", "Dar", "Ed", "Fen", "Gar", "Hal", "Ing", "Jor", "Kel",
		"Lor", "Mar", "Nor", "Os", "Per", "Ran", "Sig", "Tor", "Ul", "Ves", "Wil", "Yr", "Ada", "Bet",
		"Cla", "Del", "Em", "Fre", "Gun", "Hil", "Ise", "Lin", "Mae", "Ro", "Sel", "Tam", "Wyn"]
const NAME_END := ["ric", "dan", "wyn", "mund", "ard", "da", "wen", "ric", "a", "helm", "in", "ia",
		"is", "ys", "eth", "ra", "na", "old", "ulf", "ine", "red", "ma"]

## Where the character sheet's Back button goes, and who it shows (set by the
## scene that opens the sheet, e.g. the duel). Empty = a random person, back
## to the menu.
static var to_show: Array = []
static var back_to := ""
static var back_data := {}       # what that scene wants back (the duel: its seed and fighters)

# Identity
var species := "human"
var name := ""
var age := 30
var seed_value := 0

# Build (1.0 = an average person) and what follows from it
var strength := 1.0
var agility := 1.0
var toughness := 1.0
var height_cm := 172.0
var mass_kg := 70.0
var dominant := "right"          # the favoured hand: "right" or "left"
var notes := {}                  # extra things the sheet shows: "role", "skills", "gear" (from a soldier)

# Body state
var tissue := {}                 # part id -> {tissue id: condition}; only changed tissues
var missing := {}                # part id -> the part whose loss took it (itself if lost directly)
var lost_count := {}             # part id -> how many of its pieces are gone (teeth)
var scars: Array = []            # [{part, tissue, size, event}]
var history: Array = []          # events, oldest first (see begin_event)
var alive := true
var cause_of_death := ""
var keeps_history := true        # false = injuries change the body but aren't written down (big battles)
var changed := {}                # parts changed since someone last looked (Soldier.caps clears it)
var nerves_hurt := false         # a nerve, the spinal cord or the brain was ever hurt (else signals are whole: a shortcut)

# How they are right now (stage 2 will change these over time)
var blood := 1.0                 # share of their blood they still have
var pain := 0.0                  # same scale as the combat rules (100 x toughness = faints)
var fatigue := 0.0               # 0 = rested, 1 = exhausted
var fever := 0.0                 # 0 = none, 1 = burning up

# The course of injuries over time (stage 2, see body/healing.gd)
var day := 0.0                   # days gone by in this person's story (Healing.advance moves it on)
var care := "none"               # how their wounds are looked after: "none", "basic", "healer"
var activity := "rest"           # what they do while healing: "rest", "light", "normal", "hard"
var healing := {}                # "part|tissue" -> healing state of a tissue still healing
var bleeding := 0.0              # bleeding left from a fight, share of blood per hour (clots)
var artery := 0.0                # ...from an open artery or a stump (stops only with care)
var inner := 0.0                 # ...inside, from a wounded organ (slows down by itself)
var chronic_pain := 0.0          # pain that stays for good from old injuries

var _next_event := 1
var _anatomy: Anatomy = null


func anatomy() -> Anatomy:
	if _anatomy == null or _anatomy.species != species:
		_anatomy = Anatomy.of(species)
	return _anatomy


# ================================================================ reading the body

## How healthy one tissue of one part is (0..1). Lost parts are 0.
func condition(part_id: String, tissue_id: String) -> float:
	if missing.has(part_id):
		return 0.0
	return float(tissue.get(part_id, {}).get(tissue_id, 1.0))


## Condition for doing work: also counts lost pieces (8 of 16 teeth = half).
func working(part_id: String, tissue_id: String) -> float:
	var c := condition(part_id, tissue_id)
	var p: Dictionary = anatomy().part(part_id)
	if int(p["count"]) > 0:
		c *= float(int(p["count"]) - int(lost_count.get(part_id, 0))) / float(p["count"])
	return c


func is_missing(part_id: String) -> bool:
	return missing.has(part_id)


## One number for a whole part (for the colours of the body map): the average
## of its tissues by thickness, pulled down by the worst one.
func part_health(part_id: String) -> float:
	if missing.has(part_id):
		return 0.0
	var p: Dictionary = anatomy().part(part_id)
	var total := 0.0
	var sum := 0.0
	var worst := 1.0
	for layer in p["tissues"]:
		var c := working(part_id, layer[0])
		total += float(layer[1])
		sum += float(layer[1]) * c
		worst = minf(worst, c)
	if total <= 0.0:
		return 1.0
	return 0.5 * sum / total + 0.5 * worst


## Health of only some tissues of a part (e.g. the skeleton: bone, joints).
func part_health_of(part_id: String, tissue_ids: Array) -> float:
	if missing.has(part_id):
		return 0.0
	var worst := 1.0
	var found := false
	for t in tissue_ids:
		if anatomy().part(part_id)["tissue_ids"].has(t):
			worst = minf(worst, working(part_id, t))
			found = true
	return worst if found else -1.0


## Does the brain's signal reach this part, and how well (0..1)? The weakest
## nerve, spinal cord or brain on the way counts, including its own.
func control(part_id: String) -> float:
	if missing.has(part_id):
		return 0.0
	var a := anatomy()
	var c := 1.0
	var own := a.signal_tissue(part_id)
	if own != "":
		c = condition(part_id, own)
	for pid in a.nerve_path(part_id):
		var t := a.signal_tissue(pid)
		if t == "":
			continue
		c = minf(c, condition(pid, t))
	return c


## The part on the way to the brain that weakens the signal most ("" = none).
func control_blocker(part_id: String) -> String:
	var a := anatomy()
	var worst := 1.0
	var who := ""
	for pid in a.nerve_path(part_id):
		var t := a.signal_tissue(pid)
		if t == "":
			continue
		var c := condition(pid, t)
		if c < worst - 0.001:
			worst = c
			who = pid
	return who


func main_side() -> String:
	return dominant


func off_side() -> String:
	return "left" if dominant == "right" else "right"


## Readiness right now: pain, tiredness, fever and blood loss lower what the
## body can do today. {"value": 0..1, "pain": f, "fatigue": f, "fever": f, "blood": f}
func readiness() -> Dictionary:
	var f_pain := 1.0 - clampf(pain / (160.0 * toughness), 0.0, 0.7)
	var f_fatigue := 1.0 - 0.45 * clampf(fatigue, 0.0, 1.0)
	var f_fever := 1.0 - 0.5 * clampf(fever, 0.0, 1.0)
	var f_blood := clampf(0.15 + (blood - 0.35) / (0.9 - 0.35) * 0.85, 0.0, 1.0)
	if blood <= 0.35:
		f_blood = 0.0
	var v := f_pain * f_fatigue * f_fever * f_blood
	if not alive:
		v = 0.0
	return {"value": v, "pain": f_pain, "fatigue": f_fatigue, "fever": f_fever, "blood": f_blood}


# ================================================================ changing the body

## Starts a new event (a fight, a fall, a test in the sheet). Returns its id;
## pass it to injure() and lose_part() so its injuries stay together.
func begin_event(cause: String, when: String, on_day := -1) -> int:
	if not keeps_history:
		return -1
	var id := _next_event
	_next_event += 1
	history.append({"id": id, "day": on_day if on_day >= 0 else floori(day), "when": when, "cause": cause,
			"injuries": []})
	return id


func event(event_id: int) -> Dictionary:
	for e in history:
		if int(e["id"]) == event_id:
			return e
	return {}


## Sets one tissue of one part to a new condition and writes it down.
##   kind       what happened ("cut", "fracture", "bruise", "torn"...)
##   precision  "tissue" (known exactly), "part" or "region" (big battle)
func injure(part_id: String, tissue_id: String, new_condition: float, kind: String, event_id: int,
		precision := "tissue", note := "") -> void:
	if missing.has(part_id):
		return
	var before := condition(part_id, tissue_id)
	_store(part_id, tissue_id, new_condition)
	_record(event_id, {"part": part_id, "tissue": tissue_id, "kind": kind,
			"severity": snappedf(clampf(before - new_condition, 0.0, 1.0), 0.01), "precision": precision,
			"status": "fresh", "note": note})


## Changes a tissue without writing anything down (the sheet's sliders keep
## one record per tissue and update it).
func set_condition(part_id: String, tissue_id: String, value: float) -> void:
	_store(part_id, tissue_id, value)


func _store(part_id: String, tissue_id: String, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	changed[part_id] = true
	if value >= 0.999:
		if tissue.has(part_id):
			tissue[part_id].erase(tissue_id)
			if tissue[part_id].is_empty():
				tissue.erase(part_id)
		return
	if not tissue.has(part_id):
		tissue[part_id] = {}
	tissue[part_id][tissue_id] = snappedf(value, 0.001)
	if not nerves_hurt and anatomy().tissues.get(tissue_id, {}).get("nerve_path", false):
		nerves_hurt = true


## The part is cut off or torn away, with everything that hangs from it.
func lose_part(part_id: String, event_id: int, precision := "part", kind := "lost", note := "") -> void:
	if missing.has(part_id):
		return
	missing[part_id] = part_id
	changed[part_id] = true
	for d in anatomy().descendants(part_id):
		if not missing.has(d):
			missing[d] = part_id
			changed[d] = true
	_record(event_id, {"part": part_id, "tissue": "", "kind": kind, "severity": 1.0,
			"precision": precision, "status": "permanent", "note": note, "stump": true})


## Loses some of the pieces of a part made of many (teeth).
func lose_pieces(part_id: String, n: int, event_id: int, precision := "part", note := "") -> void:
	var p: Dictionary = anatomy().part(part_id)
	if int(p["count"]) <= 0 or missing.has(part_id):
		return
	var had := int(lost_count.get(part_id, 0))
	var now := mini(int(p["count"]), had + n)
	if now == had:
		return
	lost_count[part_id] = now
	changed[part_id] = true
	_record(event_id, {"part": part_id, "tissue": "", "kind": "lost %d" % (now - had),
			"severity": float(now - had) / float(p["count"]), "precision": precision,
			"status": "permanent", "note": note})


func add_scar(part_id: String, tissue_id: String, size: float, event_id: int) -> void:
	scars.append({"part": part_id, "tissue": tissue_id, "size": size, "event": event_id})


## Makes a part whole again, with everything that hangs from it (the
## character sheet's Heal button, at once; see body/healing.gd for real healing). What was written
## down about it stays in the history, marked healed.
func restore_part(part_id: String) -> void:
	var redo: Array[String] = [part_id]
	redo.append_array(anatomy().descendants(part_id))
	var lost_with: String = missing.get(part_id, "")
	for pid in missing.keys():
		if missing[pid] == part_id or (lost_with != "" and missing[pid] == lost_with):
			redo.append(pid)
	for pid in redo:
		for t in anatomy().part(pid)["tissue_ids"]:
			healing.erase(pid + "|" + t)
		if missing.has(pid) and (missing[pid] == pid or missing[pid] == part_id or missing[pid] == lost_with
				or redo.has(missing[pid])):
			missing.erase(pid)
		tissue.erase(pid)
		lost_count.erase(pid)
		changed[pid] = true
	for e in history:
		for inj in e["injuries"]:
			if redo.has(inj["part"]) and inj["status"] != "healed":
				inj["status"] = "healed"
			if redo.has(inj["part"]):
				inj["left"] = 1.0


func _record(event_id: int, injury: Dictionary) -> void:
	if not keeps_history:
		return
	var e := event(event_id)
	if e.is_empty():
		e = event(begin_event("unknown", ""))
	var p: Dictionary = anatomy().part(injury["part"])
	injury["side"] = p["side"]
	e["injuries"].append(injury)


## The injuries written down for a part (and the losses of the parts it hung
## from), newest first: [[event, injury], ...]
func injuries_of(part_id: String) -> Array:
	var out := []
	var lost_with: String = missing.get(part_id, "")
	for i in range(history.size() - 1, -1, -1):
		var e: Dictionary = history[i]
		for inj in e["injuries"]:
			if inj["part"] == part_id or (lost_with != "" and inj["part"] == lost_with and inj["tissue"] == ""):
				out.append([e, inj])
	return out


# ================================================================ making people

## A new person, the same every time for the same seed: name, age, build,
## height and weight, which hand they favour, and maybe an old injury or two.
static func random(seed_number: int, species_id := "human") -> BodyProfile:
	var b := BodyProfile.new()
	b.species = species_id
	b.seed_value = seed_number
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_number * 92821 + 7
	b.name = NAME_START[rng.randi_range(0, NAME_START.size() - 1)] + NAME_END[rng.randi_range(0, NAME_END.size() - 1)]
	b.age = rng.randi_range(16, 58)
	b.strength = snappedf(clampf(rng.randfn(1.0, 0.12), 0.7, 1.45), 0.01)
	b.agility = snappedf(clampf(rng.randfn(1.0, 0.12), 0.7, 1.45), 0.01)
	b.toughness = snappedf(clampf(rng.randfn(1.0, 0.12), 0.7, 1.45), 0.01)
	b.dominant = "left" if rng.randf() < 0.11 else "right"
	b._size_from_build(rng)
	b._roll_past(rng)
	return b


## A copy of a soldier's body (to show or try things on in the character
## sheet): who they are, and every wound the fight gave them, as precisely as
## the fight knew it (exact tissues near the camera, body areas off-screen).
static func from_soldier(s: Soldier) -> BodyProfile:
	var b := BodyProfile.from_dict(s.body.to_dict())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.name) ^ (s.id * 7919)
	b.seed_value = rng.seed
	b.name = s.name
	b.age = rng.randi_range(17, 45)
	b.strength = s.strength
	b.agility = s.agility
	b.toughness = s.toughness
	b._size_from_build(rng)
	b.take_fight_state(s)
	b.keeps_history = true       # the copy is a person now: what happens next is written down
	var skills := []
	for sk in s.skills:
		skills.append([sk, int(s.skills[sk]), snappedf(s.effective_skill(sk), 0.1)])
	# Gear with its quality and wear ("fine steel breastplate: plate damaged (chest 52%)").
	var gear: Array[String] = [Soldier.long_text("weapon", s.weapon) if not s.weapon.is_empty() else "bare hands"]
	if not s.shield.is_empty():
		gear.append(Soldier.long_text("shield", s.shield))
	for piece in s.armor:
		gear.append(Soldier.long_text("armour", piece))
	b.notes = {"role": "%s, %s side" % [s.unit_name, s.side_name()], "skills": skills, "gear": gear,
			"dropped": Array(s.dropped)}
	return b


## How a fight left them: blood, pain, alive or not, and the bleeding that
## goes on after it (per hour): small cuts clot, an open artery or a stump
## needs care, a wounded organ bleeds inside (see data/healing_data.gd).
func take_fight_state(s: Soldier) -> void:
	blood = clampf(s.blood / s.max_blood, 0.0, 1.0)
	pain = s.pain
	alive = s.alive
	cause_of_death = s.cause_of_death
	var inside := 0.0
	for e in history:
		for inj in e["injuries"]:
			var p: Dictionary = anatomy().part(inj["part"])
			if float(p["organ_bleed"]) > 0.0 and inj["tissue"] == "organ" and inj["status"] == "fresh":
				inside += float(p["organ_bleed"]) * float(inj["severity"])
	inside = minf(inside, s.artery_bleed)
	var outside := maxf(0.0, s.artery_bleed - inside)
	var small := 0.0 if outside >= float(HealingData.FROM_FIGHT["big_artery"]) else outside
	bleeding = s.bleed_rate * float(HealingData.FROM_FIGHT["bleed"]) + small * float(HealingData.FROM_FIGHT["small"]) \
			if s.alive else 0.0
	artery = (outside - small) * float(HealingData.FROM_FIGHT["artery"]) if s.alive else 0.0
	inner = inside * float(HealingData.FROM_FIGHT["inner"]) if s.alive else 0.0


func _size_from_build(rng: RandomNumberGenerator) -> void:
	var shape := FighterLook.shape_of(strength, agility, toughness)
	height_cm = roundf(clampf(rng.randfn(172.0, 7.0) * float(shape["height"]), 148.0, 205.0))
	var bulk := (float(shape["shoulders"]) + float(shape["chest"]) + float(shape["waist"])
			+ float(shape["arms"]) + float(shape["legs"])) / 5.0
	var bmi := 22.5 * pow(bulk, 1.6) * rng.randf_range(0.93, 1.07)
	mass_kg = roundf(bmi * pow(height_cm / 100.0, 2.0))


## A few old injuries from before the story starts, all healed.
func _roll_past(rng: RandomNumberGenerator) -> void:
	var a := anatomy()
	var years := func() -> int: return rng.randi_range(1, maxi(1, age - 12))
	if rng.randf() < 0.35 + 0.01 * age:
		var n := rng.randi_range(1, 4)
		var ev := begin_event("lost teeth (bad teeth, a fight)", "%d years ago" % years.call())
		lose_pieces("teeth_upper" if rng.randf() < 0.5 else "teeth_lower", n, ev, "part")
		_heal_event(ev)
	if rng.randf() < 0.10:
		var ev := begin_event("broke their nose in a brawl", "%d years ago" % years.call())
		injure("nose", "bone", 0.9, "badly set fracture", ev, "tissue")
		injure("nose", "cartilage", 0.85, "bent", ev, "tissue")
		_heal_event(ev)
	if rng.randf() < 0.08:
		var side := "left" if rng.randf() < 0.5 else "right"
		var ev := begin_event("fell from a ladder", "%d years ago" % years.call())
		injure(a.sided("forearm", side), "bone", 0.92, "healed fracture", ev, "tissue")
		_heal_event(ev)
	if rng.randf() < 0.07:
		var side := "left" if rng.randf() < 0.5 else "right"
		var ev := begin_event("twisted a knee", "%d years ago" % years.call())
		injure(a.sided("knee", side), "ligament", 0.75, "torn ligament, healed loose", ev, "tissue")
		_heal_event(ev)
	if rng.randf() < 0.06:
		var side := "left" if rng.randf() < 0.5 else "right"
		var ev := begin_event("an accident at work", "%d years ago" % years.call())
		var finger: String = ["finger_little", "finger_ring", "finger_middle"][rng.randi_range(0, 2)]
		if rng.randf() < 0.4:
			lose_part(a.sided(finger, side), ev, "part", "cut off")
		else:
			injure(a.sided(finger, side), "tendon", 0.6, "torn tendon, healed stiff", ev, "tissue")
			add_scar(a.sided(finger, side), "skin", 0.3, ev)
		_heal_event(ev)
	if rng.randf() < 0.06:
		var side := "left" if rng.randf() < 0.5 else "right"
		var ev := begin_event("weak eye since childhood", "always")
		injure(a.sided("eye", side), "eye", 0.6, "short-sighted", ev, "tissue")
		_heal_event(ev)
	if rng.randf() < 0.2:
		var where: String = ["forearm", "upper_arm", "shin", "thigh", "hand"][rng.randi_range(0, 4)]
		var side := "left" if rng.randf() < 0.5 else "right"
		var ev := begin_event("an old cut", "%d years ago" % years.call())
		var pid := a.sided(where, side)
		injure(pid, "skin", 0.9, "cut, healed", ev, "tissue")
		add_scar(pid, "skin", rng.randf_range(0.2, 0.6), ev)
		_heal_event(ev)


func _heal_event(event_id: int) -> void:
	for inj in event(event_id)["injuries"]:
		inj.erase("stump")
		if inj["status"] == "fresh":
			inj["status"] = "healed"
		if inj["tissue"] != "":
			inj["left"] = condition(inj["part"], inj["tissue"])   # what it healed to


# ================================================================ saving

func to_dict() -> Dictionary:
	return {
		"species": species, "name": name, "age": age, "seed": seed_value,
		"strength": strength, "agility": agility, "toughness": toughness,
		"height_cm": height_cm, "mass_kg": mass_kg, "dominant": dominant,
		"tissue": tissue.duplicate(true), "missing": missing.duplicate(), "lost_count": lost_count.duplicate(),
		"scars": scars.duplicate(true), "history": history.duplicate(true),
		"alive": alive, "cause_of_death": cause_of_death, "keeps_history": keeps_history,
		"blood": blood, "pain": pain, "fatigue": fatigue, "fever": fever,
		"next_event": _next_event, "notes": notes.duplicate(true),
		"day": day, "care": care, "activity": activity, "healing": healing.duplicate(true),
		"bleeding": bleeding, "artery": artery, "inner": inner, "chronic_pain": chronic_pain,
	}


static func from_dict(d: Dictionary) -> BodyProfile:
	var b := BodyProfile.new()
	b.species = d.get("species", "human")
	b.name = d.get("name", "")
	b.age = int(d.get("age", 30))
	b.seed_value = int(d.get("seed", 0))
	b.strength = float(d.get("strength", 1.0))
	b.agility = float(d.get("agility", 1.0))
	b.toughness = float(d.get("toughness", 1.0))
	b.height_cm = float(d.get("height_cm", 172.0))
	b.mass_kg = float(d.get("mass_kg", 70.0))
	b.dominant = d.get("dominant", "right")
	b.tissue = d.get("tissue", {}).duplicate(true)
	b.missing = d.get("missing", {}).duplicate()
	b.lost_count = d.get("lost_count", {}).duplicate()
	b.scars = d.get("scars", []).duplicate(true)
	b.history = d.get("history", []).duplicate(true)
	b.alive = d.get("alive", true)
	b.cause_of_death = d.get("cause_of_death", "")
	b.keeps_history = d.get("keeps_history", true)
	b.blood = float(d.get("blood", 1.0))
	b.pain = float(d.get("pain", 0.0))
	b.fatigue = float(d.get("fatigue", 0.0))
	b.fever = float(d.get("fever", 0.0))
	b._next_event = int(d.get("next_event", b.history.size() + 1))
	b.notes = d.get("notes", {}).duplicate(true)
	b.day = float(d.get("day", 0.0))
	b.care = d.get("care", "none")
	b.activity = d.get("activity", "rest")
	b.healing = d.get("healing", {}).duplicate(true)
	for key in b.healing:
		b.healing[key]["care"] = int(b.healing[key]["care"])
		b.healing[key]["event"] = int(b.healing[key]["event"])
	b.bleeding = float(d.get("bleeding", 0.0))
	b.artery = float(d.get("artery", 0.0))
	b.inner = float(d.get("inner", 0.0))
	b.chronic_pain = float(d.get("chronic_pain", 0.0))
	for pid in b.tissue:
		for t in b.tissue[pid]:
			if b.anatomy().tissues.get(t, {}).get("nerve_path", false):
				b.nerves_hurt = true
	# JSON turns every number into a float: put the whole numbers back.
	for pid in b.lost_count:
		b.lost_count[pid] = int(b.lost_count[pid])
	for e in b.history:
		e["id"] = int(e["id"])
		e["day"] = int(e.get("day", 0))
	for sc in b.scars:
		sc["event"] = int(sc["event"])
	return b


# ================================================================ text

func hand_text() -> String:
	return "%s-handed" % dominant


func build_text() -> String:
	var bits: Array[String] = []
	for pair in [[strength, "very strong", "strong", "weak"], [agility, "very quick", "quick", "clumsy"],
			[toughness, "very tough", "tough", "frail"]]:
		var v: float = pair[0]
		if v >= 1.25:
			bits.append(pair[1])
		elif v >= 1.1:
			bits.append(pair[2])
		elif v <= 0.88:
			bits.append(pair[3])
	return ", ".join(bits) if not bits.is_empty() else "average build"
