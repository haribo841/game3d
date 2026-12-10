class_name CombatEvent
extends RefCounted
## One thing that happened in a fight.
##
## The fight log is written from these. In Step 2 the 3D scene will read the
## same events and act them out: the swing, the cut (using the "cut" angle),
## the fall. That is how the dice stay in charge and the graphics only follow.

enum Kind { ATTACK, STATUS, NOTE }

var kind := Kind.ATTACK
var tick := 0
var attacker: Soldier = null
var defender: Soldier = null
var detailed := true           # false = resolved off-screen with the quick tables

# --- ATTACK
var weapon_text := ""          # "steel sword", or "the right fist" for unarmed
var attack := {}               # the attack used (verb, noun, type, power...)
var outcome := ""              # miss, block, parry, dodge, hit
var part := ""                 # body part id that was hit
var force := 0.0               # force of the blow before armour
var aimed := false             # a skilled attacker went for a weak spot
var finishing := false         # the target was already down (a blow to a fallen enemy)
var body_type := ""            # attack type that reached the body (a stopped cut lands as "blunt")
var armor_steps: Array = []    # [{"name": "iron mail shirt", "metal": true, "result": "gap|penetrated|deflected|absorbed"}]
var layers: Array = []         # [{"tissue": "muscle", "label": "muscle", "result": "cut|through|bruise|fracture|shatter|nick"}]
var organ := ""                # organ that was reached
var organ_result := ""         # "bruise", "pierce", "cut" or "destroy"
var artery := false            # an artery was opened
var severed := ""              # part id that came off
var cut := {}                  # for the 3D slicer: {"angle_deg": float, "position": 0..1 along the part}
var quick_result := ""         # off-screen result: nothing, light, serious, maimed, down, killed
var killed := false            # this blow killed outright

# --- STATUS
var status := ""               # drops_weapon, drops_shield, falls, paralysed, unconscious_pain,
                               # unconscious_blood, knocked_out, wakes, dies
var detail := ""               # extra info, such as the cause of death or the dropped item

# --- NOTE
var text := ""
var group: Array[Soldier] = []       # soldiers the camera starts watching
var group_notes: Array[String] = []  # their wounds at that moment
