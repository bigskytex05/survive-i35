// Shared by the snow rally's shaders: switches from the graphics settings,
// value noise with analytic derivatives (cheap normal maps), and the one
// definition of what snow looks like, so the ground, the road's shoulders,
// drifts and the snow settled on trees and barriers all match.

global uniform float fx_noise;    // 1 = procedural color and detail variation
global uniform float fx_normal;   // 1 = normal detail (drifts, grain, tire tracks)
global uniform float fx_rough;    // 1 = roughness varies by surface (ice glossy, snow matte)
global uniform float fx_ao;       // 1 = contact darkening near the ground
global uniform float fx_sss;      // 1 = backlit snow glows a little
global uniform float fx_detail;   // 1 = High quality: more noise octaves
global uniform vec3 sun_direction; // world space, pointing toward the sun

const vec3 SNOW_LIT = vec3(0.93, 0.94, 0.96);
const vec3 SNOW_COOL = vec3(0.84, 0.88, 0.95);
const vec3 SNOW_WARM = vec3(0.96, 0.94, 0.9);
const vec3 SSS_TINT = vec3(1.0, 0.72, 0.5);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Value noise: x = value (0..1), yz = d/dx, d/dy.
vec3 noised(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k4 = a - b - c + d;
	return vec3(a + k1 * u.x + k2 * u.y + k4 * u.x * u.y, du * (vec2(k1, k2) + k4 * u.yx));
}

float noise(vec2 p) {
	return noised(p).x;
}

// Fractal noise at `octaves` scales (value 0..1 and its gradient in p's units).
vec3 fbm(vec2 p, int octaves) {
	vec3 sum = vec3(0.0);
	float amp = 0.5;
	float freq = 1.0;
	float norm = 0.0;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < octaves; i++) {
		vec3 n = noised(p * freq);
		sum += vec3(n.x, n.yz * freq) * amp;
		norm += amp;
		amp *= 0.5;
		freq *= 2.03;
		p = rot * p + vec2(13.7, 7.1);
	}
	return sum / norm;
}

// Snow at world position xz: albedo, surface slope (dh/dx, dh/dz) for the
// normal, roughness, and a 0..1 "exposed ground" amount where the wind has
// scoured it thin (only the open ground uses that one).
void snow_surface(vec2 xz, out vec3 albedo, out vec2 slope, out float rough, out float bare) {
	float hi = fx_detail;
	// Large scale: tone drifts between cool and warm whites.
	vec3 big = fbm(xz * 0.0045, 2);
	// Middle: wind-packed drifts, stretched along the prevailing wind.
	vec2 wind_p = vec2(xz.x * 0.11 + xz.y * 0.05, xz.y * 0.035 - xz.x * 0.02);
	vec3 drift = fbm(wind_p, hi > 0.5 ? 3 : 2);
	// Small: crust and grain.
	vec3 grain = noised(xz * 1.7);
	float tone = mix(0.5, big.x, fx_noise);
	albedo = mix(SNOW_COOL, SNOW_WARM, smoothstep(0.3, 0.7, tone));
	// Drift troughs hold a little blue; crests catch more light.
	albedo *= 1.0 - 0.09 * fx_noise * (drift.x - 0.5);
	albedo = mix(albedo, albedo * vec3(0.93, 0.96, 1.03), fx_noise * smoothstep(0.55, 0.3, drift.x));
	bare = fx_noise * smoothstep(0.78, 0.88, fbm(xz * 0.021 + 3.1, 2).x);

	// d(height)/d(world): chain rule through the scaled coordinates.
	vec2 drift_grad = vec2(drift.y * 0.11 - drift.z * 0.02, drift.y * 0.05 + drift.z * 0.035);
	// Gentle: with the sun this low, a few degrees of tilt swing the light a lot.
	slope = drift_grad * 0.4 + grain.yz * 1.7 * 0.012 * (0.4 + 0.6 * hi);
	if (hi > 0.5) {
		vec3 fine = noised(xz * 6.3 + 1.7);
		slope += fine.yz * 6.3 * 0.0025;
	}
	slope *= fx_normal;

	// Fresh snow is matte; wind crust is a little smoother, with sparkles.
	float sparkle = step(0.985, hash12(floor(xz * 38.0))) * hi;
	rough = mix(0.9, 0.72 + 0.2 * drift.x, fx_noise);
	rough = mix(rough, 0.25, sparkle);
	rough = mix(0.8, rough, fx_rough);
}

// Tilts a world normal by a height-field slope.
vec3 apply_slope(vec3 n, vec2 slope) {
	return normalize(n + vec3(-slope.x, 0.0, -slope.y));
}

// A subtle warm glow where snow is lit from behind (looking toward the sun)
// and at grazing edges, standing in for light scattering inside the snow.
vec3 snow_glow(vec3 world_pos, vec3 world_n, vec3 cam_pos) {
	vec3 v = normalize(world_pos - cam_pos);
	float back = pow(clamp(dot(v, sun_direction) * 0.5 + 0.5, 0.0, 1.0), 4.0);
	float rim = pow(1.0 - clamp(dot(-v, world_n), 0.0, 1.0), 2.0);
	float thin = clamp(1.0 - dot(world_n, sun_direction), 0.0, 1.0);
	return SSS_TINT * back * (0.25 + rim * 0.9) * (0.4 + 0.6 * thin) * 0.16 * fx_sss;
}

// Contact darkening for things standing on the ground (which is at y = 0).
float ground_ao(float world_y, float reach) {
	return mix(1.0, mix(0.45, 1.0, smoothstep(0.0, reach, world_y)), fx_ao);
}
