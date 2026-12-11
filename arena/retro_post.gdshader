shader_type canvas_item;
// Fewer colours, with a tiny ordered dither, for the 90s software-renderer look.

uniform float levels = 28.0;
uniform float dither = 0.6;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	ivec2 p = ivec2(FRAGCOORD.xy / 2.0) % 2;
	float d = (float(p.x) * 2.0 + float(p.y) * 3.0) / 4.0 - 0.6;
	c.rgb = floor(c.rgb * levels + 0.5 + d * dither) / levels;
	COLOR = vec4(c.rgb, 1.0);
}
