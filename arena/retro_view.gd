class_name RetroView
extends SubViewportContainer
## Shows the 3D world at a low resolution with big square pixels and fewer
## colours, like Quake in 1996. pixel_size 3 means every game pixel is 3x3
## screen pixels.

const POSTER := preload("res://arena/retro_post.gdshader")

var viewport: SubViewport
var pixel_size := 3:
	set(v):
		pixel_size = clampi(v, 1, 6)
		stretch_shrink = pixel_size


func _init() -> void:
	stretch = true
	stretch_shrink = pixel_size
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


## Turns a mouse position on screen into a position inside the low-res view.
func to_view(screen_pos: Vector2) -> Vector2:
	return (screen_pos - global_position) / float(stretch_shrink)
