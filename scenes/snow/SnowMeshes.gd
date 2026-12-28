class_name SnowMeshes
extends RefCounted
## Meshes for the snow rally test section, built in code and cached like the
## rest of the game's geometry: the snow-packed road surface, plowed snowbanks,
## several spruces and bare aspens, granite boulders, smooth snow mounds, and
## the quads used for contact shadows and light shafts.
##
## Trees and rocks come in several seeded variants so neighbors don't match;
## the scatter code adds random size, squash, rotation and tint on top.

const ROAD_SHADER := preload("res://assets/shaders/snow/snow_road.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/snow/snow_ground.gdshader")

const SPRUCE_VARIANTS := 3
const ROCK_VARIANTS := 3
const BANK_HEIGHT := 0.5
const BANK_WIDTH := 3.2

const SPRUCE_GREEN := Color(0.2, 0.3, 0.23)
const SPRUCE_DARK := Color(0.13, 0.21, 0.17)
const BARK := Color(0.33, 0.26, 0.21)
const ASPEN_BARK := Color(0.82, 0.8, 0.74)
const ASPEN_MARK := Color(0.2, 0.19, 0.18)
const GRANITE := Color(0.5, 0.49, 0.5)

static var _road: Dictionary = {}
static var _banks: Dictionary = {}
static var _spruces: Array[ArrayMesh] = []
static var _rocks: Array[ArrayMesh] = []
static var _aspen: ArrayMesh
static var _mound: ArrayMesh
static var _road_mat: ShaderMaterial
static var _ground_mat: ShaderMaterial
static var _bank_mat: ShaderMaterial


static func clear_cache() -> void:
	_road.clear()
	_banks.clear()
	_spruces.clear()
	_rocks.clear()
	_aspen = null
	_mound = null


## The open snowfield material (the ground plane uses it too).
static func ground_material() -> ShaderMaterial:
	if _ground_mat == null:
		_ground_mat = ShaderMaterial.new()
		_ground_mat.shader = GROUND_SHADER
	return _ground_mat


## Deep snow: banks and mounds never show bare ground.
static func bank_material() -> ShaderMaterial:
	if _bank_mat == null:
		_bank_mat = ShaderMaterial.new()
		_bank_mat.shader = GROUND_SHADER
		_bank_mat.set_shader_parameter("bare_amount", 0.0)
	return _bank_mat


# --- Road ---------------------------------------------------------------------

## The whole carriageway as one band from gravel edge to gravel edge with
## UV = (d, s) and tangents along +d, for snow_road.gdshader.
static func road_surface(length: float, kappa: float) -> ArrayMesh:
	var key := "%.2f|%.7f" % [length, kappa]
	if _road.has(key):
		return _road[key]
	var edge := RoadSpec.shoulder_outer_edge() + RoadSpec.GRAVEL_WIDTH
	var cross: Array[float] = [-edge, -RoadSpec.LANE0_EDGE, 0.0, RoadSpec.LANE0_EDGE, edge]
	var steps := 1 if absf(kappa) < RoadGeo.EPS else maxi(1, ceili(length / RoadMeshBuilder.CURVE_STEP))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps + 1:
		var s := length * i / steps
		var r := RoadGeo.right(RoadGeo.heading(kappa, s))
		for d in cross:
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(r, 1.0))
			st.set_uv(Vector2(d, s))
			st.add_vertex(RoadGeo.point(kappa, s, d))
	var w := cross.size()
	for i in steps:
		for j in w - 1:
			var a := i * w + j
			var b := a + 1
			var c := a + w
			var e := c + 1
			# Clockwise from above = front-facing (see MeshKit).
			st.add_index(a)
			st.add_index(e)
			st.add_index(b)
			st.add_index(a)
			st.add_index(c)
			st.add_index(e)
	var mesh := st.commit()
	if _road_mat == null:
		_road_mat = ShaderMaterial.new()
		_road_mat.shader = ROAD_SHADER
	mesh.surface_set_material(0, _road_mat)
	_road[key] = mesh
	return mesh


## Plowed snowbanks along both outer edges (just the far side when the
## player's side is open). The ridge's height and width wobble with a
## pattern that repeats every 12 m, so banks line up from chunk to chunk.
static func snowbanks(length: float, kappa: float, open_right: bool) -> ArrayMesh:
	var key := "%.2f|%.7f|%s" % [length, kappa, open_right]
	if _banks.has(key):
		return _banks[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := RoadSpec.shoulder_outer_edge() + RoadSpec.GRAVEL_WIDTH * 0.4
	var profile: Array[Vector2] = []  # (offset beyond inner, height fraction)
	for k in 9:
		var t := float(k) / 8.0
		# Steep where the plow cut it, then a long gentle tail into the field.
		profile.append(Vector2(t, smoothstep(0.0, 0.2, t) * pow(1.0 - smoothstep(0.2, 1.0, t), 1.4)))
	var steps := maxi(1, ceili(length / 1.5))
	var base := 0
	for side: float in ([-1.0] if open_right else [1.0, -1.0]):
		for i in steps + 1:
			var s := length * i / steps
			var wobble := 0.75 + 0.15 * sin(s * TAU / 12.0) + 0.1 * sin(s * TAU / 6.0 + 1.3)
			var width := BANK_WIDTH * (0.9 + 0.1 * sin(s * TAU / 12.0 + 0.7))
			for p in profile:
				var d := (inner + p.x * width) * side
				var h := p.y * BANK_HEIGHT * wobble - 0.05
				st.set_uv(Vector2(d, s))
				st.add_vertex(RoadGeo.point(kappa, s, d) + Vector3.UP * h)
		var w := profile.size()
		for i in steps:
			for j in w - 1:
				var a := base + i * w + j
				var b := a + 1
				var c := a + w
				var e := c + 1
				if side > 0.0:
					st.add_index(a)
					st.add_index(e)
					st.add_index(b)
					st.add_index(a)
					st.add_index(c)
					st.add_index(e)
				else:
					st.add_index(a)
					st.add_index(b)
					st.add_index(e)
					st.add_index(a)
					st.add_index(e)
					st.add_index(c)
		base += (steps + 1) * w
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, bank_material())
	_banks[key] = mesh
	return mesh


# --- Trees and rocks ------------------------------------------------------------

## Spruce variant i (0 .. SPRUCE_VARIANTS - 1): stacked, drooping tiers that
## catch snow on their upper faces, each a different shape.
static func spruce(i: int) -> ArrayMesh:
	if _spruces.is_empty():
		for v in SPRUCE_VARIANTS:
			_spruces.append(_build_spruce(v))
	return _spruces[i % SPRUCE_VARIANTS]


static func aspen() -> ArrayMesh:
	if _aspen == null:
		_aspen = _build_aspen()
	return _aspen


static func rock(i: int) -> ArrayMesh:
	if _rocks.is_empty():
		for v in ROCK_VARIANTS:
			_rocks.append(_build_rock(v))
	return _rocks[i % ROCK_VARIANTS]


## A smooth snow hump, radius 1 and height 1 (scaled per instance), whose rim
## sits just under the ground so it rises out of the snowfield with no seam.
static func mound() -> ArrayMesh:
	if _mound == null:
		_mound = _build_mound()
	return _mound


static func _build_spruce(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + variant * 31
	var mk := MeshKit.new()
	var height := [9.0, 7.0, 11.0][variant % 3] as float
	var width := [2.3, 2.6, 2.0][variant % 3] as float
	mk.prism(Vector3.ZERO, 0.24, 0.16, 1.4, 6, BARK)
	var tiers := 5 + variant % 3
	for t in tiers:
		var k := float(t) / tiers
		var y := 0.9 + k * (height - 2.2)
		var r := width * (1.0 - k * 0.82) * rng.randf_range(0.9, 1.1)
		var h := 1.5 + (1.0 - k) * 0.9
		var color := SPRUCE_GREEN.lerp(SPRUCE_DARK, rng.randf())
		_tier(mk, Vector3(0, y, 0), r, h, 9, color, rng)
	_tier(mk, Vector3(0, height - 1.4, 0), 0.5, 1.6, 6, SPRUCE_DARK, rng)
	return mk.commit()


## A drooping cone: jittered rim below the base height, apex above.
static func _tier(mk: MeshKit, base: Vector3, r: float, h: float, sides: int, color: Color,
		rng: RandomNumberGenerator) -> void:
	var apex := base + Vector3(rng.randf_range(-0.08, 0.08), h, rng.randf_range(-0.08, 0.08))
	var rim: Array[Vector3] = []
	var turn := rng.randf() * TAU
	for i in sides:
		var a := turn + TAU * i / sides
		var rr := r * rng.randf_range(0.82, 1.12)
		rim.append(base + Vector3(cos(a) * rr, -rng.randf_range(0.15, 0.45), sin(a) * rr))
	for i in sides:
		var p0 := rim[i]
		var p1 := rim[(i + 1) % sides]
		var mid := (p0 + p1) * 0.5
		var out := Vector3(mid.x - base.x, 0.0, mid.z - base.z).normalized()
		var n := (p1 - p0).cross(apex - p0).normalized()
		if n.dot(out) < 0.0:
			n = -n
		mk.tri(p0, p1, apex, n, color.lightened(rng.randf_range(-0.05, 0.05)))
		mk.tri(p0, p1, base + Vector3.UP * 0.1, Vector3.DOWN, color.darkened(0.35))


static func _build_aspen() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var mk := MeshKit.new()
	mk.prism(Vector3.ZERO, 0.18, 0.1, 7.5, 6, ASPEN_BARK)
	for y: float in [1.2, 2.3, 3.1, 4.4, 5.6]:
		mk.prism(Vector3(0, y, 0), 0.19, 0.17, 0.12, 6, ASPEN_MARK, false)
	# Bare branches reaching up and out.
	for i in 9:
		var y := rng.randf_range(3.2, 7.0)
		var a := rng.randf() * TAU
		var length := rng.randf_range(1.0, 2.2) * (1.2 - y / 9.0)
		var dir := Vector3(cos(a), rng.randf_range(0.7, 1.3), sin(a)).normalized()
		mk.xf = Transform3D(Basis(Quaternion(Vector3.UP, dir)), Vector3(0, y, 0))
		mk.prism(Vector3.ZERO, 0.05, 0.02, length, 4, ASPEN_BARK.darkened(0.15))
	mk.xf = Transform3D.IDENTITY
	return mk.commit()


## A granite boulder: a lumpy, flattened icosahedron, each face its own shade.
static func _build_rock(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + variant * 17
	var mk := MeshKit.new()
	var t := (1.0 + sqrt(5.0)) * 0.5
	var raw: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	var faces: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]
	var squash := Vector3(rng.randf_range(0.9, 1.3), rng.randf_range(0.5, 0.75), rng.randf_range(0.8, 1.1))
	var verts: Array[Vector3] = []
	for v in raw:
		verts.append(v.normalized() * squash * rng.randf_range(0.78, 1.18) * 0.5 + Vector3(0, 0.12, 0))
	for f in faces:
		var a := verts[f.x]
		var b := verts[f.y]
		var c := verts[f.z]
		var shade := GRANITE.lightened(rng.randf_range(-0.12, 0.1)).lerp(Color(0.45, 0.42, 0.38), rng.randf() * 0.3)
		mk.tri(a, b, c, ((a + b + c) / 3.0 - Vector3(0, 0.12, 0)).normalized(), shade)
	return mk.commit()


static func _build_mound() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 7
	var segs := 14
	st.set_uv(Vector2.ZERO)
	st.add_vertex(Vector3(0, 1.0, 0))
	for r in range(1, rings + 1):
		var k := float(r) / rings
		var h := pow(1.0 - k * k, 2.0) * 1.05 - 0.05
		for s in segs:
			var a := TAU * s / segs
			st.add_vertex(Vector3(cos(a) * k, h, sin(a) * k))
	for s in segs:
		st.add_index(0)
		st.add_index(1 + s)
		st.add_index(1 + (s + 1) % segs)
	for r in range(1, rings):
		var a0 := 1 + (r - 1) * segs
		var a1 := 1 + r * segs
		for s in segs:
			var s1 := (s + 1) % segs
			st.add_index(a0 + s)
			st.add_index(a1 + s1)
			st.add_index(a0 + s1)
			st.add_index(a0 + s)
			st.add_index(a1 + s)
			st.add_index(a1 + s1)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, bank_material())
	return mesh
