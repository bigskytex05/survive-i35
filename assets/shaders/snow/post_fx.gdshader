shader_type canvas_item;
// Full-screen finish for the snow rally, drawn over the 3D view and under the
// HUD: speed-dependent motion blur, then one consistent color grade.
//
// Motion blur streaks the image away from the point the camera is moving
// toward (where the world appears to stream out from), stronger toward the
// edges and with speed, and is masked off around the player's car so it
// stays sharp and readable.
//
// The grade (on top of the filmic tone mapping the Environment applies):
// cool blue shadows, warm highlights, a touch more contrast and saturation,
// and a soft cool vignette.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float blur = 0.0;              // 0..1
uniform int samples = 8;
uniform vec2 focus = vec2(0.5, 0.3);   // screen UV the camera moves toward
uniform vec2 car_center = vec2(0.5, 0.6);
uniform vec2 car_radius = vec2(0.12, 0.12);
uniform bool grade = true;
uniform vec3 shadow_tint = vec3(0.93, 0.97, 1.07);
uniform vec3 highlight_tint = vec3(1.04, 1.0, 0.94);
uniform float contrast = 1.08;
uniform float saturation = 1.08;
uniform float vignette = 0.22;
uniform vec3 vignette_tint = vec3(0.72, 0.78, 0.9);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = texture(screen_tex, uv).rgb;
	if (blur > 0.001) {
		vec2 dir = uv - focus;
		float keep = smoothstep(0.8, 1.6, length((uv - car_center) / car_radius));
		float amt = blur * keep * clamp(length(dir) * 1.8, 0.0, 1.0);
		if (amt > 0.002) {
			vec3 acc = c;
			float n = 1.0;
			for (int i = 1; i < samples; i++) {
				float t = float(i) / float(samples - 1);
				acc += texture(screen_tex, uv - dir * amt * 0.09 * t).rgb;
				n += 1.0;
			}
			c = acc / n;
		}
	}
	if (grade) {
		float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
		c *= mix(shadow_tint, highlight_tint, smoothstep(0.1, 0.85, l));
		c = (c - 0.45) * contrast + 0.45;
		float l2 = dot(c, vec3(0.2126, 0.7152, 0.0722));
		c = mix(vec3(l2), c, saturation);
		vec2 v = (uv - 0.5) * vec2(1.0, 0.8);
		float vig = vignette * pow(clamp(length(v) * 1.35, 0.0, 1.0), 2.4);
		c = mix(c, c * vignette_tint, vig);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
