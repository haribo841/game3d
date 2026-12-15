extends Control
## A duel from the combat rules, acted out in the arena.
##
## The whole fight is rolled first with the same dice as the text simulator
## (same seed + same unit types = the same fight as in the simulator), then
## played back: every swing, block, wound and fall comes from the fight log,
## and every severed limb is cut at the angle and place the dice chose.

const INTRO := 2.4                      # seconds of walking in before the fight clock starts
const START_GAP := 5.0                  # metres between the fighters when they walk in
const TYPES := ["random", "levy", "spearman", "swordsman", "axeman", "maceman", "knight", "berserker", "cutthroat"]
const GOLD := Color("#e0a44a")
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")

var seed_value := 1
var picks := ["random", "random"]
var choices: Array = []                 # TYPES, then your designs from the Armoury ("my:3")

var view: RetroView
var world: Node3D
var arena: Arena
var effects: Effects
var slicer: SliceWorld
var cam: OrbitCamera
var models: Array[FighterModel] = []
var soldiers: Array[Soldier] = []

var battle: Battle
var events: Array[CombatEvent] = []
var times: Array[float] = []            # when each event happens on the playback clock
var snaps: Array = []                   # state of both fighters after each tick
var start_snap: Array = []
var ev_index := 0                       # next event whose blow lands
var started := {}                       # events whose swing has begun
var t := 0.0
var speed := 1.0
var paused := false
var fight_end := 0.0
var finished := false
var _gap := 1.9
var _turn := 0.0
var _slowmo_until := 0
var _flash := {}                        # FighterModel -> seconds of red flash left
var severs_rolled := 0                  # for the tests: severed parts in the fight log...
var severs_cut := 0                     # ...and how many were acted out in 3D (cut live or at the joint)
var cuts: CutQueue                      # Dominika's cutting rules (which cuts are made live)

var log_label: RichTextLabel
var clock_label: Label
var name_labels: Array[Label] = []
var gear_labels: Array[Label] = []
var blood_bars: Array[ColorRect] = []
var pain_bars: Array[ColorRect] = []
var state_labels: Array[Label] = []
var banner: PanelContainer
var banner_label: RichTextLabel
var pick_buttons: Array[OptionButton] = []
var seed_box: SpinBox
var speed_buttons: Array[Button] = []
var pause_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	randomize()
	seed_value = randi() % 100000
	if not BodyProfile.back_data.is_empty():
		# Back from the health cards: the same fight again.
		seed_value = int(BodyProfile.back_data["seed"])
		picks = BodyProfile.back_data["picks"].duplicate()
		BodyProfile.back_data = {}
	view = RetroView.new()
	add_child(view)
	world = Node3D.new()
	world.name = "World"
	view.viewport.add_child(world)
	arena = Arena.new()
	world.add_child(arena)
	effects = Effects.new()
	world.add_child(effects)
	slicer = SliceWorld.new()
	world.add_child(slicer)
	slicer.cut_made.connect(effects.on_cut)
	cuts = CutQueue.new(slicer)
	cam = OrbitCamera.new()
	world.add_child(cam)
	cam.distance = 3.9
	cam.pitch = -13.0
	cam.auto_turn = 5.0
	cam.make_current()
	choices = TYPES.duplicate()
	for d in Designs.all():
		choices.append(Designs.key_of(d))
	if not Designs.duel_request.is_empty():
		# Opened from the Armoury: one of your designs against a random soldier.
		for i in 2:
			if Designs.duel_request[i] in choices:
				picks[i] = Designs.duel_request[i]
		Designs.duel_request = []
	_build_ui()
	for i in 2:
		pick_buttons[i].select(maxi(0, choices.find(picks[i])))
	start_duel()


# ================================================================ the fight

## Rolls a new fight with the current seed and unit choices, and plays it.
func start_duel() -> void:
	Engine.time_scale = 1.0
	_clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 17      # the same soldiers as the text simulator makes
	var red := UnitFactory.make_any(_pick(picks[0], rng), 0, rng)
	var blue := UnitFactory.make_any(_pick(picks[1], rng), 1, rng)
	soldiers = [red, blue]
	var roster := BattleReport.roster(soldiers, true)
	for i in 2:
		name_labels[i].text = "%s, %s" % [soldiers[i].name, soldiers[i].unit_name]
		if Designs.is_key(picks[i]) and not Designs.find(picks[i]).is_empty():
			name_labels[i].text += " (%s)" % Designs.find(picks[i])["name"]
		gear_labels[i].text = soldiers[i].gear_text()     # before the fight: gear can be dropped
	for s in soldiers:
		var m := FighterModel.new()
		world.add_child(m)
		m.build(s)
		slicer.add_holder(m)
		models.append(m)
		_flash[m] = 0.0
	start_snap = [_snap(red), _snap(blue)]
	var army_a: Array[Soldier] = [red]
	var army_b: Array[Soldier] = [blue]
	battle = Battle.new(army_a, army_b, seed_value)
	battle.focus_mode = "all"
	while battle.step():
		snaps.append([_snap(red), _snap(blue)])
	for ev in battle.resolver.events:
		events.append(ev)
	_time_events()
	battle.release()
	var reach := 1
	for s in soldiers:
		var wd: Dictionary = s.weapon_def() if not s.weapon.is_empty() else WeaponData.FISTS
		reach = maxi(reach, int(wd["reach"]))
	_gap = 1.25 + 0.32 * reach
	_turn = randf() * TAU
	fight_end = (times[times.size() - 1] if not times.is_empty() else INTRO) + 2.5
	log_label.clear()
	log_label.append_text("[color=#e0a44a]Seed %d.[/color] [color=#8a8072]The fight was rolled with the same dice as the text simulator; now it is acted out.[/color]\n" % seed_value)
	log_label.append_text(roster + "\n")
	seed_box.set_value_no_signal(seed_value)
	_place_fighters(0.0)
	for m in models:
		m.update(0.0, 0.0)
	cam.yaw = rad_to_deg(_turn) + 90.0


func _clear() -> void:
	for m in models:
		slicer.holders.erase(m)
		m.queue_free()
	models.clear()
	soldiers.clear()
	slicer.clear_chunks()
	cuts = CutQueue.new(slicer)
	effects.clear()
	events.clear()
	times.clear()
	snaps.clear()
	started.clear()
	_flash.clear()
	ev_index = 0
	t = 0.0
	finished = false
	severs_rolled = 0
	severs_cut = 0
	if banner != null:
		banner.visible = false


func _pick(choice: String, rng: RandomNumberGenerator) -> String:
	if choice == "random":
		var keys := UnitTypes.TYPES.keys()
		return keys[rng.randi_range(0, keys.size() - 1)]
	return choice


func _snap(s: Soldier) -> Dictionary:
	var lost: Array[String] = []
	for pid in s.lost_parts:
		lost.append(BodyData.part(pid)["name"])
	return {"blood": s.blood / s.max_blood, "pain": clampf(s.pain / s.pain_limit(), 0.0, 1.0),
			"alive": s.alive, "conscious": s.conscious, "prone": s.prone, "lost": lost,
			"text": s.state_text(), "caps": BodyFunctions.combat_caps(s.body)}


## Spreads blows in the same half-second apart a little, so both can be seen.
func _time_events() -> void:
	var last_tick := -1
	var in_tick := 0
	var last_time := INTRO
	for ev in events:
		if ev.tick != last_tick:
			last_tick = ev.tick
			in_tick = 0
		var base := INTRO + ev.tick * Battle.TICK_SECONDS
		var at := base
		if ev.kind == CombatEvent.Kind.ATTACK:
			at = base + in_tick * 0.2
			in_tick += 1
		else:
			at = maxf(base, last_time + 0.06)
		times.append(at)
		last_time = at


func _model(s: Soldier) -> FighterModel:
	return models[0] if s == soldiers[0] else models[1]


# ================================================================ playback

func _process(delta: float) -> void:
	if Engine.time_scale < 1.0 and Time.get_ticks_msec() > _slowmo_until:
		Engine.time_scale = 1.0
	if models.is_empty():
		return
	var step := 0.0 if paused else delta * speed
	t += step
	_place_fighters(step)
	# Start swings a little before their blow lands.
	var i := ev_index
	while i < events.size() and times[i] - Poses.WINDUP <= t:
		if not started.has(i):
			started[i] = true
			_begin(i)
		i += 1
	while ev_index < events.size() and times[ev_index] <= t:
		_land(events[ev_index])
		ev_index += 1
	cuts.cam = cam
	cuts.process()
	severs_cut = int(cuts.stats["sever_cut"]) + int(cuts.stats["sever_variant"])
	for m in models:
		m.update(t, step)
		var fl: float = _flash.get(m, 0.0)
		if fl > 0.0:
			_flash[m] = fl - step
		m.body_material.set_shader_parameter("flash", clampf(fl / 0.12, 0.0, 1.0) * 0.55)
	_update_hud()
	if not finished and t >= fight_end:
		finished = true
		_show_result()


func _place_fighters(step: float) -> void:
	var both_up := not models[0].is_lying() and not models[1].is_lying() \
			and models[0].stance != "prone" and models[1].stance != "prone"
	if both_up and t > INTRO:
		_turn += step * 0.07
	var axis := Vector3(cos(_turn), 0, sin(_turn))
	var gap := maxf(_gap, START_GAP - (START_GAP - _gap) * clampf(t / INTRO, 0.0, 1.0))
	for k in 2:
		var m := models[k]
		var sgn := -1.0 if k == 0 else 1.0
		if not m.is_lying():
			m.position = axis * sgn * gap * 0.5
			var other := axis * -sgn * gap * 0.5
			m.look_at(Vector3(other.x, 0, other.z), Vector3.UP)
		m.walk_speed = 1.3 if t < INTRO and step > 0.0 else 0.0
	# Look at the middle of the two bodies, standing or lying.
	var mid := (models[0].part_position("upper_body") + models[1].part_position("upper_body")) * 0.5
	cam.target = Vector3(mid.x, clampf(mid.y - 0.25, 0.45, 1.0), mid.z)


## A swing starts: the attacker winds up, the defender gets ready.
func _begin(i: int) -> void:
	var ev := events[i]
	if ev.kind != CombatEvent.Kind.ATTACK:
		return
	var att := _model(ev.attacker)
	var def := _model(ev.defender)
	if att.is_lying():
		return
	var weapon := att.weapon_id if _holds_weapon(att) else ""
	if ev.weapon_text.contains("left"):
		att.arm = "l"
	elif ev.weapon_text.contains("right"):
		att.arm = "r"
	att.attack(Poses.attack_style(weapon, str(ev.attack.get("type", "edge"))), times[i])
	if _attacks_at(ev.defender, ev.tick):
		return
	match ev.outcome:
		"block":
			def.defend("block" if def.has_shield() else "parry", times[i])
		"parry":
			def.defend("parry", times[i])
		"dodge":
			def.defend("dodge_l" if (ev.tick + i) % 2 == 0 else "dodge_r", times[i])
		"miss":
			def.defend("lean_back", times[i])


func _holds_weapon(m: FighterModel) -> bool:
	for p in m.pieces:
		if p.tag == "weapon":
			return true
	return false


func _attacks_at(s: Soldier, tick: int) -> bool:
	for ev in events:
		if ev.tick == tick and ev.kind == CombatEvent.Kind.ATTACK and ev.attacker == s:
			return true
	return false


## The moment a blow lands (or a status change happens).
func _land(ev: CombatEvent) -> void:
	var line := Narrator.line(ev, true)
	if line != "":
		log_label.append_text(line + "\n")
	if ev.kind == CombatEvent.Kind.ATTACK:
		_land_attack(ev)
	elif ev.kind == CombatEvent.Kind.STATUS:
		_land_status(ev)


func _land_attack(ev: CombatEvent) -> void:
	var att := _model(ev.attacker)
	var def := _model(ev.defender)
	var dir := def.global_position - att.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	match ev.outcome:
		"block":
			effects.sparks(def.shield_position() if def.has_shield() else def.weapon_position(), -dir)
			def.flinch("body", 0.35)
		"parry":
			effects.sparks(def.weapon_position(), -dir)
		"hit":
			_hit(ev, def, dir)


func _hit(ev: CombatEvent, def: FighterModel, dir: Vector3) -> void:
	var pos := def.part_position(ev.part)
	var metal := false
	for step in ev.armor_steps:
		if step.get("metal", false) and step.get("result", "") != "gap":
			metal = true
	var bleeding := ev.artery or ev.severed != "" or ev.organ_result in ["pierce", "cut", "destroy"]
	for layer in ev.layers:
		if layer.get("result", "") in ["cut", "through", "nick"]:
			bleeding = true
	if metal:
		effects.sparks(pos, -dir + Vector3.UP * 0.3)
	if bleeding:
		var amount := 0.7 + (0.6 if ev.artery else 0.0) + (0.6 if ev.severed != "" else 0.0)
		effects.blood_burst(pos, dir + Vector3.UP * 0.35, amount)
	def.flinch(_area(ev.part), 1.0 if bleeding else 0.6)
	_flash[def] = 0.12
	# What the blow leaves for good comes from the soldier's injury record.
	var rec := ev.defender.injuries
	for mk in rec.marks:
		if int(mk["event"]) == ev.id:
			def.add_mark(mk)
	if ev.lost != "":
		def.lose_small(ev.lost, slicer)
	if ev.severed != "":
		severs_rolled += 1
		cuts.sever(def, ev.severed, rec, ev.id)
		if not paused:
			Engine.time_scale = 0.3
			_slowmo_until = Time.get_ticks_msec() + 1100
	if not snaps.is_empty():
		var k := 0 if ev.defender == soldiers[0] else 1
		def.set_hurt(snaps[clampi(ev.tick, 0, snaps.size() - 1)][k]["caps"])


func _area(part_id: String) -> String:
	if part_id in ["head", "neck"]:
		return "head"
	if part_id.contains("arm") or part_id.contains("hand"):
		return "left_arm" if part_id.begins_with("left") else "right_arm"
	if part_id.contains("leg") or part_id.contains("foot"):
		return "leg"
	return "body"


func _land_status(ev: CombatEvent) -> void:
	var m := _model(ev.defender)
	var lying := "down_back" if ev.defender.id % 2 == 0 else "down_front"
	match ev.status:
		"falls":
			if not m.is_lying():
				m.set_stance("prone")
		"paralysed", "unconscious_pain", "unconscious_blood", "knocked_out", "dies":
			m.set_stance(lying)
		"wakes":
			var k := 0 if ev.defender == soldiers[0] else 1
			var s: Dictionary = snaps[mini(ev.tick, snaps.size() - 1)][k]
			m.set_stance("prone" if s["prone"] else Poses.guard_for(m.weapon_id if _holds_weapon(m) else "", m.two_handed_weapon))
		"drops_weapon":
			m.drop("weapon", slicer)
			if not m.is_lying() and m.stance != "prone":
				m.set_stance("guard_fists")
		"drops_shield":
			m.drop("shield", slicer)
		"weapon_breaks":
			# The blade snaps or the haft breaks: one cut through that part.
			var role: String = ev.gear_notes[0]["role"] if not ev.gear_notes.is_empty() else "edge"
			cuts.break_gear(m, "weapon", role, 0.35 + 0.1 * float(ev.tick % 4), ev.defender.injuries, ev.id)
			if not m.is_lying() and m.stance != "prone":
				m.set_stance("guard_fists")
		"shield_breaks":
			var role: String = ev.gear_notes[0]["role"] if not ev.gear_notes.is_empty() else "board"
			if role == "board":
				cuts.break_gear(m, "shield", role, 0.5, ev.defender.injuries, ev.id)
			else:
				m.drop("shield", slicer)
		"armour_falls":
			m.drop_armour(ev.detail, slicer)


func _show_result() -> void:
	banner_label.clear()
	banner_label.append_text("[center]" + BattleReport.outcome_line(battle, true) + "\n")
	banner_label.append_text("[color=#8a8072]" + BattleReport.aftermath(soldiers, true) + "[/color][/center]")
	banner.visible = true


# ================================================================ HUD

func _update_hud() -> void:
	var fight_t := maxf(0.0, t - INTRO)
	# The clock stops when the fight is decided (the scene keeps playing).
	var shown := fight_t if snaps.is_empty() else minf(fight_t, snaps.size() * Battle.TICK_SECONDS)
	clock_label.text = "%.1f s   x%s%s" % [shown, _speed_text(speed), "   PAUSED" if paused else ""]
	var k := int(floor(fight_t / Battle.TICK_SECONDS)) if t >= INTRO else -1
	var st: Array = start_snap if k < 0 or snaps.is_empty() else snaps[mini(k, snaps.size() - 1)]
	for i in 2:
		var s: Dictionary = st[i]
		blood_bars[i].size.x = 220.0 * float(s["blood"])
		pain_bars[i].size.x = 220.0 * float(s["pain"])
		var status := "dead" if not s["alive"] else ("unconscious" if not s["conscious"] else ("on the ground" if s["prone"] else "fighting"))
		var lost: Array = s["lost"]
		state_labels[i].text = status + ("   lost: " + ", ".join(lost) if not lost.is_empty() else "")


static func _speed_text(v: float) -> String:
	return "½" if v < 0.9 else str(int(v))


func _build_ui() -> void:
	# Top: one card per fighter and the clock in the middle.
	for i in 2:
		var card := _panel()
		card.position = Vector2(12, 10) if i == 0 else Vector2(0, 10)
		if i == 1:
			card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			card.position = Vector2(-12 - 320, 10)
		card.custom_minimum_size = Vector2(320, 0)
		add_child(card)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		card.add_child(box)
		var nl := Label.new()
		nl.add_theme_color_override("font_color", Color(Narrator.COLORS["red"] if i == 0 else Narrator.COLORS["blue"]))
		nl.add_theme_font_size_override("font_size", 18)
		box.add_child(nl)
		name_labels.append(nl)
		var gl := Label.new()
		gl.add_theme_color_override("font_color", DIM)
		gl.add_theme_font_size_override("font_size", 12)
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gl.custom_minimum_size = Vector2(300, 0)
		box.add_child(gl)
		gear_labels.append(gl)
		blood_bars.append(_bar(box, "blood", Color(0.62, 0.06, 0.05)))
		pain_bars.append(_bar(box, "pain", Color(0.85, 0.62, 0.18)))
		var sl := Label.new()
		sl.add_theme_color_override("font_color", TEXT)
		sl.add_theme_font_size_override("font_size", 13)
		box.add_child(sl)
		state_labels.append(sl)
	clock_label = Label.new()
	clock_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_label.position = Vector2(-90, 14)
	clock_label.custom_minimum_size = Vector2(180, 0)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.add_theme_color_override("font_color", GOLD)
	clock_label.add_theme_font_size_override("font_size", 20)
	add_child(clock_label)

	# Bottom: the fight log and the controls.
	var bottom := _panel()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -200
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_bottom = -10
	add_child(bottom)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	bottom.add_child(row)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_label.add_theme_color_override("default_color", TEXT)
	log_label.add_theme_font_size_override("normal_font_size", 13)
	row.add_child(log_label)
	var ctl := VBoxContainer.new()
	ctl.custom_minimum_size = Vector2(330, 0)
	row.add_child(ctl)
	for i in 2:
		var line := HBoxContainer.new()
		ctl.add_child(line)
		var lab := Label.new()
		lab.text = "Red" if i == 0 else "Blue"
		lab.custom_minimum_size = Vector2(44, 0)
		lab.add_theme_color_override("font_color", Color(Narrator.COLORS["red"] if i == 0 else Narrator.COLORS["blue"]))
		line.add_child(lab)
		var opt := OptionButton.new()
		for ty in choices:
			opt.add_item("yours: " + str(Designs.find(ty)["name"]) if Designs.is_key(ty) else ty)
		opt.focus_mode = Control.FOCUS_NONE
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.fit_to_longest_item = false
		opt.item_selected.connect(func(idx: int) -> void: picks[i] = choices[idx])
		line.add_child(opt)
		pick_buttons.append(opt)
	var srow := HBoxContainer.new()
	ctl.add_child(srow)
	var sl2 := Label.new()
	sl2.text = "Seed"
	sl2.custom_minimum_size = Vector2(44, 0)
	sl2.add_theme_color_override("font_color", TEXT)
	srow.add_child(sl2)
	seed_box = SpinBox.new()
	seed_box.max_value = 999999
	seed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_box.value_changed.connect(func(v: float) -> void: seed_value = int(v))
	srow.add_child(seed_box)
	var brow := HBoxContainer.new()
	ctl.add_child(brow)
	_button(brow, "New fight", func() -> void:
		seed_value = randi() % 100000
		start_duel())
	_button(brow, "Replay", start_duel)
	_button(brow, "Armoury" if Designs.from_armoury else "Menu", _to_menu)
	var prow := HBoxContainer.new()
	ctl.add_child(prow)
	pause_button = _button(prow, "Pause", toggle_pause)
	for v in [0.5, 1.0, 2.0, 4.0]:
		var b := _button(prow, "x" + _speed_text(v), func() -> void: speed = v)
		speed_buttons.append(b)
	_button(prow, "Pixels", func() -> void: view.cycle_pixels())
	var hint := Label.new()
	hint.text = "Right-drag: camera   Wheel: zoom   Space: pause"
	hint.add_theme_color_override("font_color", DIM)
	hint.add_theme_font_size_override("font_size", 12)
	ctl.add_child(hint)

	# Result banner.
	banner = _panel()
	banner.set_anchors_preset(Control.PRESET_CENTER)
	banner.custom_minimum_size = Vector2(560, 0)
	banner.position = Vector2(-280, -150)
	banner.visible = false
	add_child(banner)
	var bbox := VBoxContainer.new()
	banner.add_child(bbox)
	banner_label = RichTextLabel.new()
	banner_label.bbcode_enabled = true
	banner_label.fit_content = true
	banner_label.custom_minimum_size = Vector2(540, 0)
	banner_label.add_theme_color_override("default_color", TEXT)
	bbox.add_child(banner_label)
	var brow2 := HBoxContainer.new()
	brow2.alignment = BoxContainer.ALIGNMENT_CENTER
	bbox.add_child(brow2)
	_button(brow2, "Watch again", start_duel)
	_button(brow2, "Next fight", func() -> void:
		seed_value = randi() % 100000
		start_duel())
	_button(brow2, "Health cards", open_health_cards).tooltip_text = \
			"Both fighters' character sheets: every wound on their bodies, and what they can still do."
	_button(brow2, "Close", func() -> void: banner.visible = false)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.055, 0.045, 0.84)
	sb.border_color = Color(0.3, 0.22, 0.14, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _bar(parent: Control, label: String, colour: Color) -> ColorRect:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(46, 0)
	l.add_theme_color_override("font_color", DIM)
	l.add_theme_font_size_override("font_size", 12)
	row.add_child(l)
	var back := ColorRect.new()
	back.color = Color(0.16, 0.12, 0.1)
	back.custom_minimum_size = Vector2(220, 10)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(back)
	var fill := ColorRect.new()
	fill.color = colour
	fill.size = Vector2(220, 10)
	back.add_child(fill)
	return fill


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func toggle_pause() -> void:
	paused = not paused
	pause_button.text = "Play" if paused else "Pause"


## Opens the character sheet with both fighters as the fight left them. Back
## comes here again, to the same fight.
func open_health_cards() -> void:
	Engine.time_scale = 1.0
	BodyProfile.to_show = [BodyProfile.from_soldier(soldiers[0]), BodyProfile.from_soldier(soldiers[1])]
	BodyProfile.back_to = "res://scenes/duel.tscn"
	BodyProfile.back_data = {"seed": seed_value, "picks": picks.duplicate()}
	get_tree().change_scene_to_file("res://scenes/character_sheet.tscn")


func _to_menu() -> void:
	Engine.time_scale = 1.0
	if Designs.from_armoury:
		Designs.from_armoury = false
		get_tree().change_scene_to_file("res://scenes/armoury.tscn")
		return
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _gui_input(event: InputEvent) -> void:
	if cam.handle_input(event):
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_SPACE:
			toggle_pause()
		KEY_R:
			start_duel()
		KEY_N:
			seed_value = randi() % 100000
			start_duel()
		KEY_ESCAPE:
			_to_menu()
