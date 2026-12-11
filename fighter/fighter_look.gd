class_name FighterLook
extends RefCounted
## Decides what a soldier looks like: which texture tile goes on each side of
## each body part (from the armour he wears), his colours, beard and build.
## The same soldier always gets the same look.

## Colour choices (the first of each list is the concept art's colour).
const SKIN := [Color(0.623, 0.490, 0.400), Color(0.70, 0.56, 0.47), Color(0.56, 0.41, 0.31),
		Color(0.45, 0.31, 0.22), Color(0.32, 0.22, 0.16), Color(0.66, 0.50, 0.38)]
const HAIR := [Color(0.302, 0.235, 0.200), Color(0.17, 0.13, 0.11), Color(0.10, 0.09, 0.09),
		Color(0.70, 0.56, 0.32), Color(0.52, 0.24, 0.12), Color(0.52, 0.50, 0.47), Color(0.42, 0.31, 0.20)]
const TEAM_CLOTH := [Color(0.62, 0.17, 0.12), Color(0.20, 0.30, 0.62)]
const TROUSERS := [Color(0.306, 0.275, 0.224), Color(0.24, 0.24, 0.26), Color(0.34, 0.29, 0.20),
		Color(0.22, 0.25, 0.18), Color(0.30, 0.22, 0.17)]
const LEATHER := [Color(0.298, 0.258, 0.204), Color(0.36, 0.24, 0.15), Color(0.22, 0.17, 0.13),
		Color(0.40, 0.30, 0.20)]
const METAL := {
	"steel": Color(0.86, 0.89, 0.96), "iron": Color(0.62, 0.61, 0.62),
	"bronze": Color(0.82, 0.58, 0.30), "copper": Color(0.80, 0.46, 0.30),
	"wood": Color(0.62, 0.61, 0.62),
}
const WOOD := [Color(0.55, 0.40, 0.26), Color(0.48, 0.34, 0.22), Color(0.60, 0.45, 0.30)]

## Armour must cover at least this much of a part to change how it looks.
const MIN_COVER := 0.5


static func make(s: Soldier) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.name) ^ (s.id * 7919)
	var cover := outer_cover(s)
	var beard := rng.randf() < 0.45
	var head := _head_style(cover.get("head", ""))
	var face := "face_great"
	if head != "great":
		if head == "plain":
			face = "face_beard" if beard else "face_plain"
		else:
			face = "face_%s%s" % [head, "_beard" if beard else ""]
	var torso := _torso_style(cover.get("upper_body", ""))
	var lower := _torso_style(cover.get("lower_body", ""))
	var tiles := {
		"head": {"front": face, "back": "back_" + head, "right": "side_" + head,
				"left": ["side_" + head, true], "top": "top_" + head, "bottom": "neck_skin"},
		"neck": {"all": "neck_mail" if cover.get("neck", "") == "mail_coif" else "neck_skin"},
		"upper_body": {"front": torso + "_front", "back": torso + "_back", "all": torso + "_side"},
		"lower_body": {"all": lower + "_lower"},
		"upper_arm": {"all": _sleeve(cover.get("upper_arm", "")), "top": "skin", "bottom": "skin"},
		"lower_arm": {"all": _forearm(cover.get("lower_arm", "")), "top": "skin", "bottom": "skin"},
		"hand": {"all": "hand_gauntlet" if cover.get("hand", "") == "gauntlets" else "hand_skin"},
		"upper_leg": {"all": "leg_mail" if cover.get("upper_leg", "") == "mail_leggings" else "leg_trousers"},
		"lower_leg": {"all": _shin(cover.get("lower_leg", ""))},
		"foot": {"all": "boot", "bottom": "boot_sole"} if cover.get("foot", "") == "boots"
				else {"all": "foot_bare"},
	}
	var metal := "iron"
	for piece in s.armor:
		if ArmorData.ARMOR[piece["id"]]["metal"]:
			metal = piece.get("material", "iron")
			break
	var weapon_metal: String = s.weapon.get("material", metal) if not s.weapon.is_empty() else metal
	var side_cloth: Color = TEAM_CLOTH[s.side]
	side_cloth = side_cloth * rng.randf_range(0.85, 1.12)
	side_cloth.a = 1.0
	return {
		"tiles": tiles,
		"tints": {
			"skin": SKIN[rng.randi_range(0, SKIN.size() - 1)],
			"hair": HAIR[rng.randi_range(0, HAIR.size() - 1)],
			"cloth": side_cloth,
			"cloth2": TROUSERS[rng.randi_range(0, TROUSERS.size() - 1)],
			"leather": LEATHER[rng.randi_range(0, LEATHER.size() - 1)],
			"metal": METAL.get(metal, METAL["iron"]),
			"wood": WOOD[rng.randi_range(0, WOOD.size() - 1)],
		},
		"weapon": s.weapon.get("id", ""),
		"weapon_metal": weapon_metal,
		"shield": s.shield.get("id", ""),
		"bulk": clampf(lerpf(0.92, 1.12, (s.strength - 0.8) / 0.65), 0.9, 1.14),
		"height": rng.randf_range(0.95, 1.05),
		"beard": beard,
	}


## Body part template -> id of the outermost armour piece that covers it.
static func outer_cover(s: Soldier) -> Dictionary:
	var out := {}
	for piece in s.armor:     # outermost first
		var covers: Dictionary = ArmorData.ARMOR[piece["id"]]["covers"]
		for template in covers:
			if float(covers[template]) >= MIN_COVER and not out.has(template):
				out[template] = piece["id"]
	return out


static func _head_style(armor_id: String) -> String:
	match armor_id:
		"great_helm":
			return "great"
		"helm":
			return "helm"
		"mail_coif":
			return "coif"
		"leather_cap":
			return "cap"
	return "plain"


static func _torso_style(armor_id: String) -> String:
	match armor_id:
		"breastplate":
			return "plate"
		"mail_shirt":
			return "mail"
		"leather_jerkin":
			return "jerkin"
		"gambeson":
			return "gambeson"
	return "tunic"


static func _sleeve(armor_id: String) -> String:
	match armor_id:
		"mail_shirt":
			return "sleeve_mail"
		"gambeson":
			return "sleeve_gambeson"
		"leather_jerkin":
			return "sleeve_jerkin"
	return "sleeve_tunic"


static func _forearm(armor_id: String) -> String:
	match armor_id:
		"vambraces":
			return "forearm_vambrace"
		"leather_bracers":
			return "forearm_bracer"
	return "forearm_skin"


static func _shin(armor_id: String) -> String:
	match armor_id:
		"greaves":
			return "shin_greave"
		"mail_leggings":
			return "shin_mail"
	return "shin_trousers"
