class_name LodRules
extends RefCounted
## When a soldier is drawn at which level of detail (Dominika's table).
##
## What counts is how tall a STANDING soldier would be on a screen 720 pixels
## high (on other screens the same share of the height), even if he is lying
## down or sitting, so a fall never makes him jump to another level.
##
##   LOD0  close up: full solids, fingers, armour plates; can be cut anywhere.
##   LOD1  simpler solids, armour plates.
##   LOD2  the crowd's 16 boxes, armour as texture.
##   LOD3  six boxes.
##
## Each step has two thresholds: coming closer you switch when the figure
## reaches the first, going away only when it drops below the second, so a
## soldier right at the border does not flicker between levels.

const SCREEN_HEIGHT := 720.0
const STANDING_HEIGHT := 1.78         # metres, an average soldier standing up

## [enter when at least this tall (px), leave when below this]
const LOD0 := [160.0, 132.0]
const LOD1 := [80.0, 68.0]
const LOD2 := [26.0, 21.0]

## At most this many soldiers at a level; the rest go one level further.
const MAX_LOD0 := 16
const MAX_LOD1 := 64


## Height on a 720 px screen of a figure `height` metres tall standing
## `depth` metres in front of a camera with vertical field of view fov_deg.
static func pixels(height: float, depth: float, fov_deg: float) -> float:
	if depth <= 0.05:
		return 10000.0
	return height * SCREEN_HEIGHT / (2.0 * tan(deg_to_rad(fov_deg) * 0.5) * depth)


## The level for a figure px tall that is now at level `current`.
static func level_for(px: float, current: int) -> int:
	if px >= LOD0[0] or (current == 0 and px >= LOD0[1]):
		return 0
	if px >= LOD1[0] or (current <= 1 and px >= LOD1[1]):
		return 1
	if px >= LOD2[0] or (current <= 2 and px >= LOD2[1]):
		return 2
	return 3


## Applies the limits: `wants` = [[index, level, px, watched], ...]. The
## watched soldier goes first, then the biggest on screen; whoever does not
## fit gets the next level. Returns index -> level.
static func assign(wants: Array) -> Dictionary:
	var out := {}
	var by_level := [[], [], [], []]
	for w in wants:
		by_level[int(w[1])].append(w)
	var caps := [MAX_LOD0, MAX_LOD1, 1 << 30, 1 << 30]
	for lv in 4:
		var list: Array = by_level[lv]
		if list.size() > caps[lv]:
			list.sort_custom(func(a, b):
				if a[3] != b[3]:
					return a[3]
				return a[2] > b[2])
		for k in list.size():
			var w: Array = list[k]
			if k < caps[lv]:
				out[w[0]] = lv
			else:
				w[1] = lv + 1
				by_level[lv + 1].append(w)
	return out
