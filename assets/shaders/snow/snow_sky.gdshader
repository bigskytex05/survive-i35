shader_type sky;
// High-dynamic-range environment for the snow rally: late-afternoon sky with
// a low warm sun, a ring of snowy mountains, and snowfield below the horizon.
// Godot uses this one sky for the background, the ambient light and the
// reflections (Environment ambient and reflected sources = Sky), so the
// sky you see, the blue fill in the shadows and the reflections in ice and
// paint all agree. Values go well above 1 (the sun is ~40), which is what
// lets the filmic tone mapper roll the highlights off softly.
// (No downloadable HDRI photo was available when this was built; a panorama
// can replace it with a PanoramaSkyMaterial. See SnowLook.gd.)

uniform vec3 zenith : source_color = vec3(0.3, 0.46, 0.74);
uniform vec3 horizon : source_color = vec3(0.78, 0.8, 0.86);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.6, 0.32);
uniform vec3 ground : source_color = vec3(0.62, 0.66, 0.74);
uniform vec3 mountain_far : source_color = vec3(0.5, 0.58, 0.74);
uniform vec3 mountain_near : source_color = vec3(0.3, 0.34, 0.42);
uniform float sun_size = 0.9;      // degrees
uniform float exposure = 1.0;

float h1(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

float n1(float x) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * (3.0 - 2.0 * f);
	return mix(h1(i), h1(i + 1.0), u);
}

// Ridge-line height (radians above the horizon) around the compass.
float ridge(float az, float scale, float seed) {
	float r = 0.0;
	float amp = 1.0;
	float f = scale;
	for (int i = 0; i < 5; i++) {
		float v = n1(az * f + seed);
		r += (1.0 - abs(v * 2.0 - 1.0)) * amp;  // sharp peaks
		amp *= 0.48;
		f *= 2.1;
	}
	return r;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 L = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(d, L), 0.0);
	float h = d.y;
	float az = atan(d.x, d.z);

	// Sky: zenith blue to a pale horizon, warm toward the sun, plus a soft halo.
	float t = pow(clamp(h, 0.0, 1.0), 0.42);
	vec3 col = mix(horizon, zenith, t);
	float toward = pow(sun_dot, 3.0);
	col = mix(col, sun_glow * 1.6, toward * (1.0 - t) * 0.85);
	col += sun_glow * pow(sun_dot, 24.0) * 1.8;
	col += vec3(1.0, 0.85, 0.65) * pow(sun_dot, 400.0) * 6.0;
	// High thin cloud streaks catching the sun.
	if (h > 0.0) {
		vec2 cp = d.xz / (h + 0.12) * 1.5;
		float c = n1(cp.x * 1.3 + n1(cp.y * 0.7) * 3.0) * n1(cp.y * 2.1 + 4.0);
		c = smoothstep(0.35, 0.8, c) * smoothstep(0.0, 0.15, h) * (1.0 - smoothstep(0.4, 0.8, h));
		col = mix(col, mix(vec3(0.95, 0.9, 0.9), sun_glow * 2.2, toward), c * 0.45);
	}
	// The sun itself (kept out of the radiance pass, where it would sparkle).
	float disk = smoothstep(cos(radians(sun_size)), cos(radians(sun_size * 0.8)), dot(d, L));
	if (!AT_CUBEMAP_PASS) {
		col += vec3(1.0, 0.88, 0.7) * disk * 40.0;
	} else {
		col += vec3(1.0, 0.88, 0.7) * disk * 8.0;
	}

	// Two rings of mountains: hazy far peaks and darker, nearer ridges.
	float far_h = 0.035 + ridge(az, 2.2, 3.7) * 0.06;
	float near_h = 0.01 + ridge(az + 1.7, 1.3, 11.3) * 0.045;
	float e = 0.0015;
	float slope_far = (ridge(az + e, 2.2, 3.7) - ridge(az - e, 2.2, 3.7)) / (2.0 * e);
	float slope_near = (ridge(az + 1.7 + e, 1.3, 11.3) - ridge(az + 1.7 - e, 1.3, 11.3)) / (2.0 * e);
	float sun_az = atan(L.x, L.z);
	float facing_sign = sin(sun_az - az);
	if (h < far_h && h > -0.02) {
		float lit = clamp(0.5 + slope_far * facing_sign * 0.4, 0.0, 1.0);
		float snowline = smoothstep(far_h - 0.05, far_h - 0.02, h);
		vec3 m = mix(mountain_far * 0.9, mountain_far * 1.25, lit);
		m = mix(m, mix(vec3(0.75, 0.8, 0.92), vec3(1.25, 1.05, 0.88), lit), snowline);
		m = mix(m, horizon, 0.45 + 0.3 * toward);
		col = m;
	}
	if (h < near_h && h > -0.02) {
		float lit = clamp(0.5 + slope_near * facing_sign * 0.5, 0.0, 1.0);
		float snowline = smoothstep(near_h - 0.035, near_h - 0.012, h) * step(0.03, near_h);
		vec3 m = mix(mountain_near * 0.8, mountain_near * 1.5, lit);
		m = mix(m, mix(vec3(0.62, 0.68, 0.82), vec3(1.15, 0.98, 0.84), lit), max(snowline, 0.35));
		m = mix(m, horizon, 0.18 + 0.2 * toward);
		col = m;
	}
	// Below the horizon: lit snowfield fading into haze.
	if (h <= -0.02) {
		vec3 g = ground * (0.75 + 0.35 * toward);
		col = mix(horizon * 0.95, g, smoothstep(-0.02, -0.25, h));
	}
	COLOR = col * exposure;
}
