extends MapBase
## MAP 2 — DESERT TOWN
## Adobe houses along sandy streets, a central plaza with a well, a market
## square, a town hall with a clock tower, palms, cacti and rocks.

var _rng := RandomNumberGenerator.new()


func build() -> void:
	map_title = "DESERT TOWN"
	surface = "sand"
	raised_surface = "concrete"
	ambience = "amb_desert"
	bounds = Rect2(-60, -60, 120, 120)
	_rng.seed = 202
	setup_environment({
		"sky_top": Color(0.26, 0.52, 0.86), "sky_horizon": Color(0.97, 0.84, 0.64),
		"ground_bottom": Color(0.55, 0.44, 0.3), "sun_rot": Vector3(-58, 62, 0),
		"sun_color": Color(1.0, 0.9, 0.74), "sun_energy": 1.45, "fog_color": Color(0.95, 0.82, 0.62),
		"fog_density": 0.0045, "ambient": 0.75, "exposure": 0.95, "saturation": 1.12, "contrast": 1.08,
	})
	var sand := mat(Color(0.86, 0.7, 0.48), 0.98, 0.0, 0.0, true)
	var street := mat(Color(0.78, 0.63, 0.44), 0.98, 0.0, 0.0, true)
	var stone := mat(Color(0.83, 0.77, 0.66), 0.9, 0.0, 0.0, true)
	horizon_ground(Color(0.84, 0.68, 0.46))
	play_floor(sand)
	# Streets and plaza paving
	stripe(Vector3(0, 0, 0), Vector3(120, 0.02, 11), street)
	stripe(Vector3(0, 0, 0), Vector3(12, 0.03, 120), street)
	for z: float in [-34.0, 34.0]:
		stripe(Vector3(0, 0, z), Vector3(18, 0.04, 16), stone)
	blob(Vector3(0, -0.9, 0), Vector3(14, 1.0, 14), stone, 12)
	# Central well / fountain (zone B)
	var well_m := mat(Color(0.75, 0.68, 0.56), 0.9)
	cylinder(Vector3(0, 0, 0), 1.6, 0.8, well_m, true, 12)
	cylinder(Vector3(0, 0.8, 0), 1.2, 0.05, glass_mat(Color(0.25, 0.55, 0.7), 0.3), false, 12)
	for i in 4:
		var a := i * TAU / 4.0 + PI * 0.25
		cylinder(Vector3(cos(a) * 1.4, 0.8, sin(a) * 1.4), 0.1, 1.8, mat(Color(0.45, 0.32, 0.2)), false, 5)
	deco(Vector3(0, 2.7, 0), Vector3(3.4, 0.25, 3.4), mat(Color(0.65, 0.3, 0.2), 0.8))

	# ---- houses, laid out with 180° rotational symmetry for fairness
	var houses := [
		[Vector3(11, 0, -11), Vector3(8, 4.5, 8)], [Vector3(11, 0, -21), Vector3(7, 6, 6)],
		[Vector3(30, 0, -11), Vector3(10, 5, 8)], [Vector3(40, 0, -12), Vector3(6, 4, 8)],
		[Vector3(32, 0, -24), Vector3(12, 7, 7)], [Vector3(30, 0, -44), Vector3(10, 5, 10)],
		[Vector3(14, 0, -47), Vector3(8, 4.5, 8)], [Vector3(46, 0, -30), Vector3(7, 5, 9)],
		[Vector3(-11, 0, -11), Vector3(8, 5.5, 8)], [Vector3(-12, 0, -22), Vector3(9, 4, 6)],
		[Vector3(-30, 0, -12), Vector3(9, 4.5, 8)], [Vector3(-40, 0, -13), Vector3(6, 6, 9)],
		[Vector3(-31, 0, -25), Vector3(10, 5, 6)], [Vector3(-14, 0, -47), Vector3(8, 4, 7)],
		[Vector3(-46, 0, -33), Vector3(8, 4.5, 8)],
	]
	var wall_colors := [Color(0.88, 0.72, 0.52), Color(0.82, 0.62, 0.45), Color(0.92, 0.8, 0.62), Color(0.78, 0.55, 0.4), Color(0.9, 0.68, 0.5)]
	var idx := 0
	for h in houses:
		var c: Color = wall_colors[idx % wall_colors.size()]
		_adobe(h[0], h[1], c, idx)
		_adobe(-h[0], h[1], wall_colors[(idx + 2) % wall_colors.size()], idx + 7)
		idx += 1
	# Town halls with clock towers (mirrored)
	for s: float in [1.0, -1.0]:
		var p := Vector3(-32, 0, -46) * s
		_adobe(p, Vector3(12, 6, 9), Color(0.86, 0.66, 0.48), 3)
		var tp := Vector3(-24.5, 0, -46) * s
		block(tp, Vector3(4, 14, 4), mat(Color(0.84, 0.64, 0.46), 0.9))
		deco(tp + Vector3(0, 14.6, 0), Vector3(4.6, 1.2, 4.6), mat(Color(0.65, 0.33, 0.22), 0.8))
		cone(tp + Vector3(0, 15.2, 0), 2.6, 3.0, mat(Color(0.6, 0.3, 0.2), 0.8), 4)
		for f in 4:
			var n := Vector3(0, 0, 1).rotated(Vector3.UP, f * PI * 0.5)
			var face_size := Vector3(0.06, 1.5, 1.5) if absf(n.x) > 0.5 else Vector3(1.5, 1.5, 0.06)
			deco(tp + n * 2.03 + Vector3(0, 11.2, 0), face_size, mat(Color(0.95, 0.93, 0.85), 0.5, 0.0, 0.3))
			deco(tp + n * 2.08 + Vector3(0, 11.35, 0), Vector3(0.08, 0.6, 0.08), mat(Color(0.1, 0.1, 0.1)))

	# ---- market stalls around square A and C
	var awnings := [Color(0.85, 0.25, 0.2), Color(0.2, 0.45, 0.8), Color(0.95, 0.75, 0.2), Color(0.3, 0.65, 0.35)]
	for s: float in [1.0, -1.0]:
		for i in 4:
			var p := Vector3((-6.0 + i * 4.0) * s, 0, (-34.0 - 7.0) * s)
			_stall(p, awnings[i], 0.0 if s > 0 else PI)
		_stall(Vector3(-9.5 * s, 0, -30.0 * s), awnings[1], PI * 0.5 * s)
		_stall(Vector3(9.5 * s, 0, -36.0 * s), awnings[3], -PI * 0.5 * s)

	# ---- water towers
	for s: float in [1.0, -1.0]:
		var wp := Vector3(48, 0, -50) * s
		var wood := mat(Color(0.45, 0.32, 0.22), 0.9)
		for lx: float in [-1.4, 1.4]:
			for lz: float in [-1.4, 1.4]:
				cylinder(wp + Vector3(lx, 0, lz), 0.18, 7.0, wood, true, 6)
		cylinder(wp + Vector3(0, 7, 0), 2.4, 3.2, mat(Color(0.55, 0.4, 0.28), 0.9), false, 12)
		cone(wp + Vector3(0, 10.2, 0), 2.6, 1.2, mat(Color(0.4, 0.28, 0.2)), 12)

	# ---- vegetation and props
	for p: Vector3 in [Vector3(-5.5, 0, 5.2), Vector3(5.5, 0, -5.2), Vector3(-5.5, 0, -5.2), Vector3(5.5, 0, 5.2),
			Vector3(20, 0, 8), Vector3(-20, 0, -8), Vector3(-36, 0, 7), Vector3(36, 0, -7),
			Vector3(22, 0, -36), Vector3(-22, 0, 36), Vector3(52, 0, 14), Vector3(-52, 0, -14)]:
		palm(p, _rng.randf_range(5.5, 7.5))
	for p: Vector3 in [Vector3(24, 0, 46), Vector3(-24, 0, -46), Vector3(50, 0, 40), Vector3(-50, 0, -40), Vector3(-5, 0, 52), Vector3(5, 0, -52), Vector3(38, 0, 30), Vector3(-38, 0, -30)]:
		_cactus(p)
	for p: Vector3 in [Vector3(56, 0, 52), Vector3(-56, 0, -52), Vector3(-55, 0, 50), Vector3(55, 0, -50), Vector3(26, 0, 54), Vector3(-26, 0, -54)]:
		rock(p, _rng.randf_range(1.5, 2.8), Color(0.72, 0.5, 0.36))
	for p: Vector3 in [Vector3(16, 0, 5), Vector3(-16, 0, -5), Vector3(5, 0, 18), Vector3(-5, 0, -18)]:
		barrel(p, Color(0.55, 0.35, 0.2))
		crate(p + Vector3(1.0, 0, 0.6), 0.9, 0.4)
	for p: Vector3 in [Vector3(24, 0, 0), Vector3(-24, 0, 0)]:
		_arch(p, PI * 0.5)

	# ---- border: low perimeter wall, dunes and mesas
	var wall_m := mat(Color(0.8, 0.64, 0.46), 0.95)
	for s: float in [-1.0, 1.0]:
		block(Vector3(0, 0, 59.6 * s), Vector3(120, 1.8, 0.8), wall_m)
		block(Vector3(59.6 * s, 0, 0), Vector3(0.8, 1.8, 120), wall_m)
	var dune := mat(Color(0.88, 0.7, 0.47), 1.0)
	for i in 18:
		var a := i * TAU / 18.0 + _rng.randf() * 0.2
		var r := _rng.randf_range(80, 140)
		blob(Vector3(cos(a) * r, -2.0, sin(a) * r), Vector3(_rng.randf_range(25, 45), _rng.randf_range(6, 14), _rng.randf_range(18, 30)), dune, 8, a)
	var mesa := mat(Color(0.7, 0.42, 0.28), 0.95)
	for p: Vector3 in [Vector3(-160, 0, 60), Vector3(150, 0, -90), Vector3(40, 0, 180), Vector3(-60, 0, -170)]:
		cylinder(p, 30.0, 26.0, mesa, false, 9, 24.0)
	clouds(8, 80.0, 240.0)

	# ---- ground detail, ambience and physics props
	ambient_kind = "sand"
	scatter_grass(Rect2(-59, -59, 118, 118), 1100, Color(0.45, 0.38, 0.2), Color(0.78, 0.66, 0.4), [
		Rect2(-60, -6, 120, 12), Rect2(-6.5, -60, 13, 120), Rect2(-10, -43, 20, 18), Rect2(-10, 25, 20, 18),
		Rect2(-15, -15, 30, 30), Rect2(42, -8, 14, 16), Rect2(-56, -8, 14, 16)], 0.3)
	for p in [Vector3(-12, 0, -30), Vector3(12, 0, 30), Vector3(-11, 0, -31.2), Vector3(11, 0, 31.2), Vector3(16, 0, -6), Vector3(-16, 0, 6)]:
		dynamic_prop("crate", p, Color(0.66, 0.48, 0.3))
	for p in [Vector3(8, 0, 22), Vector3(-8, 0, -22), Vector3(30, 0, 4), Vector3(-30, 0, -4), Vector3(9, 0, -46), Vector3(-9, 0, 46)]:
		dynamic_prop("barrel", p, Color(0.55, 0.36, 0.22))
	dynamic_prop("ball", Vector3(3, 0, 12), Color(0.9, 0.3, 0.2))
	dynamic_prop("ball", Vector3(-3, 0, -12), Color(0.2, 0.5, 0.9))

	# ---- gameplay markers
	spawn_area(0, Vector3(48, 0, 0), PI * 0.5)
	spawn_area(1, Vector3(-48, 0, 0), -PI * 0.5)
	zone("A", Vector3(0, 0, -34))
	zone("B", Vector3(0, 0, 0))
	zone("C", Vector3(0, 0, 34))
	core_points = [Vector3(20, 0, -29), Vector3(-20, 0, 29), Vector3(-20, 0, -31), Vector3(20, 0, 31), Vector3(0, 0, -17), Vector3(0, 0, 17)]
	relay_point = Vector3(0, 0, -26)
	uplink_point = Vector3(0, 0, 26)
	roam([Vector3(20, 0, 0), Vector3(-20, 0, 0), Vector3(0, 0, -45), Vector3(0, 0, 45), Vector3(20, 0, -18),
		Vector3(-20, 0, 18), Vector3(38, 0, -18), Vector3(-38, 0, 18), Vector3(22, 0, 40), Vector3(-22, 0, -40),
		Vector3(50, 0, -20), Vector3(-50, 0, 20), Vector3(0, 0, -8), Vector3(0, 0, 8)])
	dress({"cracks": 35, "sand": Color(0.86, 0.72, 0.5), "sand_count": 35, "stones": 45, "sacks": 10, "litter": 15, "pallets": 3, "cables": false,
		"flags": [[Vector3(-57, 0, -30), Color(0.85, 0.3, 0.2)], [Vector3(57, 0, 30), Color(0.2, 0.5, 0.75)], [Vector3(-57, 0, 30), Color(0.9, 0.75, 0.3)], [Vector3(57, 0, -30), Color(0.3, 0.6, 0.4)]],
		"birds": 5, "bird_color": Color(0.22, 0.16, 0.12)})


func _adobe(pos: Vector3, size: Vector3, c: Color, seed_i: int) -> void:
	var wall := mat(c, 0.95, 0.0, 0.0, true)
	var trim := mat(c.darkened(0.18), 0.95)
	var dark := mat(Color(0.18, 0.13, 0.1), 0.9)
	var wood := mat(Color(0.45, 0.31, 0.2), 0.9)
	block(pos, size, wall)
	# Parapet
	var top := size.y
	deco(pos + Vector3(0, top + 0.25, size.z * 0.5 - 0.15), Vector3(size.x, 0.5, 0.3), trim)
	deco(pos + Vector3(0, top + 0.25, -size.z * 0.5 + 0.15), Vector3(size.x, 0.5, 0.3), trim)
	deco(pos + Vector3(size.x * 0.5 - 0.15, top + 0.25, 0), Vector3(0.3, 0.5, size.z), trim)
	deco(pos + Vector3(-size.x * 0.5 + 0.15, top + 0.25, 0), Vector3(0.3, 0.5, size.z), trim)
	# Protruding roof beams
	for i in int(size.x / 1.5):
		var x := -size.x * 0.5 + 0.75 + i * 1.5
		deco(pos + Vector3(x, top - 0.4, size.z * 0.5 + 0.3), Vector3(0.18, 0.18, 0.7), wood)
		deco(pos + Vector3(x, top - 0.4, -size.z * 0.5 - 0.3), Vector3(0.18, 0.18, 0.7), wood)
	# Doors and windows on the long faces
	for face: float in [1.0, -1.0]:
		deco(pos + Vector3(size.x * 0.15 * face, 1.1, size.z * 0.5 * face + 0.04 * face), Vector3(1.2, 2.2, 0.08), dark)
		deco(pos + Vector3(size.x * 0.15 * face, 2.3, size.z * 0.5 * face + 0.06 * face), Vector3(1.5, 0.2, 0.12), wood)
		for w: float in [-0.3, 0.42]:
			deco(pos + Vector3(size.x * w, 2.4, size.z * 0.5 * face + 0.04 * face), Vector3(0.8, 0.9, 0.08), dark)
			if size.y > 5.5:
				deco(pos + Vector3(size.x * w, 4.6, size.z * 0.5 * face + 0.04 * face), Vector3(0.8, 0.9, 0.08), dark)
	for face: float in [1.0, -1.0]:
		deco(pos + Vector3(size.x * 0.5 * face + 0.04 * face, 2.4, 0), Vector3(0.08, 0.9, 0.8), dark)
	# Some houses get a second storey or an awning
	if seed_i % 3 == 0 and size.x > 7.0:
		var up := Vector3(size.x * 0.45, 2.6, size.z * 0.5)
		block(pos + Vector3(-size.x * 0.25, size.y, -size.z * 0.2), up, wall)
	if seed_i % 4 == 1:
		var aw := mat([Color(0.8, 0.25, 0.2), Color(0.2, 0.45, 0.75), Color(0.9, 0.7, 0.2)][seed_i % 3], 0.9)
		deco(pos + Vector3(0, 2.8, size.z * 0.5 + 0.8), Vector3(size.x * 0.5, 0.08, 1.6), aw, 0.0, -0.25)


func _stall(pos: Vector3, c: Color, rot_y: float) -> void:
	var wood := mat(Color(0.5, 0.35, 0.22), 0.9)
	var cloth := mat(c, 0.9)
	var b := Basis.from_euler(Vector3(0, rot_y, 0))
	block(pos, Vector3(2.6, 0.9, 1.2), wood, rot_y)
	for x: float in [-1.2, 1.2]:
		for z: float in [-0.55, 0.55]:
			deco(pos + b * Vector3(x, 1.25, z), Vector3(0.1, 2.5, 0.1), wood, rot_y)
	deco(pos + b * Vector3(0, 2.55, 0), Vector3(3.0, 0.08, 1.8), cloth, rot_y, 0.12)
	deco(pos + b * Vector3(-0.6, 1.05, 0), Vector3(0.6, 0.3, 0.5), mat(Color(0.9, 0.55, 0.2)), rot_y)
	deco(pos + b * Vector3(0.5, 1.05, 0.1), Vector3(0.5, 0.25, 0.4), mat(Color(0.4, 0.65, 0.25)), rot_y)


func _cactus(pos: Vector3) -> void:
	var m := mat(Color(0.3, 0.55, 0.3), 0.85)
	cylinder(pos, 0.3, 3.2, m, true, 7)
	cylinder(pos + Vector3(0.55, 1.2, 0), 0.18, 1.2, m, false, 6)
	deco(pos + Vector3(0.35, 1.25, 0), Vector3(0.5, 0.3, 0.3), m)
	cylinder(pos + Vector3(-0.5, 1.6, 0), 0.16, 0.9, m, false, 6)
	deco(pos + Vector3(-0.32, 1.65, 0), Vector3(0.4, 0.28, 0.28), m)


func _arch(pos: Vector3, rot_y: float) -> void:
	var m := mat(Color(0.8, 0.62, 0.45), 0.95)
	var b := Basis.from_euler(Vector3(0, rot_y, 0))
	block(pos + b * Vector3(-4.5, 0, 0), Vector3(1.2, 5.5, 1.2), m, rot_y)
	block(pos + b * Vector3(4.5, 0, 0), Vector3(1.2, 5.5, 1.2), m, rot_y)
	box(pos + Vector3(0, 6.0, 0), Vector3(10.2, 1.0, 1.4) if absf(sin(rot_y)) < 0.5 else Vector3(1.4, 1.0, 10.2), m)
	cone(pos + Vector3(0, 6.5, 0), 1.0, 1.2, mat(Color(0.65, 0.32, 0.22)), 4)
