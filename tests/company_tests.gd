extends SceneTree
## Checks the campaign's company and its smithy (combat/company.gd, step 3 of
## "Gradacja ekwipunku"): soldier records, saving, pay, recruits and refunds,
## reinforcements, healing, who goes home, what a won battle does, mending,
## sharpening, making (and the qualities a smith makes), the stores, metal.
##   godot --headless --path . --script res://tests/company_tests.gd

var failures := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _initialize() -> void:
	Company.saving = false
	_records()
	_pay_and_regiments()
	_difficulty()
	_healing()
	_after_battle()
	_mending()
	_making()
	_stores()
	_metal_and_smiths()
	_saving()
	print("%d checks" % checks)
	print("COMPANY TESTS: %s" % ("ok" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)


func _hit(kind: String, item: Dictionary, part: String, amount: float, key := "") -> void:
	Gear.wear(kind, item, part, key, amount, [])


func _soldier(type_id := "swordsman", seed_value := 5) -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return UnitFactory.make(type_id, 0, rng)


# ------------------------------------------------------------------ records

func _records() -> void:
	var s := _soldier("knight", 11)
	s.weapon["quality"] = 3
	_hit("weapon", s.weapon, Gear.role_part("weapon", s.weapon, "edge"), 30.0)
	var ev := s.body.begin_event("test", "now")
	s.body.injure("left_upper_arm" if s.body.anatomy().parts.has("left_upper_arm") else "left_hand", "skin", 0.5, "cut", ev, "tissue")
	var rec := Company.record_of(s)
	var t := Company.soldier_of(rec)
	check(t.name == s.name and t.unit_type == s.unit_type and t.strength == s.strength, "a record keeps who the soldier is")
	check(t.weapon["id"] == s.weapon["id"] and Gear.quality(t.weapon) == 3, "...his weapon and its quality")
	check(absf(Gear.condition("weapon", t.weapon, Gear.role_part("weapon", t.weapon, "edge")) - Gear.condition("weapon", s.weapon, Gear.role_part("weapon", s.weapon, "edge"))) < 0.001,
			"...and how worn it is")
	check(t.armor.size() == s.armor.size(), "...all his armour (%d of %d)" % [t.armor.size(), s.armor.size()])
	check(JSON.stringify(t.body.tissue) == JSON.stringify(s.body.tissue), "...and his body as it is")
	check(not is_same(t.weapon, rec["weapon"]), "a soldier gets a copy of his gear (the record stays as it was)")
	_hit("weapon", t.weapon, Gear.role_part("weapon", t.weapon, "edge"), 30.0)
	check(Gear.points("weapon", t.weapon, Gear.role_part("weapon", t.weapon, "edge")) < Gear.points("weapon", rec["weapon"], Gear.role_part("weapon", rec["weapon"], "edge")),
			"wear in battle doesn't touch the record")
	# Lost parts come back lost, and a broken weapon stays at home.
	var u := _soldier("axeman", 12)
	u.sever("left_hand")
	var r2 := Company.record_of(u)
	r2["weapon"]["hp"] = {}
	for p in Gear.parts("weapon", r2["weapon"]):
		r2["weapon"]["hp"][p] = 0.0
	var v := Company.soldier_of(r2)
	check(v.parts["left_hand"]["severed"] and v.injuries.parts.has("left_hand"), "a lost hand stays lost")
	check(v.weapon.is_empty(), "a broken weapon isn't taken into battle")
	check(not Company.usable("weapon", r2["weapon"]) and Company.usable("weapon", rec["weapon"]), "usable() tells broken from whole")


# ------------------------------------------------------------------ pay, recruits, refunds

func _pay_and_regiments() -> void:
	var c := Company.fresh(0)
	check(c.gold == 0 and c.level == 0, "a new company has no gold before its first battle")
	c.begin_break()
	var pay := int(Campaign.LEVELS[0]["gold"])
	check(c.gold == pay, "the first battle's pay comes in (%d)" % c.gold)
	c.begin_break()
	check(c.gold == pay, "...only once")
	check(c.hours_left() == SmithyData.HOURS_PER_BREAK * SmithyData.START_SMITHS.size(), "every smith has his hours")
	check(c.candidates.size() == SmithyData.CANDIDATES, "smiths look for work")
	var cost := int(Campaign.UNITS["spearman"]["cost"])
	var r := c.recruit("spearman", Vector2(0, 30), 77)
	check(not r.is_empty() and c.gold == pay - cost and r["soldiers"].size() == int(Campaign.UNITS["spearman"]["count"]),
			"recruiting costs the unit's price and brings a full regiment")
	var r_same := Company.new()
	r_same.gold = 1000
	var r2 := r_same.recruit("spearman", null, 77)
	check(r2["soldiers"][3]["name"] == r["soldiers"][3]["name"], "the same seed brings the same soldiers")
	c.send_home(r)
	check(c.gold == pay and c.regiments.is_empty(), "sending a new regiment home refunds it")
	r = c.recruit("spearman", Vector2(0, 30), 77)
	c.gold = int(Campaign.UNITS["knight"]["cost"]) - 1
	var r3 := c.recruit("knight", null, 78)
	check(r3.is_empty() and c.gold == int(Campaign.UNITS["knight"]["cost"]) - 1, "you can't recruit without the gold")
	c.gold = pay - cost
	# Pretend it fought: it is no longer new.
	r["new"] = false
	r["soldiers"].resize(10)
	c.send_home(r)
	check(c.regiments.size() >= 1 and r["centre"] == null, "a regiment that fought goes to the reserve, not home")
	check(c.missing(r) == int(r["full"]) - 10, "missing() counts the empty places")
	var rc := c.reinforce_cost(r)
	check(rc == int(ceil(float(cost) * c.missing(r) / float(Campaign.UNITS["spearman"]["count"]))), "reinforcing costs a share of the price")
	c.gold = rc
	check(c.reinforce(r) > 0 and c.missing(r) == 0 and c.gold == 0, "reinforcing fills the regiment up and costs the gold")
	check(c.reinforce(r) == 0, "a full regiment needs nobody")


# ------------------------------------------------------------------ difficulty

func _difficulty() -> void:
	check(Company.fresh(0).difficulty == SmithyData.DEFAULT_DIFFICULTY and SmithyData.DEFAULT_DIFFICULTY == "medium",
			"a new company plays on medium")
	var all_loot := true
	for n in Campaign.LEVELS.size():
		if Company.loot_for(n) <= 0:
			all_loot = false
	check(all_loot, "every battle has its loot")
	# Medium: the first battle's gold to start with, then only loot.
	var m := Company.fresh(0)
	m.begin_break()
	var g0 := int(Campaign.LEVELS[0]["gold"])
	check(m.gold == g0, "medium: a new company starts with the first battle's gold")
	m.gold = 5
	var rep := m.after_battle([], [])
	check(rep["gold"] == Company.loot_for(0) and m.gold == 5 + Company.loot_for(0), "medium: a won battle brings its loot (%d)" % rep["gold"])
	m.begin_break()
	check(m.level == 1 and m.gold == 5 + Company.loot_for(0), "medium: the next battle pays nothing before it")
	m.set_difficulty("easy")
	check(m.gold == 5 + Company.loot_for(0) + int(Campaign.LEVELS[1]["gold"]), "switching to easy pays the battle you are on")
	m.set_difficulty("medium")
	m.set_difficulty("easy")
	check(m.gold == 5 + Company.loot_for(0) + int(Campaign.LEVELS[1]["gold"]), "...once")
	m.set_difficulty("hard")
	check(m.difficulty == "easy", "an unknown difficulty is ignored")
	# Easy: every battle pays before it, a win brings no gold.
	var e := Company.fresh(0)
	e.set_difficulty("easy")
	e.begin_break()
	var rep2 := e.after_battle([], [])
	check(rep2["gold"] == 0 and e.gold == g0, "easy: a win brings no gold")
	e.begin_break()
	check(e.gold == g0 + int(Campaign.LEVELS[1]["gold"]), "easy: every battle pays its gold")
	# A company that starts later (an old campaign) gets that battle's gold on medium too.
	var late := Company.fresh(2)
	late.begin_break()
	check(late.gold == int(Campaign.LEVELS[2]["gold"]), "a company starting at battle 3 gets its gold")
	# Saved before difficulties: carries on as easy, without a second pay.
	var old := Company.from_dict({"level": 2, "paid": 2, "gold": 50})
	old.begin_break()
	check(old.difficulty == "easy" and old.gold == 50, "an old save carries on as easy, paid already")
	var back := Company.from_dict(m.to_dict())
	check(back.difficulty == "easy" and back.pay_in == m.pay_in, "the difficulty is saved")


# ------------------------------------------------------------------ healing

func _healing() -> void:
	# The weeks between battles go the way the character sheet's time buttons go
	# (body/healing.gd), with the camp's care and light duties.
	var s := _soldier("swordsman", 21)
	var b := s.body
	b.seed_value = 21
	var a := b.anatomy()
	var ev := b.begin_event("test", "now")
	var arm := a.sided("upper_arm", "left")
	var eye := a.sided("eye", "right")
	b.injure(arm, "skin", 0.5, "cut", ev, "tissue")
	b.injure(arm, "muscle", 0.4, "cut", ev, "tissue")
	b.injure(eye, "eye", 0.0, "stab", ev, "tissue")
	b.blood = 0.6
	check(Company.heal(b), "a wounded soldier heals between battles")
	check(b.day == SmithyData.BREAK_DAYS and b.care == SmithyData.CAMP_CARE, "...for %d days, with the camp's care" % int(SmithyData.BREAK_DAYS))
	var m21 := b.condition(arm, "muscle")
	check(m21 > 0.8 and m21 < 1.0, "a cut muscle is mostly mended after three weeks (%d%%)" % roundi(100 * m21))
	check(b.condition(eye, "eye") < 0.3, "a destroyed eye doesn't come back")
	check(b.blood > 0.9, "blood comes back (%d%%)" % roundi(100 * b.blood))
	check(not b.scars.is_empty(), "a deep cut leaves a scar")
	check(Company.fit(b) and Company.next_battle(b) == "fight", "one eye less: still fit to fight")
	Company.heal(b, 30.0)
	check(b.condition(arm, "muscle") > 0.99, "...and the muscle is whole by the battle after")
	var t := _soldier("swordsman", 22)
	var ev2 := t.body.begin_event("test", "now")
	for side in ["left", "right"]:
		t.body.lose_part(t.body.anatomy().sided("hand", side), ev2)
	Company.heal(t.body)
	check(not Company.fit(t.body) and Company.next_battle(t.body) == "home", "no hands: goes home")
	var w := _soldier("swordsman", 23)
	var ev3 := w.body.begin_event("test", "now")
	w.body.lose_part(w.body.anatomy().sided("foot", "left"), ev3)
	Company.heal(w.body)
	check(Company.next_battle(w.body) == "home", "a lost foot: goes home")
	var e := _soldier("swordsman", 24)
	var ev4 := e.body.begin_event("test", "now")
	for side in ["left", "right"]:
		e.body.injure(e.body.anatomy().sided("eye", side), "eye", 0.0, "stab", ev4, "tissue")
	Company.heal(e.body)
	check(Company.next_battle(e.body) == "home", "blind: goes home")
	# A broken shin isn't mended in three weeks: he sits a battle out.
	var k := _soldier("swordsman", 25)
	var ev5 := k.body.begin_event("test", "now")
	k.body.injure(k.body.anatomy().sided("shin", "right"), "bone", 0.15, "broken bone", ev5, "tissue")
	Company.heal(k.body)
	check(Company.next_battle(k.body) == "rest", "a broken shin after three weeks: sits the next battle out")
	Company.heal(k.body)
	Company.heal(k.body)
	check(Company.next_battle(k.body) == "fight", "...and fights again after two more breaks")
	# Bleeding after the battle: the camp's barber ties off a stump; a man
	# already nearly bled white doesn't make it.
	for blood in [60.0, 17.0]:
		var st := _soldier("swordsman", 26)
		st.body.lose_part(st.body.anatomy().sided("hand", "left"), st.body_event("test"))
		st.artery_bleed = CombatResolver.STUMP_BLEED
		st.blood = blood
		st.body.take_fight_state(st)
		Company.heal(st.body)
		if blood > 50.0:
			check(st.body.alive, "a lost hand: the stump is tied off in camp and he lives")
		else:
			check(not st.body.alive, "...unless he had almost no blood left after the battle")


# ------------------------------------------------------------------ after a won battle

func _after_battle() -> void:
	var c := Company.fresh(0)
	c.begin_break()
	c.gold = 10000
	var r := c.recruit("swordsman", Vector2(-10, 30), 31)
	var q := c.recruit("knight", Vector2(10, 30), 32)
	var n0: int = r["soldiers"].size() + q["soldiers"].size()
	UnitFactory._next_id = 1
	var mine := c.build(0)
	check(mine["soldiers"].size() == n0 and mine["owners"].size() == n0 and mine["plan"].size() == 2, "build() makes every placed soldier")
	var soldiers: Array = mine["soldiers"]
	# Three swordsmen die, one knight loses both hands, everyone's gear is worn.
	for k in 3:
		(soldiers[k] as Soldier).alive = false
	var maimed: Soldier = soldiers[r["soldiers"].size()]
	var ev := maimed.body.begin_event("test", "now")
	for side in ["left", "right"]:
		maimed.body.lose_part(maimed.body.anatomy().sided("hand", side), ev)
	var worn: Soldier = soldiers[5]
	_hit("weapon", worn.weapon, Gear.role_part("weapon", worn.weapon, "edge"), 40.0)
	worn.weapon["sharp"] = 0.5
	var snapped: Soldier = soldiers[6]
	_hit("weapon", snapped.weapon, Gear.role_part("weapon", snapped.weapon, "edge"), 100000.0)
	check(Gear.weapon_broken(snapped.weapon) and not Company.mendable("weapon", snapped.weapon), "a snapped blade can't be mended")
	var enemies: Array = Campaign.build(Campaign.enemy_regiments(2), 1)["soldiers"]
	var metal0 := c.metal.duplicate()
	var stores0 := c.stores.size()
	var worn_name := "Worn Test"
	r["soldiers"][int(mine["owners"][5][1])]["name"] = worn_name
	var rep := c.after_battle(mine["owners"], enemies)
	check(rep["dead"] == 3 and rep["home"] == 1 and rep["survivors"] == n0 - 4, "the report counts the dead, those sent home and the survivors (%s)" % str([rep["dead"], rep["home"], rep["survivors"]]))
	check(r["soldiers"].size() + q["soldiers"].size() == n0 - 4, "the dead and those sent home leave their regiments")
	check(c.level == 1, "the company goes on to the next battle")
	check(c.stores.size() > stores0 and rep["to_stores"] == c.stores.size() - stores0, "the fallen's gear goes to the stores")
	var shirts := 0
	for e in c.stores:
		if e["kind"] == "armour" and not Company.keeps(e["item"]["id"]):
			shirts += 1
	check(shirts == 0, "clothes are buried with the fallen")
	check(rep["scrapped"] == 1, "the snapped blade is melted")
	var more := false
	for m in rep["loot"]:
		if float(c.metal[m]) > float(metal0.get(m, 0.0)):
			more = true
	check(more, "the enemy's gear brings metal (%s)" % str(rep["loot"]))
	var found := {}
	for rec in r["soldiers"]:
		if rec["name"] == worn_name:
			found = rec
	check(not found.is_empty() and Gear.sharpness(found["weapon"]) < 0.6 and found["battles"] == 1, "a survivor keeps his worn gear and counts the battle")
	var no_weapon := 0
	for rec in r["soldiers"]:
		if rec["weapon"].is_empty():
			no_weapon += 1
	check(no_weapon == 1, "the one whose blade snapped has no weapon now")
	# A regiment that dies to the last man is gone.
	c.begin_break()
	q["new"] = false
	UnitFactory._next_id = 1
	var m2 := c.build(0)
	for o in m2["owners"]:
		if int(o[0]) == int(q["id"]):
			(o[2] as Soldier).alive = false
	var rep2 := c.after_battle(m2["owners"], [])
	check(c.regiment(int(q["id"])).is_empty() and rep2["gone_regiments"].size() == 1, "a regiment lost to the last man is gone")
	# One with a broken shin sits the next battle out, and fights again later.
	c.begin_break()
	UnitFactory._next_id = 1
	var m3 := c.build(0)
	var shin: Soldier = m3["owners"][0][2]
	var shin_name: String = shin.name
	shin.body.injure(shin.body.anatomy().sided("shin", "left"), "bone", 0.15, "broken bone", shin.body_event("test"), "tissue")
	shin.body_changed()
	var rep3 := c.after_battle(m3["owners"], [])
	var rest_rec := {}
	for rec in r["soldiers"]:
		if rec["name"] == shin_name:
			rest_rec = rec
	check(rep3["sitting_out"] == 1 and rest_rec.get("healing", false), "a broken shin: he stays in the company but sits out the next battle")
	check(Company.fighting(r) == r["soldiers"].size() - 1 and c.summary(r).contains("1 healing"),
			"the regiment fights one short, and the shop says so (%s)" % c.summary(r))
	c.begin_break()
	UnitFactory._next_id = 1
	var m4 := c.build(0)
	var in_battle := false
	for o in m4["owners"]:
		if (o[2] as Soldier).name == shin_name:
			in_battle = true
	check(not in_battle, "...he isn't taken into the battle")
	var rep4 := c.after_battle(m4["owners"], [])
	check(rep4["stayed"] == 1 and rep4["survivors"] + rep4["stayed"] == r["soldiers"].size(), "...he heals on in camp meanwhile")
	for i in 3:
		c.begin_break()
		rep4 = c.after_battle(c.build(0)["owners"], [])
	check(not rest_rec.get("healing", false), "...and after a few breaks he is back in the line")


# ------------------------------------------------------------------ mending and sharpening

func _mending() -> void:
	var c := Company.fresh(0)
	c.begin_break()
	c.gold = 1000
	c.metal["iron"] = 100.0
	c.metal["steel"] = 100.0
	var r := c.recruit("knight", null, 41)
	var items: Array = []
	for rec in r["soldiers"]:
		var w: Dictionary = rec["weapon"]
		_hit("weapon", w, Gear.role_part("weapon", w, "edge"), 25.0)
		w["sharp"] = 0.3
		items.append(w)
	var w0: Dictionary = items[0]
	var mc := Company.mend_cost("weapon", w0)
	check(mc["hours"] > 0.0 and not mc["metal"].is_empty(), "mending a worn blade takes hours and metal (%s)" % str(mc))
	check(Company.needs_mending("weapon", w0) and Company.needs_sharpening("weapon", w0), "a worn, blunt sword needs both")
	var same := 0
	for w in items:
		if w["id"] == w0["id"]:
			same += 1
	var rows := c.kit_rows(r)
	var wrow := {}
	for row in rows:
		if row["kind"] == "weapon" and row["id"] == w0["id"]:
			wrow = row
	check(wrow.get("n", 0) == same and wrow["mend"]["n"] == same and wrow["sharpen"]["n"] == same,
			"the kit list counts what needs doing (%d %s)" % [same, w0["id"]])
	var h0 := c.hours_left()
	var done := c.work(r, "weapon", w0["id"], "sharpen")
	check(done == same and absf(h0 - c.hours_left() - done * SmithyData.SHARPEN_HOURS) < 0.01, "sharpening takes %s h each" % str(SmithyData.SHARPEN_HOURS))
	check(Gear.sharpness(w0) == 1.0, "...and the edge is sharp again")
	var iron0 := float(c.metal["iron"]) + float(c.metal["steel"])
	done = c.work(r, "weapon", w0["id"], "mend")
	check(done > 0 and not w0.has("hp"), "mending makes the blade whole")
	check(float(c.metal["iron"]) + float(c.metal["steel"]) < iron0, "...and uses metal")
	# The least skilled smith works first.
	var odo: Dictionary = c.smiths[1]
	var hild: Dictionary = c.smiths[0]
	check(int(odo["skill"]) < int(hild["skill"]) and float(odo["hours"]) <= float(hild["hours"]), "the least skilled smith's hours go first")
	# Without hours nothing is done.
	for s in c.smiths:
		s["hours"] = 0.0
	for w in items:
		w["sharp"] = 0.2
	check(c.work(r, "weapon", w0["id"], "sharpen") == 0, "no hours, no work")
	# Leather straps are made new, not patched.
	var p := {"id": "breastplate", "material": "iron", "quality": 0}
	var strap := Gear.role_part("armour", p, "strap")
	if strap != "":
		_hit("armour", p, strap, 1000.0)
		check(Gear.fallen_off(p) and not Company.usable("armour", p), "a breastplate whose straps snapped can't be worn")
		var pc := Company.mend_cost("armour", p)
		check(pc["hours"] >= float(SmithyData.REPLACE_HOURS["strap"]) and pc["gold"] > 0.0, "new straps take hours and gold (%s)" % str(pc))
	# Small jobs cost what they cost, not a whole gold piece each.
	c.gold = 10
	c.small_change = 0.0
	check(c.can_pay_small(0.3), "a part of a coin is affordable")
	for k in 10:
		c.pay_small(0.3)
	check(c.gold == 7 and c.small_change < 0.01, "ten jobs at 0.3 gold cost 3 gold (%d left, %.2f owed)" % [c.gold, c.small_change])
	c.gold = 0
	c.small_change = 0.5
	check(not c.can_pay_small(0.6), "no gold, no mending")
	# Practice makes better smiths.
	var s := {"name": "x", "skill": 2, "xp": 0.0, "hours": 1000.0}
	c.smiths = [s]
	c._spend(SmithyData.HOURS_PER_SKILL + 1.0)
	check(int(s["skill"]) == 3, "a smith gets better with work")


# ------------------------------------------------------------------ making

func _making() -> void:
	var c := Company.fresh(0)
	c.begin_break()
	c.gold = 100000
	for m in SmithyData.METALS:
		c.metal[m] = 100000.0
	var hild := 0
	check(int(c.smiths[hild]["skill"]) == 4 and Company.usual_quality(4) == 2, "a skill 4 smith usually makes fine (Q2) work")
	var cost := c.make_cost("weapon", "sword", "steel", hild)
	check(cost["quality"] == 2 and float(cost["hours"]) == float(SmithyData.MAKE_HOURS["sword"]) * float(GearQuality.LEVELS[2]["work"]),
			"better work takes longer (%s h)" % str(cost["hours"]))
	check(float(cost["metal"].get("steel", 0.0)) > 0.0, "a steel sword takes steel")
	var counts := [0, 0, 0, 0, 0, 0]
	for k in 400:
		c.smiths[hild]["hours"] = 1000.0
		c.smiths[hild]["skill"] = 4
		c.smiths[hild]["xp"] = 0.0
		var it := c.make("weapon", "dagger", "iron", hild)
		counts[Gear.quality(it)] += 1
	print("qualities a skill 4 smith made in 400 daggers: %s" % str(counts))
	check(counts[2] > 200 and counts[1] > 40 and counts[3] > 30 and counts[0] == 0 and counts[4] == 0, "mostly Q2, now and then Q1 or Q3")
	check(c.stores.size() == 400, "what the smith makes goes to the stores")
	var poor := Company.fresh(0)
	poor.begin_break()
	poor.metal["steel"] = 0.0
	check(poor.make("weapon", "sword", "steel", 0).is_empty(), "no steel, no steel sword")
	poor.metal["steel"] = 100.0
	poor.smiths[0]["hours"] = 1.0
	check(poor.make("weapon", "sword", "steel", 0).is_empty(), "no hours, no sword")
	var shield := Company.new_item("shield", "round_shield", "iron", 1)
	check(shield["rim"] == "iron" and not shield.has("material"), "a shield's material is its rim")
	check(Company.new_item("armour", "gambeson", "iron", 0)["material"] != "iron", "a gambeson keeps its own cloth")
	var kinds := {}
	for k in Company.makeable():
		kinds[k[0]] = true
	check(kinds.size() == 3, "weapons, shields and armour can be made")
	for k in Company.makeable():
		if k[0] == "armour" and not Company.keeps(k[1]):
			check(false, "%s can be made but isn't kept in the stores" % k[1])


# ------------------------------------------------------------------ the stores

func _stores() -> void:
	var c := Company.fresh(0)
	c.begin_break()
	c.gold = 1000
	var r := c.recruit("swordsman", null, 51)
	var sp := c.recruit("spearman", null, 52)
	# Two swordsmen have lost their swords.
	r["soldiers"][0]["weapon"] = {}
	r["soldiers"][1]["weapon"] = {}
	for k in 3:
		c.stores.append({"kind": "weapon", "item": Company.new_item("weapon", "sword", "steel", 2)})
	var groups := c.store_groups()
	check(groups.size() == 1 and groups[0]["n"] == 3, "the stores group alike items")
	var key: String = groups[0]["key"]
	check(c.issue(key, sp) == 0, "spearmen aren't trained with swords: they get none")
	var given := c.issue(key, r)
	check(given == 3, "the swordsmen take all three (two had none, one had a worse one) (%d)" % given)
	check(not r["soldiers"][0]["weapon"].is_empty() and not r["soldiers"][1]["weapon"].is_empty(), "those without a sword get one first")
	check(c.stores.size() == 1, "the worse sword he had goes back to the stores")
	var back_key: String = c.store_groups()[0]["key"]
	var metal0 := c.metal.duplicate()
	var kg := Company.metal_in("weapon", c.stores[0]["item"])
	check(c.melt(back_key) == 1 and c.stores.is_empty(), "melting empties the group")
	for m in kg:
		check(absf(float(c.metal[m]) - float(metal0[m]) - kg[m] * SmithyData.MELT_BACK) < 0.01, "melting gives back half the %s" % m)
	# Worn stores can be mended.
	var p := Company.new_item("armour", "mail_shirt", "iron", 0)
	_hit("armour", p, Gear.cover_part(p), 50.0, Gear.zones("mail_shirt")[0])
	c.stores.append({"kind": "armour", "item": p})
	c.metal["iron"] = 50.0
	var g: Dictionary = c.store_groups()[0]
	check(g["cond"] < 1.0, "a worn mail shirt in the stores shows its wear")
	check(c.mend_stores(g["key"]) == 1 and not p.has("hp"), "the stores can be mended")


# ------------------------------------------------------------------ metal and smiths

func _metal_and_smiths() -> void:
	var c := Company.fresh(0)
	c.begin_break()
	c.gold = 1000
	var lot := float(SmithyData.LOT_KG)
	var iron0 := float(c.metal["iron"])
	check(c.buy_metal("iron") and float(c.metal["iron"]) == iron0 + lot, "buying metal")
	check(c.gold == 1000 - Company.metal_price("iron", lot), "...costs gold")
	check(float(c.market["iron"]) == float(SmithyData.MARKET_KG["iron"]) - lot, "...and the market has less")
	c.market["steel"] = 0.0
	check(not c.buy_metal("steel"), "a sold-out market sells nothing")
	c.gold = 0
	check(not c.buy_metal("copper"), "no gold, no metal")
	c.gold = 10000
	var n0 := c.smiths.size()
	check(c.hire(0) and c.smiths.size() == n0 + 1, "hiring a smith")
	check(c.smiths[n0]["hours"] == SmithyData.HOURS_PER_BREAK, "a new smith works at once")
	while c.smiths.size() < SmithyData.MAX_SMITHS:
		c.smiths.append({"name": "x", "skill": 1, "xp": 0.0, "hours": 0.0})
	c.candidates = [{"name": "y", "skill": 3, "cost": 5}]
	check(not c.hire(0), "the smithy has room for %d smiths" % SmithyData.MAX_SMITHS)
	var d := Company.fresh(2)
	d.begin_break()
	check(d.gold == int(Campaign.LEVELS[2]["gold"]) and d.level == 2, "a company can start at a later battle (old saves)")


# ------------------------------------------------------------------ saving

func _saving() -> void:
	var c := Company.fresh(0)
	c.begin_break()
	c.gold = 2000
	var r := c.recruit("knight", Vector2(4, 30), 61)
	c.recruit("my:9999", null, 62)            # no such design: nothing happens
	r["new"] = false
	var w: Dictionary = r["soldiers"][0]["weapon"]
	_hit("weapon", w, Gear.role_part("weapon", w, "edge"), 20.0)
	c.stores.append({"kind": "shield", "item": Company.new_item("shield", "round_shield", "bronze", 1)})
	var d := c.to_dict()
	var e := Company.from_dict(d)
	check(JSON.stringify(e.to_dict()) == JSON.stringify(d), "to_dict and from_dict give the same company back")
	check(e.regiments[0]["centre"] == Vector2(4, 30), "where a regiment stands is kept")
	Company.saving = true
	Company.save_path = "user://company_test.cfg"
	c.save()
	var f := Company.load_saved()
	check(f != null and JSON.stringify(f.to_dict()) == JSON.stringify(d), "saving and loading")
	Company.forget_saved()
	check(Company.load_saved() == null, "forget_saved() removes the save")
	Company.saving = false
	# A regiment of a design that was deleted carries on as its soldiers' unit type.
	d["regiments"][0]["key"] = "my:9999"
	var g := Company.from_dict(d)
	check(g.regiments[0]["key"] == r["soldiers"][0]["unit_type"], "a deleted design's regiment carries on")
	c.regiments[0]["key"] = "my:9999"
	c.check_keys()
	check(c.regiments[0]["key"] == r["soldiers"][0]["unit_type"], "check_keys() does the same in memory")
	var bad := Company.from_dict({"level": 3, "gold": -5, "regiments": [{"id": 1, "key": "knight", "soldiers": [{"unit_type": "dragon"}]}],
			"stores": [{"kind": "weapon", "item": {"id": "laser"}}]})
	check(bad.level == 3 and bad.gold == 0 and bad.regiments.is_empty() and bad.stores.is_empty(), "a broken save loads what it can")
