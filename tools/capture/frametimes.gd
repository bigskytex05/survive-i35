extends Node
## Logs slow frames while a scene loads and its first seconds run.
##   scene=res://...  seconds=8  countdown=3
var _args := {}
var _last := 0
var _t0 := 0
var _frames: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	process_priority = -1000
	_t0 = Time.get_ticks_usec()
	var scene := load(_args.get("scene", "res://scenes/race/Race.tscn")) as PackedScene
	var t_load := Time.get_ticks_usec()
	var inst := scene.instantiate()
	var t_inst := Time.get_ticks_usec()
	add_child(inst)
	var t_add := Time.get_ticks_usec()
	print("load %.0f ms, instantiate %.0f ms, add_child (ready) %.0f ms" % [(t_load - _t0) / 1000.0, (t_inst - t_load) / 1000.0, (t_add - t_inst) / 1000.0])
	_last = Time.get_ticks_usec()

func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := (now - _last) / 1000.0
	_last = now
	var t := (now - _t0) / 1e6
	if dt > float(_args.get("min_ms", "40")):
		print("  t=%.2fs slow frame %.0f ms" % [t, dt])
	if t > float(_args.get("seconds", "8")):
		get_tree().quit()
