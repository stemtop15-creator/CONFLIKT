class_name WeaponBuilder
extends RefCounted
## Builds the detailed sci-fi tag weapons from code.
## Shapes: bevelled side-profile extrusions (receivers, grips, stocks), lathe
## shapes (barrels, coils, scopes) and primitives. All static parts are merged
## per material into one mesh; animated parts (pump, LEDs, energy cell, coils)
## stay separate and are driven by WeaponFX.
## Materials use generated noise textures (wear, roughness, rubber grain) so
## nothing needs to be imported.

const SEG := 16

# ---------------------------------------------------------------- shared textures
static var _tex: Dictionary = {}


static func _noise_tex(key: String, freq: float, octaves: int, normal := false, seamless := true) -> NoiseTexture2D:
	if _tex.has(key):
		return _tex[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = hash(key)
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = seamless
	t.noise = n
	if normal:
		t.as_normal_map = true
		t.bump_strength = 4.0
	_tex[key] = t
	return t


## kind: "polymer", "metal", "dark", "rubber", "paint", "glow", "glass", "lens"
static func material(kind: String, color := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 6.0
	match kind:
		"polymer":
			m.albedo_color = Color(0.82, 0.84, 0.87)
			m.roughness = 0.55
			m.roughness_texture = _noise_tex("wear", 0.03, 4)
			m.normal_enabled = true
			m.normal_texture = _noise_tex("grain", 0.12, 2, true)
			m.normal_scale = 0.15
		"metal":
			m.albedo_color = Color(0.62, 0.64, 0.68)
			m.metallic = 0.85
			m.roughness = 0.32
			m.roughness_texture = _noise_tex("scratch", 0.06, 5)
			m.normal_enabled = true
			m.normal_texture = _noise_tex("brushed", 0.2, 2, true)
			m.normal_scale = 0.1
		"dark":
			m.albedo_color = Color(0.11, 0.12, 0.14)
			m.metallic = 0.7
			m.roughness = 0.42
			m.roughness_texture = _noise_tex("wear", 0.03, 4)
			m.normal_enabled = true
			m.normal_texture = _noise_tex("grain", 0.12, 2, true)
			m.normal_scale = 0.2
		"rubber":
			m.albedo_color = Color(0.07, 0.07, 0.08)
			m.roughness = 0.92
			m.normal_enabled = true
			m.normal_texture = _noise_tex("rubber", 0.5, 1, true)
			m.normal_scale = 0.7
			m.uv1_scale = Vector3.ONE * 14.0
		"paint":
			m.albedo_color = color
			m.metallic = 0.35
			m.roughness = 0.38
			m.roughness_texture = _noise_tex("wear", 0.03, 4)
			m.clearcoat_enabled = true
			m.clearcoat = 0.4
		"glow":
			m.albedo_color = color.lightened(0.3)
			m.emission_enabled = true
			m.emission = color.lightened(0.35)
			m.emission_energy_multiplier = 2.2
			m.roughness = 0.3
		"glass":
			m.albedo_color = Color(color.r, color.g, color.b, 0.28)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic = 0.2
			m.roughness = 0.05
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = 0.35
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"lens":
			m.albedo_color = Color(0.1, 0.25, 0.3)
			m.metallic = 0.9
			m.roughness = 0.05
			m.emission_enabled = true
			m.emission = color.lightened(0.2)
			m.emission_energy_multiplier = 0.6
	return m


# ---------------------------------------------------------------- builder state
var root: Node3D
var _groups: Dictionary = {}      # Material -> SurfaceTool
var mats: Dictionary = {}         # name -> Material


func _init(p_root: Node3D) -> void:
	root = p_root


func _st(m: Material) -> SurfaceTool:
	if not _groups.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_groups[m] = st
	return _groups[m]


## Writes all merged static geometry into one MeshInstance3D.
func finish(parent: Node3D = null) -> MeshInstance3D:
	var am := ArrayMesh.new()
	var list: Array = []
	for m in _groups.keys():
		var st: SurfaceTool = _groups[m]
		st.commit(am)
		list.append(m)
	for i in list.size():
		am.surface_set_material(i, list[i])
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = am
	(parent if parent else root).add_child(mi)
	_groups.clear()
	return mi


## Adds a triangle. Godot treats clockwise triangles (seen from outside) as
## front faces, so callers pass the outward normal and the order is fixed here.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, xf: Transform3D, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	if na == Vector3.ZERO:
		na = (c - a).cross(b - a).normalized()
		nb = na
		nc = na
	var nbasis := xf.basis.inverse().transposed()
	st.set_normal((nbasis * na).normalized())
	st.add_vertex(xf * a)
	st.set_normal((nbasis * nb).normalized())
	st.add_vertex(xf * b)
	st.set_normal((nbasis * nc).normalized())
	st.add_vertex(xf * c)


# ---------------------------------------------------------------- shapes
## Triangle with a known outward direction: the winding is fixed so that the
## face is front-facing (cross(b - a, c - a) points outward).
func _tri_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, xf: Transform3D, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	var fn := n.normalized()
	if na == Vector3.ZERO:
		na = fn
		nb = fn
		nc = fn
	if (b - a).cross(c - a).dot(n) > 0.0:
		_tri(st, a, c, b, xf, na, nc, nb)
	else:
		_tri(st, a, b, c, xf, na, nb, nc)


func _quad_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, xf: Transform3D) -> void:
	_tri_n(st, a, b, c, n, xf)
	_tri_n(st, a, c, d, n, xf)


## Side-profile extrusion. `profile` is a polygon in the (z, y) plane, extruded
## across x (width) with chamfered edges of size `bevel`.
func extrude(profile: PackedVector2Array, width: float, m: Material, bevel := 0.006, xf := Transform3D.IDENTITY) -> void:
	var st := _st(m)
	var pts := profile.duplicate()
	var area := 0.0
	for i in pts.size():
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[(i + 1) % pts.size()]
		area += p.x * q.y - q.x * p.y
	if area < 0.0:
		pts.reverse()   # make it counter-clockwise (math orientation)
	var n := pts.size()
	# inset polygon: offset every vertex toward the inside along the bisector
	var inset := PackedVector2Array()
	inset.resize(n)
	for i in n:
		var p0: Vector2 = pts[(i - 1 + n) % n]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var e0 := (p1 - p0).normalized()
		var e1 := (p2 - p1).normalized()
		var n0 := Vector2(-e0.y, e0.x)   # left normal = inside for CCW
		var n1 := Vector2(-e1.y, e1.x)
		var bis := n0 + n1
		if bis.length() < 0.001:
			bis = n0
		bis = bis.normalized()
		inset[i] = p1 + bis * (bevel / maxf(0.35, bis.dot(n0)))
	var hw := width * 0.5
	var hi := hw - bevel
	var idx := Geometry2D.triangulate_polygon(inset)
	for t in range(0, idx.size(), 3):
		var a: Vector2 = inset[idx[t]]
		var b: Vector2 = inset[idx[t + 1]]
		var c: Vector2 = inset[idx[t + 2]]
		_tri_n(st, Vector3(hw, a.y, a.x), Vector3(hw, b.y, b.x), Vector3(hw, c.y, c.x), Vector3.RIGHT, xf)
		_tri_n(st, Vector3(-hw, a.y, a.x), Vector3(-hw, b.y, b.x), Vector3(-hw, c.y, c.x), Vector3.LEFT, xf)
	for i in n:
		var j := (i + 1) % n
		var o0: Vector2 = pts[i]
		var o1: Vector2 = pts[j]
		var i0: Vector2 = inset[i]
		var i1: Vector2 = inset[j]
		var e := (o1 - o0).normalized()
		var out := Vector3(0, -e.x, e.y)   # outward normal of the edge (right normal in z,y)
		_quad_n(st, Vector3(hi, o0.y, o0.x), Vector3(hi, o1.y, o1.x), Vector3(-hi, o1.y, o1.x), Vector3(-hi, o0.y, o0.x), out, xf)
		_quad_n(st, Vector3(hw, i0.y, i0.x), Vector3(hw, i1.y, i1.x), Vector3(hi, o1.y, o1.x), Vector3(hi, o0.y, o0.x), out + Vector3.RIGHT, xf)
		_quad_n(st, Vector3(-hi, o0.y, o0.x), Vector3(-hi, o1.y, o1.x), Vector3(-hw, i1.y, i1.x), Vector3(-hw, i0.y, i0.x), out + Vector3.LEFT, xf)


## Lathe around the local Z axis: profile = [Vector2(radius, z), …] from back to front.
func lathe(profile: PackedVector2Array, m: Material, xf := Transform3D.IDENTITY, seg := SEG, closed := true) -> void:
	var st := _st(m)
	for i in profile.size() - 1:
		var r0: float = profile[i].x
		var z0: float = profile[i].y
		var r1: float = profile[i + 1].x
		var z1: float = profile[i + 1].y
		for s in seg:
			var a0 := TAU * s / seg
			var a1 := TAU * (s + 1) / seg
			var p00 := Vector3(cos(a0) * r0, sin(a0) * r0, z0)
			var p01 := Vector3(cos(a1) * r0, sin(a1) * r0, z0)
			var p10 := Vector3(cos(a0) * r1, sin(a0) * r1, z1)
			var p11 := Vector3(cos(a1) * r1, sin(a1) * r1, z1)
			# outward normal in the (z, r) plane: (dr, -dz) for a back-to-front profile
			var am := (a0 + a1) * 0.5
			var nrm := Vector3(cos(am), sin(am), 0.0) * (-(z1 - z0)) + Vector3(0, 0, r1 - r0)
			# smooth around the axis: each vertex gets its own radial direction
			var n0 := (Vector3(cos(a0), sin(a0), 0.0) * (-(z1 - z0)) + Vector3(0, 0, r1 - r0)).normalized()
			var n1 := (Vector3(cos(a1), sin(a1), 0.0) * (-(z1 - z0)) + Vector3(0, 0, r1 - r0)).normalized()
			_tri_n(st, p00, p10, p11, nrm, xf, n0, n0, n1)
			_tri_n(st, p00, p11, p01, nrm, xf, n0, n1, n1)
	if closed:
		for end in [0, profile.size() - 1]:
			var r: float = profile[end].x
			var z: float = profile[end].y
			if r <= 0.0001:
				continue
			var c := Vector3(0, 0, z)
			for s in seg:
				var a0 := TAU * s / seg
				var a1 := TAU * (s + 1) / seg
				var p0 := Vector3(cos(a0) * r, sin(a0) * r, z)
				var p1 := Vector3(cos(a1) * r, sin(a1) * r, z)
				# end caps face away from the rest of the profile
				var other: float = profile[1].y if end == 0 else profile[profile.size() - 2].y
				_tri_n(st, c, p0, p1, Vector3(0, 0, signf(z - other)), xf)


## Bevelled box (extrusion of a chamfered rectangle).
func bbox(center: Vector3, size: Vector3, m: Material, bevel := 0.004, rot := Vector3.ZERO) -> void:
	var hz := size.z * 0.5
	var hy := size.y * 0.5
	var b := minf(bevel, minf(hz, hy) * 0.45)
	var prof := PackedVector2Array([
		Vector2(-hz + b, -hy), Vector2(hz - b, -hy), Vector2(hz, -hy + b), Vector2(hz, hy - b),
		Vector2(hz - b, hy), Vector2(-hz + b, hy), Vector2(-hz, hy - b), Vector2(-hz, -hy + b)])
	extrude(prof, size.x, m, b, Transform3D(Basis.from_euler(rot), center))


func prim(mesh: PrimitiveMesh, xf: Transform3D, m: Material) -> void:
	_st(m).append_from(mesh, 0, xf)


func cyl_z(center: Vector3, r: float, length: float, m: Material, seg := SEG) -> void:
	lathe(PackedVector2Array([Vector2(r, center.z + length * 0.5), Vector2(r, center.z - length * 0.5)]), m, Transform3D(Basis(), Vector3(center.x, center.y, 0)), seg)


## Torus around the Z axis, built as a lathe of a circle (keeps one vertex format per surface).
func ring_z(center: Vector3, r_in: float, r_out: float, m: Material, seg := 24) -> void:
	var rr := (r_out - r_in) * 0.5
	var big := (r_out + r_in) * 0.5
	var prof := PackedVector2Array()
	for k in 9:
		var t := PI * 0.5 - TAU * k / 8.0
		prof.append(Vector2(big + cos(t) * rr, sin(t) * rr))
	lathe(prof, m, Transform3D(Basis(), center), seg, false)


## Separate mesh (for animated parts). Returns the MeshInstance3D.
static func part(parent: Node3D, mesh: Mesh, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func pv(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(p)
	return out
