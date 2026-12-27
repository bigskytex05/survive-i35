shader_type spatial;
// Frozen mountain lake. Dark clear ice with white crack lines, drifted snow
// patches and frost toward the shore, blending into the snowfield at the rim.
// With the reflection on, a mirrored camera's image (rendered only while the
// lake is on screen) shows the trees, mountains and sky in the ice, rippled
// slightly by the ice's surface; with it off the ice reflects the sky only.
// UV: lake-local position / radius, so length(UV) = 1 at the shore.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/snow/snow_common.gdshaderinc"

uniform sampler2D reflection_tex : source_color, hint_default_black, filter_linear, repeat_disable;
uniform bool use_reflection = false;
uniform vec4 ice_deep : source_color = vec4(0.12, 0.26, 0.38, 1.0);
uniform vec4 ice_light : source_color = vec4(0.45, 0.64, 0.74, 1.0);

// Distance to the nearest cell edge of a jittered grid: thin crack lines.
float cracks(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash12(i + g), hash12(i + g + 19.7));
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 xz = world_pos.xz;
	float r = length(UV);
	float shore = smoothstep(0.9, 0.96, r + (noise(xz * 0.3) - 0.5) * 0.12 * fx_noise);
	float drift = smoothstep(0.6, 0.64, fbm(xz * 0.06, 3).x) * fx_noise;
	float snow = max(shore, drift * 0.9);
	float crack = (1.0 - smoothstep(0.0, 0.05, cracks(xz * 0.12))) * 0.7
		+ (1.0 - smoothstep(0.0, 0.035, cracks(xz * 0.45 + 3.0))) * 0.35 * fx_detail;
	crack *= fx_noise * (1.0 - snow);
	vec3 ice = mix(ice_deep.rgb, ice_light.rgb, noise(xz * 0.08) * 0.6 * fx_noise + crack * 0.7);
	vec3 snow_c;
	vec2 slope;
	float snow_r;
	float bare;
	snow_surface(xz, snow_c, slope, snow_r, bare);
	vec3 c = mix(ice, snow_c, snow);

	// Surface: polished ice with faint ripples frozen in, cracks as grooves.
	vec3 rip = noised(xz * 0.9);
	vec2 ice_slope = rip.yz * 0.01 * fx_normal;
	vec3 wn = apply_slope(vec3(0.0, 1.0, 0.0), mix(ice_slope, slope, snow));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float ice_amt = 1.0 - snow;
	float rough_ice = mix(0.02, 0.06 + crack * 0.3, fx_noise);
	ROUGHNESS = mix(0.4, mix(snow_r, rough_ice, ice_amt), fx_rough);
	vec3 v = normalize(world_pos - CAMERA_POSITION_WORLD);
	float fres = 0.04 + 0.96 * pow(1.0 - clamp(dot(-v, wn), 0.0, 1.0), 5.0);
	if (use_reflection) {
		vec2 suv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + wn.xz * 0.04;
		// Cooled a touch: clear ice tints what it reflects.
		vec3 refl = texture(reflection_tex, suv).rgb * vec3(0.85, 0.95, 1.05);
		// The mirror image carries the reflection; keep the sky's from doubling it.
		SPECULAR = mix(0.35, 0.05, ice_amt);
		// Stronger than Fresnel alone would give from this high camera: the
		// chase view looks down steeply, and the point is to read as a mirror.
		EMISSION = refl * mix(0.5, 0.95, fres) * ice_amt;
		ALBEDO = c * mix(1.0, 0.4, ice_amt);
	} else {
		SPECULAR = mix(0.35, 0.9, ice_amt);
		ALBEDO = c;
		EMISSION = vec3(0.0);
	}
	EMISSION += snow_glow(world_pos, wn, CAMERA_POSITION_WORLD) * snow;
}
