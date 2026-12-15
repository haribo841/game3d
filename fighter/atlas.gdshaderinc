// How fighters, the crowd and resting debris read their textures (stage 3 of
// the target model, docs/TEXTURES.md). Included by fighter.gdshader,
// army/crowd.gdshader and slicing/baked.gdshader.
//
//   albedo_tex  1024 x 512 colours (art/textures/fighter_albedo.png)
//   mask_tex    1024 x 512 material mask: R colour group (index x 32),
//               G roughness, B metallic, A tint strength. Its smaller copies
//               (mip levels) keep the group most pixels have, never a mix
//               (AtlasTextures.mask()).
//   small_tex   256 x 256: cut-through faces and wound marks
//               (art/textures/wounds.png). A cut face's alpha is its colour
//               group: 255 - index x 8.
//
// Texture coordinates from -2 to -1 point at the small atlas (cut faces,
// see ShapeKit.tile_uv); everything else at the big one.
//
// Further away the GPU reads smaller copies: 1024 x 512, 512 x 256,
// 256 x 128, 128 x 64. mip_floor makes sure LOD n never reads a copy
// bigger than level n (LOD1 512 x 256, LOD2 256 x 128, LOD3 128 x 64).
// Nothing reads a copy smaller than 128 x 64 (MIP_LAST): there a pixel would
// cover 16 x 16 of the full atlas, more than a field's margin, and fields
// would start to mix.

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D mask_tex : filter_nearest_mipmap, repeat_disable;
uniform sampler2D small_tex : source_color, filter_nearest_mipmap, repeat_disable;
const float MIP_LAST = 3.0;
uniform float mip_floor = 0.0;
uniform float metal_amount = 0.3;    // how much of the metallic channel is used
uniform bool show_mips = false;      // test pictures: colour each mip level (0 grey, 1 green, 2 yellow, 3 red...)

// The mip level for these texture coordinates: from how many texels one
// screen pixel covers, never below mip_floor nor past MIP_LAST, rounded to a
// whole level (so a group is never mixed with the next level's).
float atlas_level(vec2 dx, vec2 dy, vec2 size) {
	dx *= size;
	dy *= size;
	float rho = max(dot(dx, dx), dot(dy, dy));
	float lod = 0.5 * log2(max(rho, 1e-8));
	return min(floor(max(lod, mip_floor) + 0.5), MIP_LAST);
}

// Reads one point: colour, colour group, roughness, metallic, tint strength.
// dx, dy: how uv changes to the next pixel (dFdx, dFdy), worked out by the
// caller outside any branch.
void atlas_read(vec2 uv, vec2 dx, vec2 dy, out vec3 col, out int grp, out float rough, out float metal,
		out float tint_k) {
	float lv;
	if (uv.x < -0.5) {
		vec2 suv = uv + vec2(2.0, 0.0);
		lv = atlas_level(dx, dy, vec2(textureSize(small_tex, 0)));
		vec4 s = textureLod(small_tex, suv, lv);
		col = s.rgb;
		grp = int((1.0 - s.a) * 255.0 / 8.0 + 0.5);
		rough = grp == 6 ? 0.55 : 0.45;
		metal = grp == 6 ? 1.0 : 0.0;
		tint_k = grp == 0 ? 0.0 : 1.0;
	} else {
		lv = atlas_level(dx, dy, vec2(textureSize(albedo_tex, 0)));
		col = textureLod(albedo_tex, uv, lv).rgb;
		vec4 m = textureLod(mask_tex, uv, lv);
		grp = int(m.r * 255.0 / 32.0 + 0.5);
		rough = m.g;
		metal = m.b;
		tint_k = m.a;
	}
	metal *= metal_amount;
	if (show_mips) {
		vec3 lc[5] = vec3[5](vec3(0.85), vec3(0.2, 0.85, 0.25), vec3(0.95, 0.85, 0.15), vec3(0.95, 0.25, 0.15),
				vec3(0.6, 0.2, 0.9));
		col = mix(col, lc[int(min(lv, 4.0))], 0.75);
		grp = 0;
		tint_k = 0.0;
	}
}
