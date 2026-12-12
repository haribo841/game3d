shader_type spatial;
// The battlefield floor: grass, with patches of trampled earth. There is more
// earth in the middle of the field, where the armies meet. Hard pixel edges
// between the two, in the Quake style.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grass_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D blend_tex : filter_linear, repeat_enable;
uniform float tile = 0.5;            // texture repeats per metre
uniform float battle_half_depth = 26.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * tile;
	// One blend texel per metre; the map is 256 m across, so it hardly repeats.
	float n = texture(blend_tex, wpos.xz / 256.0).r;
	float middle = 1.0 - smoothstep(battle_half_depth * 0.6, battle_half_depth * 1.5, abs(wpos.z));
	// Snap the edge to the texture's own pixels so it stays blocky.
	vec2 px = floor(uv * 64.0) / 64.0 / tile;
	float edge_noise = fract(sin(dot(px, vec2(12.9898, 78.233))) * 43758.5453) * 0.05;
	float b = step(0.62, n + middle * 0.2 + edge_noise);
	vec3 c = mix(texture(grass_tex, uv).rgb, texture(dirt_tex, uv).rgb, b);
	// Gentle light and dark patches, so the tiles don't show.
	float shade = 0.86 + 0.28 * texture(blend_tex, wpos.xz / 61.0 + vec2(0.31, 0.77)).r;
	ALBEDO = c * shade;
	ROUGHNESS = 1.0;
}
