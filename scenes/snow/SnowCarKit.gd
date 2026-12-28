class_name SnowCarKit
extends RefCounted
## Rally dressing for the player's car in the snow section (CarModel calls in
## here when VisualTheme.snow is on). Purely visual: the car's size, collision
## and handling don't change.
##
## - extra parts: wheel-arch flares, mud flaps, mirrors, a roof rack with a
##   light bar, and twin white livery stripes over the roof and hood;
## - knobbly snow tires with dished rims;
## - a material with real surfaces (glossy paint, glass, chrome, matte
##   rubber) plus dirty slush and snow crust built up low on the body and
##   behind the wheels.

const CAR_SHADER := preload("res://assets/shaders/snow/snow_car.gdshader")
const STRIPE := Color(0.96, 0.96, 0.93)
const RACK := Color(0.12, 0.12, 0.13)
const LAMP := Color(1.0, 0.97, 0.88)
## The rally orange that stands out against the snow.
const RALLY_ORANGE := Color(1.0, 0.4, 0.05)

static var _wheels: Dictionary = {}
static var _tire_mat: ShaderMaterial


static func body_material(paint: Color, data: CarData) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CAR_SHADER
	mat.set_shader_parameter("paint", paint)
	mat.set_shader_parameter("glass", Palette.GLASS)
	mat.set_shader_parameter("tire", Palette.TIRE)
	mat.set_shader_parameter("chrome", Palette.HUB)
	mat.set_shader_parameter("trim", Palette.TRIM)
	mat.set_shader_parameter("car_size", data.size)
	return mat


## Body-mesh parts. `axles` = (front z, rear z) as the body builders return.
static func add_parts(mk: MeshKit, data: CarData, axles: Vector2, r: float) -> void:
	mk.xf = Transform3D.IDENTITY
	var w := data.size.x
	var h := data.size.y
	var l := data.size.z
	# Where the roof is (z from, z to), per body style.
	var roof: Vector2
	var roof_y := h - 0.04
	match data.body_style:
		CarData.BodyStyle.PICKUP:
			roof = Vector2(-l * 0.5 + l * 0.32, l * 0.1)
			roof_y = h + 0.02
		CarData.BodyStyle.HATCH:
			roof = Vector2(l * 0.05 - l * 0.31, l * 0.05 + l * 0.31)
		_:
			roof = Vector2(l * 0.08 - l * 0.3, l * 0.08 + l * 0.3)
	# Flares over each wheel and mud flaps behind them.
	for z: float in [axles.x, axles.y]:
		for x: float in [-1.0, 1.0]:
			var fx := x * (w * 0.5 + 0.02)
			mk.box(Vector3(fx, r * 1.95, z), Vector3(0.1, 0.12, r * 2.5), RACK)
			mk.box(Vector3(fx, r * 1.55, z - r * 1.15), Vector3(0.1, r * 0.8, 0.12), RACK)
			mk.box(Vector3(fx, r * 1.55, z + r * 1.15), Vector3(0.1, r * 0.8, 0.12), RACK)
			mk.box(Vector3(x * (w * 0.5 - 0.12), r * 0.55, z + r + 0.12), Vector3(0.34, r * 0.9, 0.04), RACK)
	# Mirrors at the front of the cabin.
	for x: float in [-1.0, 1.0]:
		mk.box(Vector3(x * (w * 0.5 + 0.12), h * 0.66, roof.x + 0.25), Vector3(0.22, 0.14, 0.1), RACK)
	# Roof rack with a four-lamp light bar up front.
	var rack_y := roof_y + 0.12
	for x: float in [-1.0, 1.0]:
		mk.box(Vector3(x * w * 0.36, rack_y, (roof.x + roof.y) * 0.5), Vector3(0.06, 0.06, roof.y - roof.x - 0.2), RACK)
	for z: float in [roof.x + 0.15, roof.y - 0.15]:
		mk.box(Vector3(0, rack_y + 0.04, z), Vector3(w * 0.78, 0.05, 0.06), RACK)
	for i in 4:
		var lx := (i - 1.5) * w * 0.19
		mk.box(Vector3(lx, rack_y + 0.14, roof.x + 0.12), Vector3(w * 0.15, w * 0.11, 0.09), RACK)
		mk.box(Vector3(lx, rack_y + 0.14, roof.x + 0.07), Vector3(w * 0.12, w * 0.08, 0.02), LAMP)
	# Twin livery stripes over the roof and the hood.
	for x: float in [-0.13, 0.13]:
		mk.box(Vector3(x * w, roof_y + 0.013, (roof.x + roof.y) * 0.5), Vector3(w * 0.1, 0.02, roof.y - roof.x - 0.1), STRIPE)
	var hood_top := h * (0.62 if data.body_style == CarData.BodyStyle.PICKUP else 0.66 if data.body_style == CarData.BodyStyle.SUV else 0.6)
	var hood_len := roof.x - (-l * 0.5)
	for x: float in [-0.13, 0.13]:
		mk.box(Vector3(x * w, hood_top + 0.012, -l * 0.5 + hood_len * 0.5), Vector3(w * 0.1, 0.02, hood_len - 0.05), STRIPE)


## Knobbly snow tire: twelve sides, a tread block on every other facet, and a
## dished rim with five spokes.
static func wheel_mesh(radius: float) -> ArrayMesh:
	var key := snappedf(radius, 0.01)
	if _wheels.has(key):
		return _wheels[key]
	var mk := MeshKit.new()
	var width := 0.42
	var sides := 12
	mk.xf = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
	mk.prism(Vector3(0, -width * 0.5, 0), radius - 0.03, radius - 0.03, width, sides, Palette.TIRE, true, true)
	for i in sides:
		if i % 2 == 1:
			continue
		var a := TAU * (i + 0.5) / sides
		var dir := Vector3(cos(a), 0.0, sin(a))
		for k: float in [-1.0, 1.0]:
			var c := dir * (radius - 0.01) + Vector3(0, k * width * 0.22, 0)
			var basis := Basis(Vector3.UP, -a)
			var xf := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO) * Transform3D(basis, c)
			mk.xf = xf
			mk.box(Vector3.ZERO, Vector3(0.07, width * 0.4, 0.15), Palette.TIRE.darkened(0.1))
	mk.xf = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
	for y: float in [-width * 0.5 - 0.005, width * 0.5 + 0.005]:
		mk.prism(Vector3(0, y - 0.01, 0), radius * 0.62, radius * 0.62, 0.02, sides, Palette.HUB.darkened(0.35), true, true)
		for s in 5:
			var a := TAU * s / 5.0
			mk.xf = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO) * Transform3D(Basis(Vector3.UP, a), Vector3(0, y, 0))
			mk.box(Vector3(radius * 0.3, 0.0, 0.0), Vector3(radius * 0.6, 0.035, 0.07), Palette.HUB)
		mk.xf = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
		mk.prism(Vector3(0, y - 0.02, 0), 0.07, 0.07, 0.04, 6, Palette.HUB, true, true)
	var mesh := mk.commit()
	_wheels[key] = mesh
	return mesh


## Tires and rims: no snow settling on a spinning wheel, rubber stays matte.
static func tire_material() -> ShaderMaterial:
	if _tire_mat == null:
		_tire_mat = ShaderMaterial.new()
		_tire_mat.shader = Materials.SNOW_SHADER
		_tire_mat.set_shader_parameter("use_vertex_color", true)
		_tire_mat.set_shader_parameter("snow_amount", 0.0)
		_tire_mat.set_shader_parameter("roughness", 0.9)
		_tire_mat.set_shader_parameter("ao_reach", 0.0)
	return _tire_mat


static func clear_cache() -> void:
	_wheels.clear()
