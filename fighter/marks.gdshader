shader_type spatial;
// Wound and damage marks on a close-up fighter (stage 2 of the target model):
// small flat squares laid on a solid's face, a few millimetres above it,
// each showing one 16x16 picture from art/textures/wounds.png, the small
// atlas (see tools/make_wounds.py and InjuryRecord). See-through pixels are
// cut away, so only the wound itself shows.
render_mode diffuse_lambert, specular_disabled, cull_back;

uniform sampler2D wounds_tex : source_color, filter_nearest_mipmap, repeat_disable;

void fragment() {
	vec4 c = texture(wounds_tex, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
}
