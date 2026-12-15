class_name RetroView
extends SubViewportContainer
## Shows the 3D world at a low resolution with big square pixels and fewer
## colours, like Quake in 1996. pixel_size 3 means every game pixel is 3x3
## screen pixels. The size comes from the Options (GameSettings): one for
## close-up scenes, one for the battlefield (set kind = "field").

const POSTER := preload("res://arena/retro_post.gdshader")

var viewport: SubViewport
var pixel_size := 3:
	set(v):
		pixel_size = clampi(v, GameSettings.PIXEL_MIN, GameSettings.PIXEL_MAX)
		stretch_shrink = pixel_size
## "close" (menu, arena, Armoury, blade mode) or "field" (battlefields).
var kind := "close":
	set(v):
		kind = v
		pixel_size = GameSettings.pixel_size(kind)


func _init() -> void:
	stretch = true
	pixel_size = GameSettings.pixel_size(kind)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = POSTER
	material = mat
	viewport = SubViewport.new()
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.handle_input_locally = false
	viewport.physics_object_picking = false
	add_child(viewport)


## The P key and the Pixels buttons: the next pixel size (1, 2, ... 6, 1, ...),
## remembered in the Options.
func cycle_pixels() -> void:
	pixel_size = 1 + pixel_size % GameSettings.PIXEL_MAX
	GameSettings.set_pixel_size(kind, pixel_size)


## Turns a mouse position on screen into a position inside the low-res view.
func to_view(screen_pos: Vector2) -> Vector2:
	return (screen_pos - global_position) / float(stretch_shrink)
