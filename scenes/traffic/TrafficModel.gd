class_name TrafficModel
extends RefCounted
## Traffic vehicles (built by VehicleShapes), cached per (style, size, paint)
## so pooled cars share meshes.
##
## A car is one body mesh (wheels included: from the chase camera they're too
## small to see spin) plus small light meshes that use shared glowing
## materials: taillights (dim or braking), turn signals, a work-truck beacon and
## a police light bar (red and blue halves that flash when the lights are on).
## Local space matches the player's car: -Z is forward, +X is right.

static var _bodies: Dictionary = {}
static var _lights: Dictionary = {}
static var _tail_dim: ShaderMaterial
static var _tail_bright: ShaderMaterial
static var _blinker: ShaderMaterial
static var _beacon: ShaderMaterial
static var _police: Dictionary = {}
static var _infos: Dictionary = {}


static func body_mesh(data: TrafficCarData, paint: Color) -> ArrayMesh:
	var key := "%d|%s|%s" % [data.body_style, data.size, paint.to_html()]
	if not _bodies.has(key):
		_bodies[key] = _build_body(data.body_style, data.size, paint)
	return _bodies[key]


static func tail_mesh(data: TrafficCarData) -> ArrayMesh:
	return _info(data.body_style, data.size)["tail"]


## Turn-signal lamps on one side (-1 = left, 1 = right), front and rear.
static func blinker_mesh(data: TrafficCarData, side: float) -> ArrayMesh:
	return _light(data, "blink%d" % side, func(mk: MeshKit, w: float, l: float, rear_y: float, front_y: float) -> void:
		mk.box(Vector3(side * (w * 0.5 - 0.12), front_y, -l * 0.5 - 0.03), Vector3(0.22, 0.14, 0.06), Palette.AMBER)
		mk.box(Vector3(side * (w * 0.5 - 0.06), rear_y + 0.18, l * 0.5 + 0.03), Vector3(0.14, 0.16, 0.06), Palette.AMBER))


## Amber light bar on a work truck's cab roof.
static func beacon_mesh(data: TrafficCarData) -> ArrayMesh:
	return _light(data, "beacon", func(mk: MeshKit, w: float, l: float, _rear_y: float, _front_y: float) -> void:
		mk.box(Vector3(0.0, 2.98, -l * 0.5 + 1.2), Vector3(w * 0.5, 0.16, 0.3), Palette.AMBER))


## One half of a police light bar: -1 = the red (left) half, 1 = the blue one.
static func police_bar_mesh(data: TrafficCarData, side: float) -> ArrayMesh:
	return _light(data, "police%d" % side, func(mk: MeshKit, w: float, l: float, _rear_y: float, _front_y: float) -> void:
		var color := Palette.POLICE_RED if side < 0.0 else Palette.POLICE_BLUE
		mk.box(Vector3(side * w * 0.19, data.size.y + 0.12, -l * 0.04), Vector3(w * 0.36, 0.12, 0.28), color))


## Light bar material: `lit` is a flash, otherwise the lens just shows its color.
static func police_material(side: float, lit: bool) -> ShaderMaterial:
	var key := "%d|%s" % [side, lit]
	if not _police.has(key):
		var color := Palette.POLICE_RED if side < 0.0 else Palette.POLICE_BLUE
		_police[key] = Materials.glow(color, 4.5 if lit else 0.25)
	return _police[key]


static func tail_material(braking: bool) -> ShaderMaterial:
	if _tail_dim == null:
		_tail_dim = Materials.glow(Palette.TAILLIGHT, 0.4)
		_tail_bright = Materials.glow(Palette.TAILLIGHT, 2.6)
	return _tail_bright if braking else _tail_dim


static func blinker_material() -> ShaderMaterial:
	if _blinker == null:
		_blinker = Materials.glow(Palette.AMBER, 2.6)
	return _blinker


## Shared by every beacon; TrafficSpawner pulses its brightness.
static func beacon_material() -> ShaderMaterial:
	if _beacon == null:
		_beacon = Materials.glow(Palette.AMBER, 1.0)
	return _beacon


static func _light(data: TrafficCarData, kind: String, build: Callable) -> ArrayMesh:
	var key := "%s|%d|%s" % [kind, data.body_style, data.size]
	if not _lights.has(key):
		var heights := _lamp_heights(data.body_style, data.size)
		var mk := MeshKit.new()
		build.call(mk, data.size.x, data.size.z, heights.x, heights.y)
		_lights[key] = mk.commit()
	return _lights[key]


## Lamp heights for a body style: x = rear lamps, y = front lamps.
static func _lamp_heights(style: TrafficCarData.BodyStyle, size: Vector3) -> Vector2:
	return _info(style, size)["lamps"]


static func _build_body(style: TrafficCarData.BodyStyle, size: Vector3, paint: Color) -> ArrayMesh:
	return VehicleShapes.build(_kind(style), size, paint, _wheel_radius(style), true)["mesh"]


## Lamp positions and the taillight mesh for a body style (paint doesn't matter).
static func _info(style: TrafficCarData.BodyStyle, size: Vector3) -> Dictionary:
	var key := "%d|%s" % [style, size]
	if not _infos.has(key):
		var info := VehicleShapes.build(_kind(style), size, Palette.TRAFFIC_PAINTS[0], _wheel_radius(style), false)
		info.erase("mesh")
		info.erase("stations")
		_infos[key] = info
	return _infos[key]


static func _kind(style: TrafficCarData.BodyStyle) -> VehicleShapes.Kind:
	match style:
		TrafficCarData.BodyStyle.MINIVAN:
			return VehicleShapes.Kind.MINIVAN
		TrafficCarData.BodyStyle.PICKUP:
			return VehicleShapes.Kind.PICKUP
		TrafficCarData.BodyStyle.SEMI:
			return VehicleShapes.Kind.SEMI
		TrafficCarData.BodyStyle.WORK_TRUCK:
			return VehicleShapes.Kind.DUMP_TRUCK
		TrafficCarData.BodyStyle.POLICE:
			return VehicleShapes.Kind.POLICE
	return VehicleShapes.Kind.SEDAN


static func _wheel_radius(style: TrafficCarData.BodyStyle) -> float:
	match style:
		TrafficCarData.BodyStyle.MINIVAN, TrafficCarData.BodyStyle.POLICE:
			return 0.36
		TrafficCarData.BodyStyle.PICKUP:
			return 0.42
		TrafficCarData.BodyStyle.SEMI:
			return 0.52
		TrafficCarData.BodyStyle.WORK_TRUCK:
			return 0.55
	return 0.34

## Forgets cached meshes and materials (the visual theme changed; see VisualTheme).
static func clear_cache() -> void:
	_bodies.clear()
	_lights.clear()
	_tail_dim = null
	_tail_bright = null
	_blinker = null
	_beacon = null
	_police.clear()
	_infos.clear()
