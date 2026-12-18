class_name PhysicsProp
extends RigidBody3D
## Dynamic prop (crate, barrel, traffic cone, ball). Participants push it by
## walking into it and shots knock it around. Collision layer 3 ("props").

const LAYER := 4  # physics layer 3

var kind := "crate"


static func create(p_kind: String, color := Color.WHITE) -> PhysicsProp:
	var p := PhysicsProp.new()
	p.kind = p_kind
	p._build(color)
	return p


func _build(color: Color) -> void:
	collision_layer = LAYER
	collision_mask = 1 | 2 | LAYER
	can_sleep = true
	linear_damp = 0.15
	angular_damp = 0.6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.55
	pm.bounce = 0.1
	var mi := MeshInstance3D.new()
	var cs := CollisionShape3D.new()
	match kind:
		"barrel":
			mass = 12.0
			var sh := CylinderShape3D.new()
			sh.radius = 0.34
			sh.height = 0.95
			cs.shape = sh
		"cone":
			mass = 2.0
			var sh2 := CylinderShape3D.new()
			sh2.radius = 0.16
			sh2.height = 0.7
			cs.shape = sh2
		"ball":
			mass = 1.0
			pm.bounce = 0.6
			continuous_cd = true
			var sh3 := SphereShape3D.new()
			sh3.radius = 0.35
			cs.shape = sh3
		_:
			mass = 8.0
			var sh4 := BoxShape3D.new()
			sh4.size = Vector3(0.9, 0.9, 0.9)
			cs.shape = sh4
	mi.mesh = detailed_mesh(kind, color)
	physics_material_override = pm
	add_child(mi)
	add_child(cs)


static var _mesh_cache: Dictionary = {}


## One detailed mesh per kind and colour, built once and shared by every prop
## (all parts merged: 2–3 surfaces, so a prop costs only a few draw calls).
static func detailed_mesh(p_kind: String, color: Color) -> ArrayMesh:
	var key := "%s_%s" % [p_kind, color.to_html()]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var parts: Dictionary = {}   # Material -> SurfaceTool
	var mats := {}
	var add := func(mesh: PrimitiveMesh, xf: Transform3D, m: StandardMaterial3D) -> void:
		if not parts.has(m):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			parts[m] = st
		(parts[m] as SurfaceTool).append_from(mesh, 0, xf)
	var body := StandardMaterial3D.new()
	body.albedo_color = color
	body.roughness = 0.75
	var dark := StandardMaterial3D.new()
	dark.albedo_color = color.darkened(0.35)
	dark.roughness = 0.8
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.3, 0.31, 0.33)
	metal.metallic = 0.8
	metal.roughness = 0.4
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.95, 0.92)
	white.roughness = 0.6
	match p_kind:
		"barrel":
			body.metallic = 0.35
			body.roughness = 0.55
			add.call(_cyl(0.34, 0.34, 0.95, 18), Transform3D.IDENTITY, body)
			for y: float in [-0.46, -0.16, 0.16, 0.46]:
				add.call(_torus(0.325, 0.36, 18), Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), dark)
			add.call(_cyl(0.343, 0.343, 0.18, 18), Transform3D(Basis.IDENTITY, Vector3(0, -0.02, 0)), white)
			add.call(_cyl(0.05, 0.05, 0.03, 8), Transform3D(Basis.IDENTITY, Vector3(0.15, 0.485, 0.05)), metal)
			add.call(_cyl(0.03, 0.03, 0.025, 8), Transform3D(Basis.IDENTITY, Vector3(-0.15, 0.485, -0.05)), metal)
		"cone":
			add.call(_cyl(0.035, 0.2, 0.62, 16), Transform3D(Basis.IDENTITY, Vector3(0, 0.03, 0)), body)
			add.call(_cyl(0.105, 0.14, 0.12, 16), Transform3D(Basis.IDENTITY, Vector3(0, 0.08, 0)), white)
			add.call(_cyl(0.075, 0.095, 0.07, 16), Transform3D(Basis.IDENTITY, Vector3(0, 0.22, 0)), white)
			add.call(_box(Vector3(0.48, 0.05, 0.48)), Transform3D(Basis.IDENTITY, Vector3(0, -0.325, 0)), body)
			add.call(_box(Vector3(0.5, 0.02, 0.5)), Transform3D(Basis.IDENTITY, Vector3(0, -0.345, 0)), dark)
		"ball":
			body.roughness = 0.4
			var sm := SphereMesh.new()
			sm.radius = 0.35
			sm.height = 0.7
			sm.radial_segments = 20
			sm.rings = 10
			add.call(sm, Transform3D.IDENTITY, body)
			for a in 3:
				var b := Basis.from_euler(Vector3(0, a * PI / 3.0, PI * 0.5))
				add.call(_torus(0.345, 0.358, 24), Transform3D(b, Vector3.ZERO), dark)
		_:
			# wooden crate: body, 12 edge battens, braces, grooves, nails
			body.albedo_color = color
			var s := 0.9
			var h := s * 0.5
			var t := 0.075
			add.call(_box(Vector3(s - 0.02, s - 0.02, s - 0.02)), Transform3D.IDENTITY, body)
			for a: float in [-1.0, 1.0]:
				for d: float in [-1.0, 1.0]:
					add.call(_box(Vector3(s + 0.02, t, t)), Transform3D(Basis.IDENTITY, Vector3(0, a * (h - t * 0.4), d * (h - t * 0.4))), dark)
					add.call(_box(Vector3(t, t, s)), Transform3D(Basis.IDENTITY, Vector3(a * (h - t * 0.4), d * (h - t * 0.4), 0)), dark)
					add.call(_box(Vector3(t, s, t)), Transform3D(Basis.IDENTITY, Vector3(a * (h - t * 0.4), 0, d * (h - t * 0.4))), dark)
			for side in 4:
				var nb := Basis.from_euler(Vector3(0, side * PI * 0.5, 0))
				var brace := nb * Basis.from_euler(Vector3(0, 0, PI * 0.25 * (1.0 if side % 2 == 0 else -1.0)))
				add.call(_box(Vector3(s * 1.2, t * 0.8, 0.02)), Transform3D(brace, nb * Vector3(0, 0, h + 0.005)), dark)
				for nx: float in [-1.0, 1.0]:
					for ny: float in [-1.0, 1.0]:
						add.call(_box(Vector3(0.022, 0.022, 0.01)), Transform3D(nb, nb * Vector3(nx * (h - t * 0.45), ny * (h - t * 0.45), h + 0.03)), metal)
	var mesh := ArrayMesh.new()
	for m in parts.keys():
		(parts[m] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	_mesh_cache[key] = mesh
	return mesh


static func _cyl(top: float, bottom: float, h: float, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _torus(inner: float, outer: float, rings: int) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = rings
	t.ring_segments = 6
	return t


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _band(y: float, r: float, c: Color) -> void:
	var t := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r - 0.02
	tm.outer_radius = r + 0.015
	tm.rings = 12
	tm.ring_segments = 4
	t.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	t.material_override = m
	t.position.y = y
	add_child(t)


## Shots knock props around.
func hit(at: Vector3, dir: Vector3, force: float) -> void:
	apply_impulse(dir.normalized() * force, at - global_position)


func _physics_process(_delta: float) -> void:
	# Safety: a prop that leaves the world is removed.
	if global_position.y < -20.0:
		queue_free()
