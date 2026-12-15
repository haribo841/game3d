class_name Anatomy
extends RefCounted
## A species' body plan, ready to use: built once from a data file such as
## data/human_anatomy.gd. Sided parts become two parts (left_eye, right_eye),
## sided functions become two functions (grip_power:left, grip_power:right),
## and the lookups below (children, nerve paths, combat regions) are worked
## out here so the rest of the game doesn't have to.
##
##   var a := Anatomy.of("human")
##   a.parts["right_finger_index"]["name"]   -> "right index finger"

const SPECIES := ["human"]
const SIDES := ["right", "left"]

var species := ""
var tissues := {}            # tissue id -> definition
var parts := {}              # part id -> part dictionary (see _add_part)
var order: Array[String] = []   # part ids in data order
var functions := {}          # function id -> resolved function (see _add_function)
var function_order: Array[String] = []
var activities := {}         # activity id -> definition
var activities_fast := {}    # activity id -> dominant side -> {uses, requires, top, strict}
var regions := {}            # combat part id ("right_hand") -> {main, bone, parts, outside (parts a blow can land on)}
var combat_organs := {}      # combat organ name -> part template id
var _paths := {}             # part id -> nerve path (cached)

static var _cache := {}


## The body plan of a species (built the first time it is asked for).
static func of(species_id: String) -> Anatomy:
	if not _cache.has(species_id):
		var a := Anatomy.new()
		a._build(species_id)
		_cache[species_id] = a
	return _cache[species_id]


# ================================================================ lookups

func part(part_id: String) -> Dictionary:
	return parts[part_id]


func has_part(part_id: String) -> bool:
	return parts.has(part_id)


## Every part hanging from this one or inside it (not including itself).
func descendants(part_id: String) -> Array[String]:
	var out: Array[String] = []
	for c in parts[part_id]["children"]:
		out.append(c)
		out.append_array(descendants(c))
	return out


## The parts the brain's signal passes through to reach this part, nearest
## first, ending with the brain. Empty for the brain itself.
func nerve_path(part_id: String) -> Array:
	if not _paths.has(part_id):
		var path := []
		var cur := part_id
		for guard in 64:
			var p: Dictionary = parts[cur]
			var nxt: String = p["nerve_from"]
			if nxt == "":
				break
			path.append(nxt)
			cur = nxt
		_paths[part_id] = path
	return _paths[part_id]


## The tissue that carries the brain's signal in a part ("" = none).
func signal_tissue(part_id: String) -> String:
	for t in ["brain", "cord", "nerve"]:
		if parts[part_id]["tissue_ids"].has(t):
			return t
	return ""


## The data file of a species: a script with TISSUES, PARTS, FUNCTIONS,
## ACTIVITIES, COMBAT_REGIONS and COMBAT_ORGANS. Add a line for a new species
## (and its id to SPECIES).
static func species_data(species_id: String) -> GDScript:
	match species_id:
		"human":
			return HumanAnatomy
	push_error("unknown species " + species_id)
	return HumanAnatomy


## Part id of a template on one side ("hand", "left" -> "left_hand").
func sided(template: String, side: String) -> String:
	if parts.has(template):
		return template
	return side + "_" + template


## The bone at the middle of a part (the neck's spine), or "".
func core_of(part_id: String) -> String:
	for c in parts[part_id]["inside"]:
		if parts[c]["core"]:
			return c
	return ""


## The part a wound to a combat part is written to ("left_lower_arm" -> "left_forearm").
func region_main(combat_part: String) -> String:
	return regions[combat_part]["main"]


## Functions this part takes part in: [[function id, share 0..1, "does"/"needed"], ...]
func roles_of(part_id: String) -> Array:
	var out := []
	for fid in function_order:
		var f: Dictionary = functions[fid]
		if f["parts"].has(part_id):
			out.append([fid, float(f["parts"][part_id]) / float(f["total"]), "does"])
		if f["needs"].has(part_id):
			out.append([fid, float(f["needs"][part_id]["w"]), "needed"])
	return out


## Anything wrong with the data file, as sentences (empty = all good).
func problems() -> Array[String]:
	var out: Array[String] = []
	for pid in order:
		var p: Dictionary = parts[pid]
		if p["parent"] != "" and not parts.has(p["parent"]):
			out.append("%s hangs from %s, which doesn't exist" % [pid, p["parent"]])
		if p["nerve_from"] != "" and not parts.has(p["nerve_from"]):
			out.append("%s gets its nerves from %s, which doesn't exist" % [pid, p["nerve_from"]])
		for layer in p["tissues"]:
			if not tissues.has(layer[0]):
				out.append("%s is made of %s, which isn't a tissue" % [pid, layer[0]])
		if not regions.has(p["region"]):
			out.append("%s is in combat region %s, which doesn't exist" % [pid, p["region"]])
		# Every nerve path must end at a part with no nerve_from (the brain).
		var path := nerve_path(pid)
		if path.size() >= 63:
			out.append("%s: its nerve path goes round in circles" % pid)
		elif not path.is_empty() and parts[path[path.size() - 1]]["nerve_from"] != "":
			out.append("%s: its nerve path doesn't reach the brain" % pid)
		# Following the parents must reach the top (the chest), not go round.
		var cur: String = p["parent"]
		var steps := 0
		while cur != "" and parts.has(cur) and steps < 64:
			cur = parts[cur]["parent"]
			steps += 1
		if steps >= 64:
			out.append("%s: its parents go round in circles" % pid)
	for fid in function_order:
		var f: Dictionary = functions[fid]
		for pid in f["parts"]:
			if not parts.has(pid):
				out.append("function %s uses %s, which doesn't exist" % [fid, pid])
		for pid in f["needs"]:
			if not parts.has(pid):
				out.append("function %s needs %s, which doesn't exist" % [fid, pid])
	for aid in activities:
		for key in activities[aid]["uses"]:
			if not _function_known(key):
				out.append("activity %s uses %s, which isn't a function" % [aid, key])
		for key in activities[aid].get("requires", {}):
			if not _function_known(key):
				out.append("activity %s requires %s, which isn't a function" % [aid, key])
	for cp in regions:
		if not parts.has(regions[cp]["main"]):
			out.append("combat part %s maps to %s, which doesn't exist" % [cp, regions[cp]["main"]])
	return out


func _function_known(key: String) -> bool:
	var k := key.replace(":main", ":right").replace(":off", ":left")
	return functions.has(k)


# ================================================================ building

func _build(species_id: String) -> void:
	species = species_id
	var data = species_data(species_id)
	tissues = data.TISSUES
	var sided_templates := {}
	for t in data.PARTS:
		if t.get("sides", false):
			sided_templates[t["id"]] = true
	for t in data.PARTS:
		if t.get("sides", false):
			for side in SIDES:
				_add_part(t, side, sided_templates)
		else:
			_add_part(t, "", sided_templates)
	for pid in order:
		var parent: String = parts[pid]["parent"]
		if parent != "" and parts.has(parent):
			parts[parent]["children"].append(pid)
			if parts[pid]["internal"]:
				parts[parent]["inside"].append(pid)
	# Combat regions: the 16 BodyData parts.
	for cp in BodyData.parts():
		var bp: Dictionary = BodyData.part(cp)
		var r: Dictionary = data.COMBAT_REGIONS[bp["template"]]
		var side: String = bp["side"] if bp["side"] != "" else "right"
		regions[cp] = {"main": _resolve(r["main"], side, sided_templates),
				"bone": _resolve(r["bone"], side, sided_templates), "template": bp["template"],
				"side": bp["side"], "parts": [], "outside": []}
	for pid in order:
		var cp: String = parts[pid]["region"]
		if regions.has(cp):
			regions[cp]["parts"].append(pid)
			if not parts[pid]["internal"]:
				regions[cp]["outside"].append(pid)
	combat_organs = data.COMBAT_ORGANS
	for fid in data.FUNCTIONS:
		var f: Dictionary = data.FUNCTIONS[fid]
		if f.get("sided", false):
			for side in SIDES:
				_add_function(fid + ":" + side, f, side, sided_templates)
		else:
			_add_function(fid, f, "", sided_templates)
	activities = data.ACTIVITIES
	# Activities as plain arrays for each dominant hand: [[function id, weight]...]
	for aid in activities:
		var act: Dictionary = activities[aid]
		var top := 0.0
		for key in act["uses"]:
			top = maxf(top, float(act["uses"][key]))
		var fast := {}
		for main in SIDES:
			var off: String = "left" if main == "right" else "right"
			var uses := []
			for key in act["uses"]:
				uses.append([key.replace(":main", ":" + main).replace(":off", ":" + off), float(act["uses"][key])])
			var req := []
			for key in act.get("requires", {}):
				req.append([key.replace(":main", ":" + main).replace(":off", ":" + off), float(act["requires"][key])])
			fast[main] = {"uses": uses, "requires": req, "top": top, "strict": float(act.get("strict", 0.5))}
		activities_fast[aid] = fast


## A template id on one side; for parts that aren't sided, the id itself.
func _resolve(template: String, side: String, sided_templates: Dictionary) -> String:
	if template == "" or not sided_templates.has(template):
		return template
	return side + "_" + template


func _add_part(t: Dictionary, side: String, sided_templates: Dictionary) -> void:
	var p := {}
	var id: String = t["id"] if side == "" else side + "_" + t["id"]
	p["id"] = id
	p["template"] = t["id"]
	p["side"] = side
	p["name"] = t["name"] if side == "" else side + " " + t["name"]
	p["kind"] = t.get("kind", "segment")
	p["internal"] = t.get("internal", false)
	p["size"] = float(t.get("size", 1.0))
	p["count"] = int(t.get("count", 0))
	p["parent"] = _resolve(t.get("parent", ""), side if side != "" else "right", sided_templates)
	# Nerves come from nerve_from if given, else from the parent.
	if t.has("nerve_from"):
		p["nerve_from"] = _resolve(t["nerve_from"], side if side != "" else "right", sided_templates)
	else:
		p["nerve_from"] = p["parent"]
	var region: String = t.get("region", "")
	var bp_sided := false
	for cp in BodyData.parts():
		if BodyData.part(cp)["template"] == region and BodyData.part(cp)["side"] != "":
			bp_sided = true
			break
	p["region"] = (side + "_" + region) if bp_sided and side != "" else region
	var layers := []
	var ids := {}
	for layer in t["tissues"]:
		var label: String = layer[2] if layer.size() > 2 else tissues.get(layer[0], {}).get("name", layer[0])
		layers.append([layer[0], float(layer[1]), label])
		ids[layer[0]] = layers.size() - 1
	p["tissues"] = layers
	p["tissue_ids"] = ids
	p["map"] = t.get("map", [])
	p["severable"] = t.get("severable", false)
	p["sever_extra"] = float(t.get("sever_extra", 0.0))
	p["core"] = t.get("core", false)
	p["artery"] = t.get("artery", false)
	p["organ_bleed"] = float(t.get("bleed", 0.0))
	p["organ_pain"] = float(t.get("pain", 0.0))
	p["deadly"] = t.get("deadly", false)
	p["behind"] = t.get("behind", "")
	p["children"] = []
	p["inside"] = []             # internal children: where a blow goes on to
	parts[id] = p
	order.append(id)


func _add_function(fid: String, f: Dictionary, side: String, sided_templates: Dictionary) -> void:
	var out := {}
	out["id"] = fid
	out["template"] = fid.get_slice(":", 0)
	out["side"] = side
	out["name"] = f["name"]
	out["label"] = f["name"] if side == "" else "%s (%s)" % [f["name"], side]
	out["group"] = f.get("group", "")
	out["hint"] = f.get("hint", "")
	out["tissues"] = f["tissues"]
	out["nerve"] = f.get("nerve", false)
	out["spare"] = float(f.get("spare", 0.0))
	out["floor"] = float(f.get("floor", 0.0))
	out["vital"] = f.get("vital", false)
	var contributors := {}
	for template in f["parts"]:
		for pid in _expand(template, side, sided_templates):
			contributors[pid] = float(f["parts"][template])
	var total := 0.0
	for pid in contributors:
		total += float(contributors[pid])
	out["parts"] = contributors
	out["total"] = total
	# Links of a chain: a broken one stops the whole function, not just its share.
	var chain := {}
	var c = f.get("chain", 0.0)
	if typeof(c) == TYPE_DICTIONARY:
		for template in c:
			for pid in _expand(template, side, sided_templates):
				chain[pid] = float(c[template])
	elif float(c) > 0.0:
		var top := 0.0
		for pid in contributors:
			top = maxf(top, float(contributors[pid]))
		for pid in contributors:
			chain[pid] = float(c) * float(contributors[pid]) / top
	out["chain"] = chain
	var needs := {}
	for template in f.get("needs", {}):
		var n = f["needs"][template]
		var need: Dictionary = {"w": float(n), "tissues": {}} if typeof(n) != TYPE_DICTIONARY \
				else {"w": float(n["w"]), "tissues": n.get("tissues", {})}
		for pid in _expand(template, side, sided_templates):
			needs[pid] = need
	out["needs"] = needs
	out["fast"] = _compile(out)
	functions[fid] = out
	function_order.append(fid)


## A function as plain arrays, for working it out quickly in battles (see
## BodyFunctions.fast_value): for each part doing the work [id, share,
## tissues, weights, pieces, nerve path ids, nerve path tissues], for each
## need [id, weight, tissues, weights, pieces], chain links [index, weight],
## and every part it depends on ("deps").
func _compile(f: Dictionary) -> Dictionary:
	var deps := {}
	var plist := []
	var index := {}
	for pid in f["parts"]:
		var p: Dictionary = parts[pid]
		var tids := PackedStringArray()
		var tws := PackedFloat32Array()
		for layer in p["tissues"]:
			var w := float(f["tissues"].get(layer[0], 0.0))
			if w > 0.0:
				tids.append(layer[0])
				tws.append(w)
		var path_ids := PackedStringArray()
		var path_sig := PackedStringArray()
		if f["nerve"]:
			for q in nerve_path(pid):
				var st := signal_tissue(q)
				if st != "":
					path_ids.append(q)
					path_sig.append(st)
					deps[q] = true
		deps[pid] = true
		index[pid] = plist.size()
		plist.append([pid, float(f["parts"][pid]) / float(f["total"]), tids, tws, int(p["count"]), path_ids, path_sig])
	var nlist := []
	for pid in f["needs"]:
		var need: Dictionary = f["needs"][pid]
		var ntw: Dictionary = need["tissues"] if not need["tissues"].is_empty() else f["tissues"]
		var tids := PackedStringArray()
		var tws := PackedFloat32Array()
		for layer in parts[pid]["tissues"]:
			var w := float(ntw.get(layer[0], 0.0))
			if w > 0.0:
				tids.append(layer[0])
				tws.append(w)
		deps[pid] = true
		nlist.append([pid, float(need["w"]), tids, tws, int(parts[pid]["count"])])
	var clist := []
	for pid in f["chain"]:
		clist.append([index[pid], float(f["chain"][pid])])
	return {"parts": plist, "needs": nlist, "chain": clist, "deps": deps,
			"nerve_w": float(f["tissues"].get("nerve", 1.0)), "spare": f["spare"], "floor": f["floor"]}


## The part ids a template means in a function: on one side for a sided
## function, both sides for the others.
func _expand(template: String, side: String, sided_templates: Dictionary) -> Array:
	if not sided_templates.has(template):
		return [template]
	if side != "":
		return [side + "_" + template]
	return ["right_" + template, "left_" + template]
