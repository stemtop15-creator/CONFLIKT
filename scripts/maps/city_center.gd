extends MapBase
## MAP 3 — CITY CENTER
## Evening downtown: glass towers with lit windows, two avenues crossing at
## a central plaza, a park, a parking lot, sidewalks and street lamps.

var _rng := RandomNumberGenerator.new()


func build() -> void:
	map_title = "CITY CENTER"
	surface = "concrete"
	raised_surface = "concrete"
	ambience = "amb_city"
	bounds = Rect2(-60, -60, 120, 120)
	_rng.seed = 303
	setup_environment({
		"sky_top": Color(0.12, 0.16, 0.38), "sky_horizon": Color(0.95, 0.55, 0.42),
		"ground_bottom": Color(0.1, 0.1, 0.14), "sun_rot": Vector3(-14, -120, 0),
		"sun_color": Color(1.0, 0.62, 0.42), "sun_energy": 0.95, "fog_color": Color(0.55, 0.42, 0.55),
		"fog_density": 0.006, "ambient": 0.7, "exposure": 1.1, "glow": 0.9, "saturation": 1.15, "sky_energy": 0.9,
	})
	var asphalt := mat(Color(0.16, 0.16, 0.18), 0.85, 0.0, 0.0, true)
	var sidewalk := mat(Color(0.58, 0.58, 0.6), 0.9, 0.0, 0.0, true)
	var paint := mat(Color(0.95, 0.95, 0.92), 0.6)
	var yellow := mat(Color(0.95, 0.78, 0.2), 0.6)
	horizon_ground(Color(0.22, 0.22, 0.24))
	play_floor(sidewalk)
	# Avenues (z = 0 and x = 0)
	stripe(Vector3(0, 0, 0), Vector3(120, 0.02, 12), asphalt)
	stripe(Vector3(0, 0, 0), Vector3(12, 0.03, 120), asphalt)
	for i in 11:
		var t := -50.0 + i * 10.0
		if absf(t) > 10.0:
			stripe(Vector3(t, 0.02, 0), Vector3(3.5, 0.05, 0.2), yellow)
			stripe(Vector3(0, 0.02, t), Vector3(0.2, 0.05, 3.5), yellow)
	# Crosswalks around the central plaza
	for i in 6:
		var o := -5.0 + i * 2.0
		for s: float in [-1.0, 1.0]:
			stripe(Vector3(o, 0.03, 8.0 * s), Vector3(1.0, 0.06, 3.0), paint)
			stripe(Vector3(8.0 * s, 0.03, o), Vector3(3.0, 0.06, 1.0), paint)
	# Raised curbs along the avenues
	var curb := mat(Color(0.7, 0.7, 0.72), 0.8)
	for s: float in [-1.0, 1.0]:
		for seg: Vector2 in [Vector2(-60, -10), Vector2(10, 60)]:
			var mid := (seg.x + seg.y) * 0.5
			var length := seg.y - seg.x
			block(Vector3(mid, 0, 6.15 * s), Vector3(length, 0.15, 0.3), curb)
			block(Vector3(6.15 * s, 0, mid), Vector3(0.3, 0.15, length), curb)
	# Central plaza: planter ring + abstract sculpture (zone B)
	var planter := mat(Color(0.45, 0.46, 0.5), 0.7)
	cylinder(Vector3(0, 0, 0), 1.8, 0.7, planter, true, 12)
	blob(Vector3(0, 1.0, 0), Vector3(1.4, 0.6, 1.4), mat(Color(0.3, 0.55, 0.3), 0.9), 8)
	deco(Vector3(0, 3.0, 0), Vector3(0.5, 3.6, 0.5), mat(Color(0.85, 0.85, 0.9), 0.2, 0.9), 0.4, 0.2)
	deco(Vector3(0, 4.4, 0), Vector3(1.6, 0.25, 0.25), emissive(Color(0.3, 0.9, 1.0), 3.0), 0.4)

	# ---- towers (rotational symmetry around the centre)
	var tower_specs := [
		[Vector3(-20, 0, -22), Vector3(15, 38, 13), Color(0.32, 0.36, 0.45)],
		[Vector3(-44, 0, -20), Vector3(10, 24, 12), Color(0.55, 0.5, 0.46)],
		[Vector3(-20, 0, -46), Vector3(14, 30, 10), Color(0.4, 0.42, 0.5)],
		[Vector3(50, 0, -50), Vector3(12, 20, 12), Color(0.62, 0.58, 0.52)],
	]
	var lit := [glass_mat(Color(1.0, 0.85, 0.55), 1.6), glass_mat(Color(0.55, 0.8, 1.0), 1.3), glass_mat(Color(0.18, 0.24, 0.34), 0.1)]
	for i in tower_specs.size():
		var t: Array = tower_specs[i]
		for s: float in [1.0, -1.0]:
			var p: Vector3 = t[0] * s
			var wall := mat(t[2] if s > 0 else (t[2] as Color).lightened(0.08), 0.5, 0.25)
			building(p, t[1], wall, lit[(i + (0 if s > 0 else 1)) % 3], {"floor_h": 3.4, "spacing": 2.2, "win_w": 1.6, "win_h": 2.0, "trim": mat(Color(0.2, 0.22, 0.26), 0.4, 0.5)})
			# lobby canopy and rooftop beacon
			deco(p + Vector3(0, 4.0, (t[1].z * 0.5 + 1.0) * (1.0 if s > 0 else -1.0)), Vector3(t[1].x * 0.5, 0.25, 2.0), mat(Color(0.15, 0.16, 0.2), 0.4, 0.6))
			deco(p + Vector3(0, t[1].y + 1.6, 0), Vector3(0.4, 2.4, 0.4), mat(Color(0.3, 0.3, 0.32)))
			deco(p + Vector3(0, t[1].y + 2.9, 0), Vector3(0.5, 0.3, 0.5), emissive(Color(1.0, 0.2, 0.2), 4.0))

	# ---- park (zone A, south-west)
	var grass := mat(Color(0.28, 0.5, 0.25), 0.95, 0.0, 0.0, true)
	var path_m := mat(Color(0.7, 0.62, 0.5), 0.95)
	stripe(Vector3(-32, 0, 32), Vector3(42, 0.04, 42), grass)
	stripe(Vector3(-32, 0, 32), Vector3(3.0, 0.06, 42), path_m)
	stripe(Vector3(-32, 0, 32), Vector3(42, 0.06, 3.0), path_m)
	for p: Vector3 in [Vector3(-46, 0, 18), Vector3(-18, 0, 46), Vector3(-28, 0, 50), Vector3(-15, 0, 22), Vector3(-44, 0, 32),
			Vector3(-32, 0, 46), Vector3(-24, 0, 40), Vector3(-40, 0, 24), Vector3(-52, 0, 30), Vector3(-15, 0, 34)]:
		tree(p, _rng.randf_range(4.5, 6.5), _rng.randi() % 2)
	for p: Vector3 in [Vector3(-26, 0, 33.5), Vector3(-38, 0, 30.5)]:
		bench(p, 0.0 if p.z > 32 else PI)
	# Hedges
	var hedge := mat(Color(0.22, 0.42, 0.2), 0.95)
	block(Vector3(-28, 0, 22), Vector3(6, 1.1, 1.0), hedge)
	block(Vector3(-36, 0, 42), Vector3(6, 1.1, 1.0), hedge)
	block(Vector3(-42, 0, 28), Vector3(1.0, 1.1, 6), hedge)
	block(Vector3(-22, 0, 36), Vector3(1.0, 1.1, 6), hedge)
	# Mirror: small plaza with trees in the north-east next to the parking
	for p: Vector3 in [Vector3(46, 0, -18), Vector3(18, 0, -46)]:
		tree(p, 5.5, 0)

	# ---- parking lot (zone C, north-east)
	stripe(Vector3(30, 0, -30), Vector3(34, 0.04, 30), asphalt)
	for row: float in [-21.0, -39.0]:
		for i in 9:
			stripe(Vector3(16 + i * 3.4, 0.03, row), Vector3(0.15, 0.05, 5.0), paint)
	var car_colors := [Color(0.85, 0.15, 0.15), Color(0.9, 0.9, 0.92), Color(0.15, 0.2, 0.3), Color(0.2, 0.45, 0.8), Color(0.25, 0.25, 0.27), Color(0.9, 0.7, 0.2)]
	var spots := [17.7, 24.5, 34.7, 41.5]
	for i in spots.size():
		car(Vector3(spots[i], 0, -21), 0.0, car_colors[i % car_colors.size()])
		car(Vector3(spots[(i + 1) % 4] + 3.4 * (1 if i % 2 == 0 else 0), 0, -39), PI, car_colors[(i + 3) % car_colors.size()])
	# Mirror parking cars along the south-west avenue edge
	for i in 3:
		car(Vector3(-18 - i * 7.0, 0, 9.5), PI * 0.5, car_colors[(i + 2) % car_colors.size()])
		car(Vector3(18 + i * 7.0, 0, -9.5), -PI * 0.5, car_colors[(i + 4) % car_colors.size()])
	# Bus stops
	for s: float in [1.0, -1.0]:
		var bp := Vector3(-30 * s, 0, -8.5 * s)
		block(bp + Vector3(0, 0, -0.9 * s), Vector3(4.0, 2.5, 0.12), glass_mat(Color(0.5, 0.7, 0.85)))
		deco(bp + Vector3(0, 2.6, 0), Vector3(4.4, 0.12, 2.0), mat(Color(0.2, 0.22, 0.26), 0.4, 0.6))
		bench(bp + Vector3(0, 0, -0.4 * s), 0.0 if s > 0 else PI)
	# Street lamps (a few real lights) and traffic lights
	var light_spots := [Vector3(-9, 0, -9), Vector3(9, 0, 9), Vector3(-9, 0, 9), Vector3(9, 0, -9)]
	for p in light_spots:
		lamp_post(p, true)
	for p: Vector3 in [Vector3(-30, 0, 8.5), Vector3(30, 0, -8.5), Vector3(8.5, 0, 30), Vector3(-8.5, 0, -30), Vector3(-45, 0, 8.5), Vector3(45, 0, -8.5)]:
		lamp_post(p, false)
	for p: Vector3 in [Vector3(-7, 0, -7.2), Vector3(7, 0, 7.2)]:
		cylinder(p, 0.1, 4.0, mat(Color(0.2, 0.2, 0.22), 0.5, 0.6), true, 6)
		deco(p + Vector3(0, 4.3, 0), Vector3(0.4, 1.1, 0.4), mat(Color(0.1, 0.1, 0.1)))
		deco(p + Vector3(0, 4.6, 0.21), Vector3(0.22, 0.22, 0.04), emissive(Color(1, 0.2, 0.15), 3.0))
		deco(p + Vector3(0, 4.0, 0.21), Vector3(0.22, 0.22, 0.04), emissive(Color(0.2, 1, 0.4), 3.0))
	for p: Vector3 in [Vector3(-14, 0, -8), Vector3(14, 0, 8), Vector3(-8, 0, 14), Vector3(8, 0, -14)]:
		cylinder(p, 0.3, 0.9, mat(Color(0.25, 0.45, 0.3), 0.6, 0.3), true, 8)

	# ---- skyline outside the arena
	var far_m := [mat(Color(0.25, 0.27, 0.35)), mat(Color(0.35, 0.33, 0.38)), mat(Color(0.2, 0.22, 0.28))]
	var far_lit := glass_mat(Color(1.0, 0.85, 0.55), 1.4)
	for i in 34:
		var a := i * TAU / 34.0 + _rng.randf() * 0.1
		var r := _rng.randf_range(80, 130)
		var size := Vector3(_rng.randf_range(10, 20), _rng.randf_range(20, 70), _rng.randf_range(10, 20))
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		deco(p + Vector3(0, size.y * 0.5, 0), size, far_m[i % 3], a)
		for f in int(size.y / 8.0):
			deco(p + Vector3(0, 4.0 + f * 8.0, 0), Vector3(size.x + 0.1, 0.9, size.z + 0.1), far_lit, a)
	# Perimeter: low walls with hedges
	for s: float in [-1.0, 1.0]:
		block(Vector3(0, 0, 59.6 * s), Vector3(120, 1.2, 0.8), curb)
		block(Vector3(59.6 * s, 0, 0), Vector3(0.8, 1.2, 120), curb)
	clouds(7, 90.0, 250.0, Color(0.95, 0.7, 0.65))

	# ---- ground detail, ambience and physics props
	ambient_kind = "embers"
	scatter_grass(Rect2(-52.5, 11.5, 41, 41), 2600, Color(0.16, 0.32, 0.13), Color(0.42, 0.66, 0.28), [
		Rect2(-34, 11, 4, 42), Rect2(-53, 30, 42, 4)], 0.38)
	for i in 4:
		dynamic_prop("cone", Vector3(-10.5 + i * 7.0, 0, -11.5), Color(1.0, 0.45, 0.1))
		dynamic_prop("cone", Vector3(10.5 - i * 7.0, 0, 11.5), Color(1.0, 0.45, 0.1))
	dynamic_prop("ball", Vector3(-36, 0, 36), Color(0.95, 0.95, 0.95))
	dynamic_prop("ball", Vector3(-26, 0, 26), Color(0.95, 0.8, 0.2))
	for p in [Vector3(24, 0, -14), Vector3(-24, 0, 14), Vector3(38, 0, -44), Vector3(-38, 0, 44)]:
		dynamic_prop("barrel", p, Color(0.25, 0.45, 0.3))
	for p in [Vector3(14, 0, -44), Vector3(-14, 0, 44)]:
		dynamic_prop("crate", p, Color(0.6, 0.45, 0.3))

	# ---- gameplay markers
	spawn_area(0, Vector3(45, 0, 45), PI * 0.25)
	spawn_area(1, Vector3(-45, 0, -45), -PI * 0.75)
	zone("A", Vector3(-30, 0, 30))
	zone("B", Vector3(0, 0, 0))
	zone("C", Vector3(30, 0, -30))
	core_points = [Vector3(12, 0, -30), Vector3(-12, 0, 30), Vector3(30, 0, -14), Vector3(-30, 0, 14), Vector3(0, 0, -24), Vector3(0, 0, 24)]
	relay_point = Vector3(-18, 0, 18)
	uplink_point = Vector3(18, 0, -18)
	roam([Vector3(-30, 0, 0), Vector3(30, 0, 0), Vector3(0, 0, -40), Vector3(0, 0, 40), Vector3(-33, 0, 33),
		Vector3(33, 0, -33), Vector3(30, 0, 12), Vector3(-30, 0, -12), Vector3(-50, 0, 0), Vector3(50, 0, 0),
		Vector3(0, 0, -52), Vector3(0, 0, 52), Vector3(-8, 0, 30), Vector3(8, 0, -30)])
	dress({"cracks": 25, "puddles": 16, "manholes": 10, "stains": 12, "leaves": 14, "litter": 55, "tyres": 4,
		"flags": [[Vector3(-57, 0, -20), Color(0.2, 0.3, 0.6)], [Vector3(57, 0, 20), Color(0.6, 0.2, 0.25)], [Vector3(-57, 0, 20), Color(0.95, 0.8, 0.3)], [Vector3(57, 0, -20), Color(0.95, 0.8, 0.3)]],
		"birds": 8})
