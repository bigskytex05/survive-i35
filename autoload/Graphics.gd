extends Node
## Graphics quality and the snow rally's effects, each of which can be turned
## on and off. Picking a quality preset sets every effect to that preset's
## default; toggles made afterwards stick. Saved to user://settings.cfg next to
## the audio settings.
##
## Shaders read the per-pixel switches as global uniforms (declared in
## project.godot under [shader_globals]); nodes listen to `changed`.

signal changed

enum Quality { LOW, HIGH }

const SETTINGS_PATH := "user://settings.cfg"
const SECTION := "graphics"

## Effect ids in menu order, with the label the graphics panel shows.
const EFFECTS: Array[StringName] = [
	&"noise", &"normal_maps", &"roughness", &"ao", &"hdri", &"shadows",
	&"reflection", &"sss", &"particles", &"volumetric", &"motion_blur", &"grade",
]
const LABELS: Dictionary = {
	&"noise": "Procedural noise",
	&"normal_maps": "Normal maps + tire tracks",
	&"roughness": "Roughness maps",
	&"ao": "Ambient occlusion",
	&"hdri": "HDR sky lighting",
	&"shadows": "Soft shadows",
	&"reflection": "Lake reflection",
	&"sss": "Snow glow (subsurface)",
	&"particles": "Wheel snow spray",
	&"volumetric": "Light shafts + beams",
	&"motion_blur": "Motion blur",
	&"grade": "Filmic color grade",
}
## What each preset turns on. Low keeps the cheap per-pixel effects and drops
## the ones that cost a second render or a full-screen pass.
const PRESETS: Dictionary = {
	Quality.LOW: {
		&"noise": true, &"normal_maps": true, &"roughness": true, &"ao": true, &"hdri": true,
		&"shadows": true, &"reflection": false, &"sss": true, &"particles": true,
		&"volumetric": false, &"motion_blur": false, &"grade": true,
	},
	Quality.HIGH: {
		&"noise": true, &"normal_maps": true, &"roughness": true, &"ao": true, &"hdri": true,
		&"shadows": true, &"reflection": true, &"sss": true, &"particles": true,
		&"volumetric": true, &"motion_blur": true, &"grade": true,
	},
}

var quality := Quality.HIGH
var _on: Dictionary = {}


func _ready() -> void:
	quality = default_quality()
	_on = (PRESETS[quality] as Dictionary).duplicate()
	_load()
	_push_globals()


## Phones and browsers start on Low, desktops on High.
static func default_quality() -> Quality:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return Quality.LOW
	return Quality.HIGH


func is_high() -> bool:
	return quality == Quality.HIGH


func is_on(effect: StringName) -> bool:
	return _on.get(effect, false)


func set_quality(q: Quality, save := true) -> void:
	quality = q
	_on = (PRESETS[q] as Dictionary).duplicate()
	_apply(save)


func set_effect(effect: StringName, on: bool, save := true) -> void:
	if not EFFECTS.has(effect):
		push_warning("Unknown graphics effect: %s" % effect)
		return
	_on[effect] = on
	_apply(save)


## Everything off: the scene as plain geometry and flat lighting (comparisons).
func all_off() -> void:
	for e in EFFECTS:
		_on[e] = false
	_apply(false)


func _apply(save: bool) -> void:
	_push_globals()
	changed.emit()
	if save:
		_save()


## Per-pixel switches the shaders read. 0 or 1, except fx_detail (how many
## noise octaves the snow shaders spend: 1 on Low, 1 + 2 more on High).
func _push_globals() -> void:
	var rs := RenderingServer
	rs.global_shader_parameter_set(&"fx_noise", 1.0 if is_on(&"noise") else 0.0)
	rs.global_shader_parameter_set(&"fx_normal", 1.0 if is_on(&"normal_maps") else 0.0)
	rs.global_shader_parameter_set(&"fx_rough", 1.0 if is_on(&"roughness") else 0.0)
	rs.global_shader_parameter_set(&"fx_ao", 1.0 if is_on(&"ao") else 0.0)
	rs.global_shader_parameter_set(&"fx_sss", 1.0 if is_on(&"sss") else 0.0)
	rs.global_shader_parameter_set(&"fx_detail", 1.0 if is_high() else 0.0)


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK or not config.has_section(SECTION):
		return
	quality = config.get_value(SECTION, "quality", quality)
	_on = (PRESETS[quality] as Dictionary).duplicate()
	for e in EFFECTS:
		_on[e] = bool(config.get_value(SECTION, String(e), _on[e]))


func _save() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # keep the audio section
	config.set_value(SECTION, "quality", quality)
	for e in EFFECTS:
		config.set_value(SECTION, String(e), _on[e])
	config.save(SETTINGS_PATH)
