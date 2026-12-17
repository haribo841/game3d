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

## How each piece of armour or clothing looks, on each body part it shows on
## (body part template -> what goes there). A part shows the outermost piece
## that covers it (at least MIN_COVER) and has a look for it; under nothing,
## BARE. What goes there:
##   head        a head style: its face, back, sides and top tiles (_head_tiles)
##   upper_body  {"front", "back", "all"} tiles (all = the sides)
##   lower_body  {"back", "all"} tiles
##   foot        {"all", "bottom"} tiles (bottom = the sole)
##   the rest    one tile name for the part's sides (arms' ends stay skin)
const LOOKS := {
	"shirt": {"upper_body": {"front": "shirt_front", "back": "shirt_back", "all": "shirt_back"},
			"upper_arm": "sleeve_shirt"},
	"tunic": {"upper_body": {"front": "tunic_front", "back": "tunic_back", "all": "tunic_side"},
			"lower_body": {"back": "tunic_lower_back", "all": "tunic_lower"}, "upper_arm": "sleeve_tunic"},
	"vest": {"upper_body": {"front": "vest_front", "back": "jerkin_back", "all": "jerkin_side"}},
	"coat": {"upper_body": {"front": "coat_front", "back": "coat_back", "all": "coat_back"},
			"lower_body": {"back": "coat_lower_back", "all": "coat_lower"},
			"upper_arm": "sleeve_coat", "lower_arm": "sleeve_coat"},
	"gambeson": {"upper_body": {"front": "gambeson_front", "back": "gambeson_back", "all": "gambeson_side"},
			"lower_body": {"back": "gambeson_lower_back", "all": "gambeson_lower"}, "upper_arm": "sleeve_gambeson"},
	"leather_jerkin": {"upper_body": {"front": "jerkin_front", "back": "jerkin_back", "all": "jerkin_side"},
			"lower_body": {"back": "jerkin_lower_back", "all": "jerkin_lower"}, "upper_arm": "sleeve_jerkin"},
	"mail_shirt": {"upper_body": {"front": "mail_front", "back": "mail_back", "all": "mail_side"},
			"lower_body": {"back": "mail_lower_back", "all": "mail_lower"}, "upper_arm": "sleeve_mail"},
	"breastplate": {"upper_body": {"front": "plate_front", "back": "plate_back", "all": "plate_side"},
			"lower_body": {"back": "plate_lower_back", "all": "plate_lower"}},
	"leather_cap": {"head": "cap"},
	"helm": {"head": "helm"},
	"great_helm": {"head": "great"},
	"mail_coif": {"head": "coif", "neck": "neck_mail"},
	"hood": {"head": "hood", "neck": "neck_hood"},
	"turban": {"head": "turban"},
	"leather_bracers": {"lower_arm": "forearm_bracer"},
	"vambraces": {"lower_arm": "forearm_vambrace"},
	"gloves": {"hand": "hand_glove"},
	"mittens": {"hand": "hand_mitten"},
	"gauntlets": {"hand": "hand_gauntlet"},
	"loincloth": {"lower_body": {"back": "loincloth_lower", "all": "loincloth_lower"}},
	"braies": {"lower_body": {"back": "braies_lower", "all": "braies_lower"}, "upper_leg": "leg_braies"},
	"trousers": {"lower_body": {"back": "trousers_lower_back", "all": "trousers_lower"},
			"upper_leg": "leg_trousers", "lower_leg": "shin_trousers"},
	"leggings": {"upper_leg": "leg_leather", "lower_leg": "shin_leather"},
	"mail_leggings": {"upper_leg": "leg_mail", "lower_leg": "shin_mail"},
	"greaves": {"lower_leg": "shin_greave"},
	"socks": {"foot": {"all": "foot_sock", "bottom": "foot_sock"}},
	"sandals": {"foot": {"all": "sandal", "bottom": "boot_sole"}},
	"shoes": {"foot": {"all": "shoe", "bottom": "boot_sole"}},
	"boots": {"foot": {"all": "boot", "bottom": "boot_sole"}},
	"high_boots": {"foot": {"all": "boot", "bottom": "boot_sole"}, "lower_leg": "shin_boot"},
	"chausses": {"foot": {"all": "foot_mail", "bottom": "foot_mail"}, "lower_leg": "shin_mail"},
	# Hanging cloth. Close up its solids show it (ArmourModels); these are
	# for far away, and for what its solids leave to the texture (a robe's
	# chest and sleeves). A cloak or cape only has a back: its front shows
	# what is under it.
	"cloak": {"upper_body": {"back": "drape"}, "lower_body": {"back": "drape"}},
	"cape": {"upper_body": {"back": "drape"}},
	"robe": {"upper_body": {"front": "coat_front", "back": "coat_back", "all": "coat_back"},
			"lower_body": {"back": "coat_lower_back", "all": "coat_lower"},
			"upper_arm": "sleeve_coat", "lower_arm": "sleeve_coat", "upper_leg": "drape", "lower_leg": "drape"},
	"dress": {"upper_body": {"front": "tunic_front", "back": "tunic_back", "all": "tunic_side"},
			"lower_body": {"back": "tunic_lower_back", "all": "tunic_lower"}, "upper_arm": "sleeve_tunic",
			"upper_leg": "drape", "lower_leg": "drape"},
	"toga": {"upper_body": {"front": "toga_front", "back": ["toga_front", true], "all": "toga_drape"},
			"lower_body": {"back": "toga_drape", "all": "toga_drape"}, "upper_arm": "toga_drape", "upper_leg": "toga_drape"},
	"short_skirt": {"lower_body": {"back": "drape_skirt", "all": "drape_skirt"}, "upper_leg": "drape_skirt"},
	"skirt": {"lower_body": {"back": "drape_skirt", "all": "drape_skirt"}, "upper_leg": "drape_skirt"},
	"long_skirt": {"lower_body": {"back": "drape_skirt", "all": "drape_skirt"}, "upper_leg": "drape_skirt",
			"lower_leg": "drape_skirt"},
}
## Bare skin, where nothing is worn.
const BARE := {
	"head": "plain",
	"neck": "neck_skin",
	"upper_body": {"front": "skin_front", "back": "skin", "all": "skin"},
	"lower_body": {"back": "skin", "all": "skin"},
	"upper_arm": "forearm_skin",
	"lower_arm": "forearm_skin",
	"hand": "hand_skin",
	"upper_leg": "leg_skin",
	"lower_leg": "leg_skin",
	"foot": {"all": "foot_bare", "bottom": "sole_bare"},
}
## Head styles that hide long hair (it would poke out of the cloth).
const HIDES_HAIR := ["hood", "turban"]


static func make(s: Soldier) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.name) ^ (s.id * 7919)
	var cover := cover_stack(s)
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
	var under := cover_stack(s, true)
	var helmet := ""
	for piece in s.armor:
		if ArmourModels.HELMET_STYLE.has(piece["id"]):
			helmet = piece["id"]
	var style_rng := RandomNumberGenerator.new()
	style_rng.seed = (hash(s.name) ^ (s.id * 7919)) + 77
	var hair_style := "beard" if beard else ("long" if style_rng.randf() < 0.4 else "")
	# A hood or turban (seen, or under a helmet) hides long hair.
	if hair_style == "long" and (_look_of(_top(cover, "head"), "head", "") in HIDES_HAIR
			or _look_of(_top(under, "head"), "head", "") in HIDES_HAIR):
		hair_style = ""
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
## shows on each part and whether he has a beard. cover: template -> the
## piece that shows there (outer_cover), or every piece that could, outermost
## first (cover_stack): a piece whose look leaves out some sides of a part
## (a cloak only has a back) lets the next one show there.
static func _tiles(cover: Dictionary, beard: bool) -> Dictionary:
	return {
		"head": _head_tiles(_look_of(_top(cover, "head"), "head", BARE["head"]), beard),
		"neck": {"all": _look_of(_top(cover, "neck"), "neck", BARE["neck"])},
		"upper_body": _merged(cover, "upper_body"),
		"lower_body": _merged(cover, "lower_body"),
		"upper_arm": {"all": _look_of(_top(cover, "upper_arm"), "upper_arm", BARE["upper_arm"]), "top": "skin", "bottom": "skin"},
		"lower_arm": {"all": _look_of(_top(cover, "lower_arm"), "lower_arm", BARE["lower_arm"]), "top": "skin", "bottom": "skin"},
		"hand": {"all": _look_of(_top(cover, "hand"), "hand", BARE["hand"])},
		"upper_leg": {"all": _look_of(_top(cover, "upper_leg"), "upper_leg", BARE["upper_leg"])},
		"lower_leg": {"all": _look_of(_top(cover, "lower_leg"), "lower_leg", BARE["lower_leg"])},
		"foot": _merged(cover, "foot"),
	}


## The outermost piece in `cover` on a template ("" = none).
static func _top(cover: Dictionary, template: String) -> String:
	var v = cover.get(template, "")
	if v is Array:
		return v[0] if not (v as Array).is_empty() else ""
	return v


## A part with several sides (chest, belly, feet): each side from the
## outermost piece that has a look for it, else bare.
static func _merged(cover: Dictionary, template: String) -> Dictionary:
	var v = cover.get(template, [])
	var ids: Array = v if v is Array else ([v] if v != "" else [])
	var bare: Dictionary = BARE[template]
	var out := {}
	for id in ids:
		var look: Dictionary = _look_of(id, template, {})
		for k in look:
			if not out.has(k):
				out[k] = look[k]
		if out.has_all(bare.keys()):
			break
	for k in bare:
		if not out.has(k):
			out[k] = bare[k]
	return out


## What a piece looks like on a body part template (`bare` if it has no look there).
static func _look_of(armor_id: String, template: String, bare):
	return LOOKS.get(armor_id, {}).get(template, bare)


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


## Body part template -> id of the outermost armour piece that covers it
## (at least MIN_COVER) and shows there (has a look for it in LOOKS).
## without_solids: leave out armour that is drawn as its own solids close up
## (on the parts its solids stand for: ArmourModels.hides).
static func outer_cover(s: Soldier, without_solids := false) -> Dictionary:
	var out := {}
	var stack := cover_stack(s, without_solids)
	for template in stack:
		out[template] = stack[template][0]
	return out


## Like outer_cover, but every piece that could show on each part, outermost first.
static func cover_stack(s: Soldier, without_solids := false) -> Dictionary:
	var out := {}
	for piece in s.armor:     # outermost first
		var id: String = piece["id"]
		var covers: Dictionary = ArmorData.ARMOR[id]["covers"]
		var looks: Dictionary = LOOKS.get(id, {})
		for template in covers:
			if float(covers[template]) < MIN_COVER or not looks.has(template):
				continue
			if without_solids and ArmourModels.hides(id, template):
				continue
			if not out.has(template):
				out[template] = []
			out[template].append(id)
	return out
