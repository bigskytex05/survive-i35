class_name TexasLook
extends Node
## The game's main look: golden hour on I-35. Race adds this on its own
## (unless a scene brings another look, like the snow rally's SnowLook), and
## the garage and the showroom capture use it too.
##
## It sets up:
##  - an HDR sky (texas_sky.gdshader) that lights the scene and is what paint,
##    glass and chrome reflect;
##  - a low, warm sun with soft cascaded shadows, sized by the quality preset;
##  - filmic tone mapping with a little bloom on the sun glints and lamps,
##    and depth fog that takes on the sky's color with a warm sun scatter;
##  - the pasture shader on the ground and a warm full-screen color grade.
## Graphics settings (F2) switch the expensive pieces off on phones and web.

const SKY_SHADER := preload("res://assets/shaders/look/texas_sky.gdshader")
## Toward the sun: about 21 degrees up, right of the road and a little
## ahead at the start, so shadows fall long across the lanes.
const SUN_DIRECTION := Vector3(0.78, 0.36, -0.5)
const SUN_COLOR := Color(1.0, 0.83, 0.62)
const SKY_TOP := Color(0.33, 0.52, 0.82)
const SKY_HORIZON := Color(0.92, 0.85, 0.74)
const GROUND_TINT := Color(0.42, 0.38, 0.28)

var environment: Environment
var post: PostFX
var panel: GraphicsPanel

var _sun: DirectionalLight3D
var _world_env: WorldEnvironment
var _ground: MeshInstance3D
var _race: Race
## Short shadow range (the garage's turntable) or the full road.
var _close_up := false


## Inside a Race (added as a child; called from Race._ready).
func setup_race(race: Race) -> void:
	_race = race
	_apply_to(race.get_node("WorldEnvironment") as WorldEnvironment, race.get_node("Sun") as DirectionalLight3D, race.ground)
	var vignette := race.get_node_or_null("Vignette") as CanvasLayer
	if vignette:
		vignette.visible = false  # the grade has its own
	post = PostFX.new()
	post.camera = race.camera
	post.car = race.car
	race.add_child(post)
	_warm_grade()
	panel = GraphicsPanel.new()
	race.add_child(panel)


## In a scene with its own WorldEnvironment, Sun and ground (the garage).
func setup_scene(world_env: WorldEnvironment, sun: DirectionalLight3D, ground: MeshInstance3D, close_up := true) -> void:
	_close_up = close_up
	_apply_to(world_env, sun, ground)
	post = PostFX.new()
	add_child(post)
	_warm_grade()


## In an empty scene (tools): makes the environment, sun and a ground plane.
func setup_standalone(root: Node3D) -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	root.add_child.call_deferred(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child.call_deferred(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	ground.position.y = -0.02
	root.add_child.call_deferred(ground)
	_close_up = true
	_apply_to(we, sun, ground)
	var road := MeshInstance3D.new()
	road.mesh = LookMeshes.road_surface(120.0, 0.0)
	road.rotation.y = PI * 0.5
	road.position = Vector3(-10.0, 0.0, 10.0)
	root.add_child.call_deferred(road)


func _apply_to(world_env: WorldEnvironment, sun: DirectionalLight3D, ground: MeshInstance3D) -> void:
	_world_env = world_env
	_sun = sun
	_ground = ground
	var dir := SUN_DIRECTION.normalized()
	VisualTheme.sun_direction = dir
	RenderingServer.global_shader_parameter_set(&"sun_direction", dir)
	_sun.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), Vector3.ZERO)
	_sun.light_color = SUN_COLOR
	_sun.light_energy = 2.0
	_sun.shadow_bias = 0.05
	_sun.shadow_normal_bias = 1.6
	_sun.light_angular_distance = 0.0  # PCSS (Forward+ only) speckles at contact; shadow_blur softens instead
	# A copy: scenes share their Environment resource.
	environment = (world_env.environment.duplicate() if world_env.environment else Environment.new()) as Environment
	var sky := Sky.new()
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color(0.82, 0.8, 0.76)
	environment.fog_light_energy = 1.0
	environment.fog_sun_scatter = 0.25
	environment.fog_depth_begin = 60.0 if _close_up else 110.0
	environment.fog_depth_end = 420.0 if _close_up else 500.0
	environment.fog_depth_curve = 1.5
	environment.fog_sky_affect = 0.15
	environment.tonemap_white = 6.0
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.06
	environment.adjustment_contrast = 1.04
	world_env.environment = environment
	if ground:
		ground.material_override = LookMeshes.ground_material()
	VehicleMaterials.set_sky(SKY_TOP, SKY_HORIZON, GROUND_TINT)
	if not Graphics.changed.is_connected(_apply_settings):
		Graphics.changed.connect(_apply_settings)
	_apply_settings()


func _warm_grade() -> void:
	# Golden hour: warm highlights, faintly teal shadows, a soft amber vignette.
	post.set_grade(Vector3(0.95, 1.0, 1.04), Vector3(1.05, 1.0, 0.92), 1.06, 1.04, 0.2, Vector3(0.78, 0.68, 0.6))


func _exit_tree() -> void:
	if Graphics.changed.is_connected(_apply_settings):
		Graphics.changed.disconnect(_apply_settings)


func _apply_settings() -> void:
	if environment == null:
		return
	var high := Graphics.is_high()
	if Graphics.is_on(&"hdri"):
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		environment.ambient_light_energy = 0.7
		environment.ambient_light_sky_contribution = 1.0
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	else:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color(0.6, 0.64, 0.72)
		environment.ambient_light_energy = 0.6
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	if Graphics.is_on(&"grade"):
		var agx := ClassDB.class_get_integer_constant(&"Environment", &"TONE_MAPPER_AGX")
		environment.tonemap_mode = (agx if agx > 0 else Environment.TONE_MAPPER_FILMIC) as Environment.ToneMapper
		environment.tonemap_exposure = 0.95 if agx > 0 else 0.8
	else:
		environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		environment.tonemap_exposure = 0.7
	# Bloom on the sun's glints, chrome and lamps.
	environment.glow_enabled = Graphics.is_on(&"volumetric") or high
	environment.glow_intensity = 0.55
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Desktop (Forward+) only: SSAO, SSIL, SSR, volumetric haze, TAA.
	DesktopExtras.apply(environment, get_viewport() if is_inside_tree() else null, Color(0.9, 0.88, 0.84), 0.0003)
	_sun.shadow_enabled = Graphics.is_on(&"shadows")
	if high:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_max_distance = 40.0 if _close_up else 150.0
		_sun.directional_shadow_split_1 = 0.22
		_sun.directional_shadow_blend_splits = true
		_sun.shadow_blur = 1.6
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	else:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun.directional_shadow_max_distance = 30.0 if _close_up else 80.0
		_sun.shadow_blur = 1.2
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
