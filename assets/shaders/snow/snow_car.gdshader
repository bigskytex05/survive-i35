shader_type spatial;
// The player's rally car in the snow. One vertex-colored mesh, so each part's
// surface is picked by its color: glossy orange paint, dark glass, chrome,
// matte rubber and trim. Slush and dirt build up low on the body (worst
// behind the wheels and at the back), with a crust of snow over it, and a
// little snow lies on the roof. Faceted like the rest of the toy world.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/snow/snow_common.gdshaderinc"

uniform vec3 paint = vec3(1.0, 0.4, 0.05);
uniform vec3 glass = vec3(0.23, 0.28, 0.32);
uniform vec3 tire = vec3(0.17, 0.17, 0.16);
uniform vec3 chrome = vec3(0.79, 0.77, 0.73);
uniform vec3 trim = vec3(0.27, 0.27, 0.27);
uniform vec3 car_size = vec3(2.1, 1.8, 4.5);
// 0 = showroom clean, 1 = a long day on snowy roads.
uniform float grime = 1.0;

varying vec3 local_pos;
varying vec3 world_pos;

// Forward+ (desktop) passes vertex colors through as-is; Compatibility
// converts them from sRGB. DesktopExtras sets this to 1 on Forward+.
global uniform float fx_vertex_srgb;
vec3 vertex_color(vec3 c) {
	vec3 lin = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	return mix(c, lin, fx_vertex_srgb);
}
void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// How closely vertex color c matches palette color p (either color space).
float is_color(vec3 c, vec3 p, float tolerance) {
	float d = min(distance(c, p), distance(c, to_linear(p)));
	return 1.0 - smoothstep(tolerance * 0.5, tolerance, d);
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	n = dot(n, VERTEX) > 0.0 ? -n : n;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 base = vertex_color(COLOR.rgb);
	float m_paint = max(is_color(base, paint, 0.16), is_color(base, clamp(paint + (vec3(1.0) - paint) * 0.08, 0.0, 1.0), 0.16));
	float m_glass = max(is_color(base, glass, 0.08), is_color(base, glass * 0.75, 0.06));
	float m_tire = is_color(base, tire, 0.06);
	float m_chrome = is_color(base, chrome, 0.06);

	float rough = 0.62;
	float metal = 0.0;
	float spec = 0.5;
	rough = mix(rough, 0.22, m_paint);
	spec = mix(spec, 0.65, m_paint);
	rough = mix(rough, 0.05, m_glass);
	spec = mix(spec, 0.8, m_glass);
	rough = mix(rough, 0.95, m_tire);
	spec = mix(spec, 0.25, m_tire);
	rough = mix(rough, 0.25, m_chrome);
	metal = mix(metal, 0.85, m_chrome);

	// Grime: a noisy band up from the sills, higher behind each wheel and at
	// the tail, lighter on glass.
	float h01 = local_pos.y / car_size.y;
	float behind = smoothstep(-0.1, 0.5, local_pos.z / (car_size.z * 0.5));
	float splat = fbm(local_pos.xz * vec2(3.0, 1.6) + local_pos.y * 2.0, 3).x;
	float line = 0.28 + 0.16 * behind + 0.14 * (splat - 0.5) * (0.5 + fx_noise);
	float dirt = (1.0 - smoothstep(line - 0.06, line + 0.04, h01)) * grime * (1.0 - m_glass * 0.6);
	float speck = step(0.62, noise(local_pos.xy * 22.0 + local_pos.z * 9.0)) * smoothstep(line + 0.22, line, h01);
	dirt = max(dirt, speck * 0.6 * grime * fx_noise);
	vec3 slush = mix(vec3(0.33, 0.3, 0.27), vec3(0.5, 0.47, 0.43), splat);
	// Snow crust packed onto the dirt, mostly the lowest part and the flares.
	float crust = smoothstep(0.55, 0.72, noise(local_pos.xz * 9.0 + local_pos.y * 7.0)) * (1.0 - smoothstep(0.08, line, h01)) * fx_noise;
	vec3 c = mix(base, slush, dirt * 0.85);
	c = mix(c, SNOW_COOL, crust * dirt);
	// A dusting of snow on the roof and hood edges.
	vec2 roof_p = local_pos.xz / car_size.xz * 2.0;
	float roof_edge = smoothstep(0.55, 0.95, max(abs(roof_p.x), abs(roof_p.y)));
	float roof = smoothstep(0.82, 0.95, wn.y) * smoothstep(0.85, 0.95, h01) * roof_edge
		* smoothstep(0.5, 0.7, noise(local_pos.xz * 6.0)) * grime;
	c = mix(c, SNOW_LIT, roof * (1.0 - m_glass) * 0.9);

	rough = mix(rough, 0.92, max(dirt, roof));
	spec = mix(spec, 0.3, dirt);
	metal = mix(metal, 0.0, dirt);
	float ao = mix(1.0, mix(0.55, 1.0, smoothstep(0.0, 0.5, h01)), fx_ao);
	ALBEDO = c;
	AO = ao;
	AO_LIGHT_AFFECT = 0.2;
	vec3 grit = noised(local_pos.xz * 30.0 + local_pos.y * 13.0);
	vec3 wn2 = apply_slope(wn, grit.yz * 0.012 * max(dirt, roof) * fx_normal);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
	ROUGHNESS = mix(0.6, rough, fx_rough);
	METALLIC = metal * fx_rough;
	SPECULAR = spec;
	EMISSION = snow_glow(world_pos, wn, CAMERA_POSITION_WORLD) * roof;
}
