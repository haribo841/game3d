class_name BattleReport
extends RefCounted
## Builds the text shown in the log: rosters, the blow-by-blow log, the
## aftermath and the battle summary.


static func roster(soldiers: Array, bb: bool) -> String:
	var lines: Array[String] = []
	for s in soldiers:
		lines.append("%s, %s %s. %s.\n      Gear: %s.\n      Skills: %s." % [
				Narrator.who(s, bb), s.side_name(), s.unit_name, Narrator.cap(s.build_text()),
				s.gear_text(), s.skills_text()])
	return "\n".join(lines)


static func log_text(battle: Battle, bb: bool) -> String:
	var lines: Array[String] = []
	for ev in battle.resolver.events:
		var l := Narrator.line(ev, bb)
		if l != "":
			lines.append(l)
	return "\n".join(lines)


static func aftermath(soldiers: Array, bb: bool) -> String:
	var lines: Array[String] = []
	for s in soldiers:
		var line := "%s (%s %s): %s. %s." % [Narrator.who(s, bb), s.side_name(), s.unit_name,
				Narrator.cap(s.state_text()), Narrator.cap(s.injury_text())]
		var worn: String = s.wear_text()
		if worn != "":
			line += " Gear: %s." % worn
		lines.append(line)
	return "\n".join(lines)


static func outcome_line(battle: Battle, bb: bool) -> String:
	var w := battle.winner()
	var text := ""
	if w == -1:
		text = "Nobody wins: the fight is still going after %d seconds." % int(battle.seconds())
	else:
		text = "%s wins after %d seconds." % [Soldier.SIDE_NAMES[w], int(battle.seconds())]
	return Narrator.color(text, "death", bb)


## Totals for a bigger battle.
static func summary(battle: Battle, bb: bool) -> String:
	var lines: Array[String] = []
	lines.append(outcome_line(battle, bb))
	for side in 2:
		var standing := 0
		var down := 0
		var dead := 0
		var limbs := 0
		var by_type := {}
		for s in battle.armies[side]:
			if not s.alive:
				dead += 1
			elif not s.conscious:
				down += 1
			else:
				standing += 1
			limbs += s.lost_parts.size()
			if not by_type.has(s.unit_name):
				by_type[s.unit_name] = [0, 0]
			by_type[s.unit_name][0] += 1
			if not s.alive:
				by_type[s.unit_name][1] += 1
		var type_bits: Array[String] = []
		for t in by_type:
			type_bits.append("%s %d/%d" % [t, by_type[t][1], by_type[t][0]])
		lines.append("%s army of %d: %d still fighting, %d down, %d dead, %d body parts lost." % [
				Soldier.SIDE_NAMES[side], battle.armies[side].size(), standing, down, dead, limbs])
		lines.append("      Dead per unit type: " + ", ".join(type_bits))
	var stats: Dictionary = battle.resolver.stats
	var line := "Attacks: %d, hits: %d, limbs or heads cut off: %d (%d heads)" % [
			stats["attacks"], stats["hits"], stats["severed"], stats["decapitations"]]
	if stats["deflected"] > 0:
		line += ", blows stopped by armour: %d" % stats["deflected"]
	if stats["knockouts"] > 0:
		line += ", knockouts: %d" % stats["knockouts"]
	lines.append(line + ".")
	var causes: Array = []
	for c in stats["deaths"]:
		causes.append([c, stats["deaths"][c]])
	causes.sort_custom(func(x, y): return x[1] > y[1])
	var cause_bits: Array[String] = []
	for c in causes:
		cause_bits.append("%s %d" % [c[0], c[1]])
	if not cause_bits.is_empty():
		lines.append("Causes of death: " + ", ".join(cause_bits) + ".")
	var best: Soldier = null
	for army in battle.armies:
		for s in army:
			if best == null or s.kills > best.kills:
				best = s
	if best != null and best.kills > 1:
		lines.append("Deadliest fighter: %s (%s %s) with %d kills, now %s." % [
				Narrator.who(best, bb), best.side_name(), best.unit_name, best.kills, best.state_text()])
	return "\n".join(lines)
