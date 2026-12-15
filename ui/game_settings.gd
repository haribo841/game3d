class_name GameSettings
extends RefCounted
## The player's options (the Options screen in the menu), saved between runs
## in user://settings.cfg (on Windows %APPDATA%\Game3D\settings.cfg).
##
##   pixel_close   pixel size in the menu, the arena, the Armoury and blade mode
##                 (3 = every game pixel is 3x3 screen pixels)
##   pixel_field   pixel size on the battlefield (quick battle and campaign)
##   fullscreen    full screen or a window
##   resolution    window size, or what full screen is drawn at and then
##                 stretched to the monitor. (0, 0) = the monitor's own size
##                 (in a window: a maximised window).
##   auto_turn     the camera slowly turns around the fighters by itself
##   turn_speed    how fast it turns (1 = normal)

const SAVE_PATH := "user://settings.cfg"
const PIXEL_MIN := 1
const PIXEL_MAX := 6
const TURN_MIN := 0.25
const TURN_MAX := 3.0
const NATIVE := Vector2i.ZERO
## Resolutions the list offers (only those that fit on the monitor are shown).
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
		Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const DEFAULTS := {
	"pixel_close": 3,
	"pixel_field": 2,
	"fullscreen": false,
	"resolution": Vector2i(1280, 720),
	"auto_turn": true,
	"turn_speed": 1.0,
}

## Path of the save file (the tests point it somewhere else).
static var save_path := SAVE_PATH
static var _values := {}
static var _loaded := false


static func value(key: String) -> Variant:
	if not _loaded:
		load_all()
	return _values.get(key, DEFAULTS[key])


## Changes one option and saves.
static func set_value(key: String, v: Variant) -> void:
	if not _loaded:
		load_all()
	_values[key] = _clean(key, v)
	save_all()


static func load_all() -> void:
	_loaded = true
	_values = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(save_path) != OK:
		return
	for key in DEFAULTS:
		if cf.has_section_key("options", key):
			_values[key] = _clean(key, cf.get_value("options", key))


static func save_all() -> void:
	var cf := ConfigFile.new()
	for key in DEFAULTS:
		cf.set_value("options", key, _values.get(key, DEFAULTS[key]))
	cf.save(save_path)


## Back to the defaults (and saved).
static func reset() -> void:
	_loaded = true
	_values = DEFAULTS.duplicate()
	save_all()


## Forgets what was loaded, so the next read loads the file again (tests).
## (Not called reload(): that name is the script's own reload, which would
## also put save_path back.)
static func forget_loaded() -> void:
	_loaded = false
	_values = {}


## Makes a value safe: right type, inside its range.
static func _clean(key: String, v: Variant) -> Variant:
	var d = DEFAULTS[key]
	match key:
		"pixel_close", "pixel_field":
			if not (v is int or v is float):
				return d
			return clampi(int(v), PIXEL_MIN, PIXEL_MAX)
		"fullscreen", "auto_turn":
			return v if v is bool else d
		"turn_speed":
			if not (v is int or v is float):
				return d
			return clampf(float(v), TURN_MIN, TURN_MAX)
		"resolution":
			if not v is Vector2i:
				return d
			if v == NATIVE:
				return v
			return Vector2i(clampi(v.x, 640, 7680), clampi(v.y, 360, 4320))
	return d


# ============================================================ the look

## Pixel size for a kind of scene: "close" (menu, arena, Armoury, blade mode)
## or "field" (the battlefield).
static func pixel_size(kind: String) -> int:
	return int(value("pixel_field" if kind == "field" else "pixel_close"))


static func set_pixel_size(kind: String, size: int) -> void:
	set_value("pixel_field" if kind == "field" else "pixel_close", size)


## How fast turning cameras turn by themselves (0 = they don't).
static func turn_factor() -> float:
	if not bool(value("auto_turn")):
		return 0.0
	return float(value("turn_speed"))


# ============================================================ the window

## Resolutions to offer on this monitor: NATIVE first, then the ones that
## fit, smallest first, and the saved one even if it doesn't fit.
static func resolutions_for(screen: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [NATIVE]
	for r in RESOLUTIONS:
		if screen.x <= 0 or (r.x <= screen.x and r.y <= screen.y):
			out.append(r)
	var saved: Vector2i = value("resolution")
	if not saved in out:
		out.append(saved)
	return out


## "1920 x 1080", or "Monitor (2560 x 1440)" for NATIVE.
static func resolution_text(r: Vector2i, screen: Vector2i) -> String:
	if r == NATIVE:
		return "Monitor (%d x %d)" % [screen.x, screen.y]
	return "%d x %d" % [r.x, r.y]


## Puts the window in the saved mode and size. Does nothing without a real
## display (the headless tests).
static func apply_window(w: Window) -> void:
	if w == null or DisplayServer.get_name() == "headless":
		return
	var screen := DisplayServer.screen_get_size(w.current_screen)
	var res: Vector2i = value("resolution")
	if bool(value("fullscreen")):
		w.mode = Window.MODE_FULLSCREEN
		if res == NATIVE or res == screen or screen == Vector2i.ZERO:
			w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		else:
			# Draw everything at the chosen size, then stretch it to the monitor.
			w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
			w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
			w.content_scale_size = res
	else:
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		if res == NATIVE:
			# A window as big as the monitor: a maximised window.
			w.mode = Window.MODE_MAXIMIZED
			return
		if w.mode != Window.MODE_WINDOWED:
			w.mode = Window.MODE_WINDOWED
		var usable := DisplayServer.screen_get_usable_rect(w.current_screen).size
		if usable == Vector2i.ZERO:
			usable = screen
		var size := res
		if usable.x > 0 and usable.y > 0:
			size = Vector2i(mini(size.x, usable.x), mini(size.y, usable.y))
		w.size = size
		w.move_to_center()


## Switches between a window and full screen (F11 / Alt+Enter), and saves it.
static func toggle_fullscreen(w: Window) -> void:
	set_value("fullscreen", not bool(value("fullscreen")))
	apply_window(w)
