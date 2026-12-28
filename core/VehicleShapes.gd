class_name VehicleShapes
extends RefCounted
## Every vehicle in the game, built with VehicleKit: the player's truck, SUV
## and EV, and traffic (sedan, minivan, pickup, semi, dump truck, trooper).
##
## build() returns a Dictionary:
##   mesh        the body (with wheels when `with_wheels`)
##   tail        taillight lenses, a separate mesh so they can glow
##   axles       wheel z positions, front to back
##   track       wheel center x (wheels at +-track)
##   wheel_r     wheel radius, wheel_w: tire width
##   headlights  lens centers (the high beams shine from here)
##   lamps       Vector2(rear lamp y, front lamp y), for turn signals
## Local space: -Z forward, +X right, y = 0 on the road.

enum Kind { SEDAN, SUV, HATCH, MINIVAN, PICKUP, LIFTED_PICKUP, SEMI, DUMP_TRUCK, POLICE }

const TRIM := Color(0.06, 0.06, 0.065)
const CHROME := Color(0.86, 0.87, 0.88)
const ALLOY := Color(0.72, 0.73, 0.75)
const LENS := Color(0.95, 0.95, 0.9)
const TAIL := Color(0.85, 0.12, 0.1)
const PLATE := Color(0.9, 0.9, 0.84)


static func build(kind: Kind, size: Vector3, paint: Color, wheel_r: float, with_wheels := true) -> Dictionary:
	var kit := VehicleKit.new()
	var tail := VehicleKit.new()
	var info: Dictionary
	match kind:
		Kind.SEDAN, Kind.POLICE:
			info = _car(kit, tail, size, paint, wheel_r, {
				"nose": 0.55, "hood": 0.64, "cowl": 0.3, "roof0": 0.46, "roof1": 0.68,
				"deck": 0.85, "deck_y": 0.7, "tail_y": 0.68, "belt": 0.62, "tumble": 0.72})
			if kind == Kind.POLICE:
				_police_extras(kit, size, info)
		Kind.SUV:
			info = _car(kit, tail, size, paint, wheel_r, {
				"nose": 0.56, "hood": 0.6, "cowl": 0.25, "roof0": 0.38, "roof1": 0.93,
				"deck": 0.985, "deck_y": 0.96, "tail_y": 0.92, "belt": 0.62, "tumble": 0.8,
				"rails": true, "corner": Vector2(0.5, 0.25)})
		Kind.HATCH:
			info = _car(kit, tail, size, paint, wheel_r, {
				"nose": 0.47, "hood": 0.55, "cowl": 0.27, "roof0": 0.5, "roof1": 0.74,
				"deck": 0.965, "deck_y": 0.72, "tail_y": 0.7, "belt": 0.6, "tumble": 0.7,
				"light_bars": true, "glass_roof": true})
		Kind.MINIVAN:
			info = _car(kit, tail, size, paint, wheel_r, {
				"nose": 0.5, "hood": 0.55, "cowl": 0.18, "roof0": 0.37, "roof1": 0.95,
				"deck": 0.99, "deck_y": 0.95, "tail_y": 0.92, "belt": 0.56, "tumble": 0.8,
				"corner": Vector2(0.55, 0.25), "pillars": 2})
		Kind.PICKUP, Kind.LIFTED_PICKUP:
			info = _pickup(kit, tail, size, paint, wheel_r, kind == Kind.LIFTED_PICKUP)
		Kind.SEMI:
			info = _semi(kit, tail, size, paint, wheel_r)
		Kind.DUMP_TRUCK:
			info = _dump_truck(kit, tail, size, paint, wheel_r)
	if with_wheels:
		var axles: PackedFloat32Array = info["axles"]
		for z in axles:
			for x: float in [-1.0, 1.0]:
				kit.wheel(Vector3(x * info["track"], info["wheel_r"], z), info["wheel_r"], info["wheel_w"], x,
					info.get("spokes", 5), 16, info.get("rim", ALLOY))
	info["mesh"] = kit.commit()
	info["tail"] = tail.commit()
	return info


## A wheel on its own (the player's car spins these). `outer` = +1 for the
## right-hand side.
static func wheel_mesh(radius: float, width: float, outer: float, spokes := 5, rim := ALLOY) -> ArrayMesh:
	var kit := VehicleKit.new()
	kit.wheel(Vector3.ZERO, radius, width, outer, spokes, 22, rim)
	return kit.commit()


# --- Cars ---------------------------------------------------------------------

## Sedans, SUVs, hatchbacks and minivans: one lofted shell plus details.
## Spec values are fractions of the height (y) or of the length from the nose (z).
static func _car(kit: VehicleKit, tail: VehicleKit, size: Vector3, paint: Color, r: float, spec: Dictionary) -> Dictionary:
	var w := size.x
	var h := size.y
	var l := size.z
	var f := -l * 0.5
	var zf := func(frac: float) -> float: return f + l * frac
	var nose_y: float = h * spec["nose"]
	var hood_y: float = h * spec["hood"]
	var roof_y := h
	var deck_y: float = h * spec["deck_y"]
	var tail_y: float = h * spec["tail_y"]
	var belt_y: float = h * spec["belt"]
	var top := PackedVector2Array([
		Vector2(f, nose_y - 0.1), Vector2(f + 0.12, nose_y), Vector2(zf.call(0.1), hood_y - 0.02),
		Vector2(zf.call(spec["cowl"]), hood_y), Vector2(zf.call(spec["roof0"]), roof_y),
		Vector2(zf.call(spec["roof1"]), roof_y - 0.02), Vector2(zf.call(spec["deck"]), deck_y),
		Vector2(-f - 0.06, tail_y), Vector2(-f, tail_y - 0.08)])
	var belt := PackedVector2Array([
		Vector2(f, nose_y - 0.16), Vector2(f + 0.12, nose_y - 0.06), Vector2(zf.call(0.1), hood_y - 0.07),
		Vector2(zf.call(spec["cowl"]) - 0.05, hood_y - 0.05), Vector2(zf.call(spec["cowl"]) + 0.12, belt_y),
		Vector2(zf.call(spec["roof1"]), belt_y + 0.04), Vector2(zf.call(spec["deck"]) - 0.05, minf(belt_y + 0.06, deck_y - 0.05)),
		Vector2(zf.call(spec["deck"]) + 0.05, deck_y - 0.05), Vector2(-f, tail_y - 0.12)])
	var front_axle := f + r + 0.55
	var rear_axle := -f - r - 0.5
	var axles := PackedFloat32Array([front_axle, rear_axle])
	var roof0: float = zf.call(spec["roof0"])
	var roof1: float = zf.call(spec["roof1"])
	var pillars := PackedVector2Array()
	var n_pillars: int = spec.get("pillars", 1)
	for k in n_pillars:
		var pz := lerpf(roof0, roof1, (k + 1.0) / (n_pillars + 1.0) - 0.04)
		pillars.append(Vector2(pz - 0.05, pz + 0.05))
	var sill := r * 0.62
	var list := kit.body(f, -f, top, belt, w, sill, axles, r, paint, pillars,
		spec.get("corner", Vector2(0.45, 0.35)), 72, 0.11, spec.get("tumble", 0.74))
	var track := w * 0.5 - 0.15
	var lamps := Vector2(tail_y - 0.14, nose_y - 0.12)
	var headlights: Array[Vector3] = []

	# --- Front: lamps, grille, bumper ------------------------------------------
	var front_st := VehicleKit.station_at(list, f + 0.06)
	var fw := front_st.w
	if spec.get("light_bars", false):
		kit.rounded_box(Vector3(0, nose_y - 0.08, f + 0.01), Vector3(fw * 1.7, 0.05, 0.08), 0.02, LENS, VehicleKit.Surf.LENS)
		headlights = [Vector3(-fw * 0.7, nose_y - 0.08, f), Vector3(fw * 0.7, nose_y - 0.08, f)]
	else:
		for x: float in [-1.0, 1.0]:
			var c := Vector3(x * (fw - 0.24), nose_y - 0.1, f + 0.035)
			kit.rounded_box(c, Vector3(0.4, 0.13, 0.14), 0.05, LENS, VehicleKit.Surf.LENS)
			kit.rounded_box(c + Vector3(x * 0.04, -0.005, -0.03), Vector3(0.16, 0.06, 0.1), 0.025, CHROME, VehicleKit.Surf.CHROME)
			headlights.append(Vector3(c.x, c.y, f))
		kit.rounded_box(Vector3(0, nose_y - 0.14, f + 0.0), Vector3(fw * 0.85, 0.16, 0.1), 0.04, TRIM, VehicleKit.Surf.TRIM)
		kit.rounded_box(Vector3(0, nose_y - 0.055, f - 0.005), Vector3(fw * 0.88, 0.025, 0.1), 0.012, CHROME, VehicleKit.Surf.CHROME)
	# Lower intake and splitter.
	kit.rounded_box(Vector3(0, sill + 0.2, f + 0.0), Vector3(fw * 1.1, 0.12, 0.1), 0.04, TRIM, VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, sill + 0.06, f + 0.16), Vector3(w * 0.9, 0.06, 0.22), 0.025, TRIM, VehicleKit.Surf.TRIM)
	for x: float in [-1.0, 1.0]:
		kit.rounded_box(Vector3(x * (fw * 0.9), sill + 0.2, f + 0.02), Vector3(0.18, 0.07, 0.08), 0.03, LENS, VehicleKit.Surf.LENS)

	# --- Back: taillights, bumper, plate, exhaust ------------------------------
	var back_st := VehicleKit.station_at(list, -f - 0.06)
	var bw := back_st.w
	if spec.get("light_bars", false):
		tail.rounded_box(Vector3(0, tail_y - 0.12, -f - 0.005), Vector3(bw * 1.8, 0.07, 0.08), 0.03, TAIL, VehicleKit.Surf.LENS)
	else:
		for x: float in [-1.0, 1.0]:
			tail.rounded_box(Vector3(x * (bw - 0.22), tail_y - 0.13, -f - 0.02), Vector3(0.38, 0.14, 0.12), 0.05, TAIL, VehicleKit.Surf.LENS)
			tail.rounded_box(Vector3(x * (bw - 0.05), tail_y - 0.13, -f - 0.25), Vector3(0.08, 0.12, 0.34), 0.035, TAIL, VehicleKit.Surf.LENS)
	kit.rounded_box(Vector3(0, sill + 0.14, -f - 0.08), Vector3(w * 0.96, 0.2, 0.18), 0.07, TRIM, VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, tail_y - 0.32, -f + 0.035), Vector3(0.5, 0.13, 0.03), 0.01, PLATE, VehicleKit.Surf.TRIM)
	kit.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-w * 0.28, sill + 0.06, -f - 0.02))
	kit.cylinder_x(Vector3.ZERO, 0.045, 0.16, 10, CHROME, VehicleKit.Surf.CHROME)
	kit.xf = Transform3D.IDENTITY

	# --- Sides: mirrors, handles, skirts --------------------------------------
	var cowl_z: float = zf.call(spec["cowl"])
	for x: float in [-1.0, 1.0]:
		var mst := VehicleKit.station_at(list, cowl_z + 0.25)
		var m := Vector3(x * (mst.w + 0.1), belt_y + 0.1, cowl_z + 0.25)
		kit.rounded_box(m, Vector3(0.2, 0.13, 0.11), 0.05, paint, VehicleKit.Surf.PAINT)
		kit.rounded_box(m + Vector3(-x * 0.1, -0.02, 0.0), Vector3(0.08, 0.04, 0.06), 0.015, TRIM, VehicleKit.Surf.TRIM)
		# Door handles at the beltline, front and rear doors.
		for hz: float in [lerpf(roof0, roof1, 0.2), lerpf(roof0, roof1, 0.72)]:
			var hs := VehicleKit.station_at(list, hz)
			kit.rounded_box(Vector3(x * (hs.w * 0.99), belt_y - 0.09, hz), Vector3(0.03, 0.035, 0.16), 0.012, CHROME, VehicleKit.Surf.CHROME)
	# --- Roof extras ---------------------------------------------------------
	if spec.get("rails", false):
		for x: float in [-1.0, 1.0]:
			kit.rounded_box(Vector3(x * w * 0.36, roof_y + 0.03, (roof0 + roof1) * 0.5), Vector3(0.05, 0.05, roof1 - roof0 - 0.3), 0.02, TRIM, VehicleKit.Surf.TRIM)
	if spec.get("glass_roof", false):
		kit.rounded_box(Vector3(0, roof_y - 0.005, (roof0 + roof1) * 0.5), Vector3(w * 0.6, 0.02, (roof1 - roof0) * 0.9), 0.01, TRIM, VehicleKit.Surf.GLASS)
	return {"axles": axles, "track": track, "wheel_r": r, "wheel_w": 0.27 + r * 0.12,
		"headlights": headlights, "lamps": lamps, "stations": list, "roof": Vector2(roof0, roof1)}


## A trooper's cruiser: white doors, push bar, spotlight, a light bar base
## (the bar's lamps are a separate mesh so they can flash).
static func _police_extras(kit: VehicleKit, size: Vector3, info: Dictionary) -> void:
	var list: Array[VehicleKit.Station] = info["stations"]
	var roof: Vector2 = info["roof"]
	var l := size.z
	var w := size.x
	for x: float in [-1.0, 1.0]:
		# White door panels as a slightly proud skin over the doors.
		var z0 := roof.x - 0.05
		var z1 := roof.y + 0.05
		var steps := 10
		for k in steps:
			var za := lerpf(z0, z1, float(k) / steps)
			var zb := lerpf(z0, z1, float(k + 1) / steps)
			var sa := VehicleKit.station_at(list, za)
			var sb := VehicleKit.station_at(list, zb)
			var ya0 := maxf(sa.yf + 0.12, info["wheel_r"] * 1.1)
			var ya1 := sa.yb - 0.04
			var yb0 := maxf(sb.yf + 0.12, info["wheel_r"] * 1.1)
			var yb1 := sb.yb - 0.04
			var n := Vector3(x, 0, 0)
			kit.flat_quad(Vector3(x * (sa.w + 0.008), ya0, za), Vector3(x * (sb.w + 0.008), yb0, zb),
				Vector3(x * (sb.w + 0.008), yb1, zb), Vector3(x * (sa.w + 0.008), ya1, za), n,
				Palette.SIGN_WHITE, VehicleKit.Surf.PAINT)
		# Spotlight by the A-pillar.
		if x < 0.0:
			kit.rounded_box(Vector3(x * (w * 0.5 - 0.02), size.y * 0.7, roof.x + 0.05), Vector3(0.1, 0.1, 0.16), 0.045, CHROME, VehicleKit.Surf.CHROME)
	# Push bar.
	var f := -l * 0.5
	for x: float in [-1.0, 1.0]:
		kit.rounded_box(Vector3(x * 0.32, 0.62, f - 0.14), Vector3(0.07, 0.55, 0.07), 0.03, TRIM, VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, 0.85, f - 0.14), Vector3(0.8, 0.07, 0.07), 0.03, TRIM, VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, 0.5, f - 0.14), Vector3(0.8, 0.07, 0.07), 0.03, TRIM, VehicleKit.Surf.TRIM)
	# Light bar base.
	kit.rounded_box(Vector3(0, size.y + 0.03, -l * 0.04), Vector3(w * 0.8, 0.06, 0.32), 0.025, TRIM, VehicleKit.Surf.TRIM)


# --- Pickups --------------------------------------------------------------------

static func _pickup(kit: VehicleKit, tail: VehicleKit, size: Vector3, paint: Color, r: float, lifted: bool) -> Dictionary:
	var w := size.x
	var h := size.y
	var l := size.z
	var f := -l * 0.5
	var zf := func(frac: float) -> float: return f + l * frac
	var nose_y := h * (0.62 if lifted else 0.6)
	var hood_y := h * (0.66 if lifted else 0.64)
	var cowl := zf.call(0.27) as float
	var roof0 := zf.call(0.37) as float
	var roof1 := zf.call(0.53) as float
	var cab_back := zf.call(0.565) as float
	var bed_floor := h * 0.5
	var rim := h * 0.66
	var belt_y := h * 0.6
	var top := PackedVector2Array([
		Vector2(f, nose_y - 0.06), Vector2(f + 0.08, nose_y), Vector2(zf.call(0.1), hood_y - 0.01),
		Vector2(cowl, hood_y), Vector2(roof0, h), Vector2(roof1, h - 0.01), Vector2(cab_back - 0.02, h - 0.04),
		Vector2(cab_back + 0.02, bed_floor), Vector2(-f, bed_floor)])
	var belt := PackedVector2Array([
		Vector2(f, nose_y - 0.12), Vector2(cowl - 0.05, hood_y - 0.05), Vector2(cowl + 0.12, belt_y),
		Vector2(roof1, belt_y + 0.02), Vector2(cab_back - 0.04, belt_y + 0.02),
		Vector2(cab_back + 0.04, bed_floor - 0.04), Vector2(-f, bed_floor - 0.04)])
	var front_axle := f + r + 0.75
	var rear_axle := -f - r - 0.75
	var axles := PackedFloat32Array([front_axle, rear_axle])
	var sill := r * (1.05 if lifted else 0.85)
	var list := kit.body(f, -f, top, belt, w, sill, axles, r, paint,
		PackedVector2Array([Vector2(lerpf(roof0, roof1, 0.52) - 0.05, lerpf(roof0, roof1, 0.52) + 0.05)]),
		Vector2(0.35, 0.15), 76, 0.07, 0.78)
	# Bed: side walls, tailgate, liner.
	var bed_len := -f - cab_back - 0.05
	var bed_mid := (cab_back + 0.05 - f) * 0.5
	for x: float in [-1.0, 1.0]:
		kit.rounded_box(Vector3(x * (w * 0.5 - 0.06), (bed_floor + rim) * 0.5 - 0.02, bed_mid), Vector3(0.12, rim - bed_floor + 0.04, bed_len), 0.04, paint, VehicleKit.Surf.PAINT)
	kit.rounded_box(Vector3(0, (bed_floor + rim) * 0.5 - 0.02, -f - 0.06), Vector3(w - 0.02, rim - bed_floor + 0.04, 0.1), 0.04, paint, VehicleKit.Surf.PAINT)
	kit.rounded_box(Vector3(0, (bed_floor + rim) * 0.5 - 0.02, cab_back + 0.08), Vector3(w - 0.1, rim - bed_floor + 0.04, 0.08), 0.03, paint, VehicleKit.Surf.PAINT)
	kit.rounded_box(Vector3(0, bed_floor + 0.01, bed_mid), Vector3(w - 0.2, 0.03, bed_len - 0.2), 0.01, Color(0.1, 0.1, 0.1), VehicleKit.Surf.TRIM)
	# Front: a big grille, square lamps, a chrome bumper.
	var fw := VehicleKit.station_at(list, f + 0.05).w
	var grille := Vector3(fw * 1.35, (nose_y - sill) * 0.5, 0.08)
	kit.rounded_box(Vector3(0, nose_y - grille.y * 0.5 - 0.06, f + 0.03), grille + Vector3(0.06, 0.06, 0.0), 0.04, CHROME, VehicleKit.Surf.CHROME)
	kit.rounded_box(Vector3(0, nose_y - grille.y * 0.5 - 0.06, f + 0.0), grille, 0.03, TRIM, VehicleKit.Surf.TRIM)
	for k in 3:
		kit.rounded_box(Vector3(0, nose_y - 0.1 - k * grille.y / 3.0, f - 0.02), Vector3(grille.x - 0.06, 0.03, 0.03), 0.012, CHROME, VehicleKit.Surf.CHROME)
	var headlights: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var c := Vector3(x * (fw - 0.16), nose_y - 0.14, f + 0.02)
		kit.rounded_box(c, Vector3(0.3, 0.2, 0.12), 0.04, LENS, VehicleKit.Surf.LENS)
		headlights.append(Vector3(c.x, c.y, f))
	kit.rounded_box(Vector3(0, sill + 0.12, f - 0.04), Vector3(w * 1.0, 0.22, 0.2), 0.06, CHROME if lifted else TRIM, VehicleKit.Surf.CHROME if lifted else VehicleKit.Surf.TRIM)
	# Back: tall lamps, step bumper, hitch.
	for x: float in [-1.0, 1.0]:
		tail.rounded_box(Vector3(x * (w * 0.5 - 0.08), rim - 0.22, -f - 0.02), Vector3(0.14, 0.34, 0.08), 0.04, TAIL, VehicleKit.Surf.LENS)
	kit.rounded_box(Vector3(0, sill + 0.08, -f - 0.04), Vector3(w * 1.0, 0.18, 0.2), 0.05, CHROME if lifted else TRIM, VehicleKit.Surf.CHROME if lifted else VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, rim - 0.45, -f + 0.0), Vector3(0.5, 0.13, 0.03), 0.01, PLATE, VehicleKit.Surf.TRIM)
	# Mirrors (big tow mirrors on the lifted one), handles.
	for x: float in [-1.0, 1.0]:
		var mst := VehicleKit.station_at(list, cowl + 0.3)
		var msz := Vector3(0.14, 0.26, 0.1) if lifted else Vector3(0.2, 0.15, 0.1)
		kit.rounded_box(Vector3(x * (mst.w + 0.12), belt_y + 0.14, cowl + 0.3), msz, 0.04, TRIM if lifted else paint, VehicleKit.Surf.TRIM if lifted else VehicleKit.Surf.PAINT)
		var hs := VehicleKit.station_at(list, lerpf(roof0, roof1, 0.3))
		kit.rounded_box(Vector3(x * hs.w, belt_y - 0.1, hs.z), Vector3(0.03, 0.04, 0.18), 0.012, CHROME, VehicleKit.Surf.CHROME)
	if lifted:
		# Cab-roof marker lights: very Texas.
		for x: float in [-0.3, -0.1, 0.1, 0.3]:
			kit.rounded_box(Vector3(x * w, h + 0.02, roof0 + 0.12), Vector3(0.12, 0.05, 0.07), 0.02, Palette.AMBER, VehicleKit.Surf.LENS)
	return {"axles": axles, "track": w * 0.5 - 0.17, "wheel_r": r, "wheel_w": 0.3 + r * 0.14,
		"headlights": headlights, "lamps": Vector2(rim - 0.22, nose_y - 0.14), "spokes": 6,
		"rim": CHROME if lifted else ALLOY}


# --- Big rigs -----------------------------------------------------------------

## Conventional long-nose tractor with a sleeper and an aero fairing, pulling
## a 53-foot box trailer.
static func _semi(kit: VehicleKit, tail: VehicleKit, size: Vector3, paint: Color, r: float) -> Dictionary:
	var w := size.x
	var h := size.y
	var l := size.z
	var f := -l * 0.5
	var tw := w * 0.94
	var cab := 6.2
	var top := PackedVector2Array([
		Vector2(f, 1.65), Vector2(f + 0.15, 1.85), Vector2(f + 2.2, 2.05), Vector2(f + 2.75, 2.95),
		Vector2(f + 3.25, 3.1), Vector2(f + 4.2, 3.75), Vector2(f + cab - 0.05, 3.8), Vector2(f + cab, 3.7)])
	var belt := PackedVector2Array([
		Vector2(f, 1.55), Vector2(f + 2.15, 1.98), Vector2(f + 2.4, 2.2), Vector2(f + 3.2, 2.25),
		Vector2(f + 3.45, 3.0), Vector2(f + 4.2, 3.68), Vector2(f + cab, 3.62)])
	var axles := PackedFloat32Array([f + 1.25, f + 4.55, f + 5.8])
	var list := kit.body(f, f + cab, top, belt, tw, 0.95, PackedFloat32Array([f + 1.25]), r, paint,
		PackedVector2Array(), Vector2(0.5, 0.2), 70, 0.14, 0.85)
	# Chrome grille, bumper and lamps.
	kit.rounded_box(Vector3(0, 1.4, f + 0.02), Vector3(tw * 0.58, 0.8, 0.1), 0.05, CHROME, VehicleKit.Surf.CHROME)
	for k in 6:
		kit.rounded_box(Vector3(0, 1.1 + k * 0.11, f - 0.02), Vector3(tw * 0.5, 0.035, 0.04), 0.012, TRIM, VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, 0.78, f - 0.08), Vector3(w * 1.0, 0.3, 0.26), 0.08, CHROME, VehicleKit.Surf.CHROME)
	var headlights: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var c := Vector3(x * tw * 0.4, 1.32, f + 0.25)
		kit.rounded_box(c, Vector3(0.34, 0.18, 0.2), 0.05, LENS, VehicleKit.Surf.LENS)
		headlights.append(Vector3(c.x, c.y, f))
		# Fenders over the steer axle.
		kit.rounded_box(Vector3(x * (tw * 0.5 + 0.02), r + 0.62, f + 1.25), Vector3(0.12, 0.1, r * 2.4), 0.04, paint, VehicleKit.Surf.PAINT)
		# Fuel tanks, steps and exhaust stacks.
		kit.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x * (tw * 0.5 - 0.3), 0.85, f + 3.0))
		kit.cylinder_x(Vector3.ZERO, 0.32, 1.3, 16, CHROME, VehicleKit.Surf.CHROME)
		kit.xf = Transform3D.IDENTITY
		kit.cylinder_y(Vector3(x * (tw * 0.5 - 0.12), 1.6, f + 3.55), 0.09, 2.7, 10, CHROME, VehicleKit.Surf.CHROME)
		kit.rounded_box(Vector3(x * (tw * 0.5 + 0.22), 2.55, f + 2.6), Vector3(0.1, 0.5, 0.25), 0.03, TRIM, VehicleKit.Surf.TRIM)
		kit.rounded_box(Vector3(x * (tw * 0.5 + 0.1), 2.55, f + 2.62), Vector3(0.24, 0.04, 0.04), 0.015, CHROME, VehicleKit.Surf.CHROME)
	# Chassis rails and fifth wheel.
	kit.rounded_box(Vector3(0, 0.9, f + 4.0), Vector3(1.0, 0.3, 5.0), 0.05, TRIM, VehicleKit.Surf.TRIM)
	# Sun visor.
	kit.rounded_box(Vector3(0, 3.05, f + 2.75), Vector3(tw * 0.8, 0.05, 0.3), 0.02, paint, VehicleKit.Surf.PAINT)

	# Trailer: a tall box with ribs, a rear door frame and an underride guard.
	var t0 := f + 6.6
	var t_len := -f - t0
	var t_mid := (t0 - f) * 0.5
	var floor_y := 1.3
	var body := Palette.TRAILER
	kit.rounded_box(Vector3(0, (floor_y + h) * 0.5, t_mid), Vector3(w, h - floor_y, t_len), 0.08, body, VehicleKit.Surf.PAINT)
	var z := t0 + 0.6
	while z < -f - 0.4:
		for x: float in [-1.0, 1.0]:
			kit.rounded_box(Vector3(x * (w * 0.5 + 0.005), (floor_y + h) * 0.5, z), Vector3(0.02, h - floor_y - 0.12, 0.06), 0.008, body.darkened(0.08), VehicleKit.Surf.PAINT)
		z += 1.2
	kit.rounded_box(Vector3(0, floor_y - 0.05, t_mid), Vector3(w * 0.96, 0.14, t_len - 0.1), 0.03, TRIM, VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, (floor_y + h) * 0.5, -f + 0.01), Vector3(w - 0.06, h - floor_y - 0.06, 0.04), 0.02, body.darkened(0.06), VehicleKit.Surf.PAINT)
	kit.rounded_box(Vector3(0, (floor_y + h) * 0.5, -f + 0.035), Vector3(0.04, h - floor_y - 0.1, 0.03), 0.01, CHROME, VehicleKit.Surf.CHROME)
	for k in 4:
		for x: float in [-1.0, 1.0]:
			kit.rounded_box(Vector3(x * (w * 0.5 - 0.08), floor_y + 0.35 + k * (h - floor_y - 0.6) / 3.0, -f + 0.04), Vector3(0.12, 0.05, 0.03), 0.01, CHROME, VehicleKit.Surf.CHROME)
	kit.rounded_box(Vector3(0, 0.6, -f - 0.15), Vector3(w * 0.9, 0.12, 0.12), 0.04, TRIM, VehicleKit.Surf.TRIM)
	for x: float in [-1.0, 1.0]:
		kit.rounded_box(Vector3(x * 0.8, 0.9, -f - 0.15), Vector3(0.08, 0.55, 0.08), 0.03, TRIM, VehicleKit.Surf.TRIM)
		# Landing gear legs.
		kit.rounded_box(Vector3(x * 0.7, 0.7, t0 + 1.6), Vector3(0.1, 1.2, 0.1), 0.03, TRIM, VehicleKit.Surf.TRIM)
		# Mud flaps.
		kit.rounded_box(Vector3(x * (w * 0.5 - 0.3), 0.55, -f - 0.75), Vector3(0.6, 0.6, 0.03), 0.01, TRIM, VehicleKit.Surf.TRIM)
		kit.rounded_box(Vector3(x * (tw * 0.5 - 0.3), 0.55, f + 6.35), Vector3(0.6, 0.6, 0.03), 0.01, TRIM, VehicleKit.Surf.TRIM)
		tail.rounded_box(Vector3(x * (w * 0.5 - 0.2), 1.45, -f + 0.02), Vector3(0.26, 0.12, 0.06), 0.03, TAIL, VehicleKit.Surf.LENS)
	# Running lamps along the trailer's top edge.
	for x: float in [-1.0, 1.0]:
		for k in 5:
			kit.rounded_box(Vector3(x * (w * 0.5 + 0.01), h - 0.12, t0 + 0.5 + k * (t_len - 1.0) / 4.0), Vector3(0.03, 0.05, 0.08), 0.01, Palette.AMBER, VehicleKit.Surf.LENS)
	axles.append(-f - 2.6)
	axles.append(-f - 1.4)
	return {"axles": axles, "track": w * 0.5 - 0.3, "wheel_r": r, "wheel_w": 0.58, "spokes": 8,
		"headlights": headlights, "lamps": Vector2(1.45, 1.32), "rim": CHROME}


## Cab-over dump truck with a tall steel bed and a striped rear bumper.
static func _dump_truck(kit: VehicleKit, tail: VehicleKit, size: Vector3, paint: Color, r: float) -> Dictionary:
	var w := size.x
	var h := size.y
	var l := size.z
	var f := -l * 0.5
	var cab := 2.4
	var top := PackedVector2Array([
		Vector2(f, 2.45), Vector2(f + 0.25, 2.78), Vector2(f + 0.7, 2.88), Vector2(f + cab, 2.88)])
	var belt := PackedVector2Array([
		Vector2(f, 1.75), Vector2(f + 0.3, 1.8), Vector2(f + cab - 0.5, 1.8), Vector2(f + cab - 0.2, 2.82),
		Vector2(f + cab, 2.82)])
	var axles := PackedFloat32Array([f + 1.2, -f - 2.5, -f - 1.3])
	var list := kit.body(f, f + cab, top, belt, w, 0.85, PackedFloat32Array([f + 1.2]), r, paint,
		PackedVector2Array(), Vector2(0.35, 0.12), 48, 0.1, 0.9)
	# Front: black grille panel, square lamps, steel bumper.
	kit.rounded_box(Vector3(0, 1.3, f - 0.01), Vector3(w * 0.6, 0.5, 0.06), 0.03, TRIM, VehicleKit.Surf.TRIM)
	var headlights: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var c := Vector3(x * (w * 0.5 - 0.28), 1.22, f + 0.02)
		kit.rounded_box(c, Vector3(0.3, 0.2, 0.1), 0.04, LENS, VehicleKit.Surf.LENS)
		headlights.append(Vector3(c.x, c.y, f))
		kit.rounded_box(Vector3(x * (w * 0.5 + 0.14), 2.2, f + 0.5), Vector3(0.08, 0.5, 0.22), 0.03, TRIM, VehicleKit.Surf.TRIM)
	kit.rounded_box(Vector3(0, 0.75, f - 0.06), Vector3(w * 1.02, 0.28, 0.2), 0.05, Color(0.3, 0.3, 0.3), VehicleKit.Surf.TRIM)
	# Chassis, tank and the bed.
	kit.rounded_box(Vector3(0, 0.85, 0.0), Vector3(1.0, 0.35, l - 0.6), 0.05, TRIM, VehicleKit.Surf.TRIM)
	kit.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(w * 0.5 - 0.35, 0.9, f + 3.0))
	kit.cylinder_x(Vector3.ZERO, 0.28, 1.0, 14, CHROME, VehicleKit.Surf.CHROME)
	kit.xf = Transform3D.IDENTITY
	kit.cylinder_y(Vector3(-w * 0.5 + 0.2, 1.4, f + cab + 0.1), 0.08, 1.9, 10, CHROME, VehicleKit.Surf.CHROME)
	var bed0 := f + cab + 0.3
	var bed1 := -f - 0.2
	var bed_c := paint.darkened(0.08)
	kit.rounded_box(Vector3(0, (1.15 + h) * 0.5, (bed0 + bed1) * 0.5), Vector3(w, h - 1.15, bed1 - bed0), 0.06, bed_c, VehicleKit.Surf.PAINT)
	# Bed ribs and the cab protector over the cab.
	var z := bed0 + 0.4
	while z < bed1 - 0.2:
		for x: float in [-1.0, 1.0]:
			kit.rounded_box(Vector3(x * (w * 0.5 + 0.03), (1.15 + h) * 0.5, z), Vector3(0.06, h - 1.25, 0.12), 0.02, bed_c.darkened(0.1), VehicleKit.Surf.PAINT)
		z += 0.9
	kit.rounded_box(Vector3(0, h - 0.05, bed0 - 0.3), Vector3(w * 0.96, 0.08, 0.7), 0.03, bed_c, VehicleKit.Surf.PAINT)
	# Orange-and-white striped bumper.
	for i in 6:
		var x := -w * 0.5 + w * (i + 0.5) / 6.0
		kit.rounded_box(Vector3(x, 0.75, -f - 0.1), Vector3(w / 6.0 - 0.01, 0.22, 0.14), 0.03,
			Palette.CONE_ORANGE if i % 2 == 0 else Palette.SIGN_WHITE, VehicleKit.Surf.PAINT)
	for x: float in [-1.0, 1.0]:
		tail.rounded_box(Vector3(x * (w * 0.5 - 0.22), 1.15, -f - 0.15), Vector3(0.24, 0.14, 0.08), 0.03, TAIL, VehicleKit.Surf.LENS)
	return {"axles": axles, "track": w * 0.5 - 0.3, "wheel_r": r, "wheel_w": 0.5, "spokes": 8,
		"headlights": headlights, "lamps": Vector2(1.15, 1.22), "rim": Color(0.85, 0.85, 0.82)}
