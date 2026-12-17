extends Control
## The character sheet: one person's card, with their body and health.
##
## Tabs: Profile, Body & health, Skills, Relations, History, Equipment.
## Stage 1 of the full character model fills in Profile, Body & health and
## History; skills, relations and equipment come with stage 3 (a soldier
## from a duel already shows their fighting skills and gear).
##
## Body & health: the body map (click a part), the part's tissues with
## sliders to try wounds on (they are written in the history as "tried on the
## character sheet"), Cut off and Heal buttons, and on the right what the
## person can still do: every activity and body function as a bar. Click a
## bar and the Why box says what lowers it, down to the tissue ("lost right
## index finger"); the links in it lead to the parts.
## Reset body puts everyone back as they came in.
##
## Opened from the menu it shows random people; the duel opens it with both
## fighters (BodyProfile.to_show) and Back returns there (BodyProfile.back_to).

const GOLD := Color("#e0a44a")
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")
const BAD := Color("#e0644a")
const GOOD := Color("#8fc46a")
const TABS := ["Profile", "Body & health", "Skills", "Relations", "History", "Equipment"]
const BODY_TAB := 1
const MODE_NAMES := {"body": "Body", "skeleton": "Skeleton", "organs": "Organs", "nerves": "Nerves"}
const SHEET_CAUSE := "tried on the character sheet"
## Activities shown first (the rest follow in data order).
## The time buttons: [label, days].
const TIME_STEPS := [["+6 hours", 0.25], ["+1 day", 1.0], ["+1 week", 7.0], ["+1 month", 30.0]]
## The recovery forecast's columns (days from now).
const FORECAST_DAYS := [7, 30, 90, 365]
const FORECAST_NAMES := ["1 week", "1 month", "3 months", "1 year"]
const STATUS_COLOURS := {"fresh": "#e0644a", "healing": "#e0a44a", "lasting": "#c8845a", "permanent": "#c8845a",
		"healed": "#8a8072"}
const ACTIVITY_ORDER := ["walk", "run", "weapon_one", "weapon_two", "shield", "heavy_work", "fine_work",
		"seated_work", "watch", "talk", "eat"]

var people: Array = []            # BodyProfile
var originals: Array = []         # each person as they came in (to_dict), for Reset body
var person: BodyProfile = null
var result := {}                  # BodyFunctions.evaluate(person)
var selected := ""                # picked body part
var picked_key := ""              # picked bar: function id or "act:<id>"
var tab := BODY_TAB
var _sheet_events := {}           # person -> [history event id of the sheet's own tries, its day]
var _logs := {}                   # person -> [[day, text], ...] what time brought, oldest first
var _forecast_dirty := false

var name_label: Label
var summary_label: RichTextLabel
var health_bar: ColorRect
var health_text: Label
var person_option: OptionButton
var tab_bar: TabBar
var pages: Array[Control] = []
var body_map: BodyMap
var mode_buttons := {}
var hover_label: Label
var part_box: VBoxContainer
var part_title: Label
var part_info: RichTextLabel
var tissue_box: VBoxContainer
var tissue_sliders := {}          # tissue id -> HSlider
var tissue_values := {}           # tissue id -> Label
var cut_button: Button
var heal_button: Button
var roles_label: RichTextLabel
var injuries_label: RichTextLabel
var today_sliders := {}           # "pain", "fatigue", "fever", "blood" -> HSlider
var today_values := {}
var warn_label: RichTextLabel
var why_label: RichTextLabel
var limits_label: RichTextLabel
var activity_meters: MeterList
var function_meters: MeterList
var profile_label: RichTextLabel
var skills_label: RichTextLabel
var relations_label: RichTextLabel
var history_label: RichTextLabel
var equipment_label: RichTextLabel
var day_label: Label
var care_option: OptionButton
var activity_option: OptionButton
var accident_option: OptionButton
var accident_ids: Array[String] = []
var time_buttons: Array[Button] = []
var happen_button: Button
var log_label: RichTextLabel
var forecast_title: Label
var forecast_label: RichTextLabel
var tissue_states := {}           # tissue id -> Label: how it is healing


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Engine.time_scale = 1.0
	_build_ui()
	if not BodyProfile.to_show.is_empty():
		for b in BodyProfile.to_show:
			_add_person(b)
	else:
		var start := randi() % 100000
		for i in 3:
			_add_person(BodyProfile.random(start + i))
	_fill_person_option()
	show_person(0)
	show_tab(BODY_TAB)


func _add_person(b: BodyProfile) -> void:
	people.append(b)
	originals.append(b.to_dict())


# ================================================================ actions

func show_person(i: int) -> void:
	person = people[i]
	person_option.select(i)
	body_map.set_body(person)
	if selected == "" or not person.anatomy().has_part(selected):
		selected = person.anatomy().sided("hand", person.main_side())
	body_map.select(selected)
	_refresh()


func new_person(seed_number := -1) -> void:
	if seed_number < 0:
		seed_number = randi() % 100000
	_add_person(BodyProfile.random(seed_number))
	_fill_person_option()
	show_person(people.size() - 1)


## Puts every person back as they came in.
func reset_body() -> void:
	for i in people.size():
		people[i] = BodyProfile.from_dict(originals[i])
	_sheet_events.clear()
	_logs.clear()
	show_person(maxi(0, person_option.selected))


func select_part(part_id: String) -> void:
	if not person.anatomy().has_part(part_id):
		return
	selected = part_id
	body_map.select(part_id)
	_show_part()


func set_map_mode(mode: String) -> void:
	body_map.set_mode(mode)
	for m in mode_buttons:
		mode_buttons[m].set_pressed_no_signal(m == mode)


func show_tab(i: int) -> void:
	tab = i
	if tab_bar.current_tab != i:
		tab_bar.set_block_signals(true)
		tab_bar.current_tab = i
		tab_bar.set_block_signals(false)
	for k in pages.size():
		pages[k].visible = k == i
	_show_page()


## Cuts the picked part off (with everything hanging from it).
func cut_selected() -> void:
	var p: Dictionary = person.anatomy().part(selected)
	if p["internal"] or person.is_missing(selected):
		return
	person.lose_part(selected, _sheet_event(), "tissue", "cut off")
	# The stump bleeds: a limb's until someone stops it, a finger's or an ear's clots.
	if p["kind"] in ["segment", "joint"]:
		person.artery += CombatResolver.STUMP_BLEED * float(HealingData.FROM_FIGHT["artery"])
	else:
		person.bleeding += CombatResolver.SMALL_STUMP_BLEED * float(HealingData.FROM_FIGHT["small"])
	_refresh()


## Makes the picked part whole again (and whatever was lost with it).
func heal_selected() -> void:
	var lost_with: String = person.missing.get(selected, "")
	person.restore_part(lost_with if lost_with != "" else selected)
	_refresh()


## Sets one tissue of the picked part (0..1). The sheet keeps one record per
## tissue in its own event and updates it as the slider moves.
func set_tissue(tissue_id: String, value: float) -> void:
	if person.is_missing(selected):
		return
	var ev_id := _sheet_event()
	# A new wound: whatever was healing there starts again from here.
	person.healing.erase(selected + "|" + tissue_id)
	person.set_condition(selected, tissue_id, value)
	var e := person.event(ev_id)
	var record: Dictionary = {}
	for inj in e["injuries"]:
		if inj["part"] == selected and inj["tissue"] == tissue_id:
			record = inj
	var severity := snappedf(1.0 - clampf(value, 0.0, 1.0), 0.01)
	if record.is_empty():
		person.injure(selected, tissue_id, value, "set by hand", ev_id)
		for inj in e["injuries"]:
			if inj["part"] == selected and inj["tissue"] == tissue_id:
				record = inj
	record["severity"] = severity
	record["status"] = "fresh"
	if value >= 0.995:
		# Made whole by hand: nothing is left to heal there.
		for old in person.history:
			for inj in old["injuries"]:
				if inj["part"] == selected and inj["tissue"] == tissue_id and inj["status"] in ["fresh", "healing"]:
					inj["status"] = "healed"
					inj["left"] = 1.0
	_refresh(false)


func set_today(what: String, value: float) -> void:
	match what:
		"pain":
			person.pain = value
		"fatigue":
			person.fatigue = value
		"fever":
			person.fever = value
		"blood":
			person.blood = value
	_refresh(false)


## Lets time go by for the person on the card: wounds swell, heal, get
## infected or worse, bleed (see body/healing.gd).
func pass_time(days: float) -> void:
	if not person.alive:
		return
	var notes := Healing.advance(person, days)
	if notes.is_empty():
		_log_add(person.day, "%s went by, nothing new" % _cap(_span_text(days)))
	for n in notes:
		_log_add(float(n[0]), str(n[1]))
	_refresh()


func set_care(i: int) -> void:
	person.care = HealingData.CARE[clampi(i, 0, HealingData.CARE.size() - 1)]
	_refresh(false)


func set_activity(i: int) -> void:
	person.activity = HealingData.ACTIVITY[clampi(i, 0, HealingData.ACTIVITY.size() - 1)]
	_refresh(false)


## Something happens to them outside a fight (HealingData.ACCIDENTS), on the
## side of the picked part where it could be either side.
func happen(accident_id: String) -> void:
	if not person.alive or not HealingData.ACCIDENTS.has(accident_id):
		return
	var side := ""
	if selected != "" and person.anatomy().has_part(selected):
		side = person.anatomy().part(selected)["side"]
	var ev_id := Healing.accident(person, accident_id, side)
	var e := person.event(ev_id)
	_log_add(person.day, _cap(e["cause"]))
	if not e["injuries"].is_empty():
		selected = e["injuries"][0]["part"]
		body_map.select(selected)
	_refresh()


func _log_add(day: float, text: String) -> void:
	if not _logs.has(person):
		_logs[person] = []
	_logs[person].append([day, text])


static func _span_text(days: float) -> String:
	if is_equal_approx(days, 0.25):
		return "6 hours"
	if is_equal_approx(days, 1.0):
		return "a day"
	if is_equal_approx(days, 7.0):
		return "a week"
	if is_equal_approx(days, 30.0):
		return "a month"
	return "%s days" % str(snappedf(days, 0.1))


## Shows why a bar is what it is ("act:walk" or "grip_power:right").
func pick_meter(key: String) -> void:
	picked_key = key
	activity_meters.select(key)
	function_meters.select(key)
	_show_why()


func go_back() -> void:
	var to := BodyProfile.back_to
	BodyProfile.to_show = []
	BodyProfile.back_to = ""
	get_tree().change_scene_to_file(to if to != "" else "res://scenes/menu.tscn")


## The sheet's own event for today (one a day, so the history shows when).
func _sheet_event() -> int:
	var today := floori(person.day)
	if _sheet_events.has(person):
		var pair: Array = _sheet_events[person]
		if int(pair[1]) == today and not person.event(int(pair[0])).is_empty():
			return int(pair[0])
	var id := person.begin_event(SHEET_CAUSE, "now" if person.day <= 0.0 else "day %d" % today)
	_sheet_events[person] = [id, today]
	return id


# ================================================================ showing it

## Works everything out again and shows it. part_too = false while a slider
## of the part panel is being dragged (rebuilding it would drop the slider).
func _refresh(part_too := true) -> void:
	result = BodyFunctions.evaluate(person)
	_show_header()
	body_map.queue_redraw()
	if part_too:
		_show_part()
	else:
		_update_part_values()
	_show_meters()
	_show_warnings()
	_show_limits()
	_show_why()
	_show_time()
	_forecast_dirty = true
	set_process(true)
	_show_page()


func _process(_delta: float) -> void:
	# The forecast lets a copy of the body live a year: once a frame at most.
	if _forecast_dirty:
		_show_forecast()
	set_process(false)


func _show_header() -> void:
	name_label.text = person.name
	var bits: Array[String] = ["%d years old" % person.age, person.hand_text(),
			"%d cm" % roundi(person.height_cm), "%d kg" % roundi(person.mass_kg), person.build_text()]
	if person.notes.has("role"):
		bits.push_front(str(person.notes["role"]))
	summary_label.text = ", ".join(bits)
	if not person.alive:
		summary_label.append_text("   [color=#e0644a]dead: %s[/color]" % person.cause_of_death)
	var h := overall_health()
	health_bar.size.x = 160.0 * h
	health_bar.color = BodyMap.colour_of(h)
	health_text.text = "%d%%" % roundi(100.0 * h)


## One number for the whole person (like an old game's health bar): the body
## functions on average, pulled down by the worst one, and by how they are today.
## r: a BodyFunctions.evaluate result (the person now if left out).
func overall_health(r := {}, alive := true) -> float:
	if r.is_empty():
		r = result
		alive = person.alive
	if not alive:
		return 0.0
	var sum := 0.0
	var worst := 1.0
	var n := 0
	for fid in r["functions"]:
		var v := float(r["functions"][fid]["value"])
		sum += v
		worst = minf(worst, v)
		n += 1
	var body_value := 0.7 * sum / maxf(1.0, n) + 0.3 * worst
	return clampf(body_value * float(r["readiness"]["value"]), 0.0, 1.0)


func _show_part() -> void:
	for c in tissue_box.get_children():
		c.queue_free()
	tissue_sliders.clear()
	tissue_values.clear()
	tissue_states.clear()
	if selected == "":
		return
	var a := person.anatomy()
	var p: Dictionary = a.part(selected)
	part_title.text = _cap(p["name"])
	var lost := person.is_missing(selected)
	for layer in p["tissues"]:
		var tid: String = layer[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		tissue_box.add_child(row)
		var l := _label(row, layer[2], TEXT, 13)
		l.custom_minimum_size = Vector2(150, 0)
		l.clip_text = true
		l.tooltip_text = "%s (%s)" % [layer[2], a.tissues[tid]["name"]]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		var s := HSlider.new()
		s.min_value = 0
		s.max_value = 100
		s.step = 1
		s.custom_minimum_size = Vector2(110, 0)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.focus_mode = Control.FOCUS_NONE
		s.editable = not lost
		s.set_value_no_signal(roundf(100.0 * person.condition(selected, tid)))
		s.value_changed.connect(func(v: float) -> void: set_tissue(tid, v / 100.0))
		row.add_child(s)
		tissue_sliders[tid] = s
		var v := _label(row, "", TEXT, 13)
		v.custom_minimum_size = Vector2(40, 0)
		tissue_values[tid] = v
		var st := _label(tissue_box, "", Color("#e0a44a"), 11)
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st.custom_minimum_size = Vector2(300, 0)
		tissue_states[tid] = st
	cut_button.disabled = p["internal"] or lost
	cut_button.tooltip_text = "Inside the body: use the sliders." if p["internal"] else \
			"Cut the %s off, with everything that hangs from it." % p["name"]
	_update_part_values()


## Text and numbers of the part panel (the sliders stay where they are).
func _update_part_values() -> void:
	if selected == "":
		return
	var a := person.anatomy()
	var p: Dictionary = a.part(selected)
	var lost := person.is_missing(selected)
	for tid in tissue_values:
		var c := person.condition(selected, tid)
		tissue_values[tid].text = "%d%%" % roundi(100.0 * c)
		tissue_values[tid].add_theme_color_override("font_color", BodyMap.colour_of(c).lightened(0.25))
		var state := Healing.state_text(person, selected, tid)
		tissue_states[tid].text = "      " + state if state != "" else ""
		tissue_states[tid].visible = state != ""
		tissue_sliders[tid].set_value_no_signal(roundf(100.0 * c))
	heal_button.disabled = not lost and not person.tissue.has(selected) and int(person.lost_count.get(selected, 0)) == 0
	var t := ""
	var kind_words := {"segment": "body part", "joint": "joint", "digit": "finger or toe", "sense": "sense organ",
			"bone": "bone", "spine": "part of the spine", "organ": "organ", "teeth": "teeth"}
	t += "[color=#8a8072]%s" % kind_words.get(p["kind"], p["kind"])
	if p["parent"] != "":
		t += ", %s %s" % ["inside the" if p["internal"] else "hangs from the", a.part(p["parent"])["name"]]
	t += "[/color]\n"
	if lost:
		var with: String = person.missing[selected]
		if with != selected:
			t += "[color=#e0644a]Lost with the %s.[/color]\n" % a.part(with)["name"]
		else:
			t += "[color=#e0644a]Lost.[/color]\n"
	else:
		t += "Health %d%%" % roundi(100.0 * person.part_health(selected))
		if int(p["count"]) > 0:
			t += ", %d of %d left" % [int(p["count"]) - int(person.lost_count.get(selected, 0)), int(p["count"])]
		t += "\n"
		if _steered(selected):
			var c := person.control(selected)
			t += "Brain's signal: %d%%" % roundi(100.0 * c)
			var blocker := person.control_blocker(selected)
			if blocker != "" and c < 0.999:
				t += " [color=#e0644a](weak at the [url=part:%s]%s[/url])[/color]" % [blocker, a.part(blocker)["name"]]
			t += "\n"
	part_info.text = ""
	part_info.append_text(t)
	# What it is good for.
	var r := ""
	var roles := a.roles_of(selected)
	roles.sort_custom(func(x: Array, y: Array) -> bool: return float(x[1]) > float(y[1]))
	for role in roles:
		var f: Dictionary = a.functions[role[0]]
		var v := float(result["functions"][role[0]]["value"])
		if role[2] == "does":
			r += "• [url=fn:%s]%s[/url] [color=#8a8072](%d%% of it)[/color] %d%%\n" % [role[0], f["label"],
					roundi(100.0 * float(role[1])), roundi(100.0 * v)]
		else:
			r += "• [url=fn:%s]%s[/url] [color=#8a8072](needs it)[/color] %d%%\n" % [role[0], f["label"], roundi(100.0 * v)]
	if r == "":
		r = "[color=#8a8072]No body function counts on it directly.[/color]\n"
	roles_label.text = ""
	roles_label.append_text(r)
	# What happened to it.
	var h := ""
	for pair in person.injuries_of(selected):
		h += "• " + _injury_line(pair[0], pair[1], false) + "\n"
		var course := _course_text(pair[1])
		if course != "":
			h += "     [color=#8a8072]%s[/color]\n" % course
	for sc in person.scars:
		if sc["part"] == selected:
			h += "• [color=#8a8072]scar on the %s[/color]\n" % BodyFunctions.tissue_label(person, selected, sc["tissue"])
	if h == "":
		h = "[color=#8a8072]Nothing written down.[/color]\n"
	injuries_label.text = ""
	injuries_label.append_text(h)
	# Today.
	for key in today_sliders:
		var v := 0.0
		match key:
			"pain":
				v = person.pain
				today_values[key].text = "%d" % roundi(v)
			"fatigue":
				v = person.fatigue
				today_values[key].text = "%d%%" % roundi(100 * v)
			"fever":
				v = person.fever
				today_values[key].text = "%d%%" % roundi(100 * v)
			"blood":
				v = person.blood
				today_values[key].text = "%d%%" % roundi(100 * v)
		today_sliders[key].set_value_no_signal(v)


## Does the brain steer this part (does any function need its signal)?
func _steered(part_id: String) -> bool:
	var a := person.anatomy()
	if a.signal_tissue(part_id) != "":
		return true
	for role in a.roles_of(part_id):
		if a.functions[role[0]]["nerve"]:
			return true
	return false


func _show_meters() -> void:
	var a := person.anatomy()
	var rows := []
	var order: Array = ACTIVITY_ORDER.duplicate()
	for aid in a.activities:
		if not order.has(aid):
			order.append(aid)
	for aid in order:
		if not result["activities"].has(aid):
			continue
		var r: Dictionary = result["activities"][aid]
		var note := ""
		if r["blocked"] != "":
			note = "can't"
		rows.append({"label": a.activities[aid]["name"], "keys": ["act:" + aid], "values": [float(r["value"])],
				"notes": [note]})
	activity_meters.set_rows(rows)
	activity_meters.select(picked_key)
	var frows := []
	var group := ""
	var done := {}
	for fid in a.function_order:
		var f: Dictionary = a.functions[fid]
		if done.has(f["template"]):
			continue
		done[f["template"]] = true
		if f["group"] != group:
			group = f["group"]
			frows.append({"header": group})
		if f["side"] != "":
			var keys := [f["template"] + ":right", f["template"] + ":left"]
			frows.append({"label": f["name"], "keys": keys,
					"values": [float(result["functions"][keys[0]]["value"]), float(result["functions"][keys[1]]["value"])]})
		else:
			frows.append({"label": f["name"], "keys": [fid], "values": [float(result["functions"][fid]["value"])]})
	function_meters.set_rows(frows)
	function_meters.select(picked_key)


func _show_warnings() -> void:
	var a := person.anatomy()
	var t := ""
	if not person.alive:
		t += "[color=#e0644a][b]Dead[/b]: %s.[/color]\n" % person.cause_of_death
	for fid in a.function_order:
		var f: Dictionary = a.functions[fid]
		var v := float(result["functions"][fid]["value"])
		if f["vital"] and v < 0.5:
			t += "[color=#e0644a][b]%s at %d%%[/b]: %s[/color]\n" % [_cap(f["name"]), roundi(100 * v),
					"deadly." if v <= 0.1 else "deadly without help."]
	if person.blood <= 0.35 and person.alive:
		t += "[color=#e0644a][b]Too little blood[/b]: they can't stand or stay awake.[/color]\n"
	var flow := person.bleeding + person.artery + person.inner
	if flow > 0.0005 and person.alive:
		t += "[color=#e0644a][b]Bleeding[/b]: %s of their blood an hour" % _percent_text(flow)
		if person.artery > 0.0 and person.care == "none":
			t += ", from an open artery or a stump: it only stops with care."
		elif person.inner > 0.0:
			t += ", inside, from a wounded organ: rest and a healer slow it."
		else:
			t += "."
		t += "[/color]\n"
	var infected: Array[String] = []
	for key in person.healing:
		var st: Dictionary = person.healing[key]
		var pname: String = a.part(st["part"])["name"]
		if float(st["infection"]) > 0.0 and not infected.has(pname):
			infected.append(pname)
	if not infected.is_empty() and person.alive:
		t += "[color=#e0644a][b]Infected[/b]: the %s. Fever; without a healer it can spread to the blood and kill.[/color]\n" \
				% " and the ".join(infected)
	elif Healing.infection_risk(person) == "high" and person.alive:
		t += "[color=#e0a44a][b]Open wounds[/b]: high risk of infection without care.[/color]\n"
	warn_label.visible = t != ""
	warn_label.text = ""
	warn_label.append_text(t.strip_edges())


func _show_limits() -> void:
	var t := ""
	var lims := BodyFunctions.limitations(person, result)
	for i in mini(lims.size(), 7):
		var l: Dictionary = lims[i]
		t += "• [url=fn:%s]%s[/url] %d%%" % [l["key"], l["label"], roundi(100.0 * float(l["value"]))]
		var why := BodyFunctions.reason_text(person, l["reason"])
		if why != "":
			t += "[color=#8a8072]: %s[/color]" % why
		t += "\n"
	if lims.size() > 7:
		t += "[color=#8a8072]...and %d more (see the bars below).[/color]\n" % (lims.size() - 7)
	if t == "":
		t = "[color=#8fc46a]Nothing: the body works fully.[/color]"
	limits_label.text = ""
	limits_label.append_text(t.strip_edges())


func _show_why() -> void:
	why_label.text = ""
	if picked_key == "":
		why_label.append_text("[color=#8a8072]Click a bar to see what lowers it, or a body part on the map.[/color]")
		return
	var a := person.anatomy()
	var t := ""
	if picked_key.begins_with("act:"):
		var aid := picked_key.substr(4)
		var r: Dictionary = result["activities"][aid]
		t += "[b]%s: %d%%[/b]" % [_cap(a.activities[aid]["name"]), roundi(100.0 * float(r["value"]))]
		var ready: Dictionary = result["readiness"]
		if float(r["today"]) < float(r["value"]) - 0.005:
			t += "  [color=#8a8072]today %d%% (%s)[/color]" % [roundi(100.0 * float(r["today"])), _today_text(ready)]
		t += "\n"
		if r["blocked"] != "":
			var need := _required(aid, r["blocked"])
			t += "[color=#e0644a]Impossible: it needs [url=fn:%s]%s[/url] at %d%% or more, and it is %d%%.[/color]\n" % [
					r["blocked"], a.functions[r["blocked"]]["label"], roundi(100.0 * need),
					roundi(100.0 * float(result["functions"][r["blocked"]]["value"]))]
		if r["reasons"].is_empty():
			t += "[color=#8fc46a]Nothing in the body holds it back.[/color]"
		for reason in r["reasons"]:
			var fid: String = reason["function"]
			var fr: Dictionary = result["functions"][fid]
			t += "• [url=fn:%s]%s[/url] %d%%  [color=#e0644a]−%d%%[/color]\n" % [fid, a.functions[fid]["label"],
					roundi(100.0 * float(fr["value"])), roundi(100.0 * float(reason["amount"]))]
			if not fr["reasons"].is_empty():
				t += "      [color=#8a8072]because:[/color] %s\n" % _reason_link(fr["reasons"][0])
	else:
		var r: Dictionary = result["functions"][picked_key]
		var f: Dictionary = a.functions[picked_key]
		t += "[b]%s: %d%%[/b]\n" % [_cap(f["label"]), roundi(100.0 * float(r["value"]))]
		if f["hint"] != "":
			t += "[color=#8a8072]%s[/color]\n" % f["hint"]
		if r["reasons"].is_empty():
			t += "[color=#8fc46a]Nothing wrong: it works fully.[/color]"
		for reason in r["reasons"]:
			t += "• %s  [color=#e0644a]−%d%%[/color]\n" % [_reason_link(reason), roundi(100.0 * float(reason["amount"]))]
	why_label.append_text(t.strip_edges())


## A part reason as text with a link to the part.
func _reason_link(r: Dictionary) -> String:
	var text := BodyFunctions.reason_text(person, r)
	if r.get("part", "") != "":
		return "[url=part:%s]%s[/url]" % [r["part"], text]
	return text


## The least an activity needs of a function (its "requires", by the
## person's own hands: "grip_power:main" is their right or left).
func _required(aid: String, fid: String) -> float:
	var req: Dictionary = person.anatomy().activities[aid].get("requires", {})
	for k in req:
		if BodyFunctions.resolve_key(person, k) == fid:
			return float(req[k])
	return 0.0


## "fight with a weapon" -> "Fight with a weapon" (capitalize() would make
## every word start with a capital).
static func _cap(text: Variant) -> String:
	var t := str(text)
	return t.substr(0, 1).to_upper() + t.substr(1) if t != "" else t


## 0.8 -> "80%", 0.004 -> "0.4%".
static func _percent_text(share: float) -> String:
	if share >= 0.0995:
		return "%d%%" % roundi(100.0 * share)
	return "%s%%" % str(snappedf(100.0 * share, 0.1))


static func _today_text(ready: Dictionary) -> String:
	var bits: Array[String] = []
	if float(ready["pain"]) < 0.99:
		bits.append("pain")
	if float(ready["fatigue"]) < 0.99:
		bits.append("tiredness")
	if float(ready["fever"]) < 0.99:
		bits.append("fever")
	if float(ready["blood"]) < 0.99:
		bits.append("blood loss")
	return ", ".join(bits)


func _injury_line(e: Dictionary, inj: Dictionary, with_part: bool) -> String:
	var a := person.anatomy()
	var t := ""
	if with_part:
		var pname: String = a.part(inj["part"])["name"] if a.has_part(inj["part"]) else inj["part"]
		t += "[url=part:%s]%s[/url]" % [inj["part"], pname]
		if inj["tissue"] != "":
			t += ", %s" % BodyFunctions.tissue_label(person, inj["part"], inj["tissue"])
		t += ": "
	elif inj["tissue"] != "":
		t += "%s: " % BodyFunctions.tissue_label(person, inj["part"], inj["tissue"])
	elif inj["part"] != selected and a.has_part(inj["part"]):
		t += "the %s: " % a.part(inj["part"])["name"]
	t += str(inj["kind"])
	if inj["tissue"] != "" and float(inj["severity"]) > 0.0:
		t += " (−%d%%)" % roundi(100.0 * float(inj["severity"]))
	var status: String = inj["status"]
	var word := status
	if inj.has("outcome"):
		word += " (%s)" % inj["outcome"]
	t += " [color=%s]%s[/color]" % [STATUS_COLOURS.get(status, "#8a8072"), word]
	if inj["precision"] == "region":
		t += " [color=#8a8072](big battle: only the body area is known)[/color]"
	if not with_part:
		t += " [color=#8a8072]- %s, %s[/color]" % [e["cause"], e["when"]]
	return t


## How an injury went on: "day 2 got infected, day 9 the infection is gone".
static func _course_text(inj: Dictionary) -> String:
	var bits: Array[String] = []
	for c in inj.get("course", []):
		bits.append("day %d %s" % [int(c[0]), c[1]])
	return ", ".join(bits)


func _show_time() -> void:
	var hours := roundi((person.day - floorf(person.day)) * 24.0)
	day_label.text = "Day %d" % floori(person.day) + (" +%dh" % hours if hours > 0 and hours < 24 else "")
	care_option.select(maxi(0, HealingData.CARE.find(person.care)))
	activity_option.select(maxi(0, HealingData.ACTIVITY.find(person.activity)))
	for b in time_buttons:
		b.disabled = not person.alive
	happen_button.disabled = not person.alive
	accident_option.disabled = not person.alive
	var t := ""
	var entries: Array = _logs.get(person, [])
	for i in range(entries.size() - 1, maxi(-1, entries.size() - 4), -1):
		t += "[color=#8a8072]Day %d:[/color] %s\n" % [floori(float(entries[i][0])), entries[i][1]]
	if t == "":
		if person.alive:
			t = "[color=#8a8072]Pick the care and what they do, then let time pass: wounds swell, heal, may get infected, and leave scars.[/color]"
		else:
			t = "[color=#e0644a]Dead: time no longer passes for them. Reset body brings them back.[/color]"
	log_label.text = ""
	log_label.append_text(t.strip_edges())


## What they can do in a week, a month... if all goes well (no new infection
## or setback), with the care and work picked above.
func _show_forecast() -> void:
	_forecast_dirty = false
	forecast_label.text = ""
	var moving := person.alive and (not person.healing.is_empty() or person.bleeding + person.artery + person.inner > 0.0
			or person.blood < 0.999)
	if person.alive and not moving:
		for e in person.history:
			for inj in e["injuries"]:
				if inj["status"] == "fresh":
					moving = true
	forecast_title.visible = moving
	forecast_label.visible = moving
	if not moving:
		return
	var a := person.anatomy()
	var ahead := Healing.forecast(person, FORECAST_DAYS)
	# Rows: overall, what they can't do fully now, then the weakest functions.
	var rows := [["Overall health", ""]]
	var acts := []
	for aid in result["activities"]:
		var v := float(result["activities"][aid]["value"])
		if v < 0.97:
			acts.append([aid, v])
	acts.sort_custom(func(x: Array, y: Array) -> bool: return float(x[1]) < float(y[1]))
	for i in mini(4, acts.size()):
		rows.append([_cap(a.activities[acts[i][0]]["name"]), "act:" + acts[i][0]])
	var lims := BodyFunctions.limitations(person, result)
	for i in mini(3, lims.size()):
		rows.append([_cap(lims[i]["label"]), str(lims[i]["key"])])
	var t := "[table=%d]" % (2 + FORECAST_DAYS.size())
	t += "[cell expand=4][/cell][cell expand=1][color=#8a8072]now[/color][/cell]"
	for n in FORECAST_NAMES:
		t += "[cell expand=1][color=#8a8072]%s[/color][/cell]" % n
	for row in rows:
		var key: String = row[1]
		if key == "":
			t += "[cell]%s[/cell]" % row[0]
		else:
			t += "[cell][url=fn:%s]%s[/url][/cell]" % [key, row[0]]
		t += "[cell]%s[/cell]" % _forecast_value(result, person.alive, key)
		for f in ahead:
			t += "[cell]%s[/cell]" % _forecast_value(f["result"], f["alive"], key)
	t += "[/table]\n"
	var how := "[color=#8a8072]If all goes well (no new infection or setback), with %s and %s." % [
			HealingData.CARE_NAMES[maxi(0, HealingData.CARE.find(person.care))].to_lower(),
			HealingData.ACTIVITY_NAMES[maxi(0, HealingData.ACTIVITY.find(person.activity))].to_lower()]
	var risk := Healing.infection_risk(person)
	for key in person.healing:
		if float(person.healing[key]["infection"]) > 0.0:
			how += " The infection is counted on as it goes now; it may also turn round, or spread to the blood."
			risk = ""
			break
	if risk != "":
		how += " Risk of infection: [/color][color=%s]%s[/color][color=#8a8072]." % ["#e0644a" if risk == "high" else "#e0a44a", risk]
	t += how + "[/color]"
	forecast_label.append_text(t)


func _forecast_value(r: Dictionary, alive: bool, key: String) -> String:
	if not alive:
		return "[color=#e0644a]dead[/color]"
	var v := 0.0
	if key == "":
		v = overall_health(r, true)
	elif key.begins_with("act:"):
		v = float(r["activities"][key.substr(4)]["value"])
	else:
		v = float(r["functions"][key]["value"])
	return "[color=#%s]%d%%[/color]" % [BodyMap.colour_of(v).lightened(0.3).to_html(false), roundi(100.0 * v)]


# ================================================================ the other tabs

func _show_page() -> void:
	match tab:
		0:
			_show_profile()
		2:
			_show_skills()
		4:
			_show_history()
		5:
			_show_equipment()


func _show_profile() -> void:
	var t := "[font_size=20][color=#e0a44a]%s[/color][/font_size]\n" % person.name
	if person.notes.has("role"):
		t += "%s\n" % person.notes["role"]
	t += "\n[color=#e0a44a]Who they are[/color]\n"
	t += "%s, %d years old, %s\n" % [_cap(person.species), person.age, person.hand_text()]
	t += "%d cm tall, %d kg\n" % [roundi(person.height_cm), roundi(person.mass_kg)]
	t += "\n[color=#e0a44a]Build[/color] [color=#8a8072](1.00 = an average person)[/color]\n"
	t += "Strength %.2f, agility %.2f, toughness %.2f: %s\n" % [person.strength, person.agility, person.toughness,
			person.build_text()]
	t += "\n[color=#e0a44a]Health[/color]\n"
	t += "Overall %d%%. " % roundi(100.0 * overall_health())
	var lims := BodyFunctions.limitations(person, result)
	if lims.is_empty():
		t += "The body works fully.\n"
	else:
		t += "Limited: %s.\n" % ", ".join(lims.slice(0, 4).map(func(l: Dictionary) -> String: return l["label"]))
	if not person.missing.is_empty():
		var lost: Array[String] = []
		for pid in person.missing:
			if person.missing[pid] == pid:
				lost.append(person.anatomy().part(pid)["name"])
		t += "Lost: %s.\n" % ", ".join(lost)
	if not person.alive:
		t += "[color=#e0644a]Dead: %s.[/color]\n" % person.cause_of_death
	t += "\n[color=#e0a44a]Healing[/color]\n"
	t += "Day %d of their story. %s, %s.\n" % [floori(person.day),
			HealingData.CARE_NAMES[maxi(0, HealingData.CARE.find(person.care))],
			HealingData.ACTIVITY_NAMES[maxi(0, HealingData.ACTIVITY.find(person.activity))].to_lower()]
	var mending: Array[String] = []
	for key in person.healing:
		var pname: String = person.anatomy().part(person.healing[key]["part"])["name"]
		if not mending.has(pname):
			mending.append(pname)
	if mending.is_empty():
		t += "Nothing is healing now.\n"
	else:
		t += "Still healing: %s.\n" % ", ".join(mending)
	var infected: Array[String] = []
	for key in person.healing:
		var pname: String = person.anatomy().part(person.healing[key]["part"])["name"]
		if float(person.healing[key]["infection"]) > 0.0 and not infected.has(pname):
			infected.append(pname)
	if not infected.is_empty():
		t += "[color=#e0644a]Infected: %s (fever %d%%).[/color]\n" % [", ".join(infected), roundi(100.0 * person.fever)]
	if person.chronic_pain >= 0.5:
		t += "Old injuries ache for good (pain %d of 100).\n" % roundi(person.chronic_pain)
	if not person.scars.is_empty():
		t += "%d scar%s.\n" % [person.scars.size(), "" if person.scars.size() == 1 else "s"]
	t += "\n[color=#e0a44a]Personality, needs and mood[/color]\n"
	t += "[color=#8a8072]Come with stage 3 (life outside combat).[/color]\n"
	profile_label.text = ""
	profile_label.append_text(t)


func _show_skills() -> void:
	var t := ""
	if person.notes.has("skills"):
		t += "[color=#e0a44a]Fighting skills[/color] [color=#8a8072](0 = raw, 10 = legendary; \"now\" is with the wounds they have)[/color]\n\n"
		for sk in person.notes["skills"]:
			var lvl := int(sk[1])
			var now := float(sk[2])
			t += "%s: %s (%d)" % [_cap(sk[0]), Soldier.skill_name(lvl), lvl]
			if now < lvl - 0.05:
				t += "  [color=#e0644a]now %.1f[/color]" % now
			t += "\n"
		t += "\n"
	t += "[color=#e0a44a]Work and everyday skills[/color]\n[color=#8a8072]Come with stage 3 (life outside combat): trades, learning, and what an injury does to them.[/color]"
	skills_label.text = ""
	skills_label.append_text(t)


func _show_history() -> void:
	var t := "[color=#e0a44a]What happened to their body[/color] [color=#8a8072](newest first; click a part to see it)[/color]\n\n"
	if person.history.is_empty():
		t += "[color=#8a8072]Nothing yet.[/color]"
	for i in range(person.history.size() - 1, -1, -1):
		var e: Dictionary = person.history[i]
		t += "[b]%s[/b] [color=#8a8072](%s)[/color]\n" % [_cap(e["cause"]), e["when"]]
		if e["injuries"].is_empty():
			t += "   [color=#8a8072]no injuries[/color]\n"
		var shown := 0
		for inj in e["injuries"]:
			if shown >= 40:
				t += "   [color=#8a8072]...and %d more[/color]\n" % (e["injuries"].size() - shown)
				break
			t += "   • %s\n" % _injury_line(e, inj, true)
			var course := _course_text(inj)
			if course != "":
				t += "        [color=#8a8072]%s[/color]\n" % course
			shown += 1
		t += "\n"
	history_label.text = ""
	history_label.append_text(t)


func _show_equipment() -> void:
	var t := ""
	if person.notes.has("gear"):
		t += "[color=#e0a44a]Carried into the fight[/color]\n"
		for g in person.notes["gear"]:
			t += "• %s\n" % g
		if not person.notes.get("dropped", []).is_empty():
			t += "\n[color=#e0a44a]Dropped[/color]\n"
			for g in person.notes["dropped"]:
				t += "• %s\n" % g
		t += "\n"
	t += "[color=#8a8072]Belongings and tools come with stage 3. Gear and armour are put together in the Armoury.[/color]"
	equipment_label.text = ""
	equipment_label.append_text(t)


func _on_link(meta: Variant) -> void:
	var s := str(meta)
	if s.begins_with("part:"):
		if tab != BODY_TAB:
			show_tab(BODY_TAB)
		select_part(s.substr(5))
	elif s.begins_with("fn:"):
		if tab != BODY_TAB:
			show_tab(BODY_TAB)
		pick_meter(s.substr(3))


# ================================================================ building the screen

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.047, 0.04)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)
	# Top bar: who, the health bar, the buttons.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_theme_constant_override("separation", 0)
	top.add_child(who)
	name_label = _label(who, "", GOLD, 26)
	summary_label = _rich(who, 13)
	summary_label.scroll_active = false
	var hb := VBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(hb)
	_label(hb, "Overall health", DIM, 12)
	var hrow := HBoxContainer.new()
	hb.add_child(hrow)
	var back := ColorRect.new()
	back.color = Color(0.16, 0.12, 0.1)
	back.custom_minimum_size = Vector2(160, 12)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(back)
	health_bar = ColorRect.new()
	health_bar.size = Vector2(160, 12)
	back.add_child(health_bar)
	health_text = _label(hrow, "", TEXT, 14)
	health_text.custom_minimum_size = Vector2(44, 0)
	person_option = OptionButton.new()
	person_option.custom_minimum_size = Vector2(170, 34)
	person_option.focus_mode = Control.FOCUS_NONE
	person_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	person_option.tooltip_text = "Whose card to show."
	person_option.item_selected.connect(show_person)
	top.add_child(person_option)
	_button(top, "New person", func() -> void: new_person(), "Someone new, with their own body and past.")
	_button(top, "Reset body", reset_body, "Undo everything tried on this screen.")
	_button(top, "Back", go_back, "")
	# Tabs.
	tab_bar = TabBar.new()
	for t in TABS:
		tab_bar.add_tab(t)
	tab_bar.focus_mode = Control.FOCUS_NONE
	tab_bar.tab_changed.connect(show_tab)
	root.add_child(tab_bar)
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.clip_contents = true
	root.add_child(stack)
	for i in TABS.size():
		var page: Control
		if i == BODY_TAB:
			page = _build_body_page()
		else:
			page = _build_text_page(i)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stack.add_child(page)
		pages.append(page)


func _build_text_page(i: int) -> Control:
	var panel := _panel()
	var r := _rich(panel, 14)
	r.scroll_active = true
	r.fit_content = false
	match i:
		0:
			profile_label = r
		2:
			skills_label = r
		3:
			relations_label = r
			r.append_text("[color=#e0a44a]Relations[/color]\n[color=#8a8072]Family, friends, rivals and who helps whom come with stage 3 (life outside combat). Example from the plan: a carpenter who hurts their main hand gets help from a neighbour, takes lighter work, and comes back when the hand heals.[/color]")
		4:
			history_label = r
		5:
			equipment_label = r
	return panel


func _build_body_page() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	# Left: the body map.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(420, 0)
	left.add_theme_constant_override("separation", 4)
	row.add_child(left)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 4)
	left.add_child(modes)
	var group := ButtonGroup.new()
	for m in BodyMap.MODES:
		var b := Button.new()
		b.text = MODE_NAMES[m]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = m == "body"
		b.pressed.connect(func() -> void: set_map_mode(m))
		modes.add_child(b)
		mode_buttons[m] = b
	body_map = BodyMap.new()
	body_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_map.part_picked.connect(select_part)
	body_map.part_hovered.connect(func(pid: String) -> void:
		hover_label.text = body_map.tooltip_of(pid) if pid != "" else "Click a part to see it. Their right side is on your left.")
	left.add_child(body_map)
	hover_label = _label(left, "Click a part to see it. Their right side is on your left.", DIM, 12)
	hover_label.clip_text = true
	# Middle: the picked part.
	var mid_panel := _panel()
	mid_panel.custom_minimum_size = Vector2(345, 0)
	row.add_child(mid_panel)
	var mid_scroll := ScrollContainer.new()
	mid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid_panel.add_child(mid_scroll)
	part_box = VBoxContainer.new()
	part_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part_box.add_theme_constant_override("separation", 4)
	mid_scroll.add_child(part_box)
	part_title = _label(part_box, "", GOLD, 20)
	part_info = _rich(part_box, 13)
	_label(part_box, "Tissues, outside in", GOLD, 14)
	tissue_box = VBoxContainer.new()
	tissue_box.add_theme_constant_override("separation", 1)
	part_box.add_child(tissue_box)
	_label(part_box, "Move a slider to try a wound: 100% is healthy, 0% destroyed.", DIM, 11)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 6)
	part_box.add_child(brow)
	cut_button = _button(brow, "Cut off", cut_selected, "")
	heal_button = _button(brow, "Heal", heal_selected, "Make this part whole again at once. To watch it heal, let time pass (right).")
	_label(part_box, "Takes part in", GOLD, 14)
	roles_label = _rich(part_box, 12)
	_label(part_box, "What happened to it", GOLD, 14)
	injuries_label = _rich(part_box, 12)
	_label(part_box, "How they are today", GOLD, 14)
	for spec in [["pain", "Pain", 0.0, 200.0, 1.0], ["fatigue", "Tiredness", 0.0, 1.0, 0.05],
			["fever", "Fever", 0.0, 1.0, 0.05], ["blood", "Blood", 0.2, 1.0, 0.01]]:
		var key: String = spec[0]
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		part_box.add_child(r)
		var l := _label(r, spec[1], TEXT, 13)
		l.custom_minimum_size = Vector2(80, 0)
		var s := HSlider.new()
		s.min_value = spec[2]
		s.max_value = spec[3]
		s.step = spec[4]
		s.custom_minimum_size = Vector2(170, 0)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.focus_mode = Control.FOCUS_NONE
		s.value_changed.connect(func(v: float) -> void: set_today(key, v))
		r.add_child(s)
		today_sliders[key] = s
		today_values[key] = _label(r, "", TEXT, 13)
	# Right: what they can do, and why.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)
	_build_time_panel(right)
	warn_label = _rich(right, 13)
	var why_panel := _panel()
	why_panel.custom_minimum_size = Vector2(0, 112)
	right.add_child(why_panel)
	var why_box := VBoxContainer.new()
	why_panel.add_child(why_box)
	_label(why_box, "Why", GOLD, 14)
	why_label = _rich(why_box, 13)
	why_label.fit_content = false
	why_label.scroll_active = true
	why_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	why_label.custom_minimum_size = Vector2(0, 80)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var lists := VBoxContainer.new()
	lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lists.add_theme_constant_override("separation", 4)
	scroll.add_child(lists)
	forecast_title = _label(lists, "Recovery forecast", GOLD, 14)
	forecast_label = _rich(lists, 12)
	_label(lists, "Limited now", GOLD, 14)
	limits_label = _rich(lists, 12)
	_label(lists, "What they can do", GOLD, 14)
	activity_meters = MeterList.new()
	activity_meters.label_w = 280.0
	activity_meters.picked.connect(pick_meter)
	lists.add_child(activity_meters)
	_label(lists, "Body functions", GOLD, 14)
	function_meters = MeterList.new()
	function_meters.picked.connect(pick_meter)
	lists.add_child(function_meters)
	return row


## Time and care: the day, buttons to let time pass, care, activity, accidents.
func _build_time_panel(parent: Control) -> void:
	var panel := _panel()
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 5)
	box.add_child(trow)
	day_label = _label(trow, "Day 0", GOLD, 16)
	day_label.custom_minimum_size = Vector2(90, 0)
	day_label.tooltip_text = "Days gone by in their story."
	day_label.mouse_filter = Control.MOUSE_FILTER_PASS
	for step in TIME_STEPS:
		var days: float = step[1]
		var b := _button(trow, step[0], func() -> void: pass_time(days),
				"Let %s go by: wounds swell, heal, may get infected or worse." % _span_text(days))
		b.custom_minimum_size = Vector2(72, 30)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		time_buttons.append(b)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 5)
	box.add_child(crow)
	care_option = _option(crow, HealingData.CARE_NAMES, set_care,
			"Who looks after their wounds. Care stops bleeding, keeps wounds clean (fewer infections), sets bones (only in the first days) and helps them heal fully; a healer also fights infections.")
	activity_option = _option(crow, HealingData.ACTIVITY_NAMES, set_activity,
			"What they do while they heal. Rest heals fastest; hard work can tear a healing joint, tendon or bone again.")
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 5)
	box.add_child(arow)
	var names: Array = []
	for id in HealingData.ACCIDENTS:
		accident_ids.append(id)
		names.append(_cap(HealingData.ACCIDENTS[id]["name"]))
	accident_option = _option(arow, names, func(_i: int) -> void: pass,
			"An accident outside a fight. If it could be either side, it happens on the side of the part picked on the map.")
	happen_button = _button(arow, "Happen", func() -> void: happen(accident_ids[accident_option.selected]),
			"Make the accident happen now.")
	happen_button.custom_minimum_size = Vector2(90, 30)
	log_label = _rich(box, 12)


func _option(parent: Control, items: Array, action: Callable, tip: String) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.fit_to_longest_item = false
	o.clip_text = true
	o.custom_minimum_size = Vector2(100, 30)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.focus_mode = Control.FOCUS_NONE
	o.tooltip_text = tip
	o.item_selected.connect(action)
	parent.add_child(o)
	return o


func _fill_person_option() -> void:
	person_option.clear()
	for b in people:
		person_option.add_item(b.name)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.06, 0.95)
	sb.border_color = Color(0.3, 0.22, 0.14, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _label(parent: Control, text: String, colour: Color, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", size_px)
	parent.add_child(l)
	return l


func _rich(parent: Control, size_px: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.selection_enabled = false
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", size_px)
	r.add_theme_font_size_override("bold_font_size", size_px)
	r.add_theme_color_override("default_color", TEXT)
	r.meta_clicked.connect(_on_link)
	r.meta_underlined = true
	parent.add_child(r)
	return r


func _button(parent: Control, text: String, action: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(96, 34)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		go_back()
