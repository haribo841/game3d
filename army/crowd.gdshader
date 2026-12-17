shader_type spatial;
// Draws every far-away soldier of an army with one shared mesh (see
// army/crowd_mesh.gd and army/crowd_renderer.gd).
//
// Each soldier is one instance of a MultiMesh. INSTANCE_CUSTOM.x and .y give
// his row number (row = x * 256 + y). Everything else comes from two textures:
//   look_tex  one row per soldier: the atlas tile for every side of every body
//             part (from his armour) and his colours. Never changes.
//   pose_tex  4 texels per soldier, written four times a second:
//             0: position before and after this step (x, z, x, z)
//             1: facing before and after, build (bulk), height
//             2: speed, swing start time, fall start time, fall direction
//             3: lost parts (bits), sit-down start time, drawn in detail
//                (+ 2 x wounded parts, bits), walk phase
// The shader moves everyone smoothly between steps (alpha), swings arms and
// legs, and lets soldiers fall, so the CPU barely has to do anything per frame.
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

#include "res://fighter/atlas.gdshaderinc"

uniform sampler2D look_tex : filter_nearest, repeat_disable;
uniform sampler2D pose_tex : filter_nearest, repeat_disable;
uniform vec2 atlas_size = vec2(1024.0, 512.0);
uniform float clock = 0.0;           // battle time being shown
uniform float alpha = 0.0;           // how far between the two steps (0..1)
uniform bool use_pose = true;        // false: a severed limb lying still (instance transform)
uniform bool is_weapon = false;      // metal parts use the weapon's own metal colour
uniform bool thrust = false;         // spear holders push the arm forward instead of swinging it
uniform vec3 pivot_arm_r = vec3(0.24, 1.38, 0.0);
uniform vec3 pivot_arm_l = vec3(-0.24, 1.38, 0.0);
uniform vec3 arm_axis = vec3(1.0, 0.0, 0.0);
uniform vec3 pivot_leg_r = vec3(0.09, 0.88, 0.0);
uniform vec3 pivot_leg_l = vec3(-0.09, 0.88, 0.0);
uniform vec3 pivot_cloak = vec3(0.0, 1.1, 0.13);
uniform bool wound_marks = false;    // LOD1 bodies: wounded parts show blood
uniform vec3 blood_color : source_color = vec3(0.42, 0.03, 0.02);

varying flat int v_row;
varying flat vec4 v_rect;
varying vec2 v_local;
varying flat float v_wound;

mat3 axis_rot(vec3 a, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	float t = 1.0 - c;
	return mat3(
		vec3(t * a.x * a.x + c, t * a.x * a.y + s * a.z, t * a.x * a.z - s * a.y),
		vec3(t * a.x * a.y - s * a.z, t * a.y * a.y + c, t * a.y * a.z + s * a.x),
		vec3(t * a.x * a.z + s * a.y, t * a.y * a.z - s * a.x, t * a.z * a.z + c));
}

// The weapon arm during a blow, t seconds after the swing started. The blow
// lands at 0.3 s.
float swing(float t) {
	if (t < 0.0 || t > 0.9) {
		return 0.0;
	}
	float up = thrust ? -0.55 : 1.3;
	float down = thrust ? 1.0 : -0.95;
	if (t < 0.3) {
		return up * smoothstep(0.0, 0.3, t);
	}
	if (t < 0.42) {
		return mix(up, down, (t - 0.3) / 0.12);
	}
	return down * (1.0 - smoothstep(0.42, 0.9, t));
}

void vertex() {
	int row = int(INSTANCE_CUSTOM.x + 0.5) * 256 + int(INSTANCE_CUSTOM.y + 0.5);
	v_row = row;
	v_wound = 0.0;
	if (use_pose) {
		ivec2 base = ivec2((row % 64) * 4, row / 64);
		vec4 p0 = texelFetch(pose_tex, base, 0);
		vec4 p1 = texelFetch(pose_tex, base + ivec2(1, 0), 0);
		vec4 p2 = texelFetch(pose_tex, base + ivec2(2, 0), 0);
		vec4 p3 = texelFetch(pose_tex, base + ivec2(3, 0), 0);
		int bit = int(UV2.x + 0.5);
		int grp = int(UV2.y + 0.5);
		int lost = int(p3.x + 0.5);
		int flags = int(p3.z + 0.5);
		v_wound = float(((flags >> 1) >> bit) & 1);
		if (((lost >> bit) & 1) == 1 || (flags & 1) == 1) {
			VERTEX = vec3(0.0, -50.0, 0.0);
		} else {
			vec3 v = VERTEX;
			vec3 n = NORMAL;
			float lie = p2.z >= 0.0 ? smoothstep(p2.z, p2.z + 0.55, clock) : 0.0;
			float sit = p3.y >= 0.0 ? smoothstep(p3.y, p3.y + 0.4, clock) * (1.0 - lie) : 0.0;
			float walk = clamp(p2.x / 1.3, 0.0, 1.0) * (1.0 - lie) * (1.0 - sit);
			float legs = sin(clock * 7.0 + p3.w) * 0.55 * walk;
			float arm = swing(clock - p2.y) * (1.0 - lie);
			if (grp == 1) {
				if (thrust) {
					v.z -= arm * 0.42;
					v.y += arm * 0.05;
				} else {
					mat3 r = axis_rot(arm_axis, arm);
					v = pivot_arm_r + r * (v - pivot_arm_r);
					n = r * n;
				}
			} else if (grp == 2) {
				mat3 r = axis_rot(arm_axis, -legs * 0.6);
				v = pivot_arm_l + r * (v - pivot_arm_l);
				n = r * n;
			} else if (grp == 3 || grp == 4) {
				float a = mix(grp == 3 ? -legs : legs, 1.45, sit);
				vec3 pv = grp == 3 ? pivot_leg_r : pivot_leg_l;
				mat3 r = axis_rot(vec3(1.0, 0.0, 0.0), a);
				v = pv + r * (v - pv);
				n = r * n;
			} else if (grp == 5) {
				// A cloak's lower panel: swings back out of the striding legs'
				// way, drapes behind a sitting soldier. On a lying one it folds
				// away (the body's own texture shows the cloak on his back):
				// a stiff panel over a body in guard looks like a board.
				float back = 0.8 * abs(legs) + 0.1 * walk + 0.9 * sit;
				vec3 d = v - pivot_cloak;
				d.yz *= mix(1.0, 0.4, sit) * (1.0 - lie);
				mat3 r = axis_rot(vec3(1.0, 0.0, 0.0), -back);
				v = pivot_cloak + r * d;
				n = r * n;
			}
			// Sitting on the ground (legs gone or broken).
			v += vec3(0.0, -0.74, 0.18) * sit;
			// Falling over, around the feet, backwards (+1) or on the face (-1).
			mat3 rl = axis_rot(vec3(1.0, 0.0, 0.0), lie * 1.5 * p2.w);
			v = rl * v + vec3(0.0, 0.13 * lie, 0.0);
			n = rl * n;
			v *= vec3(p1.z, p1.w, p1.z);
			float d = mod(p1.y - p1.x + PI, TAU) - PI;
			float yaw = p1.x + d * alpha;
			mat3 ry = mat3(vec3(cos(yaw), 0.0, -sin(yaw)), vec3(0.0, 1.0, 0.0), vec3(sin(yaw), 0.0, cos(yaw)));
			vec2 xz = mix(p0.xy, p0.zw, alpha);
			VERTEX = ry * v + vec3(xz.x, 0.0, xz.y);
			NORMAL = ry * n;
		}
	}
	if (UV.x >= 1.0) {
		int slot = int(UV.x) - 1;
		v_rect = texelFetch(look_tex, ivec2(slot, row), 0);
		v_local = vec2(fract(UV.x), UV.y);
	} else {
		v_rect = vec4(0.0, 0.0, atlas_size);
		v_local = UV;
	}
}

void fragment() {
	vec2 uv = (v_rect.xy + v_local * v_rect.zw) / atlas_size;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec3 c;
	int g;
	float rough;
	float metal;
	float tint_k;
	atlas_read(uv, dx, dy, c, g, rough, metal, tint_k);
	vec3 t = vec3(1.0);
	if (g > 0) {
		int texel = 59 + g;
		if (is_weapon && g == 6) {
			texel = 67;
		}
		t = texelFetch(look_tex, ivec2(texel, v_row), 0).rgb;
	}
	ALBEDO = c * mix(vec3(1.0), t, tint_k);
	if (wound_marks && v_wound > 0.5) {
		// Blotches of blood in big pixels (8 atlas pixels), the same on every frame.
		vec2 cell = floor(uv * atlas_size / 8.0);
		float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		if (h < 0.26) {
			ALBEDO = mix(ALBEDO, blood_color, 0.8);
			rough = 0.35;
			metal = 0.0;
		}
	}
	ROUGHNESS = rough;
	METALLIC = metal;
}
