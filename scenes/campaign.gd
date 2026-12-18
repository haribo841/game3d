extends "res://scenes/battle.gd"
## Step 4: the autobattler campaign.
##
## Your company goes from battle to battle (combat/company.gd): before each
## battle you are paid its gold, buy regiments, fill up the old ones, let the
## smithy mend their gear (scenes/smithy.gd), place them on your side of the
## field, press Fight and watch the dice decide. Win to go on to the next
## battle with your survivors and their gear as the battle left them (and a
## medal for how many are still standing); lose, and you try the same battle
## again with the company as it was before it.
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
var placed: Array = []                     # your regiments on the field: [{type, centre, seed, count, reg}]
var held = null                            # regiment in hand: {type, seed, from_centre, reg (id, -1 = a new one)} or null
var gold_left := 0                         # the company's gold (kept in step with company.gold)
var company: Company
var last_report := {}                      # what the last won battle did to your company
var _fight_snapshot := {}                  # the company as it went into this battle (for "Watch again")
var _owners: Array = []                    # who is who in the battle being fought (Company.build)
var _committed := false                    # the battle's result is already written into the company
var attempt := 0
var unlocked := 1                          # how many battles are open
var medals := {}                           # level -> 1 bronze, 2 silver, 3 gold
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
var shop_tabs: Array = []                  # the three tab buttons
var shop_pages: Array = []                 # the three lists (regiments, your designs, your company)
var res_label: Label                       # metal and smith hours
var company_box: VBoxContainer             # the company tab's list (rebuilt as it changes)
var plan_info_panel: PanelContainer
var plan_info: RichTextLabel
var plan_bar: PanelContainer
var fight_button: Button
var result_panel: PanelContainer
var result_label: RichTextLabel
var next_button: Button
var change_button: Button
var top_box: Control


func _ready() -> void:
	keep_field = true
	side_names = ["You", "Enemy"]
	seed_value = 1
	_load_progress()
	_load_company()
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
		show_shop_tab(2)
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


## Planning the company's next battle (only the next one can be fought: the
## company has already won the ones before it). n is kept for the tests and
## the battle list; it always opens the company's next battle.
func start_plan(n: int = -1) -> void:
	if company.finished():
		show_levels()
		return
	level = company.level
	if n >= 0 and n != level:
		push_warning("battle %d is not the company's next battle (%d)" % [n + 1, level + 1])
	company.begin_break()
	_next_seed = 1
	for r in company.regiments:
		_next_seed = maxi(_next_seed, int(r["seed"]) - 500 - level * 1000 + 1)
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
	if held != null:
		_cancel_held()
	held = null
	paused = false
	_sync()
	_build_preview()
	_show_phase_ui()


## Brings `placed` and gold_left in step with the company.
func _sync() -> void:
	placed = []
	for r in company.placed():
		placed.append({"type": r["key"], "centre": r["centre"], "seed": r["seed"],
				"count": Company.fighting(r), "reg": int(r["id"])})
	gold_left = company.gold


## Fight with the army on the field. new_attempt = false replays the last battle.
func start_fight(new_attempt := true) -> void:
	if placed.is_empty():
		return
	if new_attempt:
		attempt += 1
		if held != null:
			_cancel_held()
		_fight_snapshot = company.to_dict()
		_committed = false
		last_report = {}
		_save_plan()
	held = null
	seed_value = 1000 + level * 977 + attempt * 31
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
	# A battle is fought by the company as it went into it (so "Watch again"
	# after a win shows the same soldiers); planning shows the company now.
	var who := company
	if phase == Phase.FIGHT and not _fight_snapshot.is_empty():
		who = Company.from_dict(_fight_snapshot)
	var mine := who.build(0)
	_owners = mine["owners"]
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
	return "[color=#e0a44a]Battle %d: %s.[/color] Your %d soldiers against %d. Zoom in close to see the soldiers nearest the camera fight in full detail." % [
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
	var replay := _committed
	if won:
		last_medal = 3 if standing >= 0.6 else (2 if standing >= 0.35 else 1)
		if not _committed:
			var enemies: Array = []
			for s in fb.soldiers:
				if s.side == 1:
					enemies.append(s)
			last_report = company.after_battle(_owners, enemies)
			_committed = true
			_save_plan()
			medals[level] = maxi(int(medals.get(level, 0)), last_medal)
		unlocked = mini(company.level + 1, Campaign.LEVELS.size())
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
	t += "[color=#8a8072]%d limbs cut off, %d heads.[/color]\n" % [fb.resolver.stats["severed"], fb.resolver.stats["decapitations"]]
	if replay:
		t += "[color=#8a8072](Watching again: your company already went on from this battle.)[/color]\n"
	elif won:
		t += _report_text(last_report)
	else:
		t += "[color=#8a8072]Nothing is lost: you fight this battle again with your company as it was.[/color]\n"
		if company.difficulty == "medium":
			t += "[color=#8a8072](On Medium a lost battle brings no gold. Stuck? Easy, on the battle list, pays this battle's gold.)[/color]\n"
	t += "[/center]"
	result_label.text = t
	next_button.visible = (won or replay) and not company.finished()
	change_button.visible = not (won or replay)
	result_panel.visible = true
	if won and company.finished():
		_log("[color=#e0a44a]You have won the whole campaign![/color]")


static func _cap_first(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1) if text != "" else text


## What a won battle did to the company, for the result screen.
func _report_text(r: Dictionary) -> String:
	if r.is_empty():
		return ""
	var t := ""
	if int(r.get("gold", 0)) > 0:
		t += "[color=#e0a44a]Loot: %d gold.[/color]\n" % r["gold"]
	t += "[color=#e0a44a]Your company:[/color] %d go on" % r["survivors"]
	if r["healed"] > 0:
		t += " (%d were wounded; after %d days in camp" % [r["healed"], int(SmithyData.BREAK_DAYS)]
		if int(r.get("sitting_out", 0)) > 0:
			t += " %d still heal and sit out the next battle)" % r["sitting_out"]
		else:
			t += " all can fight again)"
	t += ", %d fell" % r["dead"]
	if int(r.get("died_of_wounds", 0)) > 0:
		t += " (%d of them died of their wounds after the battle)" % r["died_of_wounds"]
	if r["home"] > 0:
		t += ", %d too badly hurt to fight go home" % r["home"]
	t += ".\n"
	var rest: Array[String] = []
	if int(r.get("back", 0)) > 0:
		rest.append("%d who sat this battle out have healed and fight again" % r["back"])
	if int(r.get("stayed", 0)) - int(r.get("back", 0)) > 0:
		rest.append("%d in the reserve or still healing wait" % (int(r["stayed"]) - int(r.get("back", 0))))
	if int(r.get("rest_died", 0)) > 0:
		rest.append("%d died of their wounds in camp" % r["rest_died"])
	if int(r.get("rest_home", 0)) > 0:
		rest.append("%d won't fight again and go home" % r["rest_home"])
	if not rest.is_empty():
		t += "[color=#8a8072]%s.[/color]\n" % _cap_first("; ".join(rest))
	var bits: Array[String] = []
	if r["to_stores"] > 0:
		bits.append("%d pieces of gear of the fallen go to the stores" % r["to_stores"])
	if r["scrapped"] > 0:
		bits.append("%d broken weapons are melted down" % r["scrapped"])
	var loot: Array[String] = []
	for m in r["loot"]:
		if float(r["loot"][m]) >= 1.0:
			loot.append("%d kg %s" % [int(r["loot"][m]), m])
	if not loot.is_empty():
		bits.append("the enemy's gear gives " + ", ".join(loot))
	if not bits.is_empty():
		t += "[color=#8a8072]" + "; ".join(bits) + ".[/color]\n"
	if not r["gone_regiments"].is_empty():
		t += "[color=#e0644a]Lost to the last man: %s.[/color]\n" % ", ".join(r["gone_regiments"])
	return t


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
					view.cycle_pixels()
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
					view.cycle_pixels()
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
	FighterModel.warm_up()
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
	held = {"type": type_id, "seed": _take_seed(), "from_centre": null, "reg": -1}
	_update_shop()


## Picks up one of the company's regiments (from the reserve, or from where
## it stands) to put it somewhere.
func select_regiment(id: int) -> void:
	if held != null:
		_cancel_held()
	var r := company.regiment(id)
	if r.is_empty():
		return
	held = {"type": r["key"], "seed": r["seed"], "from_centre": r["centre"], "reg": id}
	if r["centre"] != null:
		r["centre"] = null
		_sync()
		_build_preview()
	_update_shop()


func _take_seed() -> int:
	_next_seed += 1
	return 500 + level * 1000 + _next_seed


## Buys a new regiment of type_id and puts it at centre c. Returns false if it
## doesn't fit or costs more than the gold left. (The clicks use this; so do
## the tests.)
func place(type_id: String, c: Vector2, looks_seed := -1) -> bool:
	var cost: int = Campaign.unit(type_id)["cost"]
	if cost > company.gold or not Campaign.fits(type_id, c, placed):
		return false
	if company.recruit(type_id, c, looks_seed if looks_seed >= 0 else _take_seed()).is_empty():
		return false
	_sync()
	_build_preview()
	return true


## Puts one of the company's regiments at centre c.
func place_regiment(id: int, c: Vector2) -> bool:
	var r := company.regiment(id)
	if r.is_empty():
		return false
	r["centre"] = null
	_sync()
	if not Campaign.fits(r["key"], c, placed, -1, Company.fighting(r)):
		return false
	r["centre"] = c
	_sync()
	_build_preview()
	return true


## Sends placed regiment k away: a new one goes home and its gold comes back,
## one that has fought before waits in the reserve.
func remove(k: int) -> void:
	var r := company.regiment(int(placed[k]["reg"]))
	if not r.is_empty():
		company.send_home(r)
	_sync()
	_build_preview()


func clear_army() -> void:
	held = null
	for r in company.placed():
		company.send_home(r)
	_sync()
	_build_preview()


## Puts every regiment of the company in rows across your zone, front rows
## first; those that don't fit wait in the reserve.
func line_up_all() -> void:
	if held != null:
		_cancel_held()
	held = null
	var entries: Array = []
	for r in company.regiments:
		entries.append({"type": r["key"], "count": Company.fighting(r), "id": int(r["id"])})
	var ok: Array = []
	for o in Campaign.line_up(entries):
		var r := company.regiment(int(o["id"]))
		if Campaign.fits(o["type"], o["centre"], ok, -1, int(o["count"])):
			ok.append(o)
			r["centre"] = o["centre"]
		else:
			r["centre"] = null
	_sync()
	_build_preview()


## Fills a regiment up with new recruits.
func reinforce(id: int) -> void:
	var r := company.regiment(id)
	if r.is_empty() or company.reinforce(r) == 0:
		return
	# A bigger regiment may no longer fit where it stood.
	if r["centre"] != null:
		var c: Vector2 = r["centre"]
		r["centre"] = null
		_sync()
		if Campaign.fits(r["key"], c, placed, -1, Company.fighting(r)):
			r["centre"] = c
	_sync()
	_build_preview()


func _left_click(screen_pos: Vector2) -> void:
	var g = _ground_at(screen_pos)
	if g == null:
		return
	if held != null:
		var t: String = held["type"]
		if int(held["reg"]) >= 0:
			if place_regiment(int(held["reg"]), g):
				held = null
				_update_shop()
			return
		if place(t, g, int(held["seed"])):
			held = null
			# Keep buying the same unit while there is gold for it.
			if gold_left >= int(Campaign.unit(t)["cost"]):
				held = {"type": t, "seed": _take_seed(), "from_centre": null, "reg": -1}
			_update_shop()
		return
	var k := Campaign.regiment_at(g, placed)
	if k >= 0:
		# Pick it up to move it.
		select_regiment(int(placed[k]["reg"]))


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


## Drops what is in hand: a moved regiment goes back where it was (or to
## the reserve, if it came from there).
func _cancel_held() -> void:
	var h = held
	held = null
	if h != null and int(h["reg"]) >= 0 and h["from_centre"] != null:
		if not place_regiment(int(h["reg"]), h["from_centre"]):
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
	var n := -1
	var ok := false
	if int(held["reg"]) >= 0:
		n = Company.fighting(company.regiment(int(held["reg"])))
		ok = Campaign.fits(t, g, placed, -1, n)
	else:
		ok = Campaign.fits(t, g, placed) and int(Campaign.unit(t)["cost"]) <= gold_left
	var fp := Campaign.footprint(t, n)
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
			l.text = "%s\n%d" % [u.get("name", o["type"]), int(o.get("count", u.get("count", 0)))]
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
	if not save_enabled:
		return
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	unlocked = clampi(int(cf.get_value("progress", "unlocked", 1)), 1, Campaign.LEVELS.size())
	var m = cf.get_value("progress", "medals", {})
	if m is Dictionary:
		for k in m:
			medals[int(k)] = int(m[k])


func _save_progress() -> void:
	if not save_enabled:
		return
	var cf := ConfigFile.new()
	cf.set_value("progress", "unlocked", unlocked)
	cf.set_value("progress", "medals", medals)
	cf.save(SAVE_PATH)


## The company (where the regiments stand is kept in it).
func _save_plan() -> void:
	if save_enabled:
		company.save()


## The company you are playing: the one in memory (back from the smithy or
## the Armoury), else the saved one, else a new one. A campaign saved before
## companies existed carries on at its furthest battle, with no survivors.
func _load_company() -> void:
	company = Company.current
	if company != null:
		company.check_keys()
	if company == null and save_enabled:
		company = Company.load_saved()
	if company == null:
		company = Company.fresh(unlocked - 1)
	Company.current = company
	unlocked = mini(company.level + 1, Campaign.LEVELS.size())


func reset_progress() -> void:
	unlocked = 1
	medals = {}
	var d := company.difficulty if company != null else SmithyData.DEFAULT_DIFFICULTY
	company = Company.fresh(0)
	company.difficulty = d
	Company.current = company
	_save_plan()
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
	res_label = _label(col, "", DIM, 12)
	res_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	res_label.custom_minimum_size = Vector2(290, 0)
	shop_tabs = [_button(tabs, "Regiments", show_shop_tab.bind(0)),
			_button(tabs, "Designs (%d)" % Designs.all().size(), show_shop_tab.bind(1)),
			_button(tabs, "Company", show_shop_tab.bind(2))]
	for k in 3:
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
	var ch := Label.new()
	ch.text = "Your regiments that have fought. Click one to place it (or move it); right-click a placed one to send it to the reserve. Fill up a regiment with new recruits, or mend their gear in the smithy."
	ch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ch.custom_minimum_size = Vector2(290, 0)
	ch.add_theme_font_size_override("font_size", 11)
	ch.add_theme_color_override("font_color", DIM)
	shop_pages[2].add_child(ch)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(296, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shop_pages[2].add_child(scroll)
	company_box = VBoxContainer.new()
	company_box.add_theme_constant_override("separation", 3)
	scroll.add_child(company_box)
	_button(shop_pages[2], "Open the smithy", open_smithy)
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
	plan_bar.position = Vector2(-680, -150)
	plan_bar.custom_minimum_size = Vector2(670, 0)
	add_child(plan_bar)
	var pc := VBoxContainer.new()
	plan_bar.add_child(pc)
	var help := Label.new()
	help.text = "Click a unit on the left, then click inside the yellow box to place it.\nClick a placed regiment to move it, right-click to send it away (new ones are refunded).\nWASD or middle-drag move the camera, right-drag turns it, wheel zooms."
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", DIM)
	pc.add_child(help)
	var row := HBoxContainer.new()
	pc.add_child(row)
	fight_button = _button(row, "  Fight!  ", start_fight)
	fight_button.add_theme_font_size_override("font_size", 20)
	_button(row, "Line up", line_up_all).tooltip_text = "Put all your regiments in rows across the yellow box (those that don't fit wait in the reserve)."
	_button(row, "Clear army", clear_army).tooltip_text = "New regiments go home (gold back), the others wait in the reserve."
	_button(row, "Smithy", open_smithy).tooltip_text = "Mend, sharpen and make gear between battles."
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
	next_button = _button(rr, "Next battle", func() -> void: start_plan())
	change_button = _button(rr, "Change army", back_to_plan)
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
	if k == 2:
		_fill_company()
	shop_panel.reset_size()


## The company tab: one line per regiment that has fought (or was bought
## for this battle), with its strength and the state of its gear.
func _fill_company() -> void:
	if company_box == null:
		return
	for c in company_box.get_children():
		c.queue_free()
	if company.regiments.is_empty():
		var l := Label.new()
		l.text = "Nobody yet: buy regiments in the first tab. Those who survive a battle stay in your company."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(280, 0)
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", TEXT)
		company_box.add_child(l)
		return
	for r in company.regiments:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		company_box.add_child(row)
		var b := Button.new()
		var where := "new" if r.get("new", false) else ("on the field" if r["centre"] != null else "reserve")
		b.text = "%s: %s" % [company.name_of(r), company.summary(r)]
		b.tooltip_text = "%s (%s). Click to place or move it." % [b.text, where]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(196, 0)
		b.add_theme_font_size_override("font_size", 12)
		b.modulate = GOLD if (held != null and int(held["reg"]) == int(r["id"])) else (DIM if r["centre"] == null else Color.WHITE)
		b.pressed.connect(select_regiment.bind(int(r["id"])))
		row.add_child(b)
		var cost := company.reinforce_cost(r)
		if company.missing(r) > 0:
			var f := Button.new()
			f.text = "+%d: %dg" % [company.missing(r), cost]
			f.tooltip_text = "Fill the regiment up with %d new recruits (with new gear) for %d gold." % [company.missing(r), cost]
			f.focus_mode = Control.FOCUS_NONE
			f.add_theme_font_size_override("font_size", 12)
			f.disabled = cost > company.gold
			f.pressed.connect(reinforce.bind(int(r["id"])))
			row.add_child(f)


## Opens the Armoury; its Back button comes back to this battle's planning.
func open_armoury() -> void:
	if held != null:
		_cancel_held()
	_save_plan()
	Company.current = company
	Designs.resume_level = level
	get_tree().change_scene_to_file("res://scenes/armoury.tscn")


## Opens the smithy; its Back button comes back to this battle's planning.
func open_smithy() -> void:
	if held != null:
		_cancel_held()
	_save_plan()
	Company.current = company
	Designs.resume_level = level
	get_tree().change_scene_to_file("res://scenes/smithy.tscn")


func _fill_levels() -> void:
	for c in levels_box.get_children():
		levels_box.remove_child(c)
		c.queue_free()
	_label(levels_box, "Campaign", GOLD, 26)
	var sub := Label.new()
	sub.text = "Eight battles, one after another, fought by one company: buy regiments, place them and watch.\nThose who survive go on to the next battle with their wounds and their gear, and between battles\nthe smithy mends it. Keep more soldiers standing for a better medal."
	sub.add_theme_color_override("font_color", TEXT)
	sub.add_theme_font_size_override("font_size", 13)
	levels_box.add_child(sub)
	# How gold comes in.
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 6)
	levels_box.add_child(drow)
	_label(drow, "Difficulty:", TEXT, 14)
	for d in SmithyData.DIFFICULTY_ORDER:
		var db := _button(drow, SmithyData.DIFFICULTIES[d]["name"], set_difficulty.bind(d))
		db.modulate = GOLD if company.difficulty == d else Color.WHITE
		db.tooltip_text = SmithyData.DIFFICULTIES[d]["text"]
	var dl := _label(drow, SmithyData.DIFFICULTIES[company.difficulty]["text"], DIM, 12)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size = Vector2(440, 0)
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
		# Only the company's next battle can be fought; the ones before it are won.
		b.disabled = n != company.level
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
		info.add_theme_color_override("default_color", DIM if n > company.level else TEXT)
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var medal := int(medals.get(n, 0))
		var m_text := "not yet"
		if n < company.level:
			m_text = "[color=%s]%s medal[/color]" % [MEDAL_COLOURS[medal], MEDAL_NAMES[medal]] if medal > 0 else "won"
		elif n == company.level:
			m_text = "[color=#e0a44a]your company's next battle[/color]"
		var money := "pays %d gold" % lv["gold"]
		if company.difficulty == "medium":
			money = ("start with %d gold, a win brings %d" % [lv["gold"], Company.loot_for(n)]) if n == 0 \
					else "a win brings %d gold" % Company.loot_for(n)
		info.text = "%d enemies, %s.  %s" % [enemies, money, m_text]
		row.add_child(info)
	if company.finished():
		_label(levels_box, "You have won the whole campaign. Start over for a new company.", GOLD, 15)
	elif company.level > 0:
		var t := "Your company: %d soldiers in %d regiments, %d gold, %d pieces of spare gear." % [
				_company_soldiers(), company.regiments.size(), company.gold, company.stores.size()]
		_label(levels_box, t, DIM, 13)
	var bottom := HBoxContainer.new()
	levels_box.add_child(bottom)
	_button(bottom, "Menu", _to_menu)
	var again := _button(bottom, "Start over", func() -> void: pass)
	# Two clicks, so nobody wipes their company by accident.
	for cn in again.pressed.get_connections():
		again.pressed.disconnect(cn["callable"])
	again.pressed.connect(func() -> void:
		if again.text == "Start over":
			again.text = "Click again to forget your company and medals"
		else:
			reset_progress())


## Easy: every battle pays its gold; medium: gold only from loot. Switching
## to easy pays the battle you are on at once (if it hasn't been paid).
func set_difficulty(d: String) -> void:
	company.set_difficulty(d)
	_save_plan()
	_fill_levels()
	_update_shop()


func _company_soldiers() -> int:
	var n := 0
	for r in company.regiments:
		n += r["soldiers"].size()
	return n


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
	gold_left = company.gold
	if company.difficulty == "easy":
		gold_label.text = "Gold: %d   (this battle paid %d)" % [gold_left, lv["gold"]]
	else:
		gold_label.text = "Gold: %d   (a win brings %d)" % [gold_left, Company.loot_for(level)]
	gold_label.tooltip_text = SmithyData.DIFFICULTIES[company.difficulty]["name"] + ": " + SmithyData.DIFFICULTIES[company.difficulty]["text"]
	gold_label.mouse_filter = Control.MOUSE_FILTER_PASS
	res_label.text = "Metal: %s.\nSmiths: %d of %d hours left before this battle." % [
			company.metal_text(), int(round(company.hours_left())), int(round(company.hours_total()))]
	for t in shop_buttons:
		var b: Button = shop_buttons[t]
		var can := int(Campaign.unit(t)["cost"]) <= gold_left
		var holding: bool = held != null and int(held["reg"]) < 0 and held["type"] == t
		b.disabled = not can and not holding
		b.modulate = GOLD if holding else Color.WHITE
	var mine := 0
	for o in placed:
		mine += int(o.get("count", 0))
	var waiting := 0
	for r in company.reserve():
		waiting += r["soldiers"].size()
	var enemies := 0
	var kinds := {}
	for e in lv["enemy"]:
		enemies += int(Campaign.UNITS[e[0]]["count"])
		kinds[Campaign.UNITS[e[0]]["name"]] = true
	var you := "%d soldiers in %d regiments" % [mine, placed.size()]
	if waiting > 0:
		you += " (%d more in the reserve)" % waiting
	plan_info.text = "[color=#e0a44a][b]Battle %d: %s[/b][/color]\n%s\n[color=#6f93e0]Enemy[/color]: %d soldiers (%s).   [color=#e0644a]You[/color]: %s." % [
			level + 1, lv["name"], lv["text"], enemies, ", ".join(kinds.keys()).to_lower(), you]
	fight_button.disabled = placed.is_empty()
	if shop_pages.size() > 2 and (shop_pages[2] as Control).visible:
		_fill_company()
