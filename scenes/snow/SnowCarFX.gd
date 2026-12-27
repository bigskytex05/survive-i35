class_name SnowCarFX
extends Node3D
## Effects that ride along with the player's car in the snow. They only read
## the car's state; nothing here feeds back into driving.
##
## - Snow spray from each wheel, more with speed and much more with wheel
##   slip (sliding sideways, spinning out, hard braking, hard steering).
##   One pooled MultiMesh, capped at MAX_PUFFS (High) or a third of that (Low).
## - Fresh tire tracks behind the rear wheels.
## - Low-beam headlights: visible beams and a pool on the road, plus real spot
##   lights on High.
## - Soft contact shadows under the tires and the body.

const SPRAY_SHADER := preload("res://assets/shaders/snow/snow_spray.gdshader")
const TRAIL_SHADER := preload("res://assets/shaders/snow/tire_trail.gdshader")
const CONTACT_SHADER := preload("res://assets/shaders/snow/contact_shadow.gdshader")
const MAX_PUFFS := 160
const LOW_PUFFS := 48
const GRAVITY := 7.0
const TRAIL_POINTS := 140
const TRAIL_STEP := 0.35          # meters between trail points
const TRAIL_LIFE := 9.0           # seconds a track takes to fade
const TRAIL_WIDTH := 0.34
const BEAM_INTENSITY := 0.2

var car: PlayerCar

var _wheels: Array[Node3D] = []
var _puffs: MultiMeshInstance3D
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _live := 0
var _carry: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _rng := RandomNumberGenerator.new()

var _trail_mesh: ImmediateMesh
var _trail_node: MeshInstance3D
var _trails: Array = [[], []]     # per rear wheel: Array of [Vector3 point, Vector3 side, float time]
var _time := 0.0

var _beams: BeamLights
var _spots: Array[SpotLight3D] = []
var _contact: Array[MeshInstance3D] = []


func setup(player: PlayerCar) -> void:
	car = player
	name = "SnowCarFX"
	_rng.seed = 99
	var model := car.model
	for wheel_name in CarModel.WHEEL_NAMES:
		var w := model.get_node_or_null(wheel_name) as Node3D
		if w:
			_wheels.append(w)
	_build_spray()
	_build_trails()
	_build_lights(model)
	_build_contact(model)
	Graphics.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	_puffs.visible = Graphics.is_on(&"particles")
	_trail_node.visible = Graphics.is_on(&"normal_maps")
	var beams := Graphics.is_on(&"volumetric")
	if _beams:
		_beams.set_intensity(BEAM_INTENSITY if beams else 0.0)
	for spot in _spots:
		spot.visible = Graphics.is_high()
	for c in _contact:
		c.visible = Graphics.is_on(&"ao")


func _capacity() -> int:
	return MAX_PUFFS if Graphics.is_high() else LOW_PUFFS


# --- Spray --------------------------------------------------------------------

func _build_spray() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = SPRAY_SHADER
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = MAX_PUFFS
	mm.visible_instance_count = 0
	_puffs = MultiMeshInstance3D.new()
	_puffs.name = "SnowSpray"
	_puffs.multimesh = mm
	_puffs.top_level = true
	# Puffs are wherever the car is; don't let a stale bounding box cull them.
	_puffs.custom_aabb = AABB(Vector3(-1e5, -10.0, -1e5), Vector3(2e5, 60.0, 2e5))
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puffs.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_puffs)
	_pos.resize(MAX_PUFFS)
	_vel.resize(MAX_PUFFS)
	_age.resize(MAX_PUFFS)
	_life.resize(MAX_PUFFS)
	_seed.resize(MAX_PUFFS)


## 0 (gripping) .. ~2 (sliding hard): how much the tires are slipping.
func wheel_slip() -> float:
	var fwd := RoadGeo.forward(car.yaw)
	var side := RoadGeo.right(car.yaw)
	var v_side := absf(car.velocity.dot(side))
	var slip := v_side / 3.5
	slip += absf(car.steer) * absf(car.speed) / 45.0
	if car.brake > 0.1 and car.velocity.dot(fwd) > 2.0:
		slip += car.brake * 0.8
	if car.throttle > 0.5 and absf(car.speed) < 10.0:
		slip += 0.5 * car.throttle  # wheelspin pulling away
	if car.is_spinning():
		slip += 1.5
	return clampf(slip, 0.0, 2.0)


func _process(delta: float) -> void:
	if car == null:
		return
	_time += delta
	if Graphics.is_on(&"particles"):
		_update_spray(delta)
	if Graphics.is_on(&"normal_maps"):
		_update_trails()


func _update_spray(delta: float) -> void:
	var speed := car.velocity.length()
	var slip := wheel_slip()
	var speed_k := clampf((speed - 2.0) / 25.0, 0.0, 1.3)
	var cap := _capacity()
	var fwd := RoadGeo.forward(car.yaw)
	var side := RoadGeo.right(car.yaw)
	for i in _wheels.size():
		var front := i < 2
		var rate := (16.0 * speed_k + 70.0 * slip * clampf(speed / 6.0, 0.3, 1.0)) * (0.45 if front else 1.0)
		if cap < MAX_PUFFS:
			rate *= float(cap) / MAX_PUFFS
		_carry[i] += rate * delta
		var origin := _wheels[i].global_position
		origin.y = 0.15
		while _carry[i] >= 1.0:
			_carry[i] -= 1.0
			if _live >= cap:
				_carry[i] = 0.0
				break
			var k := _live
			_live += 1
			_pos[k] = origin + side * _rng.randf_range(-0.2, 0.2) + fwd * _rng.randf_range(-0.2, 0.3)
			var kick := car.velocity * _rng.randf_range(0.15, 0.4)
			var spread := side * _rng.randf_range(-1.6, 1.6) * (0.5 + slip) + side * car.velocity.dot(side) * 0.3
			_vel[k] = kick - fwd * (2.0 + speed * 0.18) + spread + Vector3.UP * _rng.randf_range(1.5, 3.0 + slip)
			_age[k] = 0.0
			_life[k] = _rng.randf_range(0.55, 1.1)
			_seed[k] = _rng.randf()
	# Simulate, compacting dead puffs out of the live range.
	var mm := _puffs.multimesh
	var k := 0
	while k < _live:
		_age[k] += delta
		if _age[k] >= _life[k]:
			_live -= 1
			_pos[k] = _pos[_live]
			_vel[k] = _vel[_live]
			_age[k] = _age[_live]
			_life[k] = _life[_live]
			_seed[k] = _seed[_live]
			continue
		var v := _vel[k]
		v.y -= GRAVITY * delta
		v *= exp(-2.2 * delta)
		_vel[k] = v
		var p := _pos[k] + v * delta
		p.y = maxf(p.y, 0.05)
		_pos[k] = p
		var t := _age[k] / _life[k]
		var size := lerpf(0.5, 2.2, sqrt(t)) * (0.8 + 0.4 * _seed[k])
		var alpha := pow(1.0 - t, 0.7)
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(k, Color(size, alpha, _seed[k], 0.0))
		k += 1
	mm.visible_instance_count = _live


func puff_count() -> int:
	return _live


# --- Tire tracks ----------------------------------------------------------------

func _build_trails() -> void:
	_trail_mesh = ImmediateMesh.new()
	_trail_node = MeshInstance3D.new()
	_trail_node.name = "TireTracks"
	_trail_node.mesh = _trail_mesh
	_trail_node.top_level = true
	_trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL_SHADER
	_trail_node.material_override = mat
	add_child(_trail_node)


func _update_trails() -> void:
	if _wheels.size() < 4:
		return
	var side := RoadGeo.right(car.yaw)
	for i in 2:
		var w := _wheels[2 + i]
		var p := w.global_position
		p.y = 0.035
		var trail: Array = _trails[i]
		if trail.is_empty() or (trail[-1][0] as Vector3).distance_to(p) >= TRAIL_STEP:
			# A jump (respawn after a spin-out) starts a new track.
			if not trail.is_empty() and (trail[-1][0] as Vector3).distance_to(p) > 4.0:
				trail.append(null)
			trail.append([p, side, _time])
			while trail.size() > TRAIL_POINTS:
				trail.pop_front()
	_trail_mesh.clear_surfaces()
	var any := false
	for trail: Array in _trails:
		for j in range(1, trail.size()):
			if trail[j - 1] != null and trail[j] != null:
				any = true
	if not any:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for trail: Array in _trails:
		var dist := 0.0
		for j in range(1, trail.size()):
			var a: Variant = trail[j - 1]
			var b: Variant = trail[j]
			if a == null or b == null:
				continue
			var pa: Vector3 = a[0]
			var pb: Vector3 = b[0]
			var fa := clampf(1.0 - (_time - float(a[2])) / TRAIL_LIFE, 0.0, 1.0)
			var fb := clampf(1.0 - (_time - float(b[2])) / TRAIL_LIFE, 0.0, 1.0)
			var sa: Vector3 = (a[1] as Vector3) * TRAIL_WIDTH * 0.5
			var sb: Vector3 = (b[1] as Vector3) * TRAIL_WIDTH * 0.5
			var d0 := dist
			dist += pa.distance_to(pb)
			_quad_vertex(pa - sa, Vector2(0, d0), fa)
			_quad_vertex(pb + sb, Vector2(1, dist), fb)
			_quad_vertex(pa + sa, Vector2(1, d0), fa)
			_quad_vertex(pa - sa, Vector2(0, d0), fa)
			_quad_vertex(pb - sb, Vector2(0, dist), fb)
			_quad_vertex(pb + sb, Vector2(1, dist), fb)
	_trail_mesh.surface_end()


func _quad_vertex(p: Vector3, uv: Vector2, fresh: float) -> void:
	_trail_mesh.surface_set_color(Color(1, 1, 1, fresh * 0.9))
	_trail_mesh.surface_set_uv(uv)
	_trail_mesh.surface_set_normal(Vector3.UP)
	_trail_mesh.surface_add_vertex(p)


# --- Headlights and contact shadows --------------------------------------------------

func _build_lights(model: CarModel) -> void:
	_beams = BeamLights.new()
	_beams.name = "LowBeams"
	model.add_child(_beams)
	_beams.build(model, 16.0, 0.3, false)
	var body: Node3D = model.body_pivot if model.body_pivot else model
	for lamp in model.headlights:
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.92, 0.78)
		spot.light_energy = 2.2
		spot.spot_range = 26.0
		spot.spot_angle = 24.0
		spot.spot_attenuation = 0.8
		spot.shadow_enabled = false
		spot.position = lamp + Vector3(0, 0, -0.05)
		spot.rotation.x = -0.12
		body.add_child(spot)
		_spots.append(spot)


func _build_contact(model: CarModel) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = CONTACT_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	var size := car.car_data.size
	# The body's soft shadow, then one under each tire.
	var parts: Array = [[Vector3(0, 0.04, 0), Vector3(size.x * 1.25, 0.6, size.z * 1.15)]]
	for w in _wheels:
		parts.append([Vector3(w.position.x, 0.045, w.position.z), Vector3(0.9, 0.9, 1.2)])
	for part: Array in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = part[0]
		mi.scale = part[1]  # y = strength, read by the shader
		model.add_child(mi)
		_contact.append(mi)
