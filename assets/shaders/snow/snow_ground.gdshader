shader_type spatial;
// Open snowfield under and around the road, and the drifts and mounds that
// roll across it. Everything comes from world position (multi-scale noise),
// so the plane can follow the car and separate meshes blend into each other
// with no seams: the same spot is the same snow whichever mesh draws it.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/snow/snow_common.gdshaderinc"

// Wind-scoured patches where dry grass and rock show through.
uniform vec4 bare_color : source_color = vec4(0.52, 0.5, 0.46, 1.0);
uniform vec4 bare_dark : source_color = vec4(0.36, 0.35, 0.34, 1.0);
// 0 = never show bare ground (mounds and banks are deep snow).
uniform float bare_amount = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 albedo;
	vec2 slope;
	float rough;
	float bare;
	snow_surface(world_pos.xz, albedo, slope, rough, bare);
	bare *= bare_amount;
	float tuft = noise(world_pos.xz * 2.3);
	vec3 ground = mix(bare_dark.rgb, bare_color.rgb, tuft);
	// Bare patches fade in through a speckled edge rather than a hard line.
	float speck = smoothstep(0.35, 0.65, bare + (hash12(floor(world_pos.xz * 9.0)) - 0.5) * 0.5);
	vec3 c = mix(albedo, ground, speck * bare);
	vec3 wn = apply_slope(normalize(world_normal), slope * (1.0 - speck * bare * 0.6));
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = mix(rough, 0.95, speck * bare);
	SPECULAR = 0.35;
	EMISSION = snow_glow(world_pos, wn, CAMERA_POSITION_WORLD) * (1.0 - speck * bare);
}
