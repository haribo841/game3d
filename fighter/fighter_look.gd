class_name FighterLook
extends RefCounted
## Decides what a soldier looks like: which texture tile goes on each side of
## each body part (from the armour he wears), his colours, beard and build
## (body proportions follow his strength, agility and toughness).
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
	var tiles := _tiles(cover, beard)
	var metal := "iron"
	for piece in s.armor:
		if ArmorData.ARMOR[piece["id"]]["metal"]:
			metal = piece.get("material", "iron")
			break
	var weapon_metal: String = s.weapon.get("material", metal) if not s.weapon.is_empty() else metal
	var shape := shape_of(s.strength, s.agility, s.toughness)
	var side_cloth: Color = TEAM_CLOTH[s.side]
	side_cloth = side_cloth * rng.randf_range(0.85, 1.12)
	side_cloth.a = 1.0
	# Close up, armour with its own solids (plates, helmets...) is drawn as
	# those solids, so the body under it shows the layer beneath.
	var under := outer_cover(s, true)
	var helmet := ""
	for piece in s.armor:
		if ArmourModels.HELMET_STYLE.has(piece["id"]):
			helmet = piece["id"]
	var style_rng := RandomNumberGenerator.new()
	style_rng.seed = (hash(s.name) ^ (s.id * 7919)) + 77
	var hair_style := "beard" if beard else ("long" if style_rng.randf() < 0.4 else "")
	var look := {
		"tiles": tiles,
		"tiles_under": _tiles(under, beard),
		"helmet_tiles": _head_tiles(ArmourModels.HELMET_STYLE.get(helmet, "plain"), beard),
		"hair_style": hair_style,
	}
	look.merge({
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
		"shape": shape,
		"bulk": crowd_bulk(shape),
		"height": rng.randf_range(0.97, 1.03) * shape["height"],
		"beard": beard,
	})
	return look


## Body proportions from a soldier's build (1.0 = an average person), so the
## build shows: strong soldiers get broad shoulders and thick arms, tough ones
## a thick neck and a heavy middle, quick ones are leaner and longer-legged.
##   shoulders  width of the chest at the top (and where the arms hang)
##   chest      depth of the chest
##   waist      width and depth of the belly and hips
##   neck       thickness of the neck
##   arms       thickness of the arms (hands follow a little)
##   legs       thickness of the legs
##   height     how tall (a small random part is added in make())
static func shape_of(strength: float, agility: float, toughness: float) -> Dictionary:
	var s := strength - 1.0
	var a := agility - 1.0
	var t := toughness - 1.0
	var out := {
		"shoulders": 1.0 + 0.6 * s + 0.15 * t,
		"chest": 1.0 + 0.5 * s + 0.4 * t - 0.2 * a,
		"waist": 1.0 + 0.15 * s + 0.8 * t - 0.35 * a,
		"neck": 1.0 + 0.5 * s + 0.9 * t,
		"arms": 1.0 + 1.0 * s - 0.2 * a,
		"legs": 1.0 + 0.45 * s + 0.45 * t - 0.3 * a,
		"height": 1.0 + 0.14 * a + 0.04 * s,
	}
	for k in out:
		out[k] = clampf(out[k], 0.92 if k == "height" else 0.7, 1.1 if k == "height" else 1.5)
	return out


## One number for how broad a soldier is, for the far-away crowd (which can
## only stretch the whole figure).
static func crowd_bulk(shape: Dictionary) -> float:
	var b := (float(shape["shoulders"]) + float(shape["waist"]) + float(shape["arms"]) + float(shape["legs"])) * 0.25
	return clampf(b, 0.85, 1.25)


## Which tile goes on each side of each body part, for the armour that
## shows on each part (outer_cover) and whether he has a beard.
static func _tiles(cover: Dictionary, beard: bool) -> Dictionary:
	var torso := _torso_style(cover.get("upper_body", ""))
	var lower := _torso_style(cover.get("lower_body", ""))
	return {
		"head": _head_tiles(_head_style(cover.get("head", "")), beard),
		"neck": {"all": "neck_mail" if cover.get("neck", "") == "mail_coif" else "neck_skin"},
		"upper_body": {"front": torso + "_front", "back": torso + "_back", "all": torso + "_side"},
		"lower_body": {"back": lower + "_lower_back", "all": lower + "_lower"},
		"upper_arm": {"all": _sleeve(cover.get("upper_arm", "")), "top": "skin", "bottom": "skin"},
		"lower_arm": {"all": _forearm(cover.get("lower_arm", "")), "top": "skin", "bottom": "skin"},
		"hand": {"all": "hand_gauntlet" if cover.get("hand", "") == "gauntlets" else "hand_skin"},
		"upper_leg": {"all": "leg_mail" if cover.get("upper_leg", "") == "mail_leggings" else "leg_trousers"},
		"lower_leg": {"all": _shin(cover.get("lower_leg", ""))},
		"foot": {"all": "boot", "bottom": "boot_sole"} if cover.get("foot", "") == "boots"
				else {"all": "foot_bare", "bottom": "sole_bare"},
	}


## The head's tiles for a head style (plain, cap, helm, great, coif).
static func _head_tiles(head: String, beard: bool) -> Dictionary:
	var face := "face_great"
	if head != "great":
		if head == "plain":
			face = "face_beard" if beard else "face_plain"
		else:
			face = "face_%s%s" % [head, "_beard" if beard else ""]
	return {"front": face, "back": "back_" + head, "right": "side_" + head,
			"left": ["side_" + head, true], "top": "top_" + head, "bottom": "neck_skin"}


## Body part template -> id of the outermost armour piece that covers it.
## without_solids: leave out armour that is drawn as its own solids close up.
static func outer_cover(s: Soldier, without_solids := false) -> Dictionary:
	var out := {}
	for piece in s.armor:     # outermost first
		if without_solids and ArmourModels.has_geometry(piece["id"]):
			continue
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
