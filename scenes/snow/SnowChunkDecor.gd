class_name SnowChunkDecor
extends Node3D
## Dresses one road chunk for the snow rally (RoadChunk adds it when
## VisualTheme.snow is on). Every time the chunk is reused it re-scatters:
##
## - the chunk's tree spots become a mix of three spruce shapes and bare
##   aspens, each with its own height, girth, lean and tint;
## - granite boulders, half buried, beyond the fence;
## - smooth snow mounds that roll the flat snowfield into terrain;
## - soft contact shadows under every tree, rock and mound edge;
## - a few light shafts slanting down from the low sun past the trees;
## - plowed snowbanks along both edges of the road.
##
## Nothing here collides or touches gameplay: it all sits beyond the fence or
## is flat on the ground.

const CONTACT_SHADER := preload("res://assets/shaders/snow/contact_shadow.gdshader")
const SHAFT_SHADER := preload("res://assets/shaders/snow/light_shaft.gdshader")
const MAX_ROCKS := 18
const MAX_MOUNDS := 7
const MAX_SHAFTS := 6
const MAX_BLOBS := RoadChunk.MAX_TREES + MAX_ROCKS
## Trees and rocks keep this far from the lake's shore (meters).
const LAKE_MARGIN := 7.0

static var _contact_mat: ShaderMaterial
static var _shaft_mat: ShaderMaterial
static var _quad: QuadMesh

var _chunk: RoadChunk
var _trees: Array[MultiMeshInstance3D] = []   # spruce variants, then aspen
var _rocks: Array[MultiMeshInstance3D] = []
var _mounds: MultiMeshInstance3D
var _blobs: MultiMeshInstance3D
var _shafts: MultiMeshInstance3D
var _banks: MeshInstance3D
var _banks_open := false


func _ready() -> void:
	_chunk = get_parent() as RoadChunk
	name = "SnowDecor"
	var aabb := AABB(Vector3(-220.0, -2.0, -_chunk.length - 60.0), Vector3(440.0, 30.0, _chunk.length + 120.0))
	for i in SnowMeshes.SPRUCE_VARIANTS:
		_trees.append(_multimesh("Spruce%d" % i, SnowMeshes.spruce(i), RoadChunk.MAX_TREES, aabb, true))
	_trees.append(_multimesh("Aspens", SnowMeshes.aspen(), RoadChunk.MAX_TREES, aabb, true))
	for i in SnowMeshes.ROCK_VARIANTS:
		_rocks.append(_multimesh("Rocks%d" % i, SnowMeshes.rock(i), MAX_ROCKS, aabb, true))
	_mounds = _multimesh("Mounds", SnowMeshes.mound(), MAX_MOUNDS, aabb, false)
	_blobs = _multimesh("ContactShadows", _flat_quad(), MAX_BLOBS, aabb, false)
	_blobs.material_override = _contact_material()
	_blobs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shafts = _multimesh("LightShafts", _flat_quad(), MAX_SHAFTS, aabb, false)
	_shafts.material_override = _shaft_material()
	_shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_banks = MeshInstance3D.new()
	_banks.name = "Snowbanks"
	_banks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_banks)
	_refresh_banks(true)
	Graphics.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	_blobs.visible = Graphics.is_on(&"ao")
	_shafts.visible = Graphics.is_on(&"volumetric")


func _multimesh(node_name: String, mesh: Mesh, count: int, aabb: AABB, colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	inst.custom_aabb = aabb
	add_child(inst)
	return inst


func _refresh_banks(force := false) -> void:
	if force or _banks_open != _chunk.open_right:
		_banks_open = _chunk.open_right
		_banks.mesh = SnowMeshes.snowbanks(_chunk.length, _chunk.kappa, _banks_open)


## RoadChunk calls this after scattering its own trees (see on_spawned).
## Draws from its own generator, seeded by where the chunk is, so the road's
## layout (which shares the chunk's generator) is the same with or without snow.
func on_chunk_spawned(chunk: RoadChunk, _chunk_rng: RandomNumberGenerator) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(snappedf(chunk.start_s, 0.01)) ^ 0x5eed
	_refresh_banks()
	var blob_count := 0
	var counts: Array[int] = []
	counts.resize(_trees.size())
	counts.fill(0)
	# Reuse the chunk's tree spots (its clumps read naturally) and hide its oaks
	# and cedars.
	var spots: Array[Transform3D] = []
	for node_name: String in ["Oaks", "Cedars"]:
		var src := chunk.get_node_or_null(node_name) as MultiMeshInstance3D
		if src == null:
			continue
		for i in src.multimesh.visible_instance_count:
			spots.append(src.multimesh.get_instance_transform(i))
		src.visible = false
	# Mountain forest is denser than Texas pasture: add stands of spruce.
	for c in rng.randi_range(4, 7):
		var side := 1.0 if rng.randf() < 0.5 and not chunk.open_right else -1.0
		var cs := rng.randf_range(0.0, chunk.length)
		var cd := side * (RoadSpec.FENCE_D + 7.0 + pow(rng.randf(), 2.0) * 100.0)
		for t in rng.randi_range(3, 8):
			var p := RoadGeo.point(chunk.kappa, clampf(cs + rng.randf_range(-12, 12), 0.0, chunk.length),
				cd + rng.randf_range(-10, 10))
			if absf(RoadGeo.project(chunk.kappa, p).y) > RoadSpec.FENCE_D + 4.0:
				spots.append(Transform3D(Basis.IDENTITY, p))
	for spot in spots:
		var pos := spot.origin
		if _on_lake(pos):
			continue
		var kind := rng.randi_range(0, SnowMeshes.SPRUCE_VARIANTS - 1)
		if rng.randf() < 0.14:
			kind = SnowMeshes.SPRUCE_VARIANTS  # a bare aspen
		var tall := rng.randf_range(0.7, 1.45)
		var girth := tall * rng.randf_range(0.8, 1.15)
		var lean := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.05))
		var basis := lean * Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(girth, tall, girth))
		if counts[kind] >= RoadChunk.MAX_TREES:
			continue
		var mm := _trees[kind].multimesh
		mm.set_instance_transform(counts[kind], Transform3D(basis, pos + Vector3.DOWN * rng.randf_range(0.0, 0.3)))
		var tint := Color(1, 1, 1).lerp(Color(0.82, 0.9, 0.84), rng.randf()) * rng.randf_range(0.85, 1.1)
		tint.a = 1.0
		mm.set_instance_color(counts[kind], tint)
		counts[kind] += 1
		var shadow_r := (2.6 if kind < SnowMeshes.SPRUCE_VARIANTS else 1.2) * girth
		blob_count = _add_blob(blob_count, pos, shadow_r, 0.75)
	for k in _trees.size():
		_trees[k].multimesh.visible_instance_count = counts[k]

	# Boulders beyond the fence, often in little groups.
	var rock_counts: Array[int] = [0, 0, 0]
	var placed := 0
	var guard := 0
	while placed < 11 and guard < 40:
		guard += 1
		var side := 1.0 if rng.randf() < 0.5 and not chunk.open_right else -1.0
		var s := rng.randf_range(0.0, chunk.length)
		var d := side * (RoadSpec.FENCE_D + 2.5 + pow(rng.randf(), 1.5) * 90.0)
		for j in rng.randi_range(1, 3):
			var p := RoadGeo.point(chunk.kappa, clampf(s + rng.randf_range(-4, 4), 0.0, chunk.length),
				d + rng.randf_range(-4, 4))
			if absf(RoadGeo.project(chunk.kappa, p).y) < RoadSpec.FENCE_D + 2.0 or _on_lake(p):
				continue
			var v := rng.randi_range(0, SnowMeshes.ROCK_VARIANTS - 1)
			if rock_counts[v] >= MAX_ROCKS:
				continue
			var size := pow(rng.randf(), 2.0) * 3.2 + 0.5
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(
				Vector3(size * rng.randf_range(0.8, 1.3), size * rng.randf_range(0.6, 1.0), size))
			var sink := size * rng.randf_range(0.08, 0.3)
			var mm := _rocks[v].multimesh
			mm.set_instance_transform(rock_counts[v], Transform3D(basis, p + Vector3.DOWN * sink))
			var shade := rng.randf_range(0.85, 1.1)
			mm.set_instance_color(rock_counts[v], Color(shade, shade, shade * rng.randf_range(0.97, 1.04)))
			rock_counts[v] += 1
			blob_count = _add_blob(blob_count, p, size * 0.85, 0.85)
			placed += 1
	for v in _rocks.size():
		_rocks[v].multimesh.visible_instance_count = rock_counts[v]

	# Snow mounds roll the far ground.
	var mounds := 0
	for i in rng.randi_range(3, MAX_MOUNDS):
		var side := -1.0 if rng.randf() < 0.5 or chunk.open_right else 1.0
		var r := rng.randf_range(7.0, 22.0)
		var d := side * (RoadSpec.FENCE_D + r + rng.randf_range(4.0, 80.0))
		var p := RoadGeo.point(chunk.kappa, rng.randf_range(0.0, chunk.length), d)
		if _on_lake(p, r):
			continue
		var h := rng.randf_range(0.9, 3.5) * clampf(r / 14.0, 0.5, 1.3)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, h, r * rng.randf_range(0.6, 1.0)))
		_mounds.multimesh.set_instance_transform(mounds, Transform3D(basis, p))
		mounds += 1
	_mounds.multimesh.visible_instance_count = mounds

	# Light shafts: slanting from the sun down through gaps near tree clumps.
	var shafts := 0
	var sun := VisualTheme.sun_direction
	var local_sun := (chunk.global_transform.basis.inverse() * sun) if chunk.is_inside_tree() else sun
	for spot in spots:
		if shafts >= MAX_SHAFTS or rng.randf() > 0.25:
			continue
		var base := spot.origin + Vector3(rng.randf_range(-3, 3), 0.0, rng.randf_range(-3, 3))
		if _on_lake(base):
			continue
		var length := rng.randf_range(14.0, 26.0)
		var width := rng.randf_range(1.2, 3.0)
		# Encoded in the basis: Y = along the shaft (toward the sun), X = width.
		var axis := local_sun.normalized()
		var side := axis.cross(Vector3.UP).normalized()
		var basis := Basis(side * width, axis * length, side.cross(axis))
		_shafts.multimesh.set_instance_transform(shafts, Transform3D(basis, base))
		shafts += 1
	_shafts.multimesh.visible_instance_count = shafts
	_blobs.multimesh.visible_instance_count = blob_count


func _add_blob(count: int, pos: Vector3, radius: float, strength: float) -> int:
	if count >= MAX_BLOBS:
		return count
	var basis := Basis.from_scale(Vector3(radius * 2.0, 1.0, radius * 2.0 * (1.0 + 0.2 * strength)))
	# Strength goes in the unused Y scale's sign-free slot: the shader reads it.
	basis.y = Vector3(0, strength, 0)
	_blobs.multimesh.set_instance_transform(count, Transform3D(basis, Vector3(pos.x, 0.03, pos.z)))
	return count + 1


func _on_lake(local_pos: Vector3, margin := LAKE_MARGIN) -> bool:
	if VisualTheme.lake_radius.x <= 0.0:
		return false
	return VisualTheme.on_lake(_chunk.transform * local_pos, margin)


## A 1 x 1 quad lying flat (for blobs) whose UVs span 0..1.
static func _flat_quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
		_quad.orientation = PlaneMesh.FACE_Y
	return _quad


static func _contact_material() -> ShaderMaterial:
	if _contact_mat == null:
		_contact_mat = ShaderMaterial.new()
		_contact_mat.shader = CONTACT_SHADER
	return _contact_mat


static func _shaft_material() -> ShaderMaterial:
	if _shaft_mat == null:
		_shaft_mat = ShaderMaterial.new()
		_shaft_mat.shader = SHAFT_SHADER
	return _shaft_mat
