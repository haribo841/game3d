class_name ArmourModels
extends RefCounted
## Armour that adds solids on top of the body: plates, helmets, bracers,
## gauntlets, greaves, boots and high boots, and loose cloth that hangs
## (cloaks, capes, robes, dresses, togas, skirts). Only close up (LOD0 and
## LOD1); further away (LOD2, LOD3) armour is only the texture of the body, as
## it always was. Padding, leather jerkins, mail, coifs and the other clothes
## (shirts, tunics, coats, trousers, shoes, gloves, hoods...) are textures at
## every level.
##
## Each solid is built around the body part it covers, a little bigger than
## the part, so the part never pokes through. It is the convex hull of its
## corners (2 x corners - 4 triangles), and hangs on the same joint.
## Hanging cloth is different: its solids hang on joints of their own
## ("joint" in a piece, CLOTH_PARENT) that FighterModel turns every frame,
## so a skirt follows the legs and a cloak hangs down behind them.

## Triangles per piece (per arm, hand, leg or foot where worn in pairs):
## [LOD0, LOD1]. Dominika's table.
const BUDGET := {
	"breastplate": [64, 32],
	"leather_cap": [24, 12],
	"helm": [48, 24],
	"great_helm": [64, 32],
	"leather_bracers": [12, 8],
	"vambraces": [20, 12],
	"gauntlets": [16, 8],
	"greaves": [20, 12],
	"boots": [16, 8],
	"high_boots": [28, 16],     # the boot (16 / 8) and a shaft up the shin (12 / 8)
	# Hanging cloth (16 December 2026, docs/CLOTHING.md).
	"cape": [48, 32],           # a mantle over the shoulders (28 / 20), a back panel to the waist (20 / 12)
	"cloak": [68, 44],          # the cape's two, and a panel from the waist to the calves that swings (20 / 12)
	"short_skirt": [28, 20],    # a bell from the waist to the middle of the thighs
	"skirt": [28, 20],          # ...to below the knees
	"toga": [28, 20],           # ...to below the knees
	"long_skirt": [56, 40],     # to the knees (28 / 20), and a second bell from there to the ankles
	"robe": [56, 40],
	"dress": [56, 40],
}

## Hanging cloth: its joints and what each hangs from (a body joint or
## another cloth joint). FighterModel makes them when the cloth is put on.
##   skirt  between the hips: turns towards the knees
##   hem    below the knees: turns towards the ankles
##   cloak  at the waist behind the back: the cloak's lower panel swings
##          back on it (it hangs down, and never into the legs)
const CLOTH_PARENT := {"skirt": "hips", "hem": "skirt", "cloak": "spine"}
## The tile each piece of hanging cloth is made of.
const CLOTH_TILE := {"cloak": "drape", "cape": "drape", "robe": "drape", "dress": "drape",
		"toga": "toga_drape", "short_skirt": "drape_skirt", "skirt": "drape_skirt", "long_skirt": "drape_skirt"}
## Where the bells of skirts and long clothes end (below the hips' joint;
## metres, average build), and their width and depth there. Long ones have
## a second bell from the knees down that swings on its own.
const BELL := {
	"short_skirt": [-0.24, 0.245, 0.21],
	"skirt": [-0.5, 0.285, 0.265],
	"toga": [-0.52, 0.29, 0.27],
	"long_skirt": [-0.46, 0.28, 0.26],
	"robe": [-0.46, 0.28, 0.26],
	"dress": [-0.46, 0.28, 0.26],
}
const LONG := ["long_skirt", "robe", "dress"]
const KNEE := -0.44             # the hem joint, below the hips' joint
const HEM := [-0.82, 0.31, 0.3, 0.03]   # the long clothes' hem: height, width, depth, how far back
## Body parts whose texture the solids of a piece stand for close up (the
## rest of what it covers keeps its texture). Pieces not listed: all of them.
## A robe's solids are its skirt: its chest and sleeves are still texture.
const SOLID_HIDES := {
	"robe": ["upper_leg", "lower_leg"], "dress": ["upper_leg", "lower_leg"],
	"long_skirt": ["upper_leg", "lower_leg"], "skirt": ["upper_leg"], "toga": ["upper_leg"],
	"short_skirt": ["upper_leg"],
}

## Helmets wear the tiles of their own head style (FighterLook), the rest these.
const TILES := {
	"breastplate": {"front": "plate_front", "back": "plate_back", "all": "plate_side"},
	"fauld": {"all": "plate_lower"},
	"leather_bracers": {"all": "forearm_bracer", "top": "metal_dark", "bottom": "metal_dark"},
	"vambraces": {"all": "forearm_vambrace", "top": "metal_dark", "bottom": "metal_dark"},
	"gauntlets": {"all": "hand_gauntlet"},
	"greaves": {"all": "shin_greave", "top": "metal_dark", "bottom": "metal_dark"},
	"boots": {"all": "boot", "bottom": "boot_sole"},
	"boot_shaft": {"all": "shin_boot", "top": "boot_sole", "bottom": "boot_sole"},
	"nasal": {"all": "metal_plain"},
	"mantle": {"all": "drape", "top": "drape", "bottom": "lining"},
	"cloak_panel": {"all": "drape", "back": "drape", "front": "lining", "top": "lining", "bottom": "drape"},
}
const HELMET_STYLE := {"leather_cap": "cap", "helm": "helm", "great_helm": "great"}
## How much of a head tile, from the top, shows the helmet (the rest is face,
## hair and ears): the helmet solid gets that part of the tile.
const HELMET_ROWS := {"cap": 0.28, "helm": 0.37, "great": 1.0}
const BROW := 0.133          # caps and helms start just above the eyes (eye tops at 0.128)

static var _cache := {}


static func has_geometry(armor_id: String) -> bool:
	return BUDGET.has(armor_id)


## True when, close up, the piece's solids stand for its texture on this
## body part template (so the part shows what is worn under it).
static func hides(armor_id: String, template: String) -> bool:
	if not has_geometry(armor_id):
		return false
	if SOLID_HIDES.has(armor_id):
		return template in SOLID_HIDES[armor_id]
	return true


static func is_cloth(armor_id: String) -> bool:
	return CLOTH_TILE.has(armor_id)


## How far down a skirt, robe, dress or toga hangs (its lowest point, in the
## hips' space; INF for anything else).
static func hangs_to(armor_id: String) -> float:
	if armor_id in LONG:
		return HEM[0]
	if BELL.has(armor_id):
		return BELL[armor_id][0]
	return INF


## The ids of `worn` (outermost first) whose solids are all inside a skirt,
## robe, dress or toga worn over them that is at least as long: far away
## they are left out, as close up (see FighterModel.add_armour).
static func covered_cloth(worn: Array) -> Array:
	var out: Array = []
	var lowest := INF
	for id in worn:
		var y := hangs_to(id)
		if y == INF:
			continue
		if lowest <= y + 0.005:
			out.append(id)
		lowest = minf(lowest, y)
	return out


## The solids of one armour piece at a level (0 or 1): a list of
##   {"tmpl": body part it sits on (and whose joint it hangs from),
##    "points": corners (right side, average build, in that joint's space),
##    "tiles": tile dict or "" (helmets: the head style's tiles),
##    "kind": "metal", "leather" or "cloth", "links": points where it is tied to the part}
## Hanging cloth also has
##    "joint": the cloth joint it hangs on (CLOTH_PARENT), "pivot": where that
##             joint is (in the body part's joint space, like the points),
##    "link_to": the piece of this list it is tied to (-1: the body part),
##    "uv_box": (some) the box the tiles are spread over, so one picture
##              runs over two solids (a hem only at the very bottom).
## Pieces for arms, hands, legs and feet are made for both sides by the caller.
static func pieces(armor_id: String, lod: int) -> Array:
	var key := "%s%d" % [armor_id, lod]
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	var full := lod == 0
	match armor_id:
		"breastplate":
			# Breast and back plate in one shell, and a skirt of plates below.
			var torso := _body("upper_body", lod)
			var n := 8 if full else 4
			var turn := PI / n
			var pts := PackedVector3Array()
			var ys := [0.0, 0.22, 0.37]
			for k in 3:
				pts.append_array(_around(torso, ys[k], [ys[maxi(k - 1, 0)], ys[mini(k + 1, 2)]], n, turn, 0.012, true))
			out.append(_piece("upper_body", pts, TILES["breastplate"], "metal", [Vector3(0, 0.08, 0), Vector3(0, 0.3, 0)]))
			var belly := _body("lower_body", lod)
			var m := 6 if full else 4
			var fauld := _around(belly, 0.21, [0.07, 0.21], m, PI / m, 0.014)
			fauld.append_array(_around(belly, 0.07, [0.07, 0.21], m, PI / m, 0.024))
			out.append(_piece("lower_body", fauld, TILES["fauld"], "metal", [Vector3(0, 0.17, 0), Vector3(0, 0.1, 0)]))
		"leather_cap", "helm", "great_helm":
			out.append_array(_helmet(armor_id, lod))
		"leather_bracers", "vambraces":
			var arm := _body("lower_arm", lod)
			var n := 4 if armor_id == "leather_bracers" else 6
			if not full:
				n = 3 if armor_id == "leather_bracers" else 4
			var turn := PI / n if n != 3 else 0.0
			var pts := _around(arm, -0.04, [-0.215, -0.04], n, turn, 0.008)
			pts.append_array(_around(arm, -0.215, [-0.215, -0.04], n, turn, 0.008))
			out.append(_piece("lower_arm", pts, TILES[armor_id], "leather" if armor_id == "leather_bracers" else "metal",
					[Vector3(0, -0.08, 0), Vector3(0, -0.19, 0)]))
		"gauntlets":
			# The back of the hand and the palm; fingers show the gauntlet's tile.
			var hand := _body("hand", lod)
			var n := 5 if full else 3
			var lo := -0.07 if full else -0.06
			var pts := _around(hand, 0.016, [lo, 0.016], n, 0.0, 0.006)
			pts.append_array(_around(hand, lo, [lo, 0.016], n, 0.0, 0.006))
			out.append(_piece("hand", pts, TILES["gauntlets"], "metal", [Vector3(0, -0.02, 0), Vector3(0, -0.05, 0)]))
		"greaves":
			var leg := _body("lower_leg", lod)
			var n := 6 if full else 4
			var pts := _around(leg, 0.0, [-0.36, 0.0], n, PI / n, 0.008)
			pts.append_array(_around(leg, -0.36, [-0.36, 0.0], n, PI / n, 0.008))
			out.append(_piece("lower_leg", pts, TILES["greaves"], "metal", [Vector3(0, -0.08, 0), Vector3(0, -0.3, 0)]))
		"boots", "high_boots":
			var pts: PackedVector3Array
			if full:
				# Sole, toe cap and a cuff above the ankle (10 corners).
				pts = PackedVector3Array()
				for s in [-1.0, 1.0]:
					pts.append(Vector3(s * 0.058, -0.088, 0.07))
					pts.append(Vector3(s * 0.058, -0.088, -0.2))
					pts.append(Vector3(s * 0.05, -0.022, -0.2))
					pts.append(Vector3(s * 0.046, 0.075, 0.07))
					pts.append(Vector3(s * 0.046, 0.075, -0.05))
			else:
				# A wedge from the cuff at the heel to the toe (6 corners).
				pts = PackedVector3Array()
				for s in [-1.0, 1.0]:
					pts.append(Vector3(s * 0.058, -0.088, 0.075))
					pts.append(Vector3(s * 0.058, -0.088, -0.23))
					pts.append(Vector3(s * 0.058, 0.09, 0.075))
			out.append(_piece("foot", pts, TILES["boots"], "leather", [Vector3(0, -0.04, 0.0), Vector3(0, -0.05, -0.12)]))
			if armor_id == "high_boots":
				# The shaft: from the ankle to below the knee, inside where
				# greaves would go (they keep a wider margin).
				var leg := _body("lower_leg", lod)
				var n := 4 if full else 3
				var turn := PI / n if n != 3 else 0.0
				var shaft := _around(leg, -0.12, [-0.36, -0.12], n, turn, 0.005)
				shaft.append_array(_around(leg, -0.36, [-0.36, -0.12], n, turn, 0.005))
				out.append(_piece("lower_leg", shaft, TILES["boot_shaft"], "leather", [Vector3(0, -0.18, 0), Vector3(0, -0.3, 0)]))
		"cape", "cloak":
			out.append_array(_cloak(armor_id == "cloak", full))
		"short_skirt", "skirt", "toga", "long_skirt", "robe", "dress":
			out.append_array(_skirt(armor_id, full))
	_cache[key] = out
	return out


## A cape: a mantle over the shoulders (flat on top, the neck comes out of
## it; wide enough for the tops of the arms) and a panel down the back to
## the waist. A cloak adds a panel from the waist to the calves that hangs
## on the "cloak" joint. The panels stand off the back as far as a
## breastplate's back and a little more.
static func _cloak(long: bool, full: bool) -> Array:
	var out: Array = []
	var torso := _body("upper_body", 0)
	var back := -INF
	for q in torso:
		back = maxf(back, q.z)
	var zi := back + 0.035                # the panels' inner face
	var n := 8 if full else 6
	var turn := PI / n
	var grow := 1.0 / cos(PI / n)         # the ring's flat sides as wide as asked
	var mantle := ShapeKit.ring(n, 0.395, 0.3 * grow, 0.16 * grow, turn, Vector2(0, 0.01))
	mantle.append_array(ShapeKit.ring(n, 0.25, 0.335 * grow, 0.175 * grow, turn, Vector2(0, 0.012)))
	out.append(_cloth_piece("upper_body", mantle, TILES["mantle"], [Vector3(0, 0.33, 0), Vector3(0, 0.38, 0)], "", Vector3.ZERO, -1))
	var upper := _slab(0.37, -0.01, 0.25, 0.28, zi, zi, full)
	out.append(_cloth_piece("upper_body", upper, TILES["cloak_panel"], [Vector3(0, 0.34, zi + 0.01)], "", Vector3.ZERO, 0))
	if long:
		var pivot := Vector3(0, 0.0, zi)
		var lower := _slab(0.015, -0.7, 0.27, 0.31, zi, zi, full)
		out.append(_cloth_piece("upper_body", lower, TILES["cloak_panel"], [Vector3(0, 0.005, zi + 0.01)], "cloak", pivot, 1))
		# One picture over both panels: the hem only at the bottom.
		var box := AABB(Vector3(-0.31, -0.7, zi), Vector3(0.62, 1.07, 0.05))
		out[1]["uv_box"] = box
		out[2]["uv_box"] = box
	return out


## A panel of cloth hanging behind the back, from y0 down to y1: flat on the
## inside (at z_in), bulging out a little in the middle. Close up its
## cross-section has 6 corners, at LOD1 4 (a thin box).
static func _slab(y0: float, y1: float, half0: float, half1: float, z0: float, z1: float, full: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	for lv in [[y0, half0, z0], [y1, half1, z1]]:
		var y: float = lv[0]
		var w: float = lv[1]
		var z: float = lv[2]
		if full:
			out.append(Vector3(-w, y, z))
			out.append(Vector3(-w, y, z + 0.016))
			out.append(Vector3(-w * 0.45, y, z + 0.042))
			out.append(Vector3(w * 0.45, y, z + 0.042))
			out.append(Vector3(w, y, z + 0.016))
			out.append(Vector3(w, y, z))
		else:
			out.append(Vector3(-w, y, z))
			out.append(Vector3(-w, y, z + 0.03))
			out.append(Vector3(w, y, z + 0.03))
			out.append(Vector3(w, y, z))
	return out


## A skirt's bell: round the hips just below a breastplate's skirt of plates
## (wide enough for everything of the hips below it), opening out to its hem
## (BELL). Long clothes add a second bell from the knees down, on the "hem"
## joint, which starts a little inside the first so the seam never opens.
## Clothes worn further out are a little wider (by their layer), so two
## bells never lie on each other.
static func _skirt(armor_id: String, full: bool) -> Array:
	var out: Array = []
	var belly := _body("lower_body", 0)
	var n := 8 if full else 6
	var turn := PI / n
	var grow := 1.0 / cos(PI / n)
	var b: Array = BELL[armor_id]
	var extra := 0.006 * float(ArmorData.ARMOR[armor_id]["layer"])
	var tiles := {"all": CLOTH_TILE[armor_id], "top": "lining", "bottom": "lining"}
	var bell := _around(belly, 0.06, [-0.08, 0.06], n, turn, 0.012 + extra)
	bell.append_array(ShapeKit.ring(n, b[0], (b[1] + extra) * grow, (b[2] + extra) * grow, turn, Vector2(0, 0.01)))
	out.append(_cloth_piece("lower_body", bell, tiles, [Vector3(0, 0.04, 0), Vector3(0, -0.04, 0)], "skirt", Vector3.ZERO, -1))
	if armor_id in LONG:
		var hem := ShapeKit.ring(n, KNEE + 0.025, (b[1] + extra - 0.012) * grow, (b[2] + extra - 0.012) * grow, turn, Vector2(0, 0.01))
		hem.append_array(ShapeKit.ring(n, HEM[0], (HEM[1] + extra) * grow, (HEM[2] + extra) * grow, turn, Vector2(0, HEM[3])))
		out.append(_cloth_piece("lower_body", hem, tiles, [Vector3(0, KNEE + 0.01, 0)], "hem", Vector3(0, KNEE, 0), 0))
		# One picture over both bells: the hem only at the bottom.
		var box := AABB(Vector3(-0.36, HEM[0], -0.36), Vector3(0.72, 0.06 - HEM[0], 0.72))
		out[0]["uv_box"] = box
		out[1]["uv_box"] = box
	return out


static func _cloth_piece(tmpl: String, pts: PackedVector3Array, tiles: Dictionary, links: Array,
		joint: String, pivot: Vector3, link_to: int) -> Dictionary:
	var e := _piece(tmpl, pts, tiles, "cloth", links)
	e["joint"] = joint
	e["pivot"] = pivot
	e["link_to"] = link_to
	return e


## Triangles one armour piece adds at a level, counting both sides of a pair.
static func triangles(armor_id: String, lod: int) -> int:
	if lod >= 2 or not has_geometry(armor_id):
		return 0
	var n := 0
	for p in pieces(armor_id, lod):
		var t: int = ShapeKit.hull(p["points"], {"all": "skin"}).build_mesh().get_faces().size() / 3
		n += t * (2 if _paired(p["tmpl"]) else 1)
	return n


static func _paired(tmpl: String) -> bool:
	return tmpl in ["upper_arm", "lower_arm", "hand", "upper_leg", "lower_leg", "foot"]


static func _piece(tmpl: String, pts: PackedVector3Array, tiles, kind: String, links: Array) -> Dictionary:
	return {"tmpl": tmpl, "points": pts, "tiles": tiles, "kind": kind, "links": links}


## Open helm: dome 40 + nose guard 8; great helm: one barrel 64; cap: 24.
static func _helmet(armor_id: String, lod: int) -> Array:
	var head := PackedVector3Array()
	for p in BodyModels.pieces("head", lod):
		if p["sub"] in ["", "jaw", "nose"]:
			head.append_array(p["points"])
	if lod == 0:
		for sub in ["eye", "ear"]:
			for p in BodyModels.pieces(sub, 0):
				head.append_array(p["points"])
				head.append_array(_mirror(p["points"]))
	var top_y := 0.0
	for q in head:
		top_y = maxf(top_y, q.y)
	var full := lod == 0
	var pts := PackedVector3Array()
	var out: Array = []
	match armor_id:
		"leather_cap":
			# Brow band (above the eyes), crown and a ridge on top (LOD0 14 corners, LOD1 8).
			var n := 6 if full else 4
			pts.append_array(_around(head, BROW, [BROW, top_y], n, PI / n, 0.008))
			if full:
				pts.append_array(_around(head, 0.205, [BROW, top_y], n, PI / n, 0.008))
				pts.append(Vector3(0, top_y + 0.014, -0.06))
				pts.append(Vector3(0, top_y + 0.014, 0.05))
			else:
				pts.append_array(_around(head, top_y + 0.012, [BROW, top_y], n, PI / n, 0.004))
		"helm":
			# A dome from the brow up (the eyes stay free), and a nose guard close up.
			var n := 8 if full else 6
			pts.append_array(_around(head, BROW, [BROW, top_y], n, PI / n, 0.009))
			pts.append_array(_around(head, 0.2, [BROW, top_y], n, PI / n, 0.009))
			if full:
				pts.append_array(_around(head, top_y + 0.012, [0.2, top_y], 6, PI / 6, 0.004))
			else:
				pts.append(Vector3(0, top_y + 0.016, -0.05))
				pts.append(Vector3(0, top_y + 0.016, 0.045))
			if full:
				var nasal := PackedVector3Array([Vector3(-0.007, 0.142, -0.134), Vector3(0.007, 0.142, -0.134),
						Vector3(0, 0.142, -0.143), Vector3(-0.006, 0.035, -0.149), Vector3(0.006, 0.035, -0.149),
						Vector3(0, 0.035, -0.158)])
				out.append(_piece("head", nasal, TILES["nasal"], "metal", [Vector3(0, 0.11, -0.13)]))
		"great_helm":
			# A barrel over the whole head with a flat-ish top (LOD0 34 corners, LOD1 18).
			# Each ring goes round the head from the ring below it to the ring
			# above it, so the solid between two rings always holds the head.
			var ys := [-0.045, 0.07, 0.16, top_y - 0.012] if full else [-0.045, top_y - 0.03]
			for k in ys.size():
				var span := [ys[maxi(k - 1, 0)], ys[mini(k + 1, ys.size() - 1)]]
				if k == ys.size() - 1:
					span[1] = top_y
				pts.append_array(_around(head, ys[k], span, 8, PI / 8, 0.01))
			pts.append(Vector3(0, top_y + 0.014, -0.05))
			pts.append(Vector3(0, top_y + 0.014, 0.04))
	out.push_front(_piece("head", pts, "", "leather" if armor_id == "leather_cap" else "metal",
			[Vector3(0, 0.16, -0.01), Vector3(0, 0.22, -0.01)]))
	return out


## The main solid of a body part (all its corners), average build, right side.
static func _body(tmpl: String, lod: int) -> PackedVector3Array:
	return BodyModels.pieces(tmpl, lod)[0]["points"]


static func _mirror(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q in pts:
		out.append(Vector3(-q.x, q.y, q.z))
	return out


## A ring of n corners at height y that goes round everything the body's
## solid has between the heights in `span` (lowest and highest), with `margin`
## to spare. Rings made this way, one above the other, always hold the body
## between them, so the part never shows through the armour.
## own = true: the ring only goes round the body at its own height and at the
## body's corners inside the span (not at the span's ends). That is enough when
## the span runs from the ring below to the ring above, and lets a cuirass be
## narrow at the waist and wide at the chest.
static func _around(body: PackedVector3Array, y: float, span: Array, n: int, turn: float, margin: float, own := false) -> PackedVector3Array:
	var lo := INF
	var hi := -INF
	for v in span:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	# Everything of the body between lo and hi, seen from above.
	var b_lo := INF
	var b_hi := -INF
	for q in body:
		b_lo = minf(b_lo, q.y)
		b_hi = maxf(b_hi, q.y)
	lo = clampf(lo, b_lo, b_hi)
	hi = clampf(hi, b_lo, b_hi)
	var heights := [clampf(y, b_lo, b_hi)] if own else [lo, hi]
	for q in body:
		if q.y > lo + 1e-4 and q.y < hi - 1e-4:
			heights.append(q.y)
	var flat := PackedVector2Array()
	for h in heights:
		flat.append_array(_section(body, h))
	# The ring's shape: as wide and deep as the body there, then grown until
	# every point is inside.
	var ex := 0.0
	var ez := 0.0
	var cz := 0.0
	var zmin := INF
	var zmax := -INF
	for q in flat:
		ex = maxf(ex, absf(q.x))
		zmin = minf(zmin, q.y)
		zmax = maxf(zmax, q.y)
	cz = (zmin + zmax) * 0.5
	ez = (zmax - zmin) * 0.5
	var unit := ShapeKit.ring(n, 0.0, 1.0, 1.0, turn)
	var mx := 0.0
	var mz := 0.0
	for q in unit:
		mx = maxf(mx, absf(q.x))
		mz = maxf(mz, absf(q.z))
	var ring2 := PackedVector2Array()
	for q in unit:
		ring2.append(Vector2(q.x / mx * (ex + margin), q.z / mz * (ez + margin)))
	var grow := 1.0
	for i in n:
		var a := ring2[i]
		var b := ring2[(i + 1) % n]
		var e := b - a
		var nrm := Vector2(e.y, -e.x).normalized()
		if nrm.dot(a) < 0.0:
			nrm = -nrm
		var reach := nrm.dot(a)
		for q in flat:
			var need := nrm.dot(q - Vector2(0, cz)) + margin
			grow = maxf(grow, need / maxf(reach, 1e-6))
	var out := PackedVector3Array()
	for q in ring2:
		out.append(Vector3(q.x * grow, y, cz + q.y * grow))
	return out


## Where the convex solid with these corners crosses the height y: points
## (x, z) whose outline is the cross-section.
static func _section(body: PackedVector3Array, y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in body.size():
		var a := body[i]
		if absf(a.y - y) < 1e-6:
			out.append(Vector2(a.x, a.z))
		for j in range(i + 1, body.size()):
			var b := body[j]
			if (a.y - y) * (b.y - y) < 0.0:
				var t := (y - a.y) / (b.y - a.y)
				var p := a.lerp(b, t)
				out.append(Vector2(p.x, p.z))
	return out
