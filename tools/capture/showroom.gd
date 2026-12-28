extends Node3D
## Lines up every vehicle for a look (tools/capture/Showroom.tscn):
##   godot --path . res://tools/capture/Showroom.tscn -- out=/abs/path.png [view=side|front|back|chase]

const PLAYER_CARS := ["res://data/cars/truck.tres", "res://data/cars/suv.tres", "res://data/cars/ev.tres"]
const TRAFFIC := ["res://data/traffic/sedan.tres", "res://data/traffic/minivan.tres", "res://data/traffic/pickup.tres",
	"res://data/traffic/police.tres", "res://data/traffic/construction_truck.tres", "res://data/traffic/semi.tres"]


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var look := TexasLook.new()
	add_child(look)
	look.setup_standalone(self)
	var x := 0.0
	for path: String in PLAYER_CARS:
		var data := load(path) as CarData
		var model := CarModel.new()
		add_child(model)
		model.build(data, data.default_paint)
		model.position = Vector3(x, 0, 0)
		x += data.size.x + 1.6
	for path: String in TRAFFIC:
		var data := load(path) as TrafficCarData
		var mi := MeshInstance3D.new()
		mi.mesh = TrafficModel.body_mesh(data, data.paints[0] if data.paints.size() > 0 else Palette.TRAFFIC_PAINTS[3])
		add_child(mi)
		var tail := MeshInstance3D.new()
		tail.mesh = TrafficModel.tail_mesh(data)
		tail.material_override = TrafficModel.tail_material(false)
		mi.add_child(tail)
		mi.position = Vector3(x, 0, (data.size.z - 5.0) * 0.5)
		x += data.size.x + 1.6
	var cam := Camera3D.new()
	add_child(cam)
	var mid := x * 0.5 - 1.0
	match args.get("view", "chase"):
		"side":
			cam.position = Vector3(mid, 2.5, -26.0)
			cam.look_at(Vector3(mid, 1.0, 0.0))
		"front":
			cam.position = Vector3(mid - 4.0, 3.0, -30.0)
			cam.look_at(Vector3(mid, 0.8, 0.0))
			cam.fov = 40.0
		"back":
			cam.position = Vector3(mid + 3.0, 4.0, 28.0)
			cam.look_at(Vector3(mid, 0.8, 0.0))
			cam.fov = 40.0
		"close":
			cam.position = Vector3(float(args.get("cx", "4.5")) + 3.5, 1.7, -5.0)
			cam.look_at(Vector3(float(args.get("cx", "4.5")), 0.8, 0.0))
			cam.fov = 45.0
		_:
			cam.position = Vector3(mid + 8.0, 7.0, 22.0)
			cam.look_at(Vector3(mid, 0.5, 0.0))
			cam.fov = 45.0
	cam.current = true
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "user://showroom.png"))
	get_tree().quit()
