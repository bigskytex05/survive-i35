class_name ShaderWarmup
extends RefCounted
## The game "freezes" the first time each shader is drawn: the GPU driver
## compiles it right then (Godot's Compatibility renderer compiles on first
## use, and WebGL on Windows is especially slow at it). To move those pauses
## behind a loading screen, build_rig() makes a small cluster of objects using
## the materials that would otherwise first appear mid-race (high-beam cones,
## glare, glowing lights, multimesh instances, and the snow section's
## particles, tracks, contact shadows and light shafts) for a frame or two.
##
## Compiled shaders stay compiled for the rest of the session, so this only
## costs anything the first time.

const BEAM_SHADER := preload("res://assets/shaders/beam.gdshader")
const GLARE_SHADER := preload("res://assets/shaders/glare.gdshader")


## A rig of tiny objects at `at` (world). Free it once a frame has been drawn.
static func build_rig(parent: Node3D, at: Transform3D) -> Node3D:
	var rig := Node3D.new()
	rig.name = "ShaderWarmup"
	parent.add_child(rig)
	rig.global_transform = at
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.3
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.3
	var mats: Array[Material] = []
	for shader: Shader in [BEAM_SHADER, GLARE_SHADER]:
		var m := ShaderMaterial.new()
		m.shader = shader
		mats.append(m)
	mats.append(Materials.glow(Palette.TAILLIGHT, 1.0))
	mats.append(Materials.vertex_colored())
	mats.append(Materials.flat(Palette.TRIM))
	# Shaders used through MultiMesh in the game also get a MultiMesh copy
	# (a separate shader variant). The lake only gets a plain copy: it's one
	# mesh, often out of view at the start.
	var multi_count := mats.size()
	if VisualTheme.snow:
		for path: String in [
				"res://assets/shaders/snow/snow_spray.gdshader",
				"res://assets/shaders/snow/contact_shadow.gdshader",
				"res://assets/shaders/snow/light_shaft.gdshader"]:
			var m := ShaderMaterial.new()
			m.shader = load(path)
			mats.append(m)
		multi_count = mats.size()
		for path: String in [
				"res://assets/shaders/snow/tire_trail.gdshader",
				"res://assets/shaders/snow/frozen_lake.gdshader"]:
			var m := ShaderMaterial.new()
			m.shader = load(path)
			mats.append(m)
	var x := 0.0
	for i in mats.size():
		var mat := mats[i]
		var flat_quad := mat is ShaderMaterial and (mat as ShaderMaterial).shader.resource_path.contains("spray")
		var mesh: Mesh = quad if flat_quad else box
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(x, 0.4, 0.0)
		rig.add_child(mi)
		if i < multi_count:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = mesh
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			mm.set_instance_color(0, Color.WHITE)
			mm.set_instance_custom_data(0, Color(0.3, 0.5, 0.5, 0.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.position = Vector3(x, 0.8, 0.0)
			rig.add_child(mmi)
		x += 0.35
	rig.position -= rig.global_basis.x * x * 0.5
	return rig
