shader_type spatial;
// Every other vehicle surface: black plastic trim, chrome and alloy, tire
// rubber and lamp lenses. Color from vertex colors; the rest from uniforms.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float emission_energy = 0.0;
// Rubber gets a faint radial texture so a turning wheel reads.
uniform bool tread = false;

varying vec3 local_pos;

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
	vec3 c = vertex_color(COLOR.rgb);
	float rough = roughness;
	if (tread) {
		float a = atan(local_pos.y, local_pos.z);
		float t = step(0.5, fract(a * 9.55));
		c *= 0.93 + 0.07 * t;
		rough = mix(rough, 1.0, t * 0.3);
	}
	ALBEDO = c;
	METALLIC = metallic;
	ROUGHNESS = rough;
	SPECULAR = specular;
	EMISSION = c * emission_energy;
}
