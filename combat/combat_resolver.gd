class_name CombatResolver
extends RefCounted
## Decides what happens when one soldier attacks another.
##
##   detailed = true   full body simulation: defence rolls, armour, tissue
##                     layers, organs, severing. Used for fights near the camera.
##   detailed = false  one roll on QuickTables. Used for off-screen fights.
##
## Both write into the same Soldier body state, so the two kinds of fight can
## be mixed freely in one battle.

# Tuning knobs. Change them and press "Tuning report" to see the effect.
const BASE_FORCE := 22.0             # overall strength of every blow
const TWO_HAND_BONUS := 1.15         # two-handed weapons hit harder
const PIERCE_FACTOR := 0.55          # a point needs less force per layer of flesh than an edge
const BONE_PIERCE_FACTOR := 1.0      # ...but bone stops points just as well as edges
const BRUISE_MIN := 5.0              # blunt force below this leaves no bruise worth mentioning
const BLUNT_SOFT_ABSORB := 0.4       # each unit of skin/fat/muscle soaks this much blunt force
const FRACTURE_PER_BONE := 4.0       # blunt force per unit of bone thickness to break it
const SHATTER_MULT := 1.75           # force x this = bone shatters instead of cracking
const STOPPED_TO_BLUNT := 0.3        # a cut stopped by armour still lands as a thump
const ARTERY_BLEED := 2.0            # blood per tick from an opened artery
const ARTERY_CHANCE := 0.4           # chance a cut through the muscle at an artery opens it
const STUMP_BLEED := 2.0             # blood per tick from a severed limb
const KNOCKOUT_TICKS := Vector2i(10, 40)

var rng: RandomNumberGenerator
var tick := 0
var events: Array[CombatEvent] = []
var record_quick := false            # keep off-screen events too (costs memory in big battles)
var stats := {}
var calibration = null               # set to an Array to collect samples for Tuning.calibrate()


func _init(random: RandomNumberGenerator) -> void:
	rng = random
	reset_stats()


func reset_stats() -> void:
	stats = {
		"attacks": 0, "hits": 0, "deflected": 0, "severed": 0, "decapitations": 0,
		"knockouts": 0, "deaths": {}, "quick": {},
	}


# =================================================================== attacks

func resolve_attack(att: Soldier, def: Soldier, detailed: bool) -> void:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.ATTACK
	ev.tick = tick
	ev.attacker = att
	ev.defender = def
	ev.detailed = detailed
	ev.finishing = not def.is_active()
	var choice := _choose_attack(att, def)
	ev.attack = choice["attack"]
	ev.weapon_text = choice["text"]
	stats["attacks"] += 1
	_record(ev)   # recorded first, so its consequences come after it in the log

	if detailed:
		var sample := calibration != null and def.is_active()
		var margin := quick_margin(att, def, choice) if sample else 0.0
		var before := [def.alive, def.conscious, def.pain, def.bleed_rate, def.artery_bleed]
		ev.outcome = _roll_defense(att, def, choice["skill"])
		if ev.outcome == "block":
			ev.detail = def.shield_text()
		if ev.outcome == "hit":
			def.last_attacker = att
			_detailed_hit(att, def, choice, ev)
		if sample and ev.outcome == "hit":
			calibration.append([margin, classify(ev, before[0], before[1], def),
					def.pain - before[2], def.bleed_rate - before[3], def.artery_bleed - before[4],
					choice["attack"]["type"]])
	else:
		_quick_hit(att, def, choice, ev)
	_after_hit(def, ev)


func _choose_attack(att: Soldier, def: Soldier) -> Dictionary:
	var result := {}
	var options: Array = []
	if att.can_use_weapon():
		var wd: Dictionary = att.weapon_def()
		result["weapon_def"] = wd
		result["material"] = MaterialData.MATERIALS[att.weapon["material"]]
		result["skill"] = wd["skill"]
		result["text"] = att.weapon_text()
		options = wd["attacks"]
	else:
		result["weapon_def"] = WeaponData.FISTS
		result["material"] = WeaponData.FLESH
		result["skill"] = "unarmed"
		options = _unarmed_options(att)

	# Skilled fighters switch to thrusts and blunt blows against metal armour.
	var skill := att.effective_skill(result["skill"])
	var heavy := def.has_metal_torso()
	var weights: Array[float] = []
	for a in options:
		var w := float(a["chance"])
		if heavy and skill >= 3.0 and a["type"] != "edge":
			w *= 1.0 + 0.3 * skill
		weights.append(w)
	var attack: Dictionary = options[pick_weighted(weights)]
	result["attack"] = attack
	if result["skill"] == "unarmed":
		result["text"] = attack.get("with_text", "")
	return result


func _unarmed_options(att: Soldier) -> Array:
	var opts: Array = []
	for side_word in ["right", "left"]:
		if att.arm_works(side_word):
			opts.append({"verb": "punches", "noun": "punch", "type": "blunt", "power": 0.35,
					"chance": 30, "with_text": "the %s fist" % side_word})
	if att.legs_work() and not att.prone:
		opts.append({"verb": "kicks", "noun": "kick", "type": "blunt", "power": 0.5,
				"chance": 25, "with_text": "a foot"})
	opts.append({"verb": "bites", "noun": "bite", "type": "pierce", "power": 0.2,
			"chance": 10, "with_text": ""})
	return opts


func _roll_defense(att: Soldier, def: Soldier, skill_name: String) -> String:
	var a := att.effective_skill(skill_name)
	if rng.randf() < clampf(0.15 - 0.01 * a, 0.03, 0.25):
		return "miss"
	if not def.is_active():
		return "hit"
	var down_mult := 0.4 if def.prone else 1.0
	if def.can_use_shield():
		var sd: Dictionary = ArmorData.SHIELDS[def.shield["id"]]
		var p_block := (0.15 + 0.04 * def.effective_skill("shield") + float(sd["block"]) - 0.02 * a) * down_mult
		if rng.randf() < clampf(p_block, 0.05, 0.7):
			return "block"
	if def.can_use_weapon():
		var p_parry := (0.10 + 0.035 * def.effective_skill(def.weapon_skill()) - 0.02 * a) * down_mult
		if rng.randf() < clampf(p_parry, 0.03, 0.5):
			return "parry"
	var p_dodge := 0.08 + 0.035 * def.effective_skill("dodge") + 0.2 * (def.agility - 1.0)
	p_dodge -= def.armor_dodge_penalty() + 0.02 * a
	if def.prone:
		p_dodge *= 0.25
	if rng.randf() < clampf(p_dodge, 0.02, 0.5):
		return "dodge"
	return "hit"


# ============================================================ detailed hits

func _detailed_hit(att: Soldier, def: Soldier, choice: Dictionary, ev: CombatEvent) -> void:
	stats["hits"] += 1
	var a_type: String = choice["attack"]["type"]

	# 1. Where does it land?
	var pick := _choose_part(att, def, choice["skill"])
	ev.part = pick["part"]
	ev.aimed = pick["aimed"]

	# 2. How hard is the blow?
	var force := blow_force(att, choice, true)
	ev.force = force

	# 3. Armour, outermost piece first.
	var after_armor := _apply_armor(def, ev.part, a_type, force, ev.aimed, ev)
	ev.body_type = after_armor["type"]

	# 4. Flesh, bone and organs.
	_apply_body(def, ev.part, after_armor["type"], after_armor["force"], ev)


## Force of a blow before armour. With dice = false it gives the average blow,
## which the quick tables use.
func blow_force(att: Soldier, choice: Dictionary, dice: bool) -> float:
	var attack: Dictionary = choice["attack"]
	var wd: Dictionary = choice["weapon_def"]
	var mat: Dictionary = choice["material"]
	var force := BASE_FORCE * att.strength * sqrt(float(wd["weight"])) * float(attack["power"])
	force *= 0.85 + 0.045 * att.effective_skill(choice["skill"])
	if wd["two_handed"]:
		force *= TWO_HAND_BONUS
	if dice:
		force *= rng.randf_range(0.75, 1.25)
	if attack["type"] == "blunt":
		force *= float(mat["blunt"])
	else:
		force *= float(mat["edge"])
	return maxf(force, 0.5)


func _choose_part(att: Soldier, def: Soldier, skill_name: String) -> Dictionary:
	var part_id := roll_part(def)
	var aimed := false
	# Skilled fighters sometimes aim: they pick the less protected of two spots,
	# and armour gaps are easier for them to find.
	if rng.randf() < 0.04 * maxf(att.effective_skill(skill_name), 0.0):
		var other := roll_part(def)
		if _protection(def, other) < _protection(def, part_id):
			part_id = other
		aimed = true
	return {"part": part_id, "aimed": aimed}


func roll_part(def: Soldier, severable_only := false) -> String:
	var ids: Array[String] = []
	var weights: Array[float] = []
	for pid in def.parts:
		if def.parts[pid]["severed"]:
			continue
		var bp: Dictionary = BodyData.part(pid)
		if severable_only and (not bp.get("severable", false) or bp["template"] in ["neck", "lower_body"]):
			continue
		var w := float(bp["hit_weight"])
		if def.prone and bp["template"] in ["head", "neck", "upper_body"]:
			w *= 1.5   # someone on the ground is easier to hit in the head and body
		ids.append(pid)
		weights.append(w)
	if ids.is_empty():
		return ""
	return ids[pick_weighted(weights)]


func _protection(def: Soldier, part_id: String) -> float:
	var template: String = BodyData.part(part_id)["template"]
	var total := 0.0
	for piece in def.armor:
		var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
		var coverage: float = ad["covers"].get(template, 0.0)
		total += coverage * float(ad["cut"])
	return total


func _apply_armor(def: Soldier, part_id: String, a_type: String, force: float, aimed: bool, ev: CombatEvent) -> Dictionary:
	var template: String = BodyData.part(part_id)["template"]
	for piece in def.armor:
		var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
		var coverage: float = ad["covers"].get(template, 0.0)
		if coverage <= 0.0:
			continue
		var covered := rng.randf() < coverage
		if covered and aimed:
			covered = rng.randf() < coverage
		var step := {"name": def.armor_text(piece), "metal": ad["metal"], "result": ""}
		ev.armor_steps.append(step)
		if not covered:
			step["result"] = "gap"
			continue
		var mult := 1.0
		if ad["metal"]:
			mult = float(MaterialData.MATERIALS[piece["material"]]["armor"])
		if a_type == "blunt":
			force *= 1.0 - float(ad["blunt_absorb"])
			step["result"] = "absorbed"
			continue
		var resist: float = (float(ad["cut"]) if a_type == "edge" else float(ad["pierce"])) * mult
		if force > resist:
			force -= resist
			step["result"] = "penetrated"
		else:
			# Stopped. Part of the blow still lands as a blunt thump.
			step["result"] = "deflected"
			stats["deflected"] += 1
			a_type = "blunt"
			force *= STOPPED_TO_BLUNT * (1.0 - float(ad["blunt_absorb"]))
	return {"type": a_type, "force": force}


func _apply_body(def: Soldier, part_id: String, a_type: String, force: float, ev: CombatEvent) -> void:
	var bp: Dictionary = BodyData.part(part_id)
	var st: Dictionary = def.parts[part_id]
	st["wounds"] += 1
	var bleed := 0.0
	var pain := 0.0
	var f := force
	var through_all := true

	if a_type == "blunt":
		for layer in bp["layers"]:
			var tissue: String = layer[0]
			var thick: float = layer[1]
			if tissue == "bone":
				var threshold := thick * FRACTURE_PER_BONE
				if f >= threshold * SHATTER_MULT:
					ev.layers.append({"tissue": "bone", "label": bp["bone_name"], "result": "shatter"})
					st["bone"] = "shattered"
					pain += 18.0
					f -= threshold
				elif f >= threshold:
					ev.layers.append({"tissue": "bone", "label": bp["bone_name"], "result": "fracture"})
					if st["bone"] == "":
						st["bone"] = "fractured"
					if bp.get("fatal_bone", false):
						def.paralysed = true   # a cracked spine in the neck
					pain += 10.0
					f = (f - threshold) * 0.5
				else:
					f = 0.0
					through_all = false
				break
			if f > BRUISE_MIN:
				ev.layers.append({"tissue": tissue, "label": tissue, "result": "bruise"})
				pain += float(BodyData.TISSUES[tissue]["pain"]) * 0.5
			f -= thick * BLUNT_SOFT_ABSORB
			if f <= 0.0:
				f = 0.0
				through_all = false
				break
		if through_all and f > 0.0:
			if bp.get("fatal_bone", false) and st["bone"] == "shattered":
				_kill(def, "broken neck", ev.detailed, ev)
			elif bp.has("organs"):
				_hit_organ(def, bp, "blunt", f, ev)
	else:
		for layer in bp["layers"]:
			var tissue: String = layer[0]
			var thick: float = layer[1]
			var td: Dictionary = BodyData.TISSUES[tissue]
			var label: String = bp["bone_name"] if tissue == "bone" else tissue
			var factor := 1.0
			if a_type == "pierce":
				factor = BONE_PIERCE_FACTOR if tissue == "bone" else PIERCE_FACTOR
			var cost := thick * float(td["cut_resist"]) * factor
			if f >= cost:
				f -= cost
				ev.layers.append({"tissue": tissue, "label": label, "result": "through"})
				bleed += float(td["bleed"]) * 2.0
				pain += float(td["pain"]) * 2.0
				if tissue == "muscle":
					st["muscle"] = "through"
					if bp.get("artery", false) and rng.randf() < ARTERY_CHANCE:
						ev.artery = true
				elif tissue == "bone":
					st["bone"] = "cut"
			else:
				through_all = false
				if f > 0.5:
					var res := "cut"
					if tissue == "bone":
						if f >= cost * 0.5:
							res = "fracture"
							if st["bone"] == "":
								st["bone"] = "fractured"
							if bp.get("fatal_bone", false):
								def.paralysed = true
							pain += 10.0
						else:
							res = "nick"
					elif tissue == "muscle" and st["muscle"] == "":
						st["muscle"] = "cut"
					ev.layers.append({"tissue": tissue, "label": label, "result": res})
					bleed += float(td["bleed"])
					pain += float(td["pain"])
				f = 0.0
				break
		if through_all:
			if a_type == "edge" and bp.get("severable", false) and f >= float(bp.get("sever_extra", 0.0)):
				_sever(def, part_id, ev)
			elif bp.get("fatal_bone", false):
				_kill(def, "spine severed", ev.detailed, ev)
			elif bp.has("organs"):
				_hit_organ(def, bp, a_type, f, ev)

	def.bleed_rate += bleed
	def.pain += pain
	if ev.artery:
		def.artery_bleed += ARTERY_BLEED


func _hit_organ(def: Soldier, bp: Dictionary, a_type: String, f: float, ev: CombatEvent) -> void:
	var organs: Array = bp["organs"]
	var weights: Array[float] = []
	for o in organs:
		weights.append(float(o["weight"]))
	var organ_name: String = organs[pick_weighted(weights)]["name"]
	var od: Dictionary = BodyData.ORGANS[organ_name]
	ev.organ = organ_name

	if a_type == "blunt":
		ev.organ_result = "bruise"
		if organ_name == "brain":
			if f >= 18.0 and def.parts[ev.part]["bone"] == "shattered":
				ev.organ_result = "destroy"
				_kill(def, "skull crushed", ev.detailed, ev)
			elif f >= 5.0 and def.alive and def.conscious:
				def.conscious = false
				def.knocked_out_until = tick + rng.randi_range(KNOCKOUT_TICKS.x, KNOCKOUT_TICKS.y)
				stats["knockouts"] += 1
				push_status(def, "knocked_out", "", ev.detailed)
		else:
			def.pain += float(od["pain"]) * 0.4
		return

	if f < 1.0:
		ev.organ_result = "bruise"
		return
	ev.organ_result = "pierce" if a_type == "pierce" else "cut"
	if not def.organ_wounds.has(organ_name):
		def.organ_wounds.append(organ_name)
	if od["fatal"]:
		_kill(def, "struck through the " + organ_name, ev.detailed, ev)
		return
	def.pain += float(od["pain"])
	def.artery_bleed += float(od["bleed"])
	if od.get("special", "") == "paralysis":
		def.paralysed = true


func _sever(def: Soldier, part_id: String, ev: CombatEvent) -> void:
	def.sever(part_id)
	ev.severed = part_id
	ev.cut = {"angle_deg": rng.randf_range(-40.0, 40.0), "position": rng.randf_range(0.2, 0.8)}
	stats["severed"] += 1
	def.pain += 15.0
	def.artery_bleed += STUMP_BLEED
	var template: String = BodyData.part(part_id)["template"]
	if template == "neck":
		stats["decapitations"] += 1
		_kill(def, "decapitated", ev.detailed, ev)
	elif template == "lower_body":
		_kill(def, "cut in two", ev.detailed, ev)


# =============================================================== quick hits

## The off-screen "margin": the average force of this blow after the
## defender's average armour. Bigger = nastier wounds.
func quick_margin(att: Soldier, def: Soldier, choice: Dictionary) -> float:
	var a_type: String = choice["attack"]["type"]
	var force := blow_force(att, choice, false)
	if a_type == "blunt":
		return force * float(def.quick_armor["blunt"])
	return force - float(def.quick_armor[a_type])


func _quick_hit(att: Soldier, def: Soldier, choice: Dictionary, ev: CombatEvent) -> void:
	# Stage 1: the same miss, block, parry and dodge rolls as on camera.
	ev.outcome = _roll_defense(att, def, choice["skill"])
	if ev.outcome != "hit":
		ev.quick_result = "nothing"
		stats["quick"]["nothing"] = stats["quick"].get("nothing", 0) + 1
		return
	# Stage 2: the wound comes from the table instead of the body simulation.
	var a_type: String = choice["attack"]["type"]
	var row := QuickTables.row_for(a_type, quick_margin(att, def, choice))
	var weights: Array[float] = []
	for i in range(1, row.size()):
		weights.append(float(row[i]))
	var result: String = QuickTables.OUTCOMES[pick_weighted(weights)]
	ev.quick_result = result
	stats["quick"][result] = stats["quick"].get(result, 0) + 1
	if result == "nothing":
		return
	def.last_attacker = att
	stats["hits"] += 1

	match result:
		"light", "serious":
			ev.part = roll_part(def)
			_quick_wound(def, ev.part, result == "serious")
			_apply_average_wound(def, a_type, result)
		"maimed":
			ev.part = roll_part(def, true)
			if ev.part == "":
				ev.part = roll_part(def)
				_quick_wound(def, ev.part, true)
				_apply_average_wound(def, a_type, "serious")
			else:
				def.sever(ev.part)
				ev.severed = ev.part
				ev.cut = {"angle_deg": rng.randf_range(-40.0, 40.0), "position": rng.randf_range(0.2, 0.8)}
				stats["severed"] += 1
				_apply_average_wound(def, a_type, "maimed")
		"down":
			ev.part = "head"
			def.parts["head"]["wounds"] += 1
			_apply_average_wound(def, a_type, "down")
			if def.alive and def.conscious:
				def.conscious = false
				def.knocked_out_until = tick + rng.randi_range(KNOCKOUT_TICKS.x, KNOCKOUT_TICKS.y)
				stats["knockouts"] += 1
				push_status(def, "knocked_out", "", ev.detailed)
		"killed":
			var causes: Array = QuickTables.DEATHS[a_type]
			var cw: Array[float] = []
			for c in causes:
				cw.append(float(c[1]))
			var cause: String = causes[pick_weighted(cw)][0]
			if cause == "decapitated":
				ev.part = "neck"
				ev.severed = "neck"
				ev.cut = {"angle_deg": rng.randf_range(-40.0, 40.0), "position": rng.randf_range(0.2, 0.8)}
				def.sever("neck")
				stats["severed"] += 1
				stats["decapitations"] += 1
			_kill(def, cause, ev.detailed, ev)


## Pain and bleeding of an average wound of this kind, measured from the
## detailed simulation (see QuickTables.WOUNDS).
func _apply_average_wound(def: Soldier, a_type: String, kind: String) -> void:
	var w: Dictionary = QuickTables.WOUNDS[a_type][kind]
	def.pain += float(w["pain"])
	def.bleed_rate += float(w["bleed"])
	if rng.randf() < float(w["artery_chance"]):
		def.artery_bleed += float(w["artery"])


## Marks the body part, so a serious wound stops a limb working exactly as it
## would in a detailed fight: the bone breaks or the muscle is cut through.
func _quick_wound(def: Soldier, part_id: String, serious: bool) -> void:
	var st: Dictionary = def.parts[part_id]
	st["wounds"] += 1
	if not serious:
		if st["muscle"] == "":
			st["muscle"] = "cut"
		return
	var bp: Dictionary = BodyData.part(part_id)
	if bp["bone_name"] != "" and rng.randf() < 0.5:
		st["bone"] = "fractured"
	else:
		st["muscle"] = "through"


# ============================================================== calibration

## Sorts a detailed attack into one of the quick-table outcomes.
func classify(ev: CombatEvent, was_alive: bool, was_conscious: bool, def: Soldier) -> String:
	if was_alive and not def.alive:
		return "killed"
	if ev.severed != "":
		return "maimed"
	if was_conscious and not def.conscious:
		return "down"
	if ev.outcome != "hit":
		return "nothing"
	if ev.artery or ev.organ_result in ["pierce", "cut", "destroy"]:
		return "serious"
	for l in ev.layers:
		if l["result"] in ["fracture", "shatter"]:
			return "serious"
		if l["result"] == "through" and l["tissue"] in ["muscle", "bone"]:
			return "serious"
	return "light" if not ev.layers.is_empty() else "nothing"


# ============================================================ consequences

## After a hit: dropped weapons, falls, fainting from pain.
func _after_hit(def: Soldier, ev: CombatEvent) -> void:
	if not def.alive:
		return
	if not def.weapon.is_empty() and not def.can_use_weapon():
		var dropped := def.weapon_text()
		def.dropped.append(dropped)
		def.weapon = {}
		push_status(def, "drops_weapon", dropped, ev.detailed)
	if not def.shield.is_empty() and not def.arm_works("left"):
		var lost := def.shield_text()
		def.dropped.append(lost)
		def.shield = {}
		push_status(def, "drops_shield", lost, ev.detailed)
	if not def.prone and not def.legs_work():
		def.prone = true
		push_status(def, "paralysed" if def.paralysed else "falls", "", ev.detailed)
	if def.conscious and def.pain >= def.pain_limit():
		def.conscious = false
		def.knocked_out_until = -1
		push_status(def, "unconscious_pain", "", ev.detailed)


func _kill(def: Soldier, cause: String, visible: bool, ev: CombatEvent = null) -> void:
	if not def.alive:
		return
	def.alive = false
	def.conscious = false
	def.cause_of_death = cause
	if ev != null:
		ev.killed = true
	if ev != null and ev.attacker != null:
		ev.attacker.kills += 1
	elif def.last_attacker != null:
		def.last_attacker.kills += 1
	stats["deaths"][cause] = stats["deaths"].get(cause, 0) + 1
	push_status(def, "dies", cause, visible)


## Called by the battle every tick for each bleeding soldier.
func bleed(s: Soldier, visible: bool) -> void:
	match s.bleed_tick():
		"die":
			_kill(s, "blood loss", visible)
		"faint":
			s.conscious = false
			s.knocked_out_until = -1
			push_status(s, "unconscious_blood", "", visible)


func wake(s: Soldier, visible: bool) -> void:
	s.conscious = true
	s.knocked_out_until = -1
	push_status(s, "wakes", "", visible)


func push_status(s: Soldier, status: String, detail: String, visible: bool) -> void:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.STATUS
	ev.tick = tick
	ev.defender = s
	ev.status = status
	ev.detail = detail
	ev.detailed = visible
	_record(ev)


## The camera starts watching a new group of soldiers. Their wounds are written
## down now, because they will change later.
func push_camera(group: Array[Soldier], first: bool) -> void:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.NOTE
	ev.tick = tick
	ev.status = "camera_first" if first else "camera_move"
	for s in group:
		ev.group.append(s)
		ev.group_notes.append(s.injury_text())
	_record(ev)


func push_note(text: String) -> void:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.NOTE
	ev.tick = tick
	ev.text = text
	_record(ev)


func _record(ev: CombatEvent) -> void:
	if ev.detailed or record_quick:
		events.append(ev)


# ================================================================== helpers

func pick_weighted(weights: Array[float]) -> int:
	var total := 0.0
	for w in weights:
		total += w
	var r := rng.randf() * total
	for i in weights.size():
		r -= weights[i]
		if r <= 0.0:
			return i
	return weights.size() - 1
