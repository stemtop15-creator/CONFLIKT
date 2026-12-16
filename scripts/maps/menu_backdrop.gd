extends MapBase
## 3D background of the main menu: a sunset arena plaza with containers,
## a warehouse, a skyline of lit towers and a glowing capture zone.


func build() -> void:
	map_title = "MENU"
	setup_environment({
		"sky_top": Color(0.1, 0.13, 0.32), "sky_horizon": Color(1.0, 0.55, 0.38),
		"ground_bottom": Color(0.08, 0.08, 0.1), "sun_rot": Vector3(-12, 160, 0),
		"sun_color": Color(1.0, 0.6, 0.4), "sun_energy": 1.1, "fog_color": Color(0.5, 0.38, 0.5),
		"fog_density": 0.016, "ambient": 0.55, "exposure": 1.05, "glow": 1.0, "saturation": 1.2,
	})
	var concrete := mat(Color(0.32, 0.33, 0.36), 0.8, 0.0, 0.0, true)
	horizon_ground(Color(0.22, 0.22, 0.25))
	box(Vector3(0, -0.5, 0), Vector3(200, 1.0, 200), concrete)
	# Central platform
	var plat := mat(Color(0.14, 0.15, 0.19), 0.4, 0.5)
	cylinder(Vector3(0, 0, 0), 2.4, 0.25, plat, true, 8)
	torus(Vector3(0, 0.26, 0), 2.28, 2.4, emissive(Color(0.2, 0.85, 1.0), 1.4))
	cylinder(Vector3(-1.1, 0, -2.6), 1.2, 0.18, plat, true, 8)
	cylinder(Vector3(1.9, 0, -3.4), 1.2, 0.18, plat, true, 8)
	# Floor markings
	var lines := emissive(Color(0.95, 0.75, 0.2), 1.5)
	for i in 10:
		stripe(Vector3(-12 + i * 2.6, 0, 4.5), Vector3(1.2, 0.03, 0.25), lines, 0.6)
	# Containers left
	container(Vector3(-9, 0, -6), 0.35, Color(0.15, 0.4, 0.8), 2)
	container(Vector3(-14, 0, -2), 1.2, Color(0.85, 0.6, 0.15))
	container(Vector3(-11, 0, -12), 0.1, Color(0.2, 0.55, 0.35), 3)
	# Warehouse right
	building(Vector3(13, 0, -10), Vector3(12, 9, 10), mat(Color(0.5, 0.52, 0.56), 0.7, 0.3), glass_mat(Color(1.0, 0.8, 0.5), 1.5), {"rot": -0.5, "floor_h": 4.0})
	container(Vector3(8, 0, -4), -0.4, Color(0.8, 0.25, 0.18), 2)
	barrier(Vector3(5.5, 0, 1.5), -0.3)
	barrier(Vector3(-5.5, 0, 1.0), 0.4)
	crate(Vector3(-4.2, 0, -3.5), 1.1, 0.4)
	crate(Vector3(-4.0, 1.1, -3.4), 0.9, 0.1)
	crate(Vector3(4.6, 0, -1.4), 1.0, 0.7)
	lamp_post(Vector3(-6.5, 0, -1.5), true, Color(0.5, 0.8, 1.0))
	lamp_post(Vector3(6.8, 0, -2.5), true, Color(1.0, 0.6, 0.5))
	# Skyline
	var lit := glass_mat(Color(1.0, 0.82, 0.55), 1.8)
	var lit2 := glass_mat(Color(0.5, 0.8, 1.0), 1.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 22:
		var x := -70.0 + i * 6.5 + rng.randf_range(-2, 2)
		var z := -40.0 - rng.randf_range(0, 30)
		var h := rng.randf_range(14, 48)
		var w := rng.randf_range(6, 11)
		building(Vector3(x, 0, z), Vector3(w, h, w), mat(Color(0.16, 0.17, 0.24), 0.5, 0.3), lit if i % 3 else lit2, {"floor_h": 3.6, "spacing": 2.4, "roof_units": false})
		deco(Vector3(x, h + 1.4, z), Vector3(0.3, 2.0, 0.3), mat(Color(0.2, 0.2, 0.2)))
		deco(Vector3(x, h + 2.5, z), Vector3(0.4, 0.3, 0.4), emissive(Color(1.0, 0.25, 0.2), 4.0))
	clouds(10, 60.0, 180.0, Color(1.0, 0.72, 0.65))
	# Coloured rim lights for the characters
	for d in [[Vector3(-4, 3.5, 3), Color(0.25, 0.55, 1.0)], [Vector3(4, 3.5, 3), Color(1.0, 0.35, 0.3)], [Vector3(0, 4.5, -4), Color(1.0, 0.8, 0.6)]]:
		var sl := SpotLight3D.new()
		sl.light_color = d[1]
		sl.light_energy = 6.0
		sl.spot_range = 14.0
		sl.spot_angle = 32.0
		sl.position = d[0]
		add_child(sl)
		sl.look_at(Vector3(0, 1.0, 0), Vector3.UP)
