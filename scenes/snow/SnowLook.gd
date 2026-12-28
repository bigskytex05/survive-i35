class_name SnowLook
extends Node
## Turns a Race into the late-afternoon mountain snow rally. Add it as the
## last child of a Race scene (see SnowRally.tscn); remove it and the same
## stretch of road is built in the game's normal Texas look, which is how the
## before-and-after screenshots are made (tools/capture).
##
## Before the race builds anything it switches VisualTheme to SNOW, so the
## road chunks, trees, traffic and the player's car are built snowy. Once the
## race is ready it adds the sky and lighting, the frozen lake, the car's
## effects, the full-screen pass and the graphics panel. Gameplay, physics and
## controls are untouched.

const SKY_SHADER := preload("res://assets/shaders/snow/snow_sky.gdshader")
## Toward the sun: low (about 12 degrees up), ahead and to the left at the
## start, so trees on the left throw long shadows across the road.
const SUN_DIRECTION := Vector3(-0.8, 0.21, -0.55)
const SUN_COLOR := Color(1.0, 0.74, 0.5)
## The lake sits left of the road (past the oncoming lanes) on the opening
## straight, between the road and the low sun so the ice catches its glare.
## The road heads -Z from the origin, so d = x there.
const LAKE_CENTER := Vector3(-48.0, 0.0, -205.0)
const LAKE_RADIUS := Vector2(14.0, 42.0)

## Optional: an equirectangular HDR panorama (.hdr / .exr) to use instead of
## the built-in procedural sky. Sky, ambient light and reflections all follow.
@export var panorama: Texture2D

var race: Race
var environment: Environment
var lake: FrozenLake
var car_fx: SnowCarFX
var post: PostFX
var panel: GraphicsPanel

var _sun: DirectionalLight3D


func _enter_tree() -> void:
	race = get_parent() as Race
	VisualTheme.set_snow(true)
	VisualTheme.lake_center = LAKE_CENTER
	VisualTheme.lake_radius = LAKE_RADIUS
	var dir := SUN_DIRECTION.normalized()
	VisualTheme.sun_direction = dir
	RenderingServer.global_shader_parameter_set(&"sun_direction", dir)
	_sun = race.get_node("Sun") as DirectionalLight3D
	_sun.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), Vector3.ZERO)


func _exit_tree() -> void:
	VisualTheme.set_snow(false)
	# Shadow settings are global: put back the project's for the other levels.
	RenderingServer.directional_shadow_atlas_set_size(
		ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2))


func _ready() -> void:
	if not race.is_node_ready():
		await race.ready
	_setup_environment()
	race.ground.material_override = SnowMeshes.ground_material()
	race.ground.layers = FrozenLake.GROUND_LAYER
	var vignette := race.get_node_or_null("Vignette") as CanvasLayer
	if vignette:
		vignette.visible = false  # the color grade has its own

	lake = FrozenLake.new()
	lake.name = "FrozenLake"
	race.add_child(lake)
	lake.setup(LAKE_CENTER, LAKE_RADIUS, race.camera, environment)

	car_fx = SnowCarFX.new()
	race.add_child(car_fx)
	car_fx.setup(race.car)

	post = PostFX.new()
	post.camera = race.camera
	post.car = race.car
	race.add_child(post)
	panel = GraphicsPanel.new()
	race.add_child(panel)

	Graphics.changed.connect(_apply_settings)
	_apply_settings()


func _setup_environment() -> void:
	var we := race.get_node("WorldEnvironment") as WorldEnvironment
	# A copy: the Race scene's own Environment is shared with every other level.
	environment = we.environment.duplicate() as Environment
	var sky := Sky.new()
	if panorama:
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = panorama
		sky.sky_material = pano
	else:
		var mat := ShaderMaterial.new()
		mat.shader = SKY_SHADER
		sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color(0.7, 0.77, 0.88)
	environment.fog_light_energy = 1.0
	environment.fog_sun_scatter = 0.35
	environment.fog_depth_begin = 70.0
	environment.fog_depth_end = 480.0
	environment.fog_depth_curve = 1.4
	environment.fog_sky_affect = 0.2
	environment.tonemap_white = 4.0
	we.environment = environment
	_sun.light_color = SUN_COLOR
	_sun.light_energy = 1.7
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.2


func _apply_settings() -> void:
	var high := Graphics.is_high()
	# HDR sky lighting: the sky lights the scene and is what shiny things reflect.
	if Graphics.is_on(&"hdri"):
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		environment.ambient_light_energy = 0.6
		environment.ambient_light_sky_contribution = 1.0
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	else:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color(0.62, 0.66, 0.74)
		environment.ambient_light_energy = 0.55
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Filmic tone mapping goes with the grade; off = plain linear output.
	if Graphics.is_on(&"grade"):
		environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		environment.tonemap_exposure = 0.7
	else:
		environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		environment.tonemap_exposure = 0.85
	# Soft shadows: wide, blurred cascades on High, one tighter map on Low.
	# The cascades are stabilized by the engine (no shimmering as the camera
	# moves) and the splits blend into each other, so no seams show.
	# Desktop (Forward+) only: SSAO, SSIL, SSR, volumetric haze, TAA.
	DesktopExtras.apply(environment, get_viewport(), Color(0.85, 0.88, 0.95), 0.003)
	_sun.shadow_enabled = Graphics.is_on(&"shadows")
	if high:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_max_distance = 140.0
		_sun.directional_shadow_split_1 = 0.25
		_sun.directional_shadow_blend_splits = true
		_sun.shadow_blur = 2.5
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	else:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun.directional_shadow_max_distance = 80.0
		_sun.shadow_blur = 1.5
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
