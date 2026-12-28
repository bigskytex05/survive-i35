shader_type spatial;
// A shaft of low sunlight slanting down past the trees: a ribbon from the
// ground toward the sun that turns to face the camera around its own axis,
// added on top of the scene, brightest in the middle and fading at both ends
// and edges, with slow dust-like flicker. The instance basis carries the
// shaft: X = width, Y = the run toward the sun.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.55, 1.0);
uniform float strength = 0.075;

varying float shaft_seed;

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 run = MODEL_MATRIX[1].xyz;
	float width = length(MODEL_MATRIX[0].xyz);
	vec3 axis = normalize(run);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - base);
	vec3 side = normalize(cross(axis, to_cam));
	vec3 world = base + run * UV.y + side * (UV.x - 0.5) * width * (0.6 + 0.8 * UV.y);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(to_cam, 0.0)).xyz;
	shaft_seed = fract(base.x * 0.137 + base.z * 0.071);
}

void fragment() {
	float along = sin(UV.y * 3.14159) * smoothstep(0.0, 0.25, UV.y);
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	across = across * across;
	float flicker = 0.75 + 0.25 * sin(TIME * 0.6 + shaft_seed * 40.0 + UV.y * 6.0);
	ALBEDO = tint.rgb * strength * along * across * flicker;
}
