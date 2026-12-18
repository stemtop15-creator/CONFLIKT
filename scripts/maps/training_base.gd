extends MapBase
## MAP 4 — BASE (sports training campus)
## Central field with a running track, obstacle course, observation tower
## with ramps, training halls, bleachers and dormitory blocks.

var _rng := RandomNumberGenerator.new()


func build() -> void:
	map_title = "BASE"
	surface = "grass"
	raised_surface = "metal"
	ambience = "amb_base"
	bounds = Rect2(-60, -60, 120, 120)
	_rng.seed = 404
	setup_environment({
		"sky_top": Color(0.2, 0.5, 0.92), "sky_horizon": Color(0.75, 0.86, 0.95),
		"ground_bottom": Color(0.25, 0.32, 0.22), "sun_rot": Vector3(-42, 150, 0),
		"sun_color": Color(1.0, 0.97, 0.9), "sun_energy": 1.3, "fog_color": Color(0.75, 0.85, 0.95),
		"fog_density": 0.0035, "ambient": 0.85, "exposure": 1.0, "saturation": 1.12,
	})
	var grass := mat(Color(0.34, 0.58, 0.27), 0.95, 0.0, 0.0, true)
	var field := mat(Color(0.3, 0.62, 0.3), 0.95, 0.0, 0.0, true)
	var track := mat(Color(0.72, 0.32, 0.24), 0.9, 0.0, 0.0, true)
	var concrete := mat(Color(0.65, 0.65, 0.63), 0.9, 0.0, 0.0, true)
	var white := mat(Color(0.95, 0.95, 0.95), 0.7)
	horizon_ground(Color(0.32, 0.52, 0.26))
	play_floor(grass)

	# ---- central field and running track (zone B)
	stripe(Vector3(0, 0, 0), Vector3(30, 0.03, 18), field)
	var seg := 40
	for i in seg:
		var a := i * TAU / seg
		var p := Vector3(cos(a) * 21.0, 0, sin(a) * 13.5)
		var a2 := (i + 1) * TAU / seg
		var p2 := Vector3(cos(a2) * 21.0, 0, sin(a2) * 13.5)
		var mid := (p + p2) * 0.5
		var yaw := atan2(p2.x - p.x, p2.z - p.z)
		stripe(mid, Vector3(4.5, 0.04, p.distance_to(p2) + 0.4), track, yaw)
		stripe(mid + (mid.normalized() * 0.0), Vector3(0.1, 0.05, p.distance_to(p2) + 0.4), white, yaw)
	stripe(Vector3(0, 0, 0), Vector3(0.2, 0.05, 18), white)
	torus(Vector3(0, 0.03, 0), 2.8, 3.0, white)

	# ---- concrete paths to both spawns
	stripe(Vector3(0, 0, 37), Vector3(6, 0.03, 26), concrete)
	stripe(Vector3(0, 0, -37), Vector3(6, 0.03, 26), concrete)

	# ---- bleachers on both sides of the field
	var seat := mat(Color(0.7, 0.72, 0.75), 0.6, 0.4)
	var seat_c := [mat(Color(0.2, 0.45, 0.9), 0.6), mat(Color(0.9, 0.3, 0.25), 0.6)]
	for s: float in [-1.0, 1.0]:
		for step in 3:
			var p := Vector3((28.0 + step * 1.2) * s, 0, 0)
			block(p, Vector3(1.2, 0.6 + step * 0.6, 14), seat)
			deco(p + Vector3(0, 0.62 + step * 0.6, 0), Vector3(1.0, 0.05, 13.6), seat_c[0 if s < 0 else 1])
		deco(Vector3(31.5 * s, 4.5, 0), Vector3(0.2, 0.2, 14), seat)
		for z: float in [-7.0, 7.0]:
			cylinder(Vector3(31.5 * s, 0, z), 0.12, 4.5, seat, true, 6)
		deco(Vector3(30.5 * s, 4.6, 0), Vector3(3.0, 0.1, 14.5), mat(Color(0.95, 0.95, 0.97), 0.6), 0.0, 0.0, 0.08 * s)

	# ---- obstacle course (west) and its mirror (east)
	var wood := mat(Color(0.6, 0.45, 0.28), 0.9)
	var wall_m := mat(Color(0.82, 0.8, 0.75), 0.85)
	var tire := mat(Color(0.1, 0.1, 0.11), 0.9)
	for s: float in [-1.0, 1.0]:
		var x0 := -46.0 * s
		# low hurdles (jump over), tall cover walls, tire field, balance beams
		for i in 4:
			block(Vector3(x0, 0, (-14.0 + i * 6.0) * s), Vector3(5.0, 0.75, 0.3), wood)
		for i in 3:
			block(Vector3(x0 + 7.0 * s, 0, (-10.0 + i * 8.0) * s), Vector3(4.0, 2.4, 0.5), wall_m)
		for tx in 3:
			for tz in 3:
				var tp := Vector3(x0 - 6.0 * s + tx * 1.3, 0, (14.0 + tz * 1.3) * s)
				torus(tp + Vector3(0, 0.18, 0), 0.3, 0.55, tire)
		collider_box(_xf(Vector3(x0 - 6.0 * s + 1.3, 0.15, (14.0 + 1.3) * s)), Vector3(4.0, 0.3, 4.0))
		for i in 2:
			block(Vector3(x0 + (2.0 + i * 3.0) * s, 0, 22.0 * s), Vector3(0.4, 0.5, 6.0), wood)
		# climbing frame
		var frame := mat(Color(0.35, 0.37, 0.4), 0.5, 0.6)
		for fx: float in [-1.5, 1.5]:
			cylinder(Vector3(x0 + fx, 0, -24.0 * s), 0.1, 4.0, frame, true, 6)
		deco(Vector3(x0, 4.0, -24.0 * s), Vector3(3.2, 0.12, 0.12), frame)
		for r in 5:
			deco(Vector3(x0, 0.6 + r * 0.7, -24.0 * s), Vector3(3.0, 0.06, 0.06), frame)

	# ---- observation towers with ramps (mirrored)
	for s: float in [1.0, -1.0]:
		var tp := Vector3(36, 0, -30) * s
		var steel := mat(Color(0.45, 0.47, 0.5), 0.5, 0.6)
		var deck := mat(Color(0.55, 0.42, 0.3), 0.85)
		for lx: float in [-2.0, 2.0]:
			for lz: float in [-2.0, 2.0]:
				cylinder(tp + Vector3(lx, 0, lz), 0.18, 4.0, steel, true, 6)
		box(tp + Vector3(0, 3.85, 0), Vector3(5.0, 0.3, 5.0), deck)
		ramp(tp + Vector3(0, 0, 7.4 * s) , 2.2, 10.0, 4.0, deck, 0.0 if s > 0 else PI)
		# railings
		deco(tp + Vector3(0, 4.55, -2.45 * s), Vector3(5.0, 0.1, 0.1), steel)
		deco(tp + Vector3(2.45, 4.55, 0), Vector3(0.1, 0.1, 5.0), steel)
		deco(tp + Vector3(-2.45, 4.55, 0), Vector3(0.1, 0.1, 5.0), steel)
		cylinder(tp + Vector3(0, 4.0, 0), 0.08, 3.0, steel, false, 5)
		deco(tp + Vector3(0, 7.2, 0), Vector3(2.8, 0.15, 2.8), mat(Color(0.9, 0.9, 0.92), 0.6))

	# ---- training halls (walk-in) and dormitories
	var hall_wall := mat(Color(0.78, 0.8, 0.84), 0.6, 0.2)
	var hall_roof := mat(Color(0.3, 0.42, 0.55), 0.5, 0.4)
	for s: float in [1.0, -1.0]:
		var hp := Vector3(-30, 0, -40) * s
		hollow_building(hp, Vector3(18, 7, 12), hall_wall, hall_roof, [
			{"side": 0 if s > 0 else 2, "offset": 0.0, "width": 6.0},
			{"side": 1 if s > 0 else 3, "offset": 0.0, "width": 4.0},
			{"side": 3 if s > 0 else 1, "offset": 0.0, "width": 4.0}])
		deco(hp + Vector3(0, 5.5, 6.05 * s), Vector3(18, 0.8, 0.08), mat(Color(0.95, 0.6, 0.15), 0.6))
		var mats_m := mat(Color(0.25, 0.4, 0.75), 0.9)
		block(hp + Vector3(-5, 0, 0), Vector3(3, 0.3, 4), mats_m)
		block(hp + Vector3(5, 0, -2 * s), Vector3(3, 0.3, 4), mats_m)
		var ol := OmniLight3D.new()
		ol.light_energy = 1.4
		ol.omni_range = 12.0
		ol.position = hp + Vector3(0, 6.0, 0)
		add_child(ol)
		var dorm := mat(Color(0.86, 0.82, 0.72), 0.85)
		building(Vector3(46, 0, 44) * s + Vector3(0, 0, 0), Vector3(12, 7, 9), dorm, glass_mat(Color(0.3, 0.45, 0.6), 0.15), {"trim": mat(Color(0.5, 0.35, 0.25))})
		building(Vector3(-46, 0, 46) * s, Vector3(10, 6, 8), dorm, glass_mat(Color(0.3, 0.45, 0.6), 0.15), {"trim": mat(Color(0.3, 0.45, 0.35))})
		container(Vector3(20, 0, -42) * s, PI * 0.5, Color(0.25, 0.5, 0.75) if s > 0 else Color(0.85, 0.35, 0.25))
		container(Vector3(-20, 0, 24) * s, 0.0, Color(0.9, 0.75, 0.2))

	# ---- flag poles, trees, benches
	for s: float in [-1.0, 1.0]:
		for i in 3:
			var fp := Vector3((-8.0 + i * 8.0), 0, 28.0 * s)
			cylinder(fp, 0.08, 8.0, mat(Color(0.85, 0.85, 0.88), 0.3, 0.8), true, 6)
			var fc: Color = [Color(0.2, 0.5, 1.0), Color(0.95, 0.95, 0.95), Color(1.0, 0.3, 0.25)][i]
			deco(fp + Vector3(0.9, 7.2, 0), Vector3(1.7, 1.0, 0.04), mat(fc, 0.8))
	for p: Vector3 in [Vector3(-56, 0, -10), Vector3(56, 0, 10), Vector3(-56, 0, 10), Vector3(56, 0, -10), Vector3(-25, 0, 52),
			Vector3(25, 0, -52), Vector3(-12, 0, 52), Vector3(12, 0, -52), Vector3(-54, 0, 30), Vector3(54, 0, -30),
			Vector3(25, 0, 52), Vector3(-25, 0, -52)]:
		tree(p, _rng.randf_range(5.0, 7.0), _rng.randi() % 2)
	for p: Vector3 in [Vector3(-12, 0, 18), Vector3(12, 0, -18)]:
		bench(p, 0.0)
	for p: Vector3 in [Vector3(-18, 0, -8), Vector3(18, 0, 8), Vector3(-10, 0, -20), Vector3(10, 0, 20)]:
		crate(p, 1.2, 0.3)

	# ---- perimeter hedge and hills
	var hedge := mat(Color(0.2, 0.42, 0.2), 0.95)
	for s: float in [-1.0, 1.0]:
		block(Vector3(0, 0, 59.4 * s), Vector3(120, 1.6, 1.2), hedge)
		block(Vector3(59.4 * s, 0, 0), Vector3(1.2, 1.6, 120), hedge)
	var hill := mat(Color(0.3, 0.5, 0.25), 0.95, 0.0, 0.0, true)
	for i in 16:
		var a := i * TAU / 16.0
		var r := _rng.randf_range(90, 150)
		blob(Vector3(cos(a) * r, -6.0, sin(a) * r), Vector3(_rng.randf_range(30, 50), _rng.randf_range(14, 26), _rng.randf_range(25, 40)), hill, 8, a)
		for t in 3:
			tree(Vector3(cos(a) * (r - 30) + _rng.randf_range(-8, 8), 0, sin(a) * (r - 30) + _rng.randf_range(-8, 8)), _rng.randf_range(6, 9), 1)
	clouds(14, 75.0, 230.0)

	# ---- ground detail, ambience and physics props
	ambient_kind = "leaves"
	scatter_grass(Rect2(-59, -59, 118, 118), 5200, Color(0.2, 0.38, 0.15), Color(0.5, 0.75, 0.3), [
		Rect2(-26, -18, 52, 36), Rect2(-3.5, 18, 7, 34), Rect2(-3.5, -52, 7, 34), Rect2(-8, 42, 16, 14), Rect2(-8, -56, 16, 14)], 0.36)
	for p in [Vector3(-6, 0, 4), Vector3(6, 0, -4), Vector3(0, 0, 8), Vector3(0, 0, -8)]:
		dynamic_prop("ball", p, [Color(0.95, 0.95, 0.95), Color(0.95, 0.6, 0.15), Color(0.2, 0.5, 0.95), Color(0.95, 0.3, 0.25)][int(absf(p.x + p.z * 2.0)) % 4])
	for i in 6:
		var a := i * TAU / 6.0
		dynamic_prop("cone", Vector3(cos(a) * 21.0, 0, sin(a) * 13.5), Color(1.0, 0.5, 0.1))
	for p in [Vector3(-24, 0, -34), Vector3(24, 0, 34), Vector3(-25.2, 0, -34.5), Vector3(25.2, 0, 34.5), Vector3(-44, 0, 6), Vector3(44, 0, -6)]:
		dynamic_prop("crate", p)

	# ---- gameplay markers
	spawn_area(0, Vector3(0, 0, 48), 0.0)
	spawn_area(1, Vector3(0, 0, -48), PI)
	zone("A", Vector3(-30, 0, -18))
	zone("B", Vector3(0, 0, 0))
	zone("C", Vector3(30, 0, 18))
	core_points = [Vector3(-20, 0, -32), Vector3(20, 0, 32), Vector3(-38, 0, 6), Vector3(38, 0, -6), Vector3(-12, 0, 10), Vector3(12, 0, -10)]
	relay_point = Vector3(-17, 0, 0)
	uplink_point = Vector3(17, 0, 0)
	roam([Vector3(-30, 0, 30), Vector3(30, 0, -30), Vector3(-46, 0, 0), Vector3(46, 0, 0), Vector3(0, 0, 20),
		Vector3(0, 0, -20), Vector3(-14, 0, 40), Vector3(14, 0, -40), Vector3(-48, 0, -30), Vector3(48, 0, 30),
		Vector3(-15, 0, -15), Vector3(15, 0, 15)])
	dress({"cracks": 12, "leaves": 22, "litter": 12, "stones": 15, "cables": false,
		"flags": [[Vector3(-56, 0, -56), Game.team_color(0)], [Vector3(56, 0, 56), Game.team_color(1)], [Vector3(-56, 0, 56), Color(0.95, 0.95, 0.95)], [Vector3(56, 0, -56), Color(0.95, 0.95, 0.95)]],
		"birds": 6})
