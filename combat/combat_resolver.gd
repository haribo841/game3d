class_name CombatResolver
extends RefCounted
## Decides what happens when one soldier attacks another.
##
##   detailed = true   full body simulation: defence rolls, armour, then the
##                     body part (a finger, a knee, an eye) and its tissues,
##                     the parts inside it (ribs, lungs), severing. Used for
##                     fights near the camera.
##   detailed = false  one roll on QuickTables. Used for off-screen fights.
##
## Both write into the same body (Soldier.body, a BodyProfile), so the two
## kinds of fight can be mixed freely in one battle. Off-screen wounds are
## only known to the body area ("right forearm: broken bone").
##
## Both wear the gear down the same way too (combat/gear.gd): armour that
## takes a blow, the edge that meets it, a shield that blocks, two blades in
## a parry. The detailed fight wears the exact piece and spot that was hit;
## the quick tables wear the pieces at the spot the blow landed by their
## average share. When a part crosses a condition step the soldier's average
## protection (quick_armor) is worked out again; a broken part drops the
## weapon or shield, or bares the spot, or lets the piece fall off.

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
const SMALL_STUMP_BLEED := 0.2       # ...from a lost finger, toe, ear or nose
const VITAL_TISSUES := ["organ", "brain", "cord", "eye", "ear"]   # hurting these can stop the body working
const PAIN_FACTOR := 0.8             # the body has more tissues than the old 4: each hurts a little less
const KNOCKOUT_TICKS := Vector2i(10, 40)
const HISTORY_MAX_SOLDIERS := 60     # in bigger battles the bodies don't keep a written history
const QUICK_WEAR_EVERY := 3          # off-screen, gear wears on one blow in 3 (by 3 times as much): cheaper, same average

var rng: RandomNumberGenerator
var tick := 0
var events: Array[CombatEvent] = []
var record_quick := false            # keep off-screen events too (costs memory in big battles)
var stats := {}
var calibration = null               # set to an Array to collect samples for Tuning.calibrate()
var _wound := {}                     # pain, bleeding and "vital" of the blow being worked out
var _dc: Array = []                  # gear changes of the blow being worked out (reused)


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
	if (ev.outcome == "block" or ev.outcome == "parry") and (detailed or rng.randf() * QUICK_WEAR_EVERY < 1.0):
		_defence_wear(att, def, choice, ev, 1.0 if detailed else float(QUICK_WEAR_EVERY))
	_after_hit(def, ev)
	def.injuries.note_attack(ev, att, def)


func _choose_attack(att: Soldier, def: Soldier) -> Dictionary:
	var result := {}
	var options: Array = []
	if att.can_use_weapon():
		var wd: Dictionary = att.weapon_def()
		result["weapon_def"] = wd
		result["weapon"] = att.weapon
		result["material"] = MaterialData.MATERIALS[att.weapon["material"]]
		result["skill"] = wd["skill"]
		result["text"] = att.weapon_text()
		options = wd["attacks"]
	else:
		result["weapon_def"] = WeaponData.FISTS
		result["weapon"] = {}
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


## Quality: a well-made weapon (grip, balance) misses less, a well-made
## shield blocks more, by the quality's bonus. Wear: a damaged shield board
## or weapon blocks and parries only 85 % or 60 % as well.
func _roll_defense(att: Soldier, def: Soldier, skill_name: String) -> String:
	var a := att.effective_skill(skill_name)
	var p_miss := 0.15 - 0.01 * a
	if skill_name != "unarmed" and not att.weapon.is_empty():
		p_miss -= _bonus(att.weapon)
	if rng.randf() < clampf(p_miss, 0.03, 0.25):
		return "miss"
	if not def.is_active():
		return "hit"
	var down_mult := 0.4 if def.prone else 1.0
	if def.can_use_shield():
		var sd: Dictionary = ArmorData.SHIELDS[def.shield["id"]]
		var p_block := (0.15 + 0.04 * def.effective_skill("shield") + float(sd["block"]) + _bonus(def.shield) - 0.02 * a) * down_mult
		p_block *= Gear.shield_factor(def.shield)
		if rng.randf() < clampf(p_block, 0.05, 0.7):
			return "block"
	if def.can_use_weapon():
		var p_parry := (0.10 + 0.035 * def.effective_skill(def.weapon_skill()) - 0.02 * a) * down_mult
		p_parry *= Gear.weapon_factor(def.weapon)
		if rng.randf() < clampf(p_parry, 0.03, 0.5):
			return "parry"
	var p_dodge := 0.08 + 0.035 * def.effective_skill("dodge") + 0.2 * (def.agility - 1.0)
	p_dodge -= def.armor_dodge_penalty() + 0.02 * a
	if def.prone:
		p_dodge *= 0.25
	if rng.randf() < clampf(p_dodge, 0.02, 0.5):
		return "dodge"
	return "hit"


## The quality bonus of a piece of gear (0.03 = 3 percentage points).
static func _bonus(item: Dictionary) -> float:
	var q := int(item.get("quality", 0))
	return 0.0 if q <= 0 else float(GearQuality.LEVELS[mini(q, GearQuality.MAX)]["bonus"])


# ============================================================ detailed hits

func _detailed_hit(att: Soldier, def: Soldier, choice: Dictionary, ev: CombatEvent) -> void:
	stats["hits"] += 1
	var a_type: String = choice["attack"]["type"]

	# 1. Where does it land? One of the 16 body areas (armour covers those),
	#    then a part of the body in that area.
	var pick := _choose_part(att, def, choice["skill"])
	ev.part = pick["part"]
	ev.body_part = pick["body_part"]
	ev.aimed = pick["aimed"]

	# 2. How hard is the blow?
	var force := blow_force(att, choice, true)
	ev.force = force

	# 3. Armour, outermost piece first.
	var after_armor := _apply_armor(def, ev.part, a_type, force, ev.aimed, ev)
	ev.body_type = after_armor["type"]

	# 4. The armour that took the blow wears, and so does the edge that met it.
	_wear_detailed(att, def, choice, ev.part, after_armor["worn"], ev)

	# 5. The body: tissue by tissue, part by part, from the outside in.
	_apply_body(def, ev.body_part, after_armor["type"], after_armor["force"], ev)
	if a_type != "blunt" and choice.has("weapon") and not choice["weapon"].is_empty() and _reached_bone(ev):
		var bone: Array = []
		Gear.weapon_contact(choice["weapon"], force * 0.5, GearParts.BONE_HARDNESS, a_type, false, bone)
		_gear_changes(att, bone, ev)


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
		# The material's edge, and how sharp it still is.
		force *= float(mat["edge"]) * Gear.edge_factor(choice.get("weapon", {}))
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
	return {"part": part_id, "body_part": roll_body_part(def, part_id), "aimed": aimed}


## One of the 16 body areas, by how often each gets hit.
func roll_part(def: Soldier, severable_only := false) -> String:
	if not severable_only:
		# The usual roll, from the soldier's table (the same odds, worked out
		# once until he loses a part or falls down).
		var ids: Array = def.hit_ids()
		if ids.is_empty():
			return ""
		var cum: PackedFloat64Array = def.hit_cum()
		var r := rng.randf() * cum[cum.size() - 1]
		for i in cum.size():
			if r <= cum[i]:
				return ids[i]
		return ids[ids.size() - 1]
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


## A part of the body (outside ones only) in one of the 16 areas, by size:
## in the "hand" area the hand itself, the thumb or a finger.
func roll_body_part(def: Soldier, area: String) -> String:
	var an := def.body.anatomy()
	var ids: Array[String] = []
	var weights: Array[float] = []
	for pid in an.regions[area]["outside"]:
		if def.body.is_missing(pid):
			continue
		ids.append(pid)
		weights.append(float(an.part(pid)["size"]))
	if ids.is_empty():
		return an.region_main(area)
	return ids[pick_weighted(weights)]


func _protection(def: Soldier, part_id: String) -> float:
	var template: String = BodyData.part(part_id)["template"]
	var total := 0.0
	for piece in def.armor:
		var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
		var coverage := Gear.cover(piece, ad, template, part_id)
		total += coverage * float(ad["cut"]) * Gear.zone_factor(piece, part_id)
	return total


## Each piece in the way at that spot is tested, outermost first. Its
## quality makes it cover a little more; its wear there makes it stop less
## (85 % or 60 %), and where it is torn open it isn't in the way at all.
## Returns the blow that reaches the body and "worn": [piece, force it
## soaked up, went through, attack type when it met it] for the wear.
func _apply_armor(def: Soldier, part_id: String, a_type: String, force: float, aimed: bool, ev: CombatEvent) -> Dictionary:
	var template: String = BodyData.part(part_id)["template"]
	var worn: Array = []
	for piece in def.armor:
		var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
		var coverage := Gear.cover(piece, ad, template, part_id)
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
		var k := Gear.zone_factor(piece, part_id)
		var mult := k
		if ad["metal"]:
			mult *= float(MaterialData.MATERIALS[piece["material"]]["armor"])
		var absorb := float(ad["blunt_absorb"]) * k
		if a_type == "blunt":
			worn.append([piece, force * absorb, false, a_type])
			force *= 1.0 - absorb
			step["result"] = "absorbed"
			continue
		var resist: float = (float(ad["cut"]) if a_type == "edge" else float(ad["pierce"])) * mult
		if force > resist:
			worn.append([piece, resist, true, a_type])
			force -= resist
			step["result"] = "penetrated"
		else:
			# Stopped. Part of the blow still lands as a blunt thump.
			worn.append([piece, force, false, a_type])
			step["result"] = "deflected"
			stats["deflected"] += 1
			a_type = "blunt"
			force *= STOPPED_TO_BLUNT * (1.0 - absorb)
	return {"type": a_type, "force": force, "worn": worn}


## Wear from one detailed blow: each armour piece that took it (at the exact
## spot; its straps take the strain on some blows), and the attacker's edge
## for every piece it met before it was stopped.
func _wear_detailed(att: Soldier, def: Soldier, choice: Dictionary, area: String, worn: Array, ev: CombatEvent) -> void:
	if worn.is_empty():
		return
	var a_type: String = choice["attack"]["type"]
	var weapon: Dictionary = choice.get("weapon", {})
	var def_changes: Array = []
	var att_changes: Array = []
	var haft := true
	for w in worn:
		var piece: Dictionary = w[0]
		var strap := 0.0
		if Gear.has_strap(piece) and rng.randf() < float(GearParts.WEAR["strap_chance"]):
			strap = 1.0
		Gear.wear_armour(piece, area, float(w[1]), w[3], w[2], strap, def_changes)
		if w[3] == a_type and not weapon.is_empty():
			Gear.weapon_contact(weapon, float(w[1]), _hardness(piece), a_type, haft, att_changes)
			haft = false
	_gear_changes(def, def_changes, ev)
	_gear_changes(att, att_changes, ev)


static func _hardness(piece: Dictionary) -> float:
	var mat := str(piece.get("material", "cloth"))
	return float(MaterialData.MATERIALS.get(mat, MaterialData.MATERIALS["cloth"])["hardness"])


static func _reached_bone(ev: CombatEvent) -> bool:
	for l in ev.layers:
		if l["tissue"] in ["bone", "tooth"] and l["result"] in ["through", "fracture", "nick", "shatter"]:
			return true
	return false


## The blow goes through the part's tissues from the outside in. If it gets
## through all of them, a strong enough cut takes the part off; otherwise
## the blow goes on into one of the parts inside (the ribs, then a lung).
func _apply_body(def: Soldier, part_id: String, a_type: String, force: float, ev: CombatEvent) -> void:
	var an := def.body.anatomy()
	def.parts[ev.part]["wounds"] += 1
	_wound = {"bleed": 0.0, "pain": 0.0, "vital": false}
	var f := force
	var cur := part_id
	for depth in 5:
		var p: Dictionary = an.part(cur)
		f = _through_part(def, cur, a_type, f, ev)
		if f <= 0.0 or not def.alive:
			break
		# Through every layer of this part.
		if a_type == "edge" and p["severable"] and not p["internal"]:
			var core := an.core_of(cur)
			var need := float(p["sever_extra"]) + (_cut_cost(def, core, a_type) if core != "" else 0.0)
			if f >= need:
				if core != "":
					_cut_all(def, core, a_type, ev)
				_lose_part(def, cur, ev)
				break
		var next := _pick_inside(def, cur)
		if next == "" and p["behind"] != "" and not def.body.is_missing(p["behind"]):
			next = p["behind"]
		if next == "":
			break
		cur = next
	def.bleed_rate += float(_wound["bleed"])
	def.pain += float(_wound["pain"]) * PAIN_FACTOR
	if ev.artery:
		def.artery_bleed += ARTERY_BLEED
	def.body_changed()
	if _wound["vital"]:
		_check_vitals(def, ev)


## One part's tissues, outside in. Returns the force left after the last
## layer (0 = the blow stopped inside this part).
func _through_part(def: Soldier, pid: String, a_type: String, f: float, ev: CombatEvent) -> float:
	var body := def.body
	var an := body.anatomy()
	var p: Dictionary = an.part(pid)
	for layer in p["tissues"]:
		var t: String = layer[0]
		var thick: float = layer[1]
		var label: String = layer[2]
		var td: Dictionary = an.tissues[t]
		# A blade often passes beside a thin nerve or vessel.
		if td.has("spot") and a_type != "blunt" and rng.randf() >= float(td["spot"]):
			continue
		var c := body.condition(pid, t)
		if a_type == "blunt":
			if t == "bone" or t == "tooth":
				var threshold := thick * FRACTURE_PER_BONE
				if f < threshold:
					return 0.0
				if t == "tooth":
					var n := clampi(int(f / threshold), 1, 4)
					body.lose_pieces(pid, n, def.body_event(), "tissue", "knocked out")
					ev.layers.append({"tissue": t, "label": "%s %s" % [_count_word(n), label], "result": "knock_out"})
					_wound["pain"] += float(td["pain"]) * n
					f = (f - threshold) * 0.5
				elif f >= threshold * SHATTER_MULT:
					_hurt(def, pid, t, minf(c, 0.1), "shattered", ev, label, "shatter")
					_wound["pain"] += 18.0
					_crush_cord(def, pid, 0.05, ev)
					f -= threshold
				else:
					_hurt(def, pid, t, minf(c, 0.35), "fracture", ev, label, "fracture")
					_wound["pain"] += 10.0
					_crush_cord(def, pid, 0.25, ev)
					f = (f - threshold) * 0.5
				continue
			if t == "brain" and def.alive:
				if f >= 18.0 and body.condition(p["parent"], "bone") <= 0.1:
					_hurt(def, pid, t, 0.0, "crushed", ev, label, "destroy")
				elif f >= 5.0 and def.conscious:
					def.conscious = false
					def.knocked_out_until = tick + rng.randi_range(KNOCKOUT_TICKS.x, KNOCKOUT_TICKS.y)
					stats["knockouts"] += 1
					push_status(def, "knocked_out", "", ev.detailed)
			if f > BRUISE_MIN:
				if t in ["ligament", "tendon", "cartilage"] and f > 3.0 * BRUISE_MIN:
					_hurt(def, pid, t, c - 0.4, "torn", ev, label, "tear")
					_wound["pain"] += float(td["pain"])
				else:
					var loss := 0.15 if t in VITAL_TISSUES or t == "nerve" else 0.08
					_hurt(def, pid, t, c - loss, "bruise", ev, label, "bruise")
					_wound["pain"] += float(td["pain"]) * 0.5
			f -= thick * BLUNT_SOFT_ABSORB
			if f <= 0.0:
				return 0.0
		else:
			var hard := t == "bone" or t == "tooth"
			var factor := 1.0
			if a_type == "pierce":
				factor = BONE_PIERCE_FACTOR if hard else PIERCE_FACTOR
			var cost := thick * float(td["cut_resist"]) * factor
			var loss := float(td["cut_loss"]) if a_type == "edge" else float(td["stab_loss"])
			if f >= cost:
				f -= cost
				_hurt(def, pid, t, minf(c, 0.05) if hard else c - loss, "cut through", ev, label, "through")
				_wound["bleed"] += float(td["bleed"]) * 2.0
				_wound["pain"] += float(td["pain"]) * 2.0
				if t == "vessel" and p["artery"]:
					ev.artery = true
			else:
				if f > 0.5:
					if hard:
						if f >= cost * 0.5:
							_hurt(def, pid, t, minf(c, 0.35), "fracture", ev, label, "fracture")
							_wound["pain"] += 10.0
							_crush_cord(def, pid, 0.25, ev)
						else:
							_hurt(def, pid, t, c - 0.1, "nick", ev, label, "nick")
					else:
						_hurt(def, pid, t, c - loss * 0.5 * f / cost, "cut", ev, label, "cut")
					_wound["bleed"] += float(td["bleed"])
					_wound["pain"] += float(td["pain"])
				return 0.0
	return f


## Changes one tissue, writes it in the body's history and in the event.
## Organs, the brain and the eyes are told as "piercing the left lung".
func _hurt(def: Soldier, pid: String, t: String, new_c: float, kind: String, ev: CombatEvent, label: String, result: String) -> void:
	var body := def.body
	var p: Dictionary = body.anatomy().part(pid)
	new_c = clampf(new_c, 0.0, 1.0)
	if p["deadly"] and result in ["through", "cut"] and t in ["organ", "brain"]:
		new_c = 0.0   # a pierced heart or brain stops
	if t == "cord" and result == "through":
		new_c = 0.0   # a spinal cord cut through carries no signal at all
	body.injure(pid, t, new_c, kind, def.body_event(), "tissue")
	if t in VITAL_TISSUES or p["kind"] == "organ":
		_wound["vital"] = true
	if t in ["organ", "brain", "eye"] or p["kind"] == "organ":
		var deep := result in ["through", "cut", "destroy"]
		if ev.organ == "" or (deep and ev.organ_result == "bruise"):
			ev.organ = p["name"]
			match result:
				"through", "cut":
					ev.organ_result = "pierce" if ev.body_type == "pierce" else "cut"
				"destroy", "shatter":
					ev.organ_result = "destroy"
				_:
					if ev.organ_result == "":
						ev.organ_result = "bruise"
		# An organ bleeds and hurts once per blow, however many of its tissues are cut.
		var seen: Dictionary = _wound.get("organs", {})
		_wound["organs"] = seen
		if deep and seen.get(pid, "") != "deep":
			var share := 1.0 if result != "cut" else 0.5
			_wound["pain"] += float(p["organ_pain"]) * share
			def.artery_bleed += float(p["organ_bleed"]) * share
			seen[pid] = "deep"
			if not def.organ_wounds.has(p["name"]):
				def.organ_wounds.append(p["name"])
		elif result == "bruise" and not seen.has(pid):
			_wound["pain"] += float(p["organ_pain"]) * 0.4
			seen[pid] = "bruise"
		return
	ev.layers.append({"tissue": t, "label": label, "result": result})


## A broken vertebra hurts the spinal cord inside it.
func _crush_cord(def: Soldier, pid: String, at_most: float, ev: CombatEvent) -> void:
	var p: Dictionary = def.body.anatomy().part(pid)
	if not p["tissue_ids"].has("cord"):
		return
	if def.body.condition(pid, "cord") > at_most:
		_hurt(def, pid, "cord", at_most, "crushed", ev, "spinal cord", "crush")


## Force needed to cut through every tissue of a part.
func _cut_cost(def: Soldier, pid: String, a_type: String) -> float:
	var an := def.body.anatomy()
	var total := 0.0
	for layer in an.part(pid)["tissues"]:
		var t: String = layer[0]
		var factor := 1.0
		if a_type == "pierce":
			factor = BONE_PIERCE_FACTOR if t in ["bone", "tooth"] else PIERCE_FACTOR
		total += float(layer[1]) * float(an.tissues[t]["cut_resist"]) * factor
	return total


## Cuts through every tissue of a part (the spine when the head comes off).
func _cut_all(def: Soldier, pid: String, a_type: String, ev: CombatEvent) -> void:
	var an := def.body.anatomy()
	for layer in an.part(pid)["tissues"]:
		_hurt(def, pid, layer[0], 0.0, "cut through", ev, layer[2], "through")


## One of the parts inside this one, by size ("" = none left).
func _pick_inside(def: Soldier, pid: String) -> String:
	var an := def.body.anatomy()
	var ids: Array[String] = []
	var weights: Array[float] = []
	for c in an.part(pid)["inside"]:
		if def.body.is_missing(c):
			continue
		ids.append(c)
		weights.append(float(an.part(c)["size"]))
	if ids.is_empty():
		return ""
	return ids[pick_weighted(weights)]


## A part comes off. If one of the 16 body areas went with it (the hand, the
## head), that area is cut off in 3D too; a finger or an ear only goes from
## the body.
func _lose_part(def: Soldier, pid: String, ev: CombatEvent) -> void:
	var body := def.body
	var an := body.anatomy()
	body.lose_part(pid, def.body_event(), "tissue", "cut off")
	def.body_changed()
	var area := _area_lost(def)
	if area == "":
		ev.lost = pid
		stats["lost_small"] = int(stats.get("lost_small", 0)) + 1
		_wound["pain"] += 6.0 + 4.0 * float(an.part(pid)["size"])
		def.artery_bleed += SMALL_STUMP_BLEED
		return
	def.sever(area)
	ev.severed = area
	ev.cut = {"angle_deg": rng.randf_range(-40.0, 40.0), "position": rng.randf_range(0.2, 0.8)}
	stats["severed"] += 1
	_wound["pain"] += 15.0
	def.artery_bleed += STUMP_BLEED
	var template: String = BodyData.part(area)["template"]
	if template == "neck":
		stats["decapitations"] += 1
		_kill(def, "decapitated", ev.detailed, ev)
	elif template == "lower_body":
		_kill(def, "cut in two", ev.detailed, ev)


## The body area (of the 16) that has just come off with the body's parts,
## the one nearest the body ("" = none).
func _area_lost(def: Soldier) -> String:
	var an := def.body.anatomy()
	for cp in BodyData.parts():
		if def.parts[cp]["severed"] or not def.body.is_missing(an.region_main(cp)):
			continue
		var parent: String = BodyData.part(cp)["parent"]
		if parent == "" or def.parts[parent]["severed"] or not def.body.is_missing(an.region_main(parent)):
			return cp
	return ""


## After a blow to the brain, the heart, the lungs, the throat or the spine:
## can the body still keep itself alive?
func _check_vitals(def: Soldier, ev: CombatEvent) -> void:
	if not def.alive:
		return
	var b := def.body
	var blunt := ev.body_type == "blunt"
	if BodyFunctions.quick_function(b, "consciousness") <= 0.1:
		_kill(def, "skull crushed" if blunt else "struck through the brain", ev.detailed, ev)
	elif BodyFunctions.quick_function(b, "circulation") <= 0.1:
		_kill(def, "heart crushed" if blunt else "struck through the heart", ev.detailed, ev)
	elif BodyFunctions.quick_function(b, "breathing") <= 0.1:
		var cause := "lungs pierced"
		if b.condition("spine_neck", "cord") < 0.2:
			cause = "broken neck" if blunt else "spine severed"
		elif b.condition("throat", "cartilage") < 0.2:
			cause = "throat crushed" if blunt else "throat cut"
		_kill(def, cause, ev.detailed, ev)


static func _count_word(n: int) -> String:
	return ["", "one", "two", "three", "four"][clampi(n, 0, 4)]


# =============================================================== quick hits

## The off-screen "margin": the average force of this blow after the
## defender's average armour. Bigger = nastier wounds.
func quick_margin(att: Soldier, def: Soldier, choice: Dictionary) -> float:
	return _margin(def, choice["attack"]["type"], blow_force(att, choice, false))


static func _margin(def: Soldier, a_type: String, force: float) -> float:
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
	# Where it lands decides which armour wears.
	var a_type: String = choice["attack"]["type"]
	var force := blow_force(att, choice, false)
	var area := roll_part(def)
	var row := QuickTables.row_for(a_type, _margin(def, a_type, force))
	var weights: Array[float] = []
	for i in range(1, row.size()):
		weights.append(float(row[i]))
	var result: String = QuickTables.OUTCOMES[pick_weighted(weights)]
	ev.quick_result = result
	stats["quick"][result] = stats["quick"].get(result, 0) + 1
	if rng.randf() * QUICK_WEAR_EVERY < 1.0:
		_wear_quick(att, def, choice, area, force, result, ev, float(QUICK_WEAR_EVERY))
	if result == "nothing":
		return
	def.last_attacker = att
	stats["hits"] += 1

	var an := def.body.anatomy()
	match result:
		"light", "serious":
			ev.part = area
			ev.body_part = an.region_main(ev.part)
			_quick_wound(def, ev.part, result == "serious")
			_apply_average_wound(def, a_type, result)
		"maimed":
			ev.part = roll_part(def, true)
			if ev.part == "":
				ev.part = roll_part(def)
				ev.body_part = an.region_main(ev.part)
				_quick_wound(def, ev.part, true)
				_apply_average_wound(def, a_type, "serious")
			else:
				ev.body_part = an.region_main(ev.part)
				_quick_sever(def, ev.part, ev)
				_apply_average_wound(def, a_type, "maimed")
		"down":
			ev.part = "head"
			ev.body_part = "head"
			def.parts["head"]["wounds"] += 1
			def.body.injure("head", "skin", def.body.condition("head", "skin") - 0.2, "knocked down", def.body_event(), "region")
			def.body_changed()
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
				ev.body_part = "neck"
				_quick_sever(def, "neck", ev)
				stats["decapitations"] += 1
			_kill(def, cause, ev.detailed, ev)


## Wear from an off-screen blow, by averages: every piece at the spot where
## it landed wears by its share of an average blow (how often it is in the
## way x what it soaks up), its straps by their average share of the strain,
## and the attacker's edge by what it met. To save time this is done for one
## blow in QUICK_WEAR_EVERY (a die decides which), `scale` times as much, so
## on average the gear wears exactly as much.
func _wear_quick(att: Soldier, def: Soldier, choice: Dictionary, area: String, force: float, result: String, ev: CombatEvent, scale: float) -> void:
	if area == "":
		return
	var a_type: String = choice["attack"]["type"]
	var t := a_type
	var f := force
	var hard_force := 0.0     # what the edge met: force x hardness, summed over the pieces
	var haft_force := 0.0
	var list := def.armour_at(area)
	if not list.is_empty():
		_dc.clear()
		var template: String = BodyData.part(area)["template"]
		var strap_share: float = GearParts.WEAR["strap_chance"]
		for piece in list:
			var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
			var c := Gear.cover(piece, ad, template, area)
			if c <= 0.0:
				continue
			var k := Gear.zone_factor(piece, area)
			var soaked := 0.0
			var through := false
			var met := t
			var mat: Dictionary = MaterialData.MATERIALS[piece["material"]]
			if t == "blunt":
				soaked = f * float(ad["blunt_absorb"]) * k
				f -= c * soaked
			else:
				var mult := k * (float(mat["armor"]) if ad["metal"] else 1.0)
				var resist: float = (float(ad["cut"]) if t == "edge" else float(ad["pierce"])) * mult
				through = f > resist
				soaked = minf(f, resist)
				if through:
					f -= c * resist
				else:
					t = "blunt"
					f *= STOPPED_TO_BLUNT
			Gear.wear_armour(piece, area, c * soaked * scale, met, through, strap_share, _dc)
			if met == a_type:
				var h: float = mat["hardness"]
				hard_force += c * soaked * h
				if h >= 0.1:
					haft_force = maxf(haft_force, c * soaked)
		if not _dc.is_empty():
			_gear_changes(def, _dc.duplicate(), ev)
	var weapon: Dictionary = choice["weapon"]
	if not weapon.is_empty():
		if a_type != "blunt" and result in ["serious", "maimed", "killed"]:
			hard_force += force * 0.5 * GearParts.BONE_HARDNESS
		if hard_force > 0.0 or haft_force > 0.0:
			_dc.clear()
			Gear.weapon_wear(weapon, hard_force * scale, haft_force * scale, a_type, _dc)
			if not _dc.is_empty():
				_gear_changes(att, _dc.duplicate(), ev)


## A blocked or parried blow (the same in both kinds of fight): the shield,
## or both weapons, wear by an average blow.
func _defence_wear(att: Soldier, def: Soldier, choice: Dictionary, ev: CombatEvent, scale: float) -> void:
	var weapon: Dictionary = choice["weapon"]
	var a_type: String = choice["attack"]["type"]
	var force := blow_force(att, choice, false) * scale
	var def_changes: Array = []
	var att_changes: Array = []
	if ev.outcome == "block" and not def.shield.is_empty():
		if not weapon.is_empty():
			Gear.weapon_contact(weapon, force, Gear.shield_hardness(def.shield), a_type, true, att_changes)
		Gear.block_wear(def.shield, force, a_type, def_changes)
	elif ev.outcome == "parry" and not def.weapon.is_empty():
		var other: Dictionary = def.weapon
		Gear.parry_contact(other, weapon, force, def_changes)
		if not weapon.is_empty():
			Gear.parry_contact(weapon, other, force, att_changes)
	_gear_changes(def, def_changes, ev)
	_gear_changes(att, att_changes, ev)


## What the wear did: parts that got worse go in the log with the blow;
## broken ones drop the weapon or shield, bare the spot or let the piece fall
## off. Armour changes update the soldier's average protection.
func _gear_changes(s: Soldier, changes: Array, ev: CombatEvent) -> void:
	if changes.is_empty():
		return
	var armour_changed := false
	for ch in changes:
		var kind: String = ch["kind"]
		var item: Dictionary = ch["item"]
		var pd: Dictionary = GearParts.of(kind, item["id"])["parts"][ch["part"]]
		var st: int = ch["new"]
		var note := {"who": s, "item": Soldier.item_name(kind, item), "label": pd["label"],
				"word": pd["words"][st - 1], "where": Gear.zone_name(ch["key"]) if ch["key"] != "" else "", "key": ch["key"],
				"kind": kind, "id": item["id"], "role": pd["role"], "step": st}
		stats["gear"] = int(stats.get("gear", 0)) + 1
		if kind == "armour":
			armour_changed = true
		if st < GearQuality.BROKEN:
			ev.gear_notes.append(note)
			continue
		stats["gear_broken"] = int(stats.get("gear_broken", 0)) + 1
		match kind:
			"weapon":
				if is_same(s.weapon, item):
					s.dropped.append("broken " + s.weapon_text())
					s.weapon = {}
					_push_gear(s, "weapon_breaks", note, ev.detailed)
			"shield":
				if pd["role"] == "rim":
					ev.gear_notes.append(note)
				elif is_same(s.shield, item):
					s.dropped.append("broken " + s.shield_text())
					s.shield = {}
					_push_gear(s, "shield_breaks", note, ev.detailed)
			"armour":
				if pd["role"] == "strap":
					for k in s.armor.size():
						if is_same(s.armor[k], item):
							s.armor.remove_at(k)
							s.dropped.append("%s (%s %s)" % [note["item"], pd["label"], pd["words"][2]])
							_push_gear(s, "armour_falls", note, ev.detailed)
							break
				else:
					_push_gear(s, "armour_torn", note, ev.detailed)
	if armour_changed:
		s.compute_quick_armor()


func _push_gear(s: Soldier, status: String, note: Dictionary, visible: bool) -> void:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.STATUS
	ev.tick = tick
	ev.defender = s
	ev.status = status
	ev.detail = str(note["id"])
	ev.gear_notes.append(note)
	ev.detailed = visible
	s.injuries.note_status(ev)
	_record(ev)


## Pain and bleeding of an average wound of this kind, measured from the
## detailed simulation (see QuickTables.WOUNDS).
func _apply_average_wound(def: Soldier, a_type: String, kind: String) -> void:
	var w: Dictionary = QuickTables.WOUNDS[a_type][kind]
	def.pain += float(w["pain"])
	def.bleed_rate += float(w["bleed"])
	if rng.randf() < float(w["artery_chance"]):
		def.artery_bleed += float(w["artery"])


## Writes an off-screen wound on the body. Only the body area is known
## ("region" precision), so it goes on that area's main part: a light wound
## cuts the skin and the muscle a little, a serious one breaks the bone or
## cuts the muscle through, as a detailed fight would.
func _quick_wound(def: Soldier, part_id: String, serious: bool) -> void:
	var st: Dictionary = def.parts[part_id]
	st["wounds"] += 1
	var b := def.body
	var an := b.anatomy()
	var main := an.region_main(part_id)
	var ev_id := def.body_event()
	if b.is_missing(main):
		return
	if not serious:
		b.injure(main, "skin", b.condition(main, "skin") - 0.3, "light wound", ev_id, "region")
		if an.part(main)["tissue_ids"].has("muscle"):
			b.injure(main, "muscle", b.condition(main, "muscle") - 0.15, "light wound", ev_id, "region")
	else:
		var bp: Dictionary = BodyData.part(part_id)
		var bone: String = an.regions[part_id]["bone"]
		if bp["bone_name"] != "" and rng.randf() < 0.5:
			if an.part(bone)["side"] != "" and an.part(main)["side"] == "":
				bone = an.sided(an.part(bone)["template"], "left" if rng.randf() < 0.5 else "right")
			b.injure(bone, "bone", minf(b.condition(bone, "bone"), 0.35), "broken bone", ev_id, "region")
		elif an.part(main)["tissue_ids"].has("muscle"):
			b.injure(main, "muscle", minf(b.condition(main, "muscle"), 0.15), "deep wound", ev_id, "region")
	def.body_changed()


## Off-screen, a limb comes off: the body loses the area's main part and
## everything that hangs from it.
func _quick_sever(def: Soldier, part_id: String, ev: CombatEvent) -> void:
	def.body.lose_part(def.body.anatomy().region_main(part_id), def.body_event(), "region", "cut off")
	def.body_changed()
	def.sever(part_id)
	ev.severed = part_id
	ev.cut = {"angle_deg": rng.randf_range(-40.0, 40.0), "position": rng.randf_range(0.2, 0.8)}
	stats["severed"] += 1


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
	if ev.lost != "" or ev.artery or ev.organ_result in ["pierce", "cut", "destroy"]:
		return "serious"
	for l in ev.layers:
		if l["result"] in ["fracture", "shatter", "crush", "knock_out"]:
			return "serious"
		if l["result"] == "through" and l["tissue"] in ["muscle", "bone", "tendon", "ligament", "cord"]:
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
		# Legs that lost the brain's signal (a cut spinal cord) are paralysed.
		if def.body.control(def.body.anatomy().sided("thigh", "left")) < 0.3 \
				and def.body.control(def.body.anatomy().sided("thigh", "right")) < 0.3:
			def.paralysed = true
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
	if status in ["drops_weapon", "drops_shield"]:
		s.injuries.note_status(ev)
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
