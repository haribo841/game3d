extends SceneTree
## Checks for the target 3D character model, stage 3 (textures): the
## 1024 x 512 colour atlas and material mask, the 256 x 256 small atlas
## (cut faces and marks), the field sizes of the spec, the repeated-edge
## margins, the smaller copies (mip levels: the mask keeps the group most
## pixels have, the rest is averaged), the tile names the models use, and
## how much video memory the three textures take.
##   godot --headless --path . --script res://tests/texture_tests.gd

var failures := 0
var checks := 0

## Field sizes from Dominika's table (section 3 of the spec).
const SPEC_SIZES := {
	"face": Vector2i(64, 64), "profile": Vector2i(32, 64), "chest": Vector2i(64, 64),
	"belly": Vector2i(64, 48), "limb": Vector2i(32, 64), "hand_foot": Vector2i(32, 32),
	"helmet": Vector2i(64, 64), "breast_front": Vector2i(128, 128), "breast_back": Vector2i(64, 128),
	"blade": Vector2i(32, 96), "head": Vector2i(64, 32), "shield": Vector2i(64, 64),
	"cut_body": Vector2i(64, 64), "cut_other": Vector2i(32, 32),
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
	var t0 := Time.get_ticks_msec()
	_test_sizes()
	_test_spec_fields()
	_test_layout(AtlasLayout.TILES, AtlasLayout.SIZE, "big atlas")
	_test_layout(WoundLayout.CAPS, WoundLayout.SIZE, "small atlas cut faces")
	_test_margins()
	_test_mask_mips()
	_test_colour_mips()
	_test_borders_far_away()
	_test_small_atlas()
	_test_names_used()
	_test_uvs()
	_test_memory()
	print("texture tests took %d ms, %d checks" % [Time.get_ticks_msec() - t0, checks])
	if checks < 40:
		failures += 1
		print("  FAIL  only %d checks ran (a script error stopped the rest)" % checks)
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


# ------------------------------------------------------------ helpers

func _mask_levels() -> Array:
	var img := AtlasTextures.mask_image()
	var out: Array = []
	for k in img.get_mipmap_count() + 1:
		var off := img.get_mipmap_offset(k)
		var w := maxi(img.get_width() >> k, 1)
		var h := maxi(img.get_height() >> k, 1)
		out.append(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, img.get_data().slice(off, off + w * h * 4)))
	return out


func _group(c: Color) -> int:
	return roundi(c.r8 / 32.0)


# ------------------------------------------------------------ tests

func _test_sizes() -> void:
	print("sizes and formats")
	var a := AtlasTextures.albedo()
	check(a.get_width() == 1024 and a.get_height() == 512, "colour atlas is 1024 x 512 (%dx%d)" % [a.get_width(), a.get_height()])
	var ai := a.get_image()
	check(ai.has_mipmaps() and ai.get_mipmap_count() == 10, "colour atlas has its 10 smaller copies (down to 1 x 1)")
	check(ai.get_format() == Image.FORMAT_RGBA8, "colour atlas is RGBA8")
	var m := AtlasTextures.mask()
	check(m.get_width() == 1024 and m.get_height() == 512, "mask is 1024 x 512")
	var mi := AtlasTextures.mask_image()
	check(mi.has_mipmaps() and mi.get_mipmap_count() == 10 and mi.get_format() == Image.FORMAT_RGBA8,
			"mask is RGBA8 with its own 10 smaller copies")
	check(AtlasLayout.SIZE == Vector2i(1024, 512), "AtlasLayout.SIZE is 1024 x 512")
	var s := AtlasTextures.small()
	check(s.get_width() == 256 and s.get_height() == 256, "small atlas is 256 x 256")
	var si := s.get_image()
	check(si.has_mipmaps() and si.get_mipmap_count() == 8 and si.get_format() == Image.FORMAT_RGBA8,
			"small atlas is RGBA8 with its 8 smaller copies")
	check(WoundLayout.SIZE == Vector2i(256, 256), "WoundLayout.SIZE is 256 x 256")


func _all_sized(names: Array, size: Vector2i) -> bool:
	for n in names:
		if not AtlasLayout.TILES.has(n) or (AtlasLayout.TILES[n] as Rect2i).size != size:
			print("        ", n, " ", AtlasLayout.TILES.get(n, "missing"))
			return false
	return true


func _test_spec_fields() -> void:
	print("field sizes of the spec")
	var faces: Array = []
	var sides: Array = []
	var backs: Array = []
	for n in AtlasLayout.TILES:
		if n.begins_with("face_"):
			faces.append(n)
		elif n.begins_with("side_"):
			sides.append(n)
		elif n.begins_with("back_") or n.begins_with("top_"):
			backs.append(n)
	# plain, beard, helm, coif, cap (each with a beard), great helm, hood and turban (with beards)
	check(faces.size() == 13 and _all_sized(faces, SPEC_SIZES["face"]), "13 faces, 64 x 64 (%d)" % faces.size())
	check(sides.size() == 7 and _all_sized(sides, SPEC_SIZES["profile"]), "7 profiles, 32 x 64 (%d)" % sides.size())
	check(_all_sized(backs, SPEC_SIZES["helmet"]), "backs and tops of the head (with the helmets) 64 x 64")
	check(_all_sized(["eye", "ear"], Vector2i(16, 16)), "one shared eye field and one shared ear field")
	var chest: Array = []
	var belly: Array = []
	for t in ["tunic", "gambeson", "jerkin", "mail"]:
		chest.append_array([t + "_front", t + "_back", t + "_side"])
	for t in ["shirt", "coat"]:
		chest.append_array([t + "_front", t + "_back"])
	chest.append_array(["vest_front", "skin_front"])
	for t in ["tunic", "gambeson", "jerkin", "mail", "plate", "coat", "trousers"]:
		belly.append_array([t + "_lower", t + "_lower_back"])
	belly.append_array(["braies_lower", "loincloth_lower"])
	check(_all_sized(chest, SPEC_SIZES["chest"]), "chest and back 64 x 64 for every garment")
	check(_all_sized(belly, SPEC_SIZES["belly"]), "belly and seat 64 x 48, front and back")
	var limbs: Array = []
	for n in AtlasLayout.TILES:
		if n.begins_with("sleeve_") or n.begins_with("forearm_") or n.begins_with("leg_") or n.begins_with("shin_"):
			limbs.append(n)
	check(limbs.size() == 19 and _all_sized(limbs, SPEC_SIZES["limb"]), "19 limb fields, 32 x 64 (%d)" % limbs.size())
	check(_all_sized(["hand_skin", "hand_gauntlet", "boot", "foot_bare", "boot_sole", "sole_bare",
			"hand_glove", "hand_mitten", "foot_sock", "shoe", "sandal", "foot_mail"],
			SPEC_SIZES["hand_foot"]), "hands and feet 32 x 32, with their own soles")
	check(_all_sized(["plate_front"], SPEC_SIZES["breast_front"]) and _all_sized(["plate_back"], SPEC_SIZES["breast_back"]),
			"breastplate 128 x 128 front, 64 x 128 back")
	check(_all_sized(["blade"], SPEC_SIZES["blade"]), "blade 32 x 96")
	check(_all_sized(["axe_head"], SPEC_SIZES["head"]), "axe head 64 x 32")
	check(_all_sized(["shield_round", "shield_kite", "shield_back"], SPEC_SIZES["shield"]), "shield sides 64 x 64")
	var ok := true
	for n in ["cap_limb", "cap_torso", "cap_head"]:
		ok = ok and WoundLayout.CAPS.has(n) and (WoundLayout.CAPS[n] as Rect2i).size == SPEC_SIZES["cut_body"]
	check(ok, "body cut faces 64 x 64 on the small atlas")
	ok = true
	for n in ["cap_wood", "cap_metal", "cap_leather", "cap_cloth", "cap_straw"]:
		ok = ok and WoundLayout.CAPS.has(n) and (WoundLayout.CAPS[n] as Rect2i).size == SPEC_SIZES["cut_other"]
	check(ok, "wood, metal, leather, cloth and straw cut faces 32 x 32")


func _test_layout(tiles: Dictionary, size: Vector2i, what: String) -> void:
	print(what, ": places")
	var m := AtlasLayout.MARGIN
	var inside := true
	var aligned := true
	var apart := true
	var padded: Array = []
	for n in tiles:
		var r: Rect2i = tiles[n]
		var p := r.grow(m)
		if p.position.x < 0 or p.position.y < 0 or p.end.x > size.x or p.end.y > size.y:
			inside = false
			print("        outside: ", n)
		if p.position.x % 8 != 0 or p.position.y % 8 != 0 or p.size.x % 8 != 0 or p.size.y % 8 != 0:
			aligned = false
			print("        not on 8: ", n)
		for q: Rect2i in padded:
			if q.intersects(p):
				apart = false
				print("        overlaps: ", n)
		padded.append(p)
	check(inside, "every field and its margin is on the sheet")
	check(aligned, "every field with its margin starts and ends on a multiple of 8 pixels")
	check(apart, "no two fields (with margins) overlap")


func _test_margins() -> void:
	print("repeated edges")
	# (get_image() may hand out the texture's own image: change only a copy.)
	var img := AtlasTextures.albedo().get_image().duplicate() as Image
	img.clear_mipmaps()
	var mask: Image = load(AtlasTextures.MASK_PATH)
	var bad := 0
	var tried := 0
	for n in AtlasLayout.TILES:
		var r: Rect2i = AtlasLayout.TILES[n]
		for k in 8:
			# A pixel on the edge and the margin pixels beyond it.
			var x := r.position.x + (r.size.x - 1) * (k % 2) if k < 4 else r.position.x + (r.size.x * k) / 9
			var y := r.position.y + (r.size.y * k) / 9 if k < 4 else r.position.y + (r.size.y - 1) * (k % 2)
			var step := Vector2i(-1 if x == r.position.x else (1 if x == r.end.x - 1 else 0),
					-1 if y == r.position.y else (1 if y == r.end.y - 1 else 0))
			for d in range(1, AtlasLayout.MARGIN + 1):
				var q := Vector2i(x, y) + step * d
				tried += 1
				if img.get_pixelv(q) != img.get_pixel(x, y) or mask.get_pixelv(q) != mask.get_pixel(x, y):
					bad += 1
	check(bad == 0 and tried > 2000, "the margins repeat the edge pixels, colour and mask (%d tried, %d wrong)" % [tried, bad])


func _test_mask_mips() -> void:
	print("mask: smaller copies")
	var lv := _mask_levels()
	check(lv.size() == 11, "11 levels: 1024 x 512 down to 1 x 1")
	var top: Image = lv[0]
	var only_groups := true
	for k in lv.size():
		var data := (lv[k] as Image).get_data()
		for i in range(0, data.size(), 4):
			if data[i] % 32 != 0 or data[i] > 224:
				only_groups = false
				break
	check(only_groups, "on every level the red channel is a whole group, never a mix")
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for k: int in [1, 2, 3]:
		var b := 1 << k
		var img: Image = lv[k]
		var mode_ok := 0
		var avg_ok := 0
		var n := 1500
		for i in n:
			var x := rng.randi_range(0, img.get_width() - 1)
			var y := rng.randi_range(0, img.get_height() - 1)
			var count := []
			count.resize(8)
			count.fill(0)
			var sum := Vector3.ZERO
			for yy in b:
				for xx in b:
					var c := top.get_pixel(x * b + xx, y * b + yy)
					count[_group(c)] += 1
					sum += Vector3(c.g8, c.b8, c.a8)
			var best := 0
			for g in 8:
				if count[g] > count[best]:
					best = g
			var c2 := img.get_pixel(x, y)
			if _group(c2) == best:
				mode_ok += 1
			var avg := sum / float(b * b)
			if absf(c2.g8 - avg.x) <= 1.0 and absf(c2.b8 - avg.y) <= 1.0 and absf(c2.a8 - avg.z) <= 1.0:
				avg_ok += 1
		check(mode_ok == n, "level %d (%d x %d): the group is the one most of its %d pixels have (%d/%d)" % [
				k, img.get_width(), img.get_height(), b * b, mode_ok, n])
		check(avg_ok == n, "level %d: roughness, metallic and tint strength are the averages (%d/%d)" % [k, avg_ok, n])


func _test_colour_mips() -> void:
	print("colours: smaller copies")
	var img := AtlasTextures.albedo().get_image()
	var top := img.duplicate() as Image
	top.clear_mipmaps()
	var off := img.get_mipmap_offset(1)
	var l1 := Image.create_from_data(512, 256, false, Image.FORMAT_RGBA8, img.get_data().slice(off, off + 512 * 256 * 4))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ok := 0
	for i in 500:
		var x := rng.randi_range(0, 511)
		var y := rng.randi_range(0, 255)
		var s := Vector3.ZERO
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var c := top.get_pixel(x * 2 + d.x, y * 2 + d.y)
			s += Vector3(c.r8, c.g8, c.b8)
		var c1 := l1.get_pixel(x, y)
		if (Vector3(c1.r8, c1.g8, c1.b8) - s / 4.0).abs().length() <= 3.0:
			ok += 1
	check(ok >= 495, "colour level 1 is the average of 2 x 2 pixels (%d/500)" % ok)


## The spec's example: where skin meets metal (a helm on a face), the far
## copies keep skin as skin and metal as metal.
func _test_borders_far_away() -> void:
	print("skin and metal far away")
	var lv := _mask_levels()
	var r: Rect2i = AtlasLayout.TILES["face_helm"]
	for k: int in [1, 2, 3]:
		var img: Image = lv[k]
		var b := 1 << k
		var helm := _group(img.get_pixel((r.position.x + r.size.x / 4) / b, (r.position.y + 6) / b))
		var cheek := _group(img.get_pixel((r.position.x + 10) / b, (r.position.y + r.size.y * 3 / 5) / b))
		check(helm == 6 and cheek == 1, "level %d: helmet stays metal (%d), cheek stays skin (%d)" % [k, helm, cheek])
	# Two fields side by side never bleed into each other down to 128 x 64.
	var img3: Image = lv[3]
	var top: Image = lv[0]
	var bad := 0
	for n in AtlasLayout.TILES:
		var t: Rect2i = AtlasLayout.TILES[n]
		var p := t.grow(AtlasLayout.MARGIN)
		var own := {}
		for y in range(p.position.y, p.end.y):
			for x in range(p.position.x, p.end.x):
				own[_group(top.get_pixel(x, y))] = true
		for y in range(p.position.y / 8, p.end.y / 8):
			for x in range(p.position.x / 8, p.end.x / 8):
				if not own.has(_group(img3.get_pixel(x, y))):
					bad += 1
	check(bad == 0, "at 128 x 64 every field only shows groups of its own (%d foreign pixels)" % bad)


func _test_small_atlas() -> void:
	print("small atlas")
	var img := AtlasTextures.small().get_image().duplicate() as Image
	img.clear_mipmaps()
	var ok := true
	for n in WoundLayout.CAPS:
		var r: Rect2i = WoundLayout.CAPS[n]
		for q in [r.position, r.end - Vector2i.ONE, r.get_center()]:
			var a := img.get_pixelv(q).a8
			if a < 199 or (255 - a) % 8 != 0:
				ok = false
				print("        ", n, " alpha ", a)
	check(ok, "cut faces are solid; their alpha is a colour group (255 - index x 8)")
	var g_skin := 255 - img.get_pixelv(WoundLayout.CAPS["cap_limb"].position).a8
	check(g_skin == 8, "the rim of a body cut is skin (tinted with the fighter's skin)")
	var g_metal := 255 - img.get_pixelv(WoundLayout.CAPS["cap_metal"].get_center()).a8
	check(g_metal == 48, "a metal cut face is tinted with the metal's colour")
	var marks_ok := WoundLayout.TILES.size() == 16
	var clear := true
	for n in WoundLayout.TILES:
		var r: Rect2i = WoundLayout.TILES[n]
		marks_ok = marks_ok and r.size == Vector2i(32, 32) and Rect2i(Vector2i.ZERO, WoundLayout.SIZE).encloses(r)
		for c in WoundLayout.CAPS.values():
			if (c as Rect2i).grow(AtlasLayout.MARGIN).intersects(r):
				marks_ok = false
		if img.get_pixelv(r.position).a8 != 0:
			clear = false
	check(marks_ok, "16 marks, 32 x 32 each, clear of the cut faces")
	check(clear, "marks are see-through round the edge")


func _names_in(tiles: Dictionary, out: Dictionary) -> void:
	for f in tiles:
		var v = tiles[f]
		out[v[0] if v is Array else v] = true


func _test_names_used() -> void:
	print("tile names the models use")
	var used := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var sets := [[], ["gambeson"], ["leather_jerkin", "leather_cap", "leather_bracers", "boots"],
			["mail_shirt", "mail_coif", "mail_leggings", "helm"],
			["breastplate", "great_helm", "vambraces", "gauntlets", "greaves", "boots", "mail_shirt"]]
	for a in ArmorData.ARMOR:
		sets.append([a])
	for armor in sets:
		for beard in [false, true]:
			var s := UnitFactory.make("swordsman", 0, rng)
			s.armor = []
			for a in armor:
				s.armor.append({"id": a, "material": "iron"})
			var tiles: Dictionary = FighterLook._tiles(FighterLook.outer_cover(s), beard)
			for tmpl in tiles:
				_names_in(tiles[tmpl], used)
	for k in ArmourModels.TILES:
		_names_in(ArmourModels.TILES[k], used)
	for d in [WeaponModels.BLADE, WeaponModels.DARK, WeaponModels.PLAIN, WeaponModels.WOOD, WeaponModels.GRIP,
			WeaponModels.AXE]:
		_names_in(d, used)
	for n in ["eye", "ear", "top_plain", "shield_round", "shield_kite", "shield_back", "shield_rim", "crate",
			"barrel_side", "barrel_top", "straw", "sack"]:
		used[n] = true
	var missing: Array = []
	for n in used:
		if not AtlasLayout.TILES.has(n):
			missing.append(n)
	check(missing.is_empty(), "all %d tile names the models use are on the atlas %s" % [used.size(), missing])
	missing.clear()
	for n in ["cap_limb", "cap_torso", "cap_head", "cap_metal", "cap_wood", "cap_leather", "cap_straw"]:
		if not WoundLayout.CAPS.has(n):
			missing.append(n)
	check(missing.is_empty(), "all cut faces the models use are on the small atlas %s" % [missing])
	var s2 := UnitFactory.make("swordsman", 0, rng)
	var look := FighterLook.make(s2)
	var row := CrowdMesh.look_row(look)
	var k := CrowdMesh.slot_of("lower_body", "back") * 4
	var want: Rect2i = AtlasLayout.TILES[look["tiles"]["lower_body"]["back"]]
	check(is_equal_approx(row[k], want.position.x + 0.5) and is_equal_approx(row[k + 2], want.size.x - 1.0),
			"the crowd reads the seat's own back field (%s)" % look["tiles"]["lower_body"]["back"])


func _test_uvs() -> void:
	print("texture coordinates")
	var c := ShapeKit.tile_uv("cap_limb")
	check(c.position.x >= -2.0 and c.end.x <= -1.0 and c.position.y >= 0.0 and c.end.y <= 1.0,
			"cut faces point at the small atlas (u from -2 to -1): %s" % c)
	var t := ShapeKit.tile_uv("face_plain")
	check(t.position.x > 0.0 and t.end.x < 1.0 and t.end.y < 1.0, "atlas tiles stay in 0..1")
	# Cut a limb: the new faces use the small atlas, the old ones the big one.
	var p := ShapeKit.finish(ShapeKit.limb(Vector2(0.05, 0.05), Vector2(0.04, 0.04), 0.0, 0.3,
			{"all": "forearm_skin"}), "cap_limb", "flesh")
	var halves := p.slice(Vector3(0.3, 1, 0).normalized(), 0.15)
	var caps := 0
	var right := true
	for h in halves:
		if h == null:
			continue
		for f in (h as ConvexPiece).faces:
			for uv in f.uv:
				if f.cap and uv.x > -0.5:
					right = false
				if not f.cap and (uv.x < 0.0 or uv.x > 1.0):
					right = false
			if f.cap:
				caps += 1
	check(caps == 2 and right, "a cut makes 2 cut faces on the small atlas, the rest stays on the big one")


func _test_memory() -> void:
	print("video memory")
	var mem := AtlasTextures.memory_bytes()
	var mib := 1024.0 * 1024.0
	print("        base %.2f MiB, with smaller copies %.2f MiB" % [mem["base"] / mib, mem["with_mips"] / mib])
	check(mem["base"] == int(4.25 * mib), "1024 x 512 colours + 1024 x 512 mask + 256 x 256 small = 4.25 MiB")
	check(absf(mem["with_mips"] / mib - 5.67) < 0.01, "with all the smaller copies about 5.67 MiB")
