class_name VisualTheme
extends RefCounted
## Which look the world is built in. TEXAS is the game's normal golden-hour
## look; SNOW is the late-afternoon mountain snow rally being tried out on one
## test section (scenes/snow/SnowRally.tscn). Only that scene switches it on,
## so every existing level keeps building exactly as before.
##
## Code-built meshes are cached with their material baked in, so switching
## clears those caches and the next build picks up the right materials.

static var snow := false
## The frozen lake, in world space (x, z = center; y unused). Tree and rock
## scattering keeps clear of it. Radius <= 0 means there is no lake.
static var lake_center := Vector3.ZERO
static var lake_radius := Vector2.ZERO
## Toward the sun, world space (also the sun_direction shader global).
static var sun_direction := Vector3(-0.8, 0.21, -0.55).normalized()


static func set_snow(on: bool) -> void:
	if on == snow:
		return
	snow = on
	if not on:
		lake_radius = Vector2.ZERO
	Materials.clear_cache()
	RoadMeshBuilder.clear_cache()
	Foliage.clear_cache()
	CarModel.clear_cache()
	TrafficModel.clear_cache()
	SnowMeshes.clear_cache()
	SnowCarKit.clear_cache()


## Is world point p (x, z) on the lake, with `margin` meters to spare?
static func on_lake(p: Vector3, margin := 0.0) -> bool:
	if lake_radius.x <= 0.0:
		return false
	var dx := (p.x - lake_center.x) / (lake_radius.x + margin)
	var dz := (p.z - lake_center.z) / (lake_radius.y + margin)
	return dx * dx + dz * dz < 1.0
