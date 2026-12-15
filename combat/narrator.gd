class_name Narrator
extends RefCounted
## Turns combat events into sentences for the fight log.
## bb = true adds colours (BBCode) for the on-screen log.

const COLORS := {
	"red": "#ef6a50", "blue": "#62a8ec", "text": "#dccfb4", "dim": "#8a8072",
	"sever": "#ff4433", "death": "#f2c14e", "status": "#d0a46a", "note": "#9fb38a",
	"time": "#6f665a", "slice": "#7f8fa6", "gear": "#a9b4bf",
}


static func line(ev: CombatEvent, bb: bool) -> String:
	var body := ""
	match ev.kind:
		CombatEvent.Kind.ATTACK:
			body = _attack(ev, bb)
			if body != "" and ev.detailed and not ev.gear_notes.is_empty():
				body += " " + _gear_notes(ev.gear_notes, bb)
		CombatEvent.Kind.STATUS:
			body = _status(ev, bb)
		CombatEvent.Kind.NOTE:
			body = _note(ev, bb)
	if body == "":
		return ""
	var stamp := "[%5.1fs] " % (ev.tick * Battle.TICK_SECONDS)
	if bb:
		stamp = stamp.replace("[", "[lb]")
	return color(stamp, "time", bb) + body


static func who(s: Soldier, bb: bool) -> String:
	if not bb:
		return s.name
	return "[color=%s]%s[/color]" % [COLORS["red"] if s.side == 0 else COLORS["blue"], s.name]


static func color(text: String, key: String, bb: bool) -> String:
	if not bb:
		return text
	return "[color=%s]%s[/color]" % [COLORS[key], text]


static func cap(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


## "a", "a and b", "a, b and c"
static func join_and(items: Array) -> String:
	if items.is_empty():
		return ""
	if items.size() == 1:
		return str(items[0])
	var head: Array[String] = []
	for i in items.size() - 1:
		head.append(str(items[i]))
	return ", ".join(head) + " and " + str(items[-1])


# ------------------------------------------------------------------ attacks

static func _attack(ev: CombatEvent, bb: bool) -> String:
	var a := who(ev.attacker, bb)
	var d := who(ev.defender, bb)
	if not ev.detailed:
		return _quick(ev, a, d, bb)
	if ev.finishing:
		d = "the fallen " + d
	var verb: String = ev.attack.get("verb", "attacks")
	var noun: String = ev.attack.get("noun", "attack")
	match ev.outcome:
		"miss":
			return color("%s %s at %s but misses." % [a, verb, d], "dim", bb)
		"block":
			return color("%s blocks %s's %s with the %s." % [d, a, noun, ev.detail], "dim", bb)
		"parry":
			return color("%s parries %s's %s." % [d, a, noun], "dim", bb)
		"dodge":
			return color("%s dodges %s's %s." % [d, a, noun], "dim", bb)

	var where: String = BodyData.part(ev.part)["name"]
	if ev.body_part != "" and ev.defender != null:
		where = ev.defender.body.anatomy().part(ev.body_part)["name"]
	var text := "%s %s %s in the %s" % [a, verb, d, where]
	var with_text := _with(ev)
	if with_text != "":
		text += " with " + with_text

	# Armour: what stopped the blow, what it went through, or the gap it found.
	var deflected := ""
	var gap := ""
	var through: Array[String] = []
	for step in ev.armor_steps:
		match step["result"]:
			"deflected":
				if deflected == "":
					deflected = step["name"]
			"gap":
				if step["metal"] and gap == "" and deflected == "":
					gap = step["name"]
			"penetrated":
				if deflected == "":
					through.append("the " + step["name"])
			"absorbed":
				if deflected == "" and through.is_empty():
					through.append("the " + step["name"])

	# Flesh, bone and organs, from the outside in.
	var pairs := _layer_pairs(ev)
	var organ := _organ_pair(ev)
	if not organ.is_empty():
		pairs.append(organ)
	var phrases := _merge_pairs(pairs)

	if deflected != "":
		text += ", but the blow is stopped by the " + deflected
		if not phrases.is_empty():
			text += ", " + join_and(phrases)
	elif phrases.is_empty():
		if not through.is_empty():
			text += ", but %s takes the blow" % through[0]
		else:
			text += ", but it barely leaves a mark"
	elif gap != "":
		text += ", finding a gap in the %s and %s" % [gap, join_and(phrases)]
	else:
		if not through.is_empty():
			text += " through " + join_and(through)
		text += ", " + join_and(phrases)
	text += "!" if _is_serious(ev) else "."

	if ev.artery:
		text += " " + color("Blood sprays from an opened artery!", "sever", bb)
	if ev.lost != "" and ev.defender != null:
		var lost_text := "The %s is cut off!" % ev.defender.body.anatomy().part(ev.lost)["name"]
		if bb:
			lost_text = "[b]" + lost_text + "[/b]"
		text += " " + color(lost_text, "sever", bb)
	if ev.severed != "":
		var t: String = BodyData.part(ev.severed)["template"]
		var sever_text := ""
		if t == "neck":
			sever_text = "The head flies off!"
		elif t == "lower_body":
			sever_text = "%s is cut in two!" % d
		else:
			sever_text = "The %s is cut clean off!" % BodyData.part(ev.severed)["name"]
		if bb:
			sever_text = "[b]" + sever_text + "[/b]"
		text += " " + color(sever_text, "sever", bb)
		text += " " + color("(slice: %d° at %d%% along the %s)" % [
				int(ev.cut["angle_deg"]), int(ev.cut["position"] * 100.0),
				BodyData.part(ev.severed)["name"]], "slice", bb)
	return text


static func _with(ev: CombatEvent) -> String:
	if ev.attack.has("with_text"):   # unarmed: "the right fist", "a foot"
		return ev.attack["with_text"]
	var prefix: String = ev.attack.get("with", "")
	if prefix != "":
		return prefix + " " + Soldier.with_article(ev.weapon_text)
	return Soldier.with_article(ev.weapon_text)


## [verb, [things]] pairs, such as ["cutting through", ["skin", "fat"]].
static func _layer_pairs(ev: CombatEvent) -> Array:
	var groups: Array = []   # [result, [labels]]
	for l in ev.layers:
		var res: String = l["result"]
		if not groups.is_empty() and groups[-1][0] == res:
			groups[-1][1].append(l["label"])
		else:
			groups.append([res, [l["label"]]])
	var pairs: Array = []
	for g in groups:
		var labels: Array = g[1]
		if g[0] == "bruise":
			labels = [labels[-1]]   # only the deepest bruise is worth mentioning
		pairs.append([_layer_verb(g[0], ev.body_type), labels])
	return pairs


## Joins pairs into phrases. Neighbours with the same verb are merged, so it
## says "bruising the muscle and the liver" rather than repeating "bruising".
static func _merge_pairs(pairs: Array) -> Array[String]:
	var merged: Array = []
	for p in pairs:
		if not merged.is_empty() and merged[-1][0] == p[0]:
			merged[-1][2].append("the " + join_and(p[1]))
		else:
			merged.append([p[0], p[1], ["the " + join_and(p[1])]])
	var phrases: Array[String] = []
	for m in merged:
		phrases.append("%s %s" % [m[0], join_and(m[2])])
	return phrases


static func _layer_verb(result: String, body_type: String) -> String:
	match result:
		"through":
			return "tearing through" if body_type == "pierce" else "cutting through"
		"cut":
			return "piercing" if body_type == "pierce" else "cutting"
		"bruise":
			return "bruising"
		"fracture":
			return "cracking"
		"shatter":
			return "shattering"
		"nick":
			return "nicking"
		"tear":
			return "tearing"
		"crush":
			return "crushing"
		"knock_out":
			return "knocking out"
	return result


static func _organ_pair(ev: CombatEvent) -> Array:
	if ev.organ == "":
		return []
	match ev.organ_result:
		"pierce":
			return ["piercing", [ev.organ]]
		"cut":
			return ["cutting into", [ev.organ]]
		"destroy":
			return ["crushing", [ev.organ]]
	return ["bruising", [ev.organ]]


static func _is_serious(ev: CombatEvent) -> bool:
	if ev.severed != "" or ev.lost != "" or ev.artery or ev.killed:
		return true
	if ev.organ_result in ["pierce", "cut", "destroy"]:
		return true
	for l in ev.layers:
		if l["result"] in ["fracture", "shatter", "crush", "knock_out", "tear"]:
			return true
		if l["result"] == "through" and l["tissue"] in ["muscle", "bone", "tendon", "ligament", "cord"]:
			return true
	return false


static func _quick(ev: CombatEvent, a: String, d: String, bb: bool) -> String:
	var part_name: String = BodyData.part(ev.part)["name"] if ev.part != "" else "body"
	var tag := "(off-screen) "
	match ev.quick_result:
		"light":
			return color("%s%s lightly wounds %s in the %s." % [tag, a, d, part_name], "dim", bb)
		"serious":
			return color("%s%s badly wounds %s in the %s." % [tag, a, d, part_name], "dim", bb)
		"maimed":
			return color("%s%s takes off %s's %s!" % [tag, a, d, part_name], "dim", bb)
		"down":
			return color("%s%s knocks %s down." % [tag, a, d], "dim", bb)
		"killed":
			return color("%s%s kills %s." % [tag, a, d], "dim", bb)
	return ""


# ------------------------------------------------------------------ status

static func _status(ev: CombatEvent, bb: bool) -> String:
	var d := who(ev.defender, bb)
	var tag := "" if ev.detailed else "(off-screen) "
	match ev.status:
		"drops_weapon":
			return color("%s%s drops the %s." % [tag, d, ev.detail], "status", bb)
		"drops_shield":
			return color("%s%s can no longer hold the %s." % [tag, d, ev.detail], "status", bb)
		"falls":
			return color("%s%s falls to the ground." % [tag, d], "status", bb)
		"paralysed":
			return color("%s%s collapses, legs no longer responding." % [tag, d], "status", bb)
		"unconscious_pain":
			return color("%s%s passes out from the pain." % [tag, d], "status", bb)
		"unconscious_blood":
			return color("%s%s passes out from blood loss." % [tag, d], "status", bb)
		"knocked_out":
			return color("%s%s is knocked out cold!" % [tag, d], "status", bb)
		"wakes":
			return color("%s%s comes to." % [tag, d], "status", bb)
		"dies":
			return color(tag + death_text(d, ev.detail), "death", bb)
		"weapon_breaks", "shield_breaks", "armour_falls", "armour_torn":
			if ev.gear_notes.is_empty():
				return ""
			var t := tag + gear_sentence(ev.gear_notes[0], bb)
			match ev.status:
				"weapon_breaks":
					t += "! The weapon is useless."
				"shield_breaks":
					t += "! The shield is lost."
				"armour_falls":
					t += " and the %s falls off!" % ArmorData.ARMOR[ev.detail]["name"]
				_:
					t += "."
			return color(t, "gear", bb) if not bb else "[b]" + color(t, "gear", bb) + "[/b]"
	return ""


## "Bran's steel breastplate is dented at the chest", "The straps of Bran's
## steel breastplate snap" (no full stop).
static func gear_sentence(n: Dictionary, bb: bool) -> String:
	var owner := "%s's %s" % [who(n["who"], bb), n["item"]]
	var t := ("The %s of %s" % [n["label"], owner]) if n["label"] != "" else owner
	t += " " + str(n["word"])
	if n["where"] != "":
		t += " at the " + str(n["where"])
	return t


static func _gear_notes(notes: Array, bb: bool) -> String:
	var bits: Array[String] = []
	for n in notes:
		bits.append(gear_sentence(n, bb) + ".")
	return color(" ".join(bits), "gear", bb)


static func death_text(d: String, cause: String) -> String:
	match cause:
		"decapitated", "cut in two":
			return "%s is dead." % d
		"struck through the brain":
			return "%s is killed instantly." % d
		"struck through the heart":
			return "%s drops dead, struck through the heart." % d
		"spine severed":
			return "%s goes limp and dies, the spine cut." % d
		"broken neck":
			return "%s's neck snaps. %s is dead." % [d, d]
		"skull crushed":
			return "%s's skull caves in. %s is dead." % [d, d]
		"blood loss":
			return "%s has bled to death." % d
	return "%s is dead (%s)." % [d, cause]


# ------------------------------------------------------------------- notes

static func _note(ev: CombatEvent, bb: bool) -> String:
	if ev.status == "camera_first" or ev.status == "camera_move":
		var intro := "The camera settles on one spot in the line. Now watching: "
		if ev.status == "camera_move":
			intro = "That fight is over. The camera moves along the line. Now watching: "
		var entries: Array[String] = []
		for i in ev.group.size():
			var s: Soldier = ev.group[i]
			entries.append("%s (%s %s, %s)" % [who(s, bb), s.side_name(), s.unit_name, ev.group_notes[i]])
		var text := color(intro, "note", bb) + "; ".join(entries)
		return text
	return color(ev.text, "note", bb)
