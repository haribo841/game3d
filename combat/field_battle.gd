class_name FieldBattle
extends RefCounted
## A battle between two armies on an open field, for hundreds or thousands of
## soldiers.
##
## Soldiers stand in regiments (blocks of one unit type). Regiments march
## towards the nearest enemy regiment; when they get close they charge, the
## soldiers break ranks, each picks an opponent near him, and they fight with
## exactly the same dice as every other fight (CombatResolver). Soldiers "in
## focus" (near the camera) get the detailed simulation, everyone else the
## quick tables, like Battle's "camera" mode.
##
## Movement runs in fixed steps of STEP seconds, so the same seed (and the same
## camera path) always gives the same battle. The rules tick (bleeding, waking
## up) runs every half second, exactly as in Battle.
##
## A step can be computed a slice at a time (begin_step / continue_step /
## finish_step), so a scene can spread the work over several frames.

const STEP := 0.25
const STEPS_PER_TICK := 2            # 2 x 0.25 s = one rules tick of 0.5 s
const RADIUS := 0.35                 # half the room a soldier takes up (m)
const WALK := 1.25                   # marching speed (m/s)
const RUN := 2.7                     # charging or catching up (m/s)
const TURN := 6.0                    # how fast soldiers turn (radians/s)
const CHARGE := 11.0                 # a regiment charges when an enemy regiment is this close (m)
const LOOK := 4.5                    # a soldier looks for an opponent when enemies are this close (m)
const REACH_M := [0.95, 0.95, 1.3, 1.95]   # weapon reach 0..3 -> metres between the two bodies' centres
const CELL := 1.0                    # spatial grid cell (m)
const FILE_GAP := 1.15               # side by side in a regiment (m)
const RANK_GAP := 1.35               # front to back (m)
const LINE_GAP := 4.0                # between two regiments in the battle line (m)
const SECOND_LINE := 9.0             # the second line stands this far behind the first (m)
const START_DISTANCE := 44.0         # between the two front lines at the start (m)
const MAX_SECONDS := 1800.0
const ROLES := {                     # where a unit type likes to stand: low = centre
	"swordsman": 0, "maceman": 1, "axeman": 1, "spearman": 2, "levy": 3,
	"berserker": 4, "knight": 5, "cutthroat": 6,
}

var soldiers: Array[Soldier] = []
var count := 0
var index_of := {}                    # Soldier -> index
var side_of := PackedByteArray()
var pos := PackedVector2Array()       # x, z on the ground
var yaw := PackedFloat32Array()       # facing, as Godot's rotation.y (0 = facing -Z)
var speed := PackedFloat32Array()     # how fast each soldier moved in the last step (m/s)
var target := PackedInt32Array()      # opponent index, -1 = none
var attackers := PackedInt32Array()   # how many enemies picked this soldier
var next_attack := PackedFloat32Array()   # -1 = has not reached an enemy yet
var regiment := PackedInt32Array()
var slot := PackedVector2Array()      # place in the regiment block: x across, y towards the back
var melee := PackedByteArray()        # 1 = broke ranks and fights on his own
var finishing := PackedByteArray()    # 1 = gives a fallen enemy one more blow
var reach := PackedFloat32Array()      # how far his weapon reaches (m)
var focus_of := PackedByteArray()      # 1 = near the camera: detailed dice (set with set_focus)
var regiments: Array = []             # [{side, type, members, anchor, forward, charging, line, ...}]
var rng := RandomNumberGenerator.new()
var resolver: CombatResolver
var time := 0.0                       # battle time at the start of the next step
var steps := 0
var tick := 0
var keep_events := true               # false = only detailed (in-focus) events are kept
var events: Array = []                # [time, CombatEvent], waiting for the scene to act them out
var over := false
var result := -2                      # -2 running, -1 nobody won, 0 Red won, 1 Blue won
var compute_usec := 0                 # time spent computing steps, in microseconds
var stepping := false                 # a step has begun and is not finished yet

var _grid := {}
var _active := PackedByteArray()
var _order := PackedInt32Array()
var _new_pos := PackedVector2Array()
var _k := 0
var _up := [1, 1]


## plan (optional) places a side's regiments by hand: plan[side] = an Array of
## {"count": n, "centre": Vector2}, in the order of that side's soldiers in its
## army (each entry takes the next n of them). Sides without a plan line up
## on their own.
func _init(army_a: Array, army_b: Array, seed_value: int, plan := {}) -> void:
	rng.seed = seed_value
	resolver = CombatResolver.new(rng)
	for s in army_a:
		soldiers.append(s)
	for s in army_b:
		soldiers.append(s)
	count = soldiers.size()
	# Big battles don't write every wound in each body's history (too many).
	for s in soldiers:
		s.body.keeps_history = count <= CombatResolver.HISTORY_MAX_SOLDIERS
	pos.resize(count)
	slot.resize(count)
	_new_pos.resize(count)
	yaw.resize(count)
	speed.resize(count)
	next_attack.resize(count)
	reach.resize(count)
	target.resize(count)
	attackers.resize(count)
	regiment.resize(count)
	side_of.resize(count)
	melee.resize(count)
	finishing.resize(count)
	focus_of.resize(count)
	_active.resize(count)
	target.fill(-1)
	next_attack.fill(-1.0)
	for i in count:
		index_of[soldiers[i]] = i
		side_of[i] = soldiers[i].side
		reach[i] = _reach(soldiers[i])
	_deploy(plan)
	# Red and Blue take turns, so neither side always strikes first in a step.
	var sides := [[], []]
	for i in count:
		sides[side_of[i]].append(i)
	for k in maxi(sides[0].size(), sides[1].size()):
		for sd in 2:
			if k < sides[sd].size():
				_order.append(sides[sd][k])


# ============================================================ deployment

## Files (side by side) and ranks (front to back) of a block of n soldiers.
static func block_shape(n: int) -> Vector2i:
	var files := maxi(4, int(ceil(sqrt(n * 2.2))))
	return Vector2i(files, int(ceil(float(n) / files)))


## Width and depth on the ground (m) of a block of n soldiers.
static func block_size(n: int) -> Vector2:
	var sh := block_shape(n)
	return Vector2((sh.x - 1) * FILE_GAP, (sh.y - 1) * RANK_GAP)


func _deploy(plan: Dictionary) -> void:
	for side in 2:
		if plan.has(side):
			_deploy_planned(side, plan[side])
			continue
		var by_type := {}
		var order: Array[String] = []
		for i in count:
			var s := soldiers[i]
			if s.side != side:
				continue
			if not by_type.has(s.unit_type):
				by_type[s.unit_type] = []
				order.append(s.unit_type)
			by_type[s.unit_type].append(i)
		var total := 0
		for ty in order:
			total += by_type[ty].size()
		var reg_size := clampi(int(ceil(total / 8.0)), 12, 120)
		var regs: Array = []
		for ty in order:
			var list: Array = by_type[ty]
			var parts := maxi(1, int(round(float(list.size()) / reg_size)))
			var per := int(ceil(float(list.size()) / parts))
			for p in parts:
				var members := PackedInt32Array()
				for k in range(p * per, mini((p + 1) * per, list.size())):
					members.append(list[k])
				if not members.is_empty():
					regs.append({"side": side, "type": ty, "members": members})
		regs.sort_custom(func(a, b):
			var ra: int = ROLES.get(a["type"], 3)
			var rb: int = ROLES.get(b["type"], 3)
			if ra != rb:
				return ra < rb
			return a["members"][0] < b["members"][0])
		var front_count := regs.size() if regs.size() <= 6 else int(ceil(regs.size() * 0.6))
		var lines := [regs.slice(0, front_count), regs.slice(front_count)]
		var forward := Vector2(0, -1) if side == 0 else Vector2(0, 1)
		var right := Vector2(-forward.y, forward.x)
		var front_z := START_DISTANCE * 0.5 * (1.0 if side == 0 else -1.0)
		var depth0 := 0.0
		for line_no in 2:
			var line: Array = lines[line_no]
			if line.is_empty():
				continue
			# Centre first, then right, left, right, left...
			var by_slot := {}
			for k in line.size():
				var where: int = 0 if k == 0 else ((k + 1) / 2) * (1 if k % 2 == 1 else -1)
				by_slot[where] = line[k]
			var keys := by_slot.keys()
			keys.sort()
			var widths: Array = []
			var line_depth := 0.0
			for key in keys:
				var reg: Dictionary = by_slot[key]
				var n: int = reg["members"].size()
				var shape := block_shape(n)
				var files := shape.x
				var ranks := shape.y
				reg["files"] = files
				reg["ranks"] = ranks
				widths.append((files - 1) * FILE_GAP)
				line_depth = maxf(line_depth, (ranks - 1) * RANK_GAP)
			var total_w := LINE_GAP * (widths.size() - 1)
			for w in widths:
				total_w += w
			var x := -total_w * 0.5
			for k in keys.size():
				var reg: Dictionary = by_slot[keys[k]]
				var w: float = widths[k]
				var centre := x + w * 0.5
				x += w + LINE_GAP
				var back := depth0 + SECOND_LINE if line_no == 1 else 0.0
				reg["line"] = line_no
				_add_regiment(reg, Vector2(0, front_z) + right * centre - forward * back, forward)
			if line_no == 0:
				depth0 = line_depth


## Places one side's regiments where the player put them.
func _deploy_planned(side: int, entries: Array) -> void:
	var mine: Array = []
	for i in count:
		if side_of[i] == side:
			mine.append(i)
	var forward := Vector2(0, -1) if side == 0 else Vector2(0, 1)
	var k := 0
	var blocks: Array = []
	for e in entries:
		var n := mini(int(e["count"]), mine.size() - k)
		if n > 0:
			blocks.append([n, e["centre"]])
			k += n
	if k < mine.size():
		# Soldiers the plan forgot: one more block behind the others.
		blocks.append([mine.size() - k, Vector2(0, (START_DISTANCE * 0.5 + 14.0) * (1.0 if side == 0 else -1.0))])
	k = 0
	for b in blocks:
		var n: int = b[0]
		var members := PackedInt32Array()
		for m in n:
			members.append(mine[k + m])
		k += n
		var shape := block_shape(n)
		var reg := {"side": side, "type": soldiers[members[0]].unit_type, "members": members,
				"files": shape.x, "ranks": shape.y, "line": 0}
		# The plan gives the middle of the block; the anchor is its front middle.
		var depth := (shape.y - 1) * RANK_GAP
		_add_regiment(reg, (b[1] as Vector2) + forward * depth * 0.5, forward)


## Adds a regiment with its front middle at anchor and puts its soldiers in their places.
func _add_regiment(reg: Dictionary, anchor: Vector2, forward: Vector2) -> void:
	reg["anchor"] = anchor
	reg["forward"] = forward
	reg["charging"] = false
	reg["target"] = -1
	reg["active"] = reg["members"].size()
	reg["centre"] = anchor
	var id := regiments.size()
	regiments.append(reg)
	var files: int = reg["files"]
	var members: PackedInt32Array = reg["members"]
	for m in members.size():
		var i := members[m]
		var off := Vector2((m % files - (files - 1) * 0.5) * FILE_GAP, (m / files) * RANK_GAP)
		# A little untidiness, so the ranks don't look like a grid of clones.
		off += Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.15, 0.15))
		slot[i] = off
		regiment[i] = id
		pos[i] = _slot_world(reg, off)
		yaw[i] = _yaw_of(forward)


func _slot_world(reg: Dictionary, off: Vector2) -> Vector2:
	var f: Vector2 = reg["forward"]
	return reg["anchor"] + Vector2(-f.y, f.x) * off.x - f * off.y


static func _yaw_of(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


# ============================================================ stepping

## Moves everyone on by STEP seconds and resolves the blows that land.
## Returns false once the battle is over.
func step() -> bool:
	if over:
		return false
	if not stepping:
		begin_step()
	return finish_step()


func begin_step() -> void:
	var start := Time.get_ticks_usec()
	stepping = true
	resolver.record_quick = keep_events
	tick = steps / STEPS_PER_TICK
	resolver.tick = tick
	_build_grid()
	_move_regiments()
	_new_pos = pos.duplicate()
	_k = 0
	compute_usec += Time.get_ticks_usec() - start


## Works on the current step for at most budget_usec. Returns true when all
## soldiers have been moved (then call finish_step).
func continue_step(budget_usec: int) -> bool:
	var start := Time.get_ticks_usec()
	var n := _order.size()
	while _k < n:
		var i := _order[_k]
		_new_pos[i] = _think(i)
		_k += 1
		if (_k & 31) == 0 and Time.get_ticks_usec() - start > budget_usec:
			compute_usec += Time.get_ticks_usec() - start
			return false
	compute_usec += Time.get_ticks_usec() - start
	return true


func finish_step() -> bool:
	if _k < _order.size():
		continue_step(1 << 40)
	var start := Time.get_ticks_usec()
	pos = _new_pos.duplicate()
	if steps % STEPS_PER_TICK == STEPS_PER_TICK - 1:
		_rules_tick()
	_collect_events()
	time += STEP
	steps += 1
	stepping = false
	_check_end()
	compute_usec += Time.get_ticks_usec() - start
	return not over


func _build_grid() -> void:
	_grid.clear()
	_up = [0, 0]
	for i in count:
		var s := soldiers[i]
		var up := s.alive and s.conscious
		_active[i] = 1 if up else 0
		if not up:
			continue
		_up[side_of[i]] += 1
		var p := pos[i]
		var key := (floori(p.x) + 4096) * 8192 + floori(p.y) + 4096
		var cell = _grid.get(key)
		if cell == null:
			_grid[key] = [i]
		else:
			cell.append(i)


func _move_regiments() -> void:
	# Where is each regiment now, and how many are still on their feet?
	var nr := regiments.size()
	var sums: Array = []
	var alive := PackedInt32Array()
	sums.resize(nr)
	sums.fill(Vector2.ZERO)
	alive.resize(nr)
	for i in count:
		if _active[i] == 1:
			var r := regiment[i]
			sums[r] += pos[i]
			alive[r] += 1
	for r in nr:
		var reg: Dictionary = regiments[r]
		reg["active"] = alive[r]
		if alive[r] > 0:
			reg["centre"] = sums[r] / alive[r]
	for r in nr:
		var reg: Dictionary = regiments[r]
		if reg["active"] == 0:
			continue
		# The nearest enemy regiment that still fights.
		var best := -1
		var best_d := INF
		var here: Vector2 = reg["centre"] if reg["charging"] else reg["anchor"]
		for q in nr:
			var other: Dictionary = regiments[q]
			if other["side"] == reg["side"] or other["active"] == 0:
				continue
			var d: float = (other["centre"] as Vector2).distance_to(here)
			if d < best_d:
				best_d = d
				best = q
		reg["target"] = best
		if best < 0 or reg["charging"]:
			continue
		var to: Vector2 = regiments[best]["centre"] - reg["anchor"]
		var gap: float = to.length() - regiments[best]["ranks"] * RANK_GAP * 0.5
		if gap < CHARGE:
			reg["charging"] = true
			for i in reg["members"]:
				melee[i] = 1
			continue
		var f: Vector2 = reg["forward"]
		var turn := clampf(f.angle_to(to.normalized()), -0.25 * STEP, 0.25 * STEP)
		reg["forward"] = f.rotated(turn)
		reg["anchor"] += (reg["forward"] as Vector2) * WALK * STEP


## Decides where soldier i goes this step (and lets him strike). Returns his new position.
func _think(i: int) -> Vector2:
	var p := pos[i]
	if _active[i] == 0:
		if target[i] >= 0:
			_drop_target(i)
		speed[i] = 0.0
		return p
	var s := soldiers[i]
	# Is the opponent still worth fighting?
	var t := target[i]
	if t >= 0 and _active[t] == 0:
		var ts := soldiers[t]
		if finishing[i] == 0 and ts.alive and not ts.finish_checked:
			ts.finish_checked = true
			if rng.randf() < s.ruthless:
				finishing[i] = 1
		if finishing[i] == 0 or not ts.alive:
			finishing[i] = 0
			_drop_target(i)
			t = -1
	var reg: Dictionary = regiments[regiment[i]]
	var r := reach[i] if not s.weapon.is_empty() else REACH_M[1]
	var goal := p
	var top := WALK
	var face := Vector2.ZERO
	if melee[i] == 1 and t < 0:
		var tr: int = reg["target"]
		var gap := INF
		if tr >= 0:
			gap = p.distance_to(regiments[tr]["centre"]) - regiments[tr]["ranks"] * RANK_GAP
		if gap < LOOK or (steps + i) % 4 == 0:
			t = _find_target(i, 3 if gap < LOOK else 2)
		if t < 0:
			# Nobody free to fight yet: close in, but don't barge into the press.
			var aim: Vector2 = regiments[tr]["centre"] if tr >= 0 else p
			goal = p + (aim - p).limit_length(3.0)
			top = RUN if gap > LOOK else WALK
			face = aim - p
	if t >= 0:
		var d := pos[t] - p
		var dist := d.length()
		face = d
		# Fighting distance: the weapon's reach, never chest to chest.
		var stand := maxf(r - 0.2, 0.85)
		if dist > r - 0.1:
			goal = pos[t] - d / maxf(dist, 0.001) * stand
			top = RUN if dist > 3.0 else WALK
		elif dist < 0.75:
			goal = pos[t] - d / maxf(dist, 0.001) * stand
			top = WALK * 0.6
	elif melee[i] == 0:
		goal = _slot_world(reg, slot[i])
		face = reg["forward"]
		var behind := goal.distance_to(p)
		if behind > 1.5:
			top = RUN
		elif behind > 0.25:
			top = WALK * 1.2
	var vel := Vector2.ZERO
	if not s.prone:
		vel = (goal - p).limit_length(top)
		# Keep out of each other's way.
		var cx := floori(p.x) + 4096
		var cz := floori(p.y) + 4096
		var push := Vector2.ZERO
		var gap2 := RADIUS * RADIUS * 4.0
		for gx in range(cx - 1, cx + 2):
			var base := gx * 8192
			for gz in range(cz - 1, cz + 2):
				var cell = _grid.get(base + gz)
				if cell == null:
					continue
				for j in cell:
					var dd: Vector2 = p - pos[j]
					var l2 := dd.length_squared()
					if l2 < gap2 and j != i:
						var l := sqrt(l2)
						if l < 0.0001:
							dd = Vector2(0.01 * (1 if i < j else -1), 0.0)
							l = 0.01
						push += dd / l * (RADIUS * 2.0 - l)
		vel = (vel + push * 2.5).limit_length(RUN * 1.2)
	if face == Vector2.ZERO and vel.length_squared() > 0.09:
		face = vel
	# Turn towards where he is looking.
	if face.length_squared() > 0.0001:
		var dy := wrapf(_yaw_of(face) - yaw[i], -PI, PI)
		yaw[i] = wrapf(yaw[i] + clampf(dy, -TURN * STEP, TURN * STEP), -PI, PI)
	# Strike if the opponent is within reach.
	if t >= 0 and pos[t].distance_squared_to(p) <= (r + 0.3) * (r + 0.3):
		if next_attack[i] < 0.0:
			next_attack[i] = time + _first_strike(s)
		elif time >= next_attack[i] - 0.001:
			resolver.resolve_attack(s, soldiers[t], focus_of[i] == 1 or focus_of[t] == 1)
			next_attack[i] = time + _recovery(s)
			if finishing[i] == 1:
				finishing[i] = 0
				_drop_target(i)
	speed[i] = vel.length()
	return p + vel * STEP


func _drop_target(i: int) -> void:
	var t := target[i]
	if t >= 0:
		attackers[t] -= 1
		target[i] = -1


## The best opponent near soldier i: close, and not already fought by many.
func _find_target(i: int, rings: int) -> int:
	var sd := side_of[i]
	var p := pos[i]
	var focus := focus_of[i]
	var best := -1
	var best_score := INF
	var cx := floori(p.x) + 4096
	var cz := floori(p.y) + 4096
	for ring in rings + 1:
		for gx in range(cx - ring, cx + ring + 1):
			var edge_x := gx == cx - ring or gx == cx + ring
			var base := gx * 8192
			for gz in range(cz - ring, cz + ring + 1):
				if not edge_x and gz != cz - ring and gz != cz + ring:
					continue
				var cell = _grid.get(base + gz)
				if cell == null:
					continue
				for j in cell:
					if side_of[j] == sd:
						continue
					var score := p.distance_to(pos[j]) + maxi(0, attackers[j] - 1) * 1.6
					if focus_of[j] != focus:
						score += 0.8
					if score < best_score:
						best_score = score
						best = j
		# Stop once a ring found someone (a closer one at a corner of the next
		# ring does not matter here).
		if best >= 0 and ring >= 1:
			break
	if best >= 0:
		target[i] = best
		attackers[best] += 1
	return best


static func _reach(s: Soldier) -> float:
	var wd: Dictionary = s.weapon_def() if s.can_use_weapon() else WeaponData.FISTS
	return REACH_M[clampi(int(wd["reach"]), 0, 3)]


## Seconds before the first blow: long weapons strike first.
func _first_strike(s: Soldier) -> float:
	var wd: Dictionary = s.weapon_def() if s.can_use_weapon() else WeaponData.FISTS
	return (maxi(0, 3 - int(wd["reach"])) + rng.randi_range(0, 2)) * STEP


## Seconds between blows: the same numbers as Battle, plus a little jitter so a
## whole regiment does not swing in step.
func _recovery(s: Soldier) -> float:
	var wd: Dictionary = s.weapon_def() if s.can_use_weapon() else WeaponData.FISTS
	var r := float(wd["speed"]) * (1.25 - 0.25 * s.agility)
	if s.can_use_weapon():
		r *= sqrt(Gear.load_factor("weapon", s.weapon))   # a heavier metal is a little slower
	if s.prone:
		r += 1.0
	var ticks := maxi(1, int(round(r + rng.randf_range(-0.5, 0.5))))
	return ticks * Battle.TICK_SECONDS + rng.randi_range(0, 1) * STEP


## Bleeding and waking up, once per rules tick (as in Battle.step).
func _rules_tick() -> void:
	for s in soldiers:
		if not s.alive:
			continue
		resolver.bleed(s, s.in_focus)
		if s.alive and not s.conscious and s.knocked_out_until >= 0 and tick >= s.knocked_out_until:
			if s.pain < s.pain_limit() and s.blood > s.max_blood * 0.35:
				resolver.wake(s, s.in_focus)


func _collect_events() -> void:
	if keep_events:
		for ev in resolver.events:
			events.append([time, ev])
	resolver.events.clear()


## Uses the head count from the start of the step (one step late, which is fine).
func _check_end() -> void:
	var up: Array = _up
	if up[0] > 0 and up[1] > 0 and time < MAX_SECONDS:
		return
	over = true
	if up[0] > 0 and up[1] == 0:
		result = 0
	elif up[1] > 0 and up[0] == 0:
		result = 1
	else:
		result = -1


# ============================================================ for the scene

## Marks a soldier as near the camera (detailed dice) or not.
func set_focus(i: int, on: bool) -> void:
	focus_of[i] = 1 if on else 0
	soldiers[i].in_focus = on


## Fighting, down (unconscious) and dead, per side.
func census() -> Array:
	var out := [[0, 0, 0], [0, 0, 0]]
	for s in soldiers:
		if not s.alive:
			out[s.side][2] += 1
		elif not s.conscious:
			out[s.side][1] += 1
		else:
			out[s.side][0] += 1
	return out


## Breaks the links between soldiers so Godot can free them afterwards.
func release() -> void:
	for s in soldiers:
		s.target = null
		s.last_attacker = null
	index_of.clear()
