shader_type spatial;
// Fresh tire tracks behind the rear wheels: a darker, compressed band with
// tread blocks pressed in, multiplied onto whatever is underneath (snow,
// slush, ice), fading out with age. UV.x across the track, UV.y = meters
// along it; COLOR.a = how fresh it is.
render_mode blend_mul, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float fx_normal;
uniform vec4 tint : source_color = vec4(0.62, 0.66, 0.74, 1.0);

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float band = 1.0 - smoothstep(0.7, 1.0, across);
	float tread = 0.75 + 0.25 * step(0.5, fract(UV.y * 4.5 + across * 1.2));
	float a = band * COLOR.a * tread * fx_normal;
	ALBEDO = mix(vec3(1.0), tint.rgb, a);
}
