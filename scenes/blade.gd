extends Control
## Blade mode: drag across the screen with the left mouse button and
## everything along that line is cut, at whatever angle you drew.
## Cut pieces can be cut again.

const UNIT_POOL := ["levy", "spearman", "swordsman", "axeman", "maceman", "knight", "berserker", "cutthroat"]

var view: RetroView
var world: Node3D
var arena: Arena
var effects: Effects
var slicer: SliceWorld
var cam: OrbitCamera
var dummies: Array[FighterModel] = []
var overlay: Control
var info: Label
var cuts := 0
var _drag_from := Vector2.ZERO
var _drag_to := Vector2.ZERO
var _dragging := false
var _flash := 0.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _prop_material: ShaderMaterial


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()
	view = RetroView.new()
	add_child(view)
	world = Node3D.new()
	world.name = "World"
	view.viewport.add_child(world)
	arena = Arena.new()
	world.add_child(arena)
	effects = Effects.new()
	world.add_child(effects)
	slicer = SliceWorld.new()
	world.add_child(slicer)
	slicer.cut_made.connect(effects.on_cut)
	slicer.cut_made.connect(_on_cut)
	cam = OrbitCamera.new()
	world.add_child(cam)
	cam.target = Vector3(0, 1.0, 0)
	cam.yaw = 0.0
	cam.pitch = -10.0
	cam.distance = 5.2
	cam.make_current()
	_prop_material = FighterModel._material(AtlasLayout.CONCEPT_TINTS)
	overlay = _Overlay.new()
	overlay.owner_scene = self
	add_child(overlay)
	_build_ui()
	reset()


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.05, 0.82)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "BLADE MODE"
	title.add_theme_color_override("font_color", Color("#e0a44a"))
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	var help := Label.new()
	help.text = ("Left mouse: drag a line to cut along it\n"
			+ "Right mouse: drag to turn the camera, wheel to zoom\n"
			+ "Space: slow motion    R: new targets    Esc: menu")
	help.add_theme_color_override("font_color", Color("#dccfb4"))
	box.add_child(help)
	info = Label.new()
	info.add_theme_color_override("font_color", Color("#9fb38a"))
	box.add_child(info)
	var row := HBoxContainer.new()
	box.add_child(row)
	for spec in [["New targets", reset], ["Slow motion", toggle_slow], ["Pixel size", _cycle_pixels],
			["Menu", _to_menu]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(spec[1])
		row.add_child(b)


## Clears everything and puts up fresh targets.
func reset() -> void:
	Engine.time_scale = 1.0
	for d in dummies:
		slicer.holders.erase(d)
		d.queue_free()
	dummies.clear()
	slicer.clear_chunks()
	effects.clear()
	cuts = 0
	var picks := UNIT_POOL.duplicate()
	for i in 3:
		var type_id: String = picks.pop_at(_rng.randi_range(0, picks.size() - 1))
		var s := UnitFactory.make(type_id, i % 2, _rng)
		var f := FighterModel.new()
		f.dummy = true
		f.slicer = slicer
		world.add_child(f)
		f.build(s)
		f.position = Vector3((i - 1) * 1.5, 0, 0)
		f.rotation.y = PI + _rng.randf_range(-0.3, 0.3)
		f.set_stance("idle" if i == 1 else Poses.guard_for(f.weapon_id, f.two_handed_weapon))
		slicer.add_holder(f)
		dummies.append(f)
	_add_props()
	_update_info()


func _add_props() -> void:
	var crate := ShapeKit.hexa(Rect2(-0.4, -0.4, 0.8, 0.8), Rect2(-0.4, -0.4, 0.8, 0.8), 0.0, 0.8, {"all": "crate"})
	_prop([ShapeKit.finish(crate, "cap_wood", "wood", false)], Vector3(-3.0, 0, 0.6), 0.4)
	var crate2 := ShapeKit.hexa(Rect2(-0.3, -0.3, 0.6, 0.6), Rect2(-0.3, -0.3, 0.6, 0.6), 0.0, 0.6, {"all": "crate"})
	_prop([ShapeKit.finish(crate2, "cap_wood", "wood", false)], Vector3(-3.0, 0.8, 0.6), -0.3)
	var barrel := ShapeKit.prism(ShapeKit.ngon(10, 0.32, 0.32), 0.0, 0.95, Vector2.ONE,
			"barrel_side", "barrel_top", "barrel_top")
	_prop([ShapeKit.finish(barrel, "cap_wood", "wood", true, Vector3.ZERO, Vector3.UP)], Vector3(3.0, 0, 0.5), 0.0)
	# A straw training dummy on a post.
	var post := ShapeKit.limb(Vector2(0.05, 0.05), Vector2(0.05, 0.05), 0.0, 1.05,
			{"all": "wood_handle", "top": "wood_end", "bottom": "wood_end"})
	var sack := ShapeKit.prism(ShapeKit.ngon(8, 0.2, 0.17), 0.95, 1.55, Vector2(1.1, 1.1), "sack", "straw", "straw")
	var head := ShapeKit.limb(Vector2(0.12, 0.12), Vector2(0.11, 0.11), 1.55, 1.82, {"all": "sack", "top": "straw"})
	_prop([ShapeKit.finish(post, "cap_wood", "wood", true, Vector3.ZERO, Vector3.UP),
			ShapeKit.finish(sack, "cap_straw", "straw", false),
			ShapeKit.finish(head, "cap_straw", "straw", false)], Vector3(4.3, 0, -0.8), 0.2,
			[[0, 1, Vector3(0, 1.0, 0)], [1, 2, Vector3(0, 1.56, 0)]])


## A prop: frozen in place until something cuts it.
func _prop(parts: Array, pos: Vector3, turn: float, links: Array = []) -> void:
	var chunk := Chunk.new()
	chunk.freeze = true
	slicer.chunk_parent.add_child(chunk)
	chunk.global_position = pos
	chunk.rotation.y = turn
	var made: Array[SlicePiece] = []
	for data: ConvexPiece in parts:
		var p := SlicePiece.new()
		p.tag = "prop"
		p.material_override = _prop_material
		p.set_data(data)
		chunk.add_child(p)
		chunk.add_piece(p)
		made.append(p)
	for l in links:
		SliceLink.join(made[l[0]], l[2], made[l[1]], l[2])
	chunk.update_mass()
	slicer.chunks.append(chunk)
	slicer.add_holder(chunk)


func _on_cut(_piece: SlicePiece, _twin: SlicePiece, _plane: Plane) -> void:
	# Once anything is cut, every prop may fall (a crate may lose what it stands on).
	for c in slicer.chunks:
		if is_instance_valid(c):
			c.freeze = false


func toggle_slow() -> void:
	Engine.time_scale = 0.25 if Engine.time_scale > 0.5 else 1.0


func _cycle_pixels() -> void:
	view.pixel_size = 1 + view.pixel_size % 4


func _to_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _process(delta: float) -> void:
	_clock += delta
	for d in dummies:
		if is_instance_valid(d):
			d.update(_clock, delta)
	if _flash > 0.0:
		_flash -= delta / maxf(Engine.time_scale, 0.01)
	overlay.queue_redraw()


func _update_info() -> void:
	var n := 0
	for h in slicer.holders:
		if is_instance_valid(h):
			n += h.pieces.size()
	info.text = "Cuts: %d    Pieces: %d" % [cuts, n]


func _gui_input(event: InputEvent) -> void:
	if cam.handle_input(event):
		accept_event()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_dragging = true
			_drag_from = mb.position
			_drag_to = mb.position
		elif _dragging:
			_dragging = false
			_drag_to = mb.position
			slice_screen_line(_drag_from, _drag_to)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_drag_to = (event as InputEventMouseMotion).position
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_SPACE:
			toggle_slow()
		KEY_R:
			reset()
		KEY_P:
			_cycle_pixels()
		KEY_ESCAPE:
			_to_menu()


## Cuts along a line drawn on the screen (positions in screen pixels).
func slice_screen_line(a: Vector2, b: Vector2) -> int:
	if a.distance_to(b) < 8.0:
		return 0
	var va := view.to_view(a)
	var vb := view.to_view(b)
	var origin := cam.project_ray_origin(va)
	var da := cam.project_ray_normal(va)
	var db := cam.project_ray_normal(vb)
	var n := da.cross(db)
	if n.length() < 1e-5:
		return 0
	n = n.normalized()
	var made := slicer.cut(Plane(n, n.dot(origin)), [], 1.1)
	if made > 0:
		cuts += 1
	_flash = 0.15
	_update_info()
	return made


class _Overlay extends Control:
	var owner_scene: Control

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s = owner_scene
		if s._dragging:
			draw_line(s._drag_from, s._drag_to, Color(1.0, 0.95, 0.75, 0.9), 2.0)
		elif s._flash > 0.0:
			var dir: Vector2 = (s._drag_to - s._drag_from).normalized()
			draw_line(s._drag_from - dir * 2000.0, s._drag_to + dir * 2000.0,
					Color(1.0, 1.0, 1.0, clampf(s._flash / 0.15, 0.0, 1.0)), 3.0)
