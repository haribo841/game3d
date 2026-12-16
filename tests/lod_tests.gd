extends SceneTree
## Checks for the target 3D character model, stage 1 (models and LOD):
## triangle budgets of the body, weapons, shields and armour at LOD0-LOD3
## (Dominika's tables), the three test loadouts, solids that close and stay
## under 64 triangles, armour that hides the body under it, small parts that
## come off, the LOD thresholds and limits, and the crowd's meshes.
##   godot --headless --path . --script res://tests/lod_tests.gd
## Add "-- report" to print the triangle table of every part.

var failures := 0
var checks := 0
var report := false

## The three loadouts of the spec (armour outermost first does not matter here).
const LOADOUTS := {
	"light spearman": {"weapon": "spear", "shield": "", "armor": ["leather_cap", "boots", "gambeson"],
		"tris": [668, -1, -1, -1]},
	"swordsman": {"weapon": "sword", "shield": "round_shield",
		"armor": ["helm", "leather_bracers", "boots", "mail_shirt", "gambeson"], "tris": [796, -1, -1, -1]},
	"knight (most)": {"weapon": "sword", "shield": "round_shield",
		"armor": ["great_helm", "breastplate", "vambraces", "gauntlets", "greaves", "boots", "mail_shirt", "gambeson"],
		"tris": [964, 512, 244, 100]},
}


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)


func _run() -> void:
	await process_frame
	report = OS.get_cmdline_user_args().has("report")
	var t0 := Time.get_ticks_msec()
	_test_body()
	_test_weapons()
	_test_armour()
	_test_loadouts()
	_test_pieces()
	_test_armour_covers()
	_test_small_parts()
	_test_rules()
	_test_crowd()
	print("LOD tests took %d ms, %d checks" % [Time.get_ticks_msec() - t0, checks])
	if checks < 60:
		failures += 1
		print("  FAIL  only %d checks ran (a script error stopped the rest)" % checks)
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


# ------------------------------------------------------------ helpers

func _soldier(weapon: String, shield: String, armor: Array, name := "Test", id := 1) -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var s := UnitFactory.make("swordsman", 0, rng)
	s.name = name
	s.id = id
	s.weapon = {} if weapon == "" else {"id": weapon, "material": "iron"}
	s.shield = {} if shield == "" else {"id": shield}
	var list: Array = []
	for a in armor:
		list.append({"id": a, "material": "iron"})
	list.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	s.armor = list
	return s


func _model(s: Soldier, lod: int) -> FighterModel:
	var m := FighterModel.new()
	root.add_child(m)
	m.build(s, lod)
	return m


## Finds a name whose look has the hair style wanted, and builds that soldier.
func _build_with_style(m: FighterModel, s: Soldier, lod: int, style: String) -> void:
	for k in 200:
		s.name = "Style%d" % k
		if FighterLook.make(s).get("hair_style", "") == style:
			break
	m.build(s, lod)


func _tris(p: SlicePiece) -> int:
	return p.mesh.get_faces().size() / 3 if p.mesh != null else 0


## Triangles of the body by template (eyes and ears on their own), per side.
func _body_table(m: FighterModel) -> Dictionary:
	var out := {}
	for p in m.pieces:
		if p.tag != "body":
			continue
		var key: String
		if p.sub_id.ends_with("_eye") or p.sub_id.ends_with("_ear"):
			key = p.sub_id.trim_prefix("left_").trim_prefix("right_")
		else:
			key = BodyData.part(p.part_id)["template"] if m.lod < 3 else p.part_id
		var sides := 2 if (BodyData.part(p.part_id).get("side", "") != "" or p.part_id.begins_with("left_") \
				or p.part_id.begins_with("right_") or key in ["eye", "ear"]) else 1
		out[key] = float(out.get(key, 0)) + float(_tris(p)) / sides
	return out


# ------------------------------------------------------------ body

func _test_body() -> void:
	print("Body, LOD0 to LOD3 (Dominika's table: 568 / 288 / 192 / 72)")
	for style in ["", "long", "beard"]:
		for lod in 4:
			if style != "" and lod > 0:
				continue
			var s := _soldier("", "", [], "Body", 3)
			var m := FighterModel.new()
			root.add_child(m)
			_build_with_style(m, s, lod, style)
			var total := m.triangles("body")
			check(total == BodyModels.BODY_TOTAL[lod], "LOD%d body (%s) = %d triangles (table %d)"
					% [lod, {"": "short hair", "long": "long hair", "beard": "beard"}[style], total, BodyModels.BODY_TOTAL[lod]])
			if lod <= 2 and style == "":
				var table := _body_table(m)
				var bad := []
				for part in BodyModels.BUDGET[lod]:
					if int(round(float(table.get(part, 0)))) != int(BodyModels.BUDGET[lod][part]):
						bad.append("%s %s/%d" % [part, table.get(part, 0), BodyModels.BUDGET[lod][part]])
				check(bad.is_empty(), "LOD%d every part matches the table %s" % [lod, "" if bad.is_empty() else str(bad)])
				if report:
					print("        ", table)
			if lod == 0:
				var hand := 0
				var fingers := 0
				for p in m.pieces:
					if p.part_id == "right_hand" and p.tag == "body":
						hand += _tris(p)
						if p.sub_id.contains("finger") or p.sub_id.contains("thumb"):
							fingers += 1
				if style == "":
					check(hand == 60 and fingers == 5, "LOD0 hand: palm, thumb and 4 fingers = %d triangles, %d small solids" % [hand, fingers])
			m.free()


# ------------------------------------------------------------ weapons

func _test_weapons() -> void:
	print("Weapons and shields, LOD0 to LOD3")
	for id in WeaponModels.BUDGET:
		var got := []
		var ok := true
		var closed := true
		for lod in 4:
			var parts: Array = WeaponModels.build_shield(id, lod) if ArmorData.SHIELDS.has(id) else WeaponModels.build(id, lod)
			var n := 0
			for e in parts:
				var piece: ConvexPiece = e[0]
				n += piece.build_mesh().get_faces().size() / 3
				closed = closed and piece.is_watertight()
			got.append(n)
			ok = ok and n == WeaponModels.BUDGET[id][lod]
		check(ok and closed, "%s %s (table %s)%s" % [id, got, WeaponModels.BUDGET[id], "" if closed else " NOT CLOSED"])
	# The sword's parts: blade 24, guard 12, grip 16, pommel 8.
	var sword: Array = WeaponModels.build("sword", 0)
	var per := []
	for e in sword:
		per.append((e[0] as ConvexPiece).build_mesh().get_faces().size() / 3)
	per.sort()
	check(per == [8, 12, 16, 24], "sword LOD0 = pommel 8, guard 12, grip 16, blade 24 %s" % [per])
	var shield: Array = WeaponModels.build_shield("round_shield", 0)
	var board := (shield[0][0] as ConvexPiece).build_mesh().get_faces().size() / 3
	check(board == 44, "round shield LOD0 board with rim = 44 (boss and mounts 20): %d" % board)
	for id in WeaponData.WEAPONS:
		check(WeaponModels.BUDGET.has(id), "weapon %s has a model" % id)


# ------------------------------------------------------------ armour

func _test_armour() -> void:
	print("Armour solids (per piece, both sides of a pair counted)")
	var full := [0, 0]
	for id in ArmorData.ARMOR:
		if not ArmourModels.has_geometry(id):
			check(ArmourModels.triangles(id, 0) == 0, "%s is only texture (0 triangles)" % id)
			continue
		var pair := 2 if id in ["leather_bracers", "vambraces", "gauntlets", "greaves", "boots", "high_boots"] else 1
		var want: Array = ArmourModels.BUDGET[id]
		var got := [ArmourModels.triangles(id, 0), ArmourModels.triangles(id, 1), ArmourModels.triangles(id, 2), ArmourModels.triangles(id, 3)]
		check(got == [want[0] * pair, want[1] * pair, 0, 0], "%s %s (table %d/%d per piece x%d, 0 at LOD2/3)" % [id, got, want[0], want[1], pair])
	for id in ["great_helm", "breastplate", "vambraces", "gauntlets", "greaves", "boots"]:
		full[0] += ArmourModels.triangles(id, 0)
		full[1] += ArmourModels.triangles(id, 1)
	check(full == [272, 144], "most armour = %d / %d (table 272 / 144)" % full)


# ------------------------------------------------------------ loadouts

func _test_loadouts() -> void:
	print("Test loadouts, whole soldier")
	var best := [0, 0, 0, 0]
	for name in LOADOUTS:
		var lo: Dictionary = LOADOUTS[name]
		var got := []
		for lod in 4:
			var s := _soldier(lo["weapon"], lo["shield"], lo["armor"], "Load", 5)
			var m := _model(s, lod)
			var n := m.triangles()
			got.append(n)
			best[lod] = maxi(best[lod], n)
			var want: int = lo["tris"][lod]
			if want > 0:
				check(n == want, "%s LOD%d = %d triangles (table %d)" % [name, lod, n, want])
			if report:
				print("        %s LOD%d body %d armour %d weapon %d shield %d" % [name, lod, m.triangles("body"),
						m.triangles("armor"), m.triangles("weapon"), m.triangles("shield")])
			m.free()
		print("        %s: %s" % [name, got])
	check(best == [964, 512, 244, 100], "most per level %s (table 964 / 512 / 244 / 100)" % [best])


# ------------------------------------------------------------ solids

func _test_pieces() -> void:
	print("Every solid closes and has at most 64 triangles")
	for name in LOADOUTS:
		var lo: Dictionary = LOADOUTS[name]
		for lod in 4:
			var m := _model(_soldier(lo["weapon"], lo["shield"], lo["armor"], "Solid", 9), lod)
			var open := []
			var big := []
			for p in m.pieces:
				if not p.data.is_watertight():
					open.append("%s/%s" % [p.part_id, p.sub_id])
				if _tris(p) > 64:
					big.append("%s/%s %d" % [p.part_id, p.sub_id, _tris(p)])
			check(open.is_empty() and big.is_empty(), "%s LOD%d: %d solids%s%s" % [name, lod, m.pieces.size(),
					"" if open.is_empty() else " open " + str(open), "" if big.is_empty() else " too big " + str(big)])
			m.free()


## The body inside the armour solid on the same part, over the height the
## armour covers: corners, and cross-sections at five heights (both hang on
## the same joint, so they are in the same space). Fingers and the thumb are
## left out (they show the gauntlet's tile), hair and beards too.
func _test_armour_covers() -> void:
	print("Armour hides the body under it")
	var all := ["great_helm", "breastplate", "vambraces", "gauntlets", "greaves", "boots", "helm", "leather_cap", "leather_bracers", "high_boots"]
	for aid in all:
		for lod in 2:
			var s := _soldier("", "", [aid], "Cover", 11)
			var m := _model(s, lod)
			var worst := 0.0
			var tested := 0
			# The main shell of each part (a helm's nose guard is not a shell).
			var shells := {}
			for a in m.pieces:
				if a.tag == "armor" and a.gear_id == aid:
					if not shells.has(a.part_id) or a.data.volume() > shells[a.part_id].data.volume():
						shells[a.part_id] = a
			for a in shells.values():
				var box: AABB = a.data.aabb()
				var lo := box.position.y + 0.003
				var hi := box.end.y - 0.003
				for b in m.pieces:
					if b.tag != "body" or b.part_id != a.part_id:
						continue
					if b.sub_id in ["hair", "beard", "thumb"] or b.sub_id.contains("finger") or b.sub_id.ends_with("thumb"):
						continue
					var pts := b.data.points()
					var probe := PackedVector3Array()
					for v in pts:
						if v.y > lo and v.y < hi:
							probe.append(v)
					for k in 5:
						var y := lerpf(lo, hi, (k + 0.5) / 5.0)
						for q in ArmourModels._section(pts, y):
							probe.append(Vector3(q.x, y, q.y))
					for v in probe:
						tested += 1
						for f in a.data.faces:
							worst = maxf(worst, (v - f.p[0]).dot(f.n))
			check(tested > 0 and worst <= 0.002, "%s LOD%d: %d body points, worst %.1f mm outside" % [aid, lod, tested, worst * 1000.0])
			m.free()


# ------------------------------------------------------------ small parts

func _test_small_parts() -> void:
	print("Small parts (fingers, eyes, ears, nose, jaw) are their own solids")
	var s := _soldier("sword", "", [], "Small", 13)
	var m := _model(s, 0)
	var subs := {}
	for p in m.pieces:
		if p.sub_id != "":
			subs[p.sub_id] = true
	var an := Anatomy.of("human")
	for sub in ["right_finger_index", "left_finger_little", "right_thumb", "left_eye", "right_ear", "nose", "jaw"]:
		check(subs.has(sub) and an.parts.has(sub), "solid for %s (a part of the body model)" % sub)
	var before := m.triangles("body")
	var count := m.pieces.size()
	check(m.lose_small("right_finger_index", null), "a lost finger comes off")
	check(m.pieces.size() == count - 1 and m.triangles("body") == before - 8,
			"the hand has one solid less (%d -> %d triangles)" % [before, m.triangles("body")])
	check(not m.lose_small("right_finger_index", null), "it cannot come off twice")
	m.free()
	# A model made for someone who lost an ear and a thumb before.
	var s2 := _soldier("sword", "", [], "Scarred", 14)
	s2.body.lose_part("left_ear", -1, "tissue", "cut off")
	s2.body.lose_part("right_thumb", -1, "tissue", "cut off")
	var m2 := _model(s2, 0)
	m2.remove_lost_small(s2.body)
	var left := []
	for p in m2.pieces:
		if p.sub_id in ["left_ear", "right_thumb"] and not p.is_queued_for_deletion():
			left.append(p.sub_id)
	check(left.is_empty(), "a new model leaves out parts lost earlier %s" % [left])
	m2.free()
	var m1 := _model(_soldier("sword", "", [], "Far", 15), 1)
	check(not m1.lose_small("right_finger_index", null), "LOD1 has no finger solids (the rules still keep the loss)")
	m1.free()


# ------------------------------------------------------------ thresholds

func _test_rules() -> void:
	print("LOD thresholds (standing figure, px on a 720 px screen)")
	var d0 := LodRules.STANDING_HEIGHT * 720.0 / (2.0 * tan(deg_to_rad(55.0) * 0.5) * 160.0)
	check(absf(LodRules.pixels(1.78, d0, 55.0) - 160.0) < 0.01, "160 px at %.1f m with the battle camera" % d0)
	var cases := [[170, 1, 0], [150, 0, 0], [150, 1, 1], [130, 0, 1], [75, 1, 1], [75, 2, 2], [70, 0, 1],
			[60, 1, 2], [25, 2, 2], [25, 3, 3], [20, 2, 3], [5, 0, 3]]
	var bad := []
	for c in cases:
		var got := LodRules.level_for(float(c[0]), int(c[1]))
		if got != int(c[2]):
			bad.append("%d px from LOD%d -> LOD%d (want %d)" % [c[0], c[1], got, c[2]])
	check(bad.is_empty(), "coming closer and going away use different thresholds %s" % ["" if bad.is_empty() else str(bad)])
	# 20 soldiers close enough for LOD0; the watched one is the smallest.
	var wants: Array = []
	for i in 20:
		wants.append([i, 0, 300.0 - i * 5.0, i == 19])
	for i in 70:
		wants.append([100 + i, 1, 100.0 - i * 0.1, false])
	var got := LodRules.assign(wants)
	var count := [0, 0, 0, 0]
	for i in got:
		count[got[i]] += 1
	check(count[0] == 16 and got[19] == 0 and got[18] == 1, "at most 16 at LOD0, the watched soldier first %s" % [count])
	check(count[1] == 64 and count[2] == 10, "at most 64 at LOD1, the rest go to LOD2 %s" % [count])


# ------------------------------------------------------------ crowd

func _test_crowd() -> void:
	print("Crowd meshes (LOD1, LOD2, LOD3)")
	for f in CrowdMesh.FAMILIES.size():
		var got := []
		for lod in [1, 2, 3]:
			var fam := CrowdMesh.family(f, lod)
			var n: int = (fam["body"] as ArrayMesh).get_faces().size() / 3
			got.append(n)
		check(got == [288, 192, 72], "family %d body %s (table 288 / 192 / 72)" % [f, got])
	var fam1 := CrowdMesh.family(0, 1)
	var bad := []
	for id in fam1["armour"]:
		var n: int = (fam1["armour"][id] as ArrayMesh).get_faces().size() / 3
		if n != ArmourModels.triangles(id, 1):
			bad.append("%s %d" % [id, n])
	check(fam1["armour"].size() == ArmourModels.BUDGET.size() and bad.is_empty(), "LOD1 armour meshes %s" % [bad])
	for lod in [1, 2, 3]:
		var fam := CrowdMesh.family(0, lod)
		var wb := []
		for id in fam["weapons"]:
			var n: int = (fam["weapons"][id] as ArrayMesh).get_faces().size() / 3
			if n != WeaponModels.BUDGET[id][lod]:
				wb.append("%s %d" % [id, n])
		for id in fam["shields"]:
			var n: int = (fam["shields"][id] as ArrayMesh).get_faces().size() / 3
			if n != WeaponModels.BUDGET[id][lod]:
				wb.append("%s %d" % [id, n])
		check(wb.is_empty(), "LOD%d crowd weapons and shields match the table %s" % [lod, wb])
