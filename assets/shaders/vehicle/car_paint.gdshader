shader_type spatial;
// Car paint: a colored base coat (from vertex colors, so every car shares this
// one material) under a glossy clear coat. The sky lights and reflects in it
// (Environment reflections = Sky), and on top of that a cheap studio-style
// horizon reflection draws the bright sky band and dark ground line that
// run along a real car's flanks. A faint metallic flake sparkles in the sun,
// and road grime builds up low on the body.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float metallic : hint_range(0.0, 1.0) = 0.3;
uniform float roughness : hint_range(0.0, 1.0) = 0.22;
uniform float clearcoat : hint_range(0.0, 1.0) = 1.0;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.06;
uniform float grime : hint_range(0.0, 1.0) = 0.3;
uniform vec3 dirt_color : source_color = vec3(0.42, 0.38, 0.33);
uniform vec3 sky_top : source_color = vec3(0.33, 0.52, 0.82);
uniform vec3 sky_horizon : source_color = vec3(0.92, 0.85, 0.74);
uniform vec3 ground : source_color = vec3(0.3, 0.27, 0.2);
uniform float reflect_amount = 0.22;

varying vec3 local_pos;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Forward+ (desktop) passes vertex colors through as-is; Compatibility
// converts them from sRGB. DesktopExtras sets this to 1 on Forward+.
global uniform float fx_vertex_srgb;
vec3 vertex_color(vec3 c) {
	vec3 lin = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	return mix(c, lin, fx_vertex_srgb);
}
void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 base = vertex_color(COLOR.rgb);
	// Grime: dusty road film along the sills and lower doors.
	float low = 1.0 - smoothstep(0.25, 0.75, local_pos.y);
	float dust = low * grime * (0.6 + 0.4 * hash13(floor(local_pos * 18.0)));
	base = mix(base, dirt_color * (0.6 + 0.4 * base), dust * 0.45);
	// Metallic flake: tiny cells with random glints.
	float flake = hash13(floor(local_pos * 260.0));
	// Horizon reflection in the clear coat.
	vec3 v_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 r = reflect(-v_world, n_world);
	float fres = 0.04 + 0.96 * pow(1.0 - clamp(dot(n_world, v_world), 0.0, 1.0), 5.0);
	vec3 env = mix(sky_horizon * 1.15, sky_top, smoothstep(0.02, 0.5, r.y));
	env = mix(ground * (0.7 + 0.3 * base), env, smoothstep(-0.03, 0.03, r.y));
	ALBEDO = base;
	METALLIC = metallic;
	ROUGHNESS = mix(roughness, 0.8, dust) * (0.94 + 0.12 * flake);
	SPECULAR = 0.5;
	CLEARCOAT = clearcoat * (1.0 - dust);
	CLEARCOAT_ROUGHNESS = clearcoat_roughness;
	EMISSION = env * (fres * 0.8 + 0.06) * reflect_amount * (1.0 - dust);
	// Lower body sees less sky.
	AO = mix(0.6, 1.0, smoothstep(0.05, 0.6, local_pos.y));
	AO_LIGHT_AFFECT = 0.15;
}
