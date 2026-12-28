shader_type sky;
// High-dynamic-range golden-hour sky over the Texas Hill Country. It's the
// background, the ambient light and what paint and glass reflect
// (Environment ambient and reflected sources = Sky), so the warm sun, the
// blue fill in the shadows and the reflections all agree. Values go well
// above 1 (the sun disk is ~45) so the tone mapper rolls highlights off.
//
// Layers: Rayleigh-ish blue overhead fading to a warm, hazy horizon, a broad
// Mie glow around the sun, drifting fair-weather cumulus lit from the sun's
// side with darker bellies, a band of high cirrus, low blue hills on the
// horizon, and dusty haze below it.

uniform vec3 zenith : source_color = vec3(0.22, 0.42, 0.78);
uniform vec3 horizon : source_color = vec3(0.86, 0.82, 0.74);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.66, 0.36);
uniform vec3 haze : source_color = vec3(0.78, 0.7, 0.58);
uniform vec3 hills : source_color = vec3(0.42, 0.48, 0.52);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.42;
uniform float sun_size = 0.8;      // degrees
uniform float exposure = 1.0;

float h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h12(i), h12(i + vec2(1.0, 0.0)), u.x), mix(h12(i + vec2(0.0, 1.0)), h12(i + vec2(1.0)), u.x), u.y);
}

float fbm2(vec2 p, int oct) {
	float s = 0.0;
	float a = 0.5;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < oct; i++) {
		s += n2(p) * a;
		p = r * p * 2.03 + 7.1;
		a *= 0.5;
	}
	return s;
}

float n1(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(h12(vec2(i, 3.1)), h12(vec2(i + 1.0, 3.1)), f * f * (3.0 - 2.0 * f));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 L = normalize(LIGHT0_DIRECTION);
	float mu = dot(d, L);
	float sun_dot = max(mu, 0.0);
	float h = d.y;
	float az = atan(d.x, d.z);
	int oct = AT_CUBEMAP_PASS ? 3 : 5;

	// Sky gradient: deep blue overhead, pale and warm at the horizon.
	float t = pow(clamp(h, 0.0, 1.0), 0.45);
	vec3 col = mix(horizon, zenith, t);
	// Golden light scatters most near the sun and low in the sky.
	float toward = pow(sun_dot, 4.0);
	col = mix(col, sun_glow * 1.7, toward * (1.0 - t) * 0.7);
	col += sun_glow * pow(sun_dot, 32.0) * 2.0;
	col += vec3(1.0, 0.82, 0.6) * pow(sun_dot, 600.0) * 8.0;
	// Opposite the sun the sky stays bluer (the antisolar side is darker).
	col *= 1.0 - 0.12 * clamp(-mu, 0.0, 1.0) * (1.0 - t);

	if (h > 0.0) {
		// Cumulus on a flat layer: project the view ray up onto it.
		vec2 cp = d.xz / (h + 0.06) * 0.9 + vec2(TIME * 0.002, 0.0);
		float base = fbm2(cp * 1.3, oct);
		float cover = smoothstep(1.0 - cloud_cover - 0.08, 1.0 - cloud_cover + 0.18, base);
		// Puffy tops: a sharper detail layer eats the edges.
		float detail = fbm2(cp * 4.7 + 3.0, oct - 1);
		cover = smoothstep(0.15, 0.7, cover - (detail - 0.5) * 0.45);
		// Lighting: brighter on the sun side of each cloud, darker bellies.
		float lit_side = fbm2((cp + L.xz * 0.06) * 1.3, oct);
		float shade = clamp(0.55 + (base - lit_side) * 4.0, 0.0, 1.0);
		vec3 cloud_lit = mix(vec3(1.05, 1.0, 0.95), sun_glow * 2.6, toward * 0.8 + 0.15);
		vec3 cloud_dark = mix(zenith * 0.55 + horizon * 0.35, haze * 0.8, 0.4);
		vec3 cloud = mix(cloud_dark, cloud_lit * 1.25, shade);
		// Silver lining near the sun.
		cloud += sun_glow * pow(sun_dot, 12.0) * (1.0 - cover) * 3.0 * step(0.02, cover);
		float fade = smoothstep(0.0, 0.12, h) * (1.0 - smoothstep(0.55, 0.95, h) * 0.5);
		col = mix(col, cloud, cover * fade * 0.92);
		// High cirrus streaks.
		vec2 ci = d.xz / (h + 0.25) * vec2(0.7, 3.2);
		float cir = smoothstep(0.55, 0.85, fbm2(ci + vec2(9.0, 0.0), 4)) * smoothstep(0.05, 0.3, h) * 0.25;
		col = mix(col, mix(vec3(1.0), sun_glow * 2.0, toward), cir * (1.0 - cover));
	}

	// The sun disk (dimmer in the radiance pass so reflections don't sparkle).
	float disk = smoothstep(cos(radians(sun_size)), cos(radians(sun_size * 0.7)), mu);
	col += vec3(1.0, 0.86, 0.66) * disk * (AT_CUBEMAP_PASS ? 10.0 : 45.0);

	// Low hills on the horizon: two hazy ridges.
	float far_h = 0.012 + (n1(az * 6.0) * 0.6 + n1(az * 17.0) * 0.3 + n1(az * 41.0) * 0.1) * 0.022;
	float near_h = 0.004 + (n1(az * 4.0 + 11.0) * 0.6 + n1(az * 13.0 + 5.0) * 0.4) * 0.014;
	if (h < far_h && h > -0.01) {
		col = mix(hills * 1.25, horizon, 0.55 + 0.25 * toward);
	}
	if (h < near_h && h > -0.01) {
		col = mix(hills * 0.85, horizon, 0.35 + 0.25 * toward);
	}
	// Below the horizon: dusty haze over the land.
	if (h <= -0.01) {
		col = mix(horizon * 0.92, haze * 0.7, smoothstep(-0.01, -0.3, h));
	}
	COLOR = col * exposure;
}
