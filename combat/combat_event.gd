class_name CombatEvent
extends RefCounted
## One thing that happened in a fight.
##
## The fight log is written from these. In Step 2 the 3D scene will read the
## same events and act them out: the swing, the cut (using the "cut" angle),
## the fall. That is how the dice stay in charge and the graphics only follow.

enum Kind { ATTACK, STATUS, NOTE }

static var _next_id := 1

var kind := Kind.ATTACK
var id := 0                    # unique in this run (InjuryRecord remembers which events the 3D has shown)
var tick := 0
var attacker: Soldier = null
var defender: Soldier = null
var detailed := true           # false = resolved off-screen with the quick tables

# --- ATTACK
var weapon_text := ""          # "steel sword", or "the right fist" for unarmed
var attack := {}               # the attack used (verb, noun, type, power...)
var outcome := ""              # miss, block, parry, dodge, hit
var part := ""                 # which of the 16 body areas was hit (BodyData: armour, 3D)
var body_part := ""            # the exact part of the body (HumanAnatomy): "right_finger_index"
var force := 0.0               # force of the blow before armour
var aimed := false             # a skilled attacker went for a weak spot
var finishing := false         # the target was already down (a blow to a fallen enemy)
var body_type := ""            # attack type that reached the body (a stopped cut lands as "blunt")
var armor_steps: Array = []    # [{"name": "iron mail shirt", "metal": true, "result": "gap|penetrated|deflected|absorbed"}]
var layers: Array = []         # [{"tissue": "muscle", "label": "muscle", "result": "cut|through|bruise|fracture|shatter|nick|tear|crush|knock_out"}]
var organ := ""                # organ that was reached
var organ_result := ""         # "bruise", "pierce", "cut" or "destroy"
var artery := false            # an artery was opened
var severed := ""              # body area (of the 16) that came off: cut in 3D
var lost := ""                 # a smaller part that came off (a finger, an ear): not cut in 3D
var cut := {}                  # for the 3D slicer: {"angle_deg": float, "position": 0..1 along the part,
                               #   "turn_deg": the tilt turned round the part (InjuryRecord.plane_of)}
var quick_result := ""         # off-screen result: nothing, light, serious, maimed, down, killed
var killed := false            # this blow killed outright
var gear_notes: Array = []     # gear that got worse: [{"who": Soldier, "item": "steel breastplate",
                               #   "label": "straps" or "", "word": "is dented", "where": "chest" or "",
                               #   "kind": weapon|shield|armour, "id", "role", "step": 1..3}]

# --- STATUS
var status := ""               # drops_weapon, drops_shield, falls, paralysed, unconscious_pain,
                               # unconscious_blood, knocked_out, wakes, dies,
                               # weapon_breaks, shield_breaks, armour_falls, armour_torn
                               # (the gear ones carry their gear_notes entry; detail = the gear id)
var detail := ""               # extra info, such as the cause of death or the dropped item

# --- NOTE
var text := ""
var group: Array[Soldier] = []       # soldiers the camera starts watching
var group_notes: Array[String] = []  # their wounds at that moment


func _init() -> void:
	id = _next_id
	_next_id += 1
