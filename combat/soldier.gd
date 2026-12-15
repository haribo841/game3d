class_name Soldier
extends RefCounted
## One fighter: who they are, what they carry, and every wound they have.

const SKILL_NAMES := ["raw", "green", "trained", "seasoned", "skilled", "veteran",
		"expert", "elite", "master", "grandmaster", "legendary"]
const SIDE_NAMES := ["Red", "Blue"]

# Identity
var id := 0
var name := ""
var side := 0                  # 0 = Red, 1 = Blue
var unit_type := ""            # key in UnitTypes.TYPES
var unit_name := ""            # "swordsman"

# Body and mind (1.0 = an average person)
var strength := 1.0
var agility := 1.0
var toughness := 1.0
var ruthless := 0.5            # chance to strike a fallen enemy once more before moving on
var skills := {}               # skill name -> level 0..10

# Gear. Each piece also has its quality and how worn it is (see combat/gear.gd).
var weapon := {}               # {"id": "sword", "material": "steel", "quality": 2}. Empty = nothing in hand.
var shield := {}               # {"id": "round_shield", "rim": "iron"}. Empty = none.
var armor: Array = []          # [{"id": "mail_shirt", "material": "iron"}, ...], outermost first
var dropped: Array[String] = []

# Health
var max_blood := 100.0
var blood := 100.0
var bleed_rate := 0.0          # blood lost per tick from cuts. Slowly clots.
var artery_bleed := 0.0        # blood lost per tick from arteries, stumps and organs. Never clots.
var pain := 0.0
var alive := true
var conscious := true
var knocked_out_until := -1    # tick when a knocked-out soldier may wake up
var prone := false
var paralysed := false
var cause_of_death := ""
var lost_parts: Array[String] = []   # body areas (of the 16) that came off, for the 3D and the crowd
var organ_wounds: Array[String] = []
var parts := {}                # the 16 body areas: part id -> {"severed": bool, "wounds": int}
var body := BodyProfile.new()  # the real body: every tissue of every part (body/body_profile.gd)
var injuries := InjuryRecord.new()   # what the 3D must show of his wounds and gear, for good
var _caps := {}                # what the body can do (BodyFunctions.combat_caps)
var _caps_ok := false          # false after a wound: work out again what the changed parts touch
var _event := -1               # this fight in the body's history

# Battle bookkeeping
var target: Soldier = null
var attackers := 0
var last_attacker: Soldier = null
var next_action_tick := 0
var in_focus := false
var finish_checked := false    # someone already decided whether to finish this soldier off
var kills := 0
var quick_armor := {"edge": 0.0, "pierce": 0.0, "blunt": 1.0}
var _dodge_pen := -1.0         # armour's dodge penalty, kept until the armour changes
var _armour_at := {}           # body area -> the armour pieces that cover it, outermost first (same)
var _hit_key := -1             # the body areas a blow can land on, and their odds (CombatResolver.roll_part),
var _hit_ids: Array = []       # kept until a part comes off or the soldier falls or gets up
var _hit_cum := PackedFloat64Array()


## How well a hand must grip, an arm move and a leg hold to be any use in a
## fight (a broken forearm or a hand bone is too much; a lost finger isn't).
## Holding a weapon or a shield uses the activities' own minimums (see
## "requires" in data/human_anatomy.gd).
const GRIP_MIN := 0.55
const ARM_MIN := 0.5
const STAND_MIN := 0.5
const STEP_MIN := 0.55
## Skill lost when the body can't do what the skill needs (a hurt hand fights
## worse with a sword): (1 - what the body can still do) x this.
const INJURY_SKILL := 2.0


func _init() -> void:
	for pid in BodyData.parts():
		parts[pid] = {"severed": false, "wounds": 0}


func is_active() -> bool:
	return alive and conscious


func side_name() -> String:
	return SIDE_NAMES[side]


# ---------------------------------------------------------------- skills

func skill_level(skill_name: String) -> int:
	return int(skills.get(skill_name, 0))


## Skill after pain, blood loss, lying on the ground and a hurt body are counted.
func effective_skill(skill_name: String) -> float:
	var s := float(skill_level(skill_name))
	if not body.tissue.is_empty() or not body.missing.is_empty():
		var cap := _skill_cap(skill_name)
		if cap < 0.999:
			s -= (1.0 - cap) * INJURY_SKILL
	s -= pain / 20.0
	if blood < max_blood * 0.55:
		s -= 2.0
	if prone:
		s -= 2.0
	return maxf(s, -3.0)


func pain_limit() -> float:
	return 100.0 * toughness


## What the body can still do for a skill (1 = all of it).
func _skill_cap(skill_name: String) -> float:
	var c := caps()
	match skill_name:
		"dodge":
			return float(c["walk"])
		"shield":
			return float(c["shield"])
		"unarmed":
			return maxf(float(c["arm_move:left"]), float(c["arm_move:right"]))
	if not weapon.is_empty() and weapon_def()["two_handed"]:
		return float(c["weapon_two"])
	return float(c["weapon_one"])


# ---------------------------------------------------------------- gear

func weapon_def() -> Dictionary:
	if weapon.is_empty():
		return {}
	return WeaponData.WEAPONS[weapon["id"]]


func weapon_skill() -> String:
	if weapon.is_empty():
		return "unarmed"
	return weapon_def()["skill"]


func can_use_weapon() -> bool:
	if weapon.is_empty():
		return false
	return float(caps()["weapon_two" if weapon_def()["two_handed"] else "weapon_one"]) > 0.0


func can_use_shield() -> bool:
	return not shield.is_empty() and float(caps()["shield"]) > 0.0


## Heavy armour makes dodging harder; heavier metals (copper) a little more.
func armor_dodge_penalty() -> float:
	if _dodge_pen >= 0.0:
		return _dodge_pen
	var total := 0.0
	for piece in armor:
		total += float(ArmorData.ARMOR[piece["id"]]["dodge_penalty"]) * Gear.load_factor("armour", piece)
	_dodge_pen = total
	return total


## True if metal armour covers the chest. Skilled fighters switch to thrusts
## and blunt blows against it.
func has_metal_torso() -> bool:
	for piece in armor:
		var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
		if ad["metal"] and ad["covers"].has("upper_body"):
			return true
	return false


## Sums up the armour for the off-screen quick tables: how much cutting and
## piercing force it stops on average over the whole body, and what share of
## blunt force gets through. Gaps and unarmoured parts count too, and so do
## the pieces' quality (a better fit covers more) and wear (a dented plate
## stops less, a torn sleeve nothing). Worked out again whenever a piece of
## armour crosses a condition step or comes off.
func compute_quick_armor() -> void:
	_dodge_pen = -1.0
	_armour_at = {}
	var total_w := 0.0
	var edge := 0.0
	var pierce := 0.0
	var transmit := 0.0
	for pid in BodyData.parts():
		var bp: Dictionary = BodyData.part(pid)
		var w := float(bp["hit_weight"])
		total_w += w
		var e := 0.0
		var p := 0.0
		var t := 1.0
		for piece in armor:
			var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
			var c := Gear.cover(piece, ad, bp["template"], pid)
			if c <= 0.0:
				continue
			var k := Gear.zone_factor(piece, pid)
			var mult := k
			if ad["metal"]:
				mult *= float(MaterialData.MATERIALS[piece["material"]]["armor"])
			e += c * float(ad["cut"]) * mult
			p += c * float(ad["pierce"]) * mult
			t *= 1.0 - c * float(ad["blunt_absorb"]) * k
		edge += w * e
		pierce += w * p
		transmit += w * t
	quick_armor = {"edge": edge / total_w, "pierce": pierce / total_w, "blunt": transmit / total_w}


# ---------------------------------------------------------------- body

## The armour pieces that cover body area `area` at all, outermost first
## (kept until the armour changes; torn spots are still listed).
func armour_at(area: String) -> Array:
	var list = _armour_at.get(area)
	if list != null:
		return list
	var template: String = BodyData.part(area)["template"]
	var out: Array = []
	for piece in armor:
		if ArmorData.ARMOR[piece["id"]]["covers"].has(template):
			out.append(piece)
	_armour_at[area] = out
	return out


## The hand that holds the weapon, and the one for the shield.
func main_side() -> String:
	return body.dominant


func off_side() -> String:
	return body.off_side()


## What the body can do, as numbers (see BodyFunctions.combat_caps). Worked
## out again after every wound.
func caps() -> Dictionary:
	if not _caps_ok or not body.changed.is_empty():
		_caps = BodyFunctions.combat_caps(body, _caps, body.changed)
		body.changed.clear()
		_caps_ok = true
	return _caps


## Call after changing the body.
func body_changed() -> void:
	_caps_ok = false


## This fight in the body's history (made when the first wound needs it).
func body_event(when := "a fight") -> int:
	if _event < 0 or body.event(_event).is_empty():
		_event = body.begin_event("wounds from " + when, when)
	return _event


func arm_works(side_word: String) -> bool:
	var c := caps()
	return float(c["grip_power:" + side_word]) >= GRIP_MIN and float(c["arm_move:" + side_word]) >= ARM_MIN


func leg_works(side_word: String) -> bool:
	var c := caps()
	return float(c["support:" + side_word]) >= STAND_MIN and float(c["stride:" + side_word]) >= STEP_MIN


func legs_work() -> bool:
	return leg_works("left") and leg_works("right")


## "left_arm", "right_leg"...
func limb_works(limb_id: String) -> bool:
	var side_word := limb_id.get_slice("_", 0)
	return arm_works(side_word) if limb_id.ends_with("arm") else leg_works(side_word)


## The body areas (of the 16) still there, in order, and their running total
## of hit weights (someone on the ground is hit in the head and body more).
func hit_ids() -> Array:
	_hit_table()
	return _hit_ids


func hit_cum() -> PackedFloat64Array:
	_hit_table()
	return _hit_cum


func _hit_table() -> void:
	var key := lost_parts.size() * 2 + (1 if prone else 0)
	if key == _hit_key:
		return
	_hit_key = key
	_hit_ids = []
	_hit_cum = PackedFloat64Array()
	var total := 0.0
	for pid in parts:
		if parts[pid]["severed"]:
			continue
		var bp: Dictionary = BodyData.part(pid)
		var w := float(bp["hit_weight"])
		if prone and bp["template"] in ["head", "neck", "upper_body"]:
			w *= 1.5
		total += w
		_hit_ids.append(pid)
		_hit_cum.append(total)


## Marks one of the 16 body areas as cut off, with everything hanging below
## it (for the 3D and the crowd). The body itself loses its parts in the
## combat rules (CombatResolver), which call this.
func sever(part_id: String) -> void:
	var to_remove := [part_id]
	to_remove.append_array(BodyData.descendants(part_id))
	for pid in to_remove:
		parts[pid]["severed"] = true
	lost_parts.append(part_id)


## Loses blood for one tick. Returns "faint", "die" or "".
func bleed_tick() -> String:
	if not alive or (bleed_rate <= 0.0 and artery_bleed <= 0.0):
		return ""
	blood -= bleed_rate + artery_bleed
	bleed_rate *= 0.99   # cuts clot: about half the bleeding stops every 35 seconds
	if blood <= max_blood * 0.15:
		return "die"
	if conscious and blood <= max_blood * 0.35:
		return "faint"
	return ""


# ---------------------------------------------------------------- text

static func with_article(word: String) -> String:
	if word.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"]:
		return "an " + word
	return "a " + word


static func skill_name(level: int) -> String:
	return SKILL_NAMES[clampi(level, 0, SKILL_NAMES.size() - 1)]


## "masterwork steel sword" (the quality word only from Q1 up).
func weapon_text() -> String:
	if weapon.is_empty():
		return "bare hands"
	return item_name("weapon", weapon)


func armor_text(piece: Dictionary) -> String:
	return item_name("armour", piece)


func shield_text() -> String:
	if shield.is_empty():
		return ""
	return item_name("shield", shield)


## The name of any piece of gear: "masterwork steel sword", "leather boots",
## "fine round shield".
static func item_name(kind: String, item: Dictionary) -> String:
	var t := ""
	match kind:
		"weapon":
			var wd: Dictionary = WeaponData.WEAPONS[item["id"]]
			t = "%s %s" % [MaterialData.MATERIALS[item["material"]]["name"], wd["name"]]
		"shield":
			t = ArmorData.SHIELDS[item["id"]]["name"]
		_:
			var ad: Dictionary = ArmorData.ARMOR[item["id"]]
			t = "%s %s" % [MaterialData.MATERIALS[item["material"]]["name"], ad["name"]] if ad["metal"] else ad["name"]
	return Gear.with_quality(t, item)


## A piece of gear with its rim and how worn it is, for the character sheet:
## "fine round shield with a steel rim: board damaged (55%)".
static func long_text(kind: String, item: Dictionary) -> String:
	var t := item_name(kind, item)
	if kind == "shield" and str(item.get("rim", "")) != "":
		t += " with %s rim" % with_article(MaterialData.MATERIALS[item["rim"]]["name"])
	var w := Gear.wear_text(kind, item)
	return t + (": " + w if w != "" else "")


## What wear did to everything still carried ("" if nothing shows).
func wear_text() -> String:
	var bits: Array[String] = []
	if not weapon.is_empty() and Gear.wear_text("weapon", weapon) != "":
		bits.append(long_text("weapon", weapon))
	if not shield.is_empty() and Gear.wear_text("shield", shield) != "":
		bits.append(long_text("shield", shield))
	for piece in armor:
		if Gear.wear_text("armour", piece) != "":
			bits.append(long_text("armour", piece))
	return "; ".join(bits)


func gear_text() -> String:
	var bits: Array[String] = [weapon_text()]
	if not shield.is_empty():
		bits.append(shield_text())
	for piece in armor:
		bits.append(armor_text(piece))
	if armor.is_empty():
		bits.append("no armour")
	return ", ".join(bits)


func skills_text() -> String:
	var bits: Array[String] = []
	var main := weapon_skill()
	bits.append("%s %s (%d)" % [main, skill_name(skill_level(main)), skill_level(main)])
	if not shield.is_empty():
		bits.append("shield %s (%d)" % [skill_name(skill_level("shield")), skill_level("shield")])
	bits.append("dodge %s (%d)" % [skill_name(skill_level("dodge")), skill_level("dodge")])
	return ", ".join(bits)


func build_text() -> String:
	var bits: Array[String] = []
	bits.append(_grade(strength, "very strong", "strong", "weak"))
	bits.append(_grade(agility, "very quick", "quick", "clumsy"))
	bits.append(_grade(toughness, "very tough", "tough", "frail"))
	var shown: Array[String] = []
	for b in bits:
		if b != "":
			shown.append(b)
	return ", ".join(shown) if not shown.is_empty() else "average build"


static func _grade(value: float, high2: String, high1: String, low: String) -> String:
	if value >= 1.25:
		return high2
	if value >= 1.1:
		return high1
	if value <= 0.88:
		return low
	return ""


func state_text() -> String:
	if not alive:
		return "dead (%s)" % cause_of_death
	if not conscious:
		return "unconscious"
	if prone:
		return "on the ground"
	return "standing"


func injury_text() -> String:
	var a := body.anatomy()
	var bits: Array[String] = []
	var counted := {}
	for pid in body.missing:
		if body.missing[pid] == pid:
			bits.append("lost the " + ("head" if pid == "neck" else a.part(pid)["name"]))
	for pid in body.tissue:
		if body.is_missing(pid):
			continue
		var p: Dictionary = a.part(pid)
		var st: Dictionary = body.tissue[pid]
		var side_word: String = p["side"] + " " if p["side"] != "" else ""
		if float(st.get("bone", 1.0)) <= 0.4:
			bits.append("broken " + side_word + BodyFunctions.tissue_label(body, pid, "bone"))
			counted[pid] = true
		if float(st.get("cord", 1.0)) <= 0.3:
			bits.append("spinal cord cut in the " + p["name"])
			counted[pid] = true
		for t in ["tendon", "ligament"]:
			if float(st.get(t, 1.0)) <= 0.3:
				bits.append("torn " + side_word + BodyFunctions.tissue_label(body, pid, t))
				counted[pid] = true
		if float(st.get("muscle", 1.0)) <= 0.25 and p["kind"] != "organ":
			bits.append("deep wound in the " + p["name"])
			counted[pid] = true
		for t in ["organ", "brain", "eye"]:
			if float(st.get(t, 1.0)) < 0.6:
				bits.append("wounded " + p["name"])
				counted[pid] = true
				break
	if paralysed:
		bits.append("legs paralysed")
	if alive:
		if artery_bleed > 0.5:
			bits.append("bleeding heavily")
		elif bleed_rate + artery_bleed > 0.2:
			bits.append("bleeding")
	var minor := 0
	for pid in body.tissue:
		if not body.is_missing(pid) and not counted.has(pid):
			minor += 1
	if minor > 0:
		bits.append("%d lightly hurt part%s" % [minor, "" if minor == 1 else "s"])
	if bits.is_empty():
		return "unhurt"
	return ", ".join(bits)
