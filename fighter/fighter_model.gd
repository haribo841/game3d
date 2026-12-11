class_name FighterModel
extends Node3D
## A low-poly fighter: convex body pieces hung on a simple skeleton of
## joints. Every piece can be cut at any angle (SliceWorld does the cutting).
## Poses are animated in code (see Poses).
##
## Faces -Z. Body part names are the same as in BodyData ("left_upper_arm").

const SHADER := preload("res://fighter/fighter.gdshader")
const ALBEDO := preload("res://art/textures/fighter_albedo.png")
const MASK := preload("res://art/textures/fighter_mask.png")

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
var _piece_vel := {}        # SlicePiece -> Vector3
var slicer: SliceWorld = null   # set by the scene; dummies use it to topple over
var _start_volume := 0.0
var _topple_at := -1.0


## Builds the fighter for a soldier (gear, colours and build come from him).
func build(s: Soldier) -> void:
	look = FighterLook.make(s)
	side = s.side
	weapon_id = look["weapon"]
	two_handed_weapon = weapon_id != "" and WeaponData.WEAPONS[weapon_id]["two_handed"]
	_bulk = look["bulk"]
	_height = look["height"]
	_make_materials()
	_make_skeleton()
	_make_body()
	_make_gear()
	stance = Poses.guard_for(weapon_id, two_handed_weapon)
	_start_volume = _volume(pieces)
	_snap_to_pose()


func _sc(v: Vector3) -> Vector3:
	return Vector3(v.x * _bulk, v.y * _height, v.z * _bulk)


func _make_materials() -> void:
	body_material = _material(look["tints"])
	var gear_tints: Dictionary = look["tints"].duplicate()
	gear_tints["metal"] = FighterLook.METAL.get(look["weapon_metal"], FighterLook.METAL["iron"])
	gear_material = _material(gear_tints)


static func _material(tints: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", ALBEDO)
	m.set_shader_parameter("mask_tex", MASK)
	for g in tints:
		m.set_shader_parameter("tint_" + g, tints[g])
	return m


func _make_skeleton() -> void:
	for j in JOINTS:
		var node := Node3D.new()
		node.name = j[0]
		var parent: Node3D = self if j[1] == "" else joints[j[1]]
		parent.add_child(node)
		node.position = _sc(j[2])
		joints[j[0]] = node
		rest[j[0]] = node.position
		_cur[j[0]] = Quaternion.IDENTITY


func _make_body() -> void:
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
			var bh: Vector2 = spec["bottom"] * _bulk
			var th: Vector2 = spec["top"] * _bulk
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
	# Tie neighbours together.
	for pid in made:
		var tmpl: String = BodyData.part(pid)["template"]
		var spec: Dictionary = PARTS[tmpl]
		if not spec.has("link_to"):
			continue
		var other_tmpl: String = spec["link_to"]
		var other_id := other_tmpl
		if not made.has(other_id):
			other_id = pid.get_slice("_", 0) + "_" + other_tmpl
		var link_local: Vector3 = _sc(spec["link"])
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
	var hand := _attached("right_hand")
	if weapon_id != "" and hand != null:
		var grip := Node3D.new()
		grip.name = "grip"
		joints["wrist_r"].add_child(grip)
		grip.position = Vector3(0, -0.05 * _height, 0)
		joints["grip"] = grip
		var made: Array[SlicePiece] = []
		for entry in WeaponModels.build(weapon_id):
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
		mount.position = Vector3(-0.064 * _bulk, -0.13 * _height, 0)
		joints["shield"] = mount
		for entry in WeaponModels.build_shield(shield_id):
			var piece := _add_piece(entry[0], mount, "", "shield", body_material)
			_link(piece, entry[1], arm_l)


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
## part was cut), or null.
func _attached(part_id: String) -> SlicePiece:
	var best: SlicePiece = null
	var best_v := -1.0
	for p in pieces:
		if p.part_id == part_id:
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


## Cuts a body part off, the way the dice said: `cut` = {"angle_deg", "position"}
## from the combat rules, attack_dir = direction of the blow.
func sever(part_id: String, cut: Dictionary, attack_dir: Vector3, world: SliceWorld) -> bool:
	var piece := _attached(part_id)
	if piece == null:
		return false
	var tmpl: String = BodyData.part(part_id)["template"]
	var axis: Array = PARTS[tmpl]["axis"]
	var a := _sc(axis[0])
	var b := _sc(axis[1])
	var pos := clampf(float(cut.get("position", 0.5)), 0.12, 0.88)
	var p_world := piece.to_global(a.lerp(b, pos))
	var dir := (piece.global_basis * (b - a)).normalized()
	var flat := attack_dir - dir * attack_dir.dot(dir)
	if flat.length() < 0.05:
		flat = piece.global_basis.x
	var turn_axis := dir.cross(flat.normalized()).normalized()
	var n := dir.rotated(turn_axis, deg_to_rad(float(cut.get("angle_deg", 0.0))))
	var parent: String = BodyData.part(part_id)["parent"]
	keep_hint = parent if parent != "" else "upper_body"
	if tmpl == "lower_body":
		keep_hint = "left_foot" if has_part("left_foot") else "right_foot"
	var made := world.cut(Plane(n, n.dot(p_world)), [piece], 1.4)
	keep_hint = ""
	return made > 0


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
