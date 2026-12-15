class_name DesignRater
extends RefCounted
## Puts a price on one of your designs by letting it fight.
##
## Soldiers of the design fight DUELS practice duels, one against one, against
## soldiers of the mixed army (UnitTypes.ARMY_MIXES[0]), with the quick tables
## that most of a field battle uses. The soldiers of the design's unit type with
## their usual gear fight the very same duels (same opponents, same builds,
## same dice), and the price is scaled from that unit type's shop price by how
## much better or worse the design did:
##
##   price = shop price x exp(STEEPNESS x (log-odds of design - log-odds of standard))
##
## STEEPNESS comes from the shop itself: across the eight unit types, each step
## of log-odds in these duels goes with that much more gold per soldier
## (tests/price_designs.gd measures it, and checks prices against real field
## battles). So a design with the usual gear costs about the shop price, a
## levy in full steel costs a lot more, and a knight in rags a lot less.

const DUELS := 300
const STEEPNESS := 0.33           # measured again with the full body model (2026-12-10; was 0.38)
const SEED := 4242
const MIN_COST := 10

## Unit type -> share of duels its standard soldiers win (measured once per run).
static var _base_cache := {}

var design: Dictionary
var base_only := false          # only measure the standard soldiers
var done := false
var win := 0.0
var base_win := 0.0
var cost := 0
var _i := 0
var _wins := 0.0
var _doing_base := false
var _fought := 0
var _total := DUELS


func _init(d: Dictionary) -> void:
	design = d
	_doing_base = not _base_cache.has(d["base"])
	_total = DUELS * (2 if _doing_base else 1)


## How far it has got, 0 to 1.
func progress() -> float:
	return clampf(float(_fought) / _total, 0.0, 1.0)


## Fights duels for about budget_msec milliseconds. Returns true when the
## price is known (then win, base_win and cost are set).
func run(budget_msec: float) -> bool:
	if done:
		return true
	var keep_id := UnitFactory._next_id
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < budget_msec * 1000.0:
		if _doing_base:
			_wins += duel(_i, func(rng: RandomNumberGenerator) -> Soldier: return UnitFactory.make(design["base"], 0, rng))
		else:
			_wins += duel(_i, func(rng: RandomNumberGenerator) -> Soldier: return UnitFactory.make_design(design, 0, rng))
		_i += 1
		_fought += 1
		if _i >= DUELS:
			if _doing_base:
				_base_cache[design["base"]] = _wins / DUELS
				_doing_base = false
				_i = 0
				_wins = 0.0
				if base_only:
					done = true
					break
			else:
				_finish()
				break
	UnitFactory._next_id = keep_id
	return done


func _finish() -> void:
	done = true
	win = _wins / DUELS
	base_win = float(_base_cache[design["base"]])
	cost = price(design["base"], win, base_win)
	design["win"] = win
	design["base_win"] = base_win
	design["cost"] = cost
	design["stamp"] = Designs.rules_stamp()


## Measures a design straight away (about half a second, or a second the first
## time a unit type is seen) and stores the price in it.
static func rate_now(d: Dictionary) -> int:
	var r := DesignRater.new(d)
	r.run(1.0e9)
	return r.cost


## Share of duels the standard soldiers of a unit type win.
static func base_win_of(type_id: String) -> float:
	if not _base_cache.has(type_id):
		var r := DesignRater.new({"base": type_id})
		r.base_only = true
		r.run(1.0e9)
	return float(_base_cache[type_id])


static func logit(p: float) -> float:
	var q := clampf(p, 0.02, 0.98)
	return log(q / (1.0 - q))


## Regiment price for a design of unit type `base` that wins `w` of the duels
## its standard soldiers win `bw` of.
static func price(base: String, w: float, bw: float) -> int:
	var u: Dictionary = Campaign.UNITS[base]
	var p := float(u["cost"]) * exp(STEEPNESS * (logit(w) - logit(bw)))
	return maxi(MIN_COST, int(round(p / 5.0)) * 5)


## One practice duel number i: the soldier made by `maker` (Red) against a
## soldier of the mixed army. 1 = won, 0.5 = nobody won, 0 = lost.
static func duel(i: int, maker: Callable) -> float:
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = SEED + i * 2
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = SEED + i * 2 + 1
	var a: Soldier = maker.call(rng_a)
	var b: Soldier = UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], 1, 1, rng_b)[0]
	var aa: Array[Soldier] = [a]
	var bb: Array[Soldier] = [b]
	var bt := Battle.new(aa, bb, SEED * 3 + i)
	bt.focus_mode = "none"
	while bt.step():
		pass
	bt.release()
	var a_up := a.is_active()
	var b_up := b.is_active()
	if a_up and not b_up:
		return 1.0
	if a_up == b_up:
		return 0.5
	return 0.0
