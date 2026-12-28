class_name Foliage
extends RefCounted
## Central Texas trees, built once and shared by every chunk's MultiMesh:
## wide, spreading live oaks with a forked trunk and a canopy of clumps
## (lighter on top where the sun hits, darker underneath), and dark, layered
## cedars (Ashe juniper). Faceted on purpose: flat.gdshader adds per-tree
## color drift and the warm glow when the sun is behind the leaves.

static var _oak: ArrayMesh
static var _cedar: ArrayMesh


static func oak_mesh() -> ArrayMesh:
	if _oak == null:
		var mk := MeshKit.new()
		# Trunk that forks into three low, spreading limbs.
		mk.prism(Vector3.ZERO, 0.34, 0.26, 1.5, 7, Palette.TRUNK)
		for limb: Vector3 in [Vector3(1.6, 1.0, 0.5), Vector3(-1.3, 1.1, -0.8), Vector3(0.2, 1.3, 1.3)]:
			var dir := limb.normalized()
			var axis := Vector3.UP.cross(dir).normalized()
			mk.xf = Transform3D(Basis(axis, Vector3.UP.angle_to(dir)), Vector3(0, 1.3, 0))
			mk.prism(Vector3.ZERO, 0.18, 0.1, limb.length() * 1.2, 5, Palette.TRUNK.darkened(0.08))
		mk.xf = Transform3D.IDENTITY
		# Canopy: a broad, flattened mass of clumps, darker underneath.
		var clumps: Array = [
			[Vector3(0.0, 2.7, 0.0), Vector3(2.6, 1.0, 2.5), Palette.LEAF_DARK.darkened(0.12)],
			[Vector3(1.7, 2.9, 0.6), Vector3(1.6, 1.1, 1.5), Palette.LEAF_DARK],
			[Vector3(-1.6, 3.0, -0.7), Vector3(1.5, 1.0, 1.5), Palette.LEAF_DARK],
			[Vector3(0.3, 3.0, 1.6), Vector3(1.5, 1.0, 1.4), Palette.LEAF],
			[Vector3(-0.4, 3.1, -1.5), Vector3(1.4, 0.9, 1.3), Palette.LEAF],
			[Vector3(0.2, 3.5, 0.1), Vector3(2.1, 1.0, 2.0), Palette.LEAF],
			[Vector3(1.0, 3.9, -0.4), Vector3(1.3, 0.8, 1.2), Palette.LEAF_LIGHT],
			[Vector3(-0.9, 3.8, 0.6), Vector3(1.2, 0.8, 1.2), Palette.LEAF_LIGHT],
			[Vector3(0.1, 4.2, 0.0), Vector3(0.9, 0.6, 0.9), Palette.LEAF_LIGHT.lightened(0.06)],
		]
		var seed_value := 11
		for c: Array in clumps:
			mk.blob(c[0], c[1], c[2], seed_value, 0.2)
			seed_value += 1
		_oak = mk.commit()
	return _oak


static func cedar_mesh() -> ArrayMesh:
	if _cedar == null:
		var mk := MeshKit.new()
		mk.prism(Vector3.ZERO, 0.2, 0.15, 0.9, 6, Palette.TRUNK)
		# Layered, slightly shaggy tiers stacked into a tapering column.
		var tiers := 6
		for i in tiers:
			var t := float(i) / (tiers - 1)
			var r := lerpf(1.45, 0.35, t)
			var y := 1.0 + t * 4.2
			var shade := Palette.LEAF_DARK.darkened(0.1 - 0.12 * t)
			mk.blob(Vector3(0.0, y, 0.0), Vector3(r, 0.75 + 0.2 * (1.0 - t), r), shade, 40 + i, 0.22)
		mk.prism(Vector3(0, 5.0, 0), 0.35, 0.0, 1.0, 6, Palette.LEAF_DARK.darkened(0.04))
		_cedar = mk.commit()
	return _cedar


## Forgets cached meshes (the visual theme changed; see VisualTheme).
static func clear_cache() -> void:
	_oak = null
	_cedar = null
