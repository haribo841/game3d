class_name WeaponModels
extends RefCounted
## Low-poly weapons and shields, made of convex pieces so they can be cut too.
##
## Weapons are built standing up (+Y = towards the tip, the blade's width
## along Z), then turned so they point forward out of the fist (-Z in the
## hand's space) with the edge facing down. Each weapon is a list of
## [ConvexPiece, link point]: every piece is tied to the one before it at
## that point, and the first piece is tied to the hand.

const TO_HAND := Basis(Vector3(1, 0, 0), -PI / 2)        # +Y -> -Z, +Z -> +Y


static func build(weapon_id: String) -> Array:
	var parts: Array = []
	match weapon_id:
		"dagger":
			_sword(parts, 0.05, 0.22, 0.016, 0.07)
		"sword":
			_sword(parts, 0.06, 0.66, 0.024, 0.09)
		"longsword":
			_sword(parts, 0.14, 0.86, 0.026, 0.11)
		"hatchet":
			_haft(parts, -0.1, 0.38, 0.016)
			_axe_head(parts, 0.27, 0.37, 0.22, 0.41, 0.15, 0.007)
		"battle_axe":
			_haft(parts, -0.12, 0.62, 0.017)
			_axe_head(parts, 0.48, 0.6, 0.42, 0.66, 0.18, 0.008)
		"great_axe":
			_haft(parts, -0.45, 0.98, 0.02)
			_axe_head(parts, 0.76, 0.93, 0.66, 1.01, 0.25, 0.01)
		"mace":
			_haft(parts, -0.1, 0.46, 0.016)
			_mace_head(parts, 0.42, 0.55)
		"club":
			var club := ShapeKit.prism(ShapeKit.ngon(7, 0.02, 0.02), -0.1, 0.62, Vector2(2.3, 2.3),
					"wood_handle", "wood_end", "wood_end")
			_add(parts, ShapeKit.finish(club, "cap_wood", "wood", true, Vector3.ZERO, Vector3.UP), Vector3.ZERO)
		"war_hammer":
			_haft(parts, -0.1, 0.56, 0.016)
			var head := ShapeKit.hexa(Rect2(-0.024, -0.075, 0.048, 0.13), Rect2(-0.024, -0.075, 0.048, 0.13),
					0.5, 0.57, {"all": "metal_dark"})
			_add(parts, ShapeKit.finish(head, "cap_metal", "metal", false), Vector3(0, 0.53, 0))
			var spike := ShapeKit.pyramid(ShapeKit.ngon(4, 0.018, 0.018, PI / 4), 0.0, Vector3(0, 0.1, 0),
					"metal_dark", "metal_dark")
			spike = spike.transformed(Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.535, 0.05)))
			_add(parts, ShapeKit.finish(spike, "cap_metal", "metal", false), Vector3(0, 0.535, 0.055))
		"spear":
			_haft(parts, -0.9, 1.0, 0.017)
			var socket := ShapeKit.limb(Vector2(0.02, 0.02), Vector2(0.016, 0.016), 0.98, 1.06, {"all": "metal_dark"})
			_add(parts, ShapeKit.finish(socket, "cap_metal", "metal", false), Vector3(0, 1.0, 0))
			var tip := ShapeKit.pyramid(PackedVector2Array([Vector2(0.008, 0), Vector2(0, 0.036),
					Vector2(-0.008, 0), Vector2(0, -0.036)]), 1.06, Vector3(0, 1.32, 0), "blade", "metal_plain")
			_add(parts, ShapeKit.finish(tip, "cap_metal", "metal", false), Vector3(0, 1.07, 0))
		"pitchfork":
			_haft(parts, -0.8, 0.9, 0.017)
			var bar := ShapeKit.hexa(Rect2(-0.012, -0.11, 0.024, 0.22), Rect2(-0.012, -0.11, 0.024, 0.22),
					0.88, 0.92, {"all": "metal_dark"})
			_add(parts, ShapeKit.finish(bar, "cap_metal", "metal", false), Vector3(0, 0.9, 0))
			for z in [-0.095, 0.0, 0.095]:
				var tine := ShapeKit.limb(Vector2(0.007, 0.007), Vector2(0.004, 0.004), 0.91, 1.17, {"all": "metal_dark"})
				tine = tine.transformed(Transform3D(Basis.IDENTITY, Vector3(0, 0, z)))
				_add(parts, ShapeKit.finish(tine, "cap_metal", "metal", false), Vector3(0, 0.915, z), 1)
	# Point everything forward out of the fist.
	var xf := Transform3D(TO_HAND, Vector3.ZERO)
	for entry in parts:
		entry[0] = (entry[0] as ConvexPiece).transformed(xf)
		entry[1] = xf * entry[1]
	return parts


## Shields hang on the outside of the left forearm, face pointing out (-X).
static func build_shield(shield_id: String) -> Array:
	var piece: ConvexPiece
	match shield_id:
		"round_shield":
			piece = ShapeKit.prism(ShapeKit.ngon(12, 0.3, 0.3), -0.0125, 0.0125, Vector2.ONE,
					"shield_rim", "shield_round", "shield_back")
			ShapeKit.finish(piece, "cap_wood", "wood", false)
		"kite_shield":
			var kite := PackedVector2Array([Vector2(-0.2, -0.3), Vector2(0.2, -0.3), Vector2(0.21, 0.12),
					Vector2(0.0, 0.46), Vector2(-0.21, 0.12)])
			piece = ShapeKit.prism(kite, -0.0125, 0.0125, Vector2.ONE, "shield_rim", "shield_kite", "shield_back")
			ShapeKit.finish(piece, "cap_wood", "wood", false)
		"buckler":
			piece = ShapeKit.prism(ShapeKit.ngon(10, 0.17, 0.17), -0.01, 0.01, Vector2.ONE,
					"shield_rim", "metal_plain", "metal_dark")
			ShapeKit.finish(piece, "cap_metal", "metal", false)
		_:
			return []
	# Face (+Y) -> -X, the outline's x -> along the forearm (+Y).
	var xf := Transform3D(Basis(Vector3(0, 0, 1), PI / 2), Vector3.ZERO)
	return [[piece.transformed(xf), Vector3(0.016, 0, 0)]]


# ----------------------------------------------------------------- pieces

static func _add(parts: Array, piece: ConvexPiece, link_point: Vector3, link_to := -1) -> void:
	parts.append([piece, link_point, link_to])


static func _haft(parts: Array, y0: float, y1: float, r: float) -> void:
	var haft := ShapeKit.limb(Vector2(r, r * 1.15), Vector2(r, r * 1.15), y0, y1,
			{"all": "wood_handle", "top": "wood_end", "bottom": "wood_end"})
	_add(parts, ShapeKit.finish(haft, "cap_wood", "wood", true, Vector3.ZERO, Vector3.UP), Vector3.ZERO)


static func _sword(parts: Array, grip: float, blade: float, width: float, guard: float) -> void:
	var g := ShapeKit.limb(Vector2(0.015, 0.017), Vector2(0.015, 0.017), -grip, grip * 0.6, {"all": "grip"})
	_add(parts, ShapeKit.finish(g, "cap_wood", "wood", true, Vector3.ZERO, Vector3.UP), Vector3.ZERO)
	var pommel := ShapeKit.limb(Vector2(0.022, 0.024), Vector2(0.022, 0.024), -grip - 0.035, -grip,
			{"all": "metal_dark"})
	_add(parts, ShapeKit.finish(pommel, "cap_metal", "metal", false), Vector3(0, -grip - 0.005, 0), 0)
	var y0 := grip * 0.6
	var cross := ShapeKit.limb(Vector2(0.016, guard), Vector2(0.016, guard), y0, y0 + 0.025, {"all": "metal_dark"})
	_add(parts, ShapeKit.finish(cross, "cap_metal", "metal", false), Vector3(0, y0 + 0.005, 0), 0)
	var b0 := y0 + 0.025
	var b1 := b0 + blade
	var body := ShapeKit.limb(Vector2(0.006, width), Vector2(0.005, width * 0.7), b0, b1,
			{"left": "blade", "right": ["blade", true], "all": "metal_plain"})
	_add(parts, ShapeKit.finish(body, "cap_metal", "metal", false), Vector3(0, b0 + 0.004, 0), 2)
	var tip := ShapeKit.pyramid(PackedVector2Array([Vector2(-0.005, -width * 0.7), Vector2(0.005, -width * 0.7),
			Vector2(0.005, width * 0.7), Vector2(-0.005, width * 0.7)]), b1, Vector3(0, b1 + width * 3.2, 0),
			"blade", "metal_plain")
	_add(parts, ShapeKit.finish(tip, "cap_metal", "metal", false), Vector3(0, b1 + 0.004, 0))


## Axe blade sticking out towards -Z (the edge faces down once turned).
static func _axe_head(parts: Array, haft_lo: float, haft_hi: float, edge_lo: float, edge_hi: float,
		depth: float, half_thick: float) -> void:
	var outline := PackedVector2Array([Vector2(haft_lo, 0.028), Vector2(haft_hi, 0.028),
			Vector2(edge_hi, -depth), Vector2(edge_lo, -depth)])
	var head := ShapeKit.prism(outline, -half_thick, half_thick, Vector2.ONE, "metal_dark", "axe_head", "axe_head")
	# Outline x -> along the haft (+Y), thickness (Y) -> X.
	head = head.transformed(Transform3D(Basis(Vector3(0, 0, 1), PI / 2), Vector3.ZERO))
	_add(parts, ShapeKit.finish(head, "cap_metal", "metal", false), Vector3(0, (haft_lo + haft_hi) * 0.5, 0.01))


static func _mace_head(parts: Array, y0: float, y1: float) -> void:
	var core := ShapeKit.prism(ShapeKit.ngon(8, 0.04, 0.04, PI / 8), y0, y1, Vector2.ONE,
			"metal_dark", "metal_dark", "metal_dark")
	_add(parts, ShapeKit.finish(core, "cap_metal", "metal", false), Vector3(0, y0 + 0.02, 0))
	var core_index := parts.size() - 1
	for i in 4:
		var flange := ShapeKit.hexa(Rect2(0.03, -0.006, 0.042, 0.012), Rect2(0.03, -0.006, 0.03, 0.012),
				y0 + 0.01, y1 - 0.01, {"all": "metal_plain"})
		flange = flange.transformed(Transform3D(Basis(Vector3.UP, i * PI / 2), Vector3.ZERO))
		var at := Basis(Vector3.UP, i * PI / 2) * Vector3(0.035, (y0 + y1) * 0.5, 0)
		_add(parts, ShapeKit.finish(flange, "cap_metal", "metal", false), at, core_index)
