shader_type spatial;
// One puff of snow kicked up by a wheel: a camera-facing soft disc, lit by
// the sun like the rest of the snow so it glows warm on the sunny side.
// INSTANCE_CUSTOM: r = size (m), g = opacity, b = random seed.
render_mode blend_mix, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, diffuse_lambert, specular_disabled;

varying vec3 puff;

void vertex() {
	float size = INSTANCE_CUSTOM.r;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = center + (right * VERTEX.x + up * VERTEX.y) * size;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(up + INV_VIEW_MATRIX[2].xyz), 0.0)).xyz);
	puff = INSTANCE_CUSTOM.rgb;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = 1.0 - smoothstep(0.15, 1.0, r);
	// Clumpy edge so puffs don't read as perfect circles.
	float ang = atan(p.y, p.x);
	a *= 0.88 + 0.12 * sin(ang * 5.0 + puff.b * 40.0);
	a *= 0.85 + 0.15 * hash(floor(UV * 6.0) + puff.b);
	ALBEDO = vec3(0.95, 0.96, 1.0);
	ALPHA = clamp(a * puff.g * 1.4, 0.0, 1.0);
	ROUGHNESS = 1.0;
	// Backlit by the low sun, spray glows a little.
	EMISSION = vec3(1.0, 0.8, 0.6) * 0.12 * ALPHA;
}
