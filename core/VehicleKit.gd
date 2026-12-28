class_name VehicleKit
extends RefCounted
## Builds smooth, detailed vehicle meshes in code: a lofted body shell with
## real wheel arches, a glasshouse with pillars, rounded detail parts (lamps,
## grilles, bumpers, mirrors) and lathed wheels with alloy rims.
##
## Parts are sorted into a few surfaces, each with one shared material
## (VehicleMaterials): paint, glass, black trim, chrome, rubber and lamp
## lenses. Paint and trim take their color from vertex colors, so every car on
## the road shares the same six materials whatever its color: six draw calls
## per car at most, and the same shader variants everywhere.
##
## Local space matches the rest of the game: -Z is forward, +X is right,
## y = 0 is the road.

enum Surf { PAINT, GLASS, TRIM, CHROME, RUBBER, LENS }
const SURF_COUNT := 6

## One cross-section of the body shell.
class Station:
	var z := 0.0
	var w := 1.0       # half width at the widest point
	var yf := 0.3      # bottom of the sill (rises over the wheels)
	var yb := 0.9      # beltline (where the glass starts)
	var yt := 1.4      # top: roof over the cabin, deck over hood and trunk
	var g := 0.0       # 0 = deck, 1 = glasshouse
	var pts: Array[Vector3] = []


var xf := Transform3D.IDENTITY
var _st: Array[SurfaceTool] = []
var _used: Array[bool] = []


func _init() -> void:
	for i in SURF_COUNT:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st.append(st)
		_used.append(false)


func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for i in SURF_COUNT:
		if not _used[i]:
			continue
		_st[i].index()
		_st[i].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, VehicleMaterials.get_material(i))
	return mesh


## A triangle with its own vertex normals. Winding is fixed to face `facing`.
func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		color: Color, surf: int) -> void:
	var pa := xf * a
	var pb := xf * b
	var pc := xf * c
	var basis := xf.basis
	var ma := (basis * na).normalized()
	var mb := (basis * nb).normalized()
	var mc := (basis * nc).normalized()
	var facing := ma + mb + mc
	if (pc - pa).cross(pb - pa).dot(facing) < 0.0:
		var t := pb
		pb = pc
		pc = t
		var tn := mb
		mb = mc
		mc = tn
	var st := _st[surf]
	st.set_color(color)
	st.set_normal(ma)
	st.add_vertex(pa)
	st.set_normal(mb)
	st.add_vertex(pb)
	st.set_normal(mc)
	st.add_vertex(pc)
	_used[surf] = true


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		nd: Vector3, color: Color, surf: int) -> void:
	tri(a, b, c, na, nb, nc, color, surf)
	tri(a, c, d, na, nc, nd, color, surf)


## A flat-shaded quad (one normal).
func flat_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color, surf: int) -> void:
	quad(a, b, c, d, n, n, n, n, color, surf)


# --- Rounded boxes --------------------------------------------------------------

## A box with rounded edges and corners (radius r), smooth-shaded.
func rounded_box(center: Vector3, size: Vector3, r: float, color: Color, surf: int) -> void:
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.98)
	var inner := h - Vector3.ONE * r
	# Grid coordinates along each axis: flat middle, a few rows round each edge.
	var axes: Array[PackedFloat32Array] = []
	for k in 3:
		var hk := h[k]
		var ik := inner[k]
		axes.append(PackedFloat32Array([-hk, lerpf(-hk, -ik, 0.3), -ik, ik, lerpf(hk, ik, 0.3), hk]))
	# Each face: fixed axis `fa` at sign s, varying axes u and v.
	for fa in 3:
		var ua := (fa + 1) % 3
		var va := (fa + 2) % 3
		for s: float in [-1.0, 1.0]:
			var grid: Array = []
			for iu in 6:
				var row: Array = []
				for iv in 6:
					var p := Vector3.ZERO
					p[fa] = h[fa] * s
					p[ua] = axes[ua][iu]
					p[va] = axes[va][iv]
					var core := p.clamp(-inner, inner)
					var n := (p - core)
					n = n.normalized() if n.length_squared() > 1e-10 else Vector3.ZERO
					if n == Vector3.ZERO:
						n[fa] = s
					row.append([center + core + n * r, n])
				grid.append(row)
			for iu in 5:
				for iv in 5:
					var a: Array = grid[iu][iv]
					var b: Array = grid[iu + 1][iv]
					var c: Array = grid[iu + 1][iv + 1]
					var d: Array = grid[iu][iv + 1]
					quad(a[0], b[0], c[0], d[0], a[1], b[1], c[1], d[1], color, surf)


## An upright cylinder (axis along local X after `xf`), smooth sides, flat caps.
func cylinder_x(center: Vector3, radius: float, length: float, sides: int, color: Color, surf: int,
		caps := true) -> void:
	var hl := length * 0.5
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(0.0, cos(a0), sin(a0))
		var d1 := Vector3(0.0, cos(a1), sin(a1))
		var p0 := center + d0 * radius
		var p1 := center + d1 * radius
		quad(p0 + Vector3(-hl, 0, 0), p1 + Vector3(-hl, 0, 0), p1 + Vector3(hl, 0, 0), p0 + Vector3(hl, 0, 0),
			d0, d1, d1, d0, color, surf)
		if caps:
			for sx: float in [-1.0, 1.0]:
				var n := Vector3(sx, 0, 0)
				tri(center + Vector3(sx * hl, 0, 0), p0 + Vector3(sx * hl, 0, 0), p1 + Vector3(sx * hl, 0, 0), n, n, n, color, surf)


## A vertical cylinder (axis Y), for exhaust stacks and posts.
func cylinder_y(base: Vector3, radius: float, height: float, sides: int, color: Color, surf: int) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var up := Vector3(0, height, 0)
		quad(base + d0 * radius, base + d1 * radius, base + d1 * radius + up, base + d0 * radius + up,
			d0, d1, d1, d0, color, surf)
		tri(base + up, base + d0 * radius + up, base + d1 * radius + up, Vector3.UP, Vector3.UP, Vector3.UP, color, surf)


# --- Wheels -------------------------------------------------------------------

## A wheel centered at `center`, axis along X: a rounded tire, a dished alloy
## rim with `spokes` spokes, and a dark brake disc behind it. `outer` = +1 if
## the outside face looks toward +X.
func wheel(center: Vector3, radius: float, width: float, outer: float, spokes := 5, sides := 20,
		rim_color := Color(0.78, 0.79, 0.8)) -> void:
	var hw := width * 0.5
	var rim_r := radius * 0.64
	var tire_c := Color(0.07, 0.07, 0.075)
	# Tire profile (x across the tread, radius), inside to outside.
	var prof: Array[Vector2] = [
		Vector2(-hw, rim_r), Vector2(-hw, radius * 0.86), Vector2(-hw * 0.86, radius * 0.97),
		Vector2(-hw * 0.6, radius), Vector2(hw * 0.6, radius), Vector2(hw * 0.86, radius * 0.97),
		Vector2(hw, radius * 0.86), Vector2(hw, rim_r),
	]
	_lathe(center, prof, sides, tire_c, Surf.RUBBER, outer)
	# Rim: a dished face set in from the sidewall, with a lip.
	var face := hw - 0.02
	var lip: Array[Vector2] = [
		Vector2(face + 0.005, rim_r * 1.04), Vector2(face - 0.01, rim_r * 0.98), Vector2(face - 0.06, rim_r * 0.9),
	]
	_lathe(center, lip, sides, rim_color, Surf.CHROME, outer)
	# Dark barrel and brake disc behind the spokes.
	var disc := Vector3(outer * (face - 0.07), 0, 0)
	_disc(center + disc, rim_r * 0.92, sides, Color(0.12, 0.12, 0.13), Surf.TRIM, outer)
	# Spokes and hub.
	for s in spokes:
		var a := TAU * s / spokes
		var dir := Vector3(0.0, cos(a), sin(a))
		var side := Vector3(0.0, -sin(a), cos(a))
		var hub := center + Vector3(outer * (face - 0.035), 0, 0)
		var tip := hub + dir * rim_r * 0.92 + Vector3(-outer * 0.025, 0, 0)
		var wid := rim_r * 0.22
		var n := Vector3(outer, 0, 0)
		var a0 := hub + side * wid * 0.6
		var a1 := hub - side * wid * 0.6
		var b0 := tip + side * wid * 0.45
		var b1 := tip - side * wid * 0.45
		flat_quad(a0, a1, b1, b0, n, rim_color, Surf.CHROME)
		# Spoke sides, so they read as solid from an angle.
		var back := Vector3(-outer * 0.04, 0, 0)
		flat_quad(a0, b0, b0 + back, a0 + back, side, rim_color.darkened(0.15), Surf.CHROME)
		flat_quad(a1, b1, b1 + back, a1 + back, -side, rim_color.darkened(0.15), Surf.CHROME)
	_disc(center + Vector3(outer * (face - 0.03), 0, 0), rim_r * 0.24, 10, rim_color.lightened(0.1), Surf.CHROME, outer)


## Revolves a profile of (x, radius) points around the X axis.
func _lathe(center: Vector3, prof: Array[Vector2], sides: int, color: Color, surf: int, outer: float) -> void:
	var count := prof.size()
	# Profile normals (in the x/radius plane), smoothed between segments.
	var pn: Array[Vector2] = []
	for k in count:
		var a := prof[maxi(k - 1, 0)]
		var b := prof[mini(k + 1, count - 1)]
		var t := (b - a).normalized()
		# Profiles run inside -> outside around the solid, so this points out of it.
		pn.append(Vector2(-t.y, t.x))
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(0.0, cos(a0), sin(a0))
		var d1 := Vector3(0.0, cos(a1), sin(a1))
		for k in count - 1:
			var p := prof[k]
			var q := prof[k + 1]
			var np := pn[k]
			var nq := pn[k + 1]
			var x0 := p.x * outer
			var x1 := q.x * outer
			var v00 := center + Vector3(x0, 0, 0) + d0 * p.y
			var v01 := center + Vector3(x0, 0, 0) + d1 * p.y
			var v11 := center + Vector3(x1, 0, 0) + d1 * q.y
			var v10 := center + Vector3(x1, 0, 0) + d0 * q.y
			var n00 := (Vector3(np.x * outer, 0, 0) + d0 * np.y).normalized()
			var n01 := (Vector3(np.x * outer, 0, 0) + d1 * np.y).normalized()
			var n11 := (Vector3(nq.x * outer, 0, 0) + d1 * nq.y).normalized()
			var n10 := (Vector3(nq.x * outer, 0, 0) + d0 * nq.y).normalized()
			quad(v00, v01, v11, v10, n00, n01, n11, n10, color, surf)


## A flat disc facing +X (outer = 1) or -X.
func _disc(center: Vector3, radius: float, sides: int, color: Color, surf: int, outer: float) -> void:
	var n := Vector3(outer, 0, 0)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		tri(center, center + Vector3(0.0, cos(a0), sin(a0)) * radius,
			center + Vector3(0.0, cos(a1), sin(a1)) * radius, n, n, n, color, surf)


# --- The body shell -----------------------------------------------------------

## Samples a polyline of (z, y) points at z, smoothed over `soft` meters.
static func profile_at(poly: PackedVector2Array, z: float, soft := 0.0) -> float:
	if soft <= 0.0:
		return _poly(poly, z)
	var acc := 0.0
	for k in 7:
		acc += _poly(poly, z + (k - 3) * soft / 3.0)
	return acc / 7.0


static func _poly(poly: PackedVector2Array, z: float) -> float:
	if z <= poly[0].x:
		return poly[0].y
	for i in poly.size() - 1:
		var a := poly[i]
		var b := poly[i + 1]
		if z <= b.x:
			return lerpf(a.y, b.y, (z - a.x) / maxf(b.x - a.x, 1e-5))
	return poly[poly.size() - 1].y


## Lofts a body shell from front (z0) to back (z1).
##   top, belt: (z, y) polylines for the roof/deck line and the beltline
##   width: overall width; sill: sill height; axles: wheel z positions;
##   wheel_r: wheel radius (arches are cut over each one)
##   pillars: z ranges painted as black B-pillars
##   corner: (front, rear) plan-view corner radius
## Returns the stations so callers can hang parts on the shell.
func body(z0: float, z1: float, top: PackedVector2Array, belt: PackedVector2Array, width: float,
		sill: float, axles: PackedFloat32Array, wheel_r: float, paint: Color,
		pillars: PackedVector2Array = PackedVector2Array(), corner := Vector2(0.45, 0.4),
		stations := 64, soft := 0.12, tumble := 0.74, open_back := false) -> Array[Station]:
	var list: Array[Station] = []
	var length := z1 - z0
	for i in stations + 1:
		var t := float(i) / stations
		# Denser stations toward the ends, where the shape turns fastest.
		var u := t - 0.085 * sin(TAU * t)
		var st := Station.new()
		st.z = z0 + length * u
		var d_front := st.z - z0
		var d_back := z1 - st.z
		var k := 1.0
		if d_front < corner.x:
			var e := (corner.x - d_front) / corner.x
			k = 1.0 - 0.42 * (1.0 - sqrt(maxf(1.0 - e * e, 0.0)))
		if d_back < corner.y and not open_back:
			var e := (corner.y - d_back) / corner.y
			k = minf(k, 1.0 - 0.38 * (1.0 - sqrt(maxf(1.0 - e * e, 0.0))))
		st.w = width * 0.5 * k
		st.yt = profile_at(top, st.z, soft)
		st.yb = minf(profile_at(belt, st.z, soft), st.yt - 0.02)
		# Sill, tucked up under the bumpers and arched over each wheel.
		var yf := sill + 0.12 * pow(maxf(0.0, 1.0 - d_front / 0.35), 2.0)
		if not open_back:
			yf += 0.1 * pow(maxf(0.0, 1.0 - d_back / 0.3), 2.0)
		for az in axles:
			var ar := wheel_r * 1.13
			var dz := absf(st.z - az)
			if dz < ar:
				yf = maxf(yf, wheel_r + sqrt(ar * ar - dz * dz) * 0.97)
		st.yf = minf(yf, st.yb - 0.14)
		st.g = smoothstep(0.12, 0.28, st.yt - st.yb)
		st.pts = _ring(st, tumble)
		list.append(st)
	_skin(list, paint, pillars)
	_cap(list[0], -1.0, paint)
	if not open_back:
		_cap(list[list.size() - 1], 1.0, paint)
	return list


## Right-half cross-section points, bottom center to roof center.
func _ring(st: Station, tumble: float) -> Array[Vector3]:
	var w := st.w
	var yf := st.yf
	var yb := st.yb
	var yt := st.yt
	var side := yb - yf
	var crown := yt - yb
	var pts: Array[Vector3] = []
	pts.append(Vector3(0.0, yf, st.z))
	pts.append(Vector3(w * 0.88, yf, st.z))
	pts.append(Vector3(w * 0.985, yf + side * 0.16, st.z))
	pts.append(Vector3(w, yf + side * 0.58, st.z))
	pts.append(Vector3(w * 0.985, yb - minf(0.05, side * 0.2), st.z))
	pts.append(Vector3(w * 0.955, yb, st.z))
	# Glasshouse (g = 1) or hood/trunk deck (g = 0).
	var gh: Array[Vector2] = [
		Vector2(w * 0.9, yb + 0.03), Vector2(w * tumble, yt - 0.07),
		Vector2(w * (tumble - 0.12), yt - 0.008), Vector2(0.0, yt)]
	var dk: Array[Vector2] = [
		Vector2(w * 0.9, yb + crown * 0.4), Vector2(w * 0.68, yb + crown * 0.8),
		Vector2(w * 0.38, yb + crown * 0.96), Vector2(0.0, yt)]
	for k in 4:
		var p := dk[k].lerp(gh[k], st.g)
		pts.append(Vector3(p.x, p.y, st.z))
	return pts


## Which surface a quad of the shell gets: segment j between stations i, i+1.
func _surf(list: Array[Station], i: int, j: int, pillars: PackedVector2Array) -> int:
	var a := list[i]
	var b := list[i + 1]
	if j <= 1:
		return Surf.TRIM  # underside and rocker
	if j <= 4:
		return Surf.PAINT
	var glassy := a.g > 0.55 and b.g > 0.55
	var steep := absf(b.yt - a.yt) / maxf(absf(b.z - a.z), 1e-4) > 0.45
	var zm := (a.z + b.z) * 0.5
	var pillar := false
	for p in pillars:
		if zm > p.x and zm < p.y:
			pillar = true
	if j == 5:
		return Surf.TRIM if glassy else Surf.PAINT
	if j == 6:
		if not glassy or steep:
			return Surf.PAINT
		return Surf.TRIM if pillar else Surf.GLASS
	# Roof (j = 7, 8): glass where it sweeps steeply (windshield, back glass).
	if glassy and steep:
		return Surf.GLASS
	return Surf.PAINT


func _skin(list: Array[Station], paint: Color, pillars: PackedVector2Array) -> void:
	var n_st := list.size()
	var n_pt := list[0].pts.size()
	# Surfaces per quad, so normals can crease where the surface changes.
	var surf: Array = []
	for i in n_st - 1:
		var row: Array[int] = []
		for j in n_pt - 1:
			row.append(_surf(list, i, j, pillars))
		surf.append(row)
	# Smoothing groups across the ring: underside, side, upper.
	var group_of := func(j: int) -> int:
		return 0 if j < 1 else (1 if j < 5 else 2)
	for side: float in [1.0, -1.0]:
		var mirror := Vector3(side, 1.0, 1.0)
		for i in n_st - 1:
			for j in n_pt - 1:
				var s: int = surf[i][j]
				var grp: int = group_of.call(j)
				var corners: Array[Vector3] = []
				var normals: Array[Vector3] = []
				for c in 4:
					var ci := i + (1 if c == 1 or c == 2 else 0)
					var cj := j + (1 if c >= 2 else 0)
					corners.append(list[ci].pts[cj] * mirror)
					normals.append(_normal(list, surf, ci, cj, i, j, grp, s, group_of) * mirror)
				var color := paint
				if s == Surf.TRIM:
					color = Color(0.06, 0.06, 0.065)
				quad(corners[0], corners[1], corners[2], corners[3],
					normals[0], normals[1], normals[2], normals[3], color, s)


## Vertex normal at shell point (ci, cj) as seen from quad (qi, qj).
func _normal(list: Array[Station], surf: Array, ci: int, cj: int, qi: int, qj: int, grp: int,
		s: int, group_of: Callable) -> Vector3:
	var n_st := list.size()
	var n_pt := list[0].pts.size()
	# Along the ring: neighbors within the same smoothing group.
	var j0 := cj - 1
	var j1 := cj + 1
	if j0 < 0 or group_of.call(j0) != grp:
		j0 = cj
	if j1 >= n_pt or group_of.call(cj) != grp:
		j1 = cj
	if j0 == j1:
		j0 = qj
		j1 = qj + 1
	# Along the body: neighbors whose quads have the same surface.
	var i0 := ci - 1
	var i1 := ci + 1
	if i0 < 0 or (i0 < n_st - 1 and int(surf[i0][qj]) != s and i0 != qi):
		i0 = ci
	if i1 >= n_st or (ci < n_st - 1 and int(surf[ci][qj]) != s and ci != qi):
		i1 = ci
	if i0 == i1:
		i0 = qi
		i1 = qi + 1
	var t_ring: Vector3 = list[ci].pts[j1] - list[ci].pts[j0]
	if cj == n_pt - 1:
		# Roof center line: smooth across onto the mirrored half.
		var prev: Vector3 = list[ci].pts[cj - 1]
		t_ring = Vector3(-prev.x, prev.y, prev.z) - prev
	var t_len: Vector3 = list[i1].pts[cj] - list[i0].pts[cj]
	var n := t_ring.cross(t_len)
	if n.length_squared() < 1e-12:
		n = Vector3.UP
	n = n.normalized()
	# Outward: away from the body's center line.
	var p: Vector3 = list[ci].pts[cj]
	var mid_y := (list[ci].yf + list[ci].yt) * 0.5
	var out := Vector3(p.x, p.y - mid_y, 0.0)
	var z_mid := (list[0].z + list[n_st - 1].z) * 0.5
	out.z = (p.z - z_mid) * 0.15
	if n.dot(out) < 0.0:
		n = -n
	return n


## Closes an end of the shell: a slightly domed fan facing -Z or +Z.
func _cap(st: Station, dir: float, paint: Color) -> void:
	# Horizontal bands between each ring point and its mirror image, so the
	# end face is split by height: trim at the bottom, paint, then glass (a
	# tailgate window or a cab-over windshield) at the top.
	var n := Vector3(0, 0, dir)
	var bulge := Vector3(0, 0, dir * 0.02)
	for j in st.pts.size() - 1:
		var a: Vector3 = st.pts[j]
		var b: Vector3 = st.pts[j + 1]
		var am := Vector3(-a.x, a.y, a.z)
		var bm := Vector3(-b.x, b.y, b.z)
		var color := paint
		var surf := Surf.PAINT
		if j < 2:
			surf = Surf.TRIM
			color = Color(0.06, 0.06, 0.065)
		elif j == 5 and st.g > 0.55:
			surf = Surf.TRIM
			color = Color(0.06, 0.06, 0.065)
		elif j >= 6 and st.g > 0.55:
			surf = Surf.GLASS
		var up := (b - a).normalized()
		var tilt := (n + Vector3(0.0, -up.z * dir, 0.0) * 0.0).normalized()
		# Edges lean out a little so the face doesn't read as a flat plate.
		var na := (tilt + Vector3(a.x, 0.0, 0.0) * 0.25).normalized()
		var nam := (tilt + Vector3(-a.x, 0.0, 0.0) * 0.25).normalized()
		var nb := (tilt + Vector3(b.x, 0.0, 0.0) * 0.25).normalized()
		var nbm := (tilt + Vector3(-b.x, 0.0, 0.0) * 0.25).normalized()
		var mid_a := Vector3(0.0, a.y, a.z) + bulge
		var mid_b := Vector3(0.0, b.y, b.z) + bulge
		quad(am, mid_a, mid_b, bm, nam, n, n, nbm, color, surf)
		quad(mid_a, a, b, mid_b, n, na, nb, n, color, surf)


## Height of the shell's top surface at (x, z), for placing parts on it.
static func top_at(list: Array[Station], z: float) -> float:
	for i in list.size() - 1:
		if z <= list[i + 1].z:
			var t := (z - list[i].z) / maxf(list[i + 1].z - list[i].z, 1e-5)
			return lerpf(list[i].yt, list[i + 1].yt, clampf(t, 0.0, 1.0))
	return list[list.size() - 1].yt


static func station_at(list: Array[Station], z: float) -> Station:
	var best := list[0]
	for st in list:
		if absf(st.z - z) < absf(best.z - z):
			best = st
	return best
