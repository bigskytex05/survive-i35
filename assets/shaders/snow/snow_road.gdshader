shader_type spatial;
// Snow-packed interstate. UV.x is d (meters right of the median), UV.y is s
// (meters along the chunk); TANGENT points toward +d. Traffic has worn two
// ruts per lane down to wet asphalt with glossy ice patches; between them is
// packed, dirty snow; the lane lines show faintly through; the shoulders are
// fresh snow that matches the open ground. Tire tread and rut edges are
// normal detail; roughness separates ice, asphalt, slush and snow.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/snow/snow_common.gdshaderinc"

uniform vec4 asphalt : source_color = vec4(0.25, 0.25, 0.26, 1.0);
uniform vec4 ice : source_color = vec4(0.36, 0.42, 0.5, 1.0);
uniform vec4 packed : source_color = vec4(0.78, 0.79, 0.8, 1.0);
uniform vec4 slush : source_color = vec4(0.5, 0.47, 0.43, 1.0);
uniform vec4 paint_white : source_color = vec4(0.95, 0.94, 0.9, 1.0);
uniform vec4 paint_yellow : source_color = vec4(0.92, 0.74, 0.3, 1.0);

const float LANE0_EDGE = 2.0;
const float LANE_W = 3.7;
const float LANES = 3.0;
const float SHOULDER = 3.0;
const float TRACK_HALF = 0.82;   // half a car's track width
const float RUT_HALF = 0.24;

varying vec3 world_pos;
varying vec3 world_right;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_right = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
}

// 1 inside a rut, 0 outside, with soft edges; `across` = signed offset from the rut center.
float rut_profile(float across) {
	return 1.0 - smoothstep(RUT_HALF * 0.2, RUT_HALF, abs(across));
}

void fragment() {
	float d = UV.x;
	float s = UV.y;
	float ad = abs(d);
	float lanes_out = LANE0_EDGE + LANE_W * LANES;
	float hi = fx_detail;

	// Shared snow for the shoulders and the ridges between lanes.
	vec3 snow_c;
	vec2 snow_slope_w;
	float snow_r;
	float bare;
	snow_surface(world_pos.xz, snow_c, snow_slope_w, snow_r, bare);

	// Ruts wander a little (drivers don't hold a perfect line).
	float wander = (noise(world_pos.xz * 0.035 + sign(d) * 11.0) - 0.5) * 0.5 * fx_noise;
	float lane_f = (ad - LANE0_EDGE) / LANE_W;
	float lane_i = clamp(floor(lane_f), 0.0, LANES - 1.0);
	float center = LANE0_EDGE + LANE_W * (lane_i + 0.5) + wander;
	float off = ad - center;
	float rut_l = rut_profile(off + TRACK_HALF);
	float rut_r = rut_profile(off - TRACK_HALF);
	float on_lanes = step(LANE0_EDGE, ad) * step(ad, lanes_out);
	// Each lane wears differently, and the wear comes and goes along the road.
	float wear = mix(1.0, smoothstep(0.3, 0.6, noise(world_pos.xz * 0.04 + lane_i * 7.3 + sign(d) * 3.0)), fx_noise);
	wear *= 1.0 - 0.45 * step(lane_i, 0.5);  // the fast lane sees less traffic
	float rut = max(rut_l, rut_r) * on_lanes * wear;
	// Loose snow piles up between lanes and at the lane edges.
	float between = smoothstep(TRACK_HALF + RUT_HALF, LANE_W * 0.5, abs(off)) * on_lanes;

	// Someone pulled over here: a pair of tracks on the outer shoulder.
	float sh_center = lanes_out + SHOULDER * 0.5 + wander;
	float pulled = smoothstep(0.62, 0.7, noise(world_pos.xz * 0.012 + 5.0)) * fx_noise;
	float sh_rut = max(rut_profile(ad - sh_center + TRACK_HALF), rut_profile(ad - sh_center - TRACK_HALF))
		* pulled * step(lanes_out, ad) * 0.7;

	// --- Color ------------------------------------------------------------------
	float streak = noise(world_pos.xz * vec2(0.9, 0.9) + vec2(d * 0.8, 0.0));
	vec3 packed_c = mix(packed.rgb, slush.rgb, (0.25 + 0.5 * streak * fx_noise) * (1.0 - between));
	packed_c = mix(packed_c, snow_c, between * 0.85);
	vec3 c = mix(snow_c, packed_c, on_lanes);
	// Ruts: wet asphalt, with ice patches that come and go.
	float ice_amt = smoothstep(0.55, 0.7, fbm(world_pos.xz * vec2(0.25, 0.25), 2).x) * fx_noise;
	// Broken: patches of packed snow survive in the ruts too.
	float patchy = smoothstep(0.58, 0.64, noise(world_pos.xz * vec2(0.6, 0.6) + 2.0)) * fx_noise;
	rut *= 1.0 - patchy * 0.7;
	vec3 rut_c = mix(mix(asphalt.rgb, slush.rgb, 0.25), ice.rgb, ice_amt);
	// Slushy brown rim where the rut meets packed snow.
	float rim = max(rut_profile((abs(off + TRACK_HALF)) * 0.55), rut_profile(abs(off - TRACK_HALF) * 0.55)) * on_lanes;
	c = mix(c, slush.rgb, (rim - rut) * 0.25);
	c = mix(c, rut_c, rut);
	c = mix(c, mix(snow_c * 0.82, slush.rgb, 0.3), sh_rut);
	// Crisp grain so packed snow doesn't look smeared: grit and tiny pits.
	float grit = noise(world_pos.xz * 7.0) * 0.6 + hash12(floor(world_pos.xz * 24.0)) * 0.4;
	c *= 1.0 + (grit - 0.5) * 0.12 * fx_noise * (1.0 - rut * 0.5);

	// Lane paint, faint under a film of snow (still readable while driving).
	float dash = step(fract(s / 12.0), 0.25);
	float paint = 0.0;
	vec3 paint_c = paint_white.rgb;
	for (float k = 1.0; k < LANES; k += 1.0) {
		paint = max(paint, (1.0 - smoothstep(0.06, 0.1, abs(ad - (LANE0_EDGE + LANE_W * k)))) * dash);
	}
	float edge_in = 1.0 - smoothstep(0.06, 0.1, abs(ad - (LANE0_EDGE + 0.2)));
	float edge_out = 1.0 - smoothstep(0.06, 0.1, abs(ad - (lanes_out - 0.2)));
	paint = max(paint, edge_out);
	if (edge_in > 0.0) {
		paint_c = paint_yellow.rgb;
		paint = max(paint, edge_in);
	}
	float showing = mix(0.8, 0.6 + 0.35 * noise(vec2(s * 0.4, d)), fx_noise);
	c = mix(c, paint_c, paint * showing);

	// --- Normal: rut walls, tire tread in the ruts, snow detail elsewhere ----------
	// Height in meters across (d) and along (s).
	float dh_dd = 0.0;
	float dh_ds = 0.0;
	// Rut walls: the profile's slope (finite difference across d).
	float e = 0.03;
	float rut_e = max(rut_profile(off + e + TRACK_HALF), rut_profile(off + e - TRACK_HALF)) * on_lanes;
	dh_dd += (rut_e - rut) / e * -0.005;
	// Tread blocks (chevrons) pressed into the snow beside and in the ruts.
	float tread_zone = max(rut, sh_rut) * (1.0 - ice_amt * 0.7);
	float across_rut = min(abs(off + TRACK_HALF), abs(off - TRACK_HALF));
	float phase = s * 28.6 + across_rut * 9.0;
	dh_ds += cos(phase) * 28.6 * 0.0008 * tread_zone * (0.5 + 0.5 * hi);
	dh_dd += sin(phase * 0.5) * 0.02 * tread_zone * hi;
	// Snowy areas use the shared snow detail (world-space slopes).
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 fwd = cross(up, world_right);
	vec3 wn = up - world_right * dh_dd * sign(d) * fx_normal - fwd * dh_ds * fx_normal;
	wn = apply_slope(normalize(wn), snow_slope_w * (1.0 - rut) * (1.0 - on_lanes * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	// --- Roughness: ice glossy, wet asphalt satin, snow matte ----------------------
	float r = mix(snow_r, 0.78, on_lanes * (1.0 - between));
	r = mix(r, mix(0.42, 0.07, ice_amt), rut);
	r = mix(r, 0.6, paint * showing);
	ROUGHNESS = mix(0.75, r, fx_rough);
	SPECULAR = mix(0.35, 0.6, rut * ice_amt);
	ALBEDO = c;
	float snowy = (1.0 - on_lanes) + between * 0.8;
	EMISSION = snow_glow(world_pos, wn, CAMERA_POSITION_WORLD) * snowy * (1.0 - sh_rut);
}
