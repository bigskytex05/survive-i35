class_name DesktopExtras
extends RefCounted
## Extra effects for desktop builds running the Forward+ renderer (see
## project.godot: rendering_method.pc = forward_plus; phones and the web stay
## on Compatibility, where none of this exists). Everything here is
## additive: drop this file and the call in TexasLook/SnowLook, and the game
## looks exactly like the Compatibility build.
##
## On High: screen-space ambient occlusion (contact shadows under cars,
## between barrier and road), screen-space reflections, thin volumetric fog that lets the
## low sun scatter through the haze, and temporal anti-aliasing.


static func available() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


## Turns the extras on or off to match the graphics settings.
static func apply(env: Environment, viewport: Viewport, fog_color: Color, fog_density := 0.0035) -> void:
	if env == null or not available():
		return
	# Vertex colors are sRGB; Forward+ doesn't convert them (Compatibility does).
	RenderingServer.global_shader_parameter_set(&"fx_vertex_srgb", 1.0)
	var on := Graphics.is_high()
	env.ssao_enabled = on and Graphics.is_on(&"ao")
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.15
	env.ssil_enabled = false  # noisy on thin road props; SSAO is enough
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.ssr_enabled = on and Graphics.is_on(&"reflection")
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.2
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	env.volumetric_fog_enabled = on and Graphics.is_on(&"volumetric")
	env.volumetric_fog_density = fog_density
	env.volumetric_fog_albedo = fog_color
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 160.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_ambient_inject = 0.0
	env.fog_aerial_perspective = 0.15
	# Forward+ integrates the HDR sky into ambient light more fully than
	# Compatibility does; pull it back so shading keeps its contrast.
	if env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY:
		env.ambient_light_energy = 0.42
	if viewport:
		viewport.use_taa = on
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if on else Viewport.SCREEN_SPACE_AA_FXAA
		viewport.msaa_3d = Viewport.MSAA_DISABLED if on else Viewport.MSAA_2X
