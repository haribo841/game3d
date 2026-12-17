class_name FighterModel
extends Node3D
## A low-poly fighter: convex body pieces hung on a simple skeleton of
## joints. Every piece can be cut at any angle (SliceWorld does the cutting).
## Poses are animated in code (see Poses).
##
## Faces -Z. Body part names are the same as in BodyData ("left_upper_arm").
##
## Levels of detail (lod): 0 close up (568 triangles of body: fingers, eyes,
## ears, nose and jaw are solids of their own, armour plates and helmets are
## solids on top), 1 middle distance (288, simpler solids), 2 far (the 16
## boxes, 192), 3 very far (6 boxes, 72; built in the pose it starts in and
## not animated: only for the crowd and for pictures). Shapes: BodyModels,
## ArmourModels, WeaponModels.

const SHADER := preload("res://fighter/fighter.gdshader")

## Skeleton: [joint, parent joint, offset from the parent] (metres, average build).
const JOINTS := [
	["body", "", Vector3.ZERO],
	["hips", "body", Vector3(0, 0.92, 0)],
	["spine", "hips", Vector3(0, 0.19, 0)],
	["neck", "spine", Vector3(0, 0.38, 0)],
	["head", "neck", Vector3(0, 0.09, 0)],
	["shoulder_l", "spine", Vector3(-0.235, 0.33, 0)],
	["elbow_l", "shoulder_l", Vector3(0, -0.28, 0)],
	["wrist_l", "elbow_l", Vector3(0, -0.25, 0)],
	["shoulder_r", "spine", Vector3(0.235, 0.33, 0)],
	["elbow_r", "shoulder_r", Vector3(0, -0.28, 0)],
	["wrist_r", "elbow_r", Vector3(0, -0.25, 0)],
	["hip_l", "hips", Vector3(-0.09, 0, 0)],
	["knee_l", "hip_l", Vector3(0, -0.42, 0)],
	["ankle_l", "knee_l", Vector3(0, -0.42, 0)],
	["hip_r", "hips", Vector3(0.09, 0, 0)],
	["knee_r", "hip_r", Vector3(0, -0.42, 0)],
	["ankle_r", "knee_r", Vector3(0, -0.42, 0)],
]

## Body part shapes, in the space of the joint they hang on.
##   y          bottom and top of the piece
##   bottom/top half width (x) and half depth (z)
##   cap        texture of a cut through it
##   axis       where the bone runs, from the end nearest the body outwards
##   link       where it is tied to its neighbour (inside both pieces)
const PARTS := {
	"lower_body": {"joint": "hips", "y": [-0.08, 0.21], "bottom": Vector2(0.165, 0.10), "top": Vector2(0.155, 0.10),
		"cap": "cap_torso", "axis": [Vector3(0, 0.21, 0), Vector3(0, -0.08, 0)]},
	"upper_body": {"joint": "spine", "y": [-0.02, 0.40], "bottom": Vector2(0.155, 0.105), "top": Vector2(0.205, 0.115),
		"cap": "cap_torso", "axis": [Vector3(0, -0.02, 0), Vector3(0, 0.40, 0)],
		"link_to": "lower_body", "link": Vector3(0, 0, 0)},
	"neck": {"joint": "neck", "y": [-0.03, 0.11], "bottom": Vector2(0.052, 0.052), "top": Vector2(0.05, 0.05),
		"cap": "cap_limb", "axis": [Vector3(0, -0.03, 0), Vector3(0, 0.11, 0)],
		"link_to": "upper_body", "link": Vector3(0, -0.005, 0)},
	"head": {"joint": "head", "y": [-0.02, 0.25], "bottom": Vector2(0.095, 0.108), "top": Vector2(0.108, 0.122),
		"z": -0.012, "cap": "cap_head", "axis": [Vector3(0, -0.02, 0), Vector3(0, 0.25, 0)],
		"link_to": "neck", "link": Vector3(0, 0, 0)},
	"upper_arm": {"joint": "shoulder", "y": [-0.29, 0.04], "bottom": Vector2(0.046, 0.05), "top": Vector2(0.055, 0.058),
		"cap": "cap_limb", "axis": [Vector3.ZERO, Vector3(0, -0.28, 0)],
		"link_to": "upper_body", "link": Vector3(-0.045, 0, 0)},
	"lower_arm": {"joint": "elbow", "y": [-0.25, 0.02], "bottom": Vector2(0.038, 0.04), "top": Vector2(0.046, 0.048),
		"cap": "cap_limb", "axis": [Vector3.ZERO, Vector3(0, -0.25, 0)],
		"link_to": "upper_arm", "link": Vector3(0, 0.005, 0)},
	"hand": {"joint": "wrist", "y": [-0.095, 0.01], "bottom": Vector2(0.042, 0.038), "top": Vector2(0.04, 0.036),
		"cap": "cap_limb", "axis": [Vector3.ZERO, Vector3(0, -0.09, 0)],
		"link_to": "lower_arm", "link": Vector3(0, 0.004, 0)},
	"upper_leg": {"joint": "hip", "y": [-0.43, 0.05], "bottom": Vector2(0.06, 0.065), "top": Vector2(0.078, 0.085),
		"cap": "cap_limb", "axis": [Vector3.ZERO, Vector3(0, -0.42, 0)],
		"link_to": "lower_body", "link": Vector3(0, 0, 0)},
	"lower_leg": {"joint": "knee", "y": [-0.42, 0.03], "bottom": Vector2(0.048, 0.05), "top": Vector2(0.058, 0.062),
		"cap": "cap_limb", "axis": [Vector3.ZERO, Vector3(0, -0.42, 0)],
		"link_to": "upper_leg", "link": Vector3(0, 0.01, 0)},
	"foot": {"joint": "ankle", "foot": true, "cap": "cap_limb",
		"axis": [Vector3(0, -0.03, 0.05), Vector3(0, -0.03, -0.19)],
		"link_to": "lower_leg", "link": Vector3(0, 0.01, 0)},
}

const FALL_RATE := 5.0      # how fast a body drops into a lying pose
const POSE_RATE := 10.0     # how fast it settles into a new stance

var look: Dictionary
var lod := 0                # level of detail, see above
var side := 0
var dummy := false          # blade mode: nobody rolls dice, it just falls when it loses its feet
var joints := {}            # joint name -> Node3D
var rest := {}              # joint name -> rest position
var pieces: Array[SlicePiece] = []
var body_material: ShaderMaterial
var gear_material: ShaderMaterial
var keep_hint := ""         # part whose group stays on the body after the next cut
var weapon_id := ""
var two_handed_weapon := false
var arm := "r"              # the arm that attacks ("l" once the right one is gone)

var stance := "guard"
var clock := 0.0
var walk_speed := 0.0
var _walk_phase := 0.0
var _action: Array = []     # [[time, pose or "from" or "stance"], ...]
var _action_from := {}
var _flinches: Array = []
var _cur := {}              # joint -> Quaternion (what is shown now)
var _cur_pos := {"hips_pos": Vector3.ZERO, "body_pos": Vector3.ZERO}
var _bulk := 1.0
var _height := 1.0
var _shape := {}            # body proportions (see FighterLook.shape_of); missing = 1.0
var _piece_vel := {}        # SlicePiece -> Vector3
var slicer: SliceWorld = null   # set by the scene; dummies use it to topple over
var _start_volume := 0.0
var _topple_at := -1.0
var _greaves := false        # wears greaves: high boots leave out their shaft (the greave hides it)
## Hanging cloth's joints (ArmourModels.CLOTH_PARENT): name ->
## {"node": Node3D, "pos": where it is in its body joint's space, "q": its turn
## now (skirt, hem), "theta": how far the cloak panel swings back (radians)}.
var _cloth := {}
## Bells of skirts and long clothes made so far, per cloth joint: [lowest
## point, piece]. A bell inside one worn further out that is as long or
## longer is left out (nobody would see it).
var _bells := {}


## Builds the fighter for a soldier (gear, colours and build come from him),
## at a level of detail (0 = close up, the default).
func build(s: Soldier, level := 0) -> void:
	lod = level
	look = FighterLook.make(s)
	side = s.side
	weapon_id = look["weapon"]
	two_handed_weapon = weapon_id != "" and WeaponData.WEAPONS[weapon_id]["two_handed"]
	_shape = look.get("shape", {})
	_bulk = 1.0 if look.has("shape") else float(look["bulk"])
	_height = look["height"]
	_greaves = s.armor.any(func(p): return p["id"] == "greaves")
	_make_materials()
	_make_skeleton()
	stance = Poses.guard_for(weapon_id, two_handed_weapon)
	if lod >= 3:
		_snap_to_pose()
		_make_far_body()
	else:
		_make_body()
		for piece in s.armor:
			add_armour(piece["id"])
	_make_gear()
	_start_volume = _volume(pieces)
	_snap_to_pose()


static var _warm := false

## Builds a few close-up fighters once and throws them away, so the shapes'
## faces are known (ShapeKit caches them) before a battle needs the first
## one: later builds take a third of the time. Call while a scene loads.
static func warm_up() -> void:
	if _warm:
		return
	_warm = true
	var gear := [["great_helm", "breastplate", "vambraces", "gauntlets", "greaves", "boots"],
			["helm", "leather_bracers"], ["leather_cap"], ["cloak", "robe"]]
	for k in gear.size():
		for lod in 2:
			var s := Soldier.new()
			s.name = "Warm"
			s.id = 3 + k
			s.weapon = {"id": "sword", "material": "iron"}
			for a in gear[k]:
				s.armor.append({"id": a, "material": "iron"})
			for style in ["", "long", "beard"]:
				var m := FighterModel.new()
				m.lod = lod
				m.look = FighterLook.make(s)
				m.look["hair_style"] = style
				m._height = m.look["height"]
				m._shape = m.look.get("shape", {})
				m._make_materials()
				m._make_skeleton()
				m._make_body()
				for a in s.armor:
					m.add_armour(a["id"])
				m.free()
				if lod == 1:
					break


## Triangles drawn now (tag: only pieces with that tag, e.g. "body").
func triangles(tag_only := "") -> int:
	var n := 0
	for p in pieces:
		if tag_only == "" or p.tag == tag_only:
			n += p.mesh.get_faces().size() / 3 if p.mesh != null else 0
	return n


func _sc(v: Vector3) -> Vector3:
	return Vector3(v.x * _bulk, v.y * _height, v.z * _bulk)


## One body proportion (1.0 = average build).
func _k(key: String) -> float:
	return float(_shape.get(key, 1.0)) * _bulk


## How a body part is stretched: [bottom (width, depth), top (width, depth)].
func _part_scale(tmpl: String) -> Array:
	match tmpl:
		"lower_body":
			# The hips are at least as wide as the tops of the legs.
			var w := _k("waist")
			return [Vector2(maxf(w, _k("legs")), w), Vector2(w, (w + _k("chest")) * 0.5)]
		"upper_body":
			return [Vector2(_k("waist"), (_k("waist") + _k("chest")) * 0.5), Vector2(_k("shoulders"), _k("chest"))]
		"neck":
			return [Vector2(_k("neck"), _k("neck")), Vector2(_k("neck"), _k("neck"))]
		"upper_arm", "lower_arm":
			return [Vector2(_k("arms"), _k("arms")), Vector2(_k("arms"), _k("arms"))]
		"hand":
			var h := lerpf(_bulk, _k("arms"), 0.4)
			return [Vector2(h, h), Vector2(h, h)]
		"upper_leg", "lower_leg":
			return [Vector2(_k("legs"), _k("legs")), Vector2(_k("legs"), _k("legs"))]
	return [Vector2(_bulk, _bulk), Vector2(_bulk, _bulk)]


## Where a joint sits on its parent. Shoulders follow the width of the chest
## and the thickness of the arms, hips the thickness of the legs.
func _joint_pos(joint: String, v: Vector3) -> Vector3:
	var p := _sc(v)
	if joint.begins_with("shoulder_"):
		p.x = signf(v.x) * (0.205 * _k("shoulders") + 0.03 * _k("arms"))
	elif joint.begins_with("hip_"):
		p.x = signf(v.x) * (0.012 + 0.078 * _k("legs"))
	return p


func _make_materials() -> void:
	body_material = _material(look["tints"], lod)
	var gear_tints: Dictionary = look["tints"].duplicate()
	gear_tints["metal"] = FighterLook.METAL.get(look["weapon_metal"], FighterLook.METAL["iron"])
	gear_material = _material(gear_tints, lod)


## level: the level of detail drawn (textures: see AtlasTextures.apply).
static func _material(tints: Dictionary, level := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	AtlasTextures.apply(m, level)
	for g in tints:
		m.set_shader_parameter("tint_" + g, tints[g])
	return m


func _make_skeleton() -> void:
	for j in JOINTS:
		var node := Node3D.new()
		node.name = j[0]
		var parent: Node3D = self if j[1] == "" else joints[j[1]]
		parent.add_child(node)
		node.position = _joint_pos(j[0], j[2])
		joints[j[0]] = node
		rest[j[0]] = node.position
		_cur[j[0]] = Quaternion.IDENTITY


func _make_body() -> void:
	if lod >= 2:
		_link_parts(_make_boxes())
		return
	var made := {}
	var style: String = look.get("hair_style", "")
	for pid in BodyData.parts():
		var tmpl: String = BodyData.part(pid)["template"]
		var spec: Dictionary = PARTS[tmpl]
		var sfx := _sfx_of(pid)
		var joint: Node3D = joints[spec["joint"] + sfx]
		var specs: Array = BodyModels.pieces(tmpl, lod, style).duplicate()
		if tmpl == "head" and lod == 0:
			for sub in ["eye", "ear"]:
				for side_sfx in ["_r", "_l"]:
					var e: Dictionary = BodyModels.pieces(sub, 0)[0].duplicate()
					e["side"] = side_sfx
					specs.append(e)
		var main: SlicePiece = null
		for e in specs:
			var piece := _body_piece(e, tmpl, pid, sfx, joint)
			if main == null:
				main = piece
			else:
				var at := _shape_pt(tmpl, _mirror_if(e["link"], e.get("side", sfx)))
				_link(piece, at, main)
		if tmpl == "foot":
			main.anchor = true
			main.anchor_point = Vector3(0, -0.08 * _height, -0.06 * _height)
		made[pid] = main
	_link_parts(made)


## One solid of a body part (LOD0 or LOD1), from BodyModels.
func _body_piece(e: Dictionary, tmpl: String, pid: String, sfx: String, joint: Node3D) -> SlicePiece:
	var mirror: String = e.get("side", sfx)
	var pts := _shape_pts(tmpl, e["points"], mirror)
	var sub: String = e["sub"]
	var tiles: Dictionary
	if e["tiles"] is String:
		# Fingers show gauntlets; everything else shows what is under armour solids.
		var which := "tiles" if (tmpl == "hand" and sub != "") else "tiles_under"
		tiles = _side_tiles(look.get(which, look["tiles"])[tmpl], sfx)
	else:
		tiles = e["tiles"]
	var ref = _head_ref() if e["ref"] == "head" else null
	var data := ShapeKit.hull(pts, tiles, ref, e["bias"], "L%d:%s:%s:%s" % [lod, tmpl, sub, mirror])
	if sub == "":
		var axis: Array = PARTS[tmpl]["axis"]
		ShapeKit.finish(data, PARTS[tmpl]["cap"], "flesh", true, _sc(axis[0]), _sc(axis[1]) - _sc(axis[0]))
	elif sub in ["hair", "beard"]:
		ShapeKit.finish(data, "cap_straw", "straw", false)
	else:
		ShapeKit.finish(data, "cap_limb", "flesh", false)
	var piece := _add_piece(data, joint, pid, "body", body_material)
	if sub in ["eye", "ear", "thumb"] or sub.begins_with("finger_"):
		piece.sub_id = ("left_" if mirror == "_l" else "right_") + sub
	else:
		piece.sub_id = sub
	return piece


func _sfx_of(pid: String) -> String:
	if pid.begins_with("left_"):
		return "_l"
	if pid.begins_with("right_"):
		return "_r"
	return ""


static func _mirror_if(q: Vector3, sfx: String) -> Vector3:
	return Vector3(-q.x, q.y, q.z) if sfx == "_l" else q


## A point of a body part's shape (average build, joint space) stretched to
## this soldier's build: widths follow _part_scale from the bottom of the part
## to its top, heights follow his height.
func _shape_pt(tmpl: String, p: Vector3) -> Vector3:
	if tmpl == "foot":
		return Vector3(p.x * _bulk, p.y * _height, p.z * _bulk)
	var y: Array = PARTS[tmpl]["y"]
	var t := clampf((p.y - float(y[0])) / (float(y[1]) - float(y[0])), 0.0, 1.0)
	var ps := _part_scale(tmpl)
	var f: Vector2 = (ps[0] as Vector2).lerp(ps[1], t)
	return Vector3(p.x * f.x, p.y * _height, p.z * f.y)


## _shape_pt for a whole list of points (mirrored for the left side), quicker.
func _shape_pts(tmpl: String, points: PackedVector3Array, sfx: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(points.size())
	var mx := -1.0 if sfx == "_l" else 1.0
	if tmpl == "foot":
		for i in points.size():
			var p := points[i]
			out[i] = Vector3(p.x * mx * _bulk, p.y * _height, p.z * _bulk)
		return out
	var y: Array = PARTS[tmpl]["y"]
	var y0 := float(y[0])
	var span := float(y[1]) - y0
	var ps := _part_scale(tmpl)
	var a: Vector2 = ps[0]
	var b: Vector2 = ps[1]
	for i in points.size():
		var p := points[i]
		var f := a.lerp(b, clampf((p.y - y0) / span, 0.0, 1.0))
		out[i] = Vector3(p.x * mx * f.x, p.y * _height, p.z * f.y)
	return out


## The head's texture boxes for this build (see BodyModels.HEAD_FRONT).
func _head_ref() -> Dictionary:
	var out := {}
	for k in [["front", BodyModels.HEAD_FRONT], ["all", BodyModels.HEAD_ALL]]:
		var box: AABB = k[1]
		var a := _shape_pt("head", box.position)
		var b := _shape_pt("head", box.end)
		out[k[0]] = AABB(a, b - a)
	return out


## Texture boxes for a helmet solid: as wide as the head's, and as tall as
## needed for the helmet's part of the head tile (the top `rows` of it) to
## cover the solid from its top to its rim.
func _helmet_ref(pts: PackedVector3Array, rows: float) -> Dictionary:
	var y0 := INF
	var y1 := -INF
	for q in pts:
		y0 = minf(y0, q.y)
		y1 = maxf(y1, q.y)
	var h := (y1 - y0) / maxf(rows, 0.05)
	var out := _head_ref()
	for k in out:
		var b: AABB = out[k]
		out[k] = AABB(Vector3(b.position.x, y1 - h, b.position.z), Vector3(b.size.x, h, b.size.z))
	return out


## LOD3: six boxes (head and neck, body, two arms, two legs), each running
## between joints in the pose the fighter stands in now.
func _make_far_body() -> void:
	var specs := [
		["head", "head", "neck", Rect2(-0.1, -0.12, 0.2, 0.23), -0.03, "head", Rect2(-0.1, -0.13, 0.2, 0.24), 0.25],
		["upper_body", "upper_body", "hips", Rect2(-0.165, -0.1, 0.33, 0.2), -0.08, "spine", Rect2(-0.205, -0.115, 0.41, 0.23), 0.40],
	]
	for s in ["right", "left"]:
		var j := "_r" if s == "right" else "_l"
		specs.append([s + "_lower_arm", "upper_arm", "shoulder" + j, Rect2(-0.055, -0.058, 0.11, 0.116), 0.04,
				"wrist" + j, Rect2(-0.04, -0.036, 0.08, 0.072), -0.095])
		specs.append([s + "_lower_leg", "upper_leg", "hip" + j, Rect2(-0.078, -0.085, 0.156, 0.17), 0.05,
				"ankle" + j, Rect2(-0.05, -0.19, 0.1, 0.25), -0.08])
	var made := {}
	for e in specs:
		var pts := PackedVector3Array()
		var xa := _to_root(joints[e[2]])
		var xb := _to_root(joints[e[5]])
		for q in ShapeKit.box_points(e[3], e[3], e[4], e[4]).slice(0, 4):
			pts.append(xa * _sc(q))
		for q in ShapeKit.box_points(e[6], e[6], e[7], e[7]).slice(0, 4):
			pts.append(xb * _sc(q))
		var tiles: Dictionary = _side_tiles(look["tiles"][e[1]], "_l" if (e[0] as String).begins_with("left") else "")
		var data := ShapeKit.hull(pts, tiles, null, {"front": 1.2} if e[0] == "head" else {})
		var a := xa * _sc(Vector3(0, e[4], 0))
		var b := xb * _sc(Vector3(0, e[7], 0))
		ShapeKit.finish(data, "cap_limb", "flesh", true, a, b - a)
		made[e[0]] = _add_piece(data, self, e[0], "body", body_material)
	for pid in made:
		if pid != "upper_body":
			var c: Vector3 = (made[pid] as SlicePiece).data.center()
			var to_body: Vector3 = made["upper_body"].data.center()
			_link(made[pid], c.lerp(to_body, 0.15), made["upper_body"])


## Adds the solids of one piece of armour (LOD0 and LOD1 only; further away
## armour is only a texture). Returns the pieces made.
func add_armour(armor_id: String) -> Array[SlicePiece]:
	var out: Array[SlicePiece] = []
	if lod >= 2 or not ArmourModels.has_geometry(armor_id):
		return out
	var list: Array = ArmourModels.pieces(armor_id, lod)
	var cloth := ArmourModels.is_cloth(armor_id)
	var hangs := ArmourModels.hangs_to(armor_id)
	if hangs < INF:
		# Inside a skirt, robe or dress worn over it that is at least as
		# long: none of it shows (ArmourModels.covered_cloth, far away too).
		for p in pieces:
			if p.tag == "armor" and p.gear_id != armor_id and ArmourModels.hangs_to(p.gear_id) <= hangs + 0.005:
				return out
	if cloth:
		_straighten_cloth()      # new solids are made in the cloth joints' rest
	var made_list: Array = []    # piece of list[k] (for link_to)
	for k in list.size():
		var e: Dictionary = list[k]
		var tmpl: String = e["tmpl"]
		made_list.append(null)
		if armor_id == "high_boots" and tmpl == "lower_leg" and _greaves:
			continue          # inside the greave: nobody would see it
		var sides := ["_r", "_l"] if ArmourModels._paired(tmpl) else [""]
		for sfx in sides:
			var pid := tmpl if sfx == "" else ("right_" if sfx == "_r" else "left_") + tmpl
			var body := _attached(pid)
			if body == null:
				continue
			var parent: Node3D = joints[PARTS[tmpl]["joint"] + sfx]
			var shift := Vector3.ZERO
			if str(e.get("joint", "")) != "":
				var cj: Dictionary = _cloth_joint(e["joint"], tmpl, e["pivot"])
				parent = cj["node"]
				shift = cj["pos"]
			var cloth_joint := str(e.get("joint", ""))
			var lowest := INF
			if cloth_joint in ["skirt", "hem"]:
				for q in (e["points"] as PackedVector3Array):
					lowest = minf(lowest, q.y)
				var outer: Array = _bells.get(cloth_joint, [])
				if not outer.is_empty() and is_instance_valid(outer[1]) and pieces.has(outer[1]) \
						and float(outer[0]) <= lowest + 0.005:
					continue        # inside a longer bell worn over it
			var link_to := int(e.get("link_to", -1))
			if link_to >= 0:
				body = made_list[link_to]
				if body == null:
					# The piece it hangs from was left out: tie it to the bell over that.
					var over: Array = _bells.get("skirt", [])
					body = over[1] if not over.is_empty() and is_instance_valid(over[1]) else _attached(pid)
				if body == null:
					continue
			var pts := _shape_pts(tmpl, e["points"], sfx)
			if shift != Vector3.ZERO:
				for i in pts.size():
					pts[i] -= shift
			var tiles: Dictionary
			var ref = null
			if e["tiles"] is String:
				tiles = look.get("helmet_tiles", look["tiles"]["head"])
				var style: String = ArmourModels.HELMET_STYLE.get(armor_id, "great")
				ref = _helmet_ref(pts, ArmourModels.HELMET_ROWS.get(style, 1.0))
			else:
				tiles = _side_tiles(e["tiles"], sfx)
				if e.has("uv_box"):
					var box: AABB = e["uv_box"]
					var b0 := _shape_pt(tmpl, box.position) - shift
					var b1 := _shape_pt(tmpl, box.end) - shift
					ref = AABB(b0, b1 - b0)
			var data := ShapeKit.hull(pts, tiles, ref, {}, "A%d:%s:%d:%s" % [lod, armor_id, k, sfx])
			ShapeKit.finish(data, "cap_" + str(e["kind"]) if e["kind"] in ["metal", "leather", "cloth"] else "cap_wood",
					e["kind"], false)
			var piece := _add_piece(data, parent, pid, "armor", body_material)
			piece.gear_id = armor_id
			for at in e["links"]:
				_link(piece, _shape_pt(tmpl, _mirror_if(at, sfx)) - shift, body)
			made_list[k] = piece
			out.append(piece)
			if lowest < INF:
				# The back of its bottom ring (in the cloth joint's space): a
				# cloak worn over it must swing out past these.
				var low := INF
				for q in pts:
					low = minf(low, q.y)
				var back: Array = []
				for q in pts:
					if q.y < low + 0.01 and q.z > 0.05:
						back.append(q)
				_bells[cloth_joint] = [lowest, piece, back]
	if cloth:
		_update_cloth(0.0)
	return out


# ============================================================ hanging cloth

## The cloth joint `name` (made the first time it is needed, hanging on
## ArmourModels.CLOTH_PARENT[name]) at `pivot` of the body part template.
func _cloth_joint(name: String, tmpl: String, pivot: Vector3) -> Dictionary:
	if _cloth.has(name):
		return _cloth[name]
	var parent_name: String = ArmourModels.CLOTH_PARENT[name]
	var parent: Node3D
	var parent_pos := Vector3.ZERO
	if _cloth.has(parent_name):
		parent = _cloth[parent_name]["node"]
		parent_pos = _cloth[parent_name]["pos"]
	elif ArmourModels.CLOTH_PARENT.has(parent_name):
		var pj: Dictionary = _cloth_joint(parent_name, tmpl, Vector3.ZERO)
		parent = pj["node"]
		parent_pos = pj["pos"]
	else:
		parent = joints[parent_name]
	var node := Node3D.new()
	node.name = "cloth_" + name
	parent.add_child(node)
	var pos := _shape_pt(tmpl, pivot)
	node.position = pos - parent_pos
	_cloth[name] = {"node": node, "pos": pos, "q": Quaternion.IDENTITY, "theta": 0.0}
	return _cloth[name]


## Cloth joints back to their rest (new solids are made in it).
func _straighten_cloth() -> void:
	for name in _cloth:
		(_cloth[name]["node"] as Node3D).quaternion = Quaternion.IDENTITY


## Where a point of a leg is, in the hips' space: s "l" or "r", at 0 = hip,
## 1 = knee, 2 = ankle (in between: on the bone).
func _leg_point(s: String, at: float) -> Vector3:
	var hip: Node3D = joints["hip_" + s]
	var knee: Node3D = joints["knee_" + s]
	var ankle: Node3D = joints["ankle_" + s]
	var k := hip.transform * knee.position
	if at <= 1.0:
		return hip.position.lerp(k, at)
	var a := hip.transform * (knee.transform * ankle.position)
	return k.lerp(a, at - 1.0)


## The turn that takes straight down to `to` (no turn if `to` is too short),
## at most `most` radians.
static func _hang_to(to: Vector3, most: float) -> Quaternion:
	if to.length() < 1e-4:
		return Quaternion.IDENTITY
	var q := Quaternion(Vector3.DOWN, to.normalized())
	var angle := q.get_angle()
	if angle > most:
		q = Quaternion.IDENTITY.slerp(q, most / angle)
	return q


const CLOAK_LEN := 0.7          # the cloak's lower panel, from its joint down (average build)
const CLOAK_MOST := 1.25        # it never swings back further than this (radians)

## Turns the cloth joints for the pose the body is in now. A skirt's bell
## turns towards the middle of the knees, a long hem towards the middle of the
## ankles (both a little behind the legs, like cloth). A cloak's lower panel
## hangs straight down (it swings back a little when walking, and lies back
## on the ground behind a sitting soldier), but always stays behind the legs,
## the seat and the hems: it swings out of their way at once.
## dt 0: straight to where it should be.
func _update_cloth(dt: float) -> void:
	if _cloth.is_empty():
		return
	var snap := dt <= 0.0
	if _cloth.has("skirt"):
		var c: Dictionary = _cloth["skirt"]
		var mid := (_leg_point("l", 1.0) + _leg_point("r", 1.0)) * 0.5 - (c["node"] as Node3D).position
		var q := _hang_to(mid, 0.9)
		c["q"] = q if snap else (c["q"] as Quaternion).slerp(q, 1.0 - exp(-14.0 * dt))
		(c["node"] as Node3D).quaternion = c["q"]
	if _cloth.has("hem") and _cloth.has("skirt"):
		var c: Dictionary = _cloth["hem"]
		var skirt_xf: Transform3D = (_cloth["skirt"]["node"] as Node3D).transform
		var mid := (_leg_point("l", 2.0) + _leg_point("r", 2.0)) * 0.5
		var local := skirt_xf.affine_inverse() * mid - (c["node"] as Node3D).position
		var q := _hang_to(local, 0.35)
		c["q"] = q if snap else (c["q"] as Quaternion).slerp(q, 1.0 - exp(-8.0 * dt))
		(c["node"] as Node3D).quaternion = c["q"]
	if _cloth.has("cloak"):
		var c: Dictionary = _cloth["cloak"]
		var spine: Node3D = joints["spine"]
		# Straight down, in the spine's space.
		var g := _to_root(spine).basis.inverse() * Vector3.DOWN
		var want := 0.0
		if -g.y > 0.35:
			want = atan2(g.z, -g.y)
			# Sitting on the ground: it lies back on the ground, not in it.
			var high: float = (_to_root(spine) * (c["pos"] as Vector3)).y
			var length := CLOAK_LEN * _height
			if high < length:
				want += acos(clampf(high / length, 0.0, 1.0))
			want = clampf(want, -0.15, CLOAK_MOST)
		want += 0.25 * clampf(walk_speed / 1.5, 0.0, 1.0)
		var theta: float = want if snap else lerpf(float(c["theta"]), want, 1.0 - exp(-5.0 * dt))
		theta = clampf(maxf(theta, _cloak_needs(c["pos"])), -0.15, CLOAK_MOST)
		c["theta"] = theta
		(c["node"] as Node3D).quaternion = Quaternion(Vector3.RIGHT, -theta)


## How far back (radians) the cloak's lower panel must swing so that the
## legs and the seat stay in front of it. hinge: its joint, in the spine's space.
func _cloak_needs(hinge: Vector3) -> float:
	var to_spine: Transform3D = (joints["spine"] as Node3D).transform.affine_inverse()
	var length := CLOAK_LEN * _height + 0.08
	var need := -INF
	var probes: Array = []
	# Lying on the face the shins stand up from the knees: the cloak lies on
	# the seat and thighs and they go through it (held up by the shins it
	# looked like a board on legs).
	var along := [0.5, 1.0] if is_lying() else [0.5, 1.0, 1.5, 2.0]
	for s in ["l", "r"]:
		for at in along:
			probes.append([_leg_point(s, at), 0.075 * _k("legs")])
	for x in [-0.1, 0.1]:
		probes.append([Vector3(x * _k("waist"), -0.04 * _height, 0.0), 0.11 * _k("waist")])
	# The back of the hem of a skirt, robe or dress worn under it.
	var spine_from_root := _to_root(joints["spine"]).affine_inverse()
	var hips_from_spine: Transform3D = (joints["spine"] as Node3D).transform
	for name in _bells:
		var bell: Array = _bells[name]
		if bell.size() < 3 or not is_instance_valid(bell[1]) or not pieces.has(bell[1]):
			continue
		var xf: Transform3D = hips_from_spine * spine_from_root * _to_root(_cloth[name]["node"])
		for q in bell[2]:
			probes.append([xf * (q as Vector3), 0.02])
	for pr in probes:
		var rel: Vector3 = to_spine * (pr[0] as Vector3) - hinge
		if rel.y > -0.02 or absf(rel.x) > 0.45:
			continue
		var r := Vector2(rel.y, rel.z).length()
		if r > length:
			continue
		var alpha := fposmod(atan2(rel.z, rel.y), TAU)
		need = maxf(need, PI + asin(minf(float(pr[1]) / r, 1.0)) - alpha)
	return need


## LOD2: one tapered box per body part (the old Step 2 body, 192 triangles).
func _make_boxes() -> Dictionary:
	var made := {}
	for pid in BodyData.parts():
		var info: Dictionary = BodyData.part(pid)
		var tmpl: String = info["template"]
		var spec: Dictionary = PARTS[tmpl]
		var sfx := ""
		if pid.begins_with("left_"):
			sfx = "_l"
		elif pid.begins_with("right_"):
			sfx = "_r"
		var joint: Node3D = joints[spec["joint"] + sfx]
		var tiles: Dictionary = look["tiles"][tmpl]
		var data: ConvexPiece
		if spec.get("foot", false):
			var r := Rect2(-0.05 * _bulk, -0.19 * _height, 0.1 * _bulk, 0.25 * _height)
			data = ShapeKit.hexa(r, r, -0.08 * _height, 0.02 * _height, tiles)
		else:
			var y: Array = spec["y"]
			var z := float(spec.get("z", 0.0)) * _bulk
			var ps := _part_scale(tmpl)
			var bh: Vector2 = spec["bottom"] * (ps[0] as Vector2)
			var th: Vector2 = spec["top"] * (ps[1] as Vector2)
			data = ShapeKit.hexa(Rect2(-bh.x, z - bh.y, bh.x * 2, bh.y * 2),
					Rect2(-th.x, z - th.y, th.x * 2, th.y * 2), y[0] * _height, y[1] * _height,
					_side_tiles(tiles, sfx))
		var axis: Array = spec["axis"]
		ShapeKit.finish(data, spec["cap"], "flesh", true, _sc(axis[0]), _sc(axis[1]) - _sc(axis[0]))
		var piece := _add_piece(data, joint, pid, "body", body_material)
		if tmpl == "foot":
			piece.anchor = true
			piece.anchor_point = Vector3(0, -0.08 * _height, -0.06 * _height)
		made[pid] = piece
	return made


## Ties each part's main piece to its neighbour's (made: part id -> piece).
func _link_parts(made: Dictionary) -> void:
	for pid in made:
		var tmpl: String = BodyData.part(pid)["template"]
		var spec: Dictionary = PARTS[tmpl]
		if not spec.has("link_to"):
			continue
		var other_tmpl: String = spec["link_to"]
		var other_id := other_tmpl
		if not made.has(other_id):
			other_id = pid.get_slice("_", 0) + "_" + other_tmpl
		var ls: Vector2 = _part_scale(tmpl)[1]
		var link_local: Vector3 = _sc(spec["link"]) * Vector3(ls.x / _bulk, 1.0, ls.y / _bulk)
		if pid.begins_with("left_"):
			link_local.x = -link_local.x
		_link(made[pid], link_local, made[other_id])


## Left-side limbs show their side tiles mirrored.
func _side_tiles(tiles: Dictionary, sfx: String) -> Dictionary:
	if sfx != "_l":
		return tiles
	var out := tiles.duplicate()
	for face in ["left", "right"]:
		if out.has(face) and out[face] is String:
			out[face] = [out[face], true]
	return out


func _make_gear() -> void:
	# The weapon hangs from the right hand (in LOD3 from the whole right arm).
	var hand := _attached("right_hand") if lod < 3 else _attached("right_lower_arm")
	if weapon_id != "" and hand != null:
		var grip := Node3D.new()
		grip.name = "grip"
		joints["wrist_r"].add_child(grip)
		grip.position = Vector3(0, -0.05 * _height, 0)
		joints["grip"] = grip
		var made: Array[SlicePiece] = []
		for entry in WeaponModels.build(weapon_id, lod):
			var piece := _add_piece(entry[0], grip, "", "weapon", gear_material)
			var link_to: int = entry[2]
			if made.is_empty():
				_link(piece, entry[1], hand)
			else:
				var target: SlicePiece = made[made.size() - 1] if link_to < 0 else made[link_to]
				_link(piece, entry[1], target)
			made.append(piece)
	var arm_l := _attached("left_lower_arm")
	var shield_id: String = look["shield"]
	if shield_id != "" and arm_l != null:
		var mount := Node3D.new()
		mount.name = "shield_mount"
		joints["elbow_l"].add_child(mount)
		mount.position = Vector3(-0.064 * _k("arms"), -0.13 * _height, 0)
		joints["shield"] = mount
		var made_s: Array[SlicePiece] = []
		for entry in WeaponModels.build_shield(shield_id, lod):
			var piece := _add_piece(entry[0], mount, "", "shield", body_material)
			if made_s.is_empty():
				_link(piece, entry[1], arm_l)
			else:
				var link_to: int = entry[2]
				_link(piece, entry[1], made_s[0] if link_to < 0 else made_s[link_to])
			made_s.append(piece)


func _add_piece(data: ConvexPiece, parent: Node3D, pid: String, tag: String, mat: Material) -> SlicePiece:
	var piece := SlicePiece.new()
	piece.name = (pid if pid != "" else tag) + "_piece"
	piece.part_id = pid
	piece.tag = tag
	piece.material_override = mat
	piece.holder = self
	piece.set_data(data)
	parent.add_child(piece)
	pieces.append(piece)
	return piece


## Ties two pieces at a point given in a's space.
func _link(a: SlicePiece, point_a: Vector3, b: SlicePiece) -> void:
	var to_root_a := _to_root(a)
	var to_root_b := _to_root(b)
	var point_b := to_root_b.affine_inverse() * (to_root_a * point_a)
	SliceLink.join(a, point_a, b, point_b)


func _to_root(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


# ============================================================ holder API

func add_piece(p: SlicePiece) -> void:
	pieces.append(p)
	p.holder = self


func remove_piece(p: SlicePiece) -> void:
	pieces.erase(p)
	_piece_vel.erase(p)


func velocity_at(point: Vector3) -> Vector3:
	var best: SlicePiece = null
	var best_d := INF
	for p in pieces:
		var d := p.global_position.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best = p
	if best == null:
		return Vector3.ZERO
	return _piece_vel.get(best, Vector3.ZERO).limit_length(6.0)


func main_component(comps: Array) -> int:
	var anchors: Array[int] = []
	for c in comps:
		var n := 0
		for p: SlicePiece in c:
			if p.anchor:
				n += 1
		anchors.append(n)
	if dummy:
		var stand := 0
		for i in comps.size():
			if anchors[i] > anchors[stand] or (anchors[i] == anchors[stand] and _volume(comps[i]) > _volume(comps[stand])):
				stand = i
		return stand if anchors[stand] >= 2 else -1
	if keep_hint != "":
		var hinted := -1
		var hinted_v := -1.0
		for i in comps.size():
			for p: SlicePiece in comps[i]:
				if p.part_id == keep_hint and p.data.volume() > hinted_v:
					hinted_v = p.data.volume()
					hinted = i
		if hinted >= 0:
			return hinted
	var best := 0
	var best_score := -1.0
	for i in comps.size():
		var score := anchors[i] * 10.0 + _volume(comps[i])
		for p: SlicePiece in comps[i]:
			if p.part_id == "upper_body":
				score += 5.0
		if score > best_score:
			best_score = score
			best = i
	return best


func after_settle() -> void:
	if _attached("right_hand") == null:
		arm = "l"
	# A dummy that lost its head (or most of its body) wobbles for a moment,
	# then falls over.
	if dummy and _topple_at < 0.0 and not pieces.is_empty() \
			and (_attached("head") == null or _volume(pieces) < _start_volume * 0.6):
		_topple_at = clock + randf_range(0.5, 1.1)


static func _volume(comp: Array) -> float:
	var v := 0.0
	for p: SlicePiece in comp:
		v += p.data.volume()
	return v


# ============================================================ body parts

## The piece of a body part that is still on the body (the biggest, if the
## part was cut), or null. Only the body itself counts, not armour on it.
func _attached(part_id: String) -> SlicePiece:
	var best: SlicePiece = null
	var best_v := -1.0
	for p in pieces:
		if p.part_id == part_id and p.tag == "body" and p.sub_id == "":
			var v := p.data.volume()
			if v > best_v:
				best_v = v
				best = p
	return best


func has_part(part_id: String) -> bool:
	return _attached(part_id) != null


## World position of a body part (for blood and sparks).
func part_position(part_id: String) -> Vector3:
	var p := _attached(part_id)
	if p == null:
		p = _attached("upper_body")
	if p == null:
		return global_position + Vector3.UP
	return p.to_global(p.data.center())


func weapon_position() -> Vector3:
	var best: SlicePiece = null
	for p in pieces:
		if p.tag == "weapon":
			best = p
	if best == null:
		return part_position("right_hand")
	return best.to_global(best.data.center())


func shield_position() -> Vector3:
	for p in pieces:
		if p.tag == "shield":
			return p.to_global(p.data.center())
	return part_position("left_lower_arm")


func has_shield() -> bool:
	for p in pieces:
		if p.tag == "shield":
			return true
	return false


## Cuts a body part off now, live (the far side falls off with physics),
## where the combat rules said: `cut` = {"angle_deg", "position", "turn_deg"}
## (see InjuryRecord.plane_of; the same plane a model rebuilt later uses).
## attack_dir is no longer needed (the record's turn says how the plane
## leans) and is kept so older callers still work. Scenes in a battle go
## through CutQueue, which checks Dominika's cutting rules first.
func sever(part_id: String, cut: Dictionary, attack_dir: Vector3, world: SliceWorld) -> bool:
	var plan := plan_cut(part_id, cut)
	if plan.has("why"):
		return false
	return do_cut(plan, world, 1.4)


## A small part (a finger, an eye, an ear, the nose, the jaw) comes off, by
## its anatomy id ("right_finger_index"): its own solid drops off the body,
## and the place it hung from shows a ready-made stump (an empty socket for
## an eye). Returns false if this model has no solid for it (LOD1 and further).
func lose_small(anatomy_id: String, world: SliceWorld) -> bool:
	var gone: Array[SlicePiece] = []
	for p in pieces:
		if p.sub_id == anatomy_id and p.sub_id != "":
			gone.append(p)
	if gone.is_empty():
		return false
	var kind := "socket" if anatomy_id.ends_with("eye") else "stump"
	var size := 0.03
	for k in STUMP_SIZE:
		if anatomy_id.contains(k):
			size = STUMP_SIZE[k]
	for p in gone:
		for l in p.links.duplicate():
			var o: SlicePiece = l.other(p)
			if is_instance_valid(o) and not gone.has(o) and o.tag == "body":
				_stump_mark(o, l.point_on(o), kind, size)
		p.unlink_all()
	if world != null:
		keep_hint = "upper_body"
		world.settle(self, Plane(global_basis.x, global_basis.x.dot(global_position)), 0.5)
		keep_hint = ""
	else:
		for p in gone:
			remove_piece(p)
			p.free()
	return true


## Takes away the solids of small parts the body has already lost (when a
## model is made for someone who was hurt before; old losses from before the
## battle are not in his InjuryRecord). keep: anatomy ids to leave for now
## (their blow has not landed in the picture yet).
func remove_lost_small(body: BodyProfile, keep := {}) -> void:
	for p in pieces.duplicate():
		if p.sub_id != "" and body.is_missing(p.sub_id) and not keep.has(p.sub_id):
			p.unlink_all()
			remove_piece(p)
			p.queue_free()


## Lets go of the weapon or the shield: it falls to the ground.
func drop(tag: String, world: SliceWorld) -> void:
	var cut_any := false
	for p in pieces.duplicate():
		if p.tag != tag:
			continue
		for l in p.links.duplicate():
			if l.other(p).tag == "body":
				l.cut()
				cut_any = true
	if cut_any:
		keep_hint = "upper_body"
		world.settle(self, Plane(global_basis.z, 0.0), 0.6)
		keep_hint = ""


## One armour piece falls off (its straps broke): its solids let go of the body.
func drop_armour(armor_id: String, world: SliceWorld) -> void:
	var cut_any := false
	for p in pieces.duplicate():
		if p.tag != "armor" or p.gear_id != armor_id:
			continue
		for l in p.links.duplicate():
			if l.other(p).tag == "body":
				l.cut()
				cut_any = true
	if cut_any and world != null:
		keep_hint = "upper_body"
		world.settle(self, Plane(global_basis.z, 0.0), 0.4)
		keep_hint = ""


## Most triangles a piece may have to be cut when gear breaks (Dominika's
## cutting rules: 64 per piece, at most two pieces per event; a break cuts one).
const BREAK_MAX_TRIS := 64

## A weapon or shield part breaks, as the dice said: one cut through the
## solid that part is made of, `at` (0..1) along it, then the hand lets go of
## what is left. role: "edge" (a blade), "haft" (the wood), "board" (a
## shield); "head" (an axe or mace head, a spear point) tears off its haft
## instead (a link lets go, no cut). Returns true if a cut was made (LOD0
## only). Scenes in a battle go through CutQueue, which checks the rules first.
func break_gear(tag: String, role: String, at: float, world: SliceWorld) -> bool:
	var plan := plan_gear_cut(tag, role, at)
	if not plan.has("why") and lod == 0 and world != null \
			and _tris(plan["pieces"][0]) <= BREAK_MAX_TRIS and do_cut(plan, world, 0.8):
		return true
	gear_variant(tag, role, world)
	return false


## Where a weapon or shield part would be cut: {"tag", "role", "pieces":
## [the solid], "plane" (in its own space)}, or {"why": reason}.
func plan_gear_cut(tag: String, role: String, at: float) -> Dictionary:
	if role == "head":
		return {"why": "link"}
	var want := "wood" if role in ["haft", "board", "grip"] else "metal"
	var best: SlicePiece = null
	var best_len := 0.0
	for p in pieces:
		if p.tag != tag or p.data == null or p.data.kind != want:
			continue
		var box: AABB = p.data.aabb()
		var l := box.size.y if tag == "weapon" else maxf(box.size.x, box.size.y)
		if l > best_len:
			best_len = l
			best = p
	if best == null:
		return {"why": "gone"}
	var box: AABB = best.data.aabb()
	var local_n := Vector3.UP if tag == "weapon" else Vector3(1, 0.35, 0).normalized()
	var local_p := box.position + box.size * Vector3(0.5, clampf(at, 0.2, 0.8), 0.5)
	return {"tag": tag, "role": role, "pieces": [best], "plane": Plane(local_n, local_n.dot(local_p))}


## The ready-made way gear breaks (when it is not cut): a weapon's head
## tears off its haft, then the hand lets go of everything.
func gear_variant(tag: String, role: String, world: SliceWorld) -> void:
	if role == "head":
		for p in pieces:
			if p.tag == tag and p.data.kind == "metal":
				for l in p.links.duplicate():
					var o: SlicePiece = l.other(p)
					if o.tag == tag and o.data.kind == "wood":
						l.cut()
	if world != null:
		drop(tag, world)
	else:
		_remove_where(func(p: SlicePiece) -> bool: return p.tag == tag)


# ============================================================ injuries (stage 2)
#
# What a fighter shows of his wounds comes from his InjuryRecord, which the
# combat rules write: marks on the solids, small parts gone with a ready-made
# stump, limbs cut where the record's plane says (or off at the joint when a
# live cut is not allowed), gear gone, an arm that hangs or a leg that limps.
# See docs/INJURIES_3D.md.

const MARK_SHADER := preload("res://fighter/marks.gdshader")
const MARK_LIFT := 0.0025         # a mark floats this far above its face (metres)
## How big the ready-made stump of a small part is (metres across).
const STUMP_SIZE := {"finger": 0.022, "thumb": 0.026, "eye": 0.03, "ear": 0.034, "nose": 0.032, "jaw": 0.06}
## A hurt arm hangs (degrees, right side; the left is mirrored)...
const HANG := {"shoulder": Vector3(6, 0, 7), "elbow": Vector3(12, 0, 0), "wrist": Vector3(0, 0, 0)}
## ...and a hurt leg is kept bent and spared.
const LIMP := {"hip": Vector3(14, 0, 4), "knee": Vector3(-32, 0, 0), "ankle": Vector3(16, 0, 0)}

static var _mark_mat: ShaderMaterial = null

## How badly each limb works, 0 (fine) to 1 (hangs, or limps badly). See set_hurt.
var hurt := {"arm_l": 0.0, "arm_r": 0.0, "leg_l": 0.0, "leg_r": 0.0}


## The one material every mark uses (the small atlas, art/textures/wounds.png).
static func mark_material() -> ShaderMaterial:
	if _mark_mat == null:
		_mark_mat = ShaderMaterial.new()
		_mark_mat.shader = MARK_SHADER
		_mark_mat.set_shader_parameter("wounds_tex", AtlasTextures.small())
	return _mark_mat


## The plane of a recorded cut, in the space of the part's joint (the space
## its solids are in). See InjuryRecord.plane_of.
func part_plane(part_id: String, cut: Dictionary) -> Plane:
	var tmpl: String = BodyData.part(part_id)["template"]
	var axis: Array = PARTS[tmpl]["axis"]
	return InjuryRecord.plane_of(_sc(axis[0]), _sc(axis[1]), cut)


## What cutting a body part where the record says would take: {"part",
## "plane" (in the part's joint space), "pieces" (the part's own solid and
## any armour solid on it the plane goes through), "share" (how thick the
## thinner side is, 0..0.5 of the solid)}, or {"why": the reason it can't}.
func plan_cut(part_id: String, cut: Dictionary) -> Dictionary:
	if lod >= 3:
		return {"why": "far"}
	var piece := _attached(part_id)
	if piece == null:
		return {"why": "gone"}
	var pl := part_plane(part_id, cut)
	if not _crosses(piece, pl):
		return {"why": "tangent"}
	var list: Array = [piece]
	for p in pieces:
		if p.tag == "armor" and p.part_id == part_id and _crosses(p, pl):
			list.append(p)
	return {"part": part_id, "plane": pl, "pieces": list, "share": _share(piece, pl)}


## Makes a planned cut now, live: whatever is no longer tied to the body
## falls off with physics. Returns true if something came off.
func do_cut(plan: Dictionary, world: SliceWorld, push := 1.4) -> bool:
	var list: Array = plan["pieces"]
	var first: SlicePiece = list[0]
	if world == null or not first.is_inside_tree():
		return false
	var wp: Plane = first.global_transform * (plan["plane"] as Plane)
	var before := world.detached
	if plan.has("part"):
		keep_hint = _keep_part(plan["part"])
	var made := world.cut(wp, list, push)
	keep_hint = ""
	if plan.has("tag"):
		drop(plan["tag"], world)
		return made > 0
	return made > 0 and world.detached > before


## The ready-made way a limb comes off when it can't be cut live: it lets go
## at its joint, and both ends show a stump. Returns false if it was gone.
func off_at_joint(part_id: String, world: SliceWorld) -> bool:
	var j := _unjoin(part_id)
	if j.is_empty():
		return false
	if world != null:
		var parent: SlicePiece = j[0]
		var out: Vector3 = (j[2] as SlicePiece).to_global((j[2] as SlicePiece).data.center()) \
				- parent.to_global(parent.data.center())
		out = out.normalized() if out.length() > 0.001 else global_basis.z
		var at: Vector3 = parent.to_global(j[1])
		keep_hint = _keep_part(part_id)
		world.settle(self, Plane(out, out.dot(at)), 0.8)
		keep_hint = ""
	else:
		_prune(_keep_part(part_id))
	return true


## Shows everything the record says has already happened to this soldier,
## for a model made after it happened (zoomed in again, or promoted from the
## crowd). Nothing falls: what came off is simply not there, a cut limb ends
## where the record's plane cut it, with the same cross-section. skip: ids of
## events the scene has not acted out yet (their blows land later, live).
func apply_record(rec: InjuryRecord, skip := {}) -> void:
	if rec == null:
		return
	var areas: Array = rec.parts.keys()
	areas.sort_custom(func(a, b) -> bool: return int(rec.parts[a]["event"]) < int(rec.parts[b]["event"]))
	for area: String in areas:
		var e: Dictionary = rec.parts[area]
		if skip.has(int(e["event"])) or _attached(area) == null:
			continue
		var done := false
		if e["state"] == "cut":
			var plan := plan_cut(area, e)
			if not plan.has("why"):
				done = _cut_now(plan)
		if not done:
			_unjoin(area)
		_prune(_keep_part(area))
	for id: String in rec.small:
		if not skip.has(int(rec.small[id]["event"])):
			lose_small(id, null)
	for key: String in rec.gear:
		var g: Dictionary = rec.gear[key]
		if skip.has(int(g["event"])):
			continue
		match g["state"]:
			"dropped", "broken":
				_remove_where(func(p: SlicePiece) -> bool: return p.tag == key)
			"fell":
				_remove_where(func(p: SlicePiece) -> bool: return p.tag == "armor" and p.gear_id == key)
	for m: Dictionary in rec.marks:
		if not skip.has(int(m["event"])):
			add_mark(m)
	after_settle()


## Puts one mark from the record on the model: on the body part's own solid,
## or on the armour solid `on` covering it. Returns the mark, or null if
## there is nothing to put it on (the part is gone, LOD2 and further away).
func add_mark(m: Dictionary) -> MeshInstance3D:
	if lod >= 2:
		return null
	var area: String = m["area"]
	var on: String = m.get("on", "")
	var piece: SlicePiece = _attached(area) if on == "" else _armour_piece(area, on)
	if piece == null:
		return null
	var tmpl: String = BodyData.part(area)["template"]
	var axis: Array = PARTS[tmpl]["axis"]
	var a := _sc(axis[0])
	var b := _sc(axis[1])
	var dir := (b - a).normalized()
	# Round the part: 0 degrees is its front (the feet: their top).
	var front := Vector3.FORWARD - dir * dir.dot(Vector3.FORWARD)
	if front.length() < 0.1:
		front = Vector3.UP - dir * dir.dot(Vector3.UP)
	var out := front.normalized().rotated(dir, deg_to_rad(float(m["around"])))
	return _put_mark(piece, a.lerp(b, float(m["t"])), out, dir, m["kind"], float(m["size"]),
			int(m.get("event", 0)))


## How many marks the model shows now (for the tests).
func mark_count() -> int:
	var n := 0
	for p in pieces:
		for c in p.get_children():
			if c.has_meta("mark"):
				n += 1
	return n


## How badly each limb works now, from BodyFunctions.combat_caps: an arm
## that can hardly move hangs down (a cut-off one too), a leg that can't bear
## weight is kept bent and spared. update() lays this over every pose.
func set_hurt(caps: Dictionary) -> void:
	for sd in [["l", "left"], ["r", "right"]]:
		var mv := float(caps.get("arm_move:" + sd[1], 1.0))
		hurt["arm_" + sd[0]] = clampf((0.6 - mv) / 0.35, 0.0, 1.0)
		var leg := minf(float(caps.get("support:" + sd[1], 1.0)), float(caps.get("stride:" + sd[1], 1.0)))
		hurt["leg_" + sd[0]] = clampf((0.85 - leg) / 0.45, 0.0, 1.0)


func _hurt_pose(target: Dictionary) -> void:
	if is_lying():
		return
	for s in ["l", "r"]:
		var w: float = hurt["arm_" + s]
		if w > 0.0:
			for j in HANG:
				_lean_to(target, j + "_" + s, HANG[j], s, w)
		var wl: float = hurt["leg_" + s]
		if wl > 0.0 and stance != "prone":
			for j in LIMP:
				_lean_to(target, j + "_" + s, LIMP[j], s, wl * 0.8)
			target["hips_pos"] = target.get("hips_pos", Vector3.ZERO) + Vector3(0, -0.045, 0) * wl
			# Lean over the good leg.
			_add_rot(target, "spine", Vector3(4, 0, (-7.0 if s == "l" else 7.0) * wl))


func _lean_to(target: Dictionary, j: String, deg: Vector3, s: String, w: float) -> void:
	if s == "l":
		deg = Vector3(deg.x, -deg.y, -deg.z)
	var q := Quaternion.from_euler(deg * (PI / 180.0))
	target[j] = (target.get(j, Quaternion.IDENTITY) as Quaternion).slerp(q, w)


## Which part's group stays on the body when `part_id` comes off.
func _keep_part(part_id: String) -> String:
	if BodyData.part(part_id)["template"] == "lower_body":
		return "left_foot" if has_part("left_foot") else "right_foot"
	var parent: String = BodyData.part(part_id)["parent"]
	return parent if parent != "" else "upper_body"


## Cuts the planned pieces right away, with no physics (for apply_record).
func _cut_now(plan: Dictionary) -> bool:
	var pl: Plane = plan["plane"]
	var made := 0
	for p: SlicePiece in plan["pieces"]:
		var halves := p.data.slice(pl.normal, pl.d)
		if halves[0] == null or halves[1] == null:
			continue
		SliceWorld.split(p, halves[0], halves[1], pl.normal, pl.d)
		made += 1
	return made > 0 and SliceWorld.components(pieces).size() > 1


## Unties a body part from its parent part. Returns [parent piece, point on
## it, the part's piece, point on that] (empty if it was not tied), and puts
## a stump on both ends.
func _unjoin(part_id: String) -> Array:
	var piece := _attached(part_id)
	if piece == null:
		return []
	var parent_id: String = BodyData.part(part_id)["parent"]
	var out: Array = []
	for l in piece.links.duplicate():
		var o: SlicePiece = l.other(piece)
		if is_instance_valid(o) and o.tag == "body" and o.part_id == parent_id:
			out = [o, l.point_on(o), piece, l.point_on(piece)]
			l.cut()
	if out.is_empty():
		return out
	var tmpl: String = BodyData.part(part_id)["template"]
	var spec: Dictionary = PARTS[tmpl]
	var size := 0.09
	if spec.has("top"):
		size = (spec["top"] as Vector2).x * 2.0 * _bulk
	_stump_mark(out[0], out[1], "stump", size)
	_stump_mark(out[2], out[3], "stump", size)
	return out


## Throws away every group of pieces not tied to the one `keep` is in.
func _prune(keep: String) -> void:
	keep_hint = keep
	var comps := SliceWorld.components(pieces)
	var main := maxi(main_component(comps), 0)
	keep_hint = ""
	for i in comps.size():
		if i == main:
			continue
		for p: SlicePiece in comps[i]:
			p.unlink_all()
			remove_piece(p)
			p.free()


func _remove_where(test: Callable) -> void:
	for p in pieces.duplicate():
		if test.call(p):
			p.unlink_all()
			remove_piece(p)
			p.free()


func _armour_piece(area: String, armor_id: String) -> SlicePiece:
	var best: SlicePiece = null
	for p in pieces:
		if p.tag == "armor" and p.gear_id == armor_id and p.part_id == area:
			if best == null or p.data.volume() > best.data.volume():
				best = p
	return best


static func _tris(p: SlicePiece) -> int:
	return p.mesh.get_faces().size() / 3 if p.mesh != null else 0


## Does the plane (in the piece's space) go through the piece?
static func _crosses(p: SlicePiece, pl: Plane) -> bool:
	var lo := INF
	var hi := -INF
	for q in p.data.points():
		var d := pl.distance_to(q)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	return lo < -ConvexPiece.MIN_CUT and hi > ConvexPiece.MIN_CUT


## How thick the thinner side of a cut is, as a share of the piece (0..0.5).
static func _share(p: SlicePiece, pl: Plane) -> float:
	var lo := INF
	var hi := -INF
	for q in p.data.points():
		var d := pl.distance_to(q)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	if hi - lo < 1e-6:
		return 0.0
	var s := -lo / (hi - lo)
	return minf(s, 1.0 - s)


## A stump (or an empty socket) where something hung from `piece` at `at`.
func _stump_mark(piece: SlicePiece, at: Vector3, kind: String, size: float) -> MeshInstance3D:
	if lod >= 2 or piece == null or piece.data == null:
		return null
	var c := piece.data.center()
	var out := at - c
	if out.length() < 0.002:
		return null
	return _put_mark(piece, c, out.normalized(), Vector3.UP, kind, size, 0)


## Lays a mark on the face of `piece` that a line from `origin` going `out`
## leaves the solid by (all in the piece's space). up: which way the mark's
## top should point. Cut faces get none (they show their own cross-section).
func _put_mark(piece: SlicePiece, origin: Vector3, out: Vector3, up: Vector3, kind: String,
		size: float, salt: int) -> MeshInstance3D:
	if not WoundLayout.TILES.has(kind):
		return null
	var data := piece.data
	if not _inside(data, origin):
		origin = data.center()
	var face: ConvexPiece.Face = null
	var best := INF
	for f in data.faces:
		var den := f.n.dot(out)
		if den <= 1e-6:
			continue
		var s := (f.n.dot(f.p[0]) - f.n.dot(origin)) / den
		if s < best:
			best = s
			face = f
	if face == null or face.cap:
		return null
	var n := face.n
	var hit := origin + out * best
	var x := up - n * n.dot(up)
	if x.length() < 0.05:
		x = ConvexPiece._any_perpendicular(n)
	x = x.normalized().rotated(n, deg_to_rad(float(posmod(salt * 37, 61)) - 30.0))
	var y := n.cross(x)
	# Keep it on its face: slide it towards the middle if it hangs over an edge.
	var mid := Vector3.ZERO
	for q in face.p:
		mid += q
	mid /= face.p.size()
	var half := size * 0.5
	var room := _room(face, hit)
	for k in 3:
		if room >= half * 0.8:
			break
		hit = hit.lerp(mid, 0.5)
		room = _room(face, hit)
	# A little overhang is fine: the edges of every picture are see-through.
	half = minf(half, maxf(room * 1.6, half * 0.7))
	var tile: Rect2i = WoundLayout.TILES[kind]
	var sx := 1.0 / float(WoundLayout.SIZE.x)
	var sy := 1.0 / float(WoundLayout.SIZE.y)
	var u0 := (tile.position.x + 0.5) * sx
	var v0 := (tile.position.y + 0.5) * sy
	var u1 := (tile.end.x - 0.5) * sx
	var v1 := (tile.end.y - 0.5) * sy
	# Corners counter-clockwise seen from outside; Godot wants them the other way.
	var c := [(-x - y) * half, (x - y) * half, (x + y) * half, (-x + y) * half]
	var uv := [Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)]
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	for k in [0, 2, 1, 0, 3, 2]:
		verts.append(c[k])
		uvs.append(uv[k])
		norms.append(n)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "mark"
	mi.mesh = mesh
	mi.material_override = mark_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = hit + n * MARK_LIFT
	mi.set_meta("mark", kind)
	piece.add_child(mi)
	return mi


## How far a point on a face is from the face's nearest edge (negative: off it).
static func _room(face: ConvexPiece.Face, p: Vector3) -> float:
	var best := INF
	var k := face.p.size()
	for i in k:
		var q0 := face.p[i]
		var e := face.p[(i + 1) % k] - q0
		if e.length() < 1e-7:
			continue
		var inward := face.n.cross(e).normalized()
		best = minf(best, inward.dot(p - q0))
	return best


static func _inside(data: ConvexPiece, p: Vector3) -> bool:
	for f in data.faces:
		if f.n.dot(p - f.p[0]) > 1e-6:
			return false
	return true


# ============================================================ animation

func set_stance(s: String) -> void:
	stance = s


func is_lying() -> bool:
	return stance.begins_with("down")


## Plays a swing that lands at time t_hit (on this fighter's clock).
func attack(style: String, t_hit: float) -> void:
	var moves: Array = Poses.ATTACKS[style]
	var p0: Dictionary = moves[0]
	var p1: Dictionary = moves[1]
	var p2: Dictionary = moves[2]
	if two_handed_weapon and arm == "r":
		p0 = Poses.two_handed(p0)
		p1 = Poses.two_handed(p1)
		p2 = Poses.two_handed(p2)
	if arm == "l":
		p0 = Poses.mirrored(p0)
		p1 = Poses.mirrored(p1)
		p2 = Poses.mirrored(p2)
	if stance == "prone":
		p0 = _seated(p0)
		p1 = _seated(p1)
		p2 = _seated(p2)
	_play([[clock, "from"], [t_hit - Poses.WINDUP * 0.35, p0], [t_hit, p1],
			[t_hit + Poses.FOLLOW, p2], [t_hit + Poses.FOLLOW + Poses.RECOVER, "stance"]])


## Holds a defensive pose around time t (block, parry, dodge_l, dodge_r, lean_back).
func defend(kind: String, t: float) -> void:
	var pose: Dictionary = Poses.DEFENCE[kind]
	if stance == "prone":
		pose = _seated(pose)
	_play([[clock, "from"], [t - 0.05, pose], [t + 0.16, pose], [t + 0.5, "stance"]])


## A short twitch when a blow lands.
func flinch(area: String, strength := 1.0) -> void:
	var pose: Dictionary = Poses.FLINCH.get(area, Poses.FLINCH["body"])
	_flinches.append({"start": clock, "dur": 0.38, "pose": pose, "k": strength})


## Keeps the legs of a seated fighter where they are.
func _seated(pose: Dictionary) -> Dictionary:
	var out := pose.duplicate()
	for k in ["hips_pos", "hip_l", "hip_r", "knee_l", "knee_r", "ankle_l", "ankle_r"]:
		out.erase(k)
	return out


func _play(keys: Array) -> void:
	# Keep the times in order even if the move started late.
	for i in range(1, keys.size()):
		keys[i][0] = maxf(float(keys[i][0]), float(keys[i - 1][0]) + 0.04)
	_action = keys
	_action_from = _cur.duplicate()
	_action_from["hips_pos"] = _cur_pos["hips_pos"]
	_action_from["body_pos"] = _cur_pos["body_pos"]


## Moves the animation on to time t (seconds on this fighter's clock).
func update(t: float, dt: float) -> void:
	clock = t
	if _topple_at >= 0.0 and t >= _topple_at:
		_topple_at = -1.0
		if slicer != null and not pieces.is_empty():
			# Tip over backwards or forwards (the model faces -Z).
			var way := global_basis.z * (1.0 if randf() < 0.6 else -1.0)
			var chunk := slicer.detach(self, pieces.duplicate(), Plane(way, way.dot(global_position)), 0.0)
			if chunk != null:
				chunk.linear_velocity = way * 0.5
				chunk.angular_velocity = way.cross(Vector3.DOWN) * randf_range(1.6, 2.4) \
						+ way * randf_range(-0.4, 0.4)
			return
	var stance_pose: Dictionary = Poses.STANCES.get(stance, Poses.STANCES["guard"])
	var target := _quats(stance_pose)
	var rate := FALL_RATE if is_lying() else POSE_RATE
	if not _action.is_empty() and not is_lying():
		var last: float = _action[_action.size() - 1][0]
		if t >= last or t < float(_action[0][0]):
			_action = []
		else:
			for k in range(_action.size() - 1):
				var ta: float = _action[k][0]
				var tb: float = _action[k + 1][0]
				if t >= ta and t < tb:
					var w := smoothstep(0.0, 1.0, (t - ta) / maxf(tb - ta, 0.001))
					var qa := _key_pose(_action[k][1], target)
					var qb := _key_pose(_action[k + 1][1], target)
					target = _blend(qa, qb, w)
					rate = 40.0
					break
	# Twitches on top.
	var keep: Array = []
	for fl in _flinches:
		var u: float = (t - float(fl["start"])) / float(fl["dur"])
		if u < 0.0 or u > 1.0:
			continue
		keep.append(fl)
		var w := sin(PI * u) * float(fl["k"])
		var add := _quats(fl["pose"])
		for j in add:
			if j.ends_with("_pos"):
				target[j] = target.get(j, Vector3.ZERO) + add[j] * w
			elif target.has(j):
				target[j] = target[j] * Quaternion.IDENTITY.slerp(add[j], w)
	_flinches = keep
	# Walking legs.
	if walk_speed > 0.05 and not is_lying() and stance != "prone":
		_walk_phase += dt * walk_speed * 6.5
		var wk := clampf(walk_speed / 1.2, 0.0, 1.0)
		var ws := sin(_walk_phase)
		_add_rot(target, "hip_l", Vector3(28 * ws * wk, 0, 0))
		_add_rot(target, "hip_r", Vector3(-28 * ws * wk, 0, 0))
		_add_rot(target, "knee_l", Vector3(-40 * maxf(0.0, -sin(_walk_phase - 0.6)) * wk, 0, 0))
		_add_rot(target, "knee_r", Vector3(-40 * maxf(0.0, sin(_walk_phase - 0.6)) * wk, 0, 0))
	elif not is_lying():
		_add_rot(target, "spine", Vector3(1.5 * sin(t * 2.1), 0, 0))
	_hurt_pose(target)
	# Ease towards the target and show it.
	var ease_f := 1.0 - exp(-rate * dt)
	for j in _cur:
		if target.has(j):
			_cur[j] = (_cur[j] as Quaternion).slerp(target[j], ease_f)
		else:
			_cur[j] = (_cur[j] as Quaternion).slerp(Quaternion.IDENTITY, ease_f)
	for pk in ["hips_pos", "body_pos"]:
		_cur_pos[pk] = (_cur_pos[pk] as Vector3).lerp(target.get(pk, Vector3.ZERO), ease_f)
	_apply(dt)


func _snap_to_pose() -> void:
	var target := _quats(Poses.STANCES.get(stance, {}))
	for j in _cur:
		_cur[j] = target.get(j, Quaternion.IDENTITY)
	for k in ["hips_pos", "body_pos"]:
		_cur_pos[k] = target.get(k, Vector3.ZERO)
	_apply(0.0)


func _apply(dt: float) -> void:
	for j in _cur:
		var node: Node3D = joints[j]
		node.quaternion = _cur[j]
	joints["hips"].position = rest["hips"] + _cur_pos["hips_pos"]
	joints["body"].position = rest["body"] + _cur_pos["body_pos"]
	_update_cloth(dt)
	if dt > 0.0:
		for p in pieces:
			var now := p.global_position
			_piece_vel[p] = (now - p.last_pos) / dt
			p.last_pos = now
	else:
		for p in pieces:
			p.last_pos = p.global_position if p.is_inside_tree() else Vector3.ZERO


func _key_pose(key, stance_q: Dictionary) -> Dictionary:
	if key is String:
		return stance_q if key == "stance" else _action_from
	return _quats(key)


static func _add_rot(target: Dictionary, j: String, deg: Vector3) -> void:
	var q := Quaternion.from_euler(deg * (PI / 180.0))
	target[j] = target.get(j, Quaternion.IDENTITY) * q


## Pose (degrees) -> joint quaternions. Joints left out are straight.
static func _quats(pose: Dictionary) -> Dictionary:
	var out := {}
	for k in pose:
		var v: Vector3 = pose[k]
		if (k as String).ends_with("_pos"):
			out[k] = v
		else:
			out[k] = Quaternion.from_euler(v * (PI / 180.0))
	return out


static func _blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	var out := {}
	for k in a:
		if not b.has(k):
			if a[k] is Vector3:
				out[k] = (a[k] as Vector3).lerp(Vector3.ZERO, w)
			else:
				out[k] = (a[k] as Quaternion).slerp(Quaternion.IDENTITY, w)
	for k in b:
		var va = a.get(k, Vector3.ZERO if b[k] is Vector3 else Quaternion.IDENTITY)
		if b[k] is Vector3:
			out[k] = (va as Vector3).lerp(b[k], w)
		else:
			out[k] = (va as Quaternion).slerp(b[k], w)
	return out
