class_name CrowdMesh
extends RefCounted
## Builds the shared low-detail meshes that draw a whole army in a few draw
## calls (army/crowd.gdshader, army/crowd_renderer.gd).
##
## Every soldier far from the camera uses the SAME body mesh. What makes them
## look different is a row of numbers per soldier in a small texture (the
## "look texture"): which atlas tile goes on each side of each body part (from
## his armour), his colours, his build. The body mesh does not store real
## texture coordinates; each face stores a "slot" (body part + side), and the
## shader looks up that soldier's tile for the slot.
##
## The body is built from the very same parts as the detailed FighterModel,
## frozen in a guard pose. There are three guard poses ("families"): one-handed
## weapons, two-handed weapons and spears. Arms and legs can still swing in the
## shader (rigidly, from the shoulder and the hip), which is plenty from afar.
##
## Per vertex, UV2 holds (x) the bit that hides it when that part is gone and
## (y) which limb it swings with.

const FAMILIES := ["guard", "guard_two", "guard_spear"]
const TEMPLATES := ["head", "neck", "upper_body", "lower_body", "upper_arm", "lower_arm",
		"hand", "upper_leg", "lower_leg", "foot"]
const FACES := ["front", "back", "right", "left", "top", "bottom"]
const SLOTS := 60                   # TEMPLATES x FACES
const TINT0 := 60                   # look texture: texels 60..66 = tints of groups 1..7
const WEAPON_METAL := 67            # texel 67 = the weapon's metal
const LOOK_WIDTH := 68
const WEAPON_BIT := 16              # body parts use bits 0..15 (BodyData.parts() order)
const SHIELD_BIT := 17
const GROUP_NONE := 0
const GROUP_ARM_R := 1
const GROUP_ARM_L := 2
const GROUP_LEG_R := 3
const GROUP_LEG_L := 4
const GROUP_CLOAK := 5              # a cloak's lower panel (turns on its own joint)

static var _cache := {}
static var _part_ids: Array = []


## Which guard pose a weapon is held in.
static func family_of(weapon_id: String) -> int:
	if weapon_id in ["spear", "pitchfork"]:
		return 2
	if weapon_id != "" and WeaponData.WEAPONS[weapon_id]["two_handed"]:
		return 1
	return 0


static func slot_of(template: String, face: String) -> int:
	return TEMPLATES.find(template) * FACES.size() + FACES.find(face)


## The hide bit of a body part (its place in BodyData's list of parts).
static func part_bit(part_id: String) -> int:
	if _part_ids.is_empty():
		_part_ids = BodyData.parts().keys()
	return _part_ids.find(part_id)


## Every mesh of one family at one level of detail (1, 2 or 3), built once
## and kept: {"body": ArrayMesh, "weapons": {id: ArrayMesh},
## "shields": {id: ArrayMesh}, "armour": {id: ArrayMesh} (LOD1 only),
## "pivots": {...}, "debris": {part id: ArrayMesh} (LOD2 only)}.
## A debris mesh is a severed part with everything below it, in the space of
## that part's joint.
static func family(f: int, lod := 2) -> Dictionary:
	var key := f * 10 + lod
	if _cache.has(key):
		return _cache[key]
	var fm := FighterModel.new()
	fm.look = {"tiles": _slot_tiles(), "tints": {}, "weapon": "", "shield": "",
			"weapon_metal": "iron", "bulk": 1.0, "height": 1.0, "beard": false}
	for g in AtlasLayout.GROUPS:
		fm.look["tints"][g] = Color.WHITE
	fm.lod = lod
	fm._bulk = 1.0
	fm._height = 1.0
	fm._make_materials()
	fm._make_skeleton()
	fm.stance = FAMILIES[f]
	fm._snap_to_pose()
	if lod >= 3:
		fm._make_far_body()
	else:
		fm._make_body()
	fm._snap_to_pose()
	var groups := {}
	for pid in BodyData.parts():
		groups[pid] = GROUP_NONE
		if pid.begins_with("right_") and _is_arm(pid):
			groups[pid] = GROUP_ARM_R
		elif pid.begins_with("left_") and _is_arm(pid):
			groups[pid] = GROUP_ARM_R if f == 1 else GROUP_ARM_L
		elif pid.begins_with("right_"):
			groups[pid] = GROUP_LEG_R
		elif pid.begins_with("left_"):
			groups[pid] = GROUP_LEG_L
	var body := MeshBuilder.new()
	var debris := {}
	for p in fm.pieces:
		var xf := fm._to_root(p)
		body.add(p.data, xf, part_bit(p.part_id), groups[p.part_id])
	# Severed parts lying on the ground: the part and everything below it.
	if lod == 2:
		for pid in BodyData.parts():
			if not BodyData.part(pid).get("severable", false):
				continue
			var keep := [pid]
			keep.append_array(BodyData.descendants(pid))
			var mb := MeshBuilder.new()
			var root_xf := fm._to_root(fm._attached(pid)).affine_inverse()
			for p in fm.pieces:
				if p.part_id in keep:
					mb.add(p.data, root_xf * fm._to_root(p), part_bit(p.part_id), GROUP_NONE)
			debris[pid] = mb.commit()
	# Armour solids (LOD1): one mesh per kind of armour. Helmets take the
	# soldier's head tiles, which show his helmet.
	var armour := {}
	if lod <= 1:
		for aid in ArmorData.ARMOR:
			if not ArmourModels.has_geometry(aid):
				continue
			var made := fm.add_armour(aid)
			var mb := MeshBuilder.new()
			var cloak: Node3D = fm._cloth["cloak"]["node"] if fm._cloth.has("cloak") else null
			for p in made:
				var g: int = GROUP_CLOAK if cloak != null and p.get_parent() == cloak else groups[p.part_id]
				mb.add(p.data, fm._to_root(p), part_bit(p.part_id), g)
				p.unlink_all()
				fm.remove_piece(p)
				p.free()
			armour[aid] = mb.commit()
	var grip := fm._to_root(fm.joints["wrist_r"]) * Transform3D(Basis(), Vector3(0, -0.05, 0))
	var weapons := {}
	for wid in WeaponData.WEAPONS:
		if family_of(wid) != f:
			continue
		var mb := MeshBuilder.new()
		for entry in WeaponModels.build(wid, lod):
			mb.add(entry[0], grip, WEAPON_BIT, GROUP_ARM_R)
		weapons[wid] = mb.commit()
	var shields := {}
	if f != 1:
		var mount := fm._to_root(fm.joints["elbow_l"]) * Transform3D(Basis(), Vector3(-0.064, -0.13, 0))
		for sid in ArmorData.SHIELDS:
			var mb := MeshBuilder.new()
			for entry in WeaponModels.build_shield(sid, lod):
				mb.add(entry[0], mount, SHIELD_BIT, GROUP_ARM_L)
			shields[sid] = mb.commit()
	var sh_r := fm._to_root(fm.joints["shoulder_r"]).origin
	var sh_l := fm._to_root(fm.joints["shoulder_l"]).origin
	var pivots := {
		"arm_r": sh_r if f != 1 else (sh_r + sh_l) * 0.5,
		"arm_l": sh_l if f != 1 else (sh_r + sh_l) * 0.5,
		"arm_axis": (sh_r - sh_l).normalized(),
		"leg_r": fm._to_root(fm.joints["hip_r"]).origin,
		"leg_l": fm._to_root(fm.joints["hip_l"]).origin,
		"weapon_tip": grip.origin,
		# Where a cloak's lower panel hangs from (LOD1 only; a guess elsewhere).
		"cloak": fm._to_root(fm._cloth["cloak"]["node"]).origin if fm._cloth.has("cloak") else Vector3(0, 1.1, 0.13),
	}
	var out := {"body": body.commit(), "weapons": weapons, "shields": shields, "armour": armour,
			"pivots": pivots, "debris": debris}
	fm.free()
	_cache[key] = out
	return out


static func _is_arm(pid: String) -> bool:
	return pid.contains("arm") or pid.contains("hand")


## Tiles that are placeholders: every face of every part gets its own slot.
## The left side of the head is mirrored, as in FighterLook.
static func _slot_tiles() -> Dictionary:
	var out := {}
	for t in TEMPLATES:
		var faces := {}
		for f in FACES:
			var name := "@%d" % slot_of(t, f)
			faces[f] = [name, true] if (t == "head" and f == "left") else name
		out[t] = faces
	return out


## One soldier's row of the look texture: LOOK_WIDTH texels of 4 floats.
## Tile rectangles are in atlas pixels; colours are linear (the shader does
## not convert them).
static func look_row(look: Dictionary) -> PackedFloat32Array:
	var row := PackedFloat32Array()
	row.resize(LOOK_WIDTH * 4)
	var tiles: Dictionary = look["tiles"]
	for t in TEMPLATES:
		var spec: Dictionary = tiles[t]
		for f in FACES:
			var v = spec.get(f, spec.get("all", "skin"))
			var name: String = v[0] if v is Array else v
			var r: Rect2i = AtlasLayout.TILES.get(name, AtlasLayout.TILES["skin"])
			var k := slot_of(t, f) * 4
			row[k] = r.position.x + 0.5
			row[k + 1] = r.position.y + 0.5
			row[k + 2] = r.size.x - 1.0
			row[k + 3] = r.size.y - 1.0
	var tints: Dictionary = look["tints"]
	for g in range(1, AtlasLayout.GROUPS.size()):
		var c: Color = tints.get(AtlasLayout.GROUPS[g], Color.WHITE)
		c = c.srgb_to_linear()
		var k := (TINT0 + g - 1) * 4
		row[k] = c.r
		row[k + 1] = c.g
		row[k + 2] = c.b
		row[k + 3] = 1.0
	var wm: Color = FighterLook.METAL.get(look["weapon_metal"], FighterLook.METAL["iron"])
	wm = wm.srgb_to_linear()
	row[WEAPON_METAL * 4] = wm.r
	row[WEAPON_METAL * 4 + 1] = wm.g
	row[WEAPON_METAL * 4 + 2] = wm.b
	row[WEAPON_METAL * 4 + 3] = 1.0
	return row


## Collects convex pieces into one mesh with the crowd's extra vertex data.
class MeshBuilder:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()

	func add(data: ConvexPiece, xf: Transform3D, bit: int, group: int) -> void:
		var m := data.build_mesh()
		if m.get_surface_count() == 0:
			return
		var arr := m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var u: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var nb := xf.basis.inverse().transposed()
		for i in v.size():
			verts.append(xf * v[i])
			norms.append((nb * n[i]).normalized())
			uvs.append(u[i])
			uv2s.append(Vector2(bit, group))

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if verts.is_empty():
			return mesh
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
