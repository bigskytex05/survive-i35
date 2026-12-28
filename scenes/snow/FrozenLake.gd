class_name FrozenLake
extends Node3D
## The frozen lake beside the test section, with a planar reflection: a second
## camera, mirrored under the ice, renders the world into a texture the ice
## shader samples. It only renders while the lake is on screen and the
## "reflection" effect is on (High quality), at half the screen's resolution.
## Nothing else in the scene reflects this way: everything else uses the sky.

const SHADER := preload("res://assets/shaders/snow/frozen_lake.gdshader")
## Render layers: the ground plane and the lake stay out of the mirror image
## (the ground plane would sit between the mirrored camera and the world).
const GROUND_LAYER := 1 << 1
const LAKE_LAYER := 1 << 2
const ICE_Y := 0.012

var radius := Vector2(13.0, 45.0)
var main_camera: Camera3D

var _material: ShaderMaterial
var _viewport: SubViewport
var _mirror: Camera3D
var _notifier: VisibleOnScreenNotifier3D
var _on_screen := false


func setup(center: Vector3, size: Vector2, camera: Camera3D, environment: Environment) -> void:
	radius = size
	main_camera = camera
	position = Vector3(center.x, ICE_Y, center.z)
	process_priority = 100  # after the chase camera has moved

	var ice := MeshInstance3D.new()
	ice.name = "Ice"
	ice.mesh = _disc_mesh(radius)
	ice.layers = LAKE_LAYER
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	ice.material_override = _material
	add_child(ice)

	_viewport = SubViewport.new()
	_viewport.name = "Reflection"
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_viewport)
	_mirror = Camera3D.new()
	_mirror.name = "Mirror"
	_mirror.cull_mask = 0xFFFFF & ~(GROUND_LAYER | LAKE_LAYER)
	# Same sky and fog, but no tone mapping: the main camera tone-maps the
	# ice afterwards, and doing it twice would flatten the reflection.
	if environment:
		var env := environment.duplicate() as Environment
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_mirror.environment = env
	_viewport.add_child(_mirror)
	_material.set_shader_parameter("reflection_tex", _viewport.get_texture())

	_notifier = VisibleOnScreenNotifier3D.new()
	_notifier.aabb = AABB(Vector3(-radius.x, -1.0, -radius.y), Vector3(radius.x * 2.0, 6.0, radius.y * 2.0))
	_notifier.screen_entered.connect(func() -> void: _on_screen = true)
	_notifier.screen_exited.connect(func() -> void: _on_screen = false)
	add_child(_notifier)
	Graphics.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	var on := Graphics.is_on(&"reflection")
	_material.set_shader_parameter("use_reflection", on)
	if not on:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(_delta: float) -> void:
	if main_camera == null or not Graphics.is_on(&"reflection"):
		return
	var active := _on_screen
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if not active:
		return
	var size := Vector2i(get_viewport().get_visible_rect().size * 0.5)
	if _viewport.size != size:
		_viewport.size = size
	# Mirror the main camera in the ice plane. Reflecting flips handedness, so
	# the X axis is negated to keep a proper camera, which mirrors the image
	# left-right; the shader samples it with U flipped to match.
	var xf := main_camera.global_transform
	var y0 := global_position.y
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	var basis := Basis(-flip.call(xf.basis.x), flip.call(xf.basis.y), flip.call(xf.basis.z))
	var origin := Vector3(xf.origin.x, 2.0 * y0 - xf.origin.y, xf.origin.z)
	_mirror.global_transform = Transform3D(basis, origin)
	_mirror.fov = main_camera.fov
	_mirror.near = main_camera.near
	_mirror.far = main_camera.far
	_mirror.h_offset = -main_camera.h_offset
	_mirror.v_offset = main_camera.v_offset


## An irregular, roughly elliptical disc. UV = position / radius.
static func _disc_mesh(r: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	var rng := RandomNumberGenerator.new()
	rng.seed = 35
	var rim: Array[Vector2] = []
	for i in segs:
		var a := TAU * i / segs
		var k := 1.0 + 0.08 * sin(a * 3.0 + 0.5) + 0.05 * sin(a * 7.0 + 2.0) + rng.randf_range(-0.03, 0.03)
		rim.append(Vector2(cos(a) * r.x, sin(a) * r.y) * k)
	for i in segs:
		var p0 := rim[i]
		var p1 := rim[(i + 1) % segs]
		for p: Vector2 in [Vector2.ZERO, p0, p1]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x / r.x, p.y / r.y))
			st.add_vertex(Vector3(p.x, 0.0, p.y))
	return st.commit()
