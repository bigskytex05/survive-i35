shader_type spatial;
// Tinted automotive glass. Opaque (no sorting cost), very glossy, and with a
// cheap horizon reflection on top of the sky reflection so windows always
// show a bright sky band over a dark ground line, which is what makes glass
// read as glass from a chase camera.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.05, 0.065, 0.08);
uniform vec3 sky_top : source_color = vec3(0.45, 0.62, 0.82);
uniform vec3 sky_horizon : source_color = vec3(0.92, 0.88, 0.8);
uniform vec3 ground : source_color = vec3(0.32, 0.29, 0.24);
uniform float reflect_amount = 0.38;

void fragment() {
	vec3 v_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 r = reflect(-v_world, n_world);
	float fres = 0.08 + 0.92 * pow(1.0 - clamp(dot(n_world, v_world), 0.0, 1.0), 4.0);
	vec3 env = mix(sky_horizon, sky_top, smoothstep(0.0, 0.6, r.y));
	env = mix(ground, env, smoothstep(-0.04, 0.02, r.y));
	ALBEDO = tint;
	METALLIC = 0.0;
	ROUGHNESS = 0.04;
	SPECULAR = 0.9;
	EMISSION = env * fres * reflect_amount;
}
