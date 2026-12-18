extends MapBase
## MAP 1 — INDUSTRIAL ZONE
## Two walk-in warehouses, a container yard with ramps, a factory with a
## chimney, storage tanks, an office block and a parking lot.


func build() -> void:
	map_title = "INDUSTRIAL ZONE"
	surface = "concrete"
	raised_surface = "metal"
	ambience = "amb_industrial"
	bounds = Rect2(-60, -60, 120, 120)
	setup_environment({
		"sky_top": Color(0.3, 0.46, 0.72), "sky_horizon": Color(0.88, 0.78, 0.66),
		"ground_bottom": Color(0.3, 0.29, 0.27), "sun_rot": Vector3(-36, -42, 0),
		"sun_color": Color(1.0, 0.87, 0.7), "sun_energy": 1.25, "fog_color": Color(0.85, 0.76, 0.64),
		"fog_density": 0.0055, "ambient": 0.8, "exposure": 1.0, "saturation": 1.08,
	})
	var concrete := mat(Color(0.52, 0.52, 0.5), 0.95, 0.0, 0.0, true)
	var asphalt := mat(Color(0.17, 0.17, 0.19), 0.9, 0.0, 0.0, true)
	var paint := mat(Color(0.95, 0.75, 0.15), 0.7)
	var white_paint := mat(Color(0.9, 0.9, 0.88), 0.7)
	horizon_ground(Color(0.45, 0.44, 0.4))
	play_floor(concrete)

	# ---- roads and markings
	stripe(Vector3(0, 0, 0), Vector3(120, 0.02, 10), asphalt)
	stripe(Vector3(0, 0, 0), Vector3(10, 0.03, 120), asphalt)
	for i in 12:
		var x := -55.0 + i * 10.0
		if absf(x) > 6.0:
			stripe(Vector3(x, 0.01, 0), Vector3(4.0, 0.04, 0.25), paint)
			stripe(Vector3(0.0, 0.01, x), Vector3(0.25, 0.04, 4.0), paint)
	for side: float in [-1.0, 1.0]:
		stripe(Vector3(0, 0.02, 4.8 * side), Vector3(120, 0.05, 0.15), white_paint)
		stripe(Vector3(4.8 * side, 0.02, 0), Vector3(0.15, 0.05, 120), white_paint)
	# Hazard hatching around the yard
	for i in 8:
		stripe(Vector3(-7.5 + i * 2.1, 0.02, -13.5), Vector3(1.0, 0.05, 0.4), paint, 0.6)
		stripe(Vector3(-7.5 + i * 2.1, 0.02, 13.5), Vector3(1.0, 0.05, 0.4), paint, 0.6)

	# ---- warehouses (walk-in, zone A and C)
	var wall_a := mat(Color(0.6, 0.64, 0.68), 0.7, 0.3)
	var wall_b := mat(Color(0.7, 0.55, 0.38), 0.75, 0.2)
	var roof := mat(Color(0.28, 0.3, 0.33), 0.6, 0.4)
	hollow_building(Vector3(-36, 0, 0), Vector3(22, 8, 30), wall_a, roof, [
		{"side": 1, "offset": 0.0, "width": 7.0}, {"side": 0, "offset": -4.0, "width": 5.0},
		{"side": 2, "offset": 4.0, "width": 5.0}, {"side": 3, "offset": 0.0, "width": 4.0}])
	hollow_building(Vector3(36, 0, 0), Vector3(20, 9, 26), wall_b, roof, [
		{"side": 3, "offset": 0.0, "width": 7.0}, {"side": 0, "offset": 4.0, "width": 5.0},
		{"side": 2, "offset": -4.0, "width": 5.0}, {"side": 1, "offset": 0.0, "width": 4.0}])
	_warehouse_details(Vector3(-36, 0, 0), Vector3(22, 8, 30), Color(0.2, 0.45, 0.9))
	_warehouse_details(Vector3(36, 0, 0), Vector3(20, 9, 26), Color(0.95, 0.5, 0.15))
	# Interior props (keep zone centres free)
	var rack := mat(Color(0.25, 0.35, 0.6), 0.6, 0.5)
	var rack2 := mat(Color(0.7, 0.35, 0.15), 0.6, 0.5)
	block(Vector3(-43, 0, -8), Vector3(1.2, 3.2, 8), rack)
	block(Vector3(-29, 0, 9), Vector3(1.2, 3.2, 8), rack)
	block(Vector3(43, 0, 7), Vector3(1.2, 3.2, 7), rack2)
	block(Vector3(29, 0, -7), Vector3(1.2, 3.2, 7), rack2)
	crate(Vector3(-31, 0, -10), 1.4)
	crate(Vector3(-31, 0, -11.6), 1.2, 0.3)
	crate(Vector3(-42, 0, 10), 1.5)
	crate(Vector3(41, 0, -9), 1.4)
	crate(Vector3(31, 0, 9), 1.3, 0.5)
	for p: Vector3 in [Vector3(-36, 6.8, -7), Vector3(-36, 6.8, 7), Vector3(36, 7.8, -6), Vector3(36, 7.8, 6)]:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.92, 0.8)
		ol.light_energy = 1.6
		ol.omni_range = 14.0
		ol.position = p
		add_child(ol)
		deco(p + Vector3(0, 0.6, 0), Vector3(2.0, 0.15, 0.5), emissive(Color(1, 0.95, 0.85), 3.0))

	# ---- container yard (zone B in the middle)
	container(Vector3(-12, 0, -9), 0.0, Color(0.15, 0.4, 0.75))
	container(Vector3(12, 0, 9), 0.0, Color(0.8, 0.25, 0.18))
	container(Vector3(-10, 0, 10), PI * 0.5, Color(0.2, 0.55, 0.3))
	container(Vector3(10, 0, -10), PI * 0.5, Color(0.85, 0.6, 0.15))
	ramp(Vector3(-6, 0, -9), 2.4, 6.0, 2.6, mat(Color(0.45, 0.45, 0.47), 0.6, 0.5), PI * 0.5)
	ramp(Vector3(6, 0, 9), 2.4, 6.0, 2.6, mat(Color(0.45, 0.45, 0.47), 0.6, 0.5), -PI * 0.5)
	container(Vector3(-24, 0, -32), 0.3, Color(0.55, 0.2, 0.5), 2)
	container(Vector3(24, 0, 32), 0.3, Color(0.2, 0.5, 0.55), 2)
	container(Vector3(-16, 0, 36), PI * 0.5, Color(0.75, 0.3, 0.2), 2)
	container(Vector3(16, 0, -36), PI * 0.5, Color(0.2, 0.35, 0.7), 2)
	container(Vector3(-50, 0, 24), PI * 0.5, Color(0.9, 0.7, 0.2))
	container(Vector3(50, 0, -24), PI * 0.5, Color(0.3, 0.6, 0.3))
	container(Vector3(-46, 0, -26), 0.0, Color(0.25, 0.5, 0.8), 2)
	container(Vector3(46, 0, 26), 0.0, Color(0.8, 0.35, 0.25), 2)

	# ---- factory with chimney (north-west)
	var brick := mat(Color(0.58, 0.31, 0.24), 0.9)
	var window_dark := glass_mat(Color(0.2, 0.25, 0.3))
	building(Vector3(-30, 0, -42), Vector3(20, 12, 12), brick, window_dark, {"trim": mat(Color(0.4, 0.22, 0.18))})
	cylinder(Vector3(-35, 0, -51), 1.8, 28.0, brick, true, 12, 1.4)
	torus(Vector3(-35, 26, -51), 1.35, 1.7, mat(Color(0.2, 0.2, 0.2)))
	for i in 3:
		deco(Vector3(-24 + i * 4.0, 12.6, -42), Vector3(1.0, 1.2, 10.0), mat(Color(0.5, 0.5, 0.52), 0.5, 0.6))
	# ---- tanks (north-east)
	var tank := mat(Color(0.82, 0.83, 0.85), 0.4, 0.6)
	for p: Vector3 in [Vector3(28, 0, -44), Vector3(37, 0, -46), Vector3(46, 0, -42)]:
		cylinder(p, 3.4, 9.0, tank, true, 16)
		cone(p + Vector3(0, 9.0, 0), 3.5, 1.4, tank, 16)
		torus(p + Vector3(0, 3.0, 0), 3.35, 3.55, mat(Color(0.9, 0.55, 0.15), 0.6))
	for i in 2:
		deco(Vector3(32.5 + i * 9.0, 6.0, -45), Vector3(6.0, 0.6, 0.6), mat(Color(0.6, 0.6, 0.62), 0.5, 0.7))
	# ---- office block and parking (south-east)
	var office := mat(Color(0.78, 0.8, 0.82), 0.6)
	building(Vector3(33, 0, 44), Vector3(18, 9.5, 10), office, glass_mat(Color(0.3, 0.45, 0.6), 0.2), {"trim": mat(Color(0.3, 0.32, 0.35))})
	for i in 4:
		stripe(Vector3(12 + i * 3.0, 0.01, 40), Vector3(0.15, 0.04, 5.0), white_paint)
	car(Vector3(13.5, 0, 40), 0.0, Color(0.85, 0.85, 0.88))
	car(Vector3(19.5, 0, 40), 0.0, Color(0.2, 0.25, 0.35))
	# ---- storage sheds (south-west)
	building(Vector3(-34, 0, 44), Vector3(14, 5, 9), mat(Color(0.5, 0.55, 0.5), 0.8), window_dark, {"floor_h": 4.0})
	for i in 4:
		crate(Vector3(-22 + i * 1.6, 0, 46), 1.2, i * 0.4)
	barrier(Vector3(-20, 0, 18), 0.0)
	barrier(Vector3(20, 0, -18), 0.0)
	barrier(Vector3(-28, 0, -20), PI * 0.5)
	barrier(Vector3(28, 0, 20), PI * 0.5)
	for p: Vector3 in [Vector3(-8, 0, 24), Vector3(8, 0, -24), Vector3(-26, 0, 26), Vector3(26, 0, -26)]:
		barrel(p, Color(0.2, 0.4, 0.75))
		barrel(p + Vector3(0.75, 0, 0.2), Color(0.85, 0.3, 0.2))
	for p: Vector3 in [Vector3(-7, 0, 30), Vector3(7, 0, -30), Vector3(-22, 0, -8), Vector3(22, 0, 8)]:
		lamp_post(p)

	# ---- perimeter fence and border scenery
	var fence_m := mat(Color(0.55, 0.6, 0.62), 0.5, 0.6)
	fence(Vector3(-59.5, 0, -59.5), Vector3(59.5, 0, -59.5), fence_m, 2.6)
	fence(Vector3(-59.5, 0, 59.5), Vector3(59.5, 0, 59.5), fence_m, 2.6)
	fence(Vector3(-59.5, 0, -59.5), Vector3(-59.5, 0, 59.5), fence_m, 2.6)
	fence(Vector3(59.5, 0, -59.5), Vector3(59.5, 0, 59.5), fence_m, 2.6)
	var far_m := [mat(Color(0.55, 0.57, 0.6)), mat(Color(0.62, 0.5, 0.4)), mat(Color(0.45, 0.48, 0.5))]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 26:
		var a := i * TAU / 26.0
		var r := rng.randf_range(78, 120)
		var s := Vector3(rng.randf_range(12, 26), rng.randf_range(8, 26), rng.randf_range(12, 24))
		deco(Vector3(cos(a) * r, s.y * 0.5, sin(a) * r), s, far_m[i % 3], a)
	cylinder(Vector3(-90, 0, 60), 2.5, 40.0, brick, false, 10, 1.8)
	cylinder(Vector3(85, 0, -70), 2.5, 34.0, brick, false, 10, 1.8)
	clouds(12, 70.0, 220.0)

	# ---- ground detail, ambience and physics props
	ambient_kind = "dust"
	scatter_grass(Rect2(-59, -59, 118, 118), 1600, Color(0.25, 0.3, 0.16), Color(0.55, 0.58, 0.3), [
		Rect2(-60, -5.5, 120, 11), Rect2(-5.5, -60, 11, 120), Rect2(-47.5, -15.5, 23, 31), Rect2(25.5, -13.5, 21, 27),
		Rect2(-16, -15, 32, 30), Rect2(-8, 42, 16, 14), Rect2(-8, -56, 16, 14)], 0.32)
	for p in [Vector3(-7, 0, 16), Vector3(7, 0, -16), Vector3(-7.5, 0, 17.2), Vector3(7.5, 0, -17.2), Vector3(-34, 0, 12), Vector3(34, 0, -11)]:
		dynamic_prop("crate", p)
	for p in [Vector3(-22, 0, 6), Vector3(22, 0, -6), Vector3(-30, 0, -24), Vector3(30, 0, 24)]:
		dynamic_prop("barrel", p, Color(0.2, 0.42, 0.75) if p.x < 0 else Color(0.85, 0.32, 0.2))
	for i in 5:
		dynamic_prop("cone", Vector3(-8.5, 0, 22 + i * 2.5), Color(1.0, 0.45, 0.1))
		dynamic_prop("cone", Vector3(8.5, 0, -22 - i * 2.5), Color(1.0, 0.45, 0.1))

	# ---- gameplay markers
	spawn_area(0, Vector3(0, 0, 48), 0.0)
	spawn_area(1, Vector3(0, 0, -48), PI)
	zone("A", Vector3(-36, 0, 0))
	zone("B", Vector3(0, 0, 0))
	zone("C", Vector3(36, 0, 0))
	core_points = [Vector3(-20, 0, -22), Vector3(20, 0, 22), Vector3(20, 0, -22), Vector3(-20, 0, 22), Vector3(0, 0, -28), Vector3(0, 0, 28)]
	relay_point = Vector3(-18, 0, 0)
	uplink_point = Vector3(18, 0, 0)
	roam([Vector3(-18, 0, -20), Vector3(18, 0, 20), Vector3(-36, 0, 6), Vector3(36, 0, -6), Vector3(-50, 0, 0),
		Vector3(52, 0, 0), Vector3(0, 0, 16), Vector3(0, 0, -16), Vector3(-30, 0, 30), Vector3(30, 0, -30),
		Vector3(-12, 0, -46), Vector3(12, 0, 46), Vector3(-45, 0, 48), Vector3(45, 0, -50), Vector3(-20, 0, 8), Vector3(20, 0, -8)])
	dress({"cracks": 45, "stains": 35, "puddles": 6, "manholes": 6, "tyres": 6, "litter": 40, "stones": 20, "pallets": 8, "tyres_pile": 4,
		"flags": [[Vector3(-57, 0, -40), Color(0.95, 0.55, 0.15)], [Vector3(57, 0, 40), Color(0.95, 0.55, 0.15)], [Vector3(-57, 0, 40), Color(0.55, 0.6, 0.65)], [Vector3(57, 0, -40), Color(0.55, 0.6, 0.65)]],
		"birds": 6, "steam": [Vector3(-35, 28.5, -51), Vector3(37, 10.6, -46)]})


func _warehouse_details(pos: Vector3, size: Vector3, stripe_c: Color) -> void:
	var stripe_m := mat(stripe_c, 0.6)
	var rib := mat(Color(0.5, 0.53, 0.56), 0.6, 0.4)
	# Colour band and roof trims
	deco(pos + Vector3(0, size.y - 1.0, size.z * 0.5 + 0.03), Vector3(size.x, 0.8, 0.06), stripe_m)
	deco(pos + Vector3(0, size.y - 1.0, -size.z * 0.5 - 0.03), Vector3(size.x, 0.8, 0.06), stripe_m)
	deco(pos + Vector3(size.x * 0.5 + 0.03, size.y - 1.0, 0), Vector3(0.06, 0.8, size.z), stripe_m)
	deco(pos + Vector3(-size.x * 0.5 - 0.03, size.y - 1.0, 0), Vector3(0.06, 0.8, size.z), stripe_m)
	for i in 6:
		var z := -size.z * 0.5 + (i + 0.5) * size.z / 6.0
		deco(pos + Vector3(0, size.y + 0.55, z), Vector3(size.x + 0.4, 0.3, 0.4), rib)
	deco(pos + Vector3(0, size.y + 1.1, 0), Vector3(size.x * 0.3, 1.0, size.z * 0.8), mat(Color(0.35, 0.37, 0.4), 0.5, 0.4))
