shader_type spatial;
// Central Texas pasture in late summer: golden dry grass with greener swales,
// bare caliche patches, wildflower specks, and fine blade-scale detail that
// fades with distance. Everything is world-anchored procedural noise, so the
// plane can follow the car. Normal detail comes from the noise derivatives.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/snow/snow_common.gdshaderinc"

uniform vec3 grass : source_color = vec3(0.6, 0.55, 0.3);
uniform vec3 grass_dry : source_color = vec3(0.78, 0.68, 0.42);
uniform vec3 grass_green : source_color = vec3(0.38, 0.45, 0.2);
uniform vec3 dirt : source_color = vec3(0.72, 0.62, 0.48);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(25.0, 90.0, dist);
	int oct = fx_detail > 0.5 ? 4 : 2;
	// Big swales of greener and drier grass.
	vec3 big = fbm(p * 0.008, 3);
	vec3 mid = fbm(p * 0.05 + 4.0, oct);
	float green = smoothstep(0.42, 0.7, big.x) * fx_noise;
	float dry = smoothstep(0.45, 0.75, mid.x) * fx_noise;
	vec3 c = mix(grass, grass_green, green * 0.5);
	c = mix(c, grass_dry, dry * (1.0 - green * 0.6));
	// Bare caliche where cattle and trucks wore it down.
	float bare = smoothstep(0.72, 0.8, fbm(p * 0.03 + 9.0, 3).x) * fx_noise;
	c = mix(c, dirt, bare * 0.8);
	// Blades: fine streaky noise, strongest close up.
	vec3 blade = noised(p * vec2(6.0, 2.2));
	float tuft = noise(p * 1.3);
	c *= 1.0 + ((blade.x - 0.5) * 0.14 + (tuft - 0.5) * 0.1) * fx_noise * (0.35 + 0.65 * near);
	// Wildflowers: bluebonnets and firewheels, sprinkled in the greener parts.
	vec2 fc = floor(p * 5.0);
	vec2 fo = vec2(hash12(fc + 3.0), hash12(fc + 9.0)) * 0.6 + 0.2;
	float dot_r = length(fract(p * 5.0) - fo);
	float fl = step(0.985, hash12(fc)) * (1.0 - smoothstep(0.06, 0.12, dot_r)) * green
		* (1.0 - smoothstep(10.0, 35.0, dist)) * fx_noise;
	float which = hash12(fc + 7.0);
	c = mix(c, which > 0.5 ? vec3(0.25, 0.32, 0.75) : vec3(0.85, 0.3, 0.12), fl);

	vec2 slope = (mid.yz * 0.05 * 0.6 + blade.yz * vec2(6.0, 2.2) * 0.004 * near) * fx_normal;
	vec3 wn = apply_slope(vec3(0.0, 1.0, 0.0), slope);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(0.92, 0.85 + 0.1 * blade.x, fx_rough);
	SPECULAR = 0.25;
	// Self-shadowing between blades darkens grazing views a touch.
	AO = mix(1.0, 0.82 + 0.18 * blade.x, fx_ao * near);
	AO_LIGHT_AFFECT = 0.3;
}
