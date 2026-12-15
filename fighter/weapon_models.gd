class_name WeaponModels
extends RefCounted
## Low-poly weapons and shields, made of convex pieces so they can be cut too,
## at four levels of detail (LOD0 close up .. LOD3 very far).
##
## Weapons are built standing up (+Y = towards the tip, the blade's width
## along Z, its edge towards -Z), then turned so they point forward out of the
## fist (-Z in the hand's space) with the edge facing down. Each weapon is a
## list of [ConvexPiece, link point, link to]: every piece is tied to the one
## before it at that point (or to piece number `link to`), and the first piece
## is tied to the hand. So a pommel, a guard, a blade or an axe head can come
## off on its own.
##
## Every piece is a convex hull, so it draws 2 x corners - 4 triangles:
## 4 corners = 4 triangles, 5 = 6, 6 = 8, 8 = 12 (a box), 10 = 16, 14 = 24.
## The budgets (whole weapon, per level) are Dominika's table.

const TO_HAND := Basis(Vector3(1, 0, 0), -PI / 2)        # +Y -> -Z, +Z -> +Y

const BUDGET := {
	"dagger": [36, 20, 12, 8],
	"sword": [60, 36, 24, 12],
	"longsword": [68, 40, 24, 12],
	"hatchet": [42, 24, 16, 12],
	"battle_axe": [56, 32, 20, 12],
	"great_axe": [68, 40, 24, 12],
	"mace": [56, 32, 20, 12],
	"club": [32, 20, 12, 8],
	"war_hammer": [56, 32, 20, 12],
	"spear": [44, 24, 16, 12],
	"pitchfork": [72, 44, 24, 12],
	"buckler": [48, 28, 16, 12],
	"round_shield": [64, 44, 28, 16],
	"kite_shield": [52, 32, 24, 12],
}

const BLADE := {"left": "blade", "right": ["blade", true], "all": "metal_plain"}
const DARK := {"all": "metal_dark"}
const PLAIN := {"all": "metal_plain"}
const WOOD := {"all": "wood_handle", "top": "wood_end", "bottom": "wood_end"}
const GRIP := {"all": "grip"}
const AXE := {"left": "axe_head", "right": ["axe_head", true], "all": "metal_dark"}

## Sword sizes: grip length, blade length, half width, half guard.
const SWORDS := {
	"dagger": [0.05, 0.22, 0.016, 0.07],
	"sword": [0.06, 0.66, 0.024, 0.09],
	"longsword": [0.14, 0.86, 0.026, 0.11],
}
## Axes: haft [bottom, top, radius], head [haft_lo, haft_hi, edge_lo, edge_hi,
## depth, half thickness].
const AXES := {
	"hatchet": [[-0.1, 0.38, 0.016], [0.27, 0.37, 0.22, 0.41, 0.15, 0.007]],
	"battle_axe": [[-0.12, 0.62, 0.017], [0.48, 0.6, 0.42, 0.66, 0.18, 0.008]],
	"great_axe": [[-0.45, 0.98, 0.02], [0.76, 0.93, 0.66, 1.01, 0.25, 0.01]],
}


static func build(weapon_id: String, lod := 0) -> Array:
	var parts: Array = []
	if SWORDS.has(weapon_id):
		_sword(parts, weapon_id, lod)
	elif AXES.has(weapon_id):
		_axe(parts, weapon_id, lod)
	else:
		match weapon_id:
			"mace":
				_mace(parts, lod)
			"club":
				var n: int = [9, 6, 4, 3][lod]
				var pts := ShapeKit.ring(n, -0.1, 0.02, 0.02, PI / n)
				pts.append_array(ShapeKit.ring(n, 0.62, 0.046, 0.046, PI / n))
				_add(parts, _wood(pts, "club%d" % n), Vector3.ZERO)
			"war_hammer":
				_hammer(parts, lod)
			"spear":
				_spear(parts, lod)
			"pitchfork":
				_pitchfork(parts, lod)
	# Point everything forward out of the fist.
	var xf := Transform3D(TO_HAND, Vector3.ZERO)
	for entry in parts:
		entry[0] = (entry[0] as ConvexPiece).transformed(xf)
		entry[1] = xf * entry[1]
	return parts


## Shields hang on the outside of the left forearm, face pointing out (-X).
## Built lying flat (face up, +Y); x runs along the forearm, z across it.
static func build_shield(shield_id: String, lod := 0) -> Array:
	var parts: Array = []
	match shield_id:
		"round_shield":
			# LOD0: board and rim 44 (24 corners), boss 12, strap 8.
			var n: int = [12, 10, 8, 5][lod]
			_board(parts, ShapeKit.ngon(n, 0.3, 0.3), 0.0125, "shield_round", "wood", "round%d" % lod)
			if lod == 0:
				_boss(parts, 0.075, true)
				_strap(parts, 0.0125)
			elif lod == 1:
				_boss(parts, 0.075, false)
		"kite_shield":
			# LOD0: board 44 (12-sided outline), strap 8.
			_board(parts, _kite_outline(lod), 0.0125, "shield_kite", "wood", "kite%d" % lod)
			if lod == 0:
				_strap(parts, 0.0125)
			elif lod == 1:
				var tet := ShapeKit.hull(PackedVector3Array([Vector3(-0.05, -0.012, -0.02), Vector3(0.05, -0.012, -0.02),
						Vector3(0, -0.012, 0.03), Vector3(0, -0.03, 0)]), GRIP)
				_add(parts, ShapeKit.finish(tet, "cap_wood", "wood", false), Vector3(0, -0.013, 0), 0)
		"buckler":
			# LOD0: a ten-sided steel disc 36 and its boss 12.
			var n: int = [10, 6, 5, 4][lod]
			_board(parts, ShapeKit.ngon(n, 0.17, 0.17, PI / 4 if n == 4 else 0.0), 0.01, "metal_plain", "metal",
					"buckler%d" % lod)
			if lod == 0:
				_boss(parts, 0.05, true)
			elif lod == 1:
				_boss(parts, 0.05, false)
		_:
			return []
	# Face (+Y) -> -X, the outline's x -> along the forearm (+Y).
	var xf := Transform3D(Basis(Vector3(0, 0, 1), PI / 2), Vector3.ZERO)
	for entry in parts:
		entry[0] = (entry[0] as ConvexPiece).transformed(xf)
		entry[1] = xf * entry[1]
	return parts


## Triangles one weapon or shield draws at a level (for the tests and the Armoury).
static func triangles(id: String, lod: int) -> int:
	var parts: Array = build_shield(id, lod) if ArmorData.SHIELDS.has(id) else build(id, lod)
	var n := 0
	for entry in parts:
		n += (entry[0] as ConvexPiece).build_mesh().get_faces().size() / 3
	return n


# ----------------------------------------------------------------- weapons

static func _add(parts: Array, piece: ConvexPiece, link_point: Vector3, link_to := -1) -> void:
	parts.append([piece, link_point, link_to])


static func _metal(pts: PackedVector3Array, tiles: Dictionary, key := "") -> ConvexPiece:
	return ShapeKit.finish(ShapeKit.hull(pts, tiles, null, {}, key), "cap_metal", "metal", false)


static func _wood(pts: PackedVector3Array, key := "", tiles := WOOD) -> ConvexPiece:
	return ShapeKit.finish(ShapeKit.hull(pts, tiles, null, {}, key), "cap_wood", "wood", true, Vector3.ZERO, Vector3.UP)


## Swords and daggers. LOD0 sword: grip 16, pommel 8, guard 12, blade 24.
static func _sword(parts: Array, id: String, lod: int) -> void:
	var s: Array = SWORDS[id]
	var grip: float = s[0]
	var w: float = s[2]
	var guard: float = s[3]
	var y0 := grip * 0.6
	var b0 := y0 + 0.025
	var b1 := b0 + float(s[1])
	var tip := b1 + w * 3.2
	var dagger := id == "dagger"
	var long := id == "longsword"
	var pc := Vector3(0, -grip - 0.018, 0)
	if lod >= 2 and dagger:
		# One piece from the pommel to the point: LOD2 8 corners, LOD3 6.
		var pts := ShapeKit.ring(3, -grip, 0.012, 0.012) if lod == 2 else \
				PackedVector3Array([Vector3(-0.01, -grip, 0), Vector3(0.01, -grip, 0)])
		if lod == 3:
			pts.append(Vector3(0, -grip, 0.012))
			pts.append_array(PackedVector3Array([Vector3(0, b0, -w), Vector3(0, b0, w)]))
		else:
			pts.append_array(_diamond(b0, 0.006, w))
		pts.append(Vector3(0, tip, 0))
		_add(parts, _metal(pts, BLADE), Vector3.ZERO)
		return
	if lod >= 2:
		# Blade and guard (and on LOD2 a stub of a grip): 12 + 8 + 4, or 8 + 4.
		var bl := _diamond(b0, 0.006, w)
		if lod == 2:
			bl.append_array(_diamond(tip - w, 0.004, w * 0.6))
		else:
			bl.append(Vector3(-0.002, tip, 0))
			bl.append(Vector3(0.002, tip, 0))
		var g := _tri_bar_z(y0, y0 + 0.025, 0.016, guard) if lod == 2 else PackedVector3Array([
				Vector3(-0.014, y0, -guard * 0.8), Vector3(0.014, y0, -guard * 0.8),
				Vector3(0, y0 + 0.02, guard * 0.8), Vector3(0, y0, 0)])
		if lod == 2:
			_add(parts, _wood(PackedVector3Array([Vector3(-0.014, y0, -0.012), Vector3(0.014, y0, -0.012),
					Vector3(0, y0, 0.016), Vector3(0, -grip, 0)]), "", GRIP), Vector3.ZERO)
			_add(parts, _metal(g, DARK), Vector3(0, y0 + 0.005, 0), 0)
		else:
			_add(parts, _metal(g, DARK), Vector3(0, y0 + 0.005, 0))
		_add(parts, _metal(bl, BLADE), Vector3(0, b0 + 0.004, 0))
		return
	# Grip: LOD0 sword 10 corners, longsword 12, dagger 6; LOD1 6 or 8.
	var gn := 5
	if dagger:
		gn = 3
	elif long:
		gn = 6 if lod == 0 else 4
	elif lod == 1:
		gn = 3
	var gp := ShapeKit.ring(gn, -grip, 0.015, 0.017, PI / gn)
	gp.append_array(ShapeKit.ring(gn, y0, 0.015, 0.017, PI / gn))
	if dagger and lod == 1:
		# The whole hilt is one box (8 corners): grip and guard.
		gp = ShapeKit.box_points(Rect2(-0.016, -guard * 0.6, 0.032, guard * 1.2),
				Rect2(-0.016, -guard * 0.6, 0.032, guard * 1.2), -grip, y0 + 0.022)
	_add(parts, _wood(gp, "grip%d_%s%d" % [gn, id, lod], GRIP), Vector3.ZERO)
	# Pommel: 6 corners (LOD0), 5 (LOD1), 4 (dagger LOD0), none (dagger LOD1).
	var pm := PackedVector3Array()
	if dagger and lod == 0:
		pm = PackedVector3Array([pc + Vector3(-0.016, 0.01, -0.01), pc + Vector3(0.016, 0.01, -0.01),
				pc + Vector3(0, 0.01, 0.018), pc + Vector3(0, -0.014, 0)])
	elif lod == 0:
		pm = PackedVector3Array([pc + Vector3(-0.022, 0, 0), pc + Vector3(0.022, 0, 0), pc + Vector3(0, 0, -0.024),
				pc + Vector3(0, 0, 0.024), pc + Vector3(0, 0.018, 0), pc + Vector3(0, -0.018, 0)])
	elif not dagger:
		pm = PackedVector3Array([pc + Vector3(-0.02, 0, -0.012), pc + Vector3(0.02, 0, -0.012),
				pc + Vector3(0, 0, 0.022), pc + Vector3(0, 0.018, 0), pc + Vector3(0, -0.018, 0)])
	if not pm.is_empty():
		_add(parts, _metal(pm, DARK), Vector3(0, -grip - 0.005, 0), 0)
	# Guard: a box (8 corners) on swords at LOD0, a three-sided bar (6) otherwise.
	if not (dagger and lod == 1):
		var cp := _tri_bar_z(y0, y0 + 0.025, 0.016, guard)
		if not dagger and lod == 0:
			cp = ShapeKit.box_points(Rect2(-0.016, -guard, 0.032, guard * 2), Rect2(-0.016, -guard, 0.032, guard * 2),
					y0, y0 + 0.025)
		_add(parts, _metal(cp, DARK), Vector3(0, y0 + 0.005, 0), 0)
	# Blade: LOD0 sword 14 corners (24 triangles), longsword 16, dagger 10;
	# LOD1 9 corners (dagger 6).
	var bl := PackedVector3Array()
	if dagger:
		bl = _diamond(b0, 0.005, w)
		if lod == 0:
			bl.append_array(_diamond(b0 + float(s[1]) * 0.6, 0.004, w * 0.8))
	elif lod == 0:
		bl = ShapeKit.ring(6, b0, 0.006, w)
		if long:
			bl.append_array(ShapeKit.ring(6, b0 + float(s[1]) * 0.5, 0.0055, w * 0.85))
			bl.append(Vector3(0, b1, -w * 0.7))
			bl.append(Vector3(0, b1, w * 0.7))
		else:
			bl.append_array(ShapeKit.ring(6, b1, 0.005, w * 0.7))
	else:
		bl = _diamond(b0, 0.006, w)
		bl.append_array(_diamond(b1, 0.005, w * 0.7))
	if lod == 0 or dagger:
		bl.append(Vector3(-0.0015, tip, 0))
		bl.append(Vector3(0.0015, tip, 0))
	else:
		bl.append(Vector3(0, tip, 0))
	_add(parts, _metal(bl, BLADE, "blade_%s%d" % [id, lod]), Vector3(0, b0 + 0.004, 0), parts.size() - 1)


## Axes: haft, head, and on the bigger ones a cap or a spike on the butt.
## LOD0: hatchet 18 + 24, battle axe 20 + 28 + 8, great axe 20 + 36 + 12.
static func _axe(parts: Array, id: String, lod: int) -> void:
	var haft: Array = AXES[id][0]
	var head: Array = AXES[id][1]
	var r: float = haft[2]
	var hy0: float = haft[0]
	var hy1: float = haft[1]
	var great := id == "great_axe"
	var hatchet := id == "hatchet"
	# Haft corners: LOD0 12 (hatchet 11), LOD1 8, LOD2 6 (great axe 8), LOD3 6.
	var hn := 3
	match lod:
		0:
			hn = 5 if hatchet else 6
		1:
			hn = 4
		2:
			hn = 4 if great else 3
	var hp := ShapeKit.ring(hn, hy0, r, r * 1.15, PI / hn)
	hp.append_array(ShapeKit.ring(hn, hy1, r, r * 1.15, PI / hn))
	if lod == 0 and hatchet:
		hp.append(Vector3(0, hy0 - 0.012, 0))      # a rounded end
	_add(parts, _wood(hp, "haft%d_%s" % [hn, id]), Vector3.ZERO)
	var hl: float = head[0]
	var hh: float = head[1]
	var el: float = head[2]
	var eh: float = head[3]
	var depth: float = head[4]
	var t: float = head[5]
	var mid := (hl + hh) * 0.5
	if lod == 3:
		_add(parts, _metal(PackedVector3Array([Vector3(0, mid, 0.03), Vector3(0, eh, -depth),
				Vector3(0, el, -depth), Vector3(t * 2.5, mid, -depth * 0.4)]), AXE), Vector3(0, mid, 0.01))
		return
	# The head's outline (along the haft, towards the edge): corners where it
	# grips the haft, the cheeks, and the edge.
	var edge := 0
	var cheeks := false
	var on_haft := 2
	match lod:
		0:
			edge = {"hatchet": 3, "battle_axe": 4, "great_axe": 6}[id]
			cheeks = true
		1:
			edge = 2
			cheeks = not hatchet
		2:
			edge = 2
			on_haft = 1 if hatchet else 2
	var outline: Array = []
	if on_haft == 2:
		outline.append(Vector2(hl, 0.03))
		outline.append(Vector2(hh, 0.03))
	else:
		outline.append(Vector2(mid, 0.03))
	if cheeks:
		outline.append((Vector2(hh, 0.03) + Vector2(eh, -depth)) * 0.5 + Vector2(0.012, 0))
	for i in edge:
		var u := float(i) / maxf(edge - 1, 1)
		var bulge := sin(PI * u) * 0.012 if edge > 2 else 0.0
		outline.append(Vector2(lerpf(eh, el, u), -depth - bulge))
	if cheeks:
		outline.append((Vector2(hl, 0.03) + Vector2(el, -depth)) * 0.5 - Vector2(0.012, 0))
	var pts := PackedVector3Array()
	for q: Vector2 in outline:
		# Thick where it holds the haft, thin at the edge.
		var k := clampf((q.y - 0.03) / (-depth - 0.03), 0.0, 1.0)
		var th := lerpf(t * 1.8, t * 0.6, k)
		pts.append(Vector3(-th, q.x, q.y))
		pts.append(Vector3(th, q.x, q.y))
	_add(parts, _metal(pts, AXE, "axe_%s%d" % [id, lod]), Vector3(0, mid, 0.01))
	# Butt: battle axe LOD0 a cap (6 corners); great axe LOD0 a box (8), LOD1 a cap (6).
	var cap := PackedVector3Array()
	if great and lod == 0:
		cap = ShapeKit.box_points(Rect2(-r * 1.3, -r * 1.4, r * 2.6, r * 2.8), Rect2(-r * 1.3, -r * 1.4, r * 2.6, r * 2.8),
				hy0 - 0.005, hy0 + 0.06)
	elif (great and lod == 1) or (id == "battle_axe" and lod == 0):
		cap = ShapeKit.ring(3, hy0 + 0.04, r * 1.4, r * 1.5)
		cap.append_array(ShapeKit.ring(3, hy0 - 0.008, r * 1.4, r * 1.5))
	if not cap.is_empty():
		_add(parts, _metal(cap, DARK), Vector3(0, hy0 + 0.02, 0), 0)


## Mace: haft, a heavy core, and on LOD0 four flanges (12 + 12 + 4 x 8).
static func _mace(parts: Array, lod: int) -> void:
	var y0 := 0.42
	var y1 := 0.55
	var haft := ShapeKit.box_points(Rect2(-0.016, -0.018, 0.032, 0.036), Rect2(-0.016, -0.018, 0.032, 0.036), -0.1, 0.46) \
			if lod <= 1 else _tri_prism_y(-0.1, 0.46, 0.017)
	_add(parts, _wood(haft), Vector3.ZERO)
	var core: PackedVector3Array
	match lod:
		0, 2:
			core = ShapeKit.box_points(Rect2(-0.036, -0.036, 0.072, 0.072), Rect2(-0.036, -0.036, 0.072, 0.072), y0, y1)
		1:
			core = ShapeKit.ring(6, y0, 0.045, 0.045)
			core.append_array(ShapeKit.ring(6, y1, 0.045, 0.045))
		3:
			core = PackedVector3Array([Vector3(-0.04, y0, -0.03), Vector3(0.04, y0, -0.03), Vector3(0, y0, 0.045),
					Vector3(0, y1, 0)])
	_add(parts, _metal(core, DARK), Vector3(0, y0 + 0.02, 0))
	if lod != 0:
		return
	var core_index := parts.size() - 1
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI / 2 + PI / 4)
		var f := PackedVector3Array()
		for side in [-0.006, 0.006]:
			for q in [Vector2(0.03, y0 + 0.01), Vector2(0.074, (y0 + y1) * 0.5), Vector2(0.03, y1 - 0.01)]:
				f.append(turn * Vector3(q.x, q.y, side))
		_add(parts, _metal(f, PLAIN), turn * Vector3(0.035, (y0 + y1) * 0.5, 0), core_index)


## War hammer: haft, head, back spike and top spike (LOD0 20 + 20 + 8 + 8).
static func _hammer(parts: Array, lod: int) -> void:
	_add(parts, _wood(_haft(lod, -0.1, 0.56, 0.016), "hammer_haft%d" % lod), Vector3.ZERO)
	var head: PackedVector3Array
	if lod == 0:
		# A six-sided block across the haft (12 corners).
		head = PackedVector3Array()
		for z in [-0.075, 0.055]:
			for i in 6:
				var a := TAU * i / 6.0 + PI / 6
				head.append(Vector3(0.026 * cos(a), 0.535 + 0.038 * sin(a), z))
	elif lod == 3:
		head = PackedVector3Array([Vector3(-0.024, 0.5, -0.075), Vector3(0.024, 0.5, -0.075), Vector3(0, 0.57, -0.075),
				Vector3(0, 0.535, 0.1)])
	else:
		head = ShapeKit.box_points(Rect2(-0.024, -0.075, 0.048, 0.13), Rect2(-0.024, -0.075, 0.048, 0.13), 0.5, 0.57)
	_add(parts, _metal(head, DARK, "hammer_head%d" % lod), Vector3(0, 0.53, 0))
	if lod >= 2:
		return
	var spike := PackedVector3Array([Vector3(-0.016, 0.52, 0.05), Vector3(0.016, 0.52, 0.05), Vector3(0.016, 0.55, 0.05),
			Vector3(-0.016, 0.55, 0.05), Vector3(-0.002, 0.535, 0.15), Vector3(0.002, 0.535, 0.15)])
	_add(parts, _metal(spike, DARK), Vector3(0, 0.535, 0.055), 1)
	if lod == 0:
		var top := PackedVector3Array([Vector3(-0.012, 0.565, -0.012), Vector3(0.012, 0.565, -0.012),
				Vector3(0.012, 0.565, 0.012), Vector3(-0.012, 0.565, 0.012),
				Vector3(-0.002, 0.64, 0), Vector3(0.002, 0.64, 0)])
		_add(parts, _metal(top, DARK), Vector3(0, 0.567, 0), 1)


## Spear: haft, socket (LOD0) and a leaf-shaped point (LOD0 20 + 12 + 12).
static func _spear(parts: Array, lod: int) -> void:
	_add(parts, _wood(_haft(lod, -0.9, 1.0, 0.017), "spear_haft%d" % lod), Vector3.ZERO)
	if lod == 0:
		var socket := ShapeKit.box_points(Rect2(-0.02, -0.02, 0.04, 0.04), Rect2(-0.016, -0.016, 0.032, 0.032), 0.98, 1.06)
		_add(parts, _metal(socket, DARK), Vector3(0, 1.0, 0))
	var tip: PackedVector3Array
	if lod == 3:
		tip = PackedVector3Array([Vector3(-0.008, 1.0, -0.01), Vector3(0.008, 1.0, -0.01), Vector3(0, 1.0, 0.03),
				Vector3(0, 1.32, 0)])
	else:
		tip = _diamond(1.06 if lod == 0 else 1.0, 0.009, 0.014)
		if lod <= 1:
			tip.append(Vector3(0, 1.15, -0.036))
			tip.append(Vector3(0, 1.15, 0.036))
		tip.append(Vector3(-0.0015, 1.32, 0))
		tip.append(Vector3(0.0015, 1.32, 0))
	_add(parts, _metal(tip, BLADE), Vector3(0, 1.07, 0))


## Pitchfork: haft, socket, cross bar and three tines (LOD0 20 + 12 + 16 + 3 x 8).
static func _pitchfork(parts: Array, lod: int) -> void:
	_add(parts, _wood(_haft(lod, -0.8, 0.9, 0.017), "fork_haft%d" % lod), Vector3.ZERO)
	if lod == 3:
		_add(parts, _metal(PackedVector3Array([Vector3(-0.01, 0.88, -0.11), Vector3(0.01, 0.88, -0.11),
				Vector3(0, 0.88, 0.11), Vector3(0, 1.17, 0)]), DARK), Vector3(0, 0.9, 0))
		return
	if lod == 0:
		var socket := ShapeKit.box_points(Rect2(-0.02, -0.02, 0.04, 0.04), Rect2(-0.02, -0.02, 0.04, 0.04), 0.82, 0.885)
		_add(parts, _metal(socket, DARK), Vector3(0, 0.85, 0))
	var bar_index := parts.size()
	var bar: PackedVector3Array
	match lod:
		0:
			# A five-sided bar across the top (10 corners).
			bar = PackedVector3Array()
			for z in [-0.11, 0.11]:
				for i in 5:
					var a := TAU * i / 5.0
					bar.append(Vector3(0.012 * cos(a), 0.9 + 0.022 * sin(a), z))
		1:
			bar = _tri_bar_z(0.88, 0.92, 0.012, 0.11)
		2:
			bar = PackedVector3Array([Vector3(-0.012, 0.88, -0.11), Vector3(0.012, 0.88, -0.11),
					Vector3(0, 0.92, 0.11), Vector3(0, 0.88, 0.11)])
	_add(parts, _metal(bar, DARK, "fork_bar%d" % lod), Vector3(0, 0.9, 0), 0 if lod == 0 else -1)
	for z in [-0.095, 0.0, 0.095]:
		var tine: PackedVector3Array
		if lod <= 1:
			tine = PackedVector3Array([Vector3(-0.007, 0.91, z - 0.007), Vector3(0.007, 0.91, z - 0.007),
					Vector3(0.007, 0.91, z + 0.007), Vector3(-0.007, 0.91, z + 0.007),
					Vector3(-0.0015, 1.17, z), Vector3(0.0015, 1.17, z)])
		else:
			tine = PackedVector3Array([Vector3(-0.007, 0.9, z - 0.006), Vector3(0.007, 0.9, z - 0.006),
					Vector3(0, 0.9, z + 0.008), Vector3(0, 1.17, z)])
		_add(parts, _metal(tine, DARK), Vector3(0, 0.915, z), bar_index)


## A haft: six-sided (LOD0, 12 corners), square (LOD1, 8), three-sided (6).
static func _haft(lod: int, y0: float, y1: float, r: float) -> PackedVector3Array:
	match lod:
		0:
			var pts := ShapeKit.ring(6, y0, r, r * 1.12, PI / 6)
			pts.append_array(ShapeKit.ring(6, y1, r, r * 1.12, PI / 6))
			return pts
		1:
			return ShapeKit.box_points(Rect2(-r, -r * 1.12, r * 2, r * 2.24), Rect2(-r, -r * 1.12, r * 2, r * 2.24), y0, y1)
	return _tri_prism_y(y0, y1, r * 1.05)


# ----------------------------------------------------------------- shields

## The board: the outline (x along the forearm, z across) pushed up to a
## thickness of 2 x half. It is tied to the arm at its back.
static func _board(parts: Array, outline: PackedVector2Array, half: float, face: String, kind: String, key: String) -> void:
	var pts := PackedVector3Array()
	for y in [-half, half]:
		for q in outline:
			pts.append(Vector3(q.x, y, q.y))
	var back := "metal_dark" if kind == "metal" else "shield_back"
	var board := ShapeKit.hull(pts, {"top": face, "bottom": back, "all": "shield_rim"}, null, {}, key)
	ShapeKit.finish(board, "cap_metal" if kind == "metal" else "cap_wood", kind, false)
	_add(parts, board, Vector3(0, -half - 0.004, 0))


## The metal boss in the middle of the face (8 corners, or 6 for LOD1).
static func _boss(parts: Array, r: float, full: bool) -> void:
	var pts: PackedVector3Array
	if full:
		pts = ShapeKit.box_points(Rect2(-r, -r, r * 2, r * 2), Rect2(-r * 0.55, -r * 0.55, r * 1.1, r * 1.1),
				0.005, 0.005 + r * 0.6)
	else:
		pts = PackedVector3Array([Vector3(-r, 0.005, -r), Vector3(r, 0.005, -r), Vector3(r, 0.005, r), Vector3(-r, 0.005, r),
				Vector3(-r * 0.3, 0.005 + r * 0.6, 0), Vector3(r * 0.3, 0.005 + r * 0.6, 0)])
	_add(parts, _metal(pts, DARK), Vector3(0, 0.008, 0), 0)


## The leather strap on the back that the arm goes through (6 corners).
static func _strap(parts: Array, half: float) -> void:
	var pts := PackedVector3Array()
	for x in [-0.09, 0.09]:
		pts.append(Vector3(x, -half + 0.002, -0.025))
		pts.append(Vector3(x, -half + 0.002, 0.025))
		pts.append(Vector3(x, -half - 0.018, 0.0))
	var s := ShapeKit.hull(pts, GRIP)
	_add(parts, ShapeKit.finish(s, "cap_wood", "wood", false), Vector3(0, -half, 0), 0)


## A kite shield's outline: a round top (towards -z), a long point (+z).
## LOD0 12 corners, LOD1 8, LOD2 7, LOD3 4.
static func _kite_outline(lod: int) -> PackedVector2Array:
	var right: Array = []      # the +x half, from the top down, without the middle
	var top_mid := true
	match lod:
		0:
			right = [Vector2(0.105, -0.282), Vector2(0.182, -0.205), Vector2(0.21, -0.1), Vector2(0.19, 0.1),
					Vector2(0.12, 0.3)]
		1:
			right = [Vector2(0.15, -0.25), Vector2(0.21, -0.1), Vector2(0.17, 0.17)]
		2:
			right = [Vector2(0.12, -0.28), Vector2(0.21, -0.1), Vector2(0.15, 0.2)]
			top_mid = false
		3:
			right = [Vector2(0.21, -0.05)]
	var out := PackedVector2Array()
	if top_mid:
		out.append(Vector2(0, -0.31))
	for q: Vector2 in right:
		out.append(q)
	out.append(Vector2(0, 0.46))
	for i in range(right.size() - 1, -1, -1):
		out.append(Vector2(-right[i].x, right[i].y))
	return out


# ----------------------------------------------------------------- helpers

## A diamond across the blade at height y: thickness 2 x hx, width 2 x hz.
static func _diamond(y: float, hx: float, hz: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-hx, y, 0), Vector3(hx, y, 0), Vector3(0, y, -hz), Vector3(0, y, hz)])


## A three-sided rod along Y (6 corners, 8 triangles).
static func _tri_prism_y(y0: float, y1: float, r: float) -> PackedVector3Array:
	var pts := ShapeKit.ring(3, y0, r, r)
	pts.append_array(ShapeKit.ring(3, y1, r, r))
	return pts


## A three-sided bar across the weapon (along Z), between heights y0 and y1.
static func _tri_bar_z(y0: float, y1: float, hx: float, hz: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for z in [-hz, hz]:
		pts.append(Vector3(-hx, y0, z))
		pts.append(Vector3(hx, y0, z))
		pts.append(Vector3(0, y1, z))
	return pts
