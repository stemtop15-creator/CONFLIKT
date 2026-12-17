extends Node3D
## Renders the weapons close-up for visual checks:
##   godot --path . res://tests/weapon_showcase.tscn -- <out_dir>
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.18, 0.22)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.65, 0.75)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-0.6, 0.4, 0.6)
	fill.light_energy = 0.8
	fill.light_color = Color(0.7, 0.8, 1.0)
	add_child(fill)
	var cam := Camera3D.new()
	cam.fov = 30.0
	add_child(cam)
	cam.current = true
	for i in 5:
		var w := Weapons.build_mesh(i, Color(0.18, 0.48, 1.0) if i % 2 == 0 else Color(1.0, 0.24, 0.2))
		w.position = Vector3(0, 0.62 - i * 0.29, 0)
		w.rotation.y = -PI * 0.5 - 0.25
		add_child(w)
	cam.position = Vector3(0.15, 0.1, 3.2)
	cam.look_at(Vector3(0.0, 0.05, 0))
	for k in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("weapons_side.png"))
	cam.position = Vector3(-1.8, 0.6, 2.2)
	cam.look_at(Vector3(0.0, 0.05, 0))
	for k in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("weapons_angle.png"))
	# First-person view of each weapon with hands
	for c in get_children():
		if c.name.begins_with("Weapon") or c is Node3D and c.get_child_count() > 0 and c.has_node("FX"):
			c.queue_free()
	var fake := PlayerActor.new()
	fake.team_color = Color(0.18, 0.48, 1.0)
	fake.model = CharacterModel.new()
	fake.model.look = CharacterModel.default_look()
	add_child(fake)
	cam.fov = 74.0
	cam.position = Vector3(0, 1.0, 0)
	cam.rotation = Vector3.ZERO
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_m.mesh = pm
	floor_m.position = Vector3(0, -0.6, 0)
	add_child(floor_m)
	for i in 5:
		var vm := Node3D.new()
		cam.add_child(vm)
		vm.position = Vector3(0.19, -0.2, -0.53)
		var rig := Node3D.new()
		rig.scale = Vector3.ONE * 0.85
		vm.add_child(rig)
		var w := Weapons.build_mesh(i, fake.team_color)
		rig.add_child(w)
		fake._vm_arm(rig, Vector3(0.008, -0.1, 0.035), Vector3(0.16, -0.34, 0.42), Color(0.1, 0.1, 0.12), true)
		var lp: Node3D = w.get_node_or_null("Pump") if w.get_node_or_null("Pump") else rig
		var lh: Vector3 = PlayerActor.VM_LEFT_HAND[i]
		fake._vm_arm(lp, lh, lh + Vector3(-0.2, -0.26, 0.26), Color(0.1, 0.1, 0.12), false)
		for k in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("fps_%d.png" % i))
		vm.queue_free()
	get_tree().quit()
