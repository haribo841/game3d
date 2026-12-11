shader_type spatial;
// Draws fighters, weapons and props from one texture sheet (atlas).
// fighter_mask.png says which colour group each pixel belongs to, and each
// fighter gets its own tints, so one sheet gives many different soldiers.
render_mode diffuse_lambert, specular_disabled, cull_back;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D mask_tex : filter_nearest, repeat_disable;
uniform vec3 tint_skin : source_color = vec3(1.0);
uniform vec3 tint_hair : source_color = vec3(1.0);
uniform vec3 tint_cloth : source_color = vec3(1.0);
uniform vec3 tint_cloth2 : source_color = vec3(1.0);
uniform vec3 tint_leather : source_color = vec3(1.0);
uniform vec3 tint_metal : source_color = vec3(1.0);
uniform vec3 tint_wood : source_color = vec3(1.0);
uniform vec3 flash_color : source_color = vec3(1.0, 0.15, 0.08);
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	int g = int(texture(mask_tex, UV).r * 255.0 / 32.0 + 0.5);
	vec3 t = vec3(1.0);
	if (g == 1) { t = tint_skin; }
	else if (g == 2) { t = tint_hair; }
	else if (g == 3) { t = tint_cloth; }
	else if (g == 4) { t = tint_cloth2; }
	else if (g == 5) { t = tint_leather; }
	else if (g == 6) { t = tint_metal; }
	else if (g == 7) { t = tint_wood; }
	ALBEDO = mix(c * t, flash_color, flash);
	ROUGHNESS = 1.0;
}
