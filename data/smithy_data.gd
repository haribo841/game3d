class_name SmithyData
extends RefCounted
## The numbers of the campaign's company, its smithy and its stores
## (step 3 of "Gradacja ekwipunku": the workshop and the economy).
##
## Between two battles your company has three things to spend:
##   gold         recruits, metal from the market, new smiths
##   metal        kg of copper, bronze, iron and steel in the stores
##   smith hours  every smith works HOURS_PER_BREAK hours between battles
## Mending, sharpening, new straps and hilts, and making new gear take smith
## hours; mending and making metal gear also take metal.

## Gold you are paid before each battle (the battle's "gold" in data/campaign.gd)
## comes in full; survivors, the stores and gold you didn't spend are extra.
## (Dominika chose this on 2026-12-15. "full" is the only mode there is.)
const PAY_MODE := "full"

# ------------------------------------------------------------------ metal

## Gold per kg on the market, and how many kg the market has to sell before
## each battle (steel is scarce, bronze needs tin from far away).
const METALS := ["copper", "bronze", "iron", "steel"]
const METAL_PRICE := {"copper": 0.1, "bronze": 0.3, "iron": 0.2, "steel": 0.6}
const MARKET_KG := {"copper": 200, "bronze": 60, "iron": 150, "steel": 30}
const LOT_KG := 10                   # the market sells metal by this many kg
## Metal in the stores when a new campaign starts.
const START_METAL := {"copper": 20, "bronze": 10, "iron": 30, "steel": 5}

## Making a metal item takes its metal weight x this (offcuts, scale, failed
## pieces). Melting an item down gives back its weight x MELT_BACK.
const FORGE_WASTE := 1.25
const MELT_BACK := 0.5
## Share of the metal on the fallen enemy that you bring home after a win
## (the rest is too broken, looted by others, or left behind).
const LOOT_SHARE := 0.25

## Cloth, leather and wood are bought as needed, in gold per kg.
const SOFT_PRICE := 0.5

# ------------------------------------------------------------------ smiths

const HOURS_PER_BREAK := 60.0        # each smith, between two battles
const MAX_SMITHS := 5
## The smiths a new campaign starts with: [name, skill 0..10].
const START_SMITHS := [["Hild", 4], ["Odo", 1]]
## Smiths looking for work before each battle, and what they ask to join (once).
const CANDIDATES := 2
const HIRE_BASE := 10
const HIRE_PER_SKILL2 := 1.5         # cost = HIRE_BASE + HIRE_PER_SKILL2 x skill^2
## A smith gets one skill level better for every this many hours of work.
const HOURS_PER_SKILL := 120.0
const SMITH_NAMES := ["Hild", "Odo", "Brun", "Mael", "Tova", "Gisl", "Arn", "Ebba", "Sune", "Wido",
		"Ragna", "Ulric", "Frode", "Ase", "Kol", "Liv"]

## What a smith of each skill makes: the quality the skill belongs to (as
## GearQuality.LEVELS[q]["skill"] says), and with these chances one level
## worse or one level better instead.
const WORSE_CHANCE := 0.2
const BETTER_CHANCE := 0.15

# ------------------------------------------------------------------ jobs

## Hours to sharpen one edge or point.
const SHARPEN_HOURS := 0.25
## Mending: hours per 100 points put back, by what the part is made of, and
## kg of metal per 100 points as a share of the part's own weight.
const MEND_HOURS := {"metal_plate": 3.0, "metal_mail": 4.0, "metal_edge": 2.0, "metal_head": 1.5,
		"metal_rim": 1.0, "soft": 1.0, "wood": 1.0}
const MEND_METAL := 0.3
## Parts that are not mended but made new (leather, wood): hours each.
const REPLACE_HOURS := {"strap": 0.5, "haft": 1.5, "grip": 0.5, "board": 3.0}
## Parts that can't be mended once they reach 0 (the item is melted or kept
## for nothing): a snapped blade, a broken mace head.
const NO_MEND_AT_ZERO := ["edge", "head"]

## Hours to make one item at Q0 (x GearQuality.LEVELS[q]["work"] for better
## work). Anything not listed takes DEFAULT_MAKE_HOURS.
const MAKE_HOURS := {
	"dagger": 4.0, "sword": 12.0, "longsword": 16.0, "battle_axe": 8.0, "great_axe": 12.0,
	"hatchet": 4.0, "mace": 6.0, "club": 1.0, "war_hammer": 8.0, "spear": 4.0, "pitchfork": 3.0,
	"buckler": 4.0, "round_shield": 6.0, "kite_shield": 8.0,
	"helm": 10.0, "great_helm": 16.0, "mail_coif": 20.0, "mail_shirt": 60.0, "mail_leggings": 40.0,
	"chausses": 30.0, "breastplate": 24.0, "vambraces": 8.0, "gauntlets": 12.0, "greaves": 8.0,
	"gambeson": 10.0, "leather_jerkin": 8.0,
}
const DEFAULT_MAKE_HOURS := 3.0

# ------------------------------------------------------------------ soldiers

## Survivors heal between battles, except tissues that don't grow back:
## these tissues stay as they are if they are below PERMANENT_BELOW.
const PERMANENT_TISSUES := ["eye", "ear", "nerve", "cord", "brain"]
const PERMANENT_BELOW := 0.15
## A healed cut deeper than this (condition lost) leaves a scar.
const SCAR_FROM := 0.3
## A survivor who can't do these any more after healing goes home (his gear
## stays in the stores): fight with a one-handed weapon in his good hand,
## walk (a lost foot leaves about 0.47 of it), and see.
## Clothes (shirts, tunics, trousers...) of the fallen are buried with them;
## everything the smithy can make or mend goes to the stores.
const HOME_IF_BELOW := {"weapon_one": 0.05, "walk": 0.5, "sight": 0.1}
