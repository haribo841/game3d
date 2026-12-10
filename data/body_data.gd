class_name BodyData
extends RefCounted
## The human body that every soldier has.
##
## All numbers are game units, not real millimetres. Change them freely, then
## press "Tuning report" in the game to see what your change does.


## How each tissue behaves.
##   cut_resist  how hard one unit of thickness is to cut or pierce
##   bleed       blood lost per tick when it is cut (cut all the way through = double)
##   pain        pain when it is damaged (all the way through = double)
const TISSUES := {
	"skin":   {"cut_resist": 1.0, "bleed": 0.02, "pain": 1.0},
	"fat":    {"cut_resist": 0.5, "bleed": 0.02, "pain": 1.0},
	"muscle": {"cut_resist": 1.5, "bleed": 0.08, "pain": 4.0},
	"bone":   {"cut_resist": 4.0, "bleed": 0.03, "pain": 8.0},
}


## What happens when an organ is pierced or cut.
##   fatal    dies on the spot
##   bleed    extra blood lost per tick (internal bleeding never clots)
##   pain     extra pain
##   special  "paralysis" = the legs stop working
const ORGANS := {
	"brain": {"fatal": true, "bleed": 0.0, "pain": 0.0},
	"heart": {"fatal": true, "bleed": 0.0, "pain": 0.0},
	"lung":  {"fatal": false, "bleed": 0.8, "pain": 15.0},
	"liver": {"fatal": false, "bleed": 1.5, "pain": 15.0},
	"guts":  {"fatal": false, "bleed": 0.4, "pain": 20.0},
	"spine": {"fatal": false, "bleed": 0.1, "pain": 20.0, "special": "paralysis"},
}


## Body parts. Parts with "sides": true exist twice, as left and right.
##   hit_weight  how often it gets hit, roughly a percentage
##   parent      the part it hangs from. Cutting a part off also removes
##               everything that hangs below it.
##   limb        "arm" or "leg". A limb stops working when any of its parts
##               is cut off, has a broken bone, or has its muscle cut through.
##   layers      tissues from the outside in: [tissue, thickness]
##   bone_name   what the fight log calls the bone
##   organs      what lies under the bone. weight = how likely each one is hit.
##   artery      cutting through the muscle here opens a big artery
##   severable   a strong enough cut takes it clean off
##   sever_extra extra force needed on top of cutting every layer
##   fatal_bone  breaking or cutting this bone kills (the spine in the neck)
const PART_TEMPLATES := [
	{"id": "head", "name": "head", "hit_weight": 7, "parent": "neck",
		"layers": [["skin", 2], ["fat", 1], ["muscle", 2], ["bone", 7]], "bone_name": "skull",
		"organs": [{"name": "brain", "weight": 1}]},
	{"id": "neck", "name": "neck", "hit_weight": 3, "parent": "upper_body",
		"layers": [["skin", 2], ["fat", 1], ["muscle", 8], ["bone", 6]], "bone_name": "spine",
		"artery": true, "severable": true, "fatal_bone": true},
	{"id": "upper_body", "name": "upper body", "hit_weight": 22, "parent": "",
		"layers": [["skin", 2], ["fat", 4], ["muscle", 8], ["bone", 5]], "bone_name": "ribs",
		"organs": [{"name": "heart", "weight": 1}, {"name": "lung", "weight": 4}]},
	{"id": "lower_body", "name": "lower body", "hit_weight": 16, "parent": "upper_body",
		"layers": [["skin", 2], ["fat", 5], ["muscle", 8]], "bone_name": "",
		"organs": [{"name": "guts", "weight": 3}, {"name": "liver", "weight": 1}, {"name": "spine", "weight": 1}],
		"severable": true, "sever_extra": 70.0},
	{"id": "upper_arm", "name": "upper arm", "hit_weight": 5, "parent": "upper_body", "sides": true, "limb": "arm",
		"layers": [["skin", 2], ["fat", 3], ["muscle", 8], ["bone", 6]], "bone_name": "upper arm bone",
		"artery": true, "severable": true},
	{"id": "lower_arm", "name": "lower arm", "hit_weight": 4, "parent": "upper_arm", "sides": true, "limb": "arm",
		"layers": [["skin", 2], ["fat", 2], ["muscle", 6], ["bone", 5]], "bone_name": "forearm bones",
		"severable": true},
	{"id": "hand", "name": "hand", "hit_weight": 2, "parent": "lower_arm", "sides": true, "limb": "arm",
		"layers": [["skin", 2], ["fat", 1], ["muscle", 2], ["bone", 3]], "bone_name": "hand bones",
		"severable": true},
	{"id": "upper_leg", "name": "upper leg", "hit_weight": 8, "parent": "lower_body", "sides": true, "limb": "leg",
		"layers": [["skin", 2], ["fat", 5], ["muscle", 12], ["bone", 8]], "bone_name": "thigh bone",
		"artery": true, "severable": true},
	{"id": "lower_leg", "name": "lower leg", "hit_weight": 6, "parent": "upper_leg", "sides": true, "limb": "leg",
		"layers": [["skin", 2], ["fat", 2], ["muscle", 8], ["bone", 6]], "bone_name": "shin bone",
		"severable": true},
	{"id": "foot", "name": "foot", "hit_weight": 2, "parent": "lower_leg", "sides": true, "limb": "leg",
		"layers": [["skin", 2], ["fat", 1], ["muscle", 3], ["bone", 4]], "bone_name": "foot bones",
		"severable": true},
]


# Everything below builds lookup tables from PART_TEMPLATES. No need to edit it.

static var _parts := {}        # part id -> part dictionary
static var _children := {}     # part id -> Array of direct children
static var _limbs := {}        # limb id ("left_arm") -> Array of part ids


static func parts() -> Dictionary:
	if _parts.is_empty():
		_build()
	return _parts


static func part(part_id: String) -> Dictionary:
	return parts()[part_id]


## Every part hanging below this one (not including itself).
static func descendants(part_id: String) -> Array:
	parts()
	var result := []
	for child in _children.get(part_id, []):
		result.append(child)
		result.append_array(descendants(child))
	return result


static func limb_parts(limb_id: String) -> Array:
	parts()
	return _limbs.get(limb_id, [])


static func _build() -> void:
	var sided := {}
	for t in PART_TEMPLATES:
		if t.get("sides", false):
			sided[t["id"]] = true
	for t in PART_TEMPLATES:
		var sides: Array = ["left", "right"] if t.get("sides", false) else [""]
		for side in sides:
			var p: Dictionary = t.duplicate(true)
			p["template"] = t["id"]
			p["side"] = side
			p["limb"] = ""
			if side != "":
				p["id"] = side + "_" + t["id"]
				p["name"] = side + " " + t["name"]
				if t.has("limb"):
					p["limb"] = side + "_" + t["limb"]
			var parent: String = t.get("parent", "")
			if parent != "" and sided.has(parent):
				parent = side + "_" + parent
			p["parent"] = parent
			_parts[p["id"]] = p
	for pid in _parts:
		var p: Dictionary = _parts[pid]
		if p["parent"] != "":
			if not _children.has(p["parent"]):
				_children[p["parent"]] = []
			_children[p["parent"]].append(pid)
		if p["limb"] != "":
			if not _limbs.has(p["limb"]):
				_limbs[p["limb"]] = []
			_limbs[p["limb"]].append(pid)
