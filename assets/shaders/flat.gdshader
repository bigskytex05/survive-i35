shader_type spatial;
// Shared world material for every code-built prop (trees, barriers, fences,
// signs, buildings). Faceted: face normals are rebuilt from screen-space
// derivatives, so every mesh gets crisp low-poly facets. On top of that:
// world-anchored color variation so repeated props don't look stamped,
// contact darkening near the ground, a weathered grain, and light glowing
// through foliage when it's backlit by the low sun.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float fx_noise;
global uniform float fx_ao;
global uniform float fx_sss;
global uniform vec3 sun_direction;

uniform vec4 albedo : source_color = vec4(1.0);
// Code-built meshes bake their colors into vertices (one material, one draw call).
uniform bool use_vertex_color = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.95;
uniform float specular : hint_range(0.0, 1.0) = 0.2;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

varying vec3 world_pos;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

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
	// Derivative sign conventions differ between GL backends; a visible face
	// always points toward the camera (VERTEX is the view-space position).
	NORMAL = dot(n, VERTEX) > 0.0 ? -n : n;
	vec3 base = albedo.rgb;
	if (use_vertex_color) {
		base *= vertex_color(COLOR.rgb);
	}
	// Variation: big soft tint drift plus fine weathering grain.
	float drift = vnoise(world_pos * 0.11) - 0.5;
	float grain = vnoise(world_pos * 3.1) - 0.5;
	base *= 1.0 + (drift * 0.16 + grain * 0.08) * fx_noise;
	// Foliage (green-dominant colors) shifts a little warmer or cooler per tree.
	float leafy = smoothstep(0.02, 0.1, base.g - max(base.r, base.b) * 0.92);
	base = mix(base, base * vec3(1.08, 1.02, 0.85), leafy * clamp(drift * 3.0, 0.0, 1.0) * fx_noise);
	ALBEDO = base;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	// Contact shadow near the ground.
	AO = mix(1.0, mix(0.55, 1.0, smoothstep(0.0, 1.2, world_pos.y)), fx_ao);
	AO_LIGHT_AFFECT = 0.25;
	// Backlit leaves glow warm.
	vec3 v = normalize(world_pos - CAMERA_POSITION_WORLD);
	float back = pow(clamp(dot(v, sun_direction), 0.0, 1.0), 3.0);
	EMISSION = emission.rgb * emission_energy + base * vec3(1.0, 0.85, 0.4) * back * leafy * 0.35 * fx_sss;
}
