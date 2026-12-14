extends Control
## The Armoury: the character editor.
##
## Put together your own regiments: pick who the soldiers are (a unit type:
## their build and training), then their weapon, shield and every piece of
## armour, and what the metal is. The fighter in the middle wears it at once.
## Each design gets a campaign price, measured by letting it fight practice
## duels (see combat/design_rater.gd), and shows up in the campaign shop.
## Designs are saved by themselves (see data/designs.gd).

const GOLD := Color("#e0a44a")
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")
const GOOD := Color("#8fc46a")
const BAD := Color("#e0644a")
const BASE_TYPES := ["levy", "spearman", "swordsman", "axeman", "maceman", "cutthroat", "berserker", "knight"]
## Weapons in the order the list shows them (by family).
const WEAPON_ORDER := ["dagger", "sword", "longsword", "hatchet", "battle_axe", "great_axe",
		"club", "mace", "war_hammer", "spear", "pitchfork"]
## Body areas for the protection bars: [label, body part templates].
const AREAS := [["Head", ["head"]], ["Neck", ["neck"]], ["Chest", ["upper_body"]],
		["Belly", ["lower_body"]], ["Arms", ["upper_arm", "lower_arm"]], ["Hands", ["hand"]],
		["Legs", ["upper_leg", "lower_leg"]], ["Feet", ["foot"]]]
const BAR_MAX := 80.0                  # cutting protection that fills a bar
const BAR_W := 90.0                    # bar length in pixels
const RATE_BUDGET_MS := 7.0            # practice duels per frame (milliseconds)

var design: Dictionary = {}            # the design being edited (a copy; saved on every change)
var view: RetroView
var world: Node3D
var cam: OrbitCamera
var model: FighterModel
var soldier: Soldier
var rater: DesignRater = null
var clock := 0.0
var _swing_n := 0
var _delete_armed := false

var list_box: VBoxContainer
var list_buttons := {}                 # design id -> Button
var name_edit: LineEdit
var base_option: OptionButton
var base_label: Label
var weapon_option: OptionButton
var weapon_mat: OptionButton
var shield_option: OptionButton
var slot_options := {}                 # slot id -> OptionButton
var slot_mats := {}                    # slot id -> OptionButton (metal pieces only)
var piece_info: RichTextLabel
var bars := {}                         # area label -> [ColorRect, Label]
var overall_label: RichTextLabel
var weapon_label: RichTextLabel
var price_label: RichTextLabel
var rate_bar: ProgressBar
var delete_button: Button
var back_button: Button
var saved_label: Label
var _saved_fade := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Engine.time_scale = 1.0
	view = RetroView.new()
	add_child(view)
	world = Node3D.new()
	world.name = "World"
	view.viewport.add_child(world)
	world.add_child(Arena.new())
	cam = OrbitCamera.new()
	world.add_child(cam)
	# The fighter stands a little above the middle of the screen, between the panels.
	cam.target = Vector3(0, 0.64, 0)
	cam.distance = 2.6
	cam.min_distance = 1.2
	cam.max_distance = 7.0
	cam.pitch = -6.0
	cam.yaw = 205.0
	cam.auto_turn = 9.0
	cam.make_current()
	# A lantern next to the camera, so the fighter is never in the dark.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.6, 0.5, 0.2)
	lamp.omni_range = 7.0
	lamp.light_energy = 1.1
	lamp.light_color = Color(1.0, 0.88, 0.72)
	cam.add_child(lamp)
	_build_ui()
	if Designs.all().is_empty():
		Designs.add(Designs.standard("swordsman", 11))
	select(Designs.key_of(Designs.all()[0]))


# ============================================================ designs

## Opens a design for editing.
func select(key: String) -> void:
	var d := Designs.find(key)
	if d.is_empty():
		return
	design = d.duplicate(true)
	_delete_armed = false
	delete_button.text = "Delete"
	_fill_list()
	_show_design()
	_gear_changed(false)


func new_design() -> void:
	if Designs.all().size() >= Designs.MAX_DESIGNS:
		_note("You have %d designs, the most there can be. Delete one first." % Designs.MAX_DESIGNS)
		return
	var base: String = design.get("base", "swordsman")
	var d := Designs.standard(base, randi() % 100000)
	d["name"] = _unique_name(d["name"])
	d = Designs.add(d)
	select(Designs.key_of(d))


func copy_design() -> void:
	if design.is_empty() or Designs.all().size() >= Designs.MAX_DESIGNS:
		return
	var d := design.duplicate(true)
	d["name"] = _unique_name(str(design["name"]).left(21) + " (copy)")
	d = Designs.add(d)
	select(Designs.key_of(d))


## Two clicks, so nobody loses a design by accident.
func delete_design() -> void:
	if not _delete_armed:
		_delete_armed = true
		delete_button.text = "Sure? Click again"
		return
	Designs.remove(Designs.key_of(design))
	rater = null
	if Designs.all().is_empty():
		Designs.add(Designs.standard(design["base"], randi() % 100000))
	select(Designs.key_of(Designs.all()[0]))


func _unique_name(want: String) -> String:
	var taken := {}
	for d in Designs.all():
		taken[d["name"]] = true
	if not taken.has(want):
		return want
	var n := 2
	while taken.has("%s %d" % [want, n]):
		n += 1
	return "%s %d" % [want, n]


## Saves the design being edited.
func _save() -> void:
	Designs.store(design)
	design = Designs.find(Designs.key_of(design)).duplicate(true)
	_saved_fade = 1.6


# ============================================================ changing gear

func set_base(type_id: String) -> void:
	var old_default := "My " + str(Campaign.UNITS[design["base"]]["name"]).to_lower()
	if design["name"] == old_default:
		design["name"] = _unique_name("My " + str(Campaign.UNITS[type_id]["name"]).to_lower())
		name_edit.text = design["name"]
	design["base"] = type_id
	base_option.select(BASE_TYPES.find(type_id))
	_base_text()
	_gear_changed()
	var b: Button = list_buttons.get(int(design["id"]))
	if b != null:
		b.text = design["name"]


func set_weapon(weapon_id: String) -> void:
	design["weapon"] = weapon_id
	var mats := Designs.weapon_materials(weapon_id)
	if not mats.is_empty() and not design["weapon_material"] in mats:
		design["weapon_material"] = "iron" if "iron" in mats else mats[0]
	if weapon_id != "" and WeaponData.WEAPONS[weapon_id]["two_handed"]:
		design["shield"] = ""
	_show_gear()
	_gear_changed()
	piece_info.text = _weapon_info(weapon_id)


func set_weapon_material(mat: String) -> void:
	design["weapon_material"] = mat
	_show_gear()
	_gear_changed()
	piece_info.text = _weapon_info(design["weapon"])


func set_shield(shield_id: String) -> void:
	design["shield"] = shield_id
	_gear_changed()
	piece_info.text = _shield_info(shield_id)


## Puts a piece in a slot ("" takes the slot's piece off).
func set_piece(slot: String, piece_id: String) -> void:
	if piece_id == "":
		design["armour"].erase(slot)
	else:
		var old = design["armour"].get(slot)
		var mat := ""
		if ArmorData.ARMOR[piece_id]["metal"]:
			mat = old[1] if old != null and old[1] in Designs.METALS else "iron"
		design["armour"][slot] = [piece_id, mat]
	_show_gear()
	_gear_changed()
	piece_info.text = _piece_info(piece_id, design["armour"].get(slot, ["", ""])[1]) if piece_id != "" else ""


func set_piece_material(slot: String, mat: String) -> void:
	var e = design["armour"].get(slot)
	if e == null:
		return
	design["armour"][slot] = [e[0], mat]
	_show_gear()
	_gear_changed()
	piece_info.text = _piece_info(e[0], mat)


func standard_gear() -> void:
	Designs.apply_standard_gear(design)
	_show_gear()
	_gear_changed()
	piece_info.text = "[color=#8a8072]The gear %s usually carry.[/color]" % str(Campaign.UNITS[design["base"]]["name"]).to_lower()


func new_face() -> void:
	design["face"] = randi() % 100000
	_save()
	_rebuild_model()


## After any change: save, redress the fighter, update the numbers and
## start measuring the price again.
func _gear_changed(save := true) -> void:
	if save:
		design.erase("cost")
		_save()
	_rebuild_model()
	_update_stats()
	if design.has("cost"):
		rater = null
	else:
		rater = DesignRater.new(design.duplicate(true))
	_update_price()


func _rebuild_model() -> void:
	if model != null:
		model.queue_free()
	soldier = Designs.preview_soldier(design)
	model = FighterModel.new()
	world.add_child(model)
	model.build(soldier)
	model.update(clock, 0.0)


func swing() -> void:
	if model == null:
		return
	var weapon: String = design["weapon"]
	var type := "edge"
	if weapon != "":
		var attacks: Array = WeaponData.WEAPONS[weapon]["attacks"]
		type = attacks[_swing_n % attacks.size()]["type"]
	_swing_n += 1
	model.attack(Poses.attack_style(weapon, type), clock + Poses.WINDUP)


func block() -> void:
	if model != null:
		model.defend("block" if model.has_shield() else "parry", clock + 0.12)


func try_in_duel() -> void:
	Designs.duel_request = [Designs.key_of(design), "random"]
	Designs.from_armoury = true
	get_tree().change_scene_to_file("res://scenes/duel.tscn")


func go_back() -> void:
	if Designs.resume_level >= 0:
		get_tree().change_scene_to_file("res://scenes/campaign.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


# ============================================================ every frame

func _process(delta: float) -> void:
	clock += delta
	if model != null:
		model.update(clock, delta)
	if rater != null and not rater.done:
		if rater.run(RATE_BUDGET_MS):
			_rated(rater)
		else:
			rate_bar.value = rater.progress() * 100.0
	if _saved_fade > 0.0:
		_saved_fade -= delta
		saved_label.modulate.a = clampf(_saved_fade, 0.0, 1.0)


## The practice duels are done: keep the price with the design.
func _rated(r: DesignRater) -> void:
	if Designs.key_of(r.design) != Designs.key_of(design):
		return
	for k in ["cost", "win", "base_win", "stamp"]:
		design[k] = r.design[k]
	Designs.store(design)
	_update_price()


## Measures the price right now (the tests use this instead of waiting).
func finish_rating() -> void:
	if rater != null and not rater.done:
		rater.run(1.0e9)
		_rated(rater)


# ============================================================ showing the design

func _fill_list() -> void:
	for c in list_box.get_children():
		c.queue_free()
	list_buttons = {}
	for d in Designs.all():
		var b := Button.new()
		b.text = d["name"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.custom_minimum_size = Vector2(250, 0)
		b.tooltip_text = Designs.shop_text(d)
		b.pressed.connect(select.bind(Designs.key_of(d)))
		if int(d["id"]) == int(design.get("id", -1)):
			b.modulate = GOLD
		list_box.add_child(b)
		list_buttons[int(d["id"])] = b


func _show_design() -> void:
	name_edit.text = design["name"]
	base_option.select(BASE_TYPES.find(design["base"]))
	_base_text()
	_show_gear()


func _base_text() -> void:
	var t: Dictionary = UnitTypes.TYPES[design["base"]]
	var st: Dictionary = t["stats"]
	var sk: Dictionary = t["skills"]
	var build: Array[String] = []
	var grades := [[st["strength"], "very strong", "strong", "weak"], [st["agility"], "very quick", "quick", "clumsy"],
			[st["toughness"], "very tough", "tough", "frail"]]
	for g in grades:
		var mid := (float(g[0][0]) + float(g[0][1])) * 0.5
		var word := Soldier._grade(mid, g[1], g[2], g[3])
		if word != "":
			build.append(word)
	var u: Dictionary = Campaign.UNITS[design["base"]]
	base_label.text = "%s. Weapon skill %s to %s, dodging %s to %s. A regiment is %d soldiers." % [
			_cap(", ".join(build)) if not build.is_empty() else "Average build",
			Soldier.skill_name(int(sk["weapon"][0])), Soldier.skill_name(int(sk["weapon"][1])),
			Soldier.skill_name(int(sk["dodge"][0])), Soldier.skill_name(int(sk["dodge"][1])), u["count"]]


## Sets every gear list to what the design wears.
func _show_gear() -> void:
	weapon_option.select(0 if design["weapon"] == "" else WEAPON_ORDER.find(design["weapon"]) + 1)
	_fill_materials(weapon_mat, Designs.weapon_materials(design["weapon"]), design["weapon_material"])
	var two: bool = design["weapon"] != "" and WeaponData.WEAPONS[design["weapon"]]["two_handed"]
	var shields := ArmorData.SHIELDS.keys()
	shield_option.select(0 if design["shield"] == "" else shields.find(design["shield"]) + 1)
	shield_option.disabled = two
	shield_option.tooltip_text = "Two-handed weapons leave no hand free for a shield." if two else ""
	for s in Designs.ARMOUR_SLOTS:
		var opt: OptionButton = slot_options[s["id"]]
		var e = design["armour"].get(s["id"])
		opt.select(0 if e == null else (s["pieces"] as Array).find(e[0]) + 1)
		var metal: bool = e != null and ArmorData.ARMOR[e[0]]["metal"]
		_fill_materials(slot_mats[s["id"]], Designs.METALS if metal else [], e[1] if metal else "")


func _fill_materials(opt: OptionButton, mats: Array, current: String) -> void:
	opt.clear()
	for m in mats:
		opt.add_item(MaterialData.MATERIALS[m]["name"])
		opt.set_item_metadata(opt.item_count - 1, m)
	opt.visible = mats.size() > 0
	opt.disabled = mats.size() < 2
	var k := mats.find(current)
	if k >= 0:
		opt.select(k)


func _update_stats() -> void:
	for a in AREAS:
		var total := 0.0
		for tmpl in a[1]:
			total += _cut_protection(tmpl)
		var v: float = total / (a[1] as Array).size()
		var bar: ColorRect = bars[a[0]][0]
		var num: Label = bars[a[0]][1]
		bar.size.x = BAR_W * clampf(v / BAR_MAX, 0.0, 1.0)
		bar.color = Color(0.45, 0.47, 0.52).lerp(Color(0.86, 0.89, 0.96), clampf(v / BAR_MAX, 0.0, 1.0)) if v > 0.0 else Color(0.3, 0.2, 0.15)
		num.text = "%d" % int(round(v))
	var qa: Dictionary = soldier.quick_armor
	var dodge := soldier.armor_dodge_penalty()
	overall_label.text = "[color=#8a8072]Whole body, on average:[/color] stops [b]%d[/b] cutting and [b]%d[/b] piercing force, lets [b]%d%%[/b] of a crushing blow through. Dodging [color=%s]-%d%%[/color]." % [
			int(round(qa["edge"])), int(round(qa["pierce"])), int(round(qa["blunt"] * 100.0)),
			"#e0644a" if dodge >= 0.1 else "#dccfb4", int(round(dodge * 100.0))]
	weapon_label.text = _weapon_line(design["weapon"])


## Average cutting force stopped on a body part template (gaps counted).
func _cut_protection(template: String) -> float:
	var v := 0.0
	for piece in soldier.armor:
		var ad: Dictionary = ArmorData.ARMOR[piece["id"]]
		var c: float = ad["covers"].get(template, 0.0)
		if c <= 0.0:
			continue
		var mult := 1.0
		if ad["metal"]:
			mult = float(MaterialData.MATERIALS[piece["material"]]["armor"])
		v += c * float(ad["cut"]) * mult
	return v


func _update_price() -> void:
	var u: Dictionary = Campaign.UNITS[design["base"]]
	var plural := str(u["name"]).to_lower()
	if design.has("cost"):
		var c := int(design["cost"])
		var std := int(u["cost"])
		var col := "#dccfb4"
		if c > std:
			col = "#e0644a"
		elif c < std:
			col = "#8fc46a"
		price_label.text = "[b][color=#e0a44a]Campaign price:[/color] [color=%s]%d gold[/color][/b] for %d soldiers\n[color=#8a8072]Standard %s: %d gold.[/color]\n[color=#8a8072]They win[/color] %d%% [color=#8a8072]of practice duels against a mixed army (standard %s: %d%%).[/color]" % [
				col, c, u["count"], plural, std, int(round(float(design["win"]) * 100.0)), plural,
				int(round(float(design["base_win"]) * 100.0))]
		rate_bar.visible = false
	else:
		price_label.text = "[b][color=#e0a44a]Campaign price:[/color] measuring...[/b]\n[color=#8a8072]%d practice duels against a mixed army decide the price.[/color]" % DesignRater.DUELS
		rate_bar.visible = true
		rate_bar.value = 0.0


func _weapon_line(weapon_id: String) -> String:
	if weapon_id == "":
		return "[color=#8a8072]Weapon:[/color] bare hands (punches, kicks and bites)."
	var wd: Dictionary = WeaponData.WEAPONS[weapon_id]
	var kinds: Array[String] = []
	for a in wd["attacks"]:
		kinds.append("%s %d%%" % [a["noun"], int(a["chance"])])
	var reaches: Array[String] = ["", "short", "medium", "long"]
	var reach: String = reaches[clampi(int(wd["reach"]), 1, 3)]
	return "[color=#8a8072]Weapon:[/color] %s: %s. %s reach, %.1f s between blows, %s." % [
			Designs.weapon_text(design), ", ".join(kinds), _cap(reach), float(wd["speed"]) * Battle.TICK_SECONDS,
			"two hands" if wd["two_handed"] else "one hand"]


func _weapon_info(weapon_id: String) -> String:
	if weapon_id == "":
		return "[color=#8a8072]No weapon: they fight with their fists. Not a good idea.[/color]"
	var wd: Dictionary = WeaponData.WEAPONS[weapon_id]
	var mat: Dictionary = MaterialData.MATERIALS[design["weapon_material"]]
	var types := {}
	for a in wd["attacks"]:
		types[a["type"]] = true
	var bits: Array[String] = []
	if types.has("edge"):
		bits.append("edges cut limbs off")
	if types.has("pierce"):
		bits.append("points go deep and find organs")
	if types.has("blunt"):
		bits.append("blunt blows break bones through armour")
	return "[color=#e0a44a]%s[/color] [color=#8a8072](%s kg): %s. %s: edge x%.2f, weight of blows x%.2f.[/color]" % [
			_cap(Designs.weapon_text(design)), str(wd["weight"]), ", ".join(bits), _cap(str(mat["name"])),
			float(mat["edge"]), float(mat["blunt"])]


func _shield_info(shield_id: String) -> String:
	if shield_id == "":
		return "[color=#8a8072]No shield: a free hand, but nothing to block with.[/color]"
	var sd: Dictionary = ArmorData.SHIELDS[shield_id]
	return "[color=#e0a44a]%s[/color] [color=#8a8072]lets them block blows (+%d%% on top of their shield skill).[/color]" % [
			_cap(str(sd["name"])), int(round(float(sd["block"]) * 100.0))]


func _piece_info(piece_id: String, mat: String) -> String:
	var ad: Dictionary = ArmorData.ARMOR[piece_id]
	var mult := float(MaterialData.MATERIALS[mat]["armor"]) if ad["metal"] else 1.0
	var parts: Array[String] = []
	for tmpl in ad["covers"]:
		parts.append("%s %d%%" % [str(tmpl).replace("_", " "), int(round(float(ad["covers"][tmpl]) * 100.0))])
	return "[color=#e0a44a]%s[/color] [color=#8a8072]stops %d cutting and %d piercing force, softens blows by %d%%. Covers %s. Dodging -%d%%.[/color]" % [
			_cap(Designs.piece_text(piece_id, mat)), int(round(float(ad["cut"]) * mult)),
			int(round(float(ad["pierce"]) * mult)), int(round(float(ad["blunt_absorb"]) * 100.0)),
			", ".join(parts), int(round(float(ad["dodge_penalty"]) * 100.0))]


func _note(text: String) -> void:
	piece_info.text = "[color=#e0644a]%s[/color]" % text


# ============================================================ building the screen

func _build_ui() -> void:
	# Left: your designs and who the soldiers are.
	var left := _panel()
	left.position = Vector2(10, 10)
	left.custom_minimum_size = Vector2(290, 0)
	add_child(left)
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 5)
	left.add_child(lc)
	_label(lc, "Armoury", GOLD, 26)
	var sub := _label(lc, "Put together your own regiments. They are saved by themselves and appear in the campaign shop.", DIM, 12)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(270, 0)
	_label(lc, "Your designs", TEXT, 15)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(270, 116)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lc.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 2)
	scroll.add_child(list_box)
	var lrow := HBoxContainer.new()
	lc.add_child(lrow)
	_button(lrow, "New", new_design).tooltip_text = "A new design with the usual gear of the soldiers picked below."
	_button(lrow, "Copy", copy_design)
	delete_button = _button(lrow, "Delete", delete_design)
	lc.add_child(HSeparator.new())
	_label(lc, "Name", TEXT, 13)
	name_edit = LineEdit.new()
	name_edit.max_length = 28
	name_edit.custom_minimum_size = Vector2(270, 0)
	name_edit.text_changed.connect(func(t: String) -> void:
		if t.strip_edges() == "":
			return
		design["name"] = t.strip_edges()
		_save()
		var b: Button = list_buttons.get(int(design["id"]))
		if b != null:
			b.text = design["name"])
	name_edit.text_submitted.connect(func(_t: String) -> void: name_edit.release_focus())
	lc.add_child(name_edit)
	_label(lc, "Soldiers (build and training)", TEXT, 13)
	base_option = OptionButton.new()
	base_option.focus_mode = Control.FOCUS_NONE
	for t in BASE_TYPES:
		base_option.add_item(Campaign.UNITS[t]["name"])
	base_option.item_selected.connect(func(i: int) -> void: set_base(BASE_TYPES[i]))
	lc.add_child(base_option)
	base_label = _label(lc, "", DIM, 12)
	base_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	base_label.custom_minimum_size = Vector2(270, 0)
	_button(lc, "Give them their usual gear", standard_gear)
	lc.add_child(HSeparator.new())
	price_label = RichTextLabel.new()
	price_label.bbcode_enabled = true
	price_label.fit_content = true
	price_label.custom_minimum_size = Vector2(270, 0)
	price_label.add_theme_font_size_override("normal_font_size", 13)
	price_label.add_theme_font_size_override("bold_font_size", 15)
	price_label.add_theme_color_override("default_color", TEXT)
	lc.add_child(price_label)
	rate_bar = ProgressBar.new()
	rate_bar.custom_minimum_size = Vector2(270, 6)
	rate_bar.show_percentage = false
	lc.add_child(rate_bar)

	# Right: the gear, slot by slot, and how well it protects.
	var right := _panel()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN     # if it ever gets wider, it grows to the left
	right.offset_left = -10 - 350
	right.offset_right = -10
	right.offset_top = 10
	right.custom_minimum_size = Vector2(350, 0)
	add_child(right)
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 3)
	right.add_child(rc)
	var title_row := HBoxContainer.new()
	rc.add_child(title_row)
	_label(title_row, "Gear", GOLD, 20)
	saved_label = _label(title_row, "   saved", GOOD, 12)
	saved_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	saved_label.modulate.a = 0.0
	weapon_option = OptionButton.new()
	weapon_option.add_item("bare hands")
	for w in WEAPON_ORDER:
		var wd: Dictionary = WeaponData.WEAPONS[w]
		weapon_option.add_item(str(wd["name"]) + (" (2 hands)" if wd["two_handed"] else ""))
	weapon_option.item_selected.connect(func(i: int) -> void: set_weapon("" if i == 0 else WEAPON_ORDER[i - 1]))
	weapon_mat = OptionButton.new()
	weapon_mat.item_selected.connect(func(i: int) -> void: set_weapon_material(weapon_mat.get_item_metadata(i)))
	_gear_row(rc, "Weapon", weapon_option, weapon_mat)
	shield_option = OptionButton.new()
	shield_option.add_item("none")
	for sh in ArmorData.SHIELDS:
		shield_option.add_item(ArmorData.SHIELDS[sh]["name"])
	shield_option.item_selected.connect(func(i: int) -> void:
		set_shield("" if i == 0 else ArmorData.SHIELDS.keys()[i - 1]))
	_gear_row(rc, "Shield", shield_option, null)
	for s in Designs.ARMOUR_SLOTS:
		var slot: String = s["id"]
		var opt := OptionButton.new()
		opt.add_item("none")
		for p in s["pieces"]:
			opt.add_item(ArmorData.ARMOR[p]["name"])
			opt.set_item_tooltip(opt.item_count - 1, _plain(_piece_info(p, "steel")))
		opt.item_selected.connect(func(i: int) -> void:
			set_piece(slot, "" if i == 0 else s["pieces"][i - 1]))
		var mat := OptionButton.new()
		mat.item_selected.connect(func(i: int) -> void: set_piece_material(slot, mat.get_item_metadata(i)))
		_gear_row(rc, s["name"], opt, mat)
		slot_options[slot] = opt
		slot_mats[slot] = mat
	piece_info = RichTextLabel.new()
	piece_info.bbcode_enabled = true
	piece_info.fit_content = true
	piece_info.custom_minimum_size = Vector2(334, 50)
	piece_info.add_theme_font_size_override("normal_font_size", 12)
	piece_info.add_theme_font_size_override("bold_font_size", 12)
	piece_info.add_theme_color_override("default_color", TEXT)
	piece_info.text = "[color=#8a8072]Pick a piece from a list to put it on. Hover over a piece in a list to see what it does.[/color]"
	rc.add_child(piece_info)
	rc.add_child(HSeparator.new())
	var prot := _label(rc, "Protection: cutting force stopped (gaps counted)", TEXT, 12)
	prot.add_theme_color_override("font_color", DIM)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	rc.add_child(cols)
	for half in 2:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 1)
		cols.add_child(col)
		for k in range(half * 4, half * 4 + 4):
			var a: Array = AREAS[k]
			var row := HBoxContainer.new()
			col.add_child(row)
			var l := _label(row, a[0], DIM, 12)
			l.custom_minimum_size = Vector2(44, 0)
			var back := ColorRect.new()
			back.color = Color(0.16, 0.12, 0.1)
			back.custom_minimum_size = Vector2(BAR_W, 9)
			back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(back)
			var fill := ColorRect.new()
			fill.size = Vector2(0, 9)
			back.add_child(fill)
			var num := _label(row, "0", TEXT, 12)
			num.custom_minimum_size = Vector2(24, 0)
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			bars[a[0]] = [fill, num]
	overall_label = _rich(rc, 334, 12)

	# Bottom middle: the weapon and the buttons.
	var bottom := _panel()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.position = Vector2(310, -10 - 100)
	bottom.custom_minimum_size = Vector2(600, 100)
	add_child(bottom)
	var bc := VBoxContainer.new()
	bc.add_theme_constant_override("separation", 3)
	bottom.add_child(bc)
	weapon_label = _rich(bc, 584, 13)
	var brow := HBoxContainer.new()
	bc.add_child(brow)
	_button(brow, "Swing", swing).tooltip_text = "Shows one of the weapon's attacks (Space)."
	_button(brow, "Block", block)
	_button(brow, "New face", new_face).tooltip_text = "Another face for the fighter shown here. In battle every soldier has his own face anyway."
	_button(brow, "Try in a duel", try_in_duel).tooltip_text = "Watch one of these soldiers fight a random soldier in the arena."
	back_button = _button(brow, "Back to the campaign" if Designs.resume_level >= 0 else "Menu", go_back)
	_label(bc, "Right-drag: turn the camera   Wheel: zoom   Space: swing   Esc: back", DIM, 11)


func _gear_row(parent: Control, label: String, opt: OptionButton, mat: OptionButton) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var l := _label(row, label, TEXT, 13)
	l.custom_minimum_size = Vector2(76, 0)
	opt.focus_mode = Control.FOCUS_NONE
	opt.clip_text = true
	opt.custom_minimum_size = Vector2(160, 0)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item = false
	row.add_child(opt)
	if mat != null:
		mat.focus_mode = Control.FOCUS_NONE
		mat.clip_text = true
		mat.custom_minimum_size = Vector2(80, 0)
		mat.fit_to_longest_item = false
		row.add_child(mat)
	else:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(80, 0)
		row.add_child(gap)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.055, 0.045, 0.86)
	sb.border_color = Color(0.3, 0.22, 0.14, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _label(parent: Control, text: String, colour: Color, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _rich(parent: Control, width: float, font: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.custom_minimum_size = Vector2(width, 0)
	r.add_theme_font_size_override("normal_font_size", font)
	r.add_theme_font_size_override("bold_font_size", font)
	r.add_theme_color_override("default_color", TEXT)
	parent.add_child(r)
	return r


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)


static func _plain(bb: String) -> String:
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	return re.sub(bb, "", true)


func _gui_input(event: InputEvent) -> void:
	if cam.handle_input(event):
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if name_edit.has_focus():
		return
	match k.keycode:
		KEY_SPACE:
			swing()
		KEY_P:
			view.pixel_size = 1 + view.pixel_size % 4
		KEY_ESCAPE:
			go_back()
