extends Control
## The smithy: between two battles of the campaign, mend and sharpen your
## regiments' gear by hand, hand out spare gear from the stores, melt down
## what nobody needs, make new gear, buy metal and hire smiths.
##
## Everything here is done to the campaign's company (combat/company.gd) and
## saved at once. Three things are spent:
##   smith hours  each smith works SmithyData.HOURS_PER_BREAK hours between
##                battles; mending and sharpening use the least skilled
##                smiths first; to make something you pick the smith (the
##                better the smith, the better it is made)
##   metal        kg of copper, bronze, iron and steel (the market sells some
##                before each battle; the fallen enemy's gear brings more)
##   gold         the same gold you buy regiments with
## The numbers are in data/smithy_data.gd.
## "Back to the campaign" (or Escape) goes back to planning the next battle.

const GOLD := Color("#e0a44a")
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")
const GOOD := Color("#8fc46a")
const BAD := Color("#e0644a")
const FONT := 13

var company: Company
var reg_index := 0                    # the regiment picked in the middle column
var make_list: Array = []             # [[kind, id], ...] in the order of make_item
var note := ""                        # what the last click did (or why it did nothing)

var title_label: Label
var gold_label: Label
var hours_label: Label
var metal_box: HBoxContainer
var smiths_box: VBoxContainer
var news_label: RichTextLabel
var reg_option: OptionButton
var reg_label: RichTextLabel
var kit_grid: GridContainer
var stores_grid: GridContainer
var stores_title: Label
var make_item: OptionButton
var make_material: OptionButton
var make_smith: OptionButton
var make_label: RichTextLabel
var make_button: Button
var note_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Engine.time_scale = 1.0
	company = Company.current
	if company == null:
		company = Company.load_saved()
	if company == null:
		company = Company.fresh(0)
	Company.current = company
	if not company.finished():
		company.begin_break()
	_build_ui()
	refresh()


# ============================================================ what the buttons do
# (public, so the tests can press them)

func select_regiment(i: int) -> void:
	reg_index = clampi(i, 0, maxi(0, company.regiments.size() - 1))
	refresh()


func current_regiment() -> Dictionary:
	if company.regiments.is_empty():
		return {}
	reg_index = clampi(reg_index, 0, company.regiments.size() - 1)
	return company.regiments[reg_index]


## job "mend" or "sharpen", on the picked regiment's items of one kind and id.
func work(kind: String, id: String, job: String) -> int:
	var r := current_regiment()
	if r.is_empty():
		return 0
	var n := company.work(r, kind, id, job)
	_done(n, "Not enough smith hours, metal or gold for that.")
	return n


func do_all() -> int:
	var n := company.work_all()
	_done(n, "Nothing more can be done: no hours, metal or gold left, or nothing needs it.")
	return n


func buy(m: String) -> bool:
	var ok := company.buy_metal(m)
	if ok:
		company.news.append("Bought %d kg of %s." % [SmithyData.LOT_KG, m])
	_done(1 if ok else 0, "Not enough gold, or the market has no more %s." % m)
	return ok


func hire(i: int) -> bool:
	var ok := company.hire(i)
	_done(1 if ok else 0, "Not enough gold, or the smithy is full (%d smiths)." % SmithyData.MAX_SMITHS)
	return ok


## Hands a store group out to the picked regiment.
func give(key: String) -> int:
	var r := current_regiment()
	if r.is_empty():
		return 0
	var n := company.issue(key, r)
	_done(n, "Nobody in the %s needs these (or is trained for them)." % company.name_of(r).to_lower())
	return n


func mend_store(key: String) -> int:
	var n := company.mend_stores(key)
	if n > 0:
		company.news.append("Mended %d pieces in the stores." % n)
	_done(n, "Not enough smith hours, metal or gold for that.")
	return n


func melt_store(key: String) -> int:
	var n := company.melt(key)
	_done(n, "")
	return n


## Makes one of what the make box shows. Returns the new item ({} if it couldn't).
func make_one() -> Dictionary:
	if make_item.selected < 0 or make_item.selected >= make_list.size():
		return {}
	var k: Array = make_list[make_item.selected]
	var mat := _picked_material()
	var item := company.make(k[0], k[1], mat, make_smith.selected)
	_done(0 if item.is_empty() else 1, "%s hasn't the hours for it, or there isn't enough metal or gold." % _smith_name(make_smith.selected))
	return item


## Picks what the make box makes (tests and the item list use this).
func pick_make(kind: String, id: String, material := "", smith_i := -1) -> void:
	for i in make_list.size():
		if make_list[i][0] == kind and make_list[i][1] == id:
			make_item.select(i)
			break
	_fill_materials()
	if material != "":
		for i in make_material.item_count:
			if make_material.get_item_metadata(i) == material:
				make_material.select(i)
	if smith_i >= 0 and smith_i < make_smith.item_count:
		make_smith.select(smith_i)
	_show_make_cost()


func go_back() -> void:
	_save()
	if company.finished():
		Designs.resume_level = -1
	else:
		Designs.resume_level = company.level
	get_tree().change_scene_to_file("res://scenes/campaign.tscn")


func _done(n: int, why_not: String) -> void:
	note = "" if n > 0 or why_not == "" else why_not
	_save()
	refresh()


func _save() -> void:
	company.save()


# ============================================================ showing it

func refresh() -> void:
	var lv := ""
	if company.finished():
		lv = "the campaign is won"
	else:
		lv = "before battle %d, %s" % [company.level + 1, Campaign.LEVELS[company.level]["name"]]
	title_label.text = "Smithy   (%s)" % lv
	gold_label.text = "Gold: %d" % company.gold
	hours_label.text = "Smith hours left: %d of %d" % [int(floor(company.hours_left() + 0.001)), int(round(company.hours_total()))]
	_fill_metal()
	_fill_smiths()
	_fill_regiment()
	_fill_stores()
	_fill_make_smiths()
	_show_make_cost()
	var t := ""
	var start := maxi(0, company.news.size() - 8)
	for k in range(start, company.news.size()):
		t += company.news[k] + "\n"
	news_label.text = t if t != "" else "[color=#8a8072]Nothing yet before this battle.[/color]"
	note_label.text = note


func _fill_metal() -> void:
	_clear(metal_box)
	for m in SmithyData.METALS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 1)
		metal_box.add_child(col)
		_label(col, "%s: %.1f kg" % [_cap(m), float(company.metal.get(m, 0.0))], TEXT, FONT)
		var left := float(company.market.get(m, 0.0))
		var lot := minf(float(SmithyData.LOT_KG), left)
		var b := _button(col, "Buy %d kg: %d gold" % [int(lot), Company.metal_price(m, lot)] if lot > 0.0 else "market sold out", buy.bind(m))
		b.disabled = lot <= 0.0 or Company.metal_price(m, lot) > company.gold
		b.tooltip_text = "The market has %d kg of %s to sell before this battle, at %s gold a kg." % [int(left), m, str(SmithyData.METAL_PRICE[m])]
		b.add_theme_font_size_override("font_size", 12)


func _fill_smiths() -> void:
	_clear(smiths_box)
	for s in company.smiths:
		var q := Company.usual_quality(int(s["skill"]))
		var l := _label(smiths_box, "%s, skill %d: %d h left" % [s["name"], s["skill"], int(floor(float(s["hours"]) + 0.001))], TEXT, FONT)
		l.tooltip_text = "Usually makes %s work (Q%d). Gets better with every %d hours of work (%d done)." % [
				GearQuality.name_of(q), q, int(SmithyData.HOURS_PER_SKILL), int(float(s.get("xp", 0.0)))]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
	if company.candidates.is_empty():
		return
	_label(smiths_box, "Looking for work:", DIM, 12)
	for i in company.candidates.size():
		var c: Dictionary = company.candidates[i]
		var row := HBoxContainer.new()
		smiths_box.add_child(row)
		var l := _label(row, "%s, skill %d" % [c["name"], c["skill"]], DIM, 12)
		l.custom_minimum_size = Vector2(130, 0)
		var b := _button(row, "Hire: %d gold" % c["cost"], hire.bind(i))
		b.add_theme_font_size_override("font_size", 12)
		b.disabled = int(c["cost"]) > company.gold or company.smiths.size() >= SmithyData.MAX_SMITHS
		b.tooltip_text = "Works %d hours before every battle from now on, and usually makes %s work (Q%d)." % [
				int(SmithyData.HOURS_PER_BREAK), GearQuality.name_of(Company.usual_quality(int(c["skill"]))), Company.usual_quality(int(c["skill"]))]


func _fill_regiment() -> void:
	reg_option.clear()
	for r in company.regiments:
		var where := " (new)" if r.get("new", false) else ("" if r["centre"] != null else " (reserve)")
		reg_option.add_item("%s: %s%s" % [company.name_of(r), company.summary(r), where])
	_clear(kit_grid)
	var r := current_regiment()
	if r.is_empty():
		reg_option.disabled = true
		reg_label.text = "You have no regiments yet. Buy some in the campaign; after a battle, those who survive come here to have their gear mended."
		return
	reg_option.disabled = false
	reg_option.select(reg_index)
	reg_label.text = "[color=#8a8072]Hours for mending and sharpening come from the least skilled smiths first. Hover over a button to see what it takes.[/color]"
	for h in ["Gear", "Condition", "", ""]:
		_label(kit_grid, h, DIM, 12)
	for row in company.kit_rows(r):
		if row["id"] == "":
			var l := _label(kit_grid, "No weapon: %d soldiers" % row["without"], BAD, FONT)
			l.tooltip_text = "Their weapons broke. Give them one from the stores (right), or make one."
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			for k in 3:
				_label(kit_grid, "", DIM, FONT)
			continue
		var mats: Array[String] = []
		for m in row["metals"]:
			mats.append(m)
		var name_text := "%d %s" % [row["n"], row["label"].to_lower()]
		if not mats.is_empty():
			name_text += " (%s)" % ", ".join(mats)
		var nl := _label(kit_grid, name_text, TEXT, FONT)
		nl.custom_minimum_size = Vector2(215, 0)
		nl.clip_text = true
		nl.tooltip_text = name_text
		nl.mouse_filter = Control.MOUSE_FILTER_PASS
		var cond := "%d%%" % int(round(100.0 * row["cond"]))
		if row["sharp_n"] > 0:
			cond += ", edge %d%%" % int(round(100.0 * row["sharp"]))
		if row["usable"] < row["n"]:
			cond += ", %d unusable" % (row["n"] - row["usable"])
		var cl := _label(kit_grid, cond, _cond_colour(row["cond"]), FONT)
		cl.custom_minimum_size = Vector2(125, 0)
		var sh: Dictionary = row["sharpen"]
		var buttons: Array = []
		if row["kind"] == "weapon" and row["sharp_n"] > 0:
			var sb := _button(kit_grid, "Sharpen %d" % sh["n"] if sh["n"] > 0 else "Sharp", work.bind(row["kind"], row["id"], "sharpen"))
			sb.disabled = sh["n"] == 0 or company.hours_left() < SmithyData.SHARPEN_HOURS
			sb.tooltip_text = "%d need sharpening: %s h in all." % [sh["n"], _h(sh["hours"])] if sh["n"] > 0 else "Nothing to sharpen."
			buttons.append(sb)
		else:
			_label(kit_grid, "", DIM, FONT)     # keeps the columns in line
		var md: Dictionary = row["mend"]
		var mb := _button(kit_grid, "Mend %d" % md["n"] if md["n"] > 0 else "Whole", work.bind(row["kind"], row["id"], "mend"))
		mb.disabled = md["n"] == 0 or company.hours_left() <= 0.0
		mb.tooltip_text = ("%d need mending. All of them take %s h, %s%d gold. The worst are done first, as far as hours, metal and gold go." % [
				md["n"], _h(md["hours"]), _metal_words(md["metal"]), int(ceil(md["gold"]))]) if md["n"] > 0 else "Nothing to mend."
		buttons.append(mb)
		for b in buttons:
			(b as Button).add_theme_font_size_override("font_size", 12)


func _fill_stores() -> void:
	_clear(stores_grid)
	var groups := company.store_groups()
	stores_title.text = "Stores (%d pieces)" % company.stores.size()
	if groups.is_empty():
		var l := _label(stores_grid, "Empty. The gear of your fallen and what the smiths make comes here.", DIM, 12)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(230, 0)
		for k in 3:
			_label(stores_grid, "", DIM, 12)
		return
	var r := current_regiment()
	for g in groups:
		var l := _label(stores_grid, "%d x %s, %d%%" % [g["n"], g["label"], int(round(100.0 * g["cond"]))],
				TEXT if g["usable"] else BAD, 12)
		l.custom_minimum_size = Vector2(215, 0)
		l.clip_text = true
		l.tooltip_text = l.text
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		var gb := _button(stores_grid, "Give", give.bind(g["key"]))
		gb.disabled = r.is_empty() or not g["usable"]
		gb.tooltip_text = ("To the %s: first to soldiers who have nothing there, then to those whose own is worse (theirs comes back here). Weapons only go to soldiers trained for them." % company.name_of(r).to_lower()) \
				if not r.is_empty() else "Pick a regiment first."
		var first: Dictionary = company._store_items(g["key"])[0]["item"]
		var mb := _button(stores_grid, "Mend", mend_store.bind(g["key"]))
		var mc := Company.mend_cost(g["kind"], first)
		mb.disabled = not Company.needs_mending(g["kind"], first) or not Company.mendable(g["kind"], first)
		if not Company.mendable(g["kind"], first):
			mb.tooltip_text = "Can't be mended: melt it down."
		elif mb.disabled:
			mb.tooltip_text = "Nothing to mend."
		else:
			mb.tooltip_text = "Each takes about %s h, %s%d gold." % [_h(mc["hours"]), _metal_words(mc["metal"]), int(ceil(mc["gold"]))]
		var xb := _button(stores_grid, "Melt", melt_store.bind(g["key"]))
		var back := Company.metal_in(g["kind"], first)
		xb.disabled = back.is_empty()
		xb.tooltip_text = "Melt all %d down: gives back %s" % [g["n"], _metal_words(back, SmithyData.MELT_BACK * g["n"]).trim_suffix(", ")] if not back.is_empty() \
				else "There is no metal in it."
		for b in [gb, mb, xb]:
			(b as Button).add_theme_font_size_override("font_size", 12)


func _fill_make_smiths() -> void:
	var keep := make_smith.selected
	make_smith.clear()
	for s in company.smiths:
		make_smith.add_item("%s (skill %d, %d h left)" % [s["name"], s["skill"], int(floor(float(s["hours"]) + 0.001))])
	if make_smith.item_count > 0:
		make_smith.select(clampi(keep, 0, make_smith.item_count - 1))


func _fill_materials() -> void:
	var keep := _picked_material()
	make_material.clear()
	if make_item.selected < 0:
		return
	var k: Array = make_list[make_item.selected]
	var mats: Array = Company.materials_for(k[0], k[1])
	for m in mats:
		var t: String = "no rim" if m == "" else (MaterialData.MATERIALS[m]["name"] + (" rim" if k[0] == "shield" else ""))
		make_material.add_item(_cap(t))
		make_material.set_item_metadata(make_material.item_count - 1, m)
	var pick := mats.find(keep)
	if pick < 0:
		pick = mats.find("iron")
	make_material.select(maxi(0, pick))


func _picked_material() -> String:
	if make_material == null or make_material.selected < 0:
		return ""
	return str(make_material.get_item_metadata(make_material.selected))


func _show_make_cost() -> void:
	if make_item.selected < 0 or make_smith.selected < 0:
		make_label.text = ""
		make_button.disabled = true
		return
	var k: Array = make_list[make_item.selected]
	var c := company.make_cost(k[0], k[1], _picked_material(), make_smith.selected)
	var s: Dictionary = company.smiths[make_smith.selected]
	var ok_h := float(s["hours"]) + 0.0001 >= float(c["hours"])
	var ok_m := company.has_metal(c["metal"])
	var ok_g := int(c["gold"]) <= company.gold
	var t := "Takes [color=%s]%s h of %s's time[/color]" % ["#dccfb4" if ok_h else "#e0644a", _h(c["hours"]), s["name"]]
	if not c["metal"].is_empty():
		t += ", [color=%s]%s[/color]" % ["#dccfb4" if ok_m else "#e0644a", _metal_words(c["metal"]).trim_suffix(", ")]
	if int(c["gold"]) > 0:
		t += ", [color=%s]%d gold[/color]" % ["#dccfb4" if ok_g else "#e0644a", c["gold"]]
	var q: int = c["quality"]
	t += ".\n[color=#8a8072]%s usually makes it %s (Q%d); now and then one worse or one better. It goes to the stores.[/color]" % [
			s["name"], GearQuality.name_of(q), q]
	make_label.text = t
	make_button.disabled = not (ok_h and ok_m and ok_g)


# ============================================================ building the screen

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.085, 0.065, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	margin.add_child(page)

	# Top: the title, gold, hours, and the way back.
	var top := _panel()
	page.add_child(top)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 18)
	top.add_child(tr)
	title_label = _label(tr, "Smithy", GOLD, 22)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.add_child(gap)
	gold_label = _label(tr, "", GOLD, 16)
	hours_label = _label(tr, "", TEXT, 16)
	var all := _button(tr, "Do all the work", do_all)
	all.tooltip_text = "Sharpen, then mend, every regiment's gear, as far as smith hours, metal and gold go."
	_button(tr, "Back to the campaign", go_back)

	# Metal and the market.
	var mp := _panel()
	page.add_child(mp)
	var mr := HBoxContainer.new()
	mr.add_theme_constant_override("separation", 22)
	mp.add_child(mr)
	var ml := _label(mr, "Metal in the stores\nand on the market:", DIM, 12)
	ml.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	metal_box = HBoxContainer.new()
	metal_box.add_theme_constant_override("separation", 22)
	mr.add_child(metal_box)

	# Three columns.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 8)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(cols)

	# Left: the smiths and what happened.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	var sp := _panel()
	left.add_child(sp)
	var sc := VBoxContainer.new()
	sp.add_child(sc)
	_label(sc, "Smiths", GOLD, 16)
	smiths_box = VBoxContainer.new()
	sc.add_child(smiths_box)
	var np := _panel()
	np.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(np)
	var nc := VBoxContainer.new()
	np.add_child(nc)
	_label(nc, "What happened", GOLD, 16)
	news_label = _rich(nc, 230, 12)

	# Middle: one regiment's gear.
	var mid := _panel()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(mid)
	var mc := VBoxContainer.new()
	mc.add_theme_constant_override("separation", 6)
	mid.add_child(mc)
	var rr := HBoxContainer.new()
	mc.add_child(rr)
	_label(rr, "Regiment", GOLD, 16)
	reg_option = OptionButton.new()
	reg_option.focus_mode = Control.FOCUS_NONE
	reg_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reg_option.clip_text = true
	reg_option.item_selected.connect(select_regiment)
	rr.add_child(reg_option)
	reg_label = _rich(mc, 300, 12)
	var ks := ScrollContainer.new()
	ks.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ks.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mc.add_child(ks)
	kit_grid = GridContainer.new()
	kit_grid.columns = 4
	kit_grid.add_theme_constant_override("h_separation", 8)
	kit_grid.add_theme_constant_override("v_separation", 3)
	ks.add_child(kit_grid)

	# Right: the stores and making new gear.
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(390, 0)
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	var stp := _panel()
	stp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(stp)
	var stc := VBoxContainer.new()
	stp.add_child(stc)
	stores_title = _label(stc, "Stores", GOLD, 16)
	var ss := ScrollContainer.new()
	ss.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ss.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stc.add_child(ss)
	stores_grid = GridContainer.new()
	stores_grid.columns = 4
	stores_grid.add_theme_constant_override("h_separation", 4)
	stores_grid.add_theme_constant_override("v_separation", 3)
	ss.add_child(stores_grid)
	var mkp := _panel()
	right.add_child(mkp)
	var mkc := VBoxContainer.new()
	mkc.add_theme_constant_override("separation", 4)
	mkp.add_child(mkc)
	_label(mkc, "Make new gear", GOLD, 16)
	var mrow := HBoxContainer.new()
	mkc.add_child(mrow)
	make_item = OptionButton.new()
	make_item.focus_mode = Control.FOCUS_NONE
	make_item.custom_minimum_size = Vector2(140, 0)
	make_item.clip_text = true
	mrow.add_child(make_item)
	make_material = OptionButton.new()
	make_material.focus_mode = Control.FOCUS_NONE
	make_material.custom_minimum_size = Vector2(90, 0)
	make_material.clip_text = true
	mrow.add_child(make_material)
	make_smith = OptionButton.new()
	make_smith.focus_mode = Control.FOCUS_NONE
	make_smith.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	make_smith.clip_text = true
	mrow.add_child(make_smith)
	make_list = Company.makeable()
	for k in make_list:
		make_item.add_item(_cap(_thing_name(k[0], k[1])))
	make_item.select(maxi(0, _make_index("weapon", "sword")))
	make_item.item_selected.connect(func(_i: int) -> void:
		_fill_materials()
		_show_make_cost())
	make_material.item_selected.connect(func(_i: int) -> void: _show_make_cost())
	make_smith.item_selected.connect(func(_i: int) -> void: _show_make_cost())
	_fill_materials()
	make_label = _rich(mkc, 370, 12)
	var brow := HBoxContainer.new()
	mkc.add_child(brow)
	make_button = _button(brow, "Make one", func() -> void: make_one())

	# Bottom: what the last click did.
	note_label = _label(page, "", BAD, 13)


func _make_index(kind: String, id: String) -> int:
	for i in make_list.size():
		if make_list[i][0] == kind and make_list[i][1] == id:
			return i
	return -1


# ============================================================ small helpers

func _smith_name(i: int) -> String:
	return str(company.smiths[i]["name"]) if i >= 0 and i < company.smiths.size() else "The smith"


static func _thing_name(kind: String, id: String) -> String:
	match kind:
		"weapon":
			return str(WeaponData.WEAPONS[id]["name"])
		"shield":
			return str(ArmorData.SHIELDS[id]["name"])
	return str(ArmorData.ARMOR[id]["name"])


static func _h(hours: float) -> String:
	return str(snappedf(hours, 0.1)) if hours < 10.0 else str(int(round(hours)))


## "iron 2.1 kg, steel 0.4 kg, " (times `mult`), or "" without metal.
static func _metal_words(kg: Dictionary, mult := 1.0) -> String:
	var t := ""
	for m in SmithyData.METALS:
		if kg.has(m) and float(kg[m]) * mult >= 0.05:
			t += "%s %s kg, " % [m, str(snappedf(float(kg[m]) * mult, 0.1))]
	return t


static func _cond_colour(c: float) -> Color:
	if c >= 0.7:
		return GOOD
	if c >= 0.3:
		return GOLD
	return BAD


static func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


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


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		go_back()
