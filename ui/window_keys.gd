extends Node
## Loaded in every scene (see Autoload in the project settings):
## puts the window in the size and mode saved in the Options (GameSettings),
## and F11 or Alt+Enter switches between a window and full screen.


func _ready() -> void:
	GameSettings.apply_window.call_deferred(get_window())


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_F11 or (k.keycode == KEY_ENTER and k.alt_pressed):
		GameSettings.toggle_fullscreen(get_window())
		get_viewport().set_input_as_handled()
