shader_type spatial;
// The snow rally's version of flat.gdshader (same parameters, so every
// code-built mesh can swap to it): faceted low-poly shading, plus snow that
// settles on faces pointing up, contact darkening near the ground, a little
// surface grain, and the backlit snow glow.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/snow/snow_common.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.95;
uniform float specular : hint_range(0.0, 1.0) = 0.2;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
// 0 = no snow (lamps, glass that should stay readable).
uniform float snow_amount : hint_range(0.0, 1.0) = 1.0;
// How far above the ground contact darkening reaches, in meters.
uniform float ao_reach = 1.4;

varying vec3 world_pos;

// Forward+ (desktop) passes vertex colors through as-is; Compatibility
// converts them from sRGB. DesktopExtras sets this to 1 on Forward+.
global uniform float fx_vertex_srgb;
vec3 vertex_color(vec3 c) {
	vec3 lin = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	return mix(c, lin, fx_vertex_srgb);
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	n = dot(n, VERTEX) > 0.0 ? -n : n;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 base = albedo.rgb;
	if (use_vertex_color) {
		base *= vertex_color(COLOR.rgb);
	}
	float lit = step(emission_energy, 0.0);
	vec3 n_snow = noised(world_pos.xz * 1.3 + world_pos.y * 0.7);
	float edge = 0.08 + 0.22 * fx_noise * (n_snow.x - 0.5);
	float cover = smoothstep(0.28 + edge, 0.45 + edge, wn.y) * snow_amount * lit;
	vec3 snow = mix(SNOW_COOL, SNOW_LIT, n_snow.x * fx_noise + 0.5 * (1.0 - fx_noise));
	vec3 c = mix(base, snow, cover);
	// Wet dark band where snow meets the surface it sits on.
	c *= 1.0 - 0.12 * cover * (1.0 - cover) * 4.0 * fx_noise;
	float ao = ground_ao(world_pos.y, ao_reach);
	ALBEDO = c * mix(1.0, ao, 0.5);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	// Grain on snow and weathering on everything else.
	vec2 slope = n_snow.yz * 0.05 * fx_normal * (0.4 + 0.6 * cover);
	vec3 wn2 = apply_slope(wn, slope);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
	ROUGHNESS = mix(0.8, mix(roughness, 0.92, cover), fx_rough);
	SPECULAR = mix(specular, 0.35, cover);
	EMISSION = emission.rgb * emission_energy + snow_glow(world_pos, wn, CAMERA_POSITION_WORLD) * cover;
}
