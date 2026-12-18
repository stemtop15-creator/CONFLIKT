class_name MapBase
extends Node3D
## Base class for every arena map.
## Maps are built procedurally from primitives. For performance all static
## geometry is merged per material into a handful of meshes (few draw calls),
## while collisions are added to one shared StaticBody3D.
## A navigation mesh for the bots is baked at load time from the colliders.
## Derived maps override build() and describe spawns, zones and objectives.

signal map_ready

const GROUND_Y := 0.0

var map_title := "MAP"
var bounds := Rect2(-60, -60, 120, 120)
var nav_region: NavigationRegion3D
var static_body: StaticBody3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var _cloud_mats: Array = []
## Active weather: "clear", "rain", "fog". Set by apply_conditions().
var weather := "clear"
var time_of_day := "default"
var _lightning_timer := 12.0

# Gameplay markers (filled by build()).
var spawns: Array = [[], []]          # team -> Array[Vector3]
var spawn_yaw: Array = [0.0, PI]      # team -> facing yaw
var zone_points: Array = []           # [{id, pos}]
var core_points: Array = []           # Array[Vector3]
var relay_point := Vector3.ZERO
var uplink_point := Vector3.ZERO
var roam_points: Array = []           # Array[Vector3]
var flag_points: Array = []           # team -> Vector3 (Capture the Flag bases; auto if empty)
var hill_points: Array = []           # King of the Hill positions (auto if empty)

var _batches: Dictionary = {}         # Material -> SurfaceTool
var _no_shadow: Dictionary = {}       # Material -> true
var _mat_cache: Dictionary = {}
var _box_cache: Dictionary = {}
var _built := false
## The main menu reuses the map builder for its 3D background without navigation.
var bake_nav := true
## Ambient particles for this map: "dust", "sand", "leaves", "embers".
var ambient_kind := "dust"
## Sound: footstep ground type ("concrete", "sand", "grass", "metal"), what raised
## platforms sound like, and the looping ambience track (assets/audio/<id>.ogg).
var surface := "concrete"
var raised_surface := "concrete"
var ambience := "amb_city"
var _props: Array = []          # [kind, pos, color]
var _solid_rects: Array = []    # xz footprints of colliders (for scattering)
var _scatter: Array = []        # pending grass/pebble scatter requests


func _ready() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Navigation"
	add_child(nav_region)
	static_body = StaticBody3D.new()
	static_body.name = "StaticWorld"
	static_body.collision_layer = 1
	static_body.collision_mask = 0
	nav_region.add_child(static_body)
	build()
	_build_scatter()
	_finalize_meshes()
	if bake_nav:
		_add_bounds()
		_bake_navigation()
	Settings.register_world(env, sun)
	_spawn_props()
	_built = true
	map_ready.emit()


## Override in derived maps.
func build() -> void:
	pass


func is_built() -> bool:
	return _built


# ================================================================= environment
func setup_environment(o: Dictionary) -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	sky_mat = psm
	psm.sky_top_color = o.get("sky_top", Color(0.25, 0.45, 0.8))
	psm.sky_horizon_color = o.get("sky_horizon", Color(0.7, 0.8, 0.9))
	psm.ground_horizon_color = o.get("sky_horizon", Color(0.7, 0.8, 0.9))
	psm.ground_bottom_color = o.get("ground_bottom", Color(0.25, 0.25, 0.25))
	psm.sky_curve = o.get("sky_curve", 0.12)
	psm.sun_angle_max = 30.0
	psm.sky_energy_multiplier = o.get("sky_energy", 1.0)
	psm.sky_cover = _cloud_texture()
	psm.sky_cover_modulate = o.get("cloud_color", Color(1, 1, 1, 0.85))
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = o.get("ambient", 0.9)
	env.ambient_light_color = o.get("ambient_color", Color(0.85, 0.82, 0.78))
	env.ambient_light_sky_contribution = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = o.get("exposure", 1.0)
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = o.get("glow", 0.6)
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_light_color = o.get("fog_color", Color(0.7, 0.75, 0.85))
	env.fog_density = float(o.get("fog_density", 0.004)) * 0.45
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.4
	env.adjustment_enabled = true
	env.adjustment_saturation = o.get("saturation", 1.1)
	env.adjustment_contrast = o.get("contrast", 1.05)
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = o.get("sun_rot", Vector3(-50, 35, 0))
	sun.light_color = o.get("sun_color", Color(1, 0.96, 0.88))
	sun.light_energy = o.get("sun_energy", 1.2)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_blend_splits = true
	add_child(sun)


# ================================================================= materials
func mat(c: Color, rough := 0.85, metal := 0.0, emission := 0.0, textured := false) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f_%.2f_%s" % [c.to_html(), rough, metal, emission, textured]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	if textured:
		m.albedo_texture = _noise_texture()
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.08, 0.08, 0.08)
	_mat_cache[key] = m
	return m


func glass_mat(c: Color, emission := 0.0) -> StandardMaterial3D:
	var m := mat(c, 0.15, 0.4, emission)
	_no_shadow[m] = true
	return m


func emissive(c: Color, energy := 2.0) -> StandardMaterial3D:
	var m := mat(c, 0.5, 0.0, energy)
	_no_shadow[m] = true
	return m


var _noise_tex: NoiseTexture2D = null
func _noise_texture() -> NoiseTexture2D:
	if _noise_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.02
		n.fractal_octaves = 4
		_noise_tex = NoiseTexture2D.new()
		_noise_tex.width = 256
		_noise_tex.height = 256
		_noise_tex.seamless = true
		_noise_tex.noise = n
		var g := Gradient.new()
		g.set_color(0, Color(0.82, 0.82, 0.82))
		g.set_color(1, Color(1.08, 1.08, 1.08))
		_noise_tex.color_ramp = g
	return _noise_tex


# ================================================================= batching
func _st(m: Material) -> SurfaceTool:
	if not _batches.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batches[m] = st
	return _batches[m]


func add_mesh(mesh: Mesh, xform: Transform3D, m: Material) -> void:
	_st(m).append_from(mesh, 0, xform)


func _finalize_meshes() -> void:
	var geo := Node3D.new()
	geo.name = "Geometry"
	add_child(geo)
	for m in _batches.keys():
		var st: SurfaceTool = _batches[m]
		var mesh := st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		if _no_shadow.has(m):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geo.add_child(mi)
	_batches.clear()


func _xf(pos: Vector3, rot_y := 0.0, rot_x := 0.0, rot_z := 0.0) -> Transform3D:
	var b := Basis.from_euler(Vector3(rot_x, rot_y, rot_z))
	return Transform3D(b, pos)


func _box_mesh(size: Vector3) -> BoxMesh:
	var key := size
	if _box_cache.has(key):
		return _box_cache[key]
	var bm := BoxMesh.new()
	bm.size = size
	_box_cache[key] = bm
	return bm


# ================================================================= primitives
## Visible box with collision. pos = centre of the box.
func box(pos: Vector3, size: Vector3, m: Material, rot_y := 0.0, collide := true, rot_x := 0.0) -> void:
	var xf := _xf(pos, rot_y, rot_x)
	add_mesh(_box_mesh(size), xf, m)
	if collide:
		collider_box(xf, size)


## Box resting on the ground (pos.y = bottom).
func block(pos: Vector3, size: Vector3, m: Material, rot_y := 0.0, collide := true) -> void:
	box(pos + Vector3(0, size.y * 0.5, 0), size, m, rot_y, collide)


func deco(pos: Vector3, size: Vector3, m: Material, rot_y := 0.0, rot_x := 0.0, rot_z := 0.0) -> void:
	add_mesh(_box_mesh(size), _xf(pos, rot_y, rot_x, rot_z), m)


func collider_box(xf: Transform3D, size: Vector3) -> void:
	var aabb := xf * AABB(-size * 0.5, size)
	if aabb.end.y > 0.05 and aabb.size.x < 200.0:
		_solid_rects.append(Rect2(aabb.position.x, aabb.position.z, aabb.size.x, aabb.size.z).grow(0.3))
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = xf
	static_body.add_child(cs)


func cylinder(pos: Vector3, radius: float, height: float, m: Material, collide := true, segments := 10, top_radius := -1.0) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	add_mesh(cm, _xf(pos + Vector3(0, height * 0.5, 0)), m)
	if collide:
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = maxf(radius, cm.top_radius)
		shape.height = height
		cs.shape = shape
		cs.position = pos + Vector3(0, height * 0.5, 0)
		static_body.add_child(cs)


func cone(pos: Vector3, radius: float, height: float, m: Material, segments := 7) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = 0.0
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	add_mesh(cm, _xf(pos + Vector3(0, height * 0.5, 0)), m)


func blob(pos: Vector3, scale_v: Vector3, m: Material, segments := 7, rot_y := 0.0) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = segments
	sm.rings = maxi(3, segments / 2)
	var b := Basis.from_euler(Vector3(0, rot_y, 0)).scaled(scale_v)
	add_mesh(sm, Transform3D(b, pos), m)


func torus(pos: Vector3, inner: float, outer: float, m: Material, rot_x := 0.0, rings := 12) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = rings
	tm.ring_segments = 6
	add_mesh(tm, _xf(pos, 0.0, rot_x), m)


## Sloped walkable ramp. pos = centre at ground, length along local -Z rising.
func ramp(pos: Vector3, width: float, length: float, height: float, m: Material, rot_y := 0.0) -> void:
	var angle := atan2(height, length)
	var slope_len := sqrt(length * length + height * height)
	var thickness := 0.3
	var basis := Basis.from_euler(Vector3(0, rot_y, 0)) * Basis.from_euler(Vector3(angle, 0, 0))
	var centre := pos + Vector3(0, height * 0.5 - thickness * 0.5 * cos(angle), 0)
	var xf := Transform3D(basis, centre)
	var size := Vector3(width, thickness, slope_len)
	add_mesh(_box_mesh(size), xf, m)
	collider_box(xf, size)


# ================================================================= props
func building(pos: Vector3, size: Vector3, wall: Material, window: Material, opts := {}) -> void:
	var rot: float = opts.get("rot", 0.0)
	block(pos, size, wall, rot)
	var floor_h: float = opts.get("floor_h", 3.2)
	var spacing: float = opts.get("spacing", 2.6)
	var win_w: float = opts.get("win_w", 1.3)
	var win_h: float = opts.get("win_h", 1.5)
	var start_floor: int = opts.get("start_floor", 0)
	var b := Basis.from_euler(Vector3(0, rot, 0))
	var floors := int((size.y - 0.8) / floor_h)
	# Windows on the four facades
	for face in 4:
		var along: float = size.x if face % 2 == 0 else size.z
		var depth: float = size.z if face % 2 == 0 else size.x
		var normal := Vector3(0, 0, 1) if face == 0 else (Vector3(1, 0, 0) if face == 1 else (Vector3(0, 0, -1) if face == 2 else Vector3(-1, 0, 0)))
		var tangent := Vector3(normal.z, 0, -normal.x)
		var cols := int((along - 1.0) / spacing)
		if cols <= 0:
			continue
		var x0 := -(cols - 1) * spacing * 0.5
		for f in range(start_floor, floors):
			var y := f * floor_h + floor_h * 0.55
			for c in cols:
				var local := normal * (depth * 0.5 + 0.03) + tangent * (x0 + c * spacing) + Vector3(0, y, 0)
				var wp := pos + b * local
				add_mesh(_box_mesh(Vector3(win_w, win_h, 0.08)), Transform3D(b * Basis.looking_at(-normal, Vector3.UP), wp), window)
	# Roof parapet and details
	var trim: Material = opts.get("trim", wall)
	var top := pos.y + size.y
	deco(pos + b * Vector3(0, size.y + 0.3, size.z * 0.5 - 0.15), Vector3(size.x, 0.6, 0.3), trim, rot)
	deco(pos + b * Vector3(0, size.y + 0.3, -size.z * 0.5 + 0.15), Vector3(size.x, 0.6, 0.3), trim, rot)
	deco(pos + b * Vector3(size.x * 0.5 - 0.15, size.y + 0.3, 0), Vector3(0.3, 0.6, size.z), trim, rot)
	deco(pos + b * Vector3(-size.x * 0.5 + 0.15, size.y + 0.3, 0), Vector3(0.3, 0.6, size.z), trim, rot)
	if opts.get("dress", true):
		MapDetail.dress_building(self, pos, size, wall, rot, opts)
	if opts.get("roof_units", true) and size.x > 6.0 and size.z > 6.0:
		var unit_m := mat(Color(0.55, 0.57, 0.6), 0.6, 0.3)
		deco(Vector3(pos.x, top + 0.6, pos.z) + b * Vector3(size.x * 0.2, 0, size.z * 0.15), Vector3(2.0, 1.2, 1.6), unit_m, rot)
		deco(Vector3(pos.x, top + 0.45, pos.z) + b * Vector3(-size.x * 0.22, 0, -size.z * 0.18), Vector3(1.4, 0.9, 1.4), unit_m, rot)


## Building you can walk into: four walls with door openings and a roof.
## doors: Array of {side: 0..3 (0=+Z,1=+X,2=-Z,3=-X), offset, width}
func hollow_building(pos: Vector3, size: Vector3, wall: Material, roof: Material, doors: Array, door_h := 3.4) -> void:
	var t := 0.4
	for side in 4:
		var along: float = size.x if side % 2 == 0 else size.z
		var gaps: Array = []
		for d in doors:
			if int(d.side) == side:
				gaps.append(Vector2(float(d.offset) - float(d.width) * 0.5, float(d.offset) + float(d.width) * 0.5))
		gaps.sort_custom(func(a, b): return a.x < b.x)
		var segs: Array = []
		var cur := -along * 0.5
		for g in gaps:
			if g.x > cur:
				segs.append(Vector2(cur, g.x))
			cur = g.y
		if cur < along * 0.5:
			segs.append(Vector2(cur, along * 0.5))
		for s in segs:
			var len_s: float = s.y - s.x
			if len_s < 0.05:
				continue
			var mid: float = (s.x + s.y) * 0.5
			var p := _wall_point(pos, size, side, mid, t)
			var sz := Vector3(len_s, size.y, t) if side % 2 == 0 else Vector3(t, size.y, len_s)
			block(p, sz, wall)
		# Lintels above doors
		for g in gaps:
			var mid2: float = (g.x + g.y) * 0.5
			var w2: float = g.y - g.x
			var p2 := _wall_point(pos, size, side, mid2, t) + Vector3(0, door_h, 0)
			var sz2 := Vector3(w2, size.y - door_h, t) if side % 2 == 0 else Vector3(t, size.y - door_h, w2)
			if sz2.y > 0.05:
				block(p2, sz2, wall)
	# Roof slab
	box(pos + Vector3(0, size.y + 0.2, 0), Vector3(size.x + 0.6, 0.4, size.z + 0.6), roof)


func _wall_point(pos: Vector3, size: Vector3, side: int, along: float, t: float) -> Vector3:
	match side:
		0: return pos + Vector3(along, 0, size.z * 0.5 - t * 0.5)
		1: return pos + Vector3(size.x * 0.5 - t * 0.5, 0, along)
		2: return pos + Vector3(along, 0, -size.z * 0.5 + t * 0.5)
	return pos + Vector3(-size.x * 0.5 + t * 0.5, 0, along)


func container(pos: Vector3, rot_y: float, c: Color, stack := 1) -> void:
	# shared materials keep the number of draw calls low (one batch per material)
	var body := mat(c, 0.6, 0.35, 0.0, true)
	var rib := body
	var frame := mat(Color(0.16, 0.17, 0.19), 0.55, 0.5)
	var steel := mat(Color(0.2, 0.21, 0.23), 0.5, 0.7)
	var grime := mat(Color(0.24, 0.2, 0.16), 0.95, 0.1, 0.0, true)
	var plate := mat(Color(0.9, 0.9, 0.86), 0.7)
	var ink := mat(Color(0.12, 0.12, 0.13), 0.8)
	var b := Basis.from_euler(Vector3(0, rot_y, 0))
	var L := 6.1
	var H := 2.6
	var W := 2.44
	for level in stack:
		var base := pos + Vector3(0, level * H, 0)
		block(base, Vector3(L, H, W), body, rot_y)
		var P := func(local: Vector3, size: Vector3, m: Material, rx := 0.0, rz := 0.0) -> void:
			deco(base + b * local, size, m, rot_y, rx, rz)
		# frame: corner posts, top/bottom rails, corner castings
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				P.call(Vector3(sx * (L * 0.5 - 0.08), H * 0.5, sz * (W * 0.5 - 0.06)), Vector3(0.17, H, 0.15), frame)
				for yy: float in [0.08, H - 0.08]:
					P.call(Vector3(sx * (L * 0.5 - 0.09), yy, sz * (W * 0.5 - 0.06)), Vector3(0.22, 0.17, 0.2), steel)
			for yy: float in [0.08, H - 0.07]:
				P.call(Vector3(0, yy, sx * (W * 0.5 + 0.005)), Vector3(L - 0.1, 0.15, 0.1), frame)
				P.call(Vector3(sx * (L * 0.5 - 0.02), yy, 0), Vector3(0.1, 0.15, W - 0.1), frame)
		# corrugated long walls
		var ribs := 17
		for i in ribs:
			var x := -L * 0.5 + 0.35 + i * (L - 0.7) / (ribs - 1)
			for sz: float in [-1.0, 1.0]:
				P.call(Vector3(x, H * 0.5, sz * (W * 0.5 + 0.03)), Vector3(0.16, H - 0.36, 0.06), rib)
		# roof ridges
		for i in 9:
			P.call(Vector3(-L * 0.5 + 0.5 + i * (L - 1.0) / 8.0, H + 0.015, 0), Vector3(0.26, 0.04, W - 0.2), rib)
		# door end (+X): two leaves, locking rods, handles, hinges
		for sz: float in [-1.0, 1.0]:
			P.call(Vector3(L * 0.5 + 0.02, H * 0.5, sz * 0.58), Vector3(0.04, H - 0.32, 1.12), rib)
			for rz: float in [0.28, 0.86]:
				P.call(Vector3(L * 0.5 + 0.07, H * 0.5, sz * rz), Vector3(0.05, H - 0.4, 0.05), steel)
				P.call(Vector3(L * 0.5 + 0.08, 1.05, sz * rz + sz * 0.08), Vector3(0.05, 0.05, 0.2), steel)
				P.call(Vector3(L * 0.5 + 0.07, 0.3, sz * rz), Vector3(0.08, 0.1, 0.1), steel)
				P.call(Vector3(L * 0.5 + 0.07, H - 0.3, sz * rz), Vector3(0.08, 0.1, 0.1), steel)
			for hy: float in [0.45, 1.3, 2.15]:
				P.call(Vector3(L * 0.5 + 0.05, hy, sz * (W * 0.5 - 0.16)), Vector3(0.07, 0.14, 0.1), steel)
		# back end (-X): vertical ribs
		for i in 6:
			P.call(Vector3(-L * 0.5 - 0.03, H * 0.5, -W * 0.5 + 0.3 + i * (W - 0.6) / 5.0), Vector3(0.06, H - 0.36, 0.14), rib)
		# dirt along the bottom, ID plate with "text"
		P.call(Vector3(0, 0.2, 0), Vector3(L + 0.02, 0.4, W + 0.08), grime)
		for sz: float in [-1.0, 1.0]:
			P.call(Vector3(L * 0.5 - 0.9, H - 0.42, sz * (W * 0.5 + 0.065)), Vector3(1.1, 0.32, 0.01), plate)
			for li in 3:
				P.call(Vector3(L * 0.5 - 0.95 + li * 0.05, H - 0.36 - li * 0.07, sz * (W * 0.5 + 0.072)), Vector3(0.8 - li * 0.2, 0.035, 0.01), ink)


func crate(pos: Vector3, s: float, rot_y := 0.0) -> void:
	var wood := mat(Color(0.62, 0.45, 0.26), 0.9, 0.0, 0.0, true)
	var batten := mat(Color(0.48, 0.33, 0.18), 0.9, 0.0, 0.0, true)
	var groove := mat(Color(0.3, 0.2, 0.11), 0.95)
	var nail := mat(Color(0.35, 0.36, 0.38), 0.4, 0.8)
	block(pos, Vector3(s, s, s), wood, rot_y)
	var b := Basis.from_euler(Vector3(0, rot_y, 0))
	var t := s * 0.085
	var h := s * 0.5
	var c := pos + Vector3(0, h, 0)
	# 12 edge battens
	for a: float in [-1.0, 1.0]:
		for d: float in [-1.0, 1.0]:
			deco(c + b * Vector3(0, a * (h - t * 0.4), d * (h + t * 0.3)), Vector3(s + t * 0.6, t, t), batten, rot_y)
			deco(c + b * Vector3(a * (h + t * 0.3), d * (h - t * 0.4), 0), Vector3(t, t, s), batten, rot_y)
			deco(c + b * Vector3(a * (h + t * 0.3), 0, d * (h + t * 0.3)), Vector3(t, s, t), batten, rot_y)
	# diagonal braces and plank grooves on the four sides
	for side in 4:
		var yaw := rot_y + side * PI * 0.5
		var nb := Basis.from_euler(Vector3(0, yaw, 0))
		deco(c + nb * Vector3(0, 0, h + t * 0.3), Vector3(s * 1.25, t * 0.9, t * 0.8), batten, yaw, 0.0, PI * 0.25 * (1.0 if side % 2 == 0 else -1.0))
		for g in 2:
			deco(c + nb * Vector3(0, (g - 0.5) * s * 0.33, h + 0.005), Vector3(s - t * 2.0, 0.012, 0.01), groove, yaw)
		for nx: float in [-1.0, 1.0]:
			for ny: float in [-1.0, 1.0]:
				deco(c + nb * Vector3(nx * (h - t * 0.5), ny * (h - t * 0.5), h + t * 0.8), Vector3(0.025, 0.025, 0.01), nail, yaw)
	# lid planks
	for i in 3:
		deco(c + b * Vector3(0, h + 0.006, (i - 1) * s * 0.32), Vector3(s - t * 2.0, 0.01, 0.012), groove, rot_y)


func tree(pos: Vector3, h := 5.0, kind := 0) -> void:
	var trunk := mat(Color(0.42, 0.3, 0.2), 0.95, 0.0, 0.0, true)
	cylinder(pos, 0.24, h * 0.45, trunk, true, 9, 0.15)
	# root flare and two branches
	for i in 4:
		var a := i * TAU / 4.0 + pos.x
		deco(pos + Vector3(cos(a) * 0.22, 0.1, sin(a) * 0.22), Vector3(0.12, 0.2, 0.3), trunk, -a, 0.6)
	var leaf_colors := [Color(0.3, 0.55, 0.22), Color(0.36, 0.62, 0.26), Color(0.24, 0.46, 0.2)]
	var ci := int(absf(pos.x * 3.0 + pos.z)) % 3
	var leaves := mat(leaf_colors[ci], 0.9, 0.0, 0.0, true)
	var leaves2 := mat(leaf_colors[(ci + 1) % 3], 0.9, 0.0, 0.0, true)
	if kind == 0:
		deco(pos + Vector3(0.35, h * 0.5, 0.1), Vector3(0.1, 0.9, 0.1), trunk, 0.4, 0.0, -0.7)
		deco(pos + Vector3(-0.3, h * 0.55, -0.1), Vector3(0.09, 0.8, 0.09), trunk, -0.6, 0.0, 0.7)
		blob(pos + Vector3(0, h * 0.62, 0), Vector3(h * 0.3, h * 0.27, h * 0.3), leaves, 9)
		blob(pos + Vector3(h * 0.14, h * 0.8, -h * 0.05), Vector3(h * 0.21, h * 0.19, h * 0.21), leaves2, 8)
		blob(pos + Vector3(-h * 0.16, h * 0.7, h * 0.1), Vector3(h * 0.19, h * 0.17, h * 0.19), leaves2, 8)
		blob(pos + Vector3(h * 0.05, h * 0.52, h * 0.18), Vector3(h * 0.17, h * 0.14, h * 0.17), leaves, 7)
	else:
		cone(pos + Vector3(0, h * 0.25, 0), h * 0.32, h * 0.42, leaves, 9)
		cone(pos + Vector3(0, h * 0.45, 0), h * 0.26, h * 0.38, leaves2, 9)
		cone(pos + Vector3(0, h * 0.65, 0), h * 0.18, h * 0.35, leaves, 9)


func palm(pos: Vector3, h := 6.0) -> void:
	var trunk := mat(Color(0.55, 0.42, 0.28), 0.95)
	var leaves := mat(Color(0.32, 0.55, 0.2), 0.85)
	var segs := 5
	var lean := Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
	for i in segs:
		var p := pos + lean * (float(i) / segs) * 1.2 + Vector3(0, i * h / segs, 0)
		cylinder(p, 0.2 - i * 0.015, h / segs + 0.05, trunk, i == 0, 6, 0.18 - i * 0.015)
	var top := pos + lean * 1.2 + Vector3(0, h, 0)
	for i in 7:
		var a := i * TAU / 7.0
		var dirv := Vector3(cos(a), 0, sin(a))
		deco(top + dirv * 1.2 + Vector3(0, -0.3, 0), Vector3(0.5, 0.06, 2.6), leaves, -a + PI * 0.5, 0.35)
	blob(top, Vector3(0.35, 0.3, 0.35), mat(Color(0.45, 0.32, 0.2)), 5)


func rock(pos: Vector3, s: float, c := Color(0.55, 0.52, 0.48)) -> void:
	var m := mat(c, 0.95)
	var sv := Vector3(s * randf_range(0.9, 1.3), s * randf_range(0.6, 0.9), s * randf_range(0.9, 1.2))
	blob(pos + Vector3(0, sv.y * 0.5, 0), sv, m, 6, randf() * TAU)
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = minf(sv.x, sv.z) * 0.9
	cs.shape = shape
	cs.position = pos + Vector3(0, sv.y * 0.3, 0)
	static_body.add_child(cs)


func fence(a: Vector3, b: Vector3, m: Material, h := 2.2, solid := true) -> void:
	var d := b - a
	var length := d.length()
	var yaw := atan2(d.x, d.z)
	var mid := (a + b) * 0.5
	var posts := int(length / 3.0) + 1
	var post_m := mat(Color(0.35, 0.36, 0.38), 0.45, 0.65)
	var foot := mat(Color(0.5, 0.5, 0.48), 0.95, 0.0, 0.0, true)
	for i in posts + 1:
		var p := a + d * (float(i) / posts)
		cylinder(p, 0.06, h + 0.1, post_m, false, 8)
		cylinder(p + Vector3(0, h + 0.1, 0), 0.075, 0.05, post_m, false, 8)
		deco(p + Vector3(0, 0.06, 0), Vector3(0.3, 0.12, 0.5), foot, yaw)
		if i < posts and h > 1.5:
			# diagonal brace in every other panel
			if i % 2 == 0:
				var q := a + d * ((i + 0.5) / posts)
				deco(q + Vector3(0, h * 0.5, 0), Vector3(0.035, 0.035, sqrt(pow(length / posts, 2) + h * h) * 0.92), post_m, yaw, atan2(h, length / posts))
	deco(mid + Vector3(0, h - 0.05, 0), Vector3(0.07, 0.07, length), post_m, yaw)
	deco(mid + Vector3(0, 0.12, 0), Vector3(0.05, 0.05, length), post_m, yaw)
	deco(mid + Vector3(0, h * 0.5, 0), Vector3(0.04, h * 0.88, length), m, yaw)
	if solid:
		collider_box(_xf(mid + Vector3(0, h * 0.5, 0), yaw), Vector3(0.3, h, length))


var lamp_positions: Array = []


func lamp_post(pos: Vector3, light := false, c := Color(1.0, 0.85, 0.6)) -> void:
	lamp_positions.append(pos)
	var pole := mat(Color(0.25, 0.27, 0.3), 0.45, 0.7)
	var base_m := mat(Color(0.2, 0.21, 0.23), 0.6, 0.6)
	var concrete := mat(Color(0.55, 0.55, 0.53), 0.95, 0.0, 0.0, true)
	cylinder(pos, 0.32, 0.18, concrete, false, 12)
	cylinder(pos + Vector3(0, 0.18, 0), 0.17, 0.5, base_m, true, 12, 0.13)
	torus(pos + Vector3(0, 0.68, 0), 0.1, 0.15, base_m, 0.0, 12)
	cylinder(pos + Vector3(0, 0.68, 0), 0.105, 4.9, pole, true, 10, 0.07)
	torus(pos + Vector3(0, 3.2, 0), 0.07, 0.11, base_m, 0.0, 10)
	# service box and a small sign
	deco(pos + Vector3(0, 1.3, 0.13), Vector3(0.16, 0.32, 0.08), base_m)
	deco(pos + Vector3(0, 1.3, 0.175), Vector3(0.08, 0.03, 0.01), mat(Color(0.9, 0.75, 0.1), 0.6))
	# curved arm (3 segments) and a lamp head
	deco(pos + Vector3(0.1, 5.5, 0), Vector3(0.3, 0.08, 0.08), pole, 0.0, 0.0, 0.35)
	deco(pos + Vector3(0.5, 5.62, 0), Vector3(0.6, 0.08, 0.08), pole, 0.0, 0.0, 0.1)
	deco(pos + Vector3(0.95, 5.6, 0), Vector3(0.4, 0.08, 0.08), pole, 0.0, 0.0, -0.15)
	deco(pos + Vector3(1.15, 5.5, 0), Vector3(0.7, 0.16, 0.38), base_m)
	deco(pos + Vector3(1.15, 5.6, 0), Vector3(0.5, 0.06, 0.3), pole)
	deco(pos + Vector3(1.15, 5.41, 0), Vector3(0.6, 0.04, 0.3), emissive(c, 4.0))
	if light:
		var ol := OmniLight3D.new()
		ol.light_color = c
		ol.light_energy = 2.2
		ol.omni_range = 11.0
		ol.shadow_enabled = false
		ol.position = pos + Vector3(1.15, 5.0, 0)
		add_child(ol)


func car(pos: Vector3, rot_y: float, c: Color) -> void:
	var body := mat(c, 0.3, 0.55)
	var glass := glass_mat(Color(0.12, 0.16, 0.22))
	var tyre := mat(Color(0.07, 0.07, 0.08), 0.9)
	var trim := mat(Color(0.1, 0.1, 0.11), 0.6, 0.2)
	var chrome := mat(Color(0.75, 0.77, 0.8), 0.2, 1.0)
	var plate := mat(Color(0.92, 0.92, 0.88), 0.6)
	var b := Basis.from_euler(Vector3(0, rot_y, 0))
	var P := func(local: Vector3, size: Vector3, m: Material, rx := 0.0, rz := 0.0) -> void:
		deco(pos + b * local, size, m, rot_y, rx, rz)
	# collision body
	collider_box(_xf(pos + b * Vector3(0, 0.75, 0), rot_y), Vector3(1.9, 1.1, 4.3))
	# lower body, hood and trunk
	P.call(Vector3(0, 0.62, 0), Vector3(1.9, 0.5, 4.3), body)
	P.call(Vector3(0, 0.92, -1.5), Vector3(1.84, 0.12, 1.3), body, -0.06)
	P.call(Vector3(0, 0.92, 1.65), Vector3(1.84, 0.12, 1.0), body, 0.05)
	P.call(Vector3(0, 0.9, 0.25), Vector3(1.88, 0.1, 1.9), body)
	# cabin: roof, slanted windscreens, side glass and pillars
	P.call(Vector3(0, 1.62, 0.31), Vector3(1.6, 0.07, 1.52), body)
	P.call(Vector3(0, 1.285, -0.75), Vector3(1.62, 0.05, 0.88), glass, -0.81)
	P.call(Vector3(0, 1.29, 1.31), Vector3(1.62, 0.05, 0.8), glass, 0.91)
	for sx: float in [-1.0, 1.0]:
		P.call(Vector3(sx * 0.8, 1.27, 0.31), Vector3(0.04, 0.6, 1.5), glass)
		P.call(Vector3(sx * 0.81, 1.27, 0.3), Vector3(0.06, 0.62, 0.08), body)
		P.call(Vector3(sx * 0.8, 1.29, -0.75), Vector3(0.07, 0.07, 0.88), body, -0.81)
		P.call(Vector3(sx * 0.8, 1.29, 1.31), Vector3(0.07, 0.07, 0.8), body, 0.91)
		# wheel arches, door seams, handles, mirrors, side skirt
		for wz: float in [-1.35, 1.35]:
			P.call(Vector3(sx * 0.955, 0.62, wz), Vector3(0.02, 0.32, 0.98), trim)
		P.call(Vector3(sx * 0.952, 0.75, -0.1), Vector3(0.012, 0.52, 0.02), trim)
		P.call(Vector3(sx * 0.952, 0.75, 0.75), Vector3(0.012, 0.52, 0.02), trim)
		P.call(Vector3(sx * 0.965, 0.95, -0.2), Vector3(0.03, 0.04, 0.16), chrome)
		P.call(Vector3(sx * 0.965, 0.95, 0.65), Vector3(0.03, 0.04, 0.16), chrome)
		P.call(Vector3(sx * 1.02, 1.12, -0.55), Vector3(0.16, 0.12, 0.08), body)
		P.call(Vector3(sx * 0.955, 0.42, 0.0), Vector3(0.03, 0.08, 1.6), trim)
	# bumpers, grille, plates, lights
	P.call(Vector3(0, 0.46, -2.18), Vector3(1.96, 0.2, 0.16), trim)
	P.call(Vector3(0, 0.46, 2.18), Vector3(1.96, 0.2, 0.16), trim)
	P.call(Vector3(0, 0.74, -2.155), Vector3(0.9, 0.18, 0.02), trim)
	for gi in 4:
		P.call(Vector3(0, 0.68 + gi * 0.04, -2.165), Vector3(0.86, 0.012, 0.01), chrome)
	P.call(Vector3(0, 0.46, -2.265), Vector3(0.5, 0.13, 0.01), plate)
	P.call(Vector3(0, 0.7, 2.157), Vector3(0.5, 0.13, 0.01), plate)
	for sx: float in [-1.0, 1.0]:
		P.call(Vector3(sx * 0.66, 0.78, -2.155), Vector3(0.38, 0.13, 0.03), emissive(Color(1, 1, 0.85), 2.0))
		P.call(Vector3(sx * 0.66, 0.8, 2.155), Vector3(0.36, 0.12, 0.03), emissive(Color(1, 0.1, 0.1), 1.5))
		P.call(Vector3(sx * 0.85, 0.66, -2.16), Vector3(0.12, 0.06, 0.02), emissive(Color(1, 0.55, 0.1), 1.2))
	# wheels with rims
	for wx: float in [-0.92, 0.92]:
		for wz: float in [-1.35, 1.35]:
			var wp: Vector3 = pos + b * Vector3(wx, 0.36, wz)
			var wb := b * Basis.from_euler(Vector3(0, 0, PI * 0.5))
			add_mesh(_wheel_mesh(), Transform3D(wb, wp), tyre)
			add_mesh(_rim_mesh(), Transform3D(wb, wp + b * Vector3(signf(wx) * 0.03, 0, 0)), chrome)


var _rim: CylinderMesh = null
func _rim_mesh() -> CylinderMesh:
	if _rim == null:
		_rim = CylinderMesh.new()
		_rim.top_radius = 0.22
		_rim.bottom_radius = 0.22
		_rim.height = 0.3
		_rim.radial_segments = 12
		_rim.rings = 1
	return _rim


var _wheel: CylinderMesh = null
func _wheel_mesh() -> CylinderMesh:
	if _wheel == null:
		_wheel = CylinderMesh.new()
		_wheel.top_radius = 0.36
		_wheel.bottom_radius = 0.36
		_wheel.height = 0.28
		_wheel.radial_segments = 16
		_wheel.rings = 1
	return _wheel


func bench(pos: Vector3, rot_y: float) -> void:
	var wood := mat(Color(0.6, 0.42, 0.25), 0.9, 0.0, 0.0, true)
	var metal := mat(Color(0.2, 0.2, 0.22), 0.5, 0.6)
	var b := Basis.from_euler(Vector3(0, rot_y, 0))
	for i in 4:
		deco(pos + b * Vector3(0, 0.44, -0.18 + i * 0.12), Vector3(2.0, 0.05, 0.1), wood, rot_y)
	for i in 3:
		deco(pos + b * Vector3(0, 0.62 + i * 0.13, 0.26), Vector3(2.0, 0.1, 0.04), wood, rot_y, -0.15)
	for sx: float in [-0.85, 0.85]:
		deco(pos + b * Vector3(sx, 0.21, -0.12), Vector3(0.07, 0.42, 0.06), metal, rot_y)
		deco(pos + b * Vector3(sx, 0.4, 0.2), Vector3(0.07, 0.8, 0.06), metal, rot_y, -0.15)
		deco(pos + b * Vector3(sx, 0.4, 0.04), Vector3(0.07, 0.06, 0.42), metal, rot_y)
		deco(pos + b * Vector3(sx, 0.64, -0.05), Vector3(0.08, 0.05, 0.38), metal, rot_y)
	collider_box(_xf(pos + Vector3(0, 0.25, 0), rot_y), Vector3(2.0, 0.5, 0.55))


func barrier(pos: Vector3, rot_y: float, c := Color(0.82, 0.82, 0.8)) -> void:
	var m := mat(c, 0.9, 0.0, 0.0, true)
	var stripe_m := mat(Color(0.95, 0.3, 0.2), 0.8)
	var refl := mat(Color(1.0, 0.85, 0.2), 0.4, 0.0, 0.4)
	var dark := mat(c.darkened(0.6), 0.95)
	var b := Basis.from_euler(Vector3(0, rot_y, 0))
	# jersey barrier profile: wide foot, sloped faces, narrow top
	block(pos, Vector3(2.4, 0.18, 0.7), m, rot_y)
	for sz: float in [-1.0, 1.0]:
		deco(pos + b * Vector3(0, 0.32, sz * 0.24), Vector3(2.4, 0.34, 0.12), m, rot_y, -sz * 0.55)
		deco(pos + b * Vector3(0, 0.66, sz * 0.15), Vector3(2.4, 0.4, 0.06), m, rot_y, -sz * 0.08)
		deco(pos + b * Vector3(0.75, 0.6, sz * 0.2), Vector3(0.25, 0.08, 0.01), refl, rot_y, -sz * 0.08)
		deco(pos + b * Vector3(-0.75, 0.6, sz * 0.2), Vector3(0.25, 0.08, 0.01), refl, rot_y, -sz * 0.08)
	box(pos + b * Vector3(0, 0.5, 0), Vector3(2.4, 0.62, 0.3), m, rot_y)
	deco(pos + b * Vector3(0, 0.84, 0), Vector3(2.42, 0.1, 0.32), stripe_m, rot_y)
	for hx: float in [-0.7, 0.7]:
		deco(pos + b * Vector3(hx, 0.05, 0), Vector3(0.3, 0.1, 0.72), dark, rot_y)
	for ex: float in [-1.0, 1.0]:
		deco(pos + b * Vector3(ex * 1.2, 0.5, 0), Vector3(0.02, 0.5, 0.18), dark, rot_y)


func barrel(pos: Vector3, c: Color) -> void:
	var m := mat(c, 0.55, 0.35, 0.0, true)
	var rim := mat(c.darkened(0.3), 0.5, 0.45)
	var label := mat(Color(0.92, 0.9, 0.8), 0.7)
	var cap := mat(Color(0.25, 0.26, 0.28), 0.4, 0.8)
	cylinder(pos, 0.32, 0.95, m, true, 18)
	torus(pos + Vector3(0, 0.02, 0), 0.3, 0.34, rim, 0.0, 18)
	torus(pos + Vector3(0, 0.32, 0), 0.315, 0.345, rim, 0.0, 18)
	torus(pos + Vector3(0, 0.64, 0), 0.315, 0.345, rim, 0.0, 18)
	torus(pos + Vector3(0, 0.94, 0), 0.29, 0.335, rim, 0.0, 18)
	cylinder(pos + Vector3(0, 0.4, 0), 0.323, 0.16, label, false, 18)
	cylinder(pos + Vector3(0.14, 0.95, 0.05), 0.05, 0.03, cap, false, 8)
	cylinder(pos + Vector3(-0.15, 0.95, -0.05), 0.03, 0.025, cap, false, 8)


func stripe(pos: Vector3, size: Vector3, m: Material, rot_y := 0.0) -> void:
	deco(Vector3(pos.x, 0.012 + size.y * 0.5, pos.z), size, m, rot_y)


func clouds(count: int, height: float, radius: float, c := Color(1, 1, 1)) -> void:
	var m := mat(c, 1.0, 0.0, 0.25)
	_no_shadow[m] = true
	_cloud_mats.append(m)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_title)
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(radius * 0.4, radius)
		var base := Vector3(cos(a) * r, height + rng.randf_range(-10, 15), sin(a) * r)
		for j in rng.randi_range(3, 5):
			var off := Vector3(rng.randf_range(-12, 12), rng.randf_range(-2, 3), rng.randf_range(-6, 6))
			blob(base + off, Vector3(rng.randf_range(8, 14), rng.randf_range(3, 5), rng.randf_range(6, 10)), m, 7, rng.randf() * TAU)


## Visual-only ground that extends far beyond the arena (horizon filler).
func horizon_ground(c: Color, size := 700.0, textured := true) -> void:
	deco(Vector3(0, -0.52, 0), Vector3(size, 1.0, size), mat(c, 0.95, 0.0, 0.0, textured))


## Collision floor of the playable area (top at y = 0).
func play_floor(m: Material) -> void:
	box(Vector3(bounds.get_center().x, -0.5, bounds.get_center().y), Vector3(bounds.size.x + 8.0, 1.0, bounds.size.y + 8.0), m)


# ================================================================= markers
## Ten spawn points in two rows plus a glowing team pad.
func spawn_area(team: int, centre: Vector3, yaw: float) -> void:
	spawn_yaw[team] = yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	for row in 2:
		for col in 5:
			var p := centre + right * ((col - 2) * 2.3) - fwd * (row * 2.4)
			spawns[team].append(p + Vector3(0, 0.15, 0))
	var c: Color = Game.team_color(team)
	deco(centre - fwd * 1.2 + Vector3(0, 0.06, 0), Vector3(13.0, 0.1, 6.5), mat(Color(0.12, 0.14, 0.18), 0.6), yaw)
	var glow := emissive(c, 1.2)
	deco(centre - fwd * 1.2 + Vector3(0, 0.13, 0) + fwd * 3.0, Vector3(12.0, 0.04, 0.14), glow, yaw)
	deco(centre - fwd * 1.2 + Vector3(0, 0.13, 0) + right * 6.0, Vector3(0.14, 0.04, 6.0), glow, yaw)
	deco(centre - fwd * 1.2 + Vector3(0, 0.13, 0) - right * 6.0, Vector3(0.14, 0.04, 6.0), glow, yaw)
	# Team banner poles
	for side: float in [-1.0, 1.0]:
		var bp: Vector3 = centre - fwd * 4.5 + right * 6.5 * side
		cylinder(bp, 0.12, 6.0, mat(Color(0.3, 0.32, 0.36), 0.4, 0.7), true, 6)
		deco(bp + Vector3(0, 4.7, 0) + right * 0.8 * side, Vector3(1.6, 2.4, 0.05) if absf(fwd.x) < 0.5 else Vector3(0.05, 2.4, 1.6), mat(c, 0.7), 0.0)


func zone(id: String, pos: Vector3) -> void:
	zone_points.append({"id": id, "pos": pos})


func roam(points: Array) -> void:
	roam_points.append_array(points)


# ================================================================= navigation
func _add_bounds() -> void:
	var h := 12.0
	var c := bounds.get_center()
	var w := bounds.size.x
	var d := bounds.size.y
	collider_box(_xf(Vector3(c.x, h * 0.5, bounds.position.y - 0.5)), Vector3(w + 2, h, 1))
	collider_box(_xf(Vector3(c.x, h * 0.5, bounds.end.y + 0.5)), Vector3(w + 2, h, 1))
	collider_box(_xf(Vector3(bounds.position.x - 0.5, h * 0.5, c.y)), Vector3(1, h, d + 2))
	collider_box(_xf(Vector3(bounds.end.x + 0.5, h * 0.5, c.y)), Vector3(1, h, d + 2))


func _bake_navigation() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 8.0
	nm.edge_max_error = 1.5
	nm.filter_baking_aabb = AABB(Vector3(bounds.position.x - 1, -2, bounds.position.y - 1), Vector3(bounds.size.x + 2, 40, bounds.size.y + 2))
	nav_region.navigation_mesh = nm
	nav_region.bake_navigation_mesh(false)


## Extra detail for the whole map (see MapDetail). Call at the end of build(),
## after the gameplay markers are placed (they are kept clear of clutter).
## theme: ground decal/clutter counts plus optional "flags": [[pos, color], …],
## "birds": count, "bird_color", "steam": [Vector3, …], "cables": bool
func dress(theme: Dictionary) -> void:
	var avoid: Array = []
	for team in 2:
		for p: Vector3 in spawns[team]:
			avoid.append(Rect2(p.x - 3.0, p.z - 3.0, 6.0, 6.0))
	for z in zone_points:
		avoid.append(Rect2(z.pos.x - 6.0, z.pos.z - 6.0, 12.0, 12.0))
	for p: Vector3 in core_points + [relay_point, uplink_point] + flag_points + hill_points:
		avoid.append(Rect2(p.x - 3.0, p.z - 3.0, 6.0, 6.0))
	MapDetail.dress_ground(self, bounds.grow(-1.0), theme, avoid)
	if theme.get("cables", true):
		MapDetail.cables(self, lamp_positions)
	for f in theme.get("flags", []):
		MapDetail.flag(self, f[0], f[1])
	if int(theme.get("birds", 0)) > 0:
		MapDetail.birds(self, int(theme.birds), Vector3(0, 34, 0), 55.0, theme.get("bird_color", Color(0.12, 0.12, 0.14)))
	for p: Vector3 in theme.get("steam", []):
		MapDetail.steam(self, p, 1.6)


## Capture the Flag base of a team: given by the map or 9 m in front of the spawn pad.
func get_flag_point(team: int) -> Vector3:
	if flag_points.size() == 2:
		return flag_points[team]
	var sp: Array = spawns[clampi(team, 0, 1)]
	var c := Vector3.ZERO
	for p: Vector3 in sp:
		c += p
	c /= maxf(1.0, sp.size())
	var yaw: float = spawn_yaw[clampi(team, 0, 1)]
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	return Vector3(c.x, 0, c.z) + fwd * 15.0


## King of the Hill positions: given by the map or the zones plus relay / uplink.
func get_hill_points() -> Array:
	if not hill_points.is_empty():
		return hill_points
	var out: Array = []
	for z in zone_points:
		out.append(z.pos)
	for p: Vector3 in [relay_point, uplink_point]:
		if p != Vector3.ZERO:
			out.append(p)
	return out


func get_spawn_points(team: int) -> Array:
	return spawns[clampi(team, 0, 1)]


func all_spawn_points() -> Array:
	var out: Array = []
	out.append_array(spawns[0])
	out.append_array(spawns[1])
	out.append_array(roam_points)
	return out


# ================================================================= sky clouds
func _cloud_texture() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.006
	n.fractal_octaves = 5
	n.seed = hash(map_title)
	var t := NoiseTexture2D.new()
	t.width = 1024
	t.height = 512
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.52, 0.72, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 1), Color(0, 0, 0, 1), Color(0.75, 0.75, 0.75, 1), Color(1, 1, 1, 1)])
	t.color_ramp = g
	return t


# ================================================================= ground detail
## Requests swaying grass (or dry tufts) inside `area`, avoiding colliders and `avoid` rects.
func scatter_grass(area: Rect2, count: int, base: Color, tip: Color, avoid: Array = [], blade_h := 0.4) -> void:
	_scatter.append({"area": area, "count": count, "base": base, "tip": tip, "avoid": avoid, "h": blade_h})


var _grass_shader: Shader = null
func _build_scatter() -> void:
	var quality: int = Settings.data.graphics.quality
	var density: float = [0.35, 0.7, 1.0, 1.0][clampi(quality, 0, 3)]
	if _grass_shader == null:
		_grass_shader = load("res://assets/materials/grass.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_title) + 99
	for req in _scatter:
		var mesh := _tuft_mesh(req.h)
		var mat := ShaderMaterial.new()
		mat.shader = _grass_shader
		mat.set_shader_parameter("base_color", req.base)
		mat.set_shader_parameter("tip_color", req.tip)
		mat.set_shader_parameter("height", req.h)
		var xforms: Array = []
		var area: Rect2 = req.area
		var tries := 0
		var want := int(req.count * density)
		while xforms.size() < want and tries < want * 4:
			tries += 1
			var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
			if not _free_spot(p, req.avoid):
				continue
			var sc := rng.randf_range(0.7, 1.35)
			var b := Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc * rng.randf_range(0.8, 1.3), sc))
			xforms.append(Transform3D(b, Vector3(p.x, 0.0, p.y)))
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 70.0
		add_child(mmi)


func _free_spot(p: Vector2, avoid: Array) -> bool:
	for r in avoid:
		if r.has_point(p):
			return false
	for r in _solid_rects:
		if r.has_point(p):
			return false
	return true


## Three crossed blades forming one low-poly tuft.
func _tuft_mesh(h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := i * PI / 3.0
		var d := Vector3(cos(a), 0, sin(a)) * 0.09
		var lean := Vector3(sin(a * 3.0), 0, cos(a * 2.0)) * 0.05
		var n := Vector3(-sin(a), 0.3, cos(a)).normalized()
		st.set_normal(n)
		st.add_vertex(-d)
		st.set_normal(n)
		st.add_vertex(d)
		st.set_normal(n)
		st.add_vertex(Vector3(0, h, 0) + lean)
	return st.commit()


# ================================================================= physics props
func dynamic_prop(kind: String, pos: Vector3, color := Color(0.62, 0.45, 0.26)) -> void:
	_props.append([kind, pos, color])


func _spawn_props() -> void:
	if not bake_nav:
		return
	var holder := Node3D.new()
	holder.name = "Props"
	add_child(holder)
	for p in _props:
		var prop := PhysicsProp.create(p[0], p[2])
		holder.add_child(prop)
		var lift := 0.5 if p[0] == "crate" else (0.48 if p[0] == "barrel" else 0.36)
		prop.global_position = p[1] + Vector3(0, lift, 0)
		prop.rotation.y = randf() * TAU


func get_props() -> Array:
	var holder := get_node_or_null("Props")
	return holder.get_children() if holder else []


# ================================================================= weather / time of day
## tod: 0 map default, 1 day, 2 sunset, 3 night.  w: 0 clear, 1 rain, 2 fog, 3 random.
func apply_conditions(tod: int, w: int) -> void:
	if w == 3:
		w = [0, 0, 1, 2][randi() % 4]
	weather = ["clear", "rain", "fog"][clampi(w, 0, 2)]
	time_of_day = ["default", "day", "sunset", "night"][clampi(tod, 0, 3)]
	var yaw := sun.rotation_degrees.y
	match time_of_day:
		"day":
			_set_sky(Color(0.24, 0.48, 0.86), Color(0.75, 0.84, 0.93), Color(0.76, 0.83, 0.9))
			sun.rotation_degrees = Vector3(-52, yaw, 0)
			sun.light_color = Color(1.0, 0.96, 0.88)
			sun.light_energy = 1.3
			env.ambient_light_energy = 0.85
		"sunset":
			_set_sky(Color(0.16, 0.18, 0.4), Color(1.0, 0.55, 0.36), Color(0.78, 0.5, 0.45))
			sun.rotation_degrees = Vector3(-11, yaw, 0)
			sun.light_color = Color(1.0, 0.58, 0.36)
			sun.light_energy = 1.05
			env.ambient_light_energy = 0.6
		"night":
			_set_sky(Color(0.02, 0.03, 0.09), Color(0.08, 0.1, 0.2), Color(0.06, 0.08, 0.14))
			sun.rotation_degrees = Vector3(-38, yaw + 40.0, 0)
			sun.light_color = Color(0.55, 0.66, 1.0)
			sun.light_energy = 0.38
			env.ambient_light_energy = 0.35
			env.ambient_light_color = Color(0.45, 0.55, 0.85)
			env.glow_intensity = 1.1
			sky_mat.sky_energy_multiplier = 0.5
			sky_mat.sky_cover_modulate = Color(0.3, 0.33, 0.45, 0.6)
			for cm: StandardMaterial3D in _cloud_mats:
				cm.albedo_color = cm.albedo_color.darkened(0.8)
				cm.emission_energy_multiplier = 0.04
			_night_lights()
	match weather:
		"rain":
			# Overcast greys; much darker at night so the sky does not glow.
			var k := 0.22 if time_of_day == "night" else 1.0
			sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(Color(0.3, 0.32, 0.36) * k, 0.7)
			sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.45, 0.47, 0.5) * k, 0.7)
			sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
			sky_mat.sky_cover_modulate = Color(0.55 * k, 0.57 * k, 0.62 * k, 1.0)
			for cm: StandardMaterial3D in _cloud_mats:
				cm.albedo_color = cm.albedo_color.lerp(Color(0.5, 0.52, 0.56) * k, 0.6)
			sun.light_energy *= 0.55
			env.fog_density *= 2.2
			env.fog_sun_scatter = 0.0
			env.fog_light_color = env.fog_light_color.lerp(Color(0.45, 0.48, 0.52) * k, 0.7)
			# Wet surfaces: shinier and a little darker
			for m in _mat_cache.values():
				m.roughness = minf(m.roughness, 0.35)
				m.albedo_color = m.albedo_color.darkened(0.12)
			ambient_kind = "rain"
		"fog":
			env.fog_density *= 5.0
			env.fog_light_color = env.fog_light_color.lerp(Color(0.62, 0.64, 0.67) if time_of_day != "night" else Color(0.1, 0.11, 0.14), 0.75)
			env.fog_sky_affect = 0.8
			sun.light_energy *= 0.6


func _set_sky(top: Color, horizon: Color, fog: Color) -> void:
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = horizon
	sky_mat.ground_horizon_color = horizon
	env.fog_light_color = fog


## Street lights around zones and patrol points so night maps stay playable.
func _night_lights() -> void:
	var spots: Array = []
	for z in zone_points:
		spots.append(z.pos + Vector3(4.0, 0, 4.0))
	for i in mini(8, roam_points.size()):
		spots.append(roam_points[i])
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.08
	pole_mesh.bottom_radius = 0.1
	pole_mesh.height = 6.0
	pole_mesh.radial_segments = 6
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.6, 0.15, 0.6)
	var head_mat := StandardMaterial3D.new()
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.85, 0.6)
	head_mat.emission_energy_multiplier = 5.0
	head_mesh.material = head_mat
	for p in spots:
		var pole := MeshInstance3D.new()
		pole.mesh = pole_mesh
		pole.position = p + Vector3(0, 3.0, 0)
		add_child(pole)
		var head := MeshInstance3D.new()
		head.mesh = head_mesh
		head.position = p + Vector3(0, 6.05, 0)
		add_child(head)
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.82, 0.6)
		ol.light_energy = 2.4
		ol.omni_range = 16.0
		ol.position = p + Vector3(0, 5.6, 0)
		add_child(ol)


func _process(delta: float) -> void:
	if weather != "rain" or sun == null:
		return
	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = randf_range(9.0, 20.0)
		var base := sun.light_energy
		var t := create_tween()
		t.tween_property(sun, "light_energy", base + 3.0, 0.05)
		t.tween_property(sun, "light_energy", base, 0.12)
		t.tween_property(sun, "light_energy", base + 2.0, 0.05)
		t.tween_property(sun, "light_energy", base, 0.3)
		get_tree().create_timer(randf_range(0.6, 1.8), false).timeout.connect(func() -> void: Audio.play("thunder", -4.0))
