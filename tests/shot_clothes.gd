extends SceneTree
## Screenshots of the clothes and light armour (needs a display, e.g. xvfb-run):
## a few outfits put together in the Armoury, each with the tab that holds
## its clothes open, a back view, and one outfit from further away (LOD1-3).
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##         --script res://tests/shot_clothes.gd -- <folder>
## Uses its own save file (user://shot_designs.cfg), never your designs.

var out := "/tmp/shots_clothes"

## [file, name, unit type, weapon, shield, {slot: piece}, tab, camera yaw]
const OUTFITS := [
	["clothes_peasant", "Peasants", "levy", "pitchfork", "",
		{"shirt": "shirt", "underwear": "braies", "feet": "sandals", "hood": "hood"}, "body", 205.0],
	["clothes_traveller", "Travellers", "spearman", "spear", "round_shield",
		{"shirt": "shirt", "tunic": "tunic", "coat": "coat", "trousers": "trousers", "socks": "socks",
		 "feet": "high_boots", "hands": "gloves", "hood": "hood"}, "feet", 215.0],
	["clothes_desert", "Desert blades", "cutthroat", "sword", "buckler",
		{"shirt": "shirt", "coat": "vest", "trousers": "trousers", "feet": "shoes", "head": "turban",
		 "hands": "mittens"}, "head", 200.0],
	["clothes_berserker", "Bare berserkers", "berserker", "great_axe", "",
		{"underwear": "loincloth", "legs": "leggings", "head": "", "hands": ""}, "legs", 210.0],
	["clothes_mail", "Mail all over", "knight", "longsword", "kite_shield",
		{"shirt": "shirt", "tunic": "tunic", "padding": "gambeson", "body": "mail_shirt", "neck": "mail_coif",
		 "trousers": "trousers", "legs": "mail_leggings", "chausses": "chausses", "feet": "shoes",
		 "hands": "gloves"}, "feet", 205.0],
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
		if o[0] in ["clothes_traveller", "clothes_berserker"]:
			a.cam.yaw = o[7] + 180.0
			await frames(20)
			await shot(o[0] + "_back")
	# The traveller from further away: LOD1, LOD2 (the crowd), LOD3.
	a.select(Designs.key_of(Designs.all()[2]))
	a.cam.yaw = 215.0
	a.show_region("body")
	for lod in [1, 2, 3]:
		while a.preview_lod != lod:
			a.cycle_lod()
		await frames(20)
		await shot("clothes_traveller_lod%d" % lod)
	a.queue_free()
	await frames(2)

	# The outfits as regiments in a campaign battle.
	Company.saving = false
	Company.current = Company.fresh(2)
	var c = load("res://scenes/campaign.tscn").instantiate()
	c.save_enabled = false
	root.add_child(c)
	await frames(2)
	c.unlocked = 3
	c.start_plan(2)
	var designs := Designs.all()
	var keys: Array = [Designs.key_of(designs[1]), Designs.key_of(designs[2]), Designs.key_of(designs[3]),
			Designs.key_of(designs[4])]
	for pl in Campaign.line_up(keys):
		c.place(pl["type"], pl["centre"])
	c.show_shop_tab(1)
	await frames(30)
	await shot("clothes_shop")
	c.start_fight()
	c.speed = 2.0
	for i in 420:
		await process_frame
		if i == 380:
			var g = c._busiest_point()
			if g != null:
				c.cam.target = g
				c.cam.distance = 7.0
	await shot("clothes_battle")
	c.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Designs.save_path))
	quit()
