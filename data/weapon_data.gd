class_name WeaponData
extends RefCounted
## Weapons and their attacks.
##
## Every attack has a type:
##   edge    a cut or a chop. Can take limbs off.
##   pierce  a thrust with a point. Goes deep and finds organs, but cannot take limbs off.
##   blunt   a crushing blow. Breaks bones, even through armour.
##
## Weapon fields:
##   skill        which skill the wielder uses
##   weight       in kg. Heavier weapons hit harder.
##   speed        ticks to recover after each attack (1 tick = half a second). Lower is faster.
##   reach        longer weapons strike first when a fight starts
##   two_handed   needs both arms, and leaves no hand free for a shield
##
## Attack fields:
##   verb, noun   words for the fight log ("slashes", "slash")
##   with         optional, e.g. "the pommel of" gives "with the pommel of a steel sword"
##   type         edge, pierce or blunt
##   power        multiplies the force of the blow
##   chance       how often this attack is picked, compared with the weapon's other attacks
const WEAPONS := {
	"dagger": {
		"name": "dagger", "skill": "dagger", "weight": 0.4, "speed": 2, "reach": 1,
		"two_handed": false,
		"attacks": [
			{"verb": "stabs", "noun": "thrust", "type": "pierce", "power": 1.3, "chance": 70},
			{"verb": "slashes", "noun": "slash", "type": "edge", "power": 0.8, "chance": 30},
		],
	},
	"sword": {
		"name": "sword", "skill": "sword", "weight": 1.2, "speed": 3, "reach": 2,
		"two_handed": false,
		"attacks": [
			{"verb": "slashes", "noun": "slash", "type": "edge", "power": 1.0, "chance": 60},
			{"verb": "stabs", "noun": "thrust", "type": "pierce", "power": 0.9, "chance": 35},
			{"verb": "strikes", "noun": "pommel strike", "with": "the pommel of", "type": "blunt", "power": 0.4, "chance": 5},
		],
	},
	"longsword": {
		"name": "longsword", "skill": "sword", "weight": 1.6, "speed": 3, "reach": 2,
		"two_handed": true,
		"attacks": [
			{"verb": "slashes", "noun": "slash", "type": "edge", "power": 1.0, "chance": 55},
			{"verb": "stabs", "noun": "thrust", "type": "pierce", "power": 0.95, "chance": 40},
			{"verb": "strikes", "noun": "pommel strike", "with": "the pommel of", "type": "blunt", "power": 0.4, "chance": 5},
		],
	},
	"battle_axe": {
		"name": "battle axe", "skill": "axe", "weight": 1.5, "speed": 3, "reach": 2,
		"two_handed": false,
		"attacks": [
			{"verb": "hacks", "noun": "chop", "type": "edge", "power": 1.15, "chance": 90},
			{"verb": "bashes", "noun": "haft blow", "with": "the haft of", "type": "blunt", "power": 0.5, "chance": 10},
		],
	},
	"great_axe": {
		"name": "great axe", "skill": "axe", "weight": 3.0, "speed": 5, "reach": 2,
		"two_handed": true,
		"attacks": [
			{"verb": "hacks", "noun": "chop", "type": "edge", "power": 1.1, "chance": 90},
			{"verb": "bashes", "noun": "haft blow", "with": "the haft of", "type": "blunt", "power": 0.5, "chance": 10},
		],
	},
	"hatchet": {
		"name": "hatchet", "skill": "axe", "weight": 0.8, "speed": 3, "reach": 1,
		"two_handed": false,
		"attacks": [
			{"verb": "hacks", "noun": "chop", "type": "edge", "power": 1.0, "chance": 100},
		],
	},
	"mace": {
		"name": "mace", "skill": "mace", "weight": 1.8, "speed": 3, "reach": 2,
		"two_handed": false,
		"attacks": [
			{"verb": "bashes", "noun": "blow", "type": "blunt", "power": 1.3, "chance": 100},
		],
	},
	"club": {
		"name": "club", "skill": "mace", "weight": 1.2, "speed": 3, "reach": 2,
		"two_handed": false,
		"attacks": [
			{"verb": "bashes", "noun": "blow", "type": "blunt", "power": 1.0, "chance": 100},
		],
	},
	"war_hammer": {
		"name": "war hammer", "skill": "hammer", "weight": 1.6, "speed": 3, "reach": 2,
		"two_handed": false,
		"attacks": [
			{"verb": "bashes", "noun": "blow", "type": "blunt", "power": 1.2, "chance": 60},
			{"verb": "stabs", "noun": "spike thrust", "with": "the spike of", "type": "pierce", "power": 1.0, "chance": 40},
		],
	},
	"spear": {
		"name": "spear", "skill": "spear", "weight": 2.0, "speed": 3, "reach": 3,
		"two_handed": false,
		"attacks": [
			{"verb": "stabs", "noun": "thrust", "type": "pierce", "power": 1.1, "chance": 85},
			{"verb": "bashes", "noun": "shaft blow", "with": "the shaft of", "type": "blunt", "power": 0.5, "chance": 15},
		],
	},
	"pitchfork": {
		"name": "pitchfork", "skill": "spear", "weight": 2.0, "speed": 3, "reach": 3,
		"two_handed": true,
		"attacks": [
			{"verb": "stabs", "noun": "thrust", "type": "pierce", "power": 0.8, "chance": 100},
		],
	},
}


## Used when a soldier has no usable weapon: they punch, kick and bite.
const FISTS := {
	"name": "bare hands", "skill": "unarmed", "weight": 1.0, "speed": 2, "reach": 1,
	"two_handed": false,
}
const FLESH := {"name": "flesh", "edge": 0.6, "blunt": 1.0, "quality": 1.0}
