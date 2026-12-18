extends MapBase
## MAP 5 — HARBOR
## A container port at dusk: a walk-in cargo warehouse (zone A), the open
## quay with the harbour office (zone B), a container maze (zone C), two huge
## gantry cranes over the north quay, a moored cargo ship, rail tracks and a
## lighthouse on the breakwater.


func build() -> void:
	map_title = "HARBOR"
	surface = "concrete"
	raised_surface = "metal"
	ambience = "amb_harbor"
	bounds = Rect2(-60, -60, 120, 120)
	setup_environment({
		"sky_top": Color(0.22, 0.36, 0.62), "sky_horizon": Color(0.98, 0.72, 0.52),
		"ground_bottom": Color(0.2, 0.27, 0.33), "sun_rot": Vector3(-22, 128, 0),
		"sun_color": Color(1.0, 0.8, 0.6), "sun_energy": 1.15, "fog_color": Color(0.78, 0.7, 0.68),
		"fog_density": 0.005, "ambient": 0.75, "exposure": 1.05, "saturation": 1.1,
	})
	var concrete := mat(Color(0.5, 0.5, 0.49), 0.95, 0.0, 0.0, true)
	var asphalt := mat(Color(0.2, 0.2, 0.22), 0.9, 0.0, 0.0, true)
	var yellow := mat(Color(0.98, 0.78, 0.12), 0.7)
	var white_paint := mat(Color(0.9, 0.9, 0.88), 0.7)
	var steel := mat(Color(0.38, 0.4, 0.43), 0.45, 0.75)
	var rail := mat(Color(0.32, 0.3, 0.28), 0.4, 0.8)
	var sleeper := mat(Color(0.33, 0.25, 0.18), 0.95)

	# ---- sea, quay edge and breakwater (outside the playable area)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.09, 0.27, 0.36)
	water.roughness = 0.08
	water.metallic = 0.35
	_no_shadow[water] = true
	deco(Vector3(0, -1.6, -262), Vector3(900, 0.2, 400), water)
	# land only south of the quay, so the sea stays visible
	deco(Vector3(0, -0.52, 168), Vector3(700, 1.0, 460), mat(Color(0.42, 0.43, 0.42), 0.95, 0.0, 0.0, true))
	play_floor(concrete)
	# quay wall facing the sea + bollards and tyres
	deco(Vector3(0, -0.9, -61.2), Vector3(140, 1.8, 2.4), mat(Color(0.4, 0.4, 0.4), 0.95, 0.0, 0.0, true))
	for i in 12:
		var x := -55.0 + i * 10.0
		cylinder(Vector3(x, 0, -58.6), 0.32, 0.8, mat(Color(0.15, 0.15, 0.17), 0.5, 0.6), true, 8, 0.4)
		torus(Vector3(x + 5.0, -0.55, -60.1), 0.35, 0.6, mat(Color(0.08, 0.08, 0.08), 0.9), PI * 0.5)
	# breakwater and lighthouse
	deco(Vector3(110, -0.6, -110), Vector3(10, 1.4, 120), mat(Color(0.5, 0.48, 0.45), 0.95), 0.6)
	var lh := Vector3(140, 0, -160)
	blob(lh + Vector3(0, -1.0, 0), Vector3(12, 3, 12), mat(Color(0.45, 0.43, 0.4), 0.95), 8)
	cylinder(lh, 3.2, 22.0, mat(Color(0.95, 0.95, 0.93), 0.6), false, 14, 2.4)
	for i in 3:
		cylinder(lh + Vector3(0, 3.0 + i * 6.5, 0), 3.0 - i * 0.25, 2.2, mat(Color(0.85, 0.15, 0.12), 0.6), false, 14)
	cylinder(lh + Vector3(0, 22.0, 0), 2.2, 2.4, emissive(Color(1.0, 0.92, 0.6), 4.0), false, 12)
	cone(lh + Vector3(0, 24.4, 0), 2.6, 2.0, mat(Color(0.2, 0.2, 0.22), 0.5, 0.6), 12)

	# ---- moored cargo ship (north, behind the quay)
	_ship(Vector3(-8, 0, -84))

	# ---- quay surface: rails, roads, markings
	stripe(Vector3(0, 0, -50), Vector3(120, 0.02, 9), asphalt)
	stripe(Vector3(0, 0, 0), Vector3(10, 0.03, 120), asphalt)
	for z: float in [-52.2, -47.8]:
		stripe(Vector3(0, 0.03, z), Vector3(120, 0.08, 0.14), rail)
	for i in 40:
		stripe(Vector3(-58.5 + i * 3.0, 0.015, -50), Vector3(0.5, 0.05, 6.0), sleeper)
	for side: float in [-1.0, 1.0]:
		stripe(Vector3(4.8 * side, 0.02, 0), Vector3(0.15, 0.05, 120), white_paint)
	for i in 10:
		stripe(Vector3(-50 + i * 11.0, 0.02, -44.6), Vector3(5.0, 0.05, 0.3), yellow)

	# ---- two gantry cranes over the quay (legs are solid cover)
	_crane(Vector3(-24, 0, -51), Color(0.95, 0.62, 0.12))
	_crane(Vector3(24, 0, -51), Color(0.2, 0.55, 0.9))

	# ---- zone A: cargo warehouse (walk-in)
	var wall_a := mat(Color(0.52, 0.6, 0.66), 0.7, 0.3)
	var roof := mat(Color(0.26, 0.28, 0.31), 0.6, 0.4)
	hollow_building(Vector3(-36, 0, 2), Vector3(22, 8, 26), wall_a, roof, [
		{"side": 1, "offset": 0.0, "width": 7.0}, {"side": 0, "offset": 4.0, "width": 5.0},
		{"side": 2, "offset": -4.0, "width": 5.0}, {"side": 3, "offset": 0.0, "width": 4.0}])
	deco(Vector3(-36, 6.6, 15.04), Vector3(22, 1.0, 0.06), mat(Color(0.1, 0.35, 0.6), 0.6))
	deco(Vector3(-36, 6.6, -11.04), Vector3(22, 1.0, 0.06), mat(Color(0.1, 0.35, 0.6), 0.6))
	block(Vector3(-43, 0, -5), Vector3(1.2, 3.0, 8), mat(Color(0.25, 0.35, 0.6), 0.6, 0.5))
	block(Vector3(-29, 0, 9), Vector3(1.2, 3.0, 7), mat(Color(0.25, 0.35, 0.6), 0.6, 0.5))
	crate(Vector3(-30, 0, -6), 1.4)
	crate(Vector3(-41.5, 0, 9.5), 1.5, 0.4)
	for p: Vector3 in [Vector3(-36, 6.8, -5), Vector3(-36, 6.8, 8)]:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.9, 0.75)
		ol.light_energy = 1.6
		ol.omni_range = 14.0
		ol.position = p
		add_child(ol)
		deco(p + Vector3(0, 0.6, 0), Vector3(2.0, 0.15, 0.5), emissive(Color(1, 0.95, 0.85), 3.0))

	# ---- zone B: harbour office square
	var office_m := mat(Color(0.86, 0.84, 0.78), 0.75)
	building(Vector3(0, 0, 22), Vector3(12, 7.5, 7), office_m, glass_mat(Color(0.3, 0.45, 0.6), 0.25), {"trim": mat(Color(0.25, 0.32, 0.4))})
	cylinder(Vector3(4.5, 7.5, 22), 1.0, 3.0, office_m, false, 10)
	cone(Vector3(4.5, 10.5, 22), 1.3, 1.6, mat(Color(0.2, 0.42, 0.35), 0.6), 10)
	for p: Vector3 in [Vector3(-6, 0, -6), Vector3(6, 0, 6), Vector3(7, 0, -5), Vector3(-7, 0, 5)]:
		barrier(p, PI * 0.5 if absf(p.x) > 6.5 else 0.0, Color(0.95, 0.8, 0.2))
	crate(Vector3(-2.5, 0, 9.5), 1.3)
	crate(Vector3(2.5, 0, -9.5), 1.3, 0.6)

	# ---- zone C: container maze
	var cc := [Color(0.82, 0.24, 0.18), Color(0.15, 0.42, 0.75), Color(0.2, 0.55, 0.32), Color(0.9, 0.62, 0.15), Color(0.55, 0.22, 0.5), Color(0.85, 0.85, 0.82)]
	container(Vector3(28, 0, -8), 0.0, cc[0], 2)
	container(Vector3(44, 0, -8), 0.0, cc[1])
	container(Vector3(28, 0, 12), 0.0, cc[2])
	container(Vector3(44, 0, 12), 0.0, cc[3], 2)
	container(Vector3(26, 0, 2), PI * 0.5, cc[4])
	container(Vector3(47, 0, 2), PI * 0.5, cc[5])
	container(Vector3(36, 0, -16), 0.0, cc[3])
	container(Vector3(36, 0, 20), 0.0, cc[1])
	ramp(Vector3(21, 0, -8), 2.4, 6.0, 2.6, steel, PI * 0.5)
	ramp(Vector3(51, 0, 12), 2.4, 6.0, 2.6, steel, -PI * 0.5)

	# ---- container stacks along the quay and in the south yard
	container(Vector3(-46, 0, -32), 0.0, cc[1], 3)
	container(Vector3(-38, 0, -32), 0.0, cc[0], 2)
	container(Vector3(40, 0, -32), 0.0, cc[2], 3)
	container(Vector3(48, 0, -32), 0.0, cc[5], 2)
	container(Vector3(-14, 0, -30), PI * 0.5, cc[3])
	container(Vector3(14, 0, -30), PI * 0.5, cc[4])
	container(Vector3(-22, 0, 38), 0.0, cc[2], 2)
	container(Vector3(22, 0, 38), 0.0, cc[0], 2)
	container(Vector3(-44, 0, 34), PI * 0.5, cc[4])
	container(Vector3(44, 0, 34), PI * 0.5, cc[1])
	container(Vector3(-52, 0, 50), 0.0, cc[3], 2)
	container(Vector3(52, 0, 50), 0.0, cc[5], 2)
	# straddle carrier near the warehouse
	_straddle(Vector3(-16, 0, -14))
	# fuel tanks (south-east)
	var tank := mat(Color(0.86, 0.86, 0.84), 0.4, 0.6)
	for p: Vector3 in [Vector3(30, 0, 50), Vector3(38, 0, 52)]:
		cylinder(p, 3.0, 7.0, tank, true, 16)
		torus(p + Vector3(0, 2.5, 0), 2.95, 3.15, mat(Color(0.2, 0.45, 0.8), 0.6))
	# small dock shed (south-west)
	building(Vector3(-36, 0, 48), Vector3(12, 5, 8), mat(Color(0.6, 0.42, 0.32), 0.85), glass_mat(Color(0.2, 0.25, 0.3)), {"floor_h": 4.0})

	for p: Vector3 in [Vector3(-8, 0, 30), Vector3(8, 0, -24), Vector3(-24, 0, -20), Vector3(24, 0, 24), Vector3(-6, 0, -40), Vector3(6, 0, 40)]:
		lamp_post(p)
	for p: Vector3 in [Vector3(-12, 0, 18), Vector3(12, 0, -18), Vector3(-26, 0, 28), Vector3(26, 0, -24)]:
		barrel(p, Color(0.2, 0.4, 0.75))
		barrel(p + Vector3(0.75, 0, 0.2), Color(0.85, 0.3, 0.2))

	# ---- perimeter: fence on land sides, the quay edge on the sea side
	var fence_m := mat(Color(0.55, 0.6, 0.62), 0.5, 0.6)
	fence(Vector3(-59.5, 0, 59.5), Vector3(59.5, 0, 59.5), fence_m, 2.6)
	fence(Vector3(-59.5, 0, -59.5), Vector3(-59.5, 0, 59.5), fence_m, 2.6)
	fence(Vector3(59.5, 0, -59.5), Vector3(59.5, 0, 59.5), fence_m, 2.6)
	for i in 24:
		var x := -57.5 + i * 5.0
		cylinder(Vector3(x, 0, -59.7), 0.07, 1.1, steel, false, 6)
	deco(Vector3(0, 1.05, -59.7), Vector3(118, 0.08, 0.08), mat(Color(0.95, 0.75, 0.15), 0.6))
	# far scenery: warehouses and cranes on the other side of the bay
	var far_m := [mat(Color(0.5, 0.55, 0.6)), mat(Color(0.62, 0.5, 0.42)), mat(Color(0.45, 0.48, 0.52))]
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	for i in 20:
		var a := PI * 0.15 + i * PI * 0.7 / 20.0
		var r := rng.randf_range(90, 130)
		var s := Vector3(rng.randf_range(14, 26), rng.randf_range(8, 20), rng.randf_range(12, 22))
		deco(Vector3(cos(a) * r, s.y * 0.5, sin(a) * r), s, far_m[i % 3], a)
	clouds(10, 75.0, 230.0, Color(1.0, 0.85, 0.78))

	# ---- ground detail, ambience and physics props
	ambient_kind = "dust"
	scatter_grass(Rect2(-59, 30, 118, 29), 500, Color(0.25, 0.3, 0.16), Color(0.5, 0.55, 0.28), [
		Rect2(-5.5, 25, 11, 40), Rect2(-27, 33, 10, 10), Rect2(17, 33, 10, 10), Rect2(-55, 45, 7, 10), Rect2(48, 45, 8, 10),
		Rect2(-43, 43, 14, 11), Rect2(26, 46, 16, 10)], 0.3)
	for p in [Vector3(-7, 0, 14), Vector3(7, 0, -14), Vector3(-34, 0, 12), Vector3(34, 0, -2), Vector3(-18, 0, 30), Vector3(18, 0, -40)]:
		dynamic_prop("crate", p)
	for p in [Vector3(-20, 0, 4), Vector3(20, 0, -4), Vector3(-30, 0, -24), Vector3(30, 0, 26)]:
		dynamic_prop("barrel", p, Color(0.2, 0.42, 0.75) if p.x < 0 else Color(0.85, 0.32, 0.2))
	for i in 4:
		dynamic_prop("cone", Vector3(-30 + i * 3.0, 0, -41), Color(1.0, 0.45, 0.1))
		dynamic_prop("cone", Vector3(21 + i * 3.0, 0, 30), Color(1.0, 0.45, 0.1))

	# ---- gameplay markers
	spawn_area(0, Vector3(0, 0, 50), 0.0)
	spawn_area(1, Vector3(0, 0, -38), PI)
	zone("A", Vector3(-36, 0, 2))
	zone("B", Vector3(0, 0, 0))
	zone("C", Vector3(36, 0, 2))
	core_points = [Vector3(-20, 0, -24), Vector3(20, 0, 24), Vector3(20, 0, -20), Vector3(-20, 0, 24), Vector3(0, 0, -24), Vector3(0, 0, 30)]
	relay_point = Vector3(-18, 0, 8)
	uplink_point = Vector3(18, 0, -8)
	flag_points = [Vector3(-14, 0, 40), Vector3(18, 0, -22)]
	hill_points = [Vector3(0, 0, 0), Vector3(-36, 0, 2), Vector3(36, 0, 2), Vector3(-24, 0, -44), Vector3(24, 0, -44), Vector3(0, 0, 33)]
	roam([Vector3(-18, 0, -20), Vector3(18, 0, 20), Vector3(-36, 0, 8), Vector3(36, 0, -2), Vector3(-52, 0, 0),
		Vector3(54, 0, 0), Vector3(0, 0, 14), Vector3(0, 0, -16), Vector3(-30, 0, 28), Vector3(30, 0, -24),
		Vector3(-24, 0, -44), Vector3(24, 0, -44), Vector3(-46, 0, 44), Vector3(46, 0, -44), Vector3(-12, 0, 44), Vector3(12, 0, 30)])
	dress({"cracks": 30, "puddles": 16, "stains": 25, "manholes": 4, "tyres": 4, "litter": 25, "pallets": 12, "sacks": 6, "tyres_pile": 5,
		"flags": [[Vector3(-57, 0, 55), Color(0.2, 0.45, 0.62)], [Vector3(57, 0, 55), Color(0.98, 0.65, 0.2)], [Vector3(-30, 0, -57.5), Color(0.9, 0.9, 0.92)], [Vector3(30, 0, -57.5), Color(0.85, 0.2, 0.18)]],
		"birds": 12, "bird_color": Color(0.92, 0.92, 0.94), "steam": [Vector3(40, 26.6, -84)]})


## Gantry crane: four legs (solid), a portal beam, a long boom out over the water
## with a hanging spreader and a cabin.
func _crane(pos: Vector3, c: Color) -> void:
	var paint := mat(c, 0.6, 0.3)
	var dark := mat(c.darkened(0.45), 0.6, 0.3)
	for dx: float in [-5.0, 5.0]:
		for dz: float in [-6.0, 6.0]:
			block(pos + Vector3(dx, 0, dz), Vector3(1.1, 18.0, 1.1), paint)
			deco(pos + Vector3(dx, 0.4, dz), Vector3(1.6, 0.8, 1.6), dark)
		deco(pos + Vector3(dx, 9.0, 0), Vector3(0.7, 0.7, 12.0), paint)
	for dz: float in [-6.0, 6.0]:
		deco(pos + Vector3(0, 17.4, dz), Vector3(11.2, 1.2, 1.1), paint)
	deco(pos + Vector3(0, 18.6, -18), Vector3(3.2, 1.6, 54), paint)            # boom
	deco(pos + Vector3(0, 21.6, 2), Vector3(0.5, 6.0, 0.5), dark)
	for i in 8:
		deco(pos + Vector3(0, 19.6, -40 + i * 6.0), Vector3(3.4, 0.25, 0.3), dark)
	deco(pos + Vector3(1.8, 16.6, -4), Vector3(2.4, 2.2, 2.6), mat(Color(0.85, 0.85, 0.82), 0.6))
	deco(pos + Vector3(1.8, 16.8, -5.32), Vector3(2.0, 1.2, 0.05), glass_mat(Color(0.3, 0.5, 0.65), 0.3))
	# trolley, cables and a spreader holding a container above the ship
	deco(pos + Vector3(0, 17.6, -13), Vector3(3.6, 1.0, 3.0), dark)
	deco(pos + Vector3(-0.8, 13.9, -13), Vector3(0.08, 6.6, 0.08), dark)
	deco(pos + Vector3(0.8, 13.9, -13), Vector3(0.08, 6.6, 0.08), dark)
	deco(pos + Vector3(0, 10.4, -13), Vector3(6.4, 0.4, 2.6), paint)
	deco(pos + Vector3(0, 8.9, -13), Vector3(6.1, 2.6, 2.44), mat(Color(0.82, 0.24, 0.18), 0.6, 0.35))
	var warn := emissive(Color(1.0, 0.25, 0.15), 3.0)
	deco(pos + Vector3(0, 19.6, -45), Vector3(0.4, 0.4, 0.4), warn)
	deco(pos + Vector3(0, 24.8, 2), Vector3(0.4, 0.4, 0.4), warn)


## Straddle carrier: a tall portal on wheels (legs solid, top decorative).
func _straddle(pos: Vector3) -> void:
	var paint := mat(Color(0.95, 0.78, 0.15), 0.6, 0.3)
	var dark := mat(Color(0.12, 0.12, 0.14), 0.8)
	for dx: float in [-2.4, 2.4]:
		for dz: float in [-3.2, 3.2]:
			block(pos + Vector3(dx, 0, dz), Vector3(0.5, 7.5, 0.5), paint)
			cylinder(pos + Vector3(dx, 0, dz), 0.55, 0.9, dark, false, 10)
		deco(pos + Vector3(dx, 1.4, 0), Vector3(0.6, 0.6, 7.0), paint)
	deco(pos + Vector3(0, 7.7, 0), Vector3(5.6, 0.9, 7.4), paint)
	deco(pos + Vector3(0, 8.8, 2.6), Vector3(1.8, 1.4, 1.6), mat(Color(0.85, 0.85, 0.82), 0.6))


## Cargo ship moored at the quay (visual only, outside the arena).
func _ship(pos: Vector3) -> void:
	var hull := mat(Color(0.16, 0.2, 0.3), 0.6, 0.3)
	var red := mat(Color(0.6, 0.12, 0.1), 0.7)
	var deck := mat(Color(0.5, 0.42, 0.36), 0.8)
	var white := mat(Color(0.92, 0.92, 0.9), 0.6)
	deco(pos + Vector3(0, -1.0, 0), Vector3(110, 3.0, 20), red)
	deco(pos + Vector3(0, 3.5, 0), Vector3(110, 6.0, 20), hull)
	deco(pos + Vector3(-58, 3.2, 0), Vector3(8, 7.0, 14), hull, 0.0)
	deco(pos + Vector3(0, 6.55, 0), Vector3(108, 0.1, 19), deck)
	var cols := [Color(0.82, 0.24, 0.18), Color(0.15, 0.42, 0.75), Color(0.2, 0.55, 0.32), Color(0.9, 0.62, 0.15), Color(0.85, 0.85, 0.82), Color(0.55, 0.22, 0.5)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for bay in 9:
		for row in 3:
			var h := rng.randi_range(1, 4)
			for lvl in h:
				var c: Color = cols[rng.randi() % cols.size()]
				deco(pos + Vector3(-36 + bay * 7.0, 6.6 + 1.3 + lvl * 2.6, -5.5 + row * 5.5), Vector3(6.1, 2.6, 2.44), mat(c, 0.6, 0.35), PI * 0.5)
	# bridge tower at the stern
	deco(pos + Vector3(44, 13, 0), Vector3(10, 13, 16), white)
	for f in 4:
		deco(pos + Vector3(38.95, 9.0 + f * 3.0, 0), Vector3(0.05, 1.2, 14), glass_mat(Color(0.25, 0.4, 0.55), 0.4))
	deco(pos + Vector3(44, 20.5, 0), Vector3(12, 0.6, 20), white)
	cylinder(pos + Vector3(48, 20.5, 0), 1.6, 6.0, red, false, 10)
	deco(pos + Vector3(44, 24, 0), Vector3(0.3, 6, 0.3), mat(Color(0.3, 0.3, 0.32), 0.5, 0.6))
