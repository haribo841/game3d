class_name OrbitCamera
extends Camera3D
## A camera that circles around a point. Drag with the right mouse button to
## turn it, use the mouse wheel to zoom. When nobody touches it, it slowly
## turns by itself (auto_turn), unless that is switched off in the Options.

var target := Vector3(0, 1.0, 0)
var yaw := 30.0              # degrees around the up axis
var pitch := -14.0           # degrees, negative looks down
var distance := 4.5
var auto_turn := 0.0         # degrees per second when nobody is dragging (x the Options' turn speed)
var min_distance := 1.5
var max_distance := 14.0

var _dragging := false
var _idle := 0.0             # seconds since the user last touched the camera
var _shown_target := Vector3.ZERO
var _first := true


func _ready() -> void:
	fov = 62.0
	near = 0.05
	far = 120.0


func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	_idle += real_dt
	if not _dragging and _idle > 3.0:
		yaw += auto_turn * GameSettings.turn_factor() * real_dt
	if _first:
		_shown_target = target
		_first = false
	_shown_target = _shown_target.lerp(target, 1.0 - exp(-4.0 * real_dt))
	var dir := Vector3(0, 0, 1).rotated(Vector3.RIGHT, deg_to_rad(pitch)).rotated(Vector3.UP, deg_to_rad(yaw))
	global_position = _shown_target + dir * distance
	look_at(_shown_target, Vector3.UP)


## Call from the scene's input handler. Returns true if the event was used.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			_idle = 0.0
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(min_distance, distance * 0.9)
			_idle = 0.0
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(max_distance, distance * 1.1)
			_idle = 0.0
			return true
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * 0.3
		pitch = clampf(pitch - mm.relative.y * 0.25, -70.0, 10.0)
		_idle = 0.0
		return true
	return false
