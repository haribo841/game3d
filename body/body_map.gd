class_name BodyMap
extends Control
## The body drawn as a schematic, for the character sheet: the whole person
## facing you (their right side on your left), with close-ups of the head,
## both hands and both feet. Every part is coloured by how healthy it is;
## lost parts are dashed outlines. Click a part to pick it.
##
## Modes: "body" (the outside), "skeleton" (bones and joints), "organs"
## (what is inside) and "nerves" (how well the brain's signal reaches each
## part: a cut spinal cord greys out everything below it).
## Where each part is drawn comes from the "map" entries of the species data
## (data/human_anatomy.gd).

signal part_picked(part_id: String)
signal part_hovered(part_id: String)

const MODES := ["body", "skeleton", "organs", "nerves"]
## Size of the drawing; it is scaled to fit the control.
const CANVAS := Vector2(410, 440)
## What goes where on the canvas: [view, side, top-left corner, scale, title].
const INSETS := [
	["body", "", Vector2(2, 12), 1.0, ""],
	["head", "", Vector2(250, 4), 1.1, "head"],
	["hand", "right", Vector2(214, 132), 1.45, "right hand"],
	["hand", "left", Vector2(316, 132), 1.45, "left hand"],
	["foot", "right", Vector2(214, 268), 1.45, "right foot"],
	["foot", "left", Vector2(316, 268), 1.45, "left foot"],
]
const VIEW_SIZE := {"body": Vector2(200, 420), "head": Vector2(100, 100), "hand": Vector2(60, 80),
		"foot": Vector2(60, 50)}
## Tissues that make up the skeleton (for the skeleton mode colours).
const SKELETON_TISSUES := ["bone", "cartilage", "ligament", "tooth"]

const OK_COLOUR := Color(0.45, 0.58, 0.38)
const HURT_COLOUR := Color(0.86, 0.68, 0.24)
const BAD_COLOUR := Color(0.78, 0.2, 0.14)
const LOST_COLOUR := Color(0.42, 0.38, 0.33)
const FRAME_COLOUR := Color(0.3, 0.22, 0.14, 0.9)
const PICK_COLOUR := Color("#ffd27a")
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")

var body: BodyProfile = null
var mode := "body"
var selected := ""
var hovered := ""
var _items: Array = []         # [{part, rect (canvas), shape, internal, inset}], in drawing order
var _scale := 1.0
var _offset := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = CANVAS
	resized.connect(_fit)
	_fit()


func set_body(b: BodyProfile) -> void:
	body = b
	_build_items()
	queue_redraw()


func set_mode(m: String) -> void:
	mode = m
	queue_redraw()


func select(part_id: String) -> void:
	selected = part_id
	queue_redraw()


## Rebuilds the list of drawn parts (when the body plan changes).
func _build_items() -> void:
	_items.clear()
	if body == null:
		return
	var a := body.anatomy()
	for inset in INSETS:
		var view: String = inset[0]
		var side: String = inset[1]
		var vw: float = VIEW_SIZE[view].x
		var list := []
		for pid in a.order:
			var p: Dictionary = a.part(pid)
			if side != "" and p["side"] != side:
				continue
			for m in p["map"]:
				if m[0] != view:
					continue
				var x := float(m[1])
				var w := float(m[3])
				# The data gives the right side; the left one is its mirror image.
				if p["side"] == "left":
					x = vw - x - w
				var r := Rect2(inset[2] + Vector2(x, float(m[2])) * float(inset[3]),
						Vector2(w, float(m[4])) * float(inset[3]))
				var modes: Array = m[6] if m.size() > 6 else []
				var bony := false
				for t in SKELETON_TISSUES:
					if p["tissue_ids"].has(t):
						bony = true
				list.append({"part": pid, "rect": r, "shape": m[5], "internal": p["internal"] or not modes.is_empty(),
						"modes": modes, "view": view, "bony": bony})
		# Big parts first, so the small ones on top of them can be clicked.
		list.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			if x["internal"] != y["internal"]:
				return not x["internal"]
			return x["rect"].get_area() > y["rect"].get_area())
		_items.append_array(list)


func _fit() -> void:
	var avail := size
	if avail.x <= 0 or avail.y <= 0:
		avail = CANVAS
	_scale = minf(avail.x / CANVAS.x, avail.y / CANVAS.y)
	_offset = (avail - CANVAS * _scale) * 0.5
	queue_redraw()


## Is this drawn part shown in the current mode?
func _shown(item: Dictionary) -> bool:
	if not item["internal"]:
		return true
	var modes: Array = item["modes"]
	if modes.is_empty():
		return mode == "organs"
	return modes.has(mode)


## The number a part is coloured by in this mode (0..1).
func value_of(part_id: String) -> float:
	match mode:
		"skeleton":
			var v := body.part_health_of(part_id, SKELETON_TISSUES)
			return v if v >= 0.0 else body.part_health(part_id)
		"nerves":
			return body.control(part_id)
	return body.part_health(part_id)


static func colour_of(v: float) -> Color:
	if v >= 0.97:
		return OK_COLOUR
	if v >= 0.5:
		return HURT_COLOUR.lerp(OK_COLOUR, (v - 0.5) / 0.47)
	return BAD_COLOUR.lerp(HURT_COLOUR, v / 0.5)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.035, 0.6))
	if body == null:
		return
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	var font := get_theme_default_font()
	# Frames of the close-ups.
	for inset in INSETS:
		if inset[0] == "body":
			continue
		var r := Rect2(inset[2], VIEW_SIZE[inset[0]] * float(inset[3]))
		draw_rect(r.grow(2), Color(0.09, 0.07, 0.06, 0.9))
		draw_rect(r.grow(2), FRAME_COLOUR, false, 1.0)
		draw_string(font, r.position + Vector2(1, r.size.y + 13), inset[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
	var inside_mode := mode != "body"
	for item in _items:
		var shown: bool = _shown(item)
		if not shown:
			continue
		var pid: String = item["part"]
		var faded: bool = inside_mode and not item["internal"]
		var lost := body.is_missing(pid)
		var fill := colour_of(value_of(pid))
		if faded:
			# In the inside modes the outside is a faint silhouette, except in
			# "nerves", where it shows how well each part gets the signal.
			fill = fill.darkened(0.2) if mode == "nerves" else Color(0.25, 0.21, 0.18)
			fill.a = 0.85 if mode == "nerves" else 0.35
		_draw_shape(item, fill, lost)
		if faded and mode == "skeleton" and item["bony"] and not lost:
			# The bones and joints inside a limb, finger or foot.
			var bone: Dictionary = item.duplicate()
			bone["rect"] = _bone_rect(item)
			_draw_shape(bone, colour_of(value_of(pid)), false)
	# Outline of the hovered and the picked part on top of everything.
	for item in _items:
		if not _shown(item):
			continue
		if item["part"] == selected:
			_outline(item, PICK_COLOUR, 2.0)
		elif item["part"] == hovered:
			_outline(item, Color(1, 1, 1, 0.7), 1.0)
	_draw_legend(font)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_shape(item: Dictionary, fill: Color, lost: bool) -> void:
	var r: Rect2 = item["rect"]
	if lost:
		_dashed(r, item["shape"])
		return
	var edge := fill.darkened(0.45)
	match item["shape"]:
		"oval":
			var pts := _oval(r)
			draw_colored_polygon(pts, fill)
			pts.append(pts[0])
			draw_polyline(pts, edge, 1.0)
		"ribs":
			var n := 6
			var h := r.size.y / (n * 1.6)
			for i in n:
				var rr := Rect2(r.position + Vector2(0, i * h * 1.6), Vector2(r.size.x, h))
				draw_rect(rr, fill)
				draw_rect(rr, edge, false, 1.0)
		_:
			draw_rect(r, fill)
			draw_rect(r, edge, false, 1.0)


## Where the bone sits inside an outside part (for the skeleton view).
static func _bone_rect(item: Dictionary) -> Rect2:
	var r: Rect2 = item["rect"]
	var c := r.get_center()
	if item["shape"] == "oval":
		return Rect2(c - r.size * 0.3, r.size * 0.6)
	if r.size.y > r.size.x * 1.6:
		var w := maxf(r.size.x * (0.5 if r.size.x < 8.0 else 0.34), 1.5)
		return Rect2(c.x - w * 0.5, r.position.y + r.size.y * 0.04, w, r.size.y * 0.92)
	return Rect2(c - r.size * 0.3, r.size * 0.6)


func _outline(item: Dictionary, colour: Color, width: float) -> void:
	var r: Rect2 = item["rect"]
	if item["shape"] == "oval":
		var pts := _oval(r.grow(1))
		pts.append(pts[0])
		draw_polyline(pts, colour, width)
	else:
		draw_rect(r.grow(1), colour, false, width)


func _dashed(r: Rect2, shape: String) -> void:
	var pts: PackedVector2Array
	if shape == "oval":
		pts = _oval(r)
	else:
		pts = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	pts.append(pts[0])
	for i in pts.size() - 1:
		draw_dashed_line(pts[i], pts[i + 1], LOST_COLOUR, 1.0, 3.0)


static func _oval(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var c := r.get_center()
	var n := 18
	for i in n:
		var ang := TAU * i / n
		pts.append(c + Vector2(cos(ang) * r.size.x * 0.5, sin(ang) * r.size.y * 0.5))
	return pts


func _draw_legend(font: Font) -> void:
	var p := Vector2(214, 362)
	var rows := [[OK_COLOUR, "healthy"], [HURT_COLOUR, "hurt"], [BAD_COLOUR, "badly hurt"], [LOST_COLOUR, "lost"]]
	if mode == "nerves":
		rows = [[OK_COLOUR, "full signal"], [HURT_COLOUR, "weak signal"], [BAD_COLOUR, "no signal"], [LOST_COLOUR, "lost"]]
	for i in rows.size():
		var y := p.y + i * 15
		if i == 3:
			_dashed(Rect2(p.x, y, 12, 10), "box")
		else:
			draw_rect(Rect2(p.x, y, 12, 10), rows[i][0])
		draw_string(font, Vector2(p.x + 18, y + 9), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)


# ================================================================ picking

## The part under a point of the control ("" = none). Parts drawn last (the
## smaller ones, and the insides in the inside modes) win.
func part_at(pos: Vector2) -> String:
	if body == null or _scale <= 0.0:
		return ""
	var c := (pos - _offset) / _scale
	for i in range(_items.size() - 1, -1, -1):
		var item: Dictionary = _items[i]
		if not _shown(item):
			continue
		if mode != "body" and not item["internal"] and mode != "nerves":
			continue
		var r: Rect2 = item["rect"]
		if not r.grow(1.5).has_point(c):
			continue
		if item["shape"] == "oval":
			var d := (c - r.get_center()) / (r.size * 0.5 + Vector2(1.5, 1.5))
			if d.length_squared() > 1.0:
				continue
		return item["part"]
	# In the skeleton and organ modes, the outside can still be clicked where
	# nothing inside is drawn.
	if mode != "body":
		for i in range(_items.size() - 1, -1, -1):
			var item: Dictionary = _items[i]
			if not item["internal"] and (item["rect"] as Rect2).has_point(c):
				return item["part"]
	return ""


## Where a part is drawn, in control coordinates (for tests and tooltips).
func part_rect(part_id: String) -> Rect2:
	for item in _items:
		if item["part"] == part_id:
			var r: Rect2 = item["rect"]
			return Rect2(_offset + r.position * _scale, r.size * _scale)
	return Rect2()


func _gui_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm != null:
		var pid := part_at(mm.position)
		if pid != hovered:
			hovered = pid
			part_hovered.emit(pid)
			queue_redraw()
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var pid := part_at(mb.position)
		if pid != "":
			select(pid)
			part_picked.emit(pid)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hovered != "":
		hovered = ""
		part_hovered.emit("")
		queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	var pid := part_at(at_position)
	if pid == "" or body == null:
		return ""
	return tooltip_of(pid)


## "right index finger: 70% (tendons at 20%)", or "lost".
func tooltip_of(pid: String) -> String:
	var p: Dictionary = body.anatomy().part(pid)
	if body.is_missing(pid):
		return "%s: lost" % p["name"]
	var worst := 1.0
	var worst_t := ""
	for layer in p["tissues"]:
		var c := body.working(pid, layer[0])
		if c < worst:
			worst = c
			worst_t = layer[2]
	var text := "%s: %d%%" % [p["name"], roundi(100.0 * body.part_health(pid))]
	if worst_t != "":
		text += " (%s at %d%%)" % [worst_t, roundi(100.0 * worst)]
	if mode == "nerves":
		text += ", signal %d%%" % roundi(100.0 * body.control(pid))
	return text
