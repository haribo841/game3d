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

# Gear
var weapon := {}               # {"id": "sword", "material": "steel"}. Empty = nothing in hand.
var shield := {}               # {"id": "round_shield"}. Empty = none.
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
var lost_parts: Array[String] = []
var organ_wounds: Array[String] = []
var parts := {}                # part id -> {"severed": bool, "bone": "", "muscle": "", "wounds": int}

# Battle bookkeeping
var target: Soldier = null
var attackers := 0
var last_attacker: Soldier = null
var next_action_tick := 0
var in_focus := false
var finish_checked := false    # someone already decided whether to finish this soldier off
var kills := 0
var quick_armor := {"edge": 0.0, "pierce": 0.0, "blunt": 1.0}


func _init() -> void:
	for pid in BodyData.parts():
		parts[pid] = {"severed": false, "bone": "", "muscle": "", "wounds": 0}


func is_active() -> bool:
	return alive and conscious


func side_name() -> String:
	return SIDE_NAMES[side]


# ---------------------------------------------------------------- skills

func skill_level(skill_name: String) -> int:
	return int(skills.get(skill_name, 0))


## Skill after pain, blood loss and lying on the ground are counted.
func effective_skill(skill_name: String) -> float:
	var s := float(skill_level(skill_name))
	s -= pain / 20.0
	if blood < max_blood * 0.55:
		s -= 2.0
	if prone:
		s -= 2.0
	return maxf(s, -3.0)


func pain_limit() -> float:
	return 100.0 * toughness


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
	if weapon_def()["two_handed"]:
		return arm_works("left") and arm_works("right")
	return arm_works("right")


func can_use_shield() -> bool:
	return not shield.is_empty() and arm_works("left")


func armor_dodge_penalty() -> float:
	var total := 0.0
	for piece in armor:
		total += float(ArmorData.ARMOR[piece["id"]]["dodge_penalty"])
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
## blunt force gets through. Gaps and unarmoured parts count too.
func compute_quick_armor() -> void:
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
			var c: float = ad["covers"].get(bp["template"], 0.0)
			if c <= 0.0:
				continue
			var mult := 1.0
			if ad["metal"]:
				mult = float(MaterialData.MATERIALS[piece["material"]]["armor"])
			e += c * float(ad["cut"]) * mult
			p += c * float(ad["pierce"]) * mult
			t *= 1.0 - c * float(ad["blunt_absorb"])
		edge += w * e
		pierce += w * p
		transmit += w * t
	quick_armor = {"edge": edge / total_w, "pierce": pierce / total_w, "blunt": transmit / total_w}


# ---------------------------------------------------------------- body

func part_disabled(part_id: String) -> bool:
	var st: Dictionary = parts[part_id]
	return st["severed"] or st["bone"] != "" or st["muscle"] == "through"


func limb_works(limb_id: String) -> bool:
	for pid in BodyData.limb_parts(limb_id):
		if part_disabled(pid):
			return false
	return true


func arm_works(side_word: String) -> bool:
	return limb_works(side_word + "_arm")


func legs_work() -> bool:
	return not paralysed and limb_works("left_leg") and limb_works("right_leg")


## Cuts a part off, together with everything hanging below it.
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


func weapon_text() -> String:
	if weapon.is_empty():
		return "bare hands"
	var mat: Dictionary = MaterialData.MATERIALS[weapon["material"]]
	return "%s %s" % [mat["name"], weapon_def()["name"]]


func armor_text(piece: Dictionary) -> String:
	var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
	if ad["metal"]:
		return "%s %s" % [MaterialData.MATERIALS[piece["material"]]["name"], ad["name"]]
	return ad["name"]


func shield_text() -> String:
	if shield.is_empty():
		return ""
	return ArmorData.SHIELDS[shield["id"]]["name"]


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
	var bits: Array[String] = []
	for pid in lost_parts:
		var lost_name: String = "head" if pid == "neck" else BodyData.part(pid)["name"]
		bits.append("lost the " + lost_name)
	for pid in parts:
		var st: Dictionary = parts[pid]
		if st["severed"]:
			continue
		var bp: Dictionary = BodyData.part(pid)
		if st["bone"] != "":
			var bone: String = bp["bone_name"]
			if bp["side"] != "":
				bone = bp["side"] + " " + bone
			bits.append("broken " + bone)
		elif st["muscle"] == "through":
			bits.append("deep wound in the " + bp["name"])
	for organ in organ_wounds:
		bits.append("wounded " + organ)
	if paralysed:
		bits.append("legs paralysed")
	if alive:
		if artery_bleed > 0.5:
			bits.append("bleeding heavily")
		elif bleed_rate + artery_bleed > 0.2:
			bits.append("bleeding")
	var minor := 0
	for pid in parts:
		var st2: Dictionary = parts[pid]
		if not st2["severed"] and st2["bone"] == "" and st2["muscle"] != "through" and st2["wounds"] > 0:
			minor += 1
	if minor > 0:
		bits.append("%d lightly hurt part%s" % [minor, "" if minor == 1 else "s"])
	if bits.is_empty():
		return "unhurt"
	return ", ".join(bits)
