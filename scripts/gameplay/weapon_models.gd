class_name WeaponModels
extends RefCounted
## The three detailed weapon models. Each points along local -Z with the grip at
## the origin (where the hand is). Animated parts are named so WeaponFX can find
## them: "Cell" (energy cell, ejected on reload), "Pump", "Led0..5", "Coil0..4",
## "Gauge"; the shared emissive materials are stored as metadata.



static var _templates: Dictionary = {}


## Building a detailed weapon takes several milliseconds, and bots switch
## weapons all the time. Each weapon/colour/skin is built once as a template;
## every request returns a cheap copy that shares the geometry and gets its own
## animated materials (glow, heat, coils) so weapons never flicker together.
static func build(i: int, color: Color, skin := "standard") -> Node3D:
	var key := "%d_%s_%s" % [i, color.to_html(), skin]
	if not _templates.has(key):
		_templates[key] = _build_new(i, color, skin)
	var tpl: Node3D = _templates[key]
	var copy: Node3D = tpl.duplicate()
	var tfx: WeaponFX = tpl.get_node("FX")
	var mats: Dictionary = tfx._mats.duplicate()
	var swap := {}
	for k in ["glow", "heat"]:
		if mats.has(k):
			var nm: Material = (mats[k] as Material).duplicate()
			swap[mats[k]] = nm
			mats[k] = nm
	for mi in copy.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.material_override:
			if swap.has(m3.material_override):
				m3.material_override = swap[m3.material_override]
			elif m3.name.begins_with("Coil") or m3.name.begins_with("Led") or m3.name.begins_with("Prong") or m3.name in ["Orb", "Plasma"]:
				m3.material_override = m3.material_override.duplicate()
		if m3.mesh:
			for si in m3.mesh.get_surface_count():
				var sm := m3.mesh.surface_get_material(si)
				if swap.has(sm):
					m3.set_surface_override_material(si, swap[sm])
	(copy.get_node("FX") as WeaponFX).setup(String(Weapons.def(i).id), mats, color)
	return copy


## Builds the templates in advance (loading screen), so no weapon is built mid-game.
static func prebuild(colors: Array, skins: Array) -> void:
	for c in colors:
		for sk in skins:
			for i in Weapons.DEFS.size():
				var key := "%d_%s_%s" % [i, (c as Color).to_html(), sk]
				if not _templates.has(key):
					_templates[key] = _build_new(i, c, sk)


static func _build_new(i: int, color: Color, skin := "standard") -> Node3D:
	var root := Node3D.new()
	root.name = "Weapon"
	var fx := WeaponFX.new()
	fx.name = "FX"
	root.add_child(fx)
	var b := WeaponBuilder.new(root)
	var m := {
		"polymer": WeaponBuilder.material("polymer"),
		"metal": WeaponBuilder.material("metal"),
		"dark": WeaponBuilder.material("dark"),
		"rubber": WeaponBuilder.material("rubber"),
		"paint": WeaponBuilder.material("paint", color),
		"glow": WeaponBuilder.material("glow", color),
		"heat": WeaponBuilder.material("glow", Color(1.0, 0.45, 0.15)),
		"glass": WeaponBuilder.material("glass", color.lightened(0.4)),
		"lens": WeaponBuilder.material("lens", color),
	}
	Rewards.apply_skin(m, skin, color)
	(m.heat as StandardMaterial3D).emission_energy_multiplier = 0.0
	(m.heat as StandardMaterial3D).albedo_color = Color(0.2, 0.2, 0.22)
	match Weapons.def(i).id:
		"blaster": _blaster(b, m, root)
		"scatter": _scatter(b, m, root)
		"nova": _nova(b, m, root)
		"arc": _arc(b, m, root)
		_: _rail(b, m, root)
	b.finish()
	fx.setup(Weapons.def(i).id, m, color)
	return root


## Screws in the corners and engraved panel lines on a side panel at x = xs.
static func _panel_detail(b: WeaponBuilder, m: Dictionary, xs: float, cz: float, cy: float, lz: float, ly: float) -> void:
	var sgn := signf(xs)
	for dz: float in [-1.0, 1.0]:
		for dy: float in [-1.0, 1.0]:
			b.lathe(WeaponBuilder.pv([Vector2(0.0035, 0.0015), Vector2(0.0035, -0.0015)]), m.metal,
				Transform3D(Basis.from_euler(Vector3(0, PI * 0.5, 0)), Vector3(xs + 0.0015 * sgn, cy + dy * (ly * 0.5 - 0.007), cz + dz * (lz * 0.5 - 0.008))), 8)
	b.bbox(Vector3(xs + 0.001 * sgn, cy + ly * 0.18, cz), Vector3(0.002, 0.0025, lz * 0.7), m.dark, 0.0005)
	b.bbox(Vector3(xs + 0.001 * sgn, cy - ly * 0.3, cz - lz * 0.2), Vector3(0.002, ly * 0.25, 0.0025), m.dark, 0.0005)


# ================================================================= PULSE BLASTER
static func _blaster(b: WeaponBuilder, m: Dictionary, root: Node3D) -> void:
	# Receiver: sleek polymer shell
	b.extrude(WeaponBuilder.pv([Vector2(0.13, 0.045), Vector2(0.11, 0.075), Vector2(-0.05, 0.078), Vector2(-0.085, 0.062), Vector2(-0.235, 0.058),
		Vector2(-0.25, 0.035), Vector2(-0.25, -0.028), Vector2(-0.215, -0.052), Vector2(0.07, -0.052), Vector2(0.13, -0.015)]), 0.074, m.polymer, 0.009)
	# Dark lower frame
	b.extrude(WeaponBuilder.pv([Vector2(0.09, -0.02), Vector2(0.09, -0.058), Vector2(-0.2, -0.058), Vector2(-0.215, -0.035), Vector2(-0.2, -0.02)]), 0.068, m.dark, 0.005)
	# Team paint side panels with glowing energy grooves
	for sx: float in [-1.0, 1.0]:
		b.bbox(Vector3(0.037 * sx, 0.012, -0.13), Vector3(0.006, 0.05, 0.15), m.paint, 0.003)
		_panel_detail(b, m, 0.0405 * sx, -0.13, 0.012, 0.15, 0.05)
		b.bbox(Vector3(0.041 * sx, 0.012, -0.13), Vector3(0.003, 0.009, 0.13), m.glow, 0.001)
		for k in 3:  # vents
			b.bbox(Vector3(0.0375 * sx, 0.03, 0.0 + k * 0.022), Vector3(0.004, 0.012, 0.012), m.dark, 0.001)
	# Top rail with notches
	b.bbox(Vector3(0, 0.083, -0.02), Vector3(0.03, 0.012, 0.19), m.dark, 0.003)
	for k in 8:
		b.bbox(Vector3(0, 0.0915, 0.06 - k * 0.022), Vector3(0.034, 0.006, 0.01), m.metal, 0.001)
	# Holo sight: frame, glass and reticle
	b.bbox(Vector3(0, 0.1, 0.03), Vector3(0.036, 0.012, 0.04), m.dark, 0.003)
	for sx: float in [-1.0, 1.0]:
		b.bbox(Vector3(0.016 * sx, 0.122, 0.02), Vector3(0.005, 0.04, 0.012), m.dark, 0.002)
	b.bbox(Vector3(0, 0.143, 0.02), Vector3(0.037, 0.005, 0.014), m.dark, 0.002)
	var glass := BoxMesh.new()
	glass.size = Vector3(0.028, 0.03, 0.002)
	WeaponBuilder.part(root, glass, Vector3(0, 0.124, 0.02), m.glass)
	var dot := SphereMesh.new()
	dot.radius = 0.0025
	dot.height = 0.005
	WeaponBuilder.part(root, dot, Vector3(0, 0.124, 0.018), m.glow)
	# Barrel shroud with cooling fins, heat-glowing core and muzzle
	var shroud := [Vector2(0.031, -0.235)]
	for k in 5:
		var z := -0.245 - k * 0.022
		shroud.append_array([Vector2(0.031, z), Vector2(0.025, z - 0.003), Vector2(0.025, z - 0.012), Vector2(0.031, z - 0.015)])
	shroud.append_array([Vector2(0.031, -0.36), Vector2(0.024, -0.365)])
	b.lathe(WeaponBuilder.pv(shroud), m.metal, Transform3D(Basis(), Vector3(0, 0.012, 0)))
	b.cyl_z(Vector3(0, 0.012, -0.30), 0.02, 0.13, m.heat)
	b.lathe(WeaponBuilder.pv([Vector2(0.024, -0.36), Vector2(0.027, -0.375), Vector2(0.027, -0.4), Vector2(0.017, -0.405), Vector2(0.012, -0.39)]), m.dark, Transform3D(Basis(), Vector3(0, 0.012, 0)))
	b.ring_z(Vector3(0, 0.012, -0.392), 0.018, 0.024, m.glow)
	# Grip with rubber panel and trigger guard
	b.extrude(WeaponBuilder.pv([Vector2(0.075, -0.045), Vector2(0.02, -0.045), Vector2(0.008, -0.09), Vector2(0.0, -0.16), Vector2(0.018, -0.18),
		Vector2(0.07, -0.175), Vector2(0.08, -0.12), Vector2(0.09, -0.06)]), 0.05, m.rubber, 0.008)
	b.extrude(WeaponBuilder.pv([Vector2(0.04, -0.06), Vector2(0.02, -0.06), Vector2(0.012, -0.15), Vector2(0.035, -0.15)]), 0.054, m.dark, 0.002)
	b.extrude(WeaponBuilder.pv([Vector2(0.005, -0.05), Vector2(-0.07, -0.05), Vector2(-0.075, -0.06), Vector2(-0.07, -0.108), Vector2(0.005, -0.112),
		Vector2(0.005, -0.104), Vector2(-0.062, -0.1), Vector2(-0.064, -0.058), Vector2(0.005, -0.058)]), 0.012, m.dark, 0.002)
	b.extrude(WeaponBuilder.pv([Vector2(-0.025, -0.055), Vector2(-0.035, -0.055), Vector2(-0.03, -0.09), Vector2(-0.02, -0.092)]), 0.008, m.metal, 0.002)
	# Stock stub with butt pad
	b.extrude(WeaponBuilder.pv([Vector2(0.13, 0.04), Vector2(0.2, 0.03), Vector2(0.21, -0.02), Vector2(0.13, -0.012)]), 0.05, m.dark, 0.006)
	b.bbox(Vector3(0, 0.005, 0.214), Vector3(0.052, 0.06, 0.012), m.rubber, 0.004)
	# Energy cell (animated): in front of the trigger guard
	var cell := Node3D.new()
	cell.name = "Cell"
	cell.position = Vector3(0, -0.075, -0.13)
	root.add_child(cell)
	_cell_mesh(cell, m, 0.021, 0.075)


# ================================================================= SCATTER
static func _scatter(b: WeaponBuilder, m: Dictionary, root: Node3D) -> void:
	# Heavy receiver
	b.extrude(WeaponBuilder.pv([Vector2(0.16, 0.035), Vector2(0.13, 0.08), Vector2(-0.11, 0.082), Vector2(-0.165, 0.055), Vector2(-0.165, -0.045),
		Vector2(-0.13, -0.072), Vector2(0.08, -0.072), Vector2(0.16, -0.03)]), 0.12, m.dark, 0.012)
	for sx: float in [-1.0, 1.0]:
		b.extrude(WeaponBuilder.pv([Vector2(0.1, 0.06), Vector2(-0.1, 0.062), Vector2(-0.14, 0.03), Vector2(-0.14, -0.04), Vector2(0.06, -0.05), Vector2(0.1, -0.01)]),
			0.008, m.paint, 0.003, Transform3D(Basis(), Vector3(0.059 * sx, 0, 0)))
		b.bbox(Vector3(0.064 * sx, 0.04, -0.04), Vector3(0.003, 0.008, 0.15), m.glow, 0.001)
		_panel_detail(b, m, 0.063 * sx, -0.02, 0.005, 0.2, 0.08)
		b.bbox(Vector3(0.064 * sx, -0.02, 0.06), Vector3(0.004, 0.03, 0.05), m.dark, 0.002)
	# Twin barrels with heat sinks and glowing muzzles
	for sx: float in [-1.0, 1.0]:
		var xf := Transform3D(Basis(), Vector3(0.031 * sx, 0.03, 0))
		b.lathe(WeaponBuilder.pv([Vector2(0.028, -0.16), Vector2(0.028, -0.33), Vector2(0.032, -0.335), Vector2(0.032, -0.355), Vector2(0.028, -0.36), Vector2(0.028, -0.4),
			Vector2(0.034, -0.405), Vector2(0.034, -0.43), Vector2(0.022, -0.435), Vector2(0.018, -0.42)]), m.metal, xf)
		b.cyl_z(Vector3(0.031 * sx, 0.03, -0.27), 0.022, 0.1, m.heat)
		b.ring_z(Vector3(0.031 * sx, 0.03, -0.428), 0.016, 0.022, m.glow)
	for k in 4:   # heat sink fins between the barrels
		b.bbox(Vector3(0, 0.062, -0.2 - k * 0.025), Vector3(0.1, 0.01, 0.006), m.metal, 0.001)
	# Top carry sight
	b.bbox(Vector3(0, 0.098, -0.02), Vector3(0.026, 0.03, 0.13), m.dark, 0.004)
	b.bbox(Vector3(0, 0.118, -0.06), Vector3(0.01, 0.012, 0.01), m.glow, 0.002)
	# Drum cell under the receiver with ammo LEDs (animated)
	b.lathe(WeaponBuilder.pv([Vector2(0.0, 0.02), Vector2(0.042, 0.02), Vector2(0.048, 0.01), Vector2(0.048, -0.09), Vector2(0.042, -0.1), Vector2(0.0, -0.1)]),
		m.dark, Transform3D(Basis(), Vector3(0, -0.07, -0.02)))
	var led_mesh := BoxMesh.new()
	led_mesh.size = Vector3(0.006, 0.012, 0.012)
	for k in 6:
		var led := WeaponBuilder.part(root, led_mesh, Vector3(0.049, -0.07, -0.035 - k * 0.012), m.glow)
		led.name = "Led%d" % k
	# Pump foregrip (animated)
	var pump := Node3D.new()
	pump.name = "Pump"
	root.add_child(pump)
	var pb := WeaponBuilder.new(pump)
	pb.extrude(WeaponBuilder.pv([Vector2(-0.2, 0.005), Vector2(-0.34, 0.005), Vector2(-0.35, -0.02), Vector2(-0.34, -0.05), Vector2(-0.2, -0.05), Vector2(-0.19, -0.02)]), 0.09, m.rubber, 0.01)
	for k in 5:
		pb.bbox(Vector3(0, -0.052, -0.215 - k * 0.026), Vector3(0.07, 0.006, 0.01), m.dark, 0.002)
	pb.finish(pump)
	# Grip, trigger, guard
	b.extrude(WeaponBuilder.pv([Vector2(0.09, -0.06), Vector2(0.03, -0.06), Vector2(0.015, -0.1), Vector2(0.005, -0.17), Vector2(0.025, -0.19),
		Vector2(0.08, -0.185), Vector2(0.09, -0.13), Vector2(0.105, -0.075)]), 0.056, m.rubber, 0.009)
	b.extrude(WeaponBuilder.pv([Vector2(0.01, -0.065), Vector2(-0.08, -0.065), Vector2(-0.085, -0.075), Vector2(-0.08, -0.12), Vector2(0.01, -0.124),
		Vector2(0.01, -0.116), Vector2(-0.072, -0.112), Vector2(-0.074, -0.073), Vector2(0.01, -0.073)]), 0.014, m.dark, 0.002)
	b.extrude(WeaponBuilder.pv([Vector2(-0.03, -0.07), Vector2(-0.04, -0.07), Vector2(-0.035, -0.105), Vector2(-0.025, -0.107)]), 0.008, m.metal, 0.002)
	# Stock
	b.extrude(WeaponBuilder.pv([Vector2(0.16, 0.035), Vector2(0.27, 0.02), Vector2(0.3, 0.025), Vector2(0.305, -0.07), Vector2(0.28, -0.075), Vector2(0.16, -0.03)]), 0.07, m.polymer, 0.01)
	b.bbox(Vector3(0, -0.022, 0.31), Vector3(0.074, 0.1, 0.014), m.rubber, 0.005)


# ================================================================= RAIL LANCE
static func _rail(b: WeaponBuilder, m: Dictionary, root: Node3D) -> void:
	# Receiver
	b.extrude(WeaponBuilder.pv([Vector2(0.16, 0.04), Vector2(0.12, 0.07), Vector2(-0.16, 0.07), Vector2(-0.2, 0.045), Vector2(-0.2, -0.04), Vector2(-0.17, -0.06),
		Vector2(0.08, -0.06), Vector2(0.16, -0.025)]), 0.078, m.dark, 0.01)
	for sx: float in [-1.0, 1.0]:
		b.extrude(WeaponBuilder.pv([Vector2(0.12, 0.05), Vector2(-0.15, 0.05), Vector2(-0.18, 0.02), Vector2(-0.18, -0.03), Vector2(0.1, -0.04)]),
			0.006, m.paint, 0.002, Transform3D(Basis(), Vector3(0.04 * sx, 0, 0)))
		_panel_detail(b, m, 0.043 * sx, -0.03, 0.005, 0.24, 0.07)
	# Split rails and the glowing core between them
	for sx: float in [-1.0, 1.0]:
		b.bbox(Vector3(0.024 * sx, 0.018, -0.46), Vector3(0.014, 0.036, 0.52), m.metal, 0.004)
		b.bbox(Vector3(0.024 * sx, 0.018, -0.735), Vector3(0.014, 0.05, 0.04), m.dark, 0.005, Vector3(0.35, 0, 0))
	b.bbox(Vector3(0, 0.018, -0.46), Vector3(0.006, 0.01, 0.5), m.heat, 0.001)
	b.bbox(Vector3(0, -0.012, -0.44), Vector3(0.05, 0.012, 0.46), m.dark, 0.003)
	# Coils (animated glow, charge sequence)
	for k in 5:
		var z := -0.29 - k * 0.085
		b.ring_z(Vector3(0, 0.012, z), 0.04, 0.052, m.dark)
		var coil := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.034
		tm.outer_radius = 0.041
		tm.rings = 24
		tm.ring_segments = 6
		coil.mesh = tm
		coil.name = "Coil%d" % k
		coil.position = Vector3(0, 0.012, z)
		coil.rotation.x = PI * 0.5
		coil.material_override = (m.glow as StandardMaterial3D).duplicate()
		root.add_child(coil)
	# Capacitor with charge gauge
	b.bbox(Vector3(-0.05, 0.0, -0.1), Vector3(0.03, 0.06, 0.14), m.polymer, 0.006)
	b.bbox(Vector3(-0.066, 0.0, -0.1), Vector3(0.004, 0.034, 0.11), m.dark, 0.001)
	var gauge := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.003, 0.022, 0.1)
	gauge.mesh = gm
	gauge.name = "Gauge"
	gauge.position = Vector3(-0.0685, 0.0, -0.1)
	gauge.material_override = m.glow
	root.add_child(gauge)
	# Scope with mounts and lenses
	b.lathe(WeaponBuilder.pv([Vector2(0.024, 0.05), Vector2(0.024, 0.03), Vector2(0.018, 0.02), Vector2(0.018, -0.1), Vector2(0.026, -0.11), Vector2(0.026, -0.14)]),
		m.dark, Transform3D(Basis(), Vector3(0, 0.105, 0)))
	for z: float in [-0.06, 0.0]:
		b.bbox(Vector3(0, 0.08, z), Vector3(0.03, 0.03, 0.014), m.metal, 0.003)
	var lens := CylinderMesh.new()
	lens.top_radius = 0.022
	lens.bottom_radius = 0.022
	lens.height = 0.003
	WeaponBuilder.part(root, lens, Vector3(0, 0.105, -0.141), m.lens, Vector3(PI * 0.5, 0, 0))
	WeaponBuilder.part(root, lens, Vector3(0, 0.105, 0.051), m.lens, Vector3(PI * 0.5, 0, 0))
	# Folded bipod
	for sx: float in [-1.0, 1.0]:
		b.cyl_z(Vector3(0.016 * sx, -0.026, -0.36), 0.005, 0.22, m.metal, 6)
	# Grip, trigger, guard
	b.extrude(WeaponBuilder.pv([Vector2(0.08, -0.05), Vector2(0.025, -0.05), Vector2(0.01, -0.095), Vector2(0.0, -0.165), Vector2(0.02, -0.185),
		Vector2(0.075, -0.18), Vector2(0.085, -0.125), Vector2(0.098, -0.065)]), 0.05, m.rubber, 0.008)
	b.extrude(WeaponBuilder.pv([Vector2(0.008, -0.055), Vector2(-0.07, -0.055), Vector2(-0.075, -0.065), Vector2(-0.07, -0.112), Vector2(0.008, -0.116),
		Vector2(0.008, -0.108), Vector2(-0.062, -0.104), Vector2(-0.064, -0.063), Vector2(0.008, -0.063)]), 0.012, m.dark, 0.002)
	b.extrude(WeaponBuilder.pv([Vector2(-0.025, -0.06), Vector2(-0.035, -0.06), Vector2(-0.03, -0.095), Vector2(-0.02, -0.097)]), 0.008, m.metal, 0.002)
	# Skeleton stock: top bar, lower bar, butt pad, cheek rest
	b.extrude(WeaponBuilder.pv([Vector2(0.16, 0.04), Vector2(0.36, 0.035), Vector2(0.36, 0.015), Vector2(0.16, 0.012)]), 0.03, m.dark, 0.005)
	b.extrude(WeaponBuilder.pv([Vector2(0.13, -0.03), Vector2(0.36, -0.07), Vector2(0.36, -0.09), Vector2(0.13, -0.05)]), 0.026, m.dark, 0.005)
	b.bbox(Vector3(0, -0.02, 0.365), Vector3(0.05, 0.15, 0.018), m.rubber, 0.006)
	b.bbox(Vector3(0, 0.05, 0.26), Vector3(0.04, 0.022, 0.12), m.paint, 0.006)
	# Energy cell (animated) behind the grip
	var cell := Node3D.new()
	cell.name = "Cell"
	cell.position = Vector3(0, -0.075, 0.12)
	root.add_child(cell)
	_cell_mesh(cell, m, 0.02, 0.07)


# ================================================================= NOVA LAUNCHER
static func _nova(b: WeaponBuilder, m: Dictionary, root: Node3D) -> void:
	# Fat launch tube with reinforcing rings and a flared muzzle
	b.lathe(WeaponBuilder.pv([Vector2(0.05, 0.12), Vector2(0.056, 0.1), Vector2(0.056, -0.05), Vector2(0.062, -0.06), Vector2(0.062, -0.085),
		Vector2(0.056, -0.095), Vector2(0.056, -0.24), Vector2(0.062, -0.25), Vector2(0.062, -0.275), Vector2(0.056, -0.285),
		Vector2(0.058, -0.34), Vector2(0.07, -0.37), Vector2(0.05, -0.375), Vector2(0.044, -0.35)]), m.dark, Transform3D(Basis(), Vector3(0, 0.03, 0)), 20)
	b.ring_z(Vector3(0, 0.03, -0.368), 0.048, 0.058, m.glow)
	# Team paint sleeve and chamber window (the loaded orb glows inside)
	b.lathe(WeaponBuilder.pv([Vector2(0.058, -0.1), Vector2(0.058, -0.23)]), m.paint, Transform3D(Basis(), Vector3(0, 0.03, 0)), 20, false)
	for sx: float in [-1.0, 1.0]:
		b.bbox(Vector3(0.056 * sx, 0.03, 0.02), Vector3(0.012, 0.05, 0.1), m.metal, 0.004)
		_panel_detail(b, m, 0.06 * sx, -0.165, 0.03, 0.12, 0.04)
	b.bbox(Vector3(0.0, 0.088, 0.02), Vector3(0.05, 0.012, 0.11), m.glass, 0.002)
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.034
	sm.height = 0.068
	orb.mesh = sm
	orb.name = "Orb"
	orb.position = Vector3(0, 0.05, 0.02)
	orb.material_override = m.glow
	root.add_child(orb)
	# Top handle and folding sight
	b.extrude(WeaponBuilder.pv([Vector2(0.08, 0.08), Vector2(0.06, 0.13), Vector2(-0.08, 0.13), Vector2(-0.1, 0.08), Vector2(-0.08, 0.08),
		Vector2(-0.065, 0.115), Vector2(0.045, 0.115), Vector2(0.06, 0.08)]), 0.022, m.polymer, 0.004)
	b.bbox(Vector3(0, 0.15, -0.09), Vector3(0.026, 0.03, 0.008), m.dark, 0.002)
	b.bbox(Vector3(0, 0.168, -0.09), Vector3(0.008, 0.008, 0.009), m.glow, 0.001)
	# Grip, guard, trigger
	b.extrude(WeaponBuilder.pv([Vector2(0.075, -0.02), Vector2(0.02, -0.02), Vector2(0.008, -0.08), Vector2(0.0, -0.16), Vector2(0.02, -0.18),
		Vector2(0.075, -0.175), Vector2(0.085, -0.12), Vector2(0.095, -0.04)]), 0.054, m.rubber, 0.009)
	b.extrude(WeaponBuilder.pv([Vector2(0.008, -0.035), Vector2(-0.075, -0.035), Vector2(-0.08, -0.045), Vector2(-0.075, -0.1), Vector2(0.008, -0.104),
		Vector2(0.008, -0.096), Vector2(-0.067, -0.092), Vector2(-0.069, -0.043), Vector2(0.008, -0.043)]), 0.014, m.dark, 0.002)
	b.extrude(WeaponBuilder.pv([Vector2(-0.03, -0.04), Vector2(-0.04, -0.04), Vector2(-0.035, -0.08), Vector2(-0.025, -0.082)]), 0.008, m.metal, 0.002)
	# Fore-grip under the tube
	b.extrude(WeaponBuilder.pv([Vector2(-0.16, -0.02), Vector2(-0.22, -0.02), Vector2(-0.215, -0.12), Vector2(-0.175, -0.125)]), 0.04, m.rubber, 0.008)
	# Shoulder pad
	b.extrude(WeaponBuilder.pv([Vector2(0.12, 0.07), Vector2(0.22, 0.06), Vector2(0.23, -0.03), Vector2(0.12, -0.02)]), 0.06, m.polymer, 0.01)
	b.bbox(Vector3(0, 0.015, 0.232), Vector3(0.064, 0.1, 0.014), m.rubber, 0.005)


# ================================================================= ARC CASTER
static func _arc(b: WeaponBuilder, m: Dictionary, root: Node3D) -> void:
	# Body
	b.extrude(WeaponBuilder.pv([Vector2(0.14, 0.04), Vector2(0.11, 0.07), Vector2(-0.12, 0.07), Vector2(-0.15, 0.04), Vector2(-0.15, -0.035),
		Vector2(-0.12, -0.055), Vector2(0.07, -0.055), Vector2(0.14, -0.02)]), 0.09, m.polymer, 0.012)
	for sx: float in [-1.0, 1.0]:
		b.extrude(WeaponBuilder.pv([Vector2(0.09, 0.05), Vector2(-0.11, 0.05), Vector2(-0.13, 0.02), Vector2(-0.13, -0.035), Vector2(0.06, -0.04)]),
			0.006, m.paint, 0.002, Transform3D(Basis(), Vector3(0.046 * sx, 0, 0)))
		_panel_detail(b, m, 0.049 * sx, -0.03, 0.005, 0.17, 0.07)
	# Glass tube with the plasma core on top
	b.lathe(WeaponBuilder.pv([Vector2(0.026, 0.1), Vector2(0.026, -0.12)]), m.glass, Transform3D(Basis(), Vector3(0, 0.095, 0)), 16)
	for z: float in [0.1, -0.12]:
		b.ring_z(Vector3(0, 0.095, z), 0.022, 0.032, m.metal)
	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.009
	cm.bottom_radius = 0.009
	cm.height = 0.2
	core.mesh = cm
	core.name = "Plasma"
	core.position = Vector3(0, 0.095, -0.01)
	core.rotation.x = PI * 0.5
	core.material_override = m.glow
	root.add_child(core)
	# Emitter: dark collar, three copper coils and two prongs (they spark while firing)
	b.lathe(WeaponBuilder.pv([Vector2(0.04, -0.15), Vector2(0.046, -0.16), Vector2(0.046, -0.2), Vector2(0.03, -0.21)]), m.dark, Transform3D(Basis(), Vector3(0, 0.01, 0)))
	var copper := WeaponBuilder.material("metal")
	copper.albedo_color = Color(0.85, 0.5, 0.28)
	for k in 3:
		b.ring_z(Vector3(0, 0.01, -0.22 - k * 0.025), 0.016, 0.03, copper)
	b.cyl_z(Vector3(0, 0.01, -0.25), 0.012, 0.1, m.dark, 10)
	for sx: float in [-1.0, 1.0]:
		var prong := Node3D.new()
		prong.name = "Prong%d" % (0 if sx < 0 else 1)
		root.add_child(prong)
		var pb := WeaponBuilder.new(prong)
		pb.bbox(Vector3(0.035 * sx, 0.01, -0.29), Vector3(0.012, 0.016, 0.09), m.metal, 0.003, Vector3(0, -0.25 * sx, 0))
		pb.bbox(Vector3(0.05 * sx, 0.01, -0.335), Vector3(0.012, 0.012, 0.02), m.glow, 0.002)
		pb.finish(prong)
	# Cable from the back to the emitter
	b.lathe(WeaponBuilder.pv([Vector2(0.008, 0.08), Vector2(0.008, -0.16)]), m.rubber, Transform3D(Basis(), Vector3(-0.05, -0.045, 0)), 8)
	# Grip, guard, trigger
	b.extrude(WeaponBuilder.pv([Vector2(0.075, -0.05), Vector2(0.022, -0.05), Vector2(0.008, -0.095), Vector2(0.0, -0.165), Vector2(0.02, -0.185),
		Vector2(0.075, -0.18), Vector2(0.085, -0.125), Vector2(0.095, -0.065)]), 0.05, m.rubber, 0.008)
	b.extrude(WeaponBuilder.pv([Vector2(0.008, -0.055), Vector2(-0.07, -0.055), Vector2(-0.075, -0.065), Vector2(-0.07, -0.112), Vector2(0.008, -0.116),
		Vector2(0.008, -0.108), Vector2(-0.062, -0.104), Vector2(-0.064, -0.063), Vector2(0.008, -0.063)]), 0.012, m.dark, 0.002)
	b.extrude(WeaponBuilder.pv([Vector2(-0.025, -0.06), Vector2(-0.035, -0.06), Vector2(-0.03, -0.095), Vector2(-0.02, -0.097)]), 0.008, m.metal, 0.002)
	# Battery pack behind (animated cell for reloads)
	var cell := Node3D.new()
	cell.name = "Cell"
	cell.position = Vector3(0, -0.02, 0.17)
	root.add_child(cell)
	_cell_mesh(cell, m, 0.03, 0.08)
	b.extrude(WeaponBuilder.pv([Vector2(0.14, 0.03), Vector2(0.2, 0.02), Vector2(0.21, -0.05), Vector2(0.14, -0.03)]), 0.05, m.dark, 0.006)


## Energy cell: dark capsule with glowing window (also used for the ejected copy).
static func _cell_mesh(parent: Node3D, m: Dictionary, r: float, h: float) -> void:
	var cb := WeaponBuilder.new(parent)
	cb.lathe(WeaponBuilder.pv([Vector2(0.0, h * 0.5 + 0.004), Vector2(r * 0.8, h * 0.5 + 0.004), Vector2(r, h * 0.5), Vector2(r, -h * 0.5), Vector2(r * 0.8, -h * 0.5 - 0.004),
		Vector2(0.0, -h * 0.5 - 0.004)]), m.dark, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0, 0)), Vector3.ZERO), 12)
	cb.lathe(WeaponBuilder.pv([Vector2(r + 0.002, h * 0.25), Vector2(r + 0.002, -h * 0.25)]), m.glow, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0, 0)), Vector3.ZERO), 12)
	cb.finish(parent)
