class_name RtsCamera
extends Camera3D
## A strategy-game camera over the battlefield.
##   W A S D or arrow keys  move          Q / E          turn
##   right mouse drag       turn and tilt  middle drag    move
##   mouse wheel            zoom
## follow: a callable returning a point to stay on (a soldier), or null.
## The camera works in real time, so it keeps moving when the battle is paused.

var target := Vector3.ZERO           # point on the ground the camera looks at
var yaw := 0.0                       # degrees around the up axis
var pitch := -32.0                   # degrees, negative looks down
var distance := 30.0
var min_distance := 3.0
var max_distance := 150.0
var limit := 200.0                   # how far from the middle the target may go
var follow: Callable = Callable()
var auto_goal = null                 # Vector3 the auto camera glides to, or null

var _rotating := false
var _panning := false
var _shown_target := Vector3.ZERO
var _shown_distance := 30.0
var _first := true
signal moved_by_hand


func _ready() -> void:
	fov = 55.0
	near = 0.1
	far = 600.0


func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if Input.is_key_pressed(KEY_Q):
		yaw += 70.0 * real_dt
	if Input.is_key_pressed(KEY_E):
		yaw -= 70.0 * real_dt
	if move != Vector2.ZERO:
		_pan(move.normalized() * (6.0 + distance * 0.9) * real_dt)
	if follow.is_valid():
		var p = follow.call()
		if p != null:
			target = Vector3(p.x, 0.0, p.z)
	elif auto_goal != null:
		var g: Vector3 = auto_goal
		target = target.lerp(Vector3(g.x, 0.0, g.z), 1.0 - exp(-0.8 * real_dt))
	target.x = clampf(target.x, -limit, limit)
	target.z = clampf(target.z, -limit, limit)
	if _first:
		_shown_target = target
		_shown_distance = distance
		_first = false
	_shown_target = _shown_target.lerp(target, 1.0 - exp(-6.0 * real_dt))
	_shown_distance = lerpf(_shown_distance, distance, 1.0 - exp(-8.0 * real_dt))
	var look_at_point := _shown_target + Vector3(0, clampf(_shown_distance * 0.03, 0.6, 1.2), 0)
	var dir := Vector3(0, 0, 1).rotated(Vector3.RIGHT, deg_to_rad(pitch)).rotated(Vector3.UP, deg_to_rad(yaw))
	global_position = look_at_point + dir * _shown_distance
	if global_position.y < 0.6:
		global_position.y = 0.6
	look_at(look_at_point, Vector3.UP)


func _pan(by: Vector2) -> void:
	var right := Vector3(cos(deg_to_rad(yaw)), 0, -sin(deg_to_rad(yaw)))
	var back := Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw)))
	target += right * by.x + back * by.y
	_stop_following()


func _stop_following() -> void:
	if follow.is_valid() or auto_goal != null:
		follow = Callable()
		auto_goal = null
		moved_by_hand.emit()


## Call from the scene's input handler. Returns true if the event was used.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_rotating = mb.pressed
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(min_distance, distance * 0.88)
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(max_distance, distance * 1.14)
			return true
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _rotating:
			yaw -= mm.relative.x * 0.3
			pitch = clampf(pitch - mm.relative.y * 0.25, -85.0, -6.0)
			return true
		if _panning:
			_pan(Vector2(-mm.relative.x, -mm.relative.y) * distance * 0.0025)
			return true
	return false


## Where a point on screen (in the 3D view's pixels) meets the ground, or null.
func ground_point(view_pos: Vector2):
	var from := project_ray_origin(view_pos)
	var dir := project_ray_normal(view_pos)
	if absf(dir.y) < 0.0001:
		return null
	var t := -from.y / dir.y
	if t < 0.0:
		return null
	return from + dir * t
