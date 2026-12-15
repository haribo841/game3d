class_name Battle
extends RefCounted
## Runs a fight between two armies, tick by tick. 1 tick = half a second.
##
## focus_mode decides which attacks get the detailed simulation:
##   "all"    every attack (duels and small skirmishes)
##   "none"   no attack (huge off-screen battles, quick tables only)
##   "camera" only attacks involving a soldier "in front of the camera"
##            (in_focus = true). Everyone else uses the quick tables.

const TICK_SECONDS := 0.5
const NOTE_EVERY_TICKS := 20

var armies: Array = [[], []]
var rng := RandomNumberGenerator.new()
var resolver: CombatResolver
var tick := 0
var max_ticks := 2400
var focus_mode := "all"
var focus_size := 3              # soldiers per side the camera watches in "camera" mode
var frontage := 0                # soldiers per side that can fight at once (0 = everyone).
                                 # The rest wait in reserve and step up when someone falls.
var elapsed_msec := 0

var _active: Array = [[], []]    # everyone still able to fight
var _engaged: Array = [[], []]   # the ones in the fighting line right now


func _init(army_a: Array, army_b: Array, seed_value: int) -> void:
	rng.seed = seed_value
	armies = [army_a, army_b]
	resolver = CombatResolver.new(rng)
	# Big battles don't write every wound in each body's history (too many).
	var keep := army_a.size() + army_b.size() <= CombatResolver.HISTORY_MAX_SOLDIERS
	for army in armies:
		for s in army:
			s.next_action_tick = _first_strike_delay(s)
			s.body.keeps_history = keep


func run() -> void:
	var start := Time.get_ticks_msec()
	if focus_mode == "camera":
		_move_camera(true)
	while step():
		pass
	elapsed_msec = Time.get_ticks_msec() - start


## Runs one tick. Returns false when the battle is over.
func step() -> bool:
	resolver.tick = tick
	_refresh_active()
	if tick >= max_ticks:
		return false
	if (_active[0].is_empty() or _active[1].is_empty()) and not _finishing_blow_pending():
		return false

	# 1. Everyone in the line whose weapon has recovered attacks.
	var order: Array = []
	order.append_array(_engaged[0])
	order.append_array(_engaged[1])
	_shuffle(order)
	for s in order:
		if not s.is_active() or tick < s.next_action_tick:
			continue
		var t := _ensure_target(s)
		if t == null:
			continue
		resolver.resolve_attack(s, t, is_detailed(s, t))
		s.next_action_tick = tick + _recovery(s)

	# 2. Bleeding and waking up.
	for army in armies:
		for s in army:
			if not s.alive:
				continue
			resolver.bleed(s, is_visible(s))
			if s.alive and not s.conscious and s.knocked_out_until >= 0 and tick >= s.knocked_out_until:
				if s.pain < s.pain_limit() and s.blood > s.max_blood * 0.35:
					resolver.wake(s, is_visible(s))

	# 3. In camera mode, move on when the watched fight is over.
	if focus_mode == "camera":
		_move_camera(false)
		if tick % NOTE_EVERY_TICKS == 0 and tick > 0:
			resolver.push_note(_offscreen_note())

	tick += 1
	return true


func is_detailed(a: Soldier, b: Soldier) -> bool:
	match focus_mode:
		"all":
			return true
		"none":
			return false
	return a.in_focus or b.in_focus


func is_visible(s: Soldier) -> bool:
	match focus_mode:
		"all":
			return true
		"none":
			return false
	return s.in_focus


## 0 or 1 for the winning side, -1 if nobody won in time.
func winner() -> int:
	_refresh_active()
	var a: bool = not _active[0].is_empty()
	var b: bool = not _active[1].is_empty()
	if a and not b:
		return 0
	if b and not a:
		return 1
	return -1


func seconds() -> float:
	return tick * TICK_SECONDS


## Breaks the links between soldiers so Godot can free them after the battle.
func release() -> void:
	for army in armies:
		for s in army:
			s.target = null
			s.last_attacker = null


# ------------------------------------------------------------------ helpers

func _refresh_active() -> void:
	for side in 2:
		var list: Array = []
		var line: Array = []
		for s in armies[side]:
			if s.is_active():
				list.append(s)
				if frontage <= 0 or line.size() < frontage:
					line.append(s)
		_active[side] = list
		_engaged[side] = line


func _ensure_target(s: Soldier) -> Soldier:
	if s.target != null and s.target.is_active():
		return s.target
	# The target went down. Some soldiers make sure of it with one more blow.
	if s.target != null and s.target.alive and not s.target.finish_checked:
		s.target.finish_checked = true
		if rng.randf() < s.ruthless:
			return s.target
	if s.target != null:
		s.target.attackers -= 1
		s.target = null
	var pool: Array = _engaged[1 - s.side]
	if pool.is_empty():
		return null
	# Look at a few enemies and go for the one with the fewest attackers.
	var best: Soldier = null
	var best_score := INF
	for i in mini(6, pool.size()):
		var c: Soldier = pool[rng.randi_range(0, pool.size() - 1)]
		if not c.is_active():
			continue
		var score := float(c.attackers) + rng.randf() * 0.5
		if focus_mode == "camera" and c.in_focus != s.in_focus:
			score += 10.0
		if score < best_score:
			best_score = score
			best = c
	if best == null:
		for c in pool:
			if c.is_active():
				best = c
				break
	if best != null:
		s.target = best
		best.attackers += 1
	return best


## True if a standing soldier still has a fallen enemy nobody has decided about.
func _finishing_blow_pending() -> bool:
	for side in 2:
		for s in _active[side]:
			var t: Soldier = s.target
			if t != null and t.alive and not t.is_active() and not t.finish_checked:
				return true
	return false


func _recovery(s: Soldier) -> int:
	var wd: Dictionary = s.weapon_def() if s.can_use_weapon() else WeaponData.FISTS
	var r := float(wd["speed"]) * (1.25 - 0.25 * s.agility)
	if s.can_use_weapon():
		r *= sqrt(Gear.load_factor("weapon", s.weapon))   # a heavier metal is a little slower
	if s.prone:
		r += 1.0
	return maxi(1, int(round(r + rng.randf_range(-0.5, 0.5))))


func _first_strike_delay(s: Soldier) -> int:
	var wd: Dictionary = s.weapon_def() if s.can_use_weapon() else WeaponData.FISTS
	return maxi(0, 3 - int(wd["reach"])) + rng.randi_range(0, 2)


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = list[i]
		list[i] = list[j]
		list[j] = tmp


## Camera mode: when one side of the watched fight is out, the camera moves to
## a new group of fighters somewhere else along the line.
func _move_camera(first: bool) -> void:
	var watched := [0, 0]
	for side in 2:
		for s in armies[side]:
			if s.in_focus and s.is_active():
				watched[side] += 1
	if not first and watched[0] > 0 and watched[1] > 0:
		return
	_refresh_active()
	if _active[0].is_empty() or _active[1].is_empty():
		return
	for army in armies:
		for s in army:
			s.in_focus = false
	var chosen: Array[Soldier] = []
	for side in 2:
		var pool: Array = _engaged[side].duplicate()
		_shuffle(pool)
		for i in mini(focus_size, pool.size()):
			var s: Soldier = pool[i]
			s.in_focus = true
			chosen.append(s)
			# Let them look for a new opponent inside the watched group.
			if s.target != null:
				s.target.attackers -= 1
				s.target = null
	resolver.push_camera(chosen, first)


func _offscreen_note() -> String:
	var bits: Array[String] = []
	for side in 2:
		var standing := 0
		var down := 0
		var dead := 0
		for s in armies[side]:
			if not s.alive:
				dead += 1
			elif not s.conscious:
				down += 1
			else:
				standing += 1
		bits.append("%s: %d fighting, %d down, %d dead" % [Soldier.SIDE_NAMES[side], standing, down, dead])
	return "Across the battlefield. " + "   ".join(bits)
