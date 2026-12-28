class_name PostFX
extends CanvasLayer
## Full-screen motion blur and color grade (assets/shaders/snow/post_fx.gdshader),
## between the 3D view and the HUD. Each frame it works out where the camera
## is heading on screen and where the car is, so the blur streams out from the
## right point and leaves the car sharp.

const SHADER := preload("res://assets/shaders/snow/post_fx.gdshader")
## Blur at top speed (0..1). Subtle on purpose.
const MAX_BLUR := 0.3

var camera: Camera3D
var car: PlayerCar

var _rect: ColorRect
var _mat: ShaderMaterial
var _last_cam := Vector3.ZERO
var _cam_vel := Vector3.ZERO
var _blur := 0.0
var _fresh := true


func _ready() -> void:
	layer = 1
	name = "PostFX"
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_rect.material = _mat
	add_child(_rect)
	Graphics.changed.connect(_apply_settings)
	_apply_settings()


## Sets the color grade (the snow rally's cool grade is the shader default).
func set_grade(shadow_tint: Vector3, highlight_tint: Vector3, contrast: float, saturation: float,
		vignette: float, vignette_tint: Vector3) -> void:
	_mat.set_shader_parameter("shadow_tint", shadow_tint)
	_mat.set_shader_parameter("highlight_tint", highlight_tint)
	_mat.set_shader_parameter("contrast", contrast)
	_mat.set_shader_parameter("saturation", saturation)
	_mat.set_shader_parameter("vignette", vignette)
	_mat.set_shader_parameter("vignette_tint", vignette_tint)


func _apply_settings() -> void:
	var grade := Graphics.is_on(&"grade")
	var blur := Graphics.is_on(&"motion_blur")
	_mat.set_shader_parameter("grade", grade)
	_mat.set_shader_parameter("samples", 8 if Graphics.is_high() else 5)
	# Nothing to do: skip the full-screen pass entirely.
	_rect.visible = grade or blur
	if not blur:
		_mat.set_shader_parameter("blur", 0.0)


func _process(delta: float) -> void:
	if camera == null or car == null or not _rect.visible or not Graphics.is_on(&"motion_blur"):
		return
	var size := get_viewport().get_visible_rect().size
	var pos := camera.global_position
	if _fresh:
		_last_cam = pos
		_fresh = false
	if delta > 0.0 and pos.distance_to(_last_cam) < 30.0:  # ignore camera cuts
		_cam_vel = _cam_vel.lerp((pos - _last_cam) / delta, 1.0 - exp(-10.0 * delta))
	_last_cam = pos
	var speed := _cam_vel.length()
	var target := MAX_BLUR * smoothstep(15.0, car.top_speed(), speed)
	_blur = lerpf(_blur, target, 1.0 - exp(-6.0 * delta))
	var focus := Vector2(0.5, 0.35)
	if speed > 1.0:
		var ahead := pos + _cam_vel.normalized() * 200.0
		if not camera.is_position_behind(ahead):
			focus = camera.unproject_position(ahead) / size
	var center := car.global_position + Vector3.UP * 0.9
	var c_uv := camera.unproject_position(center) / size
	var edge := camera.unproject_position(center + camera.global_basis.x * car.car_data.size.z * 0.7) / size
	var r := maxf(absf(edge.x - c_uv.x), 0.04)
	_mat.set_shader_parameter("blur", _blur)
	_mat.set_shader_parameter("focus", focus)
	_mat.set_shader_parameter("car_center", c_uv)
	_mat.set_shader_parameter("car_radius", Vector2(r, r * size.x / size.y))
