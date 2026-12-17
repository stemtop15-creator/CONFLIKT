extends Node3D
## Renders the character models (all classes, looks and face expressions).
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.22, 0.27)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.65, 0.75)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_m.mesh = pm
	add_child(floor_m)
	var looks := [{}, {"head": 6, "suit": 2, "visor": 2, "emblem": 2, "skin": 4}, {"head": 2, "suit": 1, "visor": 1, "emblem": 6, "skin": 2},
		{"head": 5, "suit": 4, "visor": 3, "emblem": 5, "skin": 5}, {"head": 3, "suit": 3, "visor": 4, "emblem": 1, "skin": 1}]
	var models: Array = []
	for i in 5:
		var cm := CharacterModel.new()
		add_child(cm)
		cm.look = looks[i].duplicate() if not looks[i].is_empty() else CharacterModel.default_look()
		cm.build(i % 4, Color(0.18, 0.48, 1.0) if i % 2 == 0 else Color(1.0, 0.24, 0.2))
		cm.position = Vector3(-2.4 + i * 1.2, 0, 0)
		cm.rotation.y = PI + 0.35 - i * 0.12
		models.append(cm)
	models[1].move_speed = 5.5
	models[1].move_local = Vector2(0, 5)
	models[3].emote = "victory"
	var cam := Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.3, 6.2)
	cam.look_at(Vector3(0, 0.95, 0))
	for k in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("chars.png"))
	cam.position = models[0].position + Vector3(0.9, 1.3, 1.6)
	cam.look_at(models[0].position + Vector3(0, 1.15, 0))
	cam.fov = 30.0
	for f in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("torso.png"))
	# face close-ups
	cam.fov = 20.0
	var exprs := ["idle", "hurt", "happy", "sad"]
	for mm in models:
		mm.emote = ""
		mm.move_speed = 0.0
	for k in 4:
		var cm: CharacterModel = models[0]
		cm._face_expr = ""
		cm.emote = ""
		cm._flinch = 1.2 if k == 1 else 0.0
		cm._blink_t = 99.0
		cam.position = cm.position + Vector3(0.55, 1.65, 1.5)
		cam.look_at(cm.position + Vector3(0, 1.62, 0))
		for f in 6:
			await get_tree().process_frame
		cm._face_mat.albedo_texture = CharacterModel.face_texture(exprs[k])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("face_%s.png" % exprs[k]))
	get_tree().quit()
