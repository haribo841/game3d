class_name InjuryRecord
extends RefCounted
## What a soldier's 3D model has to show of what happened to him, for good
## (Dominika's "zapis urazu", stage 2 of the target 3D model).
##
## The combat rules write it, the 3D only reads it. Every level of detail
## shows the same record its own way: a close-up fighter puts marks on its
## solids and cuts the part where the plane says, the crowd tints the wounded
## segment or hides a lost one. When the camera comes back, a new close-up
## model is rebuilt from the record, so a lost forearm is still lost at the
## same spot, and nothing falls off a second time.
##
## Nothing here uses the dice: where a mark sits on a part is worked out from
## the blow's tick and the soldiers' ids, so the fight rolls the same as before.

const MAX_MARKS := 16

## Size of a mark (metres across) by kind. A bit bigger than life, so a
## wound still reads with the game's big pixels.
const MARK_SIZE := {
	"graze": 0.05, "cut": 0.07, "gash": 0.1, "stab": 0.045, "bruise": 0.085, "stump": 0.07,
	"dent": 0.065, "hole": 0.056, "scratch": 0.07, "rings": 0.077, "slash": 0.085, "score": 0.07,
	"crack": 0.085,
}

## What a damaged armour cover shows, by armour (see GearParts words).
const ARMOUR_MARK := {
	"breastplate": ["dent", "dent", "hole"], "helm": ["dent", "crack", "hole"],
	"great_helm": ["dent", "crack", "hole"], "vambraces": ["dent", "dent", "hole"],
	"gauntlets": ["dent", "dent", "hole"], "greaves": ["dent", "dent", "hole"],
	"mail_shirt": ["rings", "rings", "rings"], "mail_coif": ["rings", "rings", "rings"],
	"mail_leggings": ["rings", "rings", "rings"], "gambeson": ["slash", "slash", "slash"],
	"leather_jerkin": ["score", "slash", "slash"], "leather_cap": ["score", "slash", "slash"],
	"leather_bracers": ["score", "slash", "slash"], "boots": ["score", "slash", "slash"],
}

## Marks on the body or its armour:
##   {"area": one of the 16 body areas, "t": 0..1 along it, "around": degrees
##    round it (0 = front), "kind": see MARK_SIZE, "size": metres,
##    "on": "" (the body) or the armour id with solids it is on,
##    "event": event id, "tick": when}
var marks: Array = []
## Body areas that came off: area -> {"state": "cut" (at a plane: "angle",
## "position", "turn", see plane_of) or "joint" (the ready-made variant: the
## whole part came off at its joint), "event", "tick"}.
var parts := {}
## Small parts that came off (fingers, an eye, an ear): anatomy id -> {"event", "tick"}.
var small := {}
## What happened to the gear: "weapon", "shield" or an armour id ->
## {"state": "dropped", "broken" (with "role" and "at"), "fell" or "torn", "event", "tick"}.
var gear := {}
## Events the 3D has already acted out with something falling off. A model
## made later shows the result and never makes the piece fall again.
var shown := {}


# ============================================================ written by the rules

## After a blow has been worked out (both resolvers).
func note_attack(ev: CombatEvent, att: Soldier, def: Soldier) -> void:
	if ev.outcome != "hit" or ev.part == "":
		return
	var aid := att.id if att != null else 0
	if ev.severed != "":
		var turn := 360.0 * h01(ev.tick, def.id, aid * 7 + 3)
		ev.cut["turn_deg"] = turn
		parts[ev.severed] = {"state": "cut", "angle": float(ev.cut.get("angle_deg", 0.0)),
				"position": float(ev.cut.get("position", 0.5)), "turn": turn, "event": ev.id, "tick": ev.tick}
	if ev.lost != "":
		small[ev.lost] = {"event": ev.id, "tick": ev.tick}
	if ev.severed == ev.part:
		return
	var kind := wound_kind(ev)
	if kind != "":
		_add_mark(ev.part, kind, "", 1, ev, def.id, aid)
	# A blow that a metal solid turned aside scratches it.
	if ev.detailed:
		for st in ev.armor_steps:
			if st.get("result", "") == "deflected" and st.get("metal", false):
				var id := _armour_id(def, ev.part, str(st.get("name", "")))
				if id != "" and ArmourModels.has_geometry(id):
					_add_mark(ev.part, "scratch", id, 1, ev, def.id, aid + 11)
				break
	for note in ev.gear_notes:
		note_gear_wear(note, ev, def.id, aid)


## A piece of gear got worse (a dent, a torn spot): a mark where it was hit.
func note_gear_wear(note: Dictionary, ev: CombatEvent, def_id: int, att_id: int) -> void:
	if note.get("kind", "") != "armour" or note.get("role", "") != "cover":
		return
	var id := str(note.get("id", ""))
	var area := str(note.get("key", ""))
	if area == "" or not ARMOUR_MARK.has(id):
		return
	var step := clampi(int(note.get("step", 1)), 1, 3)
	var on := id if ArmourModels.has_geometry(id) else ""
	_add_mark(area, ARMOUR_MARK[id][step - 1], on, step, ev, def_id, att_id + 5 + step)


## A status event about gear: dropped, broken, fallen off, torn.
func note_status(ev: CombatEvent) -> void:
	var note: Dictionary = ev.gear_notes[0] if not ev.gear_notes.is_empty() else {}
	match ev.status:
		"drops_weapon":
			if not gear.has("weapon"):
				gear["weapon"] = {"state": "dropped", "event": ev.id, "tick": ev.tick}
		"drops_shield":
			if not gear.has("shield"):
				gear["shield"] = {"state": "dropped", "event": ev.id, "tick": ev.tick}
		"weapon_breaks":
			gear["weapon"] = {"state": "broken", "role": note.get("role", "edge"),
					"at": 0.35 + 0.1 * float(ev.tick % 4), "event": ev.id, "tick": ev.tick}
		"shield_breaks":
			gear["shield"] = {"state": "broken", "role": note.get("role", "board"), "at": 0.5,
					"event": ev.id, "tick": ev.tick}
		"armour_falls":
			gear[ev.detail] = {"state": "fell", "event": ev.id, "tick": ev.tick}
		"armour_torn":
			gear[ev.detail] = {"state": "torn", "event": ev.id, "tick": ev.tick}


## What kind of mark a blow leaves on the body ("" = none: the armour took it).
static func wound_kind(ev: CombatEvent) -> String:
	if not ev.detailed:
		var t := str(ev.attack.get("type", "edge"))
		match ev.quick_result:
			"light":
				return {"edge": "cut", "pierce": "stab", "blunt": "bruise"}.get(t, "cut")
			"serious", "maimed":
				return {"edge": "gash", "pierce": "stab", "blunt": "bruise"}.get(t, "gash")
			"down":
				return "bruise"
		return ""
	var deep := false
	var cut := false
	var nick := false
	var bruise := false
	for l in ev.layers:
		match str(l.get("result", "")):
			"through":
				if str(l.get("tissue", "")) == "skin":
					cut = true
				else:
					deep = true
			"cut", "tear":
				cut = true
			"nick":
				nick = true
			"bruise", "crush", "fracture", "shatter", "knock_out":
				bruise = true
	if ev.body_type == "pierce" and (cut or deep):
		return "stab"
	if deep:
		return "gash"
	if cut:
		return "cut"
	if nick:
		return "graze"
	if bruise:
		return "bruise"
	return ""


# ============================================================ read by the 3D

## Marks on one area (on the body: on == ""; on an armour solid: its id).
func marks_on(area: String, on := "") -> Array:
	var out: Array = []
	for m in marks:
		if m["area"] == area and m["on"] == on:
			out.append(m)
	return out


## Body areas with a wound mark on the body (for the crowd at LOD1).
func wounded_areas() -> Array:
	var out: Array = []
	for m in marks:
		if m["on"] == "" and not m["kind"] in ["rings", "slash", "score"] and not out.has(m["area"]):
			out.append(m["area"])
	return out


## The plane of a cut, in the space of the part's joint, from the part's
## axis (a -> b, the first point nearest the body): through the point
## `position` of the way along it, tilted `angle` degrees from straight
## across, the tilt turned `turn` degrees round the axis.
static func plane_of(a: Vector3, b: Vector3, cut: Dictionary) -> Plane:
	var dir := (b - a).normalized()
	var p := a.lerp(b, clampf(float(cut.get("position", 0.5)), 0.12, 0.88))
	var side := Vector3.FORWARD - dir * dir.dot(Vector3.FORWARD)
	if side.length() < 0.1:
		side = Vector3.RIGHT - dir * dir.dot(Vector3.RIGHT)
	side = side.normalized().rotated(dir, deg_to_rad(float(cut.get("turn", cut.get("turn_deg", 0.0)))))
	var n := dir.rotated(dir.cross(side).normalized(), deg_to_rad(float(cut.get("angle", cut.get("angle_deg", 0.0)))))
	return Plane(n, n.dot(p))


## A number from 0 to 1 that depends only on its inputs (no dice).
static func h01(a: int, b: int, k: int) -> float:
	var x := (a * 73856093) ^ (b * 19349663) ^ (k * 83492791)
	x = (x ^ (x >> 13)) * 1274126177
	x = x ^ (x >> 16)
	return float(x & 0xFFFF) / 65536.0


# ============================================================ helpers

func _add_mark(area: String, kind: String, on: String, step: int, ev: CombatEvent, def_id: int, salt: int) -> void:
	var t := 0.2 + 0.6 * h01(ev.tick, def_id, salt)
	var r := h01(ev.tick, def_id, salt + 101)
	# Most blows land on the front (within 50 degrees of it); one in four on the back.
	var around := (r / 0.75 - 0.5) * 100.0 if r < 0.75 else 180.0 + (r - 0.875) * 320.0
	var size: float = MARK_SIZE.get(kind, 0.05) * (1.0 + 0.25 * float(step - 1))
	marks.append({"area": area, "t": t, "around": around, "kind": kind, "size": size, "on": on,
			"event": ev.id, "tick": ev.tick})
	if marks.size() > MAX_MARKS:
		marks.remove_at(0)


## Which armour piece of the soldier is `name` ("steel breastplate") on that area.
static func _armour_id(s: Soldier, area: String, name: String) -> String:
	for piece in s.armour_at(area):
		var id := str(piece.get("id", ""))
		if name.ends_with(ArmorData.ARMOR[id]["name"]):
			return id
	return ""
