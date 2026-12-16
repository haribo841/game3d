class_name UnitTypes
extends RefCounted
## Soldier templates. Every soldier is rolled from one of these, so no two
## soldiers of the same type are exactly alike.
##
##   name     what the log calls them
##   ruthless chance to give a fallen enemy one more blow before moving on
##   stats    [min, max] for strength, agility and toughness (1.0 = an average person)
##   skills   [min, max] skill levels, from 0 (raw) to 10 (legendary).
##            "weapon" means the skill of whatever weapon they get.
##   weapons  pick one: [weapon id, chance, {material: chance}]
##   shield   [chance to carry one, {shield id: chance}]. Never with two-handed weapons.
##   armor    each entry is rolled on its own: [piece id, chance, {material: chance}]
##            The piece can be a list like ["leather_cap", "helm"]: one of them is picked.
##            Materials only matter for metal pieces (default: iron).
##   clothes  what every one of them wears under the armour, no dice rolled
##            (missing = CLOTHES). Clothes are pieces of ArmorData.ARMOR too.
const TYPES := {
	"levy": {
		"name": "levy",
		"ruthless": 0.3,
		"stats": {"strength": [0.8, 1.15], "agility": [0.8, 1.1], "toughness": [0.8, 1.1]},
		"skills": {"weapon": [0, 2], "dodge": [0, 2], "shield": [0, 2]},
		"weapons": [
			["spear", 4, {"iron": 2, "bronze": 2, "copper": 1}],
			["club", 3, {"wood": 1}],
			["hatchet", 3, {"iron": 2, "bronze": 1}],
			["pitchfork", 2, {"iron": 1}],
		],
		"shield": [0.3, {"round_shield": 1}],
		"armor": [
			["gambeson", 0.4],
			["leather_cap", 0.3],
			["boots", 0.5],
		],
	},
	"spearman": {
		"name": "spearman",
		"ruthless": 0.5,
		"stats": {"strength": [0.9, 1.2], "agility": [0.9, 1.15], "toughness": [0.9, 1.15]},
		"skills": {"weapon": [2, 5], "dodge": [1, 3], "shield": [2, 5]},
		"weapons": [["spear", 1, {"iron": 3, "steel": 1, "bronze": 1}]],
		"shield": [0.9, {"round_shield": 3, "kite_shield": 1}],
		"armor": [
			["gambeson", 0.8],
			["leather_jerkin", 0.3],
			[["leather_cap", "helm"], 0.7, {"iron": 3, "bronze": 1}],
			["boots", 0.9],
		],
	},
	"swordsman": {
		"name": "swordsman",
		"ruthless": 0.5,
		"stats": {"strength": [0.95, 1.2], "agility": [0.95, 1.2], "toughness": [0.95, 1.2]},
		"skills": {"weapon": [3, 6], "dodge": [2, 4], "shield": [3, 6]},
		"weapons": [["sword", 1, {"iron": 2, "steel": 2, "bronze": 1}]],
		"shield": [0.85, {"round_shield": 2, "kite_shield": 2, "buckler": 1}],
		"armor": [
			["gambeson", 0.9],
			["mail_shirt", 0.8, {"iron": 2, "steel": 1}],
			[["helm", "mail_coif"], 0.8, {"iron": 2, "steel": 1}],
			["leather_bracers", 0.5],
			["boots", 0.9],
		],
	},
	"axeman": {
		"name": "axeman",
		"ruthless": 0.6,
		"stats": {"strength": [1.0, 1.3], "agility": [0.9, 1.15], "toughness": [1.0, 1.25]},
		"skills": {"weapon": [3, 6], "dodge": [2, 4], "shield": [1, 4]},
		"weapons": [
			["battle_axe", 3, {"iron": 2, "steel": 1, "bronze": 1}],
			["great_axe", 1, {"iron": 2, "steel": 1}],
		],
		"shield": [0.5, {"round_shield": 1}],
		"armor": [
			["gambeson", 0.6],
			[["leather_jerkin", "mail_shirt"], 0.7, {"iron": 1}],
			[["leather_cap", "helm"], 0.7, {"iron": 1}],
			["boots", 0.9],
		],
	},
	"maceman": {
		"name": "maceman",
		"ruthless": 0.6,
		"stats": {"strength": [1.0, 1.25], "agility": [0.9, 1.1], "toughness": [1.0, 1.2]},
		"skills": {"weapon": [3, 6], "dodge": [1, 3], "shield": [2, 5]},
		"weapons": [
			["mace", 3, {"iron": 2, "steel": 1, "bronze": 1}],
			["war_hammer", 2, {"iron": 2, "steel": 1}],
		],
		"shield": [0.7, {"round_shield": 1, "kite_shield": 1}],
		"armor": [
			["gambeson", 0.9],
			["mail_shirt", 0.7, {"iron": 2, "steel": 1}],
			["helm", 0.7, {"iron": 2, "steel": 1}],
			["mail_leggings", 0.3, {"iron": 1}],
			["boots", 0.9],
		],
	},
	"knight": {
		"name": "knight",
		"ruthless": 0.4,
		"stats": {"strength": [1.0, 1.3], "agility": [1.0, 1.2], "toughness": [1.05, 1.3]},
		"skills": {"weapon": [6, 9], "dodge": [3, 6], "shield": [4, 7]},
		"weapons": [
			["longsword", 3, {"steel": 1}],
			["sword", 2, {"steel": 1}],
			["mace", 1, {"steel": 1}],
			["war_hammer", 1, {"steel": 1}],
		],
		"shield": [0.8, {"kite_shield": 1}],
		"armor": [
			["gambeson", 1.0],
			["mail_shirt", 1.0, {"steel": 3, "iron": 1}],
			["breastplate", 0.7, {"steel": 1}],
			[["helm", "great_helm"], 1.0, {"steel": 1}],
			["mail_coif", 0.5, {"steel": 1}],
			["vambraces", 0.8, {"steel": 1}],
			["gauntlets", 0.8, {"steel": 1}],
			["mail_leggings", 0.7, {"steel": 1}],
			["greaves", 0.7, {"steel": 1}],
			["boots", 1.0],
		],
	},
	"berserker": {
		"name": "berserker",
		"ruthless": 0.9,
		"stats": {"strength": [1.15, 1.45], "agility": [1.0, 1.25], "toughness": [1.1, 1.4]},
		"skills": {"weapon": [4, 7], "dodge": [3, 6], "shield": [0, 0]},
		"weapons": [
			["great_axe", 3, {"iron": 2, "steel": 1}],
			["battle_axe", 1, {"iron": 2, "steel": 1}],
		],
		"shield": [0.0, {}],
		"armor": [
			["leather_jerkin", 0.3],
			["boots", 0.5],
		],
	},
	"cutthroat": {
		"name": "cutthroat",
		"ruthless": 0.8,
		"stats": {"strength": [0.85, 1.1], "agility": [1.15, 1.4], "toughness": [0.85, 1.1]},
		"skills": {"weapon": [4, 7], "dodge": [5, 8], "shield": [2, 4]},
		"weapons": [
			["dagger", 3, {"steel": 2, "iron": 1}],
			["sword", 1, {"iron": 1}],
		],
		"shield": [0.6, {"buckler": 1}],
		"armor": [
			["leather_jerkin", 0.7],
			["leather_cap", 0.4],
			["boots", 0.9],
		],
	},
}


## What soldiers wear when their type doesn't say: the tunic in their side's
## colour and trousers (how every soldier has always looked).
const CLOTHES := ["tunic", "trousers"]


## The clothes every soldier of a type wears.
static func clothes_of(type_id: String) -> Array:
	return TYPES[type_id].get("clothes", CLOTHES)


## Army mixes used when a battle side is set to "mixed".
## Numbers are shares, they don't need to add up to 100.
const ARMY_MIXES := [
	{"levy": 30, "spearman": 25, "swordsman": 20, "axeman": 10, "maceman": 8, "knight": 4, "cutthroat": 3},
	{"levy": 25, "spearman": 20, "swordsman": 15, "axeman": 15, "maceman": 10, "knight": 5, "berserker": 7, "cutthroat": 3},
]
