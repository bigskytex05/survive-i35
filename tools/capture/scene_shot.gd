extends Node
## Screenshot of any scene after it settles (tools/capture/SceneShot.tscn):
##   godot --path . res://tools/capture/SceneShot.tscn -- scene=res://scenes/main/Garage.tscn out=/abs/x.png [frames=60]


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var scene := (load(args.get("scene", "res://scenes/main/Garage.tscn")) as PackedScene).instantiate()
	add_child(scene)
	for i in int(args.get("frames", "60")):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "user://shot.png"))
	get_tree().quit()
