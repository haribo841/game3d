extends Control
## The Step 1 text simulator: run fights and read the log.

const MIXED := "mixed army"
const BG := Color("#14100c")
const PANEL := Color("#1d1712")
const GOLD := Color("#e0a44a")

var _log: RichTextLabel
var _seed: SpinBox
var _red: OptionButton
var _blue: OptionButton
var _status: Label
var _busy := false


func _ready() -> void:
	_build_ui()
	randomize()
	_seed.value = randi() % 100000
	_show_welcome()


# ---------------------------------------------------------------- buttons

func _on_duel() -> void:
	var rng := _unit_rng()
	var red: Array[Soldier] = [UnitFactory.make(_pick_type(_red, rng), 0, rng)]
	var blue: Array[Soldier] = [UnitFactory.make(_pick_type(_blue, rng), 1, rng)]
	var battle := Battle.new(red, blue, int(_seed.value))
	battle.focus_mode = "all"
	var roster := _roster(battle)   # before the fight, while everyone still has their gear
	battle.run()
	_show_small_fight("Duel", battle, roster)


func _on_skirmish() -> void:
	var rng := _unit_rng()
	var red := _army(_red, 5, 0, rng)
	var blue := _army(_blue, 5, 1, rng)
	var battle := Battle.new(red, blue, int(_seed.value))
	battle.focus_mode = "all"
	var roster := _roster(battle)
	battle.run()
	_show_small_fight("Skirmish, 5 against 5", battle, roster)


func _on_watched() -> void:
	if not await _begin("Simulating 200 soldiers..."):
		return
	var rng := _unit_rng()
	var battle := Battle.new(_army(_red, 100, 0, rng), _army(_blue, 100, 1, rng), int(_seed.value))
	battle.focus_mode = "camera"
	battle.focus_size = 3
	battle.frontage = 20
	battle.run()
	var t := ""
	t += _title("Watched battle, 100 against 100") + "\n"
	t += _dim("Seed %d. 20 soldiers per side fight in the line at a time; the rest wait in reserve and step up when someone falls.\nThe camera watches 3 soldiers from each side. Their fights use the full body simulation; everyone else is resolved\noff-screen with the quick tables. Soldiers keep their off-screen wounds when the camera arrives." % int(_seed.value)) + "\n\n"
	t += BattleReport.log_text(battle, true) + "\n\n"
	t += _title("Result") + "\n" + BattleReport.summary(battle, true)
	t += "\n" + _dim("Simulated in %d ms." % battle.elapsed_msec)
	_set_log(t)
	battle.release()
	_end("Done.")


func _on_big() -> void:
	if not await _begin("Simulating 2000 soldiers..."):
		return
	var rng := _unit_rng()
	var battle := Battle.new(_army(_red, 1000, 0, rng), _army(_blue, 1000, 1, rng), int(_seed.value))
	battle.focus_mode = "none"
	battle.frontage = 150
	battle.run()
	var t := ""
	t += _title("Big battle, 1000 against 1000 (quick tables only)") + "\n"
	t += _dim("Seed %d. 150 soldiers per side fight in the line at a time. Nothing is on camera, so every attack is one roll on the quick tables." % int(_seed.value)) + "\n\n"
	t += BattleReport.summary(battle, true) + "\n\n"
	t += _dim("Simulated %d seconds of battle in %d ms." % [int(battle.seconds()), battle.elapsed_msec])
	_set_log(t)
	battle.release()
	_end("Done.")


func _on_tuning() -> void:
	if not await _begin("Running 1800 duels..."):
		return
	var start := Time.get_ticks_msec()
	var t := _title("Tuning report") + "\n"
	t += _dim("100 duels per matchup with the full simulation, and 100 with the quick tables.\nIf the two 'Red wins' columns drift far apart after you change the rules, press Calibrate quick tables.") + "\n\n"
	t += "[code]" + Tuning.report(false, 100) + "[/code]"
	t += "\n" + _dim("Took %d ms." % (Time.get_ticks_msec() - start))
	_set_log(t)
	_end("Done.")


func _on_calibrate() -> void:
	if not await _begin("Running 4000 detailed duels to measure the quick tables..."):
		return
	var start := Time.get_ticks_msec()
	var result := Tuning.calibrate(4000)
	var code := Tuning.calibration_code(result)
	DisplayServer.clipboard_set(code)
	var t := _title("Calibrate quick tables") + "\n"
	t += "Measured %d blows that landed in %d detailed duels (%d ms).\n" % [result["samples"], result["duels"], Time.get_ticks_msec() - start]
	t += "The text below is already copied to your clipboard. To use it, open [b]data/quick_tables.gd[/b] and paste it over\n"
	t += "everything under the line that says MEASURED NUMBERS. Then press Tuning report to compare both columns again.\n\n"
	t += "[code]" + code.replace("[", "[lb]") + "[/code]"
	_set_log(t)
	_end("Done. Copied to the clipboard.")


func _on_new_seed() -> void:
	_seed.value = randi() % 100000


func _on_copy() -> void:
	DisplayServer.clipboard_set(_log.get_parsed_text())
	_status.text = "Log copied to the clipboard."


# ---------------------------------------------------------------- helpers

func _roster(battle: Battle) -> String:
	var everyone: Array = []
	everyone.append_array(battle.armies[0])
	everyone.append_array(battle.armies[1])
	return BattleReport.roster(everyone, true)


func _show_small_fight(title: String, battle: Battle, roster: String) -> void:
	var everyone: Array = []
	everyone.append_array(battle.armies[0])
	everyone.append_array(battle.armies[1])
	var t := _title(title) + "   " + _dim("seed %d" % int(_seed.value)) + "\n\n"
	t += roster + "\n\n"
	t += BattleReport.log_text(battle, true) + "\n\n"
	t += BattleReport.outcome_line(battle, true) + "\n\n"
	t += _title("Aftermath") + "\n" + BattleReport.aftermath(everyone, true)
	_set_log(t)
	battle.release()
	_status.text = ""


func _unit_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_seed.value) * 7919 + 17
	return rng


func _pick_type(picker: OptionButton, rng: RandomNumberGenerator) -> String:
	var picked := picker.get_item_text(picker.selected)
	if picked == MIXED:
		var keys := UnitTypes.TYPES.keys()
		return keys[rng.randi_range(0, keys.size() - 1)]
	return picked


func _army(picker: OptionButton, size: int, side: int, rng: RandomNumberGenerator) -> Array[Soldier]:
	var picked := picker.get_item_text(picker.selected)
	if picked == MIXED:
		return UnitFactory.make_army(UnitTypes.ARMY_MIXES[side], size, side, rng)
	return UnitFactory.make_army({picked: 1}, size, side, rng)


func _begin(message: String) -> bool:
	if _busy:
		return false
	_busy = true
	_status.text = message
	await get_tree().process_frame
	await get_tree().process_frame
	return true


func _end(message: String) -> void:
	_busy = false
	_status.text = message


func _set_log(bbcode: String) -> void:
	_log.clear()
	_log.append_text(bbcode)
	_log.scroll_to_line(0)


func _title(text: String) -> String:
	return "[font_size=20][color=#e0a44a]%s[/color][/font_size]" % text


func _dim(text: String) -> String:
	return "[color=#8a8072]%s[/color]" % text


func _show_welcome() -> void:
	var t := _title("Welcome to the combat simulator") + "\n\n"
	t += "This is Step 1 of the game: the rules that decide every fight, with no graphics yet.\n\n"
	t += "[b]Duel[/b]: one Red soldier against one Blue soldier, blow by blow.\n"
	t += "[b]Skirmish[/b]: 5 against 5, everything simulated in full.\n"
	t += "[b]Watched battle[/b]: 100 against 100. Only the soldiers 'on camera' get the full simulation; the rest use the quick tables.\n"
	t += "[b]Big battle[/b]: 1000 against 1000, all quick tables, to show how cheap off-screen fights are.\n"
	t += "[b]Tuning report[/b]: hundreds of duels per matchup, to check the numbers are fair and fun.\n"
	t += "[b]Calibrate quick tables[/b]: after you change the rules, this re-measures the off-screen tables so they keep matching on-screen fights.\n\n"
	t += "Pick unit types for Red and Blue (or a mixed army). The same seed always gives the same fight, so you can share an interesting one.\n"
	t += _dim("All the numbers live in the data/ folder. Change them, press Play again, and see what happens.")
	_set_log(t)


# --------------------------------------------------------------- building

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var title := Label.new()
	title.text = "COMBAT SIMULATOR  -  Step 1: dice, tables and the fight log"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", GOLD)
	col.add_child(title)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	col.add_child(row1)
	row1.add_child(_label("Red:"))
	_red = _type_picker()
	row1.add_child(_red)
	row1.add_child(_label("   Blue:"))
	_blue = _type_picker()
	row1.add_child(_blue)
	row1.add_child(_label("   Seed:"))
	_seed = SpinBox.new()
	_seed.min_value = 0
	_seed.max_value = 999999
	_seed.step = 1
	_seed.custom_minimum_size.x = 120
	row1.add_child(_seed)
	row1.add_child(_button("New seed", _on_new_seed))
	row1.add_child(_label("   "))
	row1.add_child(_button("Back to menu", func() -> void: get_tree().change_scene_to_file("res://scenes/menu.tscn")))

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	col.add_child(row2)
	row2.add_child(_button("Duel", _on_duel))
	row2.add_child(_button("Skirmish 5 v 5", _on_skirmish))
	row2.add_child(_button("Watched battle 100 v 100", _on_watched))
	row2.add_child(_button("Big battle 1000 v 1000", _on_big))
	row2.add_child(_button("Tuning report", _on_tuning))
	row2.add_child(_button("Calibrate quick tables", _on_calibrate))
	row2.add_child(_button("Copy log", _on_copy))
	_status = _label("")
	row2.add_child(_status)

	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_content_margin_all(12)
	style.set_corner_radius_all(4)
	frame.add_theme_stylebox_override("panel", style)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(frame)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.selection_enabled = true
	_log.scroll_active = true
	_log.add_theme_color_override("default_color", Color("#dccfb4"))
	_log.add_theme_font_size_override("normal_font_size", 15)
	_log.add_theme_font_size_override("bold_font_size", 15)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "DejaVu Sans Mono", "monospace"])
	_log.add_theme_font_override("mono_font", mono)
	_log.add_theme_font_size_override("mono_font_size", 14)
	frame.add_child(_log)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#cfc2a8"))
	return l


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(callback)
	return b


func _type_picker() -> OptionButton:
	var o := OptionButton.new()
	o.add_item(MIXED)
	for key in UnitTypes.TYPES:
		o.add_item(key)
	return o
