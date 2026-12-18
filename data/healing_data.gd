class_name HealingData
extends RefCounted
## How an injury goes on after it happens (stage 2 of the full character
## model): healing, swelling, infection, bleeding after the fight, and what it
## leaves behind for good. body/healing.gd uses these numbers; time is in days.
##
## Change them freely, then run tests/body_tests.gd, or open the Character
## sheet and press "+1 day" or "+1 week" to watch a wound go its way.


## How each tissue heals.
##   days     days it takes to heal from destroyed to whole (it heals in a
##            straight line, so half the damage takes half as long)
##   severe   damage (0..1) from which the injury counts as severe
##   regain   how much of the damage comes back, by care: [no care, basic
##            care (cleaned, bandaged, splinted), a healer's care], first for
##            a light injury, then for a severe one. 1.0 = whole again.
##   swell    swelling: how much worse it gets in the first day, x the damage
##   lasting  what is left when it heals short of whole
##   chronic  pain that stays for good, for each 0.1 of damage that never heals
const TISSUES := {
	"skin":      {"days": 12.0, "severe": 0.6, "regain": [[1.0, 1.0, 1.0], [0.97, 0.98, 1.0]], "swell": 0.0,
			"lasting": "scarred"},
	"mucosa":    {"days": 8.0, "severe": 0.6, "regain": [[1.0, 1.0, 1.0], [0.95, 0.97, 1.0]], "swell": 0.05,
			"lasting": "scarred"},
	"fat":       {"days": 14.0, "severe": 0.7, "regain": [[1.0, 1.0, 1.0], [0.95, 0.97, 1.0]], "swell": 0.1,
			"lasting": "thin"},
	"muscle":    {"days": 40.0, "severe": 0.7, "regain": [[1.0, 1.0, 1.0], [0.8, 0.85, 0.92]], "swell": 0.25,
			"lasting": "weaker"},
	"tendon":    {"days": 150.0, "severe": 0.7, "regain": [[0.95, 0.97, 1.0], [0.45, 0.55, 0.8]], "swell": 0.1,
			"lasting": "weak and stiff", "chronic": 1.0},
	"ligament":  {"days": 120.0, "severe": 0.6, "regain": [[0.95, 0.97, 1.0], [0.55, 0.65, 0.8]], "swell": 0.25,
			"lasting": "loose", "chronic": 1.5},
	"cartilage": {"days": 150.0, "severe": 0.5, "regain": [[0.85, 0.9, 0.95], [0.5, 0.55, 0.65]], "swell": 0.2,
			"lasting": "stiff", "chronic": 2.0},
	"bone":      {"days": 70.0, "severe": 0.6, "regain": [[0.92, 0.97, 1.0], [0.75, 0.95, 0.98]], "swell": 0.1,
			"lasting": "badly set", "chronic": 0.5},
	"tooth":     {"days": 0.0, "severe": 0.5, "regain": [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0]], "swell": 0.0,
			"lasting": "broken"},
	"nerve":     {"days": 250.0, "severe": 0.6, "regain": [[1.0, 1.0, 1.0], [0.4, 0.45, 0.55]], "swell": 0.1,
			"lasting": "numb and weak", "chronic": 1.0},
	"cord":      {"days": 300.0, "severe": 0.4, "regain": [[0.9, 0.9, 0.95], [0.1, 0.1, 0.15]], "swell": 0.1,
			"lasting": "paralysed below"},
	"brain":     {"days": 120.0, "severe": 0.5, "regain": [[0.9, 0.95, 0.95], [0.3, 0.35, 0.4]], "swell": 0.1,
			"lasting": "slower"},
	"vessel":    {"days": 10.0, "severe": 0.7, "regain": [[1.0, 1.0, 1.0], [0.9, 0.95, 1.0]], "swell": 0.0,
			"lasting": "narrowed"},
	"eye":       {"days": 40.0, "severe": 0.5, "regain": [[0.9, 0.95, 1.0], [0.2, 0.3, 0.4]], "swell": 0.1,
			"lasting": "poor sight"},
	"ear":       {"days": 40.0, "severe": 0.5, "regain": [[0.9, 0.95, 1.0], [0.3, 0.35, 0.45]], "swell": 0.05,
			"lasting": "poor hearing"},
	"organ":     {"days": 40.0, "severe": 0.5, "regain": [[0.9, 0.95, 1.0], [0.6, 0.7, 0.8]], "swell": 0.05,
			"lasting": "weakened"},
}

## These never come back once destroyed (below DESTROYED_BELOW): a burst
## eye stays blind, a cut spinal cord stays cut.
const NO_REGROW := ["eye", "ear", "cord", "brain"]
const DESTROYED_BELOW := 0.05

## Care and activity, as the character sheet names them (in this order).
const CARE := ["none", "basic", "healer"]
const CARE_NAMES := ["No care", "Basic care", "A healer"]
const ACTIVITY := ["rest", "light", "normal", "hard"]
const ACTIVITY_NAMES := ["Bed rest", "Light work", "Normal work", "Hard work or fighting"]

## How fast wounds heal by activity (x the speed at light work).
const HEAL_SPEED := [1.25, 1.0, 0.8, 0.55]
## Tiredness each day by activity (minus = resting it off).
const FATIGUE := [-0.5, -0.25, 0.0, 0.25]
## Hard work on a hurt tendon, ligament, joint, bone or muscle (still under
## 80%): the chance each day that it gives way again, and how much it loses.
const SETBACK_CHANCE := 0.1
const SETBACK_LOSS := 0.1
const LOAD_TISSUES := ["tendon", "ligament", "cartilage", "bone", "muscle"]

## Bones only get the splint's benefit if they are splinted in the first
## days; later care only helps as much as no care.
const SPLINT_DAYS := 3.0

## Older bodies heal slower: from this age, 1% slower each year, never
## slower than half.
const AGE_SLOWS := 30

## A skin or lining wound is open (dirt can get in) while it is under this
## much of its health, and counts as an open wound from this much damage on.
const OPEN_BELOW := 0.85
const OPEN_DAMAGE := 0.25
## Kinds of injury that don't break the skin (blunt blows, twists).
const CLOSED_KINDS := ["bruise", "torn", "fracture", "shattered", "crushed", "knocked down", "knocked out",
		"sprain", "dislocation", "stretched", "overuse", "frostbite", "healed fracture",
		"badly set fracture", "bent", "short-sighted", "torn ligament, healed loose",
		"torn tendon, healed stiff"]
## A skin wound this deep (damage) leaves a scar.
const SCAR_DAMAGE := 0.3
## Healing to within this much of how it was before counts as healed fully;
## anything less leaves something for good ("badly set", "stiff"...).
const WHOLE_WITHIN := 0.05

## Infection.
##   wound      chance per day that an open wound gets infected, by care
##   organs     the same for pierced organs (gut wounds were the worst)
##   organ_care how much care lowers the organ chance
##   grow       how fast an infection grows per day, by care (a healer fights it)
##   organ_grow the same inside a pierced organ (hard to clean, even for a healer)
##   turns      chance per day that the body turns an infection round by itself
##              (organ_turns: inside a pierced organ)
##   heal       how fast it goes away once turned round (per day)
##   loss       tissue lost per day on the infected part at full infection
##   pain       pain at full infection
##   blood      from this much infection it spreads to the blood...
##   death      ...and kills with this chance per day, by care
const INFECTION := {
	"wound": [0.07, 0.025, 0.008],
	"organs": {"guts": 0.45, "stomach": 0.3, "bladder": 0.25, "lung": 0.08, "liver": 0.08,
			"kidney": 0.08, "spleen": 0.05},
	"organ_care": [1.0, 0.8, 0.45],
	"grow": [0.12, 0.07, -0.12],
	"organ_grow": [0.2, 0.15, 0.05],
	"turns": 0.18,
	"organ_turns": 0.08,
	"heal": 0.15,
	"loss": 0.05,
	"pain": 35.0,
	"blood": 0.9,
	"death": [0.35, 0.3, 0.15],
}

## Bleeding after the fight (shares of all their blood per hour).
##   clot     what is left of small bleeding after an hour without care
##   stop_hours  with care, how long (hours) the outside bleeding goes on
##            before pressure, a bandage or a tourniquet stops it
##   inner    what is left of bleeding inside (organs) after an hour: by care,
##            and with hard work
##   regrow   blood made again per day (more when resting)
##   faint, die  blood left at which they pass out, and die
const BLEEDING := {
	"clot": 0.5,
	"stop_hours": 0.15,
	"inner": [0.85, 0.85, 0.7],
	"inner_hard": 0.97,
	"regrow": 0.035,
	"faint": 0.35,
	"die": 0.15,
}
## From the combat rules' bleeding (blood per tick, of 100) to shares of blood
## per hour once the fight is over. Open arteries and stumps of whole limbs
## (from big_artery per tick up) keep bleeding until someone stops them; a
## lost finger or ear ("small") clots like a cut.
const FROM_FIGHT := {"bleed": 0.5, "artery": 0.4, "inner": 0.1, "big_artery": 1.0, "small": 0.12}

## Pain from wounds still healing: damage x the tissue's pain x this.
const PAIN_PER_DAMAGE := 3.0
const PAIN_MAX := 200.0

## Swelling: worst a day after the injury, gone after this many days.
const SWELL_PEAK_DAY := 1.0
const SWELL_GONE_DAY := 4.0


## Accidents that can happen outside a fight, for trying the course of an
## injury on the character sheet (and for the tests). One accident can hurt
## several tissues, and several parts.
##   name      what the history calls it
##   side      "main" (the favoured hand), "off", "any" (the side picked on the
##             sheet) or "" (unsided parts only)
##   injuries  [part template, tissue, condition after, kind, extra]
##             extra (optional): {"worsen": [days, loss per day]} for injuries
##             that get worse for a while (frostbite, crushing, burns), or
##             {"overuse": true} for strain that grows with work and heals with rest
##             part templates starting with "other:" are on the other side
##   bleed     (optional) bleeding it starts, share of blood per hour:
##             [outside (clots), open artery (needs care), inside]
const ACCIDENTS := {
	"sprained_ankle": {"name": "twisted an ankle on a stair", "side": "any",
		"injuries": [["ankle", "ligament", 0.45, "sprain"], ["ankle", "cartilage", 0.85, "bruise"],
			["ankle", "skin", 0.9, "bruise"]]},
	"dislocated_shoulder": {"name": "dislocated a shoulder in a fall", "side": "any",
		"injuries": [["shoulder", "ligament", 0.3, "dislocation"], ["shoulder", "cartilage", 0.65, "dislocation"],
			["shoulder", "nerve", 0.75, "stretched"], ["shoulder", "muscle", 0.8, "torn"]]},
	"open_fracture": {"name": "broke a forearm on the rocks (the bone came through)", "side": "any",
		"injuries": [["forearm", "skin", 0.3, "torn open"], ["forearm", "muscle", 0.55, "torn"],
			["forearm", "bone", 0.15, "open fracture"], ["forearm", "vessel", 0.6, "torn"]], "bleed": [0.15, 0.0, 0.0]},
	"crushed_hand": {"name": "a beam fell on a hand", "side": "main",
		"injuries": [["hand", "bone", 0.3, "crushed"], ["hand", "muscle", 0.5, "crushed", {"worsen": [2.0, 0.05]}],
			["hand", "tendon", 0.6, "crushed"], ["finger_middle", "bone", 0.3, "crushed"],
			["finger_ring", "bone", 0.35, "crushed"], ["hand", "skin", 0.7, "bruise"]]},
	"chisel_cut": {"name": "a chisel slipped into the hand", "side": "off",
		"injuries": [["hand", "skin", 0.45, "cut"], ["hand", "tendon", 0.2, "cut through"],
			["finger_index", "nerve", 0.4, "cut"], ["hand", "vessel", 0.7, "cut"]], "bleed": [0.06, 0.0, 0.0]},
	"forge_burn": {"name": "burned an arm at the forge", "side": "any",
		"injuries": [["forearm", "skin", 0.3, "burn", {"worsen": [1.0, 0.1]}], ["forearm", "fat", 0.7, "burn"]]},
	"frostbite": {"name": "frostbitten toes on a winter march", "side": "any",
		"injuries": [["toe_5", "skin", 0.4, "frostbite", {"worsen": [3.0, 0.08]}],
			["toe_4", "skin", 0.5, "frostbite", {"worsen": [3.0, 0.06]}],
			["toe_5", "muscle", 0.5, "frostbite", {"worsen": [3.0, 0.08]}],
			["toe_5", "vessel", 0.4, "frostbite", {"worsen": [3.0, 0.08]}]]},
	"ladder_fall": {"name": "fell from a ladder", "side": "any",
		"injuries": [["wrist", "bone", 0.35, "fracture"], ["wrist", "ligament", 0.7, "sprain"],
			["other:knee", "ligament", 0.6, "sprain"], ["other:knee", "skin", 0.8, "graze"],
			["head", "skin", 0.85, "bruise"]]},
	"sore_wrist": {"name": "a sore wrist from weeks of sawing", "side": "main",
		"injuries": [["wrist", "tendon", 0.75, "overuse", {"overuse": true}]]},
	"belly_stab": {"name": "stabbed in the belly in a tavern brawl", "side": "",
		"injuries": [["belly", "skin", 0.45, "stab"], ["belly", "muscle", 0.5, "stab"],
			["guts", "organ", 0.55, "pierced"]], "bleed": [0.06, 0.0, 0.03]},
}
