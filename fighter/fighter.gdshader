shader_type spatial;
// Draws fighters, weapons and props from one texture sheet (atlas).
// The mask says which colour group each pixel belongs to (and how rough,
// how metallic and how strongly tinted it is), and each fighter gets its
// own tints, so one sheet gives many different soldiers. See atlas.gdshaderinc.
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

#include "res://fighter/atlas.gdshaderinc"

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
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec3 c;
	int g;
	float rough;
	float metal;
	float tint_k;
	atlas_read(UV, dx, dy, c, g, rough, metal, tint_k);
	vec3 t = vec3(1.0);
	if (g == 1) { t = tint_skin; }
	else if (g == 2) { t = tint_hair; }
	else if (g == 3) { t = tint_cloth; }
	else if (g == 4) { t = tint_cloth2; }
	else if (g == 5) { t = tint_leather; }
	else if (g == 6) { t = tint_metal; }
	else if (g == 7) { t = tint_wood; }
	t = mix(vec3(1.0), t, tint_k);
	ALBEDO = mix(c * t, flash_color, flash);
	ROUGHNESS = rough;
	METALLIC = metal;
}
