shader_type spatial;
// Debris that has come to rest, from many fighters, drawn as a few big
// meshes (SliceWorld.bake_chunk). Each vertex carries in UV2.x the row of
// tint_tex holding its fighter's colours (the same seven tints as
// fighter.gdshader), so one material draws everyone's debris.
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

#include "res://fighter/atlas.gdshaderinc"

uniform sampler2D tint_tex : source_color, filter_nearest, repeat_disable;

varying flat int v_row;

void vertex() {
	v_row = int(UV2.x + 0.5);
}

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
	if (g >= 1 && g <= 7) {
		t = texelFetch(tint_tex, ivec2(g - 1, v_row), 0).rgb;
	}
	ALBEDO = c * mix(vec3(1.0), t, tint_k);
	ROUGHNESS = rough;
	METALLIC = metal;
}
