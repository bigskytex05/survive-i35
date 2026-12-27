shader_type spatial;
// Soft dark pool on the ground where something touches it (tree trunks,
// boulders, the car's tires): ambient occlusion the Compatibility renderer
// can't compute, painted on with a multiply blend. The instance's Y scale is
// the strength (the quad is flat, so Y is free).
render_mode blend_mul, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float fx_ao;
uniform vec4 tint : source_color = vec4(0.42, 0.47, 0.58, 1.0);

varying float strength;

void vertex() {
	strength = length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = dot(p, p);
	float a = (1.0 - smoothstep(0.0, 1.0, r));
	a = a * a * strength * fx_ao;
	ALBEDO = mix(vec3(1.0), tint.rgb, a);
}
