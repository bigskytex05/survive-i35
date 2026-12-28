class_name VehicleMaterials
extends RefCounted
## The handful of shared materials every vehicle uses (one per VehicleKit
## surface). Paint and trim colors come from vertex colors, so these never
## need copies per car.

const PAINT_SHADER := preload("res://assets/shaders/vehicle/car_paint.gdshader")
const GLASS_SHADER := preload("res://assets/shaders/vehicle/car_glass.gdshader")
const PART_SHADER := preload("res://assets/shaders/vehicle/car_part.gdshader")

static var _mats: Dictionary = {}


static func get_material(surf: int) -> ShaderMaterial:
	if _mats.has(surf):
		return _mats[surf]
	var mat := ShaderMaterial.new()
	match surf:
		VehicleKit.Surf.PAINT:
			mat.shader = PAINT_SHADER
		VehicleKit.Surf.GLASS:
			mat.shader = GLASS_SHADER
		VehicleKit.Surf.TRIM:
			mat.shader = PART_SHADER
			mat.set_shader_parameter("roughness", 0.55)
			mat.set_shader_parameter("specular", 0.4)
		VehicleKit.Surf.CHROME:
			mat.shader = PART_SHADER
			mat.set_shader_parameter("metallic", 1.0)
			mat.set_shader_parameter("roughness", 0.18)
		VehicleKit.Surf.RUBBER:
			mat.shader = PART_SHADER
			mat.set_shader_parameter("roughness", 0.88)
			mat.set_shader_parameter("specular", 0.25)
			mat.set_shader_parameter("tread", true)
		VehicleKit.Surf.LENS:
			mat.shader = PART_SHADER
			mat.set_shader_parameter("roughness", 0.08)
			mat.set_shader_parameter("specular", 0.9)
			mat.set_shader_parameter("emission_energy", 0.9)
	_mats[surf] = mat
	return mat


## Sets the glass's fake horizon reflection to match the current sky.
static func set_sky(top: Color, horizon: Color, ground: Color) -> void:
	for surf: int in [VehicleKit.Surf.GLASS, VehicleKit.Surf.PAINT]:
		var mat := get_material(surf)
		mat.set_shader_parameter("sky_top", top)
		mat.set_shader_parameter("sky_horizon", horizon)
		mat.set_shader_parameter("ground", ground)
