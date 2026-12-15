class_name BodyModels
extends RefCounted
## The shapes of the body parts at each level of detail (LOD).
##
##   LOD0  close up: 568 triangles. Every part is its own solid; the head has a
##         jaw, a nose, eyes and ears, each hand a palm, a thumb and four fingers
##         that can each come off.
##   LOD1  middle distance: 288 triangles, one simpler solid per part.
##   LOD2  far away: 192 triangles, the 16 boxes of the crowd (FighterModel's
##         own boxes, not made here).
##   LOD3  very far: 72 triangles, six boxes (made by FighterModel from the pose).
##
## Every solid is the convex hull of its corners, so it draws exactly
## 2 x corners - 4 triangles. That is how the budgets below are kept:
## 14 corners = 24 triangles, 24 corners = 44, and so on.
##
## Shapes are for an average build, in the space of the part's joint (as in
## FighterModel.PARTS), for the right side; the left side is mirrored and
## FighterModel stretches everything to each soldier's build.

## Triangle budget of each part (Dominika's table, per part, not per pair).
const BUDGET := {
	0: {"head": 72, "eye": 8, "ear": 6, "neck": 20, "upper_body": 44, "lower_body": 36,
		"upper_arm": 24, "lower_arm": 24, "hand": 60, "upper_leg": 28, "lower_leg": 24, "foot": 24},
	1: {"head": 40, "neck": 12, "upper_body": 24, "lower_body": 20,
		"upper_arm": 16, "lower_arm": 16, "hand": 16, "upper_leg": 16, "lower_leg": 16, "foot": 16},
	2: {"head": 12, "neck": 12, "upper_body": 12, "lower_body": 12,
		"upper_arm": 12, "lower_arm": 12, "hand": 12, "upper_leg": 12, "lower_leg": 12, "foot": 12},
}
const BODY_TOTAL := {0: 568, 1: 288, 2: 192, 3: 72}

## The head's texture box: the face tile is stretched over a narrow front so
## the painted eyes sit where the eyes are; the other sides use the whole head.
## The face tile's bottom rows (the collar) fall below the chin.
const HEAD_FRONT := AABB(Vector3(-0.056, -0.072, -0.15), Vector3(0.112, 0.322, 0.3))
const HEAD_ALL := AABB(Vector3(-0.106, -0.072, -0.142), Vector3(0.212, 0.322, 0.252))

const HEAD_Z := -0.012      # the head sits a little forward on the neck


## The solids of one body part: a list of
##   {"sub": "" for the part itself, or what the small piece is ("thumb",
##           "finger_index", "eye", "ear", "nose", "jaw", "hair", "beard"),
##    "points": corners, "tiles": "part" (the part's own tiles) or a tile dict,
##    "ref": "head" or null (texture box), "bias": {...},
##    "link": where it is tied to the part's main solid (small pieces only)}
## style: "beard", "long" (hair down the back) or anything else (short hair).
static func pieces(tmpl: String, lod: int, style := "") -> Array:
	if lod == 0:
		return _lod0(tmpl, style)
	return _lod1(tmpl)


# ============================================================ LOD0

static func _lod0(tmpl: String, style: String) -> Array:
	var out: Array = []
	match tmpl:
		"head":
			var pts := _head_ring(0.0, 0.046, 0.088, 0.094, 0.088)
			pts.append_array(_head_ring(0.14, 0.056, 0.104, 0.118, 0.112))
			pts.append_array(_z(PackedVector3Array([Vector3(-0.046, 0.215, -0.098), Vector3(0.046, 0.215, -0.098),
					Vector3(0.092, 0.215, 0.0), Vector3(-0.092, 0.215, 0.0),
					Vector3(0.05, 0.215, 0.095), Vector3(-0.05, 0.215, 0.095),
					Vector3(0, 0.25, -0.055), Vector3(0, 0.25, 0.05)]), HEAD_Z))
			out.append(_main(pts, "head", {"front": 1.25}))
			# Jaw and chin, under the front of the skull (8 corners, 12 triangles).
			out.append(_sub("jaw", _z(ShapeKit.box_points(Rect2(-0.062, -0.1, 0.124, 0.07),
					Rect2(-0.04, -0.108, 0.08, 0.045), -0.04, 0.012), HEAD_Z),
					"part", Vector3(0, 0.0, -0.06 + HEAD_Z), "head"))
			# Nose: 4 corners, 4 triangles.
			out.append(_sub("nose", PackedVector3Array([Vector3(-0.012, 0.045, -0.108), Vector3(0.012, 0.045, -0.108),
					Vector3(0, 0.095, -0.11), Vector3(0, 0.05, -0.142)]), "part", Vector3(0, 0.06, -0.11), "head"))
			# Hair down the back of the head, a beard, or short hair (8 corners, 12 triangles).
			if style == "long":
				out.append(_sub("hair", _z(ShapeKit.box_points(Rect2(-0.07, 0.03, 0.14, 0.065),
						Rect2(-0.085, 0.05, 0.17, 0.068), -0.045, 0.14), HEAD_Z),
						{"all": "top_plain"}, Vector3(0, 0.1, 0.07 + HEAD_Z), null))
			elif style == "beard":
				out.append(_sub("beard", _z(ShapeKit.box_points(Rect2(-0.032, -0.112, 0.064, 0.037),
						Rect2(-0.058, -0.104, 0.116, 0.064), -0.07, 0.03), HEAD_Z),
						{"all": "top_plain"}, Vector3(0, 0.0, -0.07 + HEAD_Z), null))
			else:
				# Short hair at the back of the head (8 corners, 12 triangles).
				out.append(_sub("hair", _z(ShapeKit.box_points(Rect2(-0.06, 0.05, 0.12, 0.055),
						Rect2(-0.075, 0.06, 0.15, 0.056), 0.04, 0.17), HEAD_Z),
						{"all": "top_plain"}, Vector3(0, 0.12, 0.08 + HEAD_Z), null))
		"eye":
			# A flat diamond on the face, over the painted eye (6 corners, 8 triangles).
			# It wears the shared eye field of the atlas (stage 3), so its front
			# half stands out of the face.
			var c := Vector3(0.0414, 0.121, -0.1265)
			out.append(_sub("eye", PackedVector3Array([c + Vector3(-0.012, 0, 0), c + Vector3(0.012, 0, 0),
					c + Vector3(0, -0.0065, 0), c + Vector3(0, 0.0065, 0),
					c + Vector3(0, 0, -0.006), c + Vector3(0, 0, 0.006)]), {"all": "eye"}, c, null))
		"ear":
			# A low pyramid on the side of the head (5 corners, 6 triangles), in
			# the shared ear field of the atlas.
			out.append(_sub("ear", PackedVector3Array([Vector3(0.09, 0.06, -0.035), Vector3(0.09, 0.06, 0.005),
					Vector3(0.09, 0.12, 0.01), Vector3(0.09, 0.12, -0.03), Vector3(0.118, 0.095, 0.008)]),
					{"all": "ear"}, Vector3(0.088, 0.09, -0.012), null))
		"neck":
			var pts := _fit(6, -0.03, 0.052, 0.052, PI / 6)
			pts.append_array(_fit(6, 0.11, 0.05, 0.05, PI / 6))
			out.append(_main(pts))
		"upper_body":
			# Waist, chest and shoulders: three rings of 8 (24 corners, 44 triangles).
			var pts := _fit(8, -0.02, 0.155, 0.105, PI / 8)
			pts.append_array(_fit(8, 0.22, 0.195, 0.125, PI / 8, -0.005))
			pts.append_array(_fit(8, 0.40, 0.205, 0.1, PI / 8))
			out.append(_main(pts))
		"lower_body":
			# Belly, hips and the crotch (20 corners, 36 triangles).
			var pts := _fit(8, 0.21, 0.155, 0.1, PI / 8)
			pts.append_array(_fit(8, 0.03, 0.172, 0.11, PI / 8))
			pts.append_array(_rect(-0.08, Rect2(-0.12, -0.075, 0.24, 0.155)))
			out.append(_main(pts))
		"upper_arm":
			# A round shoulder on top and the point of the elbow below (14 corners).
			var pts := PackedVector3Array([Vector3(0, 0.055, 0)])
			pts.append_array(_fit(6, 0.0, 0.056, 0.058, PI / 6))
			pts.append_array(_fit(6, -0.24, 0.047, 0.05, PI / 6))
			pts.append(Vector3(0, -0.29, 0.014))
			out.append(_main(pts))
		"lower_arm":
			# Square by the elbow, thick with muscle, a flat wrist (14 corners).
			var pts := _fit(4, 0.02, 0.044, 0.046, PI / 4)
			pts.append_array(_fit(6, -0.06, 0.05, 0.05, PI / 6))
			pts.append_array(_fit(4, -0.25, 0.033, 0.04, PI / 4))
			out.append(_main(pts))
		"hand":
			_hand0(out)
		"upper_leg":
			# Two rings of 8; the front of the lower ring is the knee (16 corners).
			var pts := _fit(8, 0.05, 0.078, 0.085, PI / 8)
			var knee := _fit(8, -0.43, 0.06, 0.065, PI / 8)
			for i in knee.size():
				if knee[i].z < -0.04:
					knee[i].z -= 0.012
			pts.append_array(knee)
			out.append(_main(pts))
		"lower_leg":
			# Shin ridge in front, calf behind, a narrow ankle (14 corners).
			var pts := _fit(5, 0.03, 0.056, 0.06, 0.0)
			pts.append_array(_fit(5, -0.13, 0.058, 0.064, 0.0, 0.008))
			pts.append_array(_fit(4, -0.42, 0.042, 0.04, PI / 4))
			out.append(_main(pts))
		"foot":
			out.append(_main(_foot(true)))
	return out


## Palm (10 corners, 16 triangles), thumb (8, 12) and four fingers (6, 8 each).
## The hand is a fist: the palm faces the body (-X on the right hand), the
## fingers curl in under the grip, and a held weapon points forward (-Z).
static func _hand0(out: Array) -> void:
	var prof := [Vector2(0.01, -0.034), Vector2(0.01, 0.03), Vector2(-0.072, 0.046),
			Vector2(-0.094, 0.004), Vector2(-0.075, -0.046)]
	var palm := PackedVector3Array()
	for x in [-0.014, 0.024]:
		for q: Vector2 in prof:
			palm.append(Vector3(x, q.x, q.y))
	out.append(_main(palm))
	out.append(_sub("thumb", PackedVector3Array([
			Vector3(-0.015, -0.01, -0.03), Vector3(0.007, -0.01, -0.03), Vector3(0.007, -0.03, -0.048),
			Vector3(-0.015, -0.03, -0.048), Vector3(-0.036, -0.055, -0.045), Vector3(-0.02, -0.055, -0.045),
			Vector3(-0.02, -0.07, -0.06), Vector3(-0.036, -0.07, -0.06)]),
			"part", Vector3(-0.004, -0.02, -0.036), null))
	var fingers := [["finger_index", -0.047, -0.026, 1.0], ["finger_middle", -0.023, -0.002, 1.04],
			["finger_ring", 0.001, 0.021, 0.97], ["finger_little", 0.024, 0.04, 0.85]]
	for f in fingers:
		var k: float = f[3]
		var a := Vector2(0.022, -0.07)
		var b := a + (Vector2(0.010, -0.108) - a) * k
		var c := a + (Vector2(-0.032, -0.086) - a) * k
		var pts := PackedVector3Array()
		for z in [f[1], f[2]]:
			for q in [a, b, c]:
				pts.append(Vector3(q.x, q.y, z))
		out.append(_sub(f[0], pts, "part", Vector3(0.014, -0.078, (f[1] + f[2]) * 0.5), null))


# ============================================================ LOD1

static func _lod1(tmpl: String) -> Array:
	var out: Array = []
	match tmpl:
		"head":
			# Skull (16 corners, 28 triangles) and jaw (8, 12): ears, eyes and
			# nose are in the texture now.
			var pts := _head_ring(-0.005, 0.046, 0.088, 0.094, 0.088)
			pts.append_array(_z(PackedVector3Array([Vector3(-0.05, 0.175, -0.115), Vector3(0.05, 0.175, -0.115),
					Vector3(0.1, 0.175, 0.0), Vector3(-0.1, 0.175, 0.0),
					Vector3(0.055, 0.175, 0.105), Vector3(-0.055, 0.175, 0.105),
					Vector3(0, 0.25, -0.05), Vector3(0, 0.25, 0.045)]), HEAD_Z))
			out.append(_main(pts, "head", {"front": 1.25}))
			out.append(_sub("jaw", _z(ShapeKit.box_points(Rect2(-0.062, -0.1, 0.124, 0.07),
					Rect2(-0.04, -0.108, 0.08, 0.045), -0.04, 0.012), HEAD_Z),
					"part", Vector3(0, 0.0, -0.06 + HEAD_Z), "head"))
		"neck":
			out.append(_main(ShapeKit.box_points(Rect2(-0.052, -0.052, 0.104, 0.104),
					Rect2(-0.05, -0.05, 0.1, 0.1), -0.03, 0.11)))
		"upper_body":
			var pts := _rect(-0.02, Rect2(-0.155, -0.105, 0.31, 0.21))
			pts.append_array(_fit(6, 0.22, 0.197, 0.125, PI / 6))
			pts.append_array(_rect(0.40, Rect2(-0.205, -0.1, 0.41, 0.2)))
			out.append(_main(pts))
		"lower_body":
			var pts := _rect(0.21, Rect2(-0.155, -0.1, 0.31, 0.2))
			pts.append_array(_rect(0.03, Rect2(-0.172, -0.11, 0.344, 0.22)))
			pts.append_array(_rect(-0.08, Rect2(-0.12, -0.075, 0.24, 0.155)))
			out.append(_main(pts))
		"upper_arm":
			out.append(_main(_frustum(5, 0.04, -0.29, Vector2(0.055, 0.058), Vector2(0.046, 0.05))))
		"lower_arm":
			out.append(_main(_frustum(5, 0.02, -0.25, Vector2(0.046, 0.048), Vector2(0.036, 0.04))))
		"hand":
			# One mitten: wrist, knuckles and the curled fingertips (10 corners).
			var pts := _rect(0.01, Rect2(-0.014, -0.032, 0.038, 0.064))
			pts.append_array(_rect(-0.075, Rect2(-0.03, -0.046, 0.056, 0.092)))
			pts.append(Vector3(-0.012, -0.104, -0.03))
			pts.append(Vector3(-0.012, -0.104, 0.03))
			out.append(_main(pts))
		"upper_leg":
			out.append(_main(_frustum(5, 0.05, -0.43, Vector2(0.078, 0.085), Vector2(0.06, 0.065))))
		"lower_leg":
			out.append(_main(_frustum(5, 0.03, -0.42, Vector2(0.058, 0.062), Vector2(0.046, 0.046))))
		"foot":
			out.append(_main(_foot(false)))
	return out


# ============================================================ helpers

static func _main(points: PackedVector3Array, ref = null, bias := {}) -> Dictionary:
	return {"sub": "", "points": points, "tiles": "part", "ref": ref, "bias": bias}


static func _sub(sub: String, points: PackedVector3Array, tiles, link: Vector3, ref) -> Dictionary:
	return {"sub": sub, "points": points, "tiles": tiles, "ref": ref, "bias": {}, "link": link}


## A ring of n corners whose widest points reach ex sideways and ez to the
## front and back (from c_z). turn as in ShapeKit.ring().
static func _fit(n: int, y: float, ex: float, ez: float, turn: float, c_z := 0.0) -> PackedVector3Array:
	var unit := ShapeKit.ring(n, 0.0, 1.0, 1.0, turn)
	var mx := 0.0
	var mz := 0.0
	for q in unit:
		mx = maxf(mx, absf(q.x))
		mz = maxf(mz, absf(q.z))
	var out := PackedVector3Array()
	for q in unit:
		out.append(Vector3(q.x / mx * ex, y, c_z + q.z / mz * ez))
	return out


## Two rings of n (a tapered prism): 2n corners, 4n - 4 triangles.
static func _frustum(n: int, y_top: float, y_bottom: float, top: Vector2, bottom: Vector2) -> PackedVector3Array:
	var pts := _fit(n, y_top, top.x, top.y, 0.0)
	pts.append_array(_fit(n, y_bottom, bottom.x, bottom.y, 0.0))
	return pts


static func _rect(y: float, r: Rect2) -> PackedVector3Array:
	return PackedVector3Array([Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
			Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)])


## One ring of the skull (8 corners): a flat face in front, cheeks, the back.
static func _head_ring(y: float, half_front: float, half_side: float, front: float, back: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for s in [-1.0, 1.0]:
		pts.append(Vector3(s * half_front, y, -front))
		pts.append(Vector3(s * half_side, y, -front * 0.4))
		pts.append(Vector3(s * half_side * 0.95, y, back * 0.45))
		pts.append(Vector3(s * half_front * 1.15, y, back))
	return _z(pts, HEAD_Z)


static func _z(pts: PackedVector3Array, dz: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q in pts:
		out.append(q + Vector3(0, 0, dz))
	return out


## The foot, pointing forward (-Z) from the ankle: heel, instep, ball of the
## foot and toes (LOD0: 14 corners, 24 triangles; LOD1: 10 corners, 16).
static func _foot(full: bool) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for s in [-1.0, 1.0]:
		pts.append(Vector3(s * 0.036, -0.08, 0.058))
		pts.append(Vector3(s * 0.03, 0.0, 0.05))
		if full:
			pts.append(Vector3(s * 0.05, -0.08, -0.045))
			pts.append(Vector3(s * 0.036, 0.022, -0.04))
		pts.append(Vector3(s * 0.05, -0.08, -0.135))
		pts.append(Vector3(s * 0.042, -0.035, -0.135))
		pts.append(Vector3(s * 0.036, -0.08, -0.19))
	return pts
