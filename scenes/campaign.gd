extends "res://scenes/battle.gd"
## Step 4: the autobattler campaign.
##
## Pick a battle, buy regiments with the gold you are given, place them on your
## side of the field, press Fight and watch the dice decide. Win to unlock the
## next battle (and earn a medal for how many of your soldiers are still
## standing); lose, change your army and try again.
##
## The battle itself is the Step 3 battle scene (this script extends it), so
## soldiers near the camera are still drawn in full and sliced.

enum Phase { LEVELS, PLAN, FIGHT }

const SAVE_PATH := "user://campaign.cfg"
const MEDAL_NAMES := ["", "Bronze", "Silver", "Gold"]
const MEDAL_COLOURS := ["#8a8072", "#c08050", "#c8c8d0", "#e0a44a"]
const FIELD_HALF := Vector2(52.0, 58.0)    # size of the field around both armies

var phase := Phase.LEVELS
var level := 0
var placed: Array = []                     # your regiments: [{type, centre, seed}]
var held = null                            # regiment in hand: {type, seed, from_centre} or null
var gold_left := 0
var attempt := 0
var unlocked := 1                          # how many battles are open
var medals := {}                           # level -> 1 bronze, 2 silver, 3 gold
var saved_plans := {}                      # level -> [[type, x, z, seed], ...]
var save_enabled := true                   # tests switch this off
var last_medal := 0
var _next_seed := 1
var _zone_mesh: MeshInstance3D
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _right_down := Vector2.ZERO
var _labels_layer: Control
var _labels: Array = []                    # [Label, Vector3]
var _idle_clock := 0.0

var levels_panel: PanelContainer
var levels_box: VBoxContainer
var shop_panel: PanelContainer
var gold_label: Label
var shop_buttons := {}                     # unit type or design key -> Button
var shop_tabs: Array = []                  # the two tab buttons
var shop_pages: Array = []                 # the two lists (regiments, your designs)
var plan_info_panel: PanelContainer
var plan_info: RichTextLabel
var plan_bar: PanelContainer
var fight_button: Button
var result_panel: PanelContainer
var result_label: RichTextLabel
var next_button: Button
var top_box: Control


func _ready() -> void:
	keep_field = true
	side_names = ["You", "Enemy"]
	seed_value = 1
	_load_progress()
	_setup_world()
	_build_ui()
	_build_campaign_ui()
	field = Battlefield.new()
	world.add_child(field)
	field.build(FIELD_HALF.x, FIELD_HALF.y, 7)
	_make_zone_and_ghost()
	if Designs.resume_level >= 0:
		# Back from the Armoury: straight to the battle you were planning.
		var lvl := Designs.resume_level
		Designs.resume_level = -1
		start_plan(lvl)
		show_shop_tab(1)
	else:
		show_levels()


# ============================================================ phases

## The list of battles.
func show_levels() -> void:
	phase = Phase.LEVELS
	held = null
	_clear()
	_fill_levels()
	cam.follow = Callable()
	cam.auto_goal = null
	cam.limit = 120.0
	cam.target = Vector3(0, 0, 0)
	cam.distance = 70.0
	cam.pitch = -32.0
	_show_phase_ui()


## Planning: buy and place regiments for battle `n`.
func start_plan(n: int) -> void:
	level = clampi(n, 0, Campaign.LEVELS.size() - 1)
	placed = []
	for e in saved_plans.get(level, []):
		if Campaign.has_unit(e[0]):
			placed.append({"type": e[0], "centre": Vector2(e[1], e[2]), "seed": int(e[3])})
	_next_seed = 1
	for o in placed:
		_next_seed = maxi(_next_seed, int(o["seed"]) + 1)
	attempt = 0
	_enter_plan()
	cam.follow = Callable()
	cam.auto_goal = null
	cam.target = Vector3(0, 0, 9)
	cam.yaw = 0.0
	cam.pitch = -40.0
	cam.distance = 60.0


## Back to planning with the army you had (after a battle, or to change it).
func back_to_plan() -> void:
	_enter_plan()


func _enter_plan() -> void:
	phase = Phase.PLAN
	held = null
	paused = false
	gold_left = int(Campaign.LEVELS[level]["gold"]) - Campaign.cost_of(placed)
	if gold_left < 0:
		# Prices changed since this army was saved: start afresh.
		placed = []
		gold_left = int(Campaign.LEVELS[level]["gold"])
	_build_preview()
	_show_phase_ui()


## Fight with the army on the field. new_attempt = false replays the last battle.
func start_fight(new_attempt := true) -> void:
	if placed.is_empty():
		return
	if new_attempt:
		attempt += 1
	held = null
	seed_value = 1000 + level * 977 + attempt * 31
	_save_plan()
	phase = Phase.FIGHT
	_clear()
	UnitFactory._next_id = 1
	var made := _make_armies()
	_begin(made["armies"], made["plan"])
	_show_phase_ui()


# ============================================================ overrides of the battle scene

func start_battle() -> void:
	# "Replay" and R: the same battle again, same army, same dice.
	start_fight(false)


func _make_armies() -> Dictionary:
	var mine := Campaign.build(placed, 0)
	var theirs := Campaign.build(Campaign.enemy_regiments(level), 1)
	return {"armies": [mine["soldiers"], theirs["soldiers"]], "plan": {0: mine["plan"], 1: theirs["plan"]}}


func _place_camera(_half_w: float, _half_d: float) -> void:
	cam.limit = 120.0
	cam.target = Vector3(0, 0, 8)
	cam.yaw = 0.0
	cam.pitch = -30.0
	cam.distance = 52.0


func _intro_text(armies: Array) -> String:
	var lv: Dictionary = Campaign.LEVELS[level]
	return "[color=#e0a44a]Battle %d: %s.[/color] Your %d soldiers against %d. Zoom in close to see the soldiers near the middle of the screen fight in full detail." % [
			level + 1, lv["name"], armies[0].size(), armies[1].size()]


func _process(delta: float) -> void:
	if phase == Phase.FIGHT:
		super(delta)
		return
	_idle_clock += delta
	if crowd != null:
		crowd.frame(_idle_clock, 0.0)
	if phase == Phase.LEVELS:
		cam.yaw += 3.0 * delta
	ring.visible = false
	_update_ghost()
	_update_labels()


func _show_result() -> void:
	var c := fb.census()
	var won := fb.result == 0
	var mine := 0
	for i in fb.count:
		if fb.side_of[i] == 0:
			mine += 1
	var standing := float(c[0][0]) / maxf(1.0, mine)
	last_medal = 0
	if won:
		last_medal = 3 if standing >= 0.6 else (2 if standing >= 0.35 else 1)
		unlocked = maxi(unlocked, mini(level + 2, Campaign.LEVELS.size()))
		medals[level] = maxi(int(medals.get(level, 0)), last_medal)
		_save_progress()
	var lv: Dictionary = Campaign.LEVELS[level]
	var t := "[center]"
	if won:
		t += "[font_size=30][color=#e0a44a][b]Victory![/b][/color][/font_size]\n"
		t += "[color=%s]%s medal[/color]: %d%% of your soldiers are still standing.\n" % [
				MEDAL_COLOURS[last_medal], MEDAL_NAMES[last_medal], int(round(standing * 100.0))]
		if last_medal < 3:
			t += "[color=#8a8072](%s medal: more than %d%% still standing.)[/color]\n" % [
					MEDAL_NAMES[last_medal + 1], 60 if last_medal == 2 else 35]
	elif fb.result == 1:
		t += "[font_size=30][color=#e0644a][b]Defeat[/b][/color][/font_size]\n"
		t += "Try other regiments, or place them differently. The dice also play their part.\n"
	else:
		t += "[font_size=30][b]Nobody wins[/b][/font_size]\n"
	t += "Battle %d, %s, over after %d:%02d.\n" % [level + 1, lv["name"], int(fb.time) / 60, int(fb.time) % 60]
	t += "[color=#e0644a]Your army[/color]: %d standing, %d down, %d dead.\n" % [c[0][0], c[0][1], c[0][2]]
	t += "[color=#6f93e0]Enemy[/color]: %d standing, %d down, %d dead.\n" % [c[1][0], c[1][1], c[1][2]]
	t += "[color=#8a8072]%d limbs cut off, %d heads.[/color][/center]" % [fb.resolver.stats["severed"], fb.resolver.stats["decapitations"]]
	result_label.text = t
	next_button.visible = won and level + 1 < Campaign.LEVELS.size()
	result_panel.visible = true
	if won and level + 1 >= Campaign.LEVELS.size():
		_log("[color=#e0a44a]You have won the whole campaign![/color]")


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match phase:
		Phase.FIGHT:
			match k.keycode:
				KEY_SPACE:
					toggle_pause()
				KEY_R:
					start_fight(false)
				KEY_C:
					toggle_auto()
				KEY_P:
					view.pixel_size = 1 + view.pixel_size % 4
				KEY_ESCAPE:
					if following >= 0:
						following = -1
						cam.follow = Callable()
		Phase.PLAN:
			match k.keycode:
				KEY_ESCAPE:
					if held != null:
						_cancel_held()
					else:
						show_levels()
				KEY_ENTER, KEY_KP_ENTER:
					start_fight()
				KEY_P:
					view.pixel_size = 1 + view.pixel_size % 4
		Phase.LEVELS:
			if k.keycode == KEY_ESCAPE:
				_to_menu()


func _gui_input(event: InputEvent) -> void:
	if phase != Phase.PLAN:
		super(event)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			# A right click (no drag) puts back or sends home; a drag turns the camera.
			if mb.pressed:
				_right_down = mb.position
			elif mb.position.distance_to(_right_down) < 6.0:
				_right_click(mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_left_click(mb.position)
			accept_event()
			return
	if cam.handle_input(event):
		accept_event()


# ============================================================ planning

## Shows both armies standing where they are placed (nothing moves yet).
func _build_preview() -> void:
	_clear()
	UnitFactory._next_id = 1
	var made := _make_armies()
	fb = FieldBattle.new(made["armies"][0], made["armies"][1], 1, made["plan"])
	fb.keep_events = false
	crowd = CrowdRenderer.new()
	world.add_child(crowd)
	crowd.setup(fb)
	from_pos = fb.pos.duplicate()
	to_pos = fb.pos.duplicate()
	from_yaw = fb.yaw.duplicate()
	to_yaw = fb.yaw.duplicate()
	seg_speed = PackedFloat32Array()
	seg_speed.resize(fb.count)
	crowd.push_step(from_pos, to_pos, from_yaw, to_yaw, seg_speed)
	running = false
	finished = false
	clock = 0.0
	alpha = 0.0
	_rebuild_labels()
	_update_shop()


func _ground_at(screen_pos: Vector2):
	var gp = cam.ground_point(view.to_view(screen_pos))
	if gp == null:
		return null
	return Vector2(snappedf(gp.x, 0.5), snappedf(gp.z, 0.5))


## Picks up a unit from the shop.
func select_unit(type_id: String) -> void:
	if held != null:
		_cancel_held()
	held = {"type": type_id, "seed": _take_seed(), "from_centre": null}
	_update_shop()


func _take_seed() -> int:
	_next_seed += 1
	return 500 + level * 1000 + _next_seed


## Puts a regiment of type_id at centre c. Returns false if it doesn't fit or
## costs more than the gold left. (The clicks use this; so do the tests.)
func place(type_id: String, c: Vector2, looks_seed := -1) -> bool:
	var cost: int = Campaign.unit(type_id)["cost"]
	if cost > gold_left or not Campaign.fits(type_id, c, placed):
		return false
	placed.append({"type": type_id, "centre": c, "seed": looks_seed if looks_seed >= 0 else _take_seed()})
	gold_left -= cost
	_build_preview()
	return true


## Sends regiment k home: its gold comes back.
func remove(k: int) -> void:
	gold_left += int(Campaign.unit(placed[k]["type"])["cost"])
	placed.remove_at(k)
	_build_preview()


func clear_army() -> void:
	held = null
	placed = []
	gold_left = int(Campaign.LEVELS[level]["gold"])
	_build_preview()


func _left_click(screen_pos: Vector2) -> void:
	var g = _ground_at(screen_pos)
	if g == null:
		return
	if held != null:
		var t: String = held["type"]
		if place(t, g, int(held["seed"])):
			var moved = held["from_centre"] != null
			held = null
			# Keep buying the same unit while there is gold for it.
			if not moved and gold_left >= int(Campaign.unit(t)["cost"]):
				held = {"type": t, "seed": _take_seed(), "from_centre": null}
			_update_shop()
		return
	var k := Campaign.regiment_at(g, placed)
	if k >= 0:
		# Pick it up to move it.
		var o: Dictionary = placed[k]
		held = {"type": o["type"], "seed": o["seed"], "from_centre": o["centre"]}
		remove(k)


func _right_click(screen_pos: Vector2) -> void:
	if held != null:
		_cancel_held()
		return
	var g = _ground_at(screen_pos)
	if g == null:
		return
	var k := Campaign.regiment_at(g, placed)
	if k >= 0:
		remove(k)


## Drops what is in hand: a moved regiment goes back where it was.
func _cancel_held() -> void:
	var h = held
	held = null
	if h != null and h["from_centre"] != null:
		if not place(h["type"], h["from_centre"], int(h["seed"])):
			_update_shop()
	else:
		_update_shop()


func _make_zone_and_ghost() -> void:
	var z := Campaign.ZONE
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var corners := [Vector3(z.position.x, 0.06, z.position.y), Vector3(z.end.x, 0.06, z.position.y),
			Vector3(z.end.x, 0.06, z.end.y), Vector3(z.position.x, 0.06, z.end.y)]
	for k in 4:
		im.surface_add_vertex(corners[k])
		im.surface_add_vertex(corners[(k + 1) % 4])
	# Dashes along the front edge, the side that faces the enemy.
	var x := z.position.x
	while x < z.end.x:
		im.surface_add_vertex(Vector3(x, 0.06, z.position.y - 0.6))
		im.surface_add_vertex(Vector3(minf(x + 1.5, z.end.x), 0.06, z.position.y - 0.6))
		x += 3.0
	im.surface_end()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.4, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_zone_mesh = MeshInstance3D.new()
	_zone_mesh.mesh = im
	_zone_mesh.material_override = m
	_zone_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_zone_mesh)
	var box := BoxMesh.new()
	box.size = Vector3(1, 0.12, 1)
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost = MeshInstance3D.new()
	_ghost.mesh = box
	_ghost.material_override = _ghost_mat
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_ghost)


func _update_ghost() -> void:
	_zone_mesh.visible = phase == Phase.PLAN
	_ghost.visible = false
	if phase != Phase.PLAN or held == null:
		return
	var g = _ground_at(get_viewport().get_mouse_position())
	if g == null:
		return
	var t: String = held["type"]
	var fp := Campaign.footprint(t)
	var ok: bool = Campaign.fits(t, g, placed) and int(Campaign.unit(t)["cost"]) <= gold_left
	_ghost.visible = true
	_ghost.position = Vector3(g.x, 0.06, g.y)
	_ghost.scale = Vector3(fp.x, 1.0, fp.y)
	_ghost_mat.albedo_color = Color(0.4, 1.0, 0.4, 0.45) if ok else Color(1.0, 0.3, 0.25, 0.45)


# ============================================================ regiment names on the field

func _rebuild_labels() -> void:
	for l in _labels:
		(l[0] as Label).queue_free()
	_labels = []
	var lists := [placed, Campaign.enemy_regiments(level)]
	for side in 2:
		for o in lists[side]:
			var u: Dictionary = Campaign.unit(o["type"])
			var l := Label.new()
			l.text = "%s\n%d" % [u["name"], u["count"]]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", 12)
			l.add_theme_constant_override("line_spacing", -4)
			l.add_theme_color_override("font_color", RED.lightened(0.3) if side == 0 else BLUE.lightened(0.3))
			l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
			l.add_theme_constant_override("shadow_offset_x", 1)
			l.add_theme_constant_override("shadow_offset_y", 1)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_labels_layer.add_child(l)
			var c: Vector2 = o["centre"]
			_labels.append([l, Vector3(c.x, 2.4, c.y)])


func _update_labels() -> void:
	var show := phase == Phase.PLAN and cam.distance < 120.0
	var vp := view.viewport.get_camera_3d()
	for e in _labels:
		var l: Label = e[0]
		var p: Vector3 = e[1]
		if not show or vp == null or vp.is_position_behind(p):
			l.visible = false
			continue
		var sp: Vector2 = vp.unproject_position(p) * float(view.stretch_shrink) + view.global_position
		l.visible = true
		l.position = sp - Vector2(l.size.x * 0.5, l.size.y)


# ============================================================ saving

func _load_progress() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	unlocked = clampi(int(cf.get_value("progress", "unlocked", 1)), 1, Campaign.LEVELS.size())
	var m = cf.get_value("progress", "medals", {})
	if m is Dictionary:
		for k in m:
			medals[int(k)] = int(m[k])
	var p = cf.get_value("progress", "plans", {})
	if p is Dictionary:
		for k in p:
			saved_plans[int(k)] = p[k]


func _save_progress() -> void:
	if not save_enabled:
		return
	var cf := ConfigFile.new()
	cf.set_value("progress", "unlocked", unlocked)
	cf.set_value("progress", "medals", medals)
	cf.set_value("progress", "plans", saved_plans)
	cf.save(SAVE_PATH)


func _save_plan() -> void:
	var list: Array = []
	for o in placed:
		var c: Vector2 = o["centre"]
		list.append([o["type"], c.x, c.y, int(o["seed"])])
	saved_plans[level] = list
	_save_progress()


func reset_progress() -> void:
	unlocked = 1
	medals = {}
	saved_plans = {}
	_save_progress()
	_fill_levels()


# ============================================================ campaign UI

func _build_campaign_ui() -> void:
	# The battle scene's own controls: "New battle..." becomes "Change army".
	new_button.text = "Change army"
	for c in new_button.pressed.get_connections():
		new_button.pressed.disconnect(c["callable"])
	new_button.pressed.connect(back_to_plan)
	replay_button.text = "Watch again"
	help_label.text = "WASD move  Q/E turn  right-drag look  wheel zoom  click a soldier to follow"
	top_box = red_label.get_parent()
	_labels_layer = Control.new()
	_labels_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_labels_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_labels_layer)
	move_child(_labels_layer, view.get_index() + 1)

	# Battle list.
	levels_panel = _panel()
	levels_panel.set_anchors_preset(Control.PRESET_CENTER)
	levels_panel.position = Vector2(-330, -300)
	levels_panel.custom_minimum_size = Vector2(660, 0)
	add_child(levels_panel)
	levels_box = VBoxContainer.new()
	levels_box.add_theme_constant_override("separation", 6)
	levels_panel.add_child(levels_box)

	# Shop on the left, with two tabs: the regiments, and your own designs
	# from the Armoury.
	shop_panel = _panel()
	shop_panel.position = Vector2(10, 10)
	shop_panel.custom_minimum_size = Vector2(300, 0)
	add_child(shop_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	shop_panel.add_child(col)
	_label(col, "Your army", GOLD, 18)
	gold_label = _label(col, "", TEXT, 15)
	var tabs := HBoxContainer.new()
	col.add_child(tabs)
	shop_tabs = [_button(tabs, "Regiments", show_shop_tab.bind(0)),
			_button(tabs, "Your designs (%d)" % Designs.all().size(), show_shop_tab.bind(1))]
	for k in 2:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 4)
		col.add_child(page)
		shop_pages.append(page)
	for t in Campaign.UNITS:
		_shop_entry(shop_pages[0], t)
	for d in Designs.all():
		_shop_entry(shop_pages[1], Designs.key_of(d))
	var none := Label.new()
	none.text = "Make your own regiments in the Armoury: pick their weapons, shields and armour, and they show up here with a price of their own." if Designs.all().is_empty() \
			else "Change or add designs in the Armoury. Your army here is kept."
	none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	none.custom_minimum_size = Vector2(290, 0)
	none.add_theme_font_size_override("font_size", 12)
	none.add_theme_color_override("font_color", TEXT if Designs.all().is_empty() else DIM)
	shop_pages[1].add_child(none)
	_button(shop_pages[1], "Open the Armoury", open_armoury)
	show_shop_tab(0)

	# What this battle is about, along the top.
	plan_info_panel = _panel()
	plan_info_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	plan_info_panel.position = Vector2(-250, 10)
	plan_info_panel.custom_minimum_size = Vector2(560, 0)
	add_child(plan_info_panel)
	plan_info = RichTextLabel.new()
	plan_info.bbcode_enabled = true
	plan_info.fit_content = true
	plan_info.custom_minimum_size = Vector2(540, 0)
	plan_info.add_theme_font_size_override("normal_font_size", 13)
	plan_info.add_theme_color_override("default_color", TEXT)
	plan_info_panel.add_child(plan_info)

	# Buttons while planning.
	plan_bar = _panel()
	plan_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	plan_bar.position = Vector2(-530, -150)
	plan_bar.custom_minimum_size = Vector2(520, 0)
	add_child(plan_bar)
	var pc := VBoxContainer.new()
	plan_bar.add_child(pc)
	var help := Label.new()
	help.text = "Click a unit on the left, then click inside the yellow box to place it.\nClick a placed regiment to move it, right-click to send it home.\nWASD or middle-drag move the camera, right-drag turns it, wheel zooms."
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", DIM)
	pc.add_child(help)
	var row := HBoxContainer.new()
	pc.add_child(row)
	fight_button = _button(row, "  Fight!  ", start_fight)
	fight_button.add_theme_font_size_override("font_size", 20)
	_button(row, "Clear army", clear_army)
	_button(row, "Armoury", open_armoury).tooltip_text = "Design your own regiments (your army here is kept)."
	_button(row, "All battles", show_levels)
	_button(row, "Menu", _to_menu)

	# After the battle.
	result_panel = _panel()
	result_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	result_panel.position = Vector2(-320, 70)
	result_panel.custom_minimum_size = Vector2(640, 0)
	add_child(result_panel)
	var rc := VBoxContainer.new()
	result_panel.add_child(rc)
	result_label = RichTextLabel.new()
	result_label.bbcode_enabled = true
	result_label.fit_content = true
	result_label.custom_minimum_size = Vector2(620, 0)
	result_label.add_theme_color_override("default_color", TEXT)
	rc.add_child(result_label)
	var rr := HBoxContainer.new()
	rr.alignment = BoxContainer.ALIGNMENT_CENTER
	rc.add_child(rr)
	next_button = _button(rr, "Next battle", func() -> void: start_plan(level + 1))
	_button(rr, "Change army", back_to_plan)
	_button(rr, "Watch again", func() -> void: start_fight(false))
	_button(rr, "All battles", show_levels)
	_button(rr, "Close", func() -> void: result_panel.visible = false)


## One shop button (and its description) for a unit type or a design.
func _shop_entry(parent: Control, key: String) -> void:
	var u: Dictionary = Campaign.unit(key)
	var b := Button.new()
	b.text = "%s (%d)   %d gold" % [u["name"], u["count"], u["cost"]]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size = Vector2(290, 0)
	b.tooltip_text = u["text"]
	b.pressed.connect(select_unit.bind(key))
	parent.add_child(b)
	var d := Label.new()
	d.text = u["text"]
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(290, 0)
	d.add_theme_font_size_override("font_size", 11)
	d.add_theme_color_override("font_color", DIM)
	parent.add_child(d)
	shop_buttons[key] = b


## 0 = the regiments, 1 = your designs.
func show_shop_tab(k: int) -> void:
	for i in shop_pages.size():
		(shop_pages[i] as Control).visible = i == k
		(shop_tabs[i] as Button).modulate = GOLD if i == k else Color.WHITE
	shop_panel.reset_size()


## Opens the Armoury; its Back button comes back to this battle's planning.
func open_armoury() -> void:
	_save_plan()
	Designs.resume_level = level
	get_tree().change_scene_to_file("res://scenes/armoury.tscn")


func _fill_levels() -> void:
	for c in levels_box.get_children():
		c.queue_free()
	_label(levels_box, "Campaign", GOLD, 26)
	var sub := Label.new()
	sub.text = "Eight battles. For each one you get gold to buy regiments, then you place them and watch.\nWin to open the next battle. Keep more of your soldiers standing for a better medal."
	sub.add_theme_color_override("font_color", TEXT)
	sub.add_theme_font_size_override("font_size", 13)
	levels_box.add_child(sub)
	for n in Campaign.LEVELS.size():
		var lv: Dictionary = Campaign.LEVELS[n]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		levels_box.add_child(row)
		var b := Button.new()
		b.text = "%d. %s" % [n + 1, lv["name"]]
		b.custom_minimum_size = Vector2(270, 34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = n >= unlocked
		b.pressed.connect(start_plan.bind(n))
		row.add_child(b)
		var enemies := 0
		for e in lv["enemy"]:
			enemies += int(Campaign.UNITS[e[0]]["count"])
		var info := RichTextLabel.new()
		info.bbcode_enabled = true
		info.fit_content = true
		info.custom_minimum_size = Vector2(340, 0)
		info.add_theme_font_size_override("normal_font_size", 13)
		info.add_theme_color_override("default_color", DIM if n >= unlocked else TEXT)
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var medal := int(medals.get(n, 0))
		var m_text := "locked" if n >= unlocked else ("[color=%s]%s medal[/color]" % [MEDAL_COLOURS[medal], MEDAL_NAMES[medal]] if medal > 0 else "not won yet")
		info.text = "%d enemies, %d gold.  %s" % [enemies, lv["gold"], m_text]
		row.add_child(info)
	var bottom := HBoxContainer.new()
	levels_box.add_child(bottom)
	_button(bottom, "Menu", _to_menu)
	var again := _button(bottom, "Start over", func() -> void: pass)
	# Two clicks, so nobody wipes their medals by accident.
	for cn in again.pressed.get_connections():
		again.pressed.disconnect(cn["callable"])
	again.pressed.connect(func() -> void:
		if again.text == "Start over":
			again.text = "Click again to forget all medals"
		else:
			reset_progress())


func _show_phase_ui() -> void:
	_zone_mesh.visible = phase == Phase.PLAN
	_ghost.visible = false
	levels_panel.visible = phase == Phase.LEVELS
	shop_panel.visible = phase == Phase.PLAN
	plan_info_panel.visible = phase == Phase.PLAN
	plan_bar.visible = phase == Phase.PLAN
	result_panel.visible = false
	banner.visible = false
	setup_panel.visible = false
	controls_panel.visible = phase == Phase.FIGHT
	top_box.visible = phase == Phase.FIGHT
	info_label.visible = phase == Phase.FIGHT
	log_label.get_parent().visible = phase == Phase.FIGHT
	follow_label.get_parent().visible = false
	for l in _labels:
		(l[0] as Label).visible = false
	if phase == Phase.PLAN:
		_update_shop()


func _update_shop() -> void:
	if gold_label == null or phase != Phase.PLAN:
		return
	var lv: Dictionary = Campaign.LEVELS[level]
	gold_label.text = "Gold: %d of %d" % [gold_left, lv["gold"]]
	for t in shop_buttons:
		var b: Button = shop_buttons[t]
		var can := int(Campaign.unit(t)["cost"]) <= gold_left
		b.disabled = not can and not (held != null and held["type"] == t)
		b.modulate = GOLD if (held != null and held["type"] == t) else Color.WHITE
	var mine := 0
	for o in placed:
		mine += int(Campaign.unit(o["type"])["count"])
	var enemies := 0
	var kinds := {}
	for e in lv["enemy"]:
		enemies += int(Campaign.UNITS[e[0]]["count"])
		kinds[Campaign.UNITS[e[0]]["name"]] = true
	plan_info.text = "[color=#e0a44a][b]Battle %d: %s[/b][/color]\n%s\n[color=#6f93e0]Enemy[/color]: %d soldiers (%s).   [color=#e0644a]You[/color]: %d soldiers in %d regiments." % [
			level + 1, lv["name"], lv["text"], enemies, ", ".join(kinds.keys()).to_lower(), mine, placed.size()]
	fight_button.disabled = placed.is_empty()
