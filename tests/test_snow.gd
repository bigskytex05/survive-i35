extends TestSuite
## The snow rally test section: it builds in the snow look, drives exactly
## like the normal game, every effect switches on and off, the wheel spray
## stays under its cap, and leaving it puts every other level back to normal.

const SNOW_SCENE := preload("res://scenes/snow/SnowRally.tscn")


func _start_snow(level: LevelData = null) -> Race:
	var race := SNOW_SCENE.instantiate() as Race
	race.countdown_seconds = 0.0
	race.traffic_enabled = false
	if level:
		race.level = level
	(race.get_node("RoadManager") as RoadManager).rng_seed = 1234
	add_child(race)
	await get_tree().physics_frame  # the same wait as start_race()
	return race


func test_snow_section_builds_snowy() -> void:
	var race := await _start_snow()
	check(VisualTheme.snow, "the snow theme is on")
	var chunk := race.road.get_child(0) as RoadChunk
	check(chunk.has_node("SnowDecor"), "road chunks get snow dressing")
	var surface := chunk.get_node("Surface") as MeshInstance3D
	check((surface.mesh.surface_get_material(0) as ShaderMaterial).shader.resource_path.ends_with("snow_road.gdshader"),
		"the road is snow-packed")
	var body := race.car.model.get_node("BodyPivot/Body") as MeshInstance3D
	var grimy := false
	for i in body.mesh.get_surface_count():
		var mat := body.get_surface_override_material(i) as ShaderMaterial
		if mat and mat.get_shader_parameter("grime") == 1.0:
			grimy = true
	check(grimy, "the car wears grime")
	check(race.paint.is_equal_approx(SnowCarKit.RALLY_ORANGE), "the car is rally orange")
	check(race.find_child("FrozenLake", false, false) != null, "the frozen lake is there")
	check(race.find_child("SnowCarFX", false, false) != null, "the car's snow effects are there")
	await end_race(race)
	check(not VisualTheme.snow, "leaving the section turns the snow theme off")


func test_other_levels_are_untouched_afterwards() -> void:
	var snow := await _start_snow()
	await end_race(snow)
	var race := await start_race(make_level(), false)
	var chunk := (race.get_node("RoadManager") as RoadManager).get_child(0) as RoadChunk
	check(not chunk.has_node("SnowDecor"), "no snow dressing on a normal level")
	check(Materials.vertex_colored().shader == Materials.FLAT_SHADER, "the normal toy material is back")
	var surface := chunk.get_node("Surface") as MeshInstance3D
	check(not (surface.mesh.surface_get_material(0) as ShaderMaterial).shader.resource_path.contains("snow"),
		"the normal road surface is back")
	await end_race(race)


## Same level, seed and inputs with and without the snow look: the car ends up
## in exactly the same place at the same speed.
func test_driving_is_unchanged() -> void:
	var level := make_level()
	var results: Array[Vector3] = []
	for snowy: bool in [false, true]:
		var race: Race
		if snowy:
			race = await _start_snow(level)
		else:
			race = await start_race(level, false) as Race
		await hold([&"accelerate"], 90)
		await hold([&"accelerate", &"steer_left"], 30)
		await hold([&"brake"], 20)
		results.append(Vector3(race.car.road_s, race.car.road_d, race.car.speed))
		await end_race(race)
	check_vec_near(results[1], results[0], 0.0001, "snow vs normal: s, d and speed match")


func test_every_effect_switches() -> void:
	var race := await _start_snow()
	var fx := race.find_child("SnowCarFX", false, false) as SnowCarFX
	var post := race.find_child("PostFX", false, false) as PostFX
	var sun := race.get_node("Sun") as DirectionalLight3D
	var env := (race.get_node("WorldEnvironment") as WorldEnvironment).environment
	Graphics.set_quality(Graphics.Quality.HIGH, false)
	check(Graphics.is_on(&"reflection") and Graphics.is_on(&"motion_blur"), "High has the expensive effects")
	for e: StringName in Graphics.EFFECTS:
		Graphics.set_effect(e, false, false)
		check(not Graphics.is_on(e), "%s turns off" % e)
	check(not sun.shadow_enabled, "shadows off")
	check(env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR, "sky lighting off")
	check(env.tonemap_mode == Environment.TONE_MAPPER_LINEAR, "filmic tone mapping off with the grade")
	check(not (fx.get_node("SnowSpray") as Node3D).visible, "spray off")
	check(not post.get_child(0).visible, "no full-screen pass with blur and grade off")
	Graphics.set_quality(Graphics.Quality.LOW, false)
	check(not Graphics.is_on(&"reflection") and not Graphics.is_on(&"motion_blur"), "Low drops reflection and blur")
	check(sun.shadow_enabled and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL, "Low: one shadow map")
	Graphics.set_quality(Graphics.Quality.HIGH, false)
	check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "High: two blended cascades")
	await end_race(race)
	Graphics.set_quality(Graphics.default_quality(), false)


func test_spray_follows_slip_and_stays_capped() -> void:
	var race := await _start_snow()
	var fx := race.find_child("SnowCarFX", false, false) as SnowCarFX
	Graphics.set_quality(Graphics.Quality.LOW, false)
	place_player(race.car, race.road, 100.0, RoadSpec.lane_center(1), 25.0)
	await hold([], 30)
	var cruising := fx.puff_count()
	var peak := 0
	for i in 120:
		# Keep the car sliding sideways.
		race.car.velocity += RoadGeo.right(race.car.yaw) * 1.2
		await hold([&"accelerate"], 1)
		peak = maxi(peak, fx.puff_count())
	check(peak > cruising, "sliding throws more snow (%d puffs vs %d cruising)" % [peak, cruising])
	check(peak <= SnowCarFX.LOW_PUFFS, "never more than Low's cap (%d)" % peak)
	await end_race(race)
	Graphics.set_quality(Graphics.default_quality(), false)
