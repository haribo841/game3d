class_name Poses
extends RefCounted
## Body poses for the procedural animation, and the timing of each move.
##
## A pose gives joint rotations in degrees, Vector3(x, y, z):
##   x  bends forward (arms and legs swing forward, elbows bend; knees use -x)
##   y  turns around the up axis
##   z  tilts sideways (for the right arm, +z lifts it out to the side;
##      for the left arm, -z does)
## Joints left out stay straight. Extra keys:
##   "hips_pos"  moves the hips (crouch, lunge, dodge), in metres
##   "body"      turns the whole body around the feet (falling over)
##   "body_pos"  moves the whole body (lying on the ground)
## Model space: the fighter faces -Z, +X is his right.

const STANCES := {
	"guard": {
		"hips_pos": Vector3(0, -0.04, 0),
		"spine": Vector3(6, -12, 0), "neck": Vector3(-2, 6, 0), "head": Vector3(-2, 6, 0),
		"shoulder_r": Vector3(25, 0, 14), "elbow_r": Vector3(72, 0, 0), "wrist_r": Vector3(-35, 0, 0),
		"shoulder_l": Vector3(30, -45, -12), "elbow_l": Vector3(88, 0, 0),
		"hip_l": Vector3(16, 0, -5), "knee_l": Vector3(-16, 0, 0), "ankle_l": Vector3(0, 0, 0),
		"hip_r": Vector3(-12, 0, 6), "knee_r": Vector3(-12, 0, 0), "ankle_r": Vector3(24, 0, 0),
	},
	"guard_spear": {
		"hips_pos": Vector3(0, -0.05, 0),
		"spine": Vector3(6, -20, 0), "neck": Vector3(0, 10, 0), "head": Vector3(0, 10, 0),
		"shoulder_r": Vector3(18, 0, 14), "elbow_r": Vector3(80, 0, 0), "wrist_r": Vector3(-82, 0, 0),
		"shoulder_l": Vector3(30, -45, -12), "elbow_l": Vector3(88, 0, 0),
		"hip_l": Vector3(18, 0, -5), "knee_l": Vector3(-18, 0, 0),
		"hip_r": Vector3(-14, 0, 6), "knee_r": Vector3(-12, 0, 0), "ankle_r": Vector3(26, 0, 0),
	},
	"guard_two": {
		"hips_pos": Vector3(0, -0.05, 0),
		"spine": Vector3(6, -15, 0), "neck": Vector3(0, 8, 0), "head": Vector3(0, 7, 0),
		"shoulder_r": Vector3(30, 18, 8), "elbow_r": Vector3(70, 0, 0), "wrist_r": Vector3(-30, 0, 0),
		"shoulder_l": Vector3(36, -12, -6), "elbow_l": Vector3(78, 0, 0), "wrist_l": Vector3(-30, 0, 0),
		"hip_l": Vector3(16, 0, -5), "knee_l": Vector3(-16, 0, 0),
		"hip_r": Vector3(-12, 0, 6), "knee_r": Vector3(-12, 0, 0), "ankle_r": Vector3(24, 0, 0),
	},
	"guard_fists": {
		"hips_pos": Vector3(0, -0.05, 0),
		"spine": Vector3(8, -10, 0), "head": Vector3(4, 5, 0),
		"shoulder_r": Vector3(35, 25, 15), "elbow_r": Vector3(125, 0, 0),
		"shoulder_l": Vector3(45, -25, -15), "elbow_l": Vector3(120, 0, 0),
		"hip_l": Vector3(14, 0, -5), "knee_l": Vector3(-14, 0, 0),
		"hip_r": Vector3(-12, 0, 6), "knee_r": Vector3(-12, 0, 0), "ankle_r": Vector3(24, 0, 0),
	},
	# Legs are gone or broken: sitting on the ground, still fighting.
	"prone": {
		"hips_pos": Vector3(0, -0.76, 0.18),
		"spine": Vector3(-8, -10, 0), "head": Vector3(8, 5, 0),
		"shoulder_r": Vector3(30, 0, 18), "elbow_r": Vector3(70, 0, 0), "wrist_r": Vector3(-35, 0, 0),
		"shoulder_l": Vector3(20, -30, -25), "elbow_l": Vector3(70, 0, 0),
		"hip_l": Vector3(84, 0, -8), "knee_l": Vector3(-8, 0, 0), "ankle_l": Vector3(-60, 0, 0),
		"hip_r": Vector3(80, 0, 10), "knee_r": Vector3(-20, 0, 0), "ankle_r": Vector3(-50, 0, 0),
	},
	# Knocked out or dead: flat on the back...
	"down_back": {
		"body": Vector3(88, 0, 0), "body_pos": Vector3(0, 0.12, 0),
		"spine": Vector3(-4, 0, 0), "neck": Vector3(0, 25, 0), "head": Vector3(0, 30, 0),
		"shoulder_r": Vector3(10, 0, 70), "elbow_r": Vector3(25, 0, 0),
		"shoulder_l": Vector3(-5, 0, -55), "elbow_l": Vector3(40, 0, 0),
		"hip_l": Vector3(8, 0, -8), "knee_l": Vector3(-25, 0, 0),
		"hip_r": Vector3(-2, 0, 10), "knee_r": Vector3(-6, 0, 0),
	},
	# ...or on the face.
	"down_front": {
		"body": Vector3(-88, 0, 0), "body_pos": Vector3(0, 0.12, 0),
		"neck": Vector3(-20, -30, 0), "head": Vector3(-10, -30, 0),
		"shoulder_r": Vector3(150, 0, 30), "elbow_r": Vector3(30, 0, 0),
		"shoulder_l": Vector3(20, 0, -40), "elbow_l": Vector3(60, 0, 0),
		"hip_l": Vector3(-6, 0, -6), "knee_l": Vector3(-35, 0, 0),
		"hip_r": Vector3(4, 0, 8), "knee_r": Vector3(-10, 0, 0),
	},
	# Standing still, arms down (blade mode targets).
	"idle": {
		"spine": Vector3(2, 0, 0),
		"shoulder_r": Vector3(8, 0, 10), "elbow_r": Vector3(25, 0, 0),
		"shoulder_l": Vector3(8, 0, -10), "elbow_l": Vector3(25, 0, 0),
		"hip_l": Vector3(0, 0, -3), "hip_r": Vector3(0, 0, 3),
	},
}

## Attack moves: [pose before the hit, pose at the hit, follow-through].
const ATTACKS := {
	"slash": [
		{"spine": Vector3(0, -38, 0), "shoulder_r": Vector3(150, 0, 48), "elbow_r": Vector3(62, 0, 0),
		 "wrist_r": Vector3(10, 0, 0)},
		{"spine": Vector3(12, 22, 0), "shoulder_r": Vector3(78, 22, 12), "elbow_r": Vector3(14, 0, 0),
		 "wrist_r": Vector3(-84, 0, 0), "hips_pos": Vector3(0, -0.06, -0.12)},
		{"spine": Vector3(16, 38, 0), "shoulder_r": Vector3(42, 50, -8), "elbow_r": Vector3(24, 0, 0),
		 "wrist_r": Vector3(-104, 0, 0), "hips_pos": Vector3(0, -0.06, -0.1)},
	],
	"chop": [
		{"spine": Vector3(-10, -22, 0), "shoulder_r": Vector3(168, 0, 24), "elbow_r": Vector3(78, 0, 0),
		 "wrist_r": Vector3(15, 0, 0)},
		{"spine": Vector3(22, 14, 0), "shoulder_r": Vector3(84, 10, 6), "elbow_r": Vector3(10, 0, 0),
		 "wrist_r": Vector3(-96, 0, 0), "hips_pos": Vector3(0, -0.08, -0.12)},
		{"spine": Vector3(26, 20, 0), "shoulder_r": Vector3(38, 24, 0), "elbow_r": Vector3(20, 0, 0),
		 "wrist_r": Vector3(-112, 0, 0), "hips_pos": Vector3(0, -0.09, -0.1)},
	],
	"bash": [
		{"spine": Vector3(-12, -16, 0), "shoulder_r": Vector3(176, 0, 10), "elbow_r": Vector3(92, 0, 0),
		 "wrist_r": Vector3(10, 0, 0)},
		{"spine": Vector3(26, 10, 0), "shoulder_r": Vector3(72, 0, 2), "elbow_r": Vector3(6, 0, 0),
		 "wrist_r": Vector3(-96, 0, 0), "hips_pos": Vector3(0, -0.08, -0.12)},
		{"spine": Vector3(28, 10, 0), "shoulder_r": Vector3(42, 0, 0), "elbow_r": Vector3(12, 0, 0),
		 "wrist_r": Vector3(-114, 0, 0), "hips_pos": Vector3(0, -0.09, -0.1)},
	],
	"thrust": [
		{"spine": Vector3(0, -32, 0), "shoulder_r": Vector3(-14, 0, 22), "elbow_r": Vector3(112, 0, 0),
		 "wrist_r": Vector3(-88, 0, 0)},
		{"spine": Vector3(12, 22, 0), "shoulder_r": Vector3(86, 6, 2), "elbow_r": Vector3(6, 0, 0),
		 "wrist_r": Vector3(-84, 0, 0), "hips_pos": Vector3(0, -0.08, -0.26),
		 "hip_l": Vector3(30, 0, -5), "knee_l": Vector3(-34, 0, 0), "ankle_l": Vector3(4, 0, 0)},
		{"spine": Vector3(10, 18, 0), "shoulder_r": Vector3(80, 4, 4), "elbow_r": Vector3(12, 0, 0),
		 "wrist_r": Vector3(-80, 0, 0), "hips_pos": Vector3(0, -0.07, -0.2)},
	],
	"punch": [
		{"spine": Vector3(4, -28, 0), "shoulder_r": Vector3(28, 10, 16), "elbow_r": Vector3(128, 0, 0)},
		{"spine": Vector3(8, 26, 0), "shoulder_r": Vector3(88, 10, 2), "elbow_r": Vector3(6, 0, 0),
		 "hips_pos": Vector3(0, -0.06, -0.16)},
		{"spine": Vector3(6, 18, 0), "shoulder_r": Vector3(70, 10, 6), "elbow_r": Vector3(40, 0, 0)},
	],
}

## Defensive moves, held around the moment of the blow.
const DEFENCE := {
	"block": {"spine": Vector3(12, -20, 0), "head": Vector3(10, 0, 0), "hips_pos": Vector3(0, -0.08, 0.04),
			"shoulder_l": Vector3(58, -52, -8), "elbow_l": Vector3(86, 0, 0)},
	"parry": {"spine": Vector3(4, 18, 0), "hips_pos": Vector3(0, -0.06, 0.05),
			"shoulder_r": Vector3(62, 38, 6), "elbow_r": Vector3(74, 0, 0), "wrist_r": Vector3(-10, 0, 40)},
	"dodge_l": {"spine": Vector3(-6, 0, 24), "hips_pos": Vector3(-0.3, -0.1, 0.12),
			"hip_l": Vector3(10, 0, -18), "knee_l": Vector3(-20, 0, 0), "hip_r": Vector3(-6, 0, 14)},
	"dodge_r": {"spine": Vector3(-6, 0, -24), "hips_pos": Vector3(0.3, -0.1, 0.12),
			"hip_r": Vector3(10, 0, 18), "knee_r": Vector3(-20, 0, 0), "hip_l": Vector3(-6, 0, -14)},
	"lean_back": {"spine": Vector3(-14, 0, 0), "head": Vector3(-10, 0, 0), "hips_pos": Vector3(0, -0.03, 0.1)},
}

## Twitches added on top of any pose when a blow lands, by body area.
const FLINCH := {
	"head": {"neck": Vector3(-18, 12, 0), "head": Vector3(-22, 14, 0), "spine": Vector3(-8, 0, 0)},
	"body": {"spine": Vector3(-16, 0, 8), "head": Vector3(10, 0, 0), "hips_pos": Vector3(0, -0.02, 0.06)},
	"left_arm": {"shoulder_l": Vector3(-25, 0, -18), "spine": Vector3(-4, 0, -6)},
	"right_arm": {"shoulder_r": Vector3(-25, 0, 18), "spine": Vector3(-4, 0, 6)},
	"leg": {"knee_l": Vector3(-25, 0, 0), "knee_r": Vector3(-15, 0, 0), "hips_pos": Vector3(0, -0.07, 0),
			"spine": Vector3(10, 0, 0)},
}

const WINDUP := 0.34          # seconds from the start of a swing to the hit
const FOLLOW := 0.16          # seconds of follow-through after the hit
const RECOVER := 0.32         # seconds to get back into the guard


## Which attack animation fits a weapon and an attack type.
static func attack_style(weapon_id: String, attack_type: String) -> String:
	if weapon_id == "":
		return "punch"
	match attack_type:
		"pierce":
			return "thrust"
		"blunt":
			if weapon_id in ["mace", "club", "war_hammer"]:
				return "bash"
			return "punch"   # pommel strikes and haft blows: a short jab
	if weapon_id in ["hatchet", "battle_axe", "great_axe"]:
		return "chop"
	return "slash"


static func guard_for(weapon_id: String, two_handed: bool) -> String:
	if weapon_id == "":
		return "guard_fists"
	if weapon_id in ["spear", "pitchfork"]:
		return "guard_spear"
	if two_handed:
		return "guard_two"
	return "guard"


## Copies a right-arm pose onto the left arm so both hands hold the weapon.
static func two_handed(pose: Dictionary) -> Dictionary:
	var out := pose.duplicate()
	for j in ["shoulder", "elbow", "wrist"]:
		if pose.has(j + "_r"):
			var r: Vector3 = pose[j + "_r"]
			if j == "shoulder":
				out["shoulder_l"] = Vector3(r.x + 6, r.y - 34, -r.z * 0.4)
			else:
				out[j + "_l"] = r
	return out


## Mirrors a right-handed pose so the left arm does the work.
static func mirrored(pose: Dictionary) -> Dictionary:
	var out := {}
	for key in pose:
		var v = pose[key]
		var k: String = key
		if k.ends_with("_r"):
			k = k.substr(0, k.length() - 2) + "_l"
		elif k.ends_with("_l"):
			k = k.substr(0, k.length() - 2) + "_r"
		if v is Vector3:
			if k.ends_with("_pos"):
				v = Vector3(-v.x, v.y, v.z)
			else:
				v = Vector3(v.x, -v.y, -v.z)
		out[k] = v
	return out
