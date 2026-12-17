extends SceneTree
## Checks the hanging cloth (the second batch from Dwarf Fortress's clothing
## chart: cloak, cape, robe, dress, toga, three skirts): numbers, slots, looks
## and atlas tiles; layers; triangles per piece and for the heaviest soldier;
## a skirt under a longer one is left out (close up and in the crowd); the
## skirt's bell follows the knees; a cloak stays behind the legs and hems
## while walking, swinging, blocking and sitting; looks far away and close up.
##   godot --headless --path . --script res://tests/cloth_tests.gd

var failures := 0
var checks := 0

const NEW := ["cloak", "cape", "robe", "dress", "toga", "short_skirt", "skirt", "long_skirt"]
const BELLS := ["short_skirt", "skirt", "long_skirt", "robe", "dress", "toga"]
## The most armour without cloth (lod_tests), and the cloth slots on top of it.
const PLATE := ["great_helm", "breastplate", "vambraces", "gauntlets", "greaves", "boots", "mail_shirt", "gambeson"]
## Most triangles of one soldier, LOD0-3, with hanging cloth (the spec's table
## without cloth is 964 / 512 / 244 / 100; Dominika raised it for cloth on
## 16 December).
const MOST_WITH_CLOTH := [1116, 616, 244, 100]


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


func _run() -> void:
	await process_frame
	_test_data()
	_test_layers()
	_test_triangles()
	_test_most()
	_test_covered()
	await _test_motion()
	_test_looks()
	_test_crowd()
	print("CLOTH TESTS: %d checks, %d failures" % [checks, failures])
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _test_data() -> void:
	print("Every piece is complete")
	for id in NEW:
		check(ArmorData.ARMOR.has(id) and ArmorData.ARMOR[id].get("material", "") == "cloth", "%s is cloth in ArmorData" % id)
		check(ArmourModels.has_geometry(id) and ArmourModels.is_cloth(id), "%s has hanging solids" % id)
		check(Designs.slot_of(id) != "", "%s has a slot in the Armoury (%s)" % [id, Designs.slot_of(id)])
		check(FighterLook.LOOKS.has(id), "%s has a look" % id)
		var tile: String = ArmourModels.CLOTH_TILE.get(id, "")
		check(AtlasLayout.TILES.has(tile), "%s: its cloth tile %s is on the atlas" % [id, tile])
	for t in ["drape", "drape_skirt", "toga_drape", "lining", "toga_front"]:
		check(AtlasLayout.TILES.has(t), "atlas field %s" % t)
	for id in ["cloak", "cape"]:
		var roles: Array = (GearParts.ARMOUR[id]["parts"] as Dictionary).values().map(func(p): return p.get("role", ""))
		check("strap" in roles, "a %s hangs from a clasp that can tear off %s" % [id, roles])
	check(Designs.slot_of("cloak") == Designs.slot_of("cape"), "cloak and cape share a slot")
	check(Designs.slot_of("skirt") == Designs.slot_of("long_skirt"), "the three skirts share a slot")
	check(Designs.slot_of("dress") == Designs.slot_of("tunic"), "a dress takes the tunic's place")
	check(Designs.slot_of("robe") == Designs.slot_of("coat") and Designs.slot_of("toga") == Designs.slot_of("coat"),
			"a robe or toga takes the coat's place")
	# Light: they stop little.
	for id in NEW:
		check(float(ArmorData.ARMOR[id]["cut"]) <= 2.5, "%s stops little (cut %.1f)" % [id, ArmorData.ARMOR[id]["cut"]])


func _test_layers() -> void:
	print("Layers: what is worn over what")
	var L := func(id: String) -> float: return float(ArmorData.ARMOR[id]["layer"])
	for pair in [["cloak", "breastplate"], ["cape", "breastplate"], ["cloak", "great_helm"], ["robe", "tunic"],
			["toga", "tunic"], ["skirt", "tunic"], ["skirt", "dress"], ["long_skirt", "trousers"], ["coat", "skirt"],
			["robe", "skirt"], ["mail_shirt", "robe"], ["gambeson", "toga"]]:
		check(L.call(pair[0]) > L.call(pair[1]), "%s is worn over %s" % pair)
	var s := _soldier(["dress", "cloak", "breastplate", "short_skirt"])
	var order: Array = s.armor.map(func(p): return p["id"])
	check(order == ["cloak", "breastplate", "short_skirt", "dress"], "a soldier's list is outermost first %s" % [order])


func _test_triangles() -> void:
	print("Triangles (spec: at most 64 a solid, every solid closed)")
	for id in NEW:
		var want: Array = ArmourModels.BUDGET[id]
		var got := []
		var open := []
		var big := []
		for lod in 4:
			var m := _model(_soldier([id]), lod)
			got.append(m.triangles("armor"))
			for p in m.pieces:
				if p.tag != "armor":
					continue
				if not p.data.is_watertight():
					open.append(lod)
				if p.mesh.get_faces().size() / 3 > 64:
					big.append(lod)
			m.free()
		check(got == [want[0], want[1], 0, 0] and open.is_empty() and big.is_empty(),
				"%s %s (table %d / %d, nothing at LOD2/3)%s%s" % [id, got, want[0], want[1],
				"" if open.is_empty() else " OPEN at LOD " + str(open), "" if big.is_empty() else " TOO BIG at LOD " + str(big)])


## The heaviest soldier: the most armour, then every way of filling the four
## slots with cloth (a slot can be empty).
func _test_most() -> void:
	print("The most triangles one soldier can have")
	var slots := [["", "tunic", "dress"], ["", "coat", "robe", "toga"], ["", "cape", "cloak"],
			["", "short_skirt", "skirt", "long_skirt"]]
	var best := [0, 0, 0, 0]
	var best_kit := []
	var combos := [[]]
	for options in slots:
		var next := []
		for c in combos:
			for o in options:
				next.append(c + ([o] if o != "" else []))
		combos = next
	for c in combos:
		var got := []
		for lod in 2:
			var m := _model(_soldier(PLATE + c, "sword", "round_shield"), lod)
			got.append(m.triangles())
			m.free()
		if got[0] > best[0]:
			best_kit = c
		best[0] = maxi(best[0], got[0])
		best[1] = maxi(best[1], got[1])
	for lod in [2, 3]:
		var m := _model(_soldier(PLATE + ["cloak", "dress", "short_skirt"], "sword", "round_shield"), lod)
		best[lod] = m.triangles()
		m.free()
	print("        %d kits; heaviest %s" % [combos.size(), best_kit])
	check(best == MOST_WITH_CLOTH, "most per level with cloth %s (%s)" % [best, MOST_WITH_CLOTH])
	var cloth := [best[0] - 964, best[1] - 512]
	check(cloth[0] <= 152 and cloth[1] <= 104, "cloth adds at most %d / %d" % cloth)


func _test_covered() -> void:
	print("A skirt under a longer one is left out")
	var m := _model(_soldier(["dress", "long_skirt"]), 0)
	check(_count(m, "dress") == 0 and _count(m, "long_skirt") == 2, "a dress under a long skirt: only the skirt's bells")
	m.free()
	m = _model(_soldier(["dress", "short_skirt"]), 0)
	check(_count(m, "dress") == 2 and _count(m, "short_skirt") == 1, "a short skirt over a dress: the dress shows below it")
	m.free()
	m = _model(_soldier(["dress", "skirt"]), 0)
	check(_count(m, "dress") == 1 and _count(m, "skirt") == 1, "a skirt over a dress: only the dress's hem below the knee")
	m.free()
	# The crowd leaves out the same whole pieces as close up.
	for outer in BELLS:
		for inner in BELLS:
			if outer == inner or float(ArmorData.ARMOR[outer]["layer"]) < float(ArmorData.ARMOR[inner]["layer"]):
				continue
			var s := _soldier([outer, inner])
			var ids: Array = s.armor.map(func(p): return p["id"])
			var gone := []
			for lod in 2:
				m = _model(s, lod)
				for id in ids:
					if _count(m, id) == 0 and not id in gone:
						gone.append(id)
				m.free()
			var far := ArmourModels.covered_cloth(ids)
			check(far == gone, "%s: close up %s left out, far away %s" % [ids, gone, far])


func _test_motion() -> void:
	print("Hanging cloth moves with the body")
	var kits := {
		"cloak": ["tunic", "trousers", "cloak"],
		"cloak + long skirt": ["breastplate", "greaves", "long_skirt", "cloak"],
		"cloak + robe": ["robe", "cloak"],
		"cloak + skirt": ["tunic", "skirt", "cloak"],
	}
	for name in kits:
		var m := _model(_soldier(kits[name], "sword", ""), 0)
		await process_frame
		var worst := INF
		var hem_worst := INF
		var most_theta := 0.0
		var steps := 0
		for phase in ["walk", "slash", "chop", "thrust", "block", "dodge_l", "prone"]:
			m.set_stance("guard")
			m.walk_speed = 0.0
			var t0 := steps * 0.03
			match phase:
				"walk":
					m.walk_speed = 1.4
				"slash", "chop", "thrust":
					m.attack(phase, t0 + 0.5)
				"block", "dodge_l":
					m.defend(phase, t0 + 0.3)
				"prone":
					m.set_stance("prone")
			for k in 40:
				m.update(steps * 0.03, 0.03)
				steps += 1
				var c: Dictionary = m._cloth["cloak"]
				most_theta = maxf(most_theta, float(c["theta"]))
				var gap := _cloak_gap(m)
				worst = minf(worst, gap[0])
				hem_worst = minf(hem_worst, gap[1])
			if phase == "prone":
				var bottom := m._to_root(m._cloth["cloak"]["node"]) * Vector3(0, -FighterModel.CLOAK_LEN * m._height, 0)
				check(bottom.y > -0.03, "%s: sitting, the cloak lies back on the ground, not in it (%.0f mm)" % [name, bottom.y * 1000.0])
		check(worst >= 0.06, "%s: the legs stay in front of the cloak (closest %.0f mm)" % [name, worst * 1000.0])
		if name != "cloak":
			check(hem_worst >= 0.0, "%s: so does the hem under it (closest %.0f mm)" % [name, hem_worst * 1000.0])
		check(most_theta <= FighterModel.CLOAK_MOST + 1e-4, "...swinging back at most %.2f rad" % most_theta)
		m.free()
	# Lying on the face: the cloak lies on the seat and thighs (the shins,
	# standing up from the knees, go through it instead of holding it up).
	var lying := _model(_soldier(["tunic", "trousers", "cloak"], "sword", ""), 0)
	await process_frame
	lying.set_stance("down_front")
	lying._snap_to_pose()
	var c0: Dictionary = lying._cloth["cloak"]
	var tip := lying._to_root(c0["node"]) * Vector3(0, -FighterModel.CLOAK_LEN * lying._height, 0)
	var hip := lying._to_root(lying.joints["hips"]).origin
	check(tip.y - hip.y < 0.25, "lying on the face, the cloak lies on him (its hem %.0f mm above his hips)" % ((tip.y - hip.y) * 1000.0))
	lying.free()
	# The skirt's bell points at the middle of the knees.
	var m := _model(_soldier(["tunic", "skirt"], "sword", ""), 0)
	await process_frame
	m.walk_speed = 1.4
	var worst_angle := 0.0
	var turned := 0.0
	for k in 40:
		m.update(k * 0.03, 0.03)
		m._update_cloth(0.0)
		var node: Node3D = m._cloth["skirt"]["node"]
		var mid := (m._leg_point("l", 1.0) + m._leg_point("r", 1.0)) * 0.5 - node.position
		var down := node.quaternion * Vector3.DOWN
		worst_angle = maxf(worst_angle, down.angle_to(mid))
		turned = maxf(turned, down.angle_to(Vector3.DOWN))
	check(worst_angle < 0.01, "a skirt hangs towards the knees (off by at most %.3f rad)" % worst_angle)
	check(turned > 0.03, "...and so it swings while walking (up to %.2f rad)" % turned)
	m.free()


## How far in front of the cloak's lower panel the legs (minus their
## thickness) and the backs of hems are: [legs, hems] in metres (negative:
## through it). Only points the panel could touch count.
func _cloak_gap(m: FighterModel) -> Array:
	var c: Dictionary = m._cloth["cloak"]
	var to_cloak := m._to_root(c["node"]).affine_inverse()
	var hips := m._to_root(m.joints["hips"])
	var length := FighterModel.CLOAK_LEN * m._height
	var legs := INF
	for s in ["l", "r"]:
		for at in [0.5, 1.0, 1.5, 2.0]:
			var p := to_cloak * (hips * m._leg_point(s, at))
			if p.y < -0.02 and p.y > -length and absf(p.x) < 0.3:
				legs = minf(legs, -p.z)
	var hems := INF
	for name in m._bells:
		var bell: Array = m._bells[name]
		if not is_instance_valid(bell[1]) or not m.pieces.has(bell[1]):
			continue
		var xf := to_cloak * m._to_root(m._cloth[name]["node"])
		for q in bell[2]:
			var p: Vector3 = xf * (q as Vector3)
			if p.y < -0.02 and p.y > -length and absf(p.x) < 0.3:
				hems = minf(hems, -p.z)
	return [legs, hems]


func _test_looks() -> void:
	print("How they look")
	var lk := FighterLook.make(_soldier(["tunic", "trousers", "cloak"]))
	check(lk["tiles"]["upper_body"]["back"] == "drape" and lk["tiles"]["upper_body"]["front"] == "tunic_front",
			"far away a cloak shows on the back, the tunic on the chest")
	check(lk["tiles_under"]["upper_body"]["back"] == "tunic_back", "close up the cloak is a solid: the tunic under it")
	lk = FighterLook.make(_soldier(["robe", "trousers"]))
	check(lk["tiles"]["upper_leg"]["all"] == "drape" and lk["tiles"]["lower_leg"]["all"] == "drape",
			"far away a robe covers the legs")
	check(lk["tiles_under"]["upper_leg"]["all"] == "leg_trousers" and lk["tiles_under"]["upper_body"]["front"] == "coat_front",
			"close up the legs show the trousers inside the robe's bell, the chest the robe")
	lk = FighterLook.make(_soldier(["toga", "tunic"]))
	check(lk["tiles"]["upper_body"]["front"] == "toga_front", "a toga's sash on the chest")
	lk = FighterLook.make(_soldier(["tunic", "trousers", "short_skirt"]))
	check(lk["tiles"]["upper_leg"]["all"] == "drape_skirt" and lk["tiles"]["lower_leg"]["all"] == "shin_trousers",
			"a short skirt: thighs only")
	check(lk["tiles_under"]["upper_leg"]["all"] == "leg_trousers", "...close up the trousers under it")


func _test_crowd() -> void:
	print("The crowd (LOD1 solids)")
	var fam := CrowdMesh.family(0, 1)
	var bad := []
	for id in NEW:
		var n: int = (fam["armour"][id] as ArrayMesh).get_faces().size() / 3 if fam["armour"].has(id) else -1
		if n != ArmourModels.triangles(id, 1):
			bad.append("%s %d" % [id, n])
	check(bad.is_empty(), "a LOD1 mesh for every piece %s" % [bad])
	# A cloak's lower panel turns on its own in the crowd (out of the legs'
	# way, folded up when lying); a cape has none.
	for id in ["cloak", "cape"]:
		var groups := {}
		var arr: Array = (fam["armour"][id] as ArrayMesh).surface_get_arrays(0)
		for g in (arr[Mesh.ARRAY_TEX_UV2] as PackedVector2Array):
			groups[int(g.y)] = true
		check(groups.has(CrowdMesh.GROUP_CLOAK) == (id == "cloak"), "%s: a panel that turns %s" % [id, groups.keys()])
	var piv: Vector3 = fam["pivots"]["cloak"]
	check(piv.y > 0.9 and piv.y < 1.3 and piv.z > 0.05, "the crowd's cloak hangs from the back (%s)" % piv)
	check(ArmourModels.covered_cloth(["robe", "skirt", "tunic"]) == ["skirt"], "a skirt under a robe is left out")
	check(ArmourModels.covered_cloth(["short_skirt", "dress"]).is_empty(), "a dress under a short skirt is not")


func _count(m: FighterModel, id: String) -> int:
	var n := 0
	for p in m.pieces:
		if p.tag == "armor" and p.gear_id == id:
			n += 1
	return n


func _model(s: Soldier, lod: int) -> FighterModel:
	var m := FighterModel.new()
	root.add_child(m)
	m.build(s, lod)
	return m


func _soldier(ids: Array, weapon := "", shield := "") -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var s := UnitFactory.make("swordsman", 0, rng)
	s.name = "Cloth"
	s.id = 6
	s.weapon = {} if weapon == "" else {"id": weapon, "material": "iron"}
	s.shield = {} if shield == "" else {"id": shield}
	var list: Array = []
	for id in ids:
		var ad: Dictionary = ArmorData.ARMOR[id]
		list.append({"id": id, "material": "iron" if ad["metal"] else ad.get("material", "cloth")})
	list.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	s.armor = list
	s.compute_quick_armor()
	return s
