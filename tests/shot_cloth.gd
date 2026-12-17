extends SceneTree
## Screenshots of hanging cloth (needs a display, e.g. xvfb-run): cloaks,
## capes, robes, dresses, togas and skirts put together in the Armoury,
## from the front and the back, one walking, LOD1-3 and a campaign battle.
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_cloth.gd -- <folder>
## Uses its own save file (user://shot_designs.cfg), never your designs.

var out := "/tmp/shots_cloth"

## [file, name, unit type, weapon, shield, {slot: piece}, tab, camera yaw]
const OUTFITS := [
	["cloth_cloak", "Cloaked swords", "swordsman", "sword", "round_shield",
		{"shirt": "shirt", "tunic": "tunic", "trousers": "trousers", "feet": "boots", "head": "helm",
		 "cloak": "cloak", "body": "mail_shirt"}, "body", 200.0],
	["cloth_robe", "Robed brothers", "maceman", "mace", "",
		{"shirt": "shirt", "coat": "robe", "trousers": "braies", "feet": "sandals", "hood": "hood",
		 "cloak": "cape"}, "body", 210.0],
	["cloth_dress", "Shieldmaidens", "spearman", "spear", "round_shield",
		{"shirt": "shirt", "tunic": "dress", "feet": "shoes", "cloak": "cape"}, "body", 205.0],
	["cloth_toga", "Senators", "swordsman", "sword", "",
		{"tunic": "tunic", "coat": "toga", "underwear": "loincloth", "feet": "sandals"}, "body", 215.0],
	["cloth_skirt", "Highlanders", "axeman", "battle_axe", "",
		{"shirt": "shirt", "skirt": "skirt", "socks": "socks", "feet": "shoes", "cloak": "cloak"}, "legs", 205.0],
	["cloth_short", "Skirmishers", "cutthroat", "sword", "buckler",
		{"tunic": "tunic", "skirt": "short_skirt", "feet": "high_boots", "head": "leather_cap"}, "legs", 210.0],
	["cloth_knight", "Knights in surcoats", "knight", "longsword", "kite_shield",
		{"shirt": "shirt", "padding": "gambeson", "body": "mail_shirt", "plate": "breastplate",
		 "skirt": "long_skirt", "trousers": "trousers", "shins": "greaves", "feet": "boots", "head": "great_helm",
		 "cloak": "cloak", "forearms": "vambraces", "hands": "gauntlets"}, "body", 200.0],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await process_frame
	Designs.save_path = "user://shot_designs.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	Designs.forget_loaded()
	Designs.resume_level = -1
	var a = load("res://scenes/armoury.tscn").instantiate()
	root.add_child(a)
	await frames(5)
	a.cam.auto_turn = 0.0
	for o in OUTFITS:
		a.new_design()
		a.set_base(o[2])
		a.set_weapon(o[3])
		a.set_shield(o[4])
		for s in Designs.ARMOUR_SLOTS:
			a.set_piece(s["id"], "")
		var gear: Dictionary = o[5]
		for slot in gear:
			if gear[slot] != "":
				a.set_piece(slot, gear[slot])
				if ArmorData.ARMOR[gear[slot]]["metal"]:
					a.set_piece_material(slot, "steel")
		a.name_edit.text = o[1]
		a.name_edit.text_changed.emit(o[1])
		a.show_region(o[6])
		a.cam.yaw = o[7]
		a.finish_rating()
		await frames(40)
		await shot(o[0])
		a.cam.yaw = o[7] + 150.0
		await frames(20)
		await shot(o[0] + "_back")
	# The highlanders (skirt and cloak) further away: LOD1 (cloth solids in
	# the crowd), LOD2 and LOD3 (painted on).
	a.select(Designs.key_of(Designs.all()[5]))
	a.cam.yaw = 235.0
	a.show_region("legs")
	for lod in [1, 2, 3]:
		while a.preview_lod != lod:
			a.cycle_lod()
		await frames(20)
		await shot("cloth_highlander_lod%d" % lod)
	a.queue_free()
	await frames(2)
	await _walk_sheet()
	await _battle()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	quit()


## Four of the outfits as regiments in a campaign battle.
func _battle() -> void:
	Company.saving = false
	Company.current = Company.fresh(2)
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	await frames(2)
	c.unlocked = 3
	c.start_plan(2)
	var designs := Designs.all()
	var keys: Array = []
	for k in [1, 2, 5, 7]:
		keys.append(Designs.key_of(designs[k]))
	for pl in Campaign.line_up(keys):
		c.place(pl["type"], pl["centre"])
	c.show_shop_tab(1)
	await frames(30)
	await shot("cloth_shop")
	c.start_fight()
	c.speed = 2.0
	for i in 420:
		await process_frame
		if i == 380:
			var g = c._busiest_point()
			if g != null:
				c.cam.target = g
				c.cam.distance = 7.0
	await shot("cloth_battle")
	c.cam.distance = 16.0
	await frames(10)
	await shot("cloth_battle_far")
	c.queue_free()
	await frames(2)


var stage: Node3D
var cam: Camera3D

## The cloth from the side: standing on guard, walking (three moments of a
## stride) and swinging, so you can see the cloak and the skirts move.
const SHEET := [
	["cloak", ["shirt", "tunic", "trousers", "boots", "cloak"]],
	["cape, robe", ["shirt", "robe", "braies", "sandals", "cape", "hood"]],
	["dress", ["shirt", "dress", "shoes"]],
	["toga", ["tunic", "toga", "sandals"]],
	["skirt, cloak", ["shirt", "skirt", "socks", "shoes", "cloak"]],
]


func _walk_sheet() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.13, 0.12, 0.11)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.56, 0.5)
	env.environment.ambient_light_energy = 0.75
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-35, 60, 0)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.4
	stage.add_child(cam)
	cam.current = true
	cam.position = Vector3(4.0, 1.0, 12.0)
	# Columns: on guard, three moments of walking, a swing, sitting on the
	# ground, lying on the face.
	var cols := ["guard", "walk 1", "walk 2", "walk 3", "swing", "sitting", "lying"]
	var models: Array = []
	for r in SHEET.size():
		for c in cols.size():
			var m := FighterModel.new()
			stage.add_child(m)
			m.build(_soldier(SHEET[r][1], r), 0)
			m.position = Vector3(c * 1.9 + (1.0 if c == 6 else 0.0), 0, 0) + Vector3(0, -r * 2.05 + 4.0, 0)
			m.rotation_degrees.y = 90.0          # facing left: we see his right side
			models.append([m, c])
	for k in 90:
		var t := k * 0.033
		for e in models:
			var m: FighterModel = e[0]
			var mt := t + float(e[1]) * 0.17
			match int(e[1]):
				1, 2, 3:
					m.walk_speed = 1.3
				4:
					if k == 78:
						m.attack("slash", mt + 0.4)
				5:
					if k == 0:
						m.set_stance("prone")
				6:
					if k == 0:
						m.set_stance("down_front")
			m.update(mt, 0.033)
		await process_frame
	cam.position = Vector3(6.2, 0.9, 12.0)
	cam.size = 10.8
	await frames(3)
	await shot("cloth_walk")
	stage.queue_free()


func _soldier(armor: Array, r: int) -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21 + r
	var s := UnitFactory.make("swordsman", r % 2, rng)
	s.name = "Walk%d" % r
	s.id = 40 + r
	s.weapon = {"id": "sword", "material": "steel"}
	s.shield = {}
	var list: Array = []
	for a in armor:
		list.append({"id": a, "material": "steel" if ArmorData.ARMOR[a]["metal"] else ArmorData.ARMOR[a].get("material", "cloth")})
	list.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	s.armor = list
	return s
