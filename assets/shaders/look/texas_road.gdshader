shader_type spatial;
// Sun-baked interstate asphalt. UV.x is d (meters right of the median), UV.y
// is s (meters along the chunk; chunks are whole multiples of the 12 m dash
// period). TANGENT points toward +d.
//
// Painted lines are drawn here with anti-aliased edges (crisp up close, no
// shimmer far away). The asphalt has aggregate grain, polished wheel paths
// and a darker oil stripe down each lane, black tar-snake crack sealant,
// repair patches, lighter shoulders with rumble strips, and a gravel verge.
// Roughness separates polished tracks, tar, paint and raw asphalt, so the low
// sun glints along the road.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/snow/snow_common.gdshaderinc"

uniform vec3 asphalt : source_color = vec3(0.24, 0.235, 0.23);
uniform vec3 asphalt_old : source_color = vec3(0.36, 0.35, 0.33);
uniform vec3 shoulder : source_color = vec3(0.42, 0.4, 0.37);
uniform vec3 gravel : source_color = vec3(0.62, 0.56, 0.47);
uniform vec3 paint_white : source_color = vec3(0.92, 0.91, 0.87);
uniform vec3 paint_yellow : source_color = vec3(0.95, 0.72, 0.18);

const float MEDIAN = 0.42;
const float LANE0_EDGE = 2.0;
const float LANE_W = 3.7;
const float LANES = 3.0;
const float SHOULDER_W = 3.0;
const float GRAVEL_W = 0.9;
const float LINE_W = 0.16;

varying vec3 world_pos;
varying vec3 world_right;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_right = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
}

// Anti-aliased band: 1 where |x - c| < half_w.
float band(float x, float c, float half_w) {
	float fw = max(fwidth(x), 1e-4);
	return clamp((half_w - abs(x - c)) / fw + 0.5, 0.0, 1.0);
}

void fragment() {
	float d = UV.x;
	float s = UV.y;
	float ad = abs(d);
	float lanes_out = LANE0_EDGE + LANE_W * LANES;
	float sh_out = lanes_out + SHOULDER_W;
	vec2 p = world_pos.xz;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(20.0, 70.0, dist);

	float on_lanes = band(ad, (LANE0_EDGE + lanes_out) * 0.5, (lanes_out - LANE0_EDGE) * 0.5);
	float on_gravel = smoothstep(sh_out - 0.05, sh_out + 0.05, ad);

	// --- Asphalt -----------------------------------------------------------------
	vec3 big = fbm(p * 0.02, 3);
	vec3 c = mix(asphalt, asphalt_old, smoothstep(0.35, 0.75, big.x) * 0.55 * fx_noise);
	c = mix(shoulder, c, on_lanes);
	// Wheel paths: two polished, slightly lighter bands per lane, oil down the middle.
	float lane_f = (ad - LANE0_EDGE) / LANE_W;
	float in_lane = fract(lane_f) - 0.5;   // -0.5 .. 0.5 across the lane
	float across = in_lane * LANE_W;
	float tracks = max(1.0 - smoothstep(0.25, 0.55, abs(across - 0.85)), 1.0 - smoothstep(0.25, 0.55, abs(across + 0.85)));
	float oil = 1.0 - smoothstep(0.15, 0.5, abs(across));
	tracks *= on_lanes * fx_noise;
	oil *= on_lanes * fx_noise * (0.6 + 0.4 * noise(vec2(s * 0.08, d)));
	c = mix(c, c * 1.12 + 0.015, tracks * 0.6);
	c = mix(c, c * 0.72, oil * 0.55);
	// Repair patches: darker rectangles of newer asphalt.
	vec2 cell = floor(vec2(d / 3.7, (world_pos.x + world_pos.z) / 9.0));
	float patch_on = step(0.96, hash12(cell + 17.0)) * on_lanes * fx_noise;
	c = mix(c, c * 0.86, patch_on);
	// Tar snakes: thin, glossy black crack sealant meandering across the lanes.
	float crack_n = fbm(p * 0.16 + 2.0, 3).x;
	float crack_w = max(fwidth(crack_n), 1e-4);
	float tar = clamp((0.0035 - abs(crack_n - 0.5)) / crack_w + 0.5, 0.0, 1.0)
		* smoothstep(0.62, 0.8, noise(p * 0.03 + 5.0)) * fx_noise * mix(0.4, 1.0, near);
	c = mix(c, vec3(0.05), tar * 0.85);
	// Aggregate: bright and dark stones in the binder, fading out with distance.
	float stone = hash12(floor(p * 42.0));
	float grain = (stone - 0.5) * 0.22 + (noise(p * 9.0) - 0.5) * 0.12;
	c *= 1.0 + grain * fx_noise * mix(0.35, 1.0, near);

	// --- Shoulders: rumble strips --------------------------------------------------
	float rumble_out = band(ad, lanes_out + 0.55, 0.2);
	float rumble_in = band(ad, LANE0_EDGE - 0.5, 0.18);
	float rumble = max(rumble_out, rumble_in) * step(0.5, fract(s / 0.6));
	c = mix(c, c * 0.8, rumble * 0.6);

	// --- Gravel verge -------------------------------------------------------------
	vec3 g = gravel * (0.8 + 0.4 * hash12(floor(p * 18.0))) * (0.9 + 0.2 * noise(p * 2.0));
	c = mix(c, g, on_gravel);

	// --- Paint -------------------------------------------------------------------
	float dash = band(fract(s / 12.0) * 12.0, 1.5, 1.5);
	float white = 0.0;
	for (float k = 1.0; k < LANES; k += 1.0) {
		white = max(white, band(ad, LANE0_EDGE + LANE_W * k, LINE_W * 0.5) * dash);
	}
	white = max(white, band(ad, lanes_out - 0.12 - LINE_W * 0.5, LINE_W * 0.5));
	float yellow = band(ad, LANE0_EDGE + 0.12 + LINE_W * 0.5, LINE_W * 0.5);
	// Worn paint: speckled where tires cross it.
	float wear = mix(1.0, 0.75 + 0.25 * step(0.25, hash12(floor(p * 30.0))), fx_noise);
	vec3 paint_c = mix(paint_white, paint_yellow, yellow);
	float paint = max(white, yellow) * wear * (1.0 - on_gravel);
	c = mix(c, paint_c, paint);

	// --- Normal: aggregate grit and rumble grooves -----------------------------------
	vec3 gn = noised(p * 22.0);
	vec2 slope = gn.yz * 22.0 * 0.0012 * near * (1.0 - paint * 0.7) * fx_normal;
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 fwd = cross(up, world_right);
	float groove = max(rumble_out, rumble_in) * sin(s / 0.6 * TAU) * 0.25 * fx_normal;
	vec3 wn = apply_slope(up - fwd * groove, slope);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	// --- Roughness -----------------------------------------------------------------
	float r = mix(0.86, 0.8, on_lanes);
	r = mix(r, 0.5, tracks * 0.7);
	r = mix(r, 0.55, tar);
	r = mix(r, 0.55, paint);
	r = mix(r, 0.95, on_gravel);
	ROUGHNESS = mix(0.8, r, fx_rough);
	SPECULAR = mix(0.4, 0.55, tracks) * (1.0 - 0.4 * tar);
	ALBEDO = c;
	AO = mix(1.0, 0.75, rumble * 0.5 * fx_ao);
}
