class_name AtlasTextures
extends RefCounted
## The three textures every soldier is drawn with (stage 3 of the target
## model, docs/TEXTURES.md), loaded once and shared by every material:
##   albedo()  1024 x 512 colours, art/textures/fighter_albedo.png
##   mask()    1024 x 512 material mask (colour group, roughness, metallic,
##             tint strength), art/textures/fighter_mask.png
##   small()   256 x 256 cut faces and wound marks, art/textures/wounds.png
## All three carry their smaller copies (mip levels) down to 1 x 1, which the
## GPU reads for fighters further away. The colours and the small atlas get
## theirs from Godot's import (averages). The mask brings its own
## (fighter_mask_mips.png, made by tools/make_textures.py), because an average
## of "skin" and "metal" would be a third, wrong group: each of its smaller
## pixels keeps the group that most of the pixels it covers have.

const ALBEDO := preload("res://art/textures/fighter_albedo.png")
const SMALL := preload("res://art/textures/wounds.png")
const MASK_PATH := "res://art/textures/fighter_mask.png"
const MASK_MIPS_PATH := "res://art/textures/fighter_mask_mips.png"

static var _mask: ImageTexture = null


static func albedo() -> Texture2D:
	return ALBEDO


static func small() -> Texture2D:
	return SMALL


static func mask() -> Texture2D:
	if _mask == null:
		_mask = ImageTexture.create_from_image(mask_image())
	return _mask


## The mask with all its levels: the full one from fighter_mask.png, the
## smaller ones cut out of fighter_mask_mips.png (stacked from the top:
## 512 x 256, then 256 x 128, ... 1 x 1).
static func mask_image() -> Image:
	var top: Image = load(MASK_PATH)
	var rest: Image = load(MASK_MIPS_PATH)
	if top.get_format() != Image.FORMAT_RGBA8:
		top.convert(Image.FORMAT_RGBA8)
	if rest.get_format() != Image.FORMAT_RGBA8:
		rest.convert(Image.FORMAT_RGBA8)
	var data := top.get_data()
	var w := top.get_width()
	var h := top.get_height()
	var y := 0
	while w > 1 or h > 1:
		w = maxi(w / 2, 1)
		h = maxi(h / 2, 1)
		data.append_array(rest.get_region(Rect2i(0, y, w, h)).get_data())
		y += h
	return Image.create_from_data(top.get_width(), top.get_height(), true, Image.FORMAT_RGBA8, data)


## Puts the three textures on a material that uses fighter/atlas.gdshaderinc.
## level: the level of detail it draws (0..3); it never reads a bigger copy
## than that level's (see mip_floor in the shader).
static func apply(m: ShaderMaterial, level := 0) -> void:
	m.set_shader_parameter("albedo_tex", albedo())
	m.set_shader_parameter("mask_tex", mask())
	m.set_shader_parameter("small_tex", small())
	m.set_shader_parameter("mip_floor", float(level))


## Video memory the three textures take, in bytes: {"base": full size only,
## "with_mips": with all the smaller copies}. RGBA8 = 4 bytes a pixel.
static func memory_bytes() -> Dictionary:
	var base := 0
	var full := 0
	for t: Texture2D in [albedo(), mask(), small()]:
		var w := t.get_width()
		var h := t.get_height()
		base += w * h * 4
		while true:
			full += w * h * 4
			if w == 1 and h == 1:
				break
			w = maxi(w / 2, 1)
			h = maxi(h / 2, 1)
	return {"base": base, "with_mips": full}
