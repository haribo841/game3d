class_name MeterList
extends Control
## A list of bars for the character sheet: one row per body function or
## activity, with a bar from 0 to 100%. Functions that exist on both sides
## (power grip) get two bars in one row: R and L. Click a bar to ask why it
## is what it is (signal "picked" with the function or activity key).
##
##   rows = [{"header": "Arms and hands"},
##           {"label": "power grip", "keys": ["grip_power:right", "grip_power:left"],
##            "values": [0.87, 1.0], "notes": ["", ""]}, ...]

signal picked(key: String)

const ROW_H := 19.0
const LABEL_W := 168.0
const BAR_W := 74.0
const SIDE_W := 128.0          # one side: letter + bar + percent
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")
const GOLD := Color("#e0a44a")
const BAD := Color("#e0644a")

var rows: Array = []
var selected := ""
var label_w := LABEL_W         # wider for lists with one bar per row
var _hover := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_rows(new_rows: Array) -> void:
	rows = new_rows
	var sides := 1
	for r in rows:
		if r.has("keys"):
			sides = maxi(sides, r["keys"].size())
	custom_minimum_size = Vector2(label_w + sides * SIDE_W, ROW_H * rows.size() + 4.0)
	queue_redraw()


func select(key: String) -> void:
	selected = key
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for i in rows.size():
		var row: Dictionary = rows[i]
		var y := 2.0 + i * ROW_H
		if row.has("header"):
			draw_string(font, Vector2(0, y + 14), row["header"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
			continue
		var keys: Array = row["keys"]
		if keys.has(selected):
			draw_rect(Rect2(0, y, size.x, ROW_H - 1), Color(1, 0.82, 0.48, 0.12))
		elif i == _hover:
			draw_rect(Rect2(0, y, size.x, ROW_H - 1), Color(1, 1, 1, 0.05))
		draw_string(font, Vector2(4, y + 14), row["label"], HORIZONTAL_ALIGNMENT_LEFT, label_w - 8, 13, TEXT)
		for k in keys.size():
			var x := label_w + k * SIDE_W
			if keys.size() > 1:
				draw_string(font, Vector2(x, y + 14), "R" if k == 0 else "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
			var v := float(row["values"][k])
			var bx := x + 12.0
			draw_rect(Rect2(bx, y + 5, BAR_W, 9), Color(0.16, 0.12, 0.1))
			draw_rect(Rect2(bx, y + 5, BAR_W * clampf(v, 0.0, 1.0), 9), BodyMap.colour_of(v))
			if keys[k] == selected:
				draw_rect(Rect2(bx - 1, y + 4, BAR_W + 2, 11), Color("#ffd27a"), false, 1.0)
			var note: String = row.get("notes", [])[k] if k < row.get("notes", []).size() else ""
			var text := note if note != "" else "%d%%" % roundi(100.0 * v)
			draw_string(font, Vector2(bx + BAR_W + 5, y + 14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
					BAD if note != "" else TEXT)


func _row_at(pos: Vector2) -> int:
	var i := int(floor((pos.y - 2.0) / ROW_H))
	if i < 0 or i >= rows.size() or rows[i].has("header"):
		return -1
	return i


func key_at(pos: Vector2) -> String:
	var i := _row_at(pos)
	if i < 0:
		return ""
	var keys: Array = rows[i]["keys"]
	if keys.size() > 1 and pos.x >= label_w + SIDE_W:
		return keys[1]
	return keys[0]


func _gui_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm != null:
		var i := _row_at(mm.position)
		if i != _hover:
			_hover = i
			queue_redraw()
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var key := key_at(mb.position)
		if key != "":
			select(key)
			picked.emit(key)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != -1:
		_hover = -1
		queue_redraw()
