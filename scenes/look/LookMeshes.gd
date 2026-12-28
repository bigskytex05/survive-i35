class_name LookMeshes
extends RefCounted
## Meshes and materials for the game's main look (TexasLook): the road surface
## as one band per chunk drawn by texas_road.gdshader, and the pasture.

const ROAD_SHADER := preload("res://assets/shaders/look/texas_road.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/look/texas_ground.gdshader")

static var _road: Dictionary = {}
static var _road_mat: ShaderMaterial
static var _ground_mat: ShaderMaterial


## The whole carriageway, gravel edge to gravel edge, with UV = (d, s) and
## tangents along +d. Cached by shape, like RoadMeshBuilder.
static func road_surface(length: float, kappa: float) -> ArrayMesh:
	var key := "%.2f|%.7f" % [length, kappa]
	if _road.has(key):
		return _road[key]
	var edge := RoadSpec.shoulder_outer_edge() + RoadSpec.GRAVEL_WIDTH
	var cross: Array[float] = [-edge, -RoadSpec.LANE0_EDGE, -RoadSpec.MEDIAN_HALF_BASE, 0.0,
		RoadSpec.MEDIAN_HALF_BASE, RoadSpec.LANE0_EDGE, edge]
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
			st.add_index(a)
			st.add_index(e)
			st.add_index(b)
			st.add_index(a)
			st.add_index(c)
			st.add_index(e)
	var mesh := st.commit()
	mesh.surface_set_material(0, road_material())
	_road[key] = mesh
	return mesh


static func road_material() -> ShaderMaterial:
	if _road_mat == null:
		_road_mat = ShaderMaterial.new()
		_road_mat.shader = ROAD_SHADER
	return _road_mat


static func ground_material() -> ShaderMaterial:
	if _ground_mat == null:
		_ground_mat = ShaderMaterial.new()
		_ground_mat.shader = GROUND_SHADER
	return _ground_mat


static func clear_cache() -> void:
	_road.clear()
