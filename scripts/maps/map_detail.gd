class_name MapDetail
extends RefCounted
## Extra detail for the arenas (all static parts go into the map's merged
## batches, so they cost almost nothing at run time):
##  * buildings: window frames and sills, drainpipes, wall AC units, doors with
##    awnings, roof antennas, water tanks and railings
##  * ground decals: cracks, oil stains, puddles, manholes, leaves, tyre marks
##  * clutter: litter, cans, stones, pallets, sacks, tyres
##  * power cables between lamp posts, waving flags, birds and steam vents

static var _tex: Dictionary = {}


# ================================================================= textures
static func _decal_texture(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	match kind:
		"crack":
			for branch in 4:
				var p := Vector2(64, 64)
				var dir := Vector2.from_angle(rng.randf() * TAU)
				for step in 70:
					dir = dir.rotated(rng.randf_range(-0.45, 0.45)).normalized()
					p += dir * 1.3
					if p.x < 1 or p.y < 1 or p.x > s - 2 or p.y > s - 2:
						break
					var w := 1 if step > 30 else 2
					for ox in range(-w + 1, w):
						for oy in range(-w + 1, w):
							img.set_pixel(int(p.x) + ox, int(p.y) + oy, Color(0.05, 0.05, 0.05, 1))
		"stain", "puddle", "sand":
			var n := FastNoiseLite.new()
			n.seed = rng.randi()
			n.frequency = 0.04
			for y in s:
				for x in s:
					var d := Vector2(x - 64, y - 64).length() / 64.0
					var v := n.get_noise_2d(x, y) * 0.5 + 0.55 - d
					if v > 0.0:
						img.set_pixel(x, y, Color(1, 1, 1, 1))
		"manhole":
			for y in s:
				for x in s:
					var d := Vector2(x - 64, y - 64).length()
					if d < 60:
						var grid := (x / 10 + y / 10) % 2 == 0 and d < 48
						var c := Color(0.12, 0.12, 0.13) if d > 52 or grid else Color(0.2, 0.2, 0.21)
						img.set_pixel(x, y, c)
		"leaves":
			for k in 40:
				var p := Vector2(rng.randf_range(8, 120), rng.randf_range(8, 120))
				var c: Color = [Color(0.55, 0.35, 0.12), Color(0.7, 0.5, 0.15), Color(0.45, 0.25, 0.1)][rng.randi() % 3]
				for y in range(-3, 4):
					for x in range(-5, 6):
						if x * x / 25.0 + y * y / 9.0 <= 1.0:
							img.set_pixel(int(p.x) + x, int(p.y) + y, c)
		"tyre":
			for lane: int in [44, 84]:
				for y in s:
					var wob := int(sin(y * 0.05) * 3.0)
					for x in range(lane - 6 + wob, lane + 6 + wob):
						if (y / 6) % 2 == 0 or x % 3 == 0:
							img.set_pixel(x, y, Color(0.06, 0.06, 0.06, 1))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t


static var _decal_mats: Dictionary = {}


static func decal_material(kind: String, tint := Color.WHITE) -> StandardMaterial3D:
	var key := kind + tint.to_html()
	if _decal_mats.has(key):
		return _decal_mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _decal_texture(kind)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 0.9
	match kind:
		"crack": m.albedo_color = Color(1, 1, 1, 0.85)
		"stain": m.albedo_color = Color(0.08, 0.08, 0.09)
		"sand": m.albedo_color = tint
		"puddle":
			m.albedo_color = Color(0.16, 0.2, 0.26)
			m.metallic = 0.6
			m.roughness = 0.04
		"tyre": m.albedo_color = Color(1, 1, 1, 0.7)
	_decal_mats[key] = m
	return m


# ================================================================= buildings
## Called by MapBase.building() for every solid building.
static func dress_building(map: MapBase, pos: Vector3, size: Vector3, wall: Material, rot: float, opts: Dictionary) -> void:
	var b := Basis.from_euler(Vector3(0, rot, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pos)
	var frame := map.mat(Color(0.86, 0.86, 0.84), 0.7)
	var sill := map.mat(Color(0.7, 0.7, 0.68), 0.8)
	var metal := map.mat(Color(0.45, 0.47, 0.5), 0.5, 0.6)
	var floor_h: float = opts.get("floor_h", 3.2)
	var spacing: float = opts.get("spacing", 2.6)
	var win_w: float = opts.get("win_w", 1.3)
	var win_h: float = opts.get("win_h", 1.5)
	var start_floor: int = opts.get("start_floor", 0)
	var floors := int((size.y - 0.8) / floor_h)
	for face in 4:
		var along: float = size.x if face % 2 == 0 else size.z
		var depth: float = size.z if face % 2 == 0 else size.x
		var normal := Vector3(0, 0, 1) if face == 0 else (Vector3(1, 0, 0) if face == 1 else (Vector3(0, 0, -1) if face == 2 else Vector3(-1, 0, 0)))
		var tangent := Vector3(normal.z, 0, -normal.x)
		var cols := int((along - 1.0) / spacing)
		if cols <= 0:
			continue
		var x0 := -(cols - 1) * spacing * 0.5
		var yaw := rot + atan2(normal.x, normal.z)
		for f in range(start_floor, floors):
			var y := f * floor_h + floor_h * 0.55
			for c in cols:
				var centre := normal * (depth * 0.5 + 0.06) + tangent * (x0 + c * spacing) + Vector3(0, y, 0)
				# frame (top, bottom, sides) and a sill
				map.deco(pos + b * (centre + Vector3(0, win_h * 0.5 + 0.05, 0)), Vector3(win_w + 0.2, 0.1, 0.08), frame, yaw)
				map.deco(pos + b * (centre - Vector3(0, win_h * 0.5 + 0.05, 0)), Vector3(win_w + 0.2, 0.1, 0.08), frame, yaw)
				map.deco(pos + b * (centre + tangent * (win_w * 0.5 + 0.05)), Vector3(0.1, win_h + 0.2, 0.08), frame, yaw)
				map.deco(pos + b * (centre - tangent * (win_w * 0.5 + 0.05)), Vector3(0.1, win_h + 0.2, 0.08), frame, yaw)
				map.deco(pos + b * (centre + normal * 0.08 - Vector3(0, win_h * 0.5 + 0.12, 0)), Vector3(win_w + 0.35, 0.08, 0.22), sill, yaw)
				# some windows get an AC unit underneath
				if f > start_floor and rng.randf() < 0.12:
					map.deco(pos + b * (centre + normal * 0.32 - Vector3(0, win_h * 0.5 + 0.55, 0)), Vector3(0.9, 0.55, 0.5), metal, yaw)
					map.deco(pos + b * (centre + normal * 0.58 - Vector3(0, win_h * 0.5 + 0.55, 0)), Vector3(0.6, 0.35, 0.02), map.mat(Color(0.25, 0.26, 0.28)), yaw)
		# drainpipe on one corner of every facade
		if size.y > 4.0:
			var corner := normal * (depth * 0.5 + 0.12) + tangent * (along * 0.5 - 0.35)
			map.cylinder(pos + b * Vector3(corner.x, 0, corner.z), 0.09, size.y, metal, false, 6)
	# entrance door with awning on the front
	if size.y >= 3.5 and opts.get("door", true):
		var front := Vector3(0, 0, size.z * 0.5)
		map.deco(pos + b * (front + Vector3(0, 1.15, 0.05)), Vector3(1.4, 2.3, 0.12), map.mat(Color(0.25, 0.2, 0.16), 0.8), rot)
		map.deco(pos + b * (front + Vector3(0, 1.15, 0.12)), Vector3(0.08, 0.3, 0.05), metal, rot)
		var awn_c: Color = [Color(0.75, 0.2, 0.18), Color(0.2, 0.45, 0.7), Color(0.25, 0.55, 0.3), Color(0.85, 0.65, 0.2)][rng.randi() % 4]
		map.deco(pos + b * (front + Vector3(0, 2.55, 0.55)), Vector3(2.0, 0.08, 1.1), map.mat(awn_c, 0.85), rot, 0.18)
	# roof: antenna, water tank, railing
	var top := pos.y + size.y
	if size.x > 5.0 and size.z > 5.0:
		if rng.randf() < 0.6:
			var ap := pos + b * Vector3(-size.x * 0.3, 0, size.z * 0.25)
			map.cylinder(Vector3(ap.x, top, ap.z), 0.04, 3.2, metal, false, 5)
			map.deco(Vector3(ap.x, top + 2.6, ap.z), Vector3(1.2, 0.05, 0.05), metal, rot)
			map.deco(Vector3(ap.x, top + 2.2, ap.z), Vector3(0.8, 0.05, 0.05), metal, rot)
			map.deco(Vector3(ap.x, top + 3.25, ap.z), Vector3(0.12, 0.12, 0.12), map.emissive(Color(1, 0.2, 0.15), 3.0), rot)
		if rng.randf() < 0.4 and size.y > 8.0:
			var tp := pos + b * Vector3(size.x * 0.25, 0, -size.z * 0.25)
			for lx: float in [-0.6, 0.6]:
				for lz: float in [-0.6, 0.6]:
					map.cylinder(Vector3(tp.x + lx, top, tp.z + lz), 0.05, 1.4, metal, false, 5)
			map.cylinder(Vector3(tp.x, top + 1.4, tp.z), 1.0, 1.6, map.mat(Color(0.5, 0.38, 0.28), 0.9), false, 10)
			map.cone(Vector3(tp.x, top + 3.0, tp.z), 1.1, 0.6, map.mat(Color(0.35, 0.28, 0.2), 0.9), 10)


# ================================================================= ground
## Scatters decals and clutter over free ground inside `area`.
## theme: {cracks, stains, puddles, manholes, leaves, tyres, sand (Color), litter, stones, pallets, sacks, tyres_pile}
static func dress_ground(map: MapBase, area: Rect2, theme: Dictionary, avoid: Array = []) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map.map_title) + 4242
	var kinds := {"cracks": "crack", "stains": "stain", "puddles": "puddle", "manholes": "manhole", "leaves": "leaves", "tyres": "tyre"}
	for key in kinds.keys():
		var n := int(theme.get(key, 0))
		var mat := decal_material(kinds[key])
		for i in n:
			var p := _free_point(map, area, avoid, rng)
			if p == Vector2.INF:
				continue
			var sz := rng.randf_range(1.2, 3.2) if key != "manholes" else 1.1
			if key == "tyres":
				sz = rng.randf_range(4.0, 7.0)
			var y := 0.012 + rng.randf() * 0.004
			_decal(map, Vector3(p.x, y, p.y), Vector2(sz if key != "tyres" else 1.6, sz), mat, rng.randf() * TAU)
	if theme.has("sand"):
		var sm := decal_material("sand", theme.sand)
		for i in int(theme.get("sand_count", 20)):
			var p := _free_point(map, area, avoid, rng)
			if p != Vector2.INF:
				var sz := rng.randf_range(2.0, 5.0)
				_decal(map, Vector3(p.x, 0.014, p.y), Vector2(sz, sz * rng.randf_range(0.5, 1.0)), sm, rng.randf() * TAU)
	# clutter
	var paper := map.mat(Color(0.92, 0.92, 0.88), 0.9)
	var can_m := [map.mat(Color(0.75, 0.15, 0.15), 0.4, 0.6), map.mat(Color(0.2, 0.45, 0.8), 0.4, 0.6), map.mat(Color(0.8, 0.8, 0.82), 0.3, 0.8)]
	for i in int(theme.get("litter", 0)):
		var p := _free_point(map, area, avoid, rng)
		if p == Vector2.INF:
			continue
		if rng.randf() < 0.6:
			map.deco(Vector3(p.x, 0.02, p.y), Vector3(rng.randf_range(0.2, 0.35), 0.01, rng.randf_range(0.25, 0.4)), paper, rng.randf() * TAU, rng.randf_range(-0.1, 0.1))
		else:
			map.deco(Vector3(p.x, 0.06, p.y), Vector3(0.07, 0.12, 0.07), can_m[rng.randi() % 3], rng.randf() * TAU, PI * 0.5 * float(rng.randi() % 2))
	var stone := map.mat(Color(0.5, 0.48, 0.45), 0.95)
	for i in int(theme.get("stones", 0)):
		var p := _free_point(map, area, avoid, rng)
		if p != Vector2.INF:
			var s := rng.randf_range(0.12, 0.35)
			map.blob(Vector3(p.x, s * 0.3, p.y), Vector3(s, s * 0.6, s * 0.8), stone, 5, rng.randf() * TAU)
	var wood := map.mat(Color(0.6, 0.45, 0.28), 0.9)
	for i in int(theme.get("pallets", 0)):
		var p := _free_point(map, area, avoid, rng)
		if p == Vector2.INF:
			continue
		var r := rng.randf() * TAU
		var stack := rng.randi_range(1, 3)
		map.block(Vector3(p.x, 0, p.y), Vector3(1.2, 0.15 * stack + 0.05, 1.2), map.mat(Color(0.5, 0.37, 0.22), 0.9), r)
		for k in stack:
			var yy := 0.07 + k * 0.15
			var bb := Basis.from_euler(Vector3(0, r, 0))
			for sx: float in [-0.5, 0.0, 0.5]:
				map.deco(Vector3(p.x, yy, p.y) + bb * Vector3(sx, 0, 0), Vector3(0.12, 0.1, 1.2), wood, r)
			for sz: float in [-0.45, 0.0, 0.45]:
				map.deco(Vector3(p.x, yy + 0.07, p.y) + bb * Vector3(0, 0, sz), Vector3(1.2, 0.03, 0.22), wood, r)
	var sack := map.mat(Color(0.7, 0.62, 0.45), 1.0)
	for i in int(theme.get("sacks", 0)):
		var p := _free_point(map, area, avoid, rng)
		if p != Vector2.INF:
			for k in rng.randi_range(1, 3):
				map.blob(Vector3(p.x + k * 0.5, 0.2, p.y + rng.randf_range(-0.2, 0.2)), Vector3(0.38, 0.22, 0.28), sack, 7, rng.randf() * TAU)
	var rubber := map.mat(Color(0.08, 0.08, 0.09), 0.9)
	for i in int(theme.get("tyres_pile", 0)):
		var p := _free_point(map, area, avoid, rng)
		if p != Vector2.INF:
			var nt := rng.randi_range(1, 3)
			map.cylinder(Vector3(p.x, 0, p.y), 0.4, 0.24 * nt + 0.02, rubber, true, 10)
			for k in nt:
				map.torus(Vector3(p.x, 0.12 + k * 0.24, p.y), 0.22, 0.42, rubber)


static var _planes: Dictionary = {}


## Flat textured quad on the ground (full texture on the face, merged with the map).
static func _decal(map: MapBase, pos: Vector3, size: Vector2, mat: Material, rot: float) -> void:
	var key := Vector2(snappedf(size.x, 0.1), snappedf(size.y, 0.1))
	if not _planes.has(key):
		var pm := PlaneMesh.new()
		pm.size = key
		_planes[key] = pm
	map.add_mesh(_planes[key], Transform3D(Basis.from_euler(Vector3(0, rot, 0)), pos), mat)


static func _free_point(map: MapBase, area: Rect2, avoid: Array, rng: RandomNumberGenerator) -> Vector2:
	for t in 12:
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		if map._free_spot(p, avoid):
			return p
	return Vector2.INF


# ================================================================= cables, flags, birds, steam
## Sagging power cables between lamp posts that are close to each other.
static func cables(map: MapBase, posts: Array) -> void:
	var cable := map.mat(Color(0.08, 0.08, 0.09), 0.8)
	var done := {}
	for i in posts.size():
		var best := -1
		var best_d := 16.0
		for j in posts.size():
			if j == i or done.has(Vector2i(mini(i, j), maxi(i, j))):
				continue
			var d: float = (posts[i] as Vector3).distance_to(posts[j])
			if d < best_d and d > 4.0:
				best = j
				best_d = d
		if best < 0:
			continue
		done[Vector2i(mini(i, best), maxi(i, best))] = true
		var a: Vector3 = posts[i] + Vector3(0, 5.3, 0)
		var b: Vector3 = posts[best] + Vector3(0, 5.3, 0)
		var segs := 8
		var prev := a
		for k in range(1, segs + 1):
			var t := float(k) / segs
			var p := a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.9, 0)
			var mid := (prev + p) * 0.5
			var dir := p - prev
			var len := dir.length()
			var yaw := atan2(dir.x, dir.z)
			var pitch := -asin(clampf(dir.y / maxf(len, 0.001), -1.0, 1.0))
			map.deco(mid, Vector3(0.035, 0.035, len), cable, yaw, pitch)
			prev = p


static var _flag_shader: Shader


## A cloth flag that waves in the wind (vertex shader), on a pole.
static func flag(map: MapBase, pos: Vector3, color: Color, height := 6.0, size := Vector2(1.8, 1.1)) -> void:
	map.cylinder(pos, 0.06, height, map.mat(Color(0.75, 0.77, 0.8), 0.4, 0.7), true, 6)
	if _flag_shader == null:
		_flag_shader = Shader.new()
		_flag_shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 color : source_color;
uniform float speed = 2.4;
void vertex() {
	float k = clamp(UV.x, 0.0, 1.0);
	float w = sin(TIME * speed + VERTEX.x * 3.0 + NODE_POSITION_WORLD.x) * 0.18 * k;
	VERTEX.z += w;
	VERTEX.y -= k * k * 0.08;
	NORMAL = normalize(vec3(-cos(TIME * speed + VERTEX.x * 3.0) * 0.5 * k, 0.0, 1.0));
}
void fragment() {
	float stripe = step(0.82, fract(UV.y * 3.0)) * 0.15;
	ALBEDO = color.rgb * (1.0 - stripe);
	ROUGHNESS = 0.85;
}
"""
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = 10
	pm.subdivide_depth = 4
	pm.orientation = PlaneMesh.FACE_Z
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = _flag_shader
	sm.set_shader_parameter("color", color)
	mi.material_override = sm
	mi.position = pos + Vector3(size.x * 0.5 + 0.06, height - size.y * 0.5 - 0.1, 0)
	map.add_child(mi)


## Small flocks of birds circling high above the arena.
static func birds(map: MapBase, count: int, center: Vector3, radius: float, color := Color(0.12, 0.12, 0.14)) -> void:
	var holder := Node3D.new()
	holder.name = "Birds"
	holder.set_script(_BIRDS)
	map.add_child(holder)
	holder.setup(count, center, radius, color)


static var _BIRDS: GDScript = preload("res://scripts/maps/birds.gd")


## Rising steam from vents / chimneys.
static func steam(map: MapBase, pos: Vector3, scale := 1.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = int(24 * scale)
	p.lifetime = 3.5
	p.position = pos
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.8 * scale
	p.initial_velocity_max = 1.6 * scale
	p.gravity = Vector3(0.25, 0.15, 0)
	p.scale_amount_min = 0.8 * scale
	p.scale_amount_max = 1.8 * scale
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.9, 0.9, 0.92, 0.35))
	grad.set_color(1, Color(0.9, 0.9, 0.92, 0.0))
	p.color_ramp = grad
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	sm.material = m
	p.mesh = sm
	p.visibility_range_end = 120.0
	map.add_child(p)
