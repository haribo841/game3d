class_name HumanAnatomy
extends RefCounted
## The body plan of an adult human: every body part, what it is made of, what
## it hangs from, and what it is good for. This is the template; each person's
## own body (proportions, dominant hand, wounds, scars, lost parts) lives in a
## BodyProfile (body/body_profile.gd), and body/anatomy.gd turns this file
## into lookup tables. Another species would be another file like this one
## with its own parts, tissues and functions (see Anatomy.species_data).
##
## The combat dice use this body: a blow first lands on one of the 16 body
## areas of BodyData (armour covers those), then on a part of this body in
## that area, and cuts or crushes its tissues from the outside in.
## COMBAT_REGIONS says which part of this body each of those 16 areas is.
##
## All numbers are game units. Change them freely, then run
## tests/body_tests.gd (or open the Character sheet) to see what changes.


## Tissue kinds.
##   name        what the character sheet calls it
##   group       which of the spec's tissue families it belongs to
##   nerve_path  true = it carries the brain's signals (used for "control")
##   cut_resist  how hard one unit of thickness is to cut or pierce
##   bleed       blood lost per tick when it is cut (cut all the way through = double)
##   pain        pain when it is damaged (all the way through = double)
##   cut_loss    how much of its condition a cut all the way through takes
##   stab_loss   the same for a stab (a narrower wound)
##   spot        thin structures (nerves, vessels): the chance a blade that
##               cuts through the layers around them really crosses them
const TISSUES := {
	"skin":      {"name": "skin", "group": "skin and linings", "cut_resist": 1.0, "bleed": 0.02, "pain": 1.0, "cut_loss": 0.6, "stab_loss": 0.4},
	"mucosa":    {"name": "lining", "group": "skin and linings", "cut_resist": 0.5, "bleed": 0.04, "pain": 1.0, "cut_loss": 0.6, "stab_loss": 0.4},
	"fat":       {"name": "fat and fascia", "group": "fat and fascia", "cut_resist": 0.5, "bleed": 0.02, "pain": 1.0, "cut_loss": 0.5, "stab_loss": 0.3},
	"muscle":    {"name": "muscle", "group": "muscle", "cut_resist": 1.5, "bleed": 0.08, "pain": 4.0, "cut_loss": 0.85, "stab_loss": 0.6},
	"tendon":    {"name": "tendons", "group": "tendons and ligaments", "cut_resist": 2.5, "bleed": 0.01, "pain": 2.0, "cut_loss": 0.9, "stab_loss": 0.6},
	"ligament":  {"name": "ligaments", "group": "tendons and ligaments", "cut_resist": 2.5, "bleed": 0.01, "pain": 2.5, "cut_loss": 0.9, "stab_loss": 0.6},
	"cartilage": {"name": "cartilage and joint capsule", "group": "cartilage and joints", "cut_resist": 2.0, "bleed": 0.0, "pain": 2.0, "cut_loss": 0.7, "stab_loss": 0.5},
	"bone":      {"name": "bone", "group": "bone and teeth", "cut_resist": 4.0, "bleed": 0.03, "pain": 8.0, "cut_loss": 0.95, "stab_loss": 0.9},
	"tooth":     {"name": "teeth", "group": "bone and teeth", "cut_resist": 6.0, "bleed": 0.0, "pain": 6.0, "cut_loss": 0.3, "stab_loss": 0.2},
	"nerve":     {"name": "nerves", "group": "nerves", "nerve_path": true, "cut_resist": 1.0, "bleed": 0.01, "pain": 4.0, "cut_loss": 0.85, "stab_loss": 0.7, "spot": 0.3},
	"cord":      {"name": "spinal cord", "group": "nerves", "nerve_path": true, "cut_resist": 1.0, "bleed": 0.02, "pain": 10.0, "cut_loss": 0.9, "stab_loss": 0.8},
	"brain":     {"name": "brain tissue", "group": "nerves", "nerve_path": true, "cut_resist": 0.4, "bleed": 0.3, "pain": 0.0, "cut_loss": 0.9, "stab_loss": 0.9},
	"vessel":    {"name": "blood vessels", "group": "vessels and organs", "cut_resist": 1.0, "bleed": 0.15, "pain": 0.5, "cut_loss": 0.85, "stab_loss": 0.7, "spot": 0.4},
	"eye":       {"name": "eyeball", "group": "vessels and organs", "cut_resist": 0.5, "bleed": 0.02, "pain": 8.0, "cut_loss": 0.9, "stab_loss": 0.9},
	"ear":       {"name": "inner ear", "group": "vessels and organs", "cut_resist": 1.0, "bleed": 0.01, "pain": 5.0, "cut_loss": 0.8, "stab_loss": 0.8},
	"organ":     {"name": "organ tissue", "group": "vessels and organs", "cut_resist": 0.8, "bleed": 0.1, "pain": 6.0, "cut_loss": 0.7, "stab_loss": 0.6},
}


## Body parts. Parts with "sides": true exist twice, as left_<id> and right_<id>.
##   kind       segment, joint, digit, sense, bone, spine, organ, teeth (for the sheet)
##   parent     the part it hangs from or sits inside. Losing a part loses
##              everything that hangs from it ("connection").
##   internal   true = inside its parent: it can't be cut off by itself, and
##              a blow that gets through all the parent's layers goes on
##              into one of the parts inside it (picked by size)
##   nerve_from where its nerves come from, if not from its parent. Following
##              nerve_from (or else parent) from any part leads to the brain:
##              that is the path its "control" signal travels.
##   region     which of the 16 combat parts (BodyData) it belongs to
##   size       how big it is (how often a blow lands on it, for stage 2)
##   count      a part made of many alike pieces (teeth): they can be lost one by one
##   severable  a strong enough cut through all its layers takes it off
##   sever_extra extra force needed on top of cutting every layer
##   core       the bone at the middle of its parent (the spine in the neck):
##              to cut the parent off, the blade must cut through it too
##   artery     cutting through its vessels opens a big artery
##   bleed, pain  for organs: bleeding inside (never clots) and pain when
##              it is cut or pierced
##   deadly     an organ that stops working when it is cut or pierced at all
##   behind     where a blow that gets through this part goes on to, if it
##              has nothing inside it (through the eye into the brain)
##   tissues    from the outside in: [tissue, thickness, what the sheet calls it]
##   map        where the character sheet draws it: a list of
##              [view, x, y, w, h, shape, modes]. Views: "body" (200 x 420,
##              the person facing you, so their right side is on your left),
##              "head" (100 x 100), "hand" and "foot" (60 x 80 and 60 x 50).
##              Sided parts give the right side; the left is mirrored.
##              modes: which map modes show an internal part ("skeleton",
##              "organs", "nerves"); outside parts show in every mode.
const PARTS := [
	# ---------------------------------------------------------- head and neck
	{"id": "head", "name": "head", "kind": "segment", "parent": "neck", "nerve_from": "brain",
		"region": "head", "size": 4.0,
		"tissues": [["skin", 2, "scalp and face skin"], ["fat", 1], ["muscle", 1, "face muscles"],
			["vessel", 0.5], ["nerve", 0.5, "face nerves"]],
		"map": [["body", 84, 4, 32, 40, "oval"], ["head", 20, 5, 60, 80, "oval"]]},
	{"id": "skull", "name": "skull", "kind": "bone", "parent": "head", "internal": true,
		"region": "head", "size": 3.0,
		"tissues": [["bone", 7, "skull"]],
		"map": [["body", 86, 5, 28, 28, "oval", ["skeleton"]], ["head", 24, 6, 52, 50, "oval", ["skeleton"]]]},
	{"id": "brain", "name": "brain", "kind": "organ", "parent": "skull", "internal": true, "nerve_from": "",
		"region": "head", "size": 2.5,
		"deadly": true,
		"tissues": [["brain", 6, "brain"], ["vessel", 1, "brain vessels"]],
		"map": [["body", 89, 8, 22, 18, "oval", ["organs", "nerves"]], ["head", 30, 12, 40, 30, "oval", ["organs", "nerves"]]]},
	{"id": "eye", "name": "eye", "kind": "sense", "sides": true, "parent": "head", "nerve_from": "brain",
		"region": "head", "size": 0.3,
		"behind": "brain",
		"tissues": [["fat", 0.5, "eye socket"], ["eye", 2, "eyeball"], ["nerve", 0.5, "optic nerve"],
			["bone", 1, "eye socket bone"]],
		"map": [["body", 89, 19, 8, 5, "oval"], ["head", 30, 32, 14, 9, "oval"]]},
	{"id": "ear", "name": "ear", "kind": "sense", "sides": true, "parent": "head", "nerve_from": "brain",
		"region": "head", "size": 0.4,
		"severable": true, "sever_extra": 3.0,
		"behind": "skull",
		"tissues": [["skin", 1], ["cartilage", 1.5, "outer ear"], ["ear", 1, "inner ear"],
			["nerve", 0.3, "hearing nerve"]],
		"map": [["body", 80, 18, 5, 12, "oval"], ["head", 12, 34, 9, 20, "oval"]]},
	{"id": "nose", "name": "nose", "kind": "sense", "parent": "head", "nerve_from": "brain",
		"region": "head", "size": 0.5,
		"severable": true, "sever_extra": 3.0,
		"behind": "skull",
		"tissues": [["skin", 1], ["cartilage", 2, "nose cartilage"], ["nerve", 0.2, "smell nerve"], ["vessel", 0.3],
			["bone", 1, "nose bone"], ["mucosa", 1, "nose lining"]],
		"map": [["body", 96.5, 22, 7, 10, "box"], ["head", 44, 40, 12, 18, "box"]]},
	{"id": "jaw", "name": "jaw", "kind": "segment", "parent": "head", "nerve_from": "brain",
		"region": "head", "size": 1.5,
		"tissues": [["skin", 1], ["muscle", 2, "chewing muscles"], ["nerve", 0.3], ["bone", 4, "jawbone"],
			["cartilage", 0.5, "jaw joint"]],
		"map": [["body", 88, 34, 24, 10, "oval"], ["head", 30, 64, 40, 18, "oval"]]},
	{"id": "teeth_upper", "name": "upper teeth", "kind": "teeth", "parent": "head", "internal": true,
		"region": "head", "size": 0.3, "count": 16,
		"tissues": [["tooth", 1, "upper teeth"]],
		"map": [["body", 92, 35, 16, 3, "box", ["skeleton"]], ["head", 36, 62, 28, 5, "box", ["skeleton"]]]},
	{"id": "teeth_lower", "name": "lower teeth", "kind": "teeth", "parent": "jaw", "internal": true,
		"region": "head", "size": 0.3, "count": 16,
		"tissues": [["tooth", 1, "lower teeth"]],
		"map": [["body", 92, 39, 16, 3, "box", ["skeleton"]], ["head", 36, 72, 28, 5, "box", ["skeleton"]]]},
	{"id": "tongue", "name": "tongue", "kind": "organ", "parent": "jaw", "internal": true, "nerve_from": "brain",
		"region": "head", "size": 0.3,
		"bleed": 0.2, "pain": 8,
		"tissues": [["mucosa", 1], ["muscle", 3, "tongue muscle"], ["nerve", 0.3]],
		"map": [["body", 94, 36.5, 12, 3, "oval", ["organs"]], ["head", 40, 66, 20, 6, "oval", ["organs"]]]},
	{"id": "throat", "name": "throat", "kind": "organ", "parent": "neck", "internal": true, "nerve_from": "brain",
		"region": "neck", "size": 0.6,
		"bleed": 0.3, "pain": 10,
		"tissues": [["mucosa", 1, "throat lining"], ["muscle", 2, "swallowing muscles"],
			["cartilage", 2, "voice box and windpipe"], ["nerve", 0.3]],
		"map": [["body", 95, 42, 10, 14, "box", ["organs"]], ["head", 42, 85, 16, 14, "box", ["organs"]]]},
	{"id": "neck", "name": "neck", "kind": "segment", "parent": "chest", "nerve_from": "spine_neck",
		"region": "neck", "size": 2.0,
		"severable": true, "artery": true,
		"tissues": [["skin", 2], ["fat", 1], ["muscle", 6, "neck muscles"],
			["vessel", 1.5, "neck arteries and veins"], ["nerve", 0.5]],
		"map": [["body", 92, 43, 16, 14, "box"], ["head", 34, 82, 32, 18, "box"]]},
	{"id": "spine_neck", "name": "neck spine", "kind": "spine", "parent": "neck", "internal": true, "nerve_from": "brain",
		"region": "neck", "size": 0.8,
		"core": true,
		"tissues": [["bone", 6, "neck vertebrae"], ["ligament", 1, "spinal ligaments"], ["cartilage", 1, "discs"],
			["cord", 1.5, "spinal cord"]],
		"map": [["body", 97, 44, 6, 13, "box", ["skeleton", "nerves"]]]},

	# ------------------------------------------------- chest, belly and pelvis
	{"id": "chest", "name": "chest", "kind": "segment", "parent": "", "nerve_from": "spine_upper",
		"region": "upper_body", "size": 14.0,
		"tissues": [["skin", 2], ["fat", 3], ["muscle", 8, "chest and back muscles"], ["vessel", 0.5], ["nerve", 0.5]],
		"map": [["body", 70, 56, 60, 62, "box"]]},
	{"id": "sternum", "name": "breastbone", "kind": "bone", "parent": "chest", "internal": true,
		"region": "upper_body", "size": 1.5,
		"tissues": [["bone", 4.5, "breastbone"], ["cartilage", 1, "rib cartilage"]],
		"map": [["body", 95, 62, 10, 30, "box", ["skeleton"]]]},
	{"id": "ribs", "name": "ribs", "kind": "bone", "sides": true, "parent": "chest", "internal": true,
		"region": "upper_body", "size": 4.0,
		"tissues": [["nerve", 0.3], ["bone", 3.5, "ribs"], ["muscle", 1, "muscles between the ribs"]],
		"map": [["body", 74, 62, 20, 44, "ribs", ["skeleton"]]]},
	{"id": "spine_upper", "name": "upper back spine", "kind": "spine", "parent": "chest", "internal": true,
		"nerve_from": "spine_neck", "region": "upper_body", "size": 1.5,
		"tissues": [["bone", 6, "upper back vertebrae"], ["ligament", 1, "spinal ligaments"], ["cartilage", 1, "discs"],
			["cord", 1.5, "spinal cord"]],
		"map": [["body", 97, 57, 6, 61, "box", ["skeleton", "nerves"]]]},
	{"id": "heart", "name": "heart", "kind": "organ", "parent": "sternum", "internal": true,
		"region": "upper_body", "size": 1.0,
		"bleed": 3.0, "pain": 20,
		"deadly": true,
		"tissues": [["organ", 4, "heart muscle"], ["vessel", 2, "heart vessels"]],
		"map": [["body", 99, 72, 15, 18, "oval", ["organs"]]]},
	{"id": "lung", "name": "lung", "kind": "organ", "sides": true, "parent": "ribs", "internal": true,
		"region": "upper_body", "size": 4.0,
		"bleed": 0.8, "pain": 15,
		"tissues": [["organ", 5, "lung tissue"], ["mucosa", 1, "airways"], ["vessel", 1]],
		"map": [["body", 74, 60, 22, 46, "oval", ["organs"]]]},
	{"id": "diaphragm", "name": "diaphragm", "kind": "organ", "parent": "chest", "internal": true,
		"nerve_from": "spine_neck", "region": "upper_body", "size": 1.0,
		"bleed": 0.2, "pain": 10,
		"tissues": [["muscle", 2, "diaphragm muscle"], ["tendon", 0.5, "central tendon"]],
		"map": [["body", 74, 106, 52, 5, "box", ["organs"]]]},
	{"id": "belly", "name": "belly", "kind": "segment", "parent": "chest", "nerve_from": "spine_lower",
		"region": "lower_body", "size": 10.0,
		"severable": true, "sever_extra": 35.0,
		"tissues": [["skin", 2], ["fat", 5], ["muscle", 6, "belly muscles"], ["vessel", 0.5], ["nerve", 0.5]],
		"map": [["body", 74, 118, 52, 40, "box"]]},
	{"id": "liver", "name": "liver", "kind": "organ", "parent": "belly", "internal": true,
		"region": "lower_body", "size": 2.0,
		"bleed": 1.5, "pain": 15,
		"tissues": [["organ", 4, "liver tissue"], ["vessel", 1.5]],
		"map": [["body", 76, 111, 30, 18, "oval", ["organs"]]]},
	{"id": "stomach", "name": "stomach", "kind": "organ", "parent": "belly", "internal": true,
		"region": "lower_body", "size": 1.2,
		"bleed": 0.5, "pain": 20,
		"tissues": [["mucosa", 1, "stomach lining"], ["organ", 2, "stomach wall"], ["vessel", 0.5]],
		"map": [["body", 104, 114, 18, 16, "oval", ["organs"]]]},
	{"id": "spleen", "name": "spleen", "kind": "organ", "parent": "belly", "internal": true,
		"region": "lower_body", "size": 0.6,
		"bleed": 1.2, "pain": 12,
		"tissues": [["organ", 2, "spleen tissue"], ["vessel", 1]],
		"map": [["body", 119, 112, 8, 13, "oval", ["organs"]]]},
	{"id": "guts", "name": "guts", "kind": "organ", "parent": "belly", "internal": true,
		"region": "lower_body", "size": 4.0,
		"bleed": 0.4, "pain": 20,
		"tissues": [["mucosa", 1, "gut lining"], ["organ", 3, "gut wall"], ["vessel", 0.5]],
		"map": [["body", 89, 130, 22, 28, "box", ["organs"]]]},
	{"id": "kidney", "name": "kidney", "kind": "organ", "sides": true, "parent": "belly", "internal": true,
		"region": "lower_body", "size": 0.6,
		"bleed": 0.8, "pain": 15,
		"tissues": [["organ", 3, "kidney tissue"], ["vessel", 1]],
		"map": [["body", 79, 131, 9, 15, "oval", ["organs"]]]},
	{"id": "spine_lower", "name": "lower back spine", "kind": "spine", "parent": "belly", "internal": true,
		"nerve_from": "spine_upper", "region": "lower_body", "size": 1.5,
		"core": true,
		"tissues": [["bone", 7, "lower back vertebrae"], ["ligament", 1.5, "spinal ligaments"], ["cartilage", 1.5, "discs"],
			["cord", 1, "spinal cord"]],
		"map": [["body", 97, 118, 6, 40, "box", ["skeleton", "nerves"]]]},
	{"id": "pelvis", "name": "pelvis", "kind": "segment", "parent": "belly", "nerve_from": "sacrum",
		"region": "lower_body", "size": 8.0,
		"tissues": [["skin", 2], ["fat", 4], ["muscle", 8, "hip and buttock muscles"], ["vessel", 1],
			["nerve", 0.5], ["bone", 6, "pelvic bone"]],
		"map": [["body", 72, 158, 56, 24, "box"]]},
	{"id": "bladder", "name": "bladder", "kind": "organ", "parent": "pelvis", "internal": true, "nerve_from": "sacrum",
		"region": "lower_body", "size": 0.6,
		"bleed": 0.3, "pain": 10,
		"tissues": [["mucosa", 0.5, "bladder lining"], ["organ", 1.5, "bladder wall"]],
		"map": [["body", 92, 163, 16, 12, "oval", ["organs"]]]},
	{"id": "sacrum", "name": "sacrum", "kind": "spine", "parent": "pelvis", "internal": true, "nerve_from": "spine_lower",
		"region": "lower_body", "size": 0.8,
		"tissues": [["nerve", 1, "lower nerve roots"], ["bone", 5, "sacrum and tailbone"], ["ligament", 1]],
		"map": [["body", 95, 159, 10, 17, "box", ["skeleton", "nerves"]]]},

	# ------------------------------------------------------ arms and hands
	{"id": "shoulder", "name": "shoulder", "kind": "joint", "sides": true, "parent": "chest", "nerve_from": "spine_neck",
		"region": "upper_arm", "size": 2.0,
		"severable": true, "sever_extra": 4.0,
		"tissues": [["skin", 1], ["fat", 1], ["muscle", 4, "shoulder muscles"], ["tendon", 1, "rotator cuff tendons"],
			["ligament", 1.5, "shoulder ligaments"], ["cartilage", 1, "shoulder joint"], ["nerve", 0.5, "arm nerves"], ["vessel", 0.5],
			["bone", 3, "collarbone and shoulder blade"]],
		"map": [["body", 55, 55, 17, 17, "oval"]]},
	{"id": "upper_arm", "name": "upper arm", "kind": "segment", "sides": true, "parent": "shoulder",
		"region": "upper_arm", "size": 4.5,
		"severable": true, "artery": true,
		"tissues": [["skin", 2], ["fat", 3], ["muscle", 8, "biceps and triceps"], ["nerve", 0.5, "arm nerves"],
			["vessel", 1, "arm artery"], ["bone", 6, "upper arm bone"]],
		"map": [["body", 51, 71, 17, 51, "box"]]},
	{"id": "elbow", "name": "elbow", "kind": "joint", "sides": true, "parent": "upper_arm",
		"region": "lower_arm", "size": 1.5,
		"severable": true, "sever_extra": 4.0,
		"tissues": [["skin", 1], ["fat", 0.5], ["tendon", 1], ["ligament", 1.5, "elbow ligaments"],
			["cartilage", 1, "elbow joint"], ["nerve", 0.5, "arm nerves"], ["vessel", 0.5], ["bone", 3, "elbow bones"]],
		"map": [["body", 50, 121, 16, 13, "oval"]]},
	{"id": "forearm", "name": "forearm", "kind": "segment", "sides": true, "parent": "elbow",
		"region": "lower_arm", "size": 3.5,
		"severable": true,
		"tissues": [["skin", 2], ["fat", 2], ["muscle", 6, "forearm muscles"], ["tendon", 1, "forearm tendons"],
			["nerve", 0.5, "arm nerves"], ["vessel", 0.7], ["bone", 5, "forearm bones"]],
		"map": [["body", 47, 133, 16, 47, "box"]]},
	{"id": "wrist", "name": "wrist", "kind": "joint", "sides": true, "parent": "forearm",
		"region": "lower_arm", "size": 1.0,
		"severable": true, "sever_extra": 4.0,
		"tissues": [["skin", 1], ["tendon", 1.5, "wrist tendons"], ["ligament", 1.5, "wrist ligaments"], ["cartilage", 1, "wrist joint"],
			["nerve", 0.5, "hand nerves"], ["vessel", 0.5], ["bone", 2, "wrist bones"]],
		"map": [["body", 45, 179, 16, 9, "oval"], ["hand", 17, 66, 26, 11, "oval"]]},
	{"id": "hand", "name": "hand", "kind": "segment", "sides": true, "parent": "wrist",
		"region": "hand", "size": 1.5,
		"severable": true,
		"tissues": [["skin", 2, "palm skin"], ["fat", 1], ["muscle", 2, "hand muscles"], ["tendon", 1, "finger tendons"],
			["nerve", 0.5, "hand nerves"], ["vessel", 0.4], ["bone", 3, "hand bones"]],
		"map": [["body", 43, 187, 18, 19, "box"], ["hand", 12, 36, 34, 31, "box"]]},
	{"id": "thumb", "name": "thumb", "kind": "digit", "sides": true, "parent": "hand",
		"region": "hand", "size": 0.3,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.8], ["ligament", 0.5], ["cartilage", 0.4, "knuckle joints"],
			["nerve", 0.3], ["vessel", 0.2], ["bone", 1.5, "thumb bones"]],
		"map": [["body", 37, 189, 6, 13, "box"], ["hand", 1, 42, 10, 22, "box"]]},
	{"id": "finger_index", "name": "index finger", "kind": "digit", "sides": true, "parent": "hand",
		"region": "hand", "size": 0.2,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.8], ["ligament", 0.5], ["cartilage", 0.4, "knuckle joints"],
			["nerve", 0.3], ["vessel", 0.2], ["bone", 1.2, "finger bones"]],
		"map": [["body", 43, 206, 4.2, 14, "box"], ["hand", 13, 11, 7.5, 25, "box"]]},
	{"id": "finger_middle", "name": "middle finger", "kind": "digit", "sides": true, "parent": "hand",
		"region": "hand", "size": 0.2,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.8], ["ligament", 0.5], ["cartilage", 0.4, "knuckle joints"],
			["nerve", 0.3], ["vessel", 0.2], ["bone", 1.2, "finger bones"]],
		"map": [["body", 47.5, 206, 4.2, 16, "box"], ["hand", 21.5, 5, 7.5, 31, "box"]]},
	{"id": "finger_ring", "name": "ring finger", "kind": "digit", "sides": true, "parent": "hand",
		"region": "hand", "size": 0.2,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.8], ["ligament", 0.5], ["cartilage", 0.4, "knuckle joints"],
			["nerve", 0.3], ["vessel", 0.2], ["bone", 1.2, "finger bones"]],
		"map": [["body", 52, 206, 4.2, 14, "box"], ["hand", 30, 9, 7.5, 27, "box"]]},
	{"id": "finger_little", "name": "little finger", "kind": "digit", "sides": true, "parent": "hand",
		"region": "hand", "size": 0.15,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.7], ["ligament", 0.4], ["cartilage", 0.3, "knuckle joints"],
			["nerve", 0.3], ["vessel", 0.2], ["bone", 1.0, "finger bones"]],
		"map": [["body", 56.5, 206, 4, 11, "box"], ["hand", 38.5, 17, 6.5, 19, "box"]]},

	# ------------------------------------------------------- legs and feet
	{"id": "hip", "name": "hip", "kind": "joint", "sides": true, "parent": "pelvis", "nerve_from": "spine_lower",
		"region": "upper_leg", "size": 2.0,
		"severable": true, "sever_extra": 4.0,
		"tissues": [["skin", 1], ["fat", 2], ["muscle", 4, "hip muscles"], ["tendon", 1],
			["ligament", 2, "hip ligaments"], ["cartilage", 1.5, "hip joint"], ["nerve", 0.5, "leg nerves"], ["vessel", 0.7],
			["bone", 4, "hip socket and thigh-bone head"]],
		"map": [["body", 76, 176, 22, 18, "oval"]]},
	{"id": "thigh", "name": "thigh", "kind": "segment", "sides": true, "parent": "hip",
		"region": "upper_leg", "size": 7.0,
		"severable": true, "artery": true,
		"tissues": [["skin", 2], ["fat", 5], ["muscle", 12, "thigh muscles"], ["nerve", 0.7, "leg nerves"],
			["vessel", 1.2, "thigh artery"], ["bone", 8, "thigh bone"]],
		"map": [["body", 76, 192, 22, 76, "box"]]},
	{"id": "knee", "name": "knee", "kind": "joint", "sides": true, "parent": "thigh",
		"region": "upper_leg", "size": 1.8,
		"severable": true, "sever_extra": 4.0,
		"tissues": [["skin", 1], ["fat", 0.5], ["tendon", 1.2, "kneecap tendon"], ["ligament", 2, "knee ligaments"],
			["cartilage", 2, "knee cartilage"], ["nerve", 0.4, "leg nerves"], ["vessel", 0.5], ["bone", 3, "kneecap"]],
		"map": [["body", 77, 266, 20, 17, "oval"]]},
	{"id": "shin", "name": "shin", "kind": "segment", "sides": true, "parent": "knee",
		"region": "lower_leg", "size": 5.0,
		"severable": true,
		"tissues": [["skin", 2], ["fat", 2], ["muscle", 8, "calf muscles"], ["tendon", 1, "heel tendon"],
			["nerve", 0.5, "leg nerves"], ["vessel", 0.7], ["bone", 6, "shin bones"]],
		"map": [["body", 78, 282, 18, 76, "box"]]},
	{"id": "ankle", "name": "ankle", "kind": "joint", "sides": true, "parent": "shin",
		"region": "lower_leg", "size": 1.0,
		"severable": true, "sever_extra": 4.0,
		"tissues": [["skin", 1], ["tendon", 1], ["ligament", 2, "ankle ligaments"], ["cartilage", 1, "ankle joint"],
			["nerve", 0.4, "foot nerves"], ["vessel", 0.4], ["bone", 2.5, "ankle bones"]],
		"map": [["body", 78, 357, 18, 11, "oval"], ["foot", 20, 40, 21, 9, "oval"]]},
	{"id": "foot", "name": "foot", "kind": "segment", "sides": true, "parent": "ankle",
		"region": "foot", "size": 2.0,
		"severable": true,
		"tissues": [["skin", 2, "sole skin"], ["fat", 1.5, "sole pad"], ["muscle", 2, "foot muscles"], ["tendon", 1],
			["ligament", 1, "arch ligaments"], ["nerve", 0.4, "foot nerves"], ["vessel", 0.4], ["bone", 4, "foot bones"]],
		"map": [["body", 74, 367, 24, 23, "box"], ["foot", 13, 14, 34, 27, "box"]]},
	{"id": "big_toe", "name": "big toe", "kind": "digit", "sides": true, "parent": "foot",
		"region": "foot", "size": 0.2,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.6], ["ligament", 0.4], ["cartilage", 0.3],
			["nerve", 0.2], ["vessel", 0.2], ["bone", 1.5, "big toe bones"]],
		"map": [["body", 91, 390, 7, 10, "box"], ["foot", 38, 1, 9, 14, "box"]]},
	{"id": "toe_2", "name": "second toe", "kind": "digit", "sides": true, "parent": "foot",
		"region": "foot", "size": 0.1,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.4], ["ligament", 0.3], ["cartilage", 0.2],
			["nerve", 0.2], ["vessel", 0.1], ["bone", 1, "toe bones"]],
		"map": [["body", 86.3, 390, 4.4, 9, "box"], ["foot", 30, 3, 7, 12, "box"]]},
	{"id": "toe_3", "name": "middle toe", "kind": "digit", "sides": true, "parent": "foot",
		"region": "foot", "size": 0.1,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.4], ["ligament", 0.3], ["cartilage", 0.2],
			["nerve", 0.2], ["vessel", 0.1], ["bone", 1, "toe bones"]],
		"map": [["body", 81.7, 390, 4.4, 8, "box"], ["foot", 23, 5, 6.5, 10.5, "box"]]},
	{"id": "toe_4", "name": "fourth toe", "kind": "digit", "sides": true, "parent": "foot",
		"region": "foot", "size": 0.1,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.4], ["ligament", 0.3], ["cartilage", 0.2],
			["nerve", 0.2], ["vessel", 0.1], ["bone", 1, "toe bones"]],
		"map": [["body", 77.6, 390, 4, 7, "box"], ["foot", 16.5, 7.5, 6, 9, "box"]]},
	{"id": "toe_5", "name": "little toe", "kind": "digit", "sides": true, "parent": "foot",
		"region": "foot", "size": 0.1,
		"severable": true, "sever_extra": 3.0,
		"tissues": [["skin", 1], ["tendon", 0.3], ["ligament", 0.3], ["cartilage", 0.2],
			["nerve", 0.2], ["vessel", 0.1], ["bone", 0.8, "toe bones"]],
		"map": [["body", 74, 390, 3.6, 6, "box"], ["foot", 10.5, 10.5, 5.5, 7, "box"]]},
]


## How much each tissue matters for a kind of work. A tissue at condition c
## takes away weight x (1 - c): a cut tendon (weight 0.9) nearly stops a
## finger, scraped skin (0.1) hardly matters. Tissues a part doesn't have
## don't count.
const MOTOR := {"bone": 0.8, "muscle": 0.7, "tendon": 0.9, "ligament": 0.6, "cartilage": 0.4,
		"nerve": 1.0, "vessel": 0.3, "skin": 0.1, "fat": 0.05}
const FINE := {"bone": 0.8, "muscle": 0.6, "tendon": 0.95, "ligament": 0.6, "cartilage": 0.5,
		"nerve": 1.0, "vessel": 0.3, "skin": 0.35, "fat": 0.05}
const LOAD := {"bone": 1.0, "ligament": 0.85, "cartilage": 0.7, "muscle": 0.5, "tendon": 0.7,
		"nerve": 0.7, "vessel": 0.2, "skin": 0.15, "fat": 0.05}
const ORGAN := {"organ": 1.0, "mucosa": 0.7, "vessel": 0.5, "muscle": 0.8}


## Body functions: what the parts do together. Each is graded from 0 to 1.
##   group       where the sheet lists it
##   sided       true = one for each side ("grip_power:left", "grip_power:right")
##   parts       the parts that do the work, with their share. In a sided
##               function a sided part means the part on that side; in the
##               others it means both sides (each eye counts by itself).
##   needs       parts it can't do without: each takes away weight x (1 - its
##               condition) from the whole function. A number, or
##               {"w": weight, "tissues": {...}} to look only at some tissues.
##   tissues     which tissues matter (see MOTOR above)
##   nerve       true = every part doing the work must get the brain's signal:
##               the weakest nerve on its way to the brain counts too
##   spare       how well the rest covers for a lost part (0 = not at all,
##               1 = fully): one eye still sees fairly well
##   floor       what is left even if every part is gone (other organs help)
##   chain       the parts are links of a chain: a broken link stops more than
##               its share. A number (every part, by its share) or
##               {part: weight}. Each takes away weight x (1 - its capacity).
const FUNCTIONS := {
	"grip_power": {"name": "power grip", "group": "Arms and hands", "sided": true,
		"hint": "Holding a weapon, a hammer or a rope tight.",
		"parts": {"hand": 3.0, "thumb": 2.0, "finger_index": 1.3, "finger_middle": 1.5, "finger_ring": 1.2, "finger_little": 1.0},
		"needs": {"wrist": 0.7, "forearm": 0.9}, "chain": {"hand": 0.7}, "tissues": MOTOR, "nerve": true},
	"grip_precision": {"name": "precision grip", "group": "Arms and hands", "sided": true,
		"hint": "Pinching and fine work: a needle, a chisel, a pen.",
		"parts": {"thumb": 4.0, "finger_index": 3.0, "finger_middle": 1.5, "finger_ring": 0.5, "finger_little": 0.3, "hand": 0.7},
		"needs": {"thumb": 0.5, "wrist": 0.5, "forearm": 0.6}, "tissues": FINE, "nerve": true},
	"touch": {"name": "feeling in the hand", "group": "Arms and hands", "sided": true,
		"hint": "Feeling what the hand holds.",
		"parts": {"hand": 2.0, "thumb": 1.0, "finger_index": 1.2, "finger_middle": 1.0, "finger_ring": 0.8, "finger_little": 0.6},
		"tissues": {"skin": 0.6, "nerve": 1.0}, "nerve": true},
	"brace": {"name": "leaning on the hand", "group": "Arms and hands", "sided": true,
		"hint": "Pushing, leaning, crawling, getting up from the ground.",
		"parts": {"hand": 3.0, "wrist": 2.0, "thumb": 0.3, "finger_index": 0.3, "finger_middle": 0.3, "finger_ring": 0.2, "finger_little": 0.2},
		"needs": {"forearm": 0.8, "elbow": 0.6}, "chain": {"hand": 0.6, "wrist": 0.6}, "tissues": LOAD, "nerve": true},
	"arm_move": {"name": "arm movement", "group": "Arms and hands", "sided": true,
		"hint": "Lifting, reaching, swinging.",
		"parts": {"shoulder": 3.0, "upper_arm": 3.0, "elbow": 2.0, "forearm": 1.5},
		"chain": 0.7, "tissues": MOTOR, "nerve": true},
	"support": {"name": "bearing weight", "group": "Legs", "sided": true,
		"hint": "Standing on this leg.",
		"parts": {"hip": 2.0, "thigh": 2.0, "knee": 2.0, "shin": 2.0, "ankle": 1.5, "foot": 1.5},
		"needs": {"pelvis": 0.6}, "chain": 0.85, "tissues": LOAD, "nerve": true},
	"stride": {"name": "leg movement", "group": "Legs", "sided": true,
		"hint": "Stepping, pushing off, kicking.",
		"parts": {"hip": 2.5, "thigh": 2.5, "knee": 2.0, "shin": 1.5, "ankle": 1.5, "foot": 1.0,
			"big_toe": 0.5, "toe_2": 0.15, "toe_3": 0.1, "toe_4": 0.1, "toe_5": 0.1},
		"needs": {"pelvis": 0.5}, "tissues": MOTOR, "nerve": true,
		"chain": {"hip": 0.8, "thigh": 0.8, "knee": 0.8, "shin": 0.7, "ankle": 0.7, "foot": 0.5}},
	"balance": {"name": "balance", "group": "Legs",
		"hint": "Feet, ankles and the inner ears keep you upright.",
		"parts": {"foot": 2.0, "ankle": 1.5, "big_toe": 0.5, "ear": 1.5},
		"tissues": {"bone": 0.6, "ligament": 0.7, "cartilage": 0.4, "muscle": 0.4, "tendon": 0.5, "nerve": 0.9,
			"ear": 1.0, "skin": 0.1},
		"nerve": true, "spare": 0.25},
	"back": {"name": "back and trunk strength", "group": "Trunk",
		"hint": "Bending, lifting, carrying.",
		"parts": {"spine_lower": 3.0, "belly": 2.0, "pelvis": 2.0, "spine_upper": 1.0, "chest": 1.0},
		"chain": {"spine_lower": 0.7},
		"tissues": {"bone": 0.9, "muscle": 0.8, "ligament": 0.7, "cartilage": 0.6, "tendon": 0.6, "nerve": 0.8,
			"cord": 0.5, "skin": 0.1, "fat": 0.05},
		"nerve": true},
	"sight": {"name": "sight", "group": "Senses",
		"hint": "Each eye adds its own share.",
		"parts": {"eye": 1.0}, "tissues": {"eye": 1.0, "nerve": 1.0, "fat": 0.1}, "nerve": true, "spare": 0.3},
	"hearing": {"name": "hearing", "group": "Senses",
		"parts": {"ear": 1.0}, "tissues": {"ear": 1.0, "nerve": 1.0, "cartilage": 0.15, "skin": 0.05},
		"nerve": true, "spare": 0.3},
	"smell": {"name": "smell", "group": "Senses",
		"parts": {"nose": 1.0}, "tissues": {"mucosa": 1.0, "nerve": 1.0, "cartilage": 0.2, "bone": 0.2},
		"nerve": true},
	"speech": {"name": "speech", "group": "Head and mouth",
		"parts": {"tongue": 3.0, "throat": 3.0, "jaw": 2.0, "teeth_upper": 0.5, "teeth_lower": 0.5},
		"tissues": {"muscle": 0.9, "cartilage": 0.9, "mucosa": 0.4, "bone": 0.5, "nerve": 1.0, "tooth": 0.6,
			"ligament": 0.3, "skin": 0.1},
		"nerve": true},
	"chewing": {"name": "chewing", "group": "Head and mouth",
		"parts": {"jaw": 3.0, "teeth_upper": 3.0, "teeth_lower": 3.0, "tongue": 1.0},
		"tissues": {"bone": 0.9, "muscle": 0.8, "tooth": 1.0, "cartilage": 0.6, "nerve": 0.8, "mucosa": 0.3, "skin": 0.1},
		"nerve": true},
	"swallowing": {"name": "swallowing", "group": "Head and mouth",
		"parts": {"throat": 3.0, "tongue": 1.0},
		"tissues": {"muscle": 0.9, "mucosa": 0.7, "cartilage": 0.4, "nerve": 1.0}, "nerve": true},
	"breathing": {"name": "breathing", "group": "Inside", "vital": true,
		"parts": {"lung": 1.0}, "spare": 0.3,
		"needs": {"throat": {"w": 1.0, "tissues": {"cartilage": 1.0, "mucosa": 0.5}},
			"diaphragm": 0.8, "ribs": 0.15,
			"spine_neck": {"w": 1.0, "tissues": {"cord": 1.0}}},
		"tissues": {"organ": 1.0, "mucosa": 0.5, "vessel": 0.4, "muscle": 0.8, "tendon": 0.5, "bone": 0.6,
			"cartilage": 0.5}},
	"circulation": {"name": "heartbeat", "group": "Inside", "vital": true,
		"parts": {"heart": 1.0}, "tissues": {"organ": 1.0, "vessel": 0.8}},
	"consciousness": {"name": "awareness", "group": "Inside", "vital": true,
		"hint": "Thinking, staying awake, steering the body.",
		"parts": {"brain": 1.0}, "tissues": {"brain": 1.0, "vessel": 0.6}},
	"digestion": {"name": "digestion", "group": "Inside",
		"parts": {"stomach": 2.0, "guts": 3.0, "liver": 1.0}, "tissues": ORGAN},
	"filtering": {"name": "cleaning the blood", "group": "Inside",
		"hint": "The kidneys; one is nearly enough.",
		"parts": {"kidney": 1.0}, "needs": {"liver": 0.3}, "tissues": ORGAN, "spare": 0.6},
	"bladder": {"name": "bladder control", "group": "Inside",
		"parts": {"bladder": 1.0}, "needs": {"sacrum": {"w": 0.9, "tissues": {"nerve": 1.0}}}, "tissues": ORGAN},
	"immunity": {"name": "fighting sickness", "group": "Inside",
		"hint": "The spleen; other organs take over part of its work.",
		"parts": {"spleen": 1.0}, "tissues": ORGAN, "floor": 0.6},
}


## Activities: what a person can do, made of body functions. "main" and
## "off" mean the dominant hand and the other one.
##   uses      function -> weight
##   strict    0 = the average counts, 1 = only the weakest function counts
##   requires  function -> the least it must reach, or the activity is impossible
##             (the combat rules use the same: below it a soldier drops the weapon)
const ACTIVITIES := {
	"walk": {"name": "walk",
		"uses": {"support:left": 1.2, "support:right": 1.2, "stride:left": 1.2, "stride:right": 1.2, "balance": 1.0},
		"strict": 0.6},
	"run": {"name": "run",
		"uses": {"support:left": 1.2, "support:right": 1.2, "stride:left": 1.2, "stride:right": 1.2, "balance": 1.0},
		"strict": 0.85,
		"requires": {"support:left": 0.5, "support:right": 0.5, "stride:left": 0.4, "stride:right": 0.4}},
	"weapon_one": {"name": "fight with a one-handed weapon",
		"uses": {"grip_power:main": 2.0, "arm_move:main": 2.0, "balance": 1.0, "sight": 1.0,
			"stride:left": 0.5, "stride:right": 0.5},
		"strict": 0.5, "requires": {"grip_power:main": 0.55, "arm_move:main": 0.5}},
	"weapon_two": {"name": "fight with a two-handed weapon",
		"uses": {"grip_power:left": 1.5, "grip_power:right": 1.5, "arm_move:left": 1.0, "arm_move:right": 1.0,
			"balance": 1.0, "sight": 0.7},
		"strict": 0.6, "requires": {"grip_power:left": 0.55, "grip_power:right": 0.55,
			"arm_move:left": 0.5, "arm_move:right": 0.5}},
	"shield": {"name": "hold a shield",
		"uses": {"grip_power:off": 1.5, "arm_move:off": 2.0, "brace:off": 0.5},
		"strict": 0.5, "requires": {"grip_power:off": 0.55, "arm_move:off": 0.5}},
	"heavy_work": {"name": "heavy work (carry, saw, dig)",
		"uses": {"grip_power:left": 1.0, "grip_power:right": 1.0, "arm_move:left": 1.0, "arm_move:right": 1.0,
			"back": 2.0, "support:left": 0.7, "support:right": 0.7, "breathing": 0.7},
		"strict": 0.45},
	"fine_work": {"name": "fine handwork (carve, sew, write)",
		"uses": {"grip_precision:main": 3.0, "grip_precision:off": 1.0, "touch:main": 1.0, "sight": 1.5},
		"strict": 0.35},
	"seated_work": {"name": "seated work (mend, sort, cook)",
		"uses": {"grip_precision:main": 1.5, "grip_power:main": 1.0, "grip_power:off": 0.7, "sight": 1.0, "back": 0.5},
		"strict": 0.3},
	"watch": {"name": "keep watch",
		"uses": {"sight": 2.0, "hearing": 1.5, "consciousness": 1.0}, "strict": 0.3},
	"talk": {"name": "talk",
		"uses": {"speech": 2.0, "hearing": 1.0}, "strict": 0.4},
	"eat": {"name": "eat",
		"uses": {"chewing": 1.0, "swallowing": 1.5, "digestion": 1.0}, "strict": 0.6,
		"requires": {"swallowing": 0.2}},
}


## The 16 combat parts (BodyData) and the part of this body each one is.
## A wound from a big battle is only known to this precision: "the right
## forearm, a broken bone". It is written down on that part and its bone.
##   main   the part a wound or a lost limb is written to
##   bone   the part whose bone breaks when the combat dice break a bone
const COMBAT_REGIONS := {
	"head": {"main": "head", "bone": "skull"},
	"neck": {"main": "neck", "bone": "spine_neck"},
	"upper_body": {"main": "chest", "bone": "ribs"},
	"lower_body": {"main": "belly", "bone": "spine_lower"},
	"upper_arm": {"main": "upper_arm", "bone": "upper_arm"},
	"lower_arm": {"main": "forearm", "bone": "forearm"},
	"hand": {"main": "hand", "bone": "hand"},
	"upper_leg": {"main": "thigh", "bone": "thigh"},
	"lower_leg": {"main": "shin", "bone": "shin"},
	"foot": {"main": "foot", "bone": "foot"},
}

## The combat organs (BodyData.ORGANS) and the part each one is. "spine" is
## the combat dice's hit to the spine that paralyses the legs.
const COMBAT_ORGANS := {"brain": "brain", "heart": "heart", "lung": "lung", "liver": "liver",
		"guts": "guts", "spine": "spine_lower"}
