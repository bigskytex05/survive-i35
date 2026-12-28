extends Node
## Takes a screenshot of the snow test section from a fixed spot, for the
## before/after comparison. Run it through tools/capture.sh, which passes:
##   out=/abs/path.png      where to save (required)
##   scene=res://...        default: the snow rally
##   plain=1                drop SnowLook: the same road in the normal look
##   quality=high|low|off   graphics preset (off = every effect off)
##   off=a,b                then turn these effects off (Graphics.EFFECTS ids)
##   s=150 speed=27         where the car starts (road meters) and how fast
##   settle=1.2             seconds of driving before the shot
##   hud=1                  keep the HUD on
##   traffic=1              with traffic (not deterministic)
##   slide=6                start sliding sideways (shows the wheel spray)
##   reflection_out=/p.png  also save the lake's mirror image
## The road, the car's line and the camera are the same every run.

var _args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out: String = _args.get("out", "")
	if out == "":
		push_error("capture: out=<path> is required")
		get_tree().quit(2)
		return
	match _args.get("quality", "high"):
		"low":
			Graphics.set_quality(Graphics.Quality.LOW, false)
		"off":
			Graphics.all_off()
		_:
			Graphics.set_quality(Graphics.Quality.HIGH, false)
	for e in String(_args.get("off", "")).split(",", false):
		Graphics.set_effect(StringName(e), false, false)

	var race := (load(_args.get("scene", "res://scenes/snow/SnowRally.tscn")) as PackedScene).instantiate() as Race
	race.countdown_seconds = 0.0
	race.traffic_enabled = _args.get("traffic", "0") == "1"
	race.police_seed = 1
	(race.get_node("RoadManager") as RoadManager).rng_seed = 11
	if _args.get("plain", "0") == "1" and race.has_node("SnowLook"):
		race.get_node("SnowLook").free()
	add_child(race)
	await get_tree().process_frame
	var car := race.car
	var s := float(_args.get("s", "150"))
	var speed := float(_args.get("speed", "27"))
	car.place_at(race.road.sample(s, RoadSpec.lane_center(1)), race.road.yaw_at(s))
	car.input_enabled = false
	car.speed = speed
	# slide=m/s adds a sideways slide (wheel slip, for the snow spray).
	car.velocity = RoadGeo.forward(car.yaw) * speed + RoadGeo.right(car.yaw) * float(_args.get("slide", "0"))
	race.camera.snap()
	if _args.get("hud", "0") != "1":
		for n: String in ["HUD", "TouchControls"]:
			var layer := race.get_node_or_null(n) as CanvasLayer
			if layer:
				layer.visible = false
		var panel := race.find_child("GraphicsPanel", true, false) as CanvasLayer
		if panel:
			panel.visible = false
	var settle := float(_args.get("settle", "1.2"))
	var t0 := Time.get_ticks_usec()
	var frames := 0
	var target_frames := int(settle * 60.0)
	while frames < target_frames:
		await get_tree().physics_frame
		frames += 1
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out)
	var refl_out: String = _args.get("reflection_out", "")
	var refl := race.find_child("Reflection", true, false) as SubViewport
	if refl_out != "" and refl:
		refl.get_texture().get_image().save_png(refl_out)
	var fx := race.find_child("SnowCarFX", true, false) as SnowCarFX
	if fx:
		print("capture: %d snow puffs in the air, wheel slip %.2f" % [fx.puff_count(), fx.wheel_slip()])
	var secs := (Time.get_ticks_usec() - t0) / 1e6
	print("capture: saved %s (%dx%d) car s=%.1f speed=%.1f m/s; %d frames in %.1f s of wall time (software renderer: not a game frame rate)" % [
		out, img.get_width(), img.get_height(), car.road_s, car.speed, frames, secs])
	get_tree().quit(0)
