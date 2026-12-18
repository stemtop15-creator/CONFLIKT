extends Node3D
## Renders the detailed map props close up: tests/prop_showcase.tscn -- <out.jpg>

class ShowMap extends MapBase:
	func build() -> void:
		map_title = "SHOWCASE"
		bake_nav = false
		setup_environment({"sky_top": Color(0.35, 0.55, 0.85), "sky_horizon": Color(0.85, 0.85, 0.9), "sun_rot": Vector3(-38, 35, 0),
			"sun_energy": 1.3, "fog_density": 0.002, "ambient": 0.8})
		box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), mat(Color(0.45, 0.45, 0.47), 0.9, 0.0, 0.0, true))
		container(Vector3(-5.5, 0, -6), 0.25, Color(0.15, 0.4, 0.8), 2)
		container(Vector3(2.5, 0, -7.5), -0.5, Color(0.8, 0.3, 0.15))
		car(Vector3(3.2, 0, -1.5), 0.9, Color(0.85, 0.75, 0.2))
		crate(Vector3(-2.6, 0, -1.4), 1.1, 0.3)
		crate(Vector3(-2.5, 1.1, -1.4), 0.8, 0.8)
		barrel(Vector3(-1.0, 0, -0.2), Color(0.2, 0.45, 0.3))
		barrel(Vector3(-0.4, 0, -0.8), Color(0.7, 0.2, 0.15))
		barrier(Vector3(0.6, 0, 1.6), 0.15)
		bench(Vector3(-4.2, 0, 1.0), 0.6)
		lamp_post(Vector3(-6.2, 0, -1.2))
		tree(Vector3(7.5, 0, -4.0), 5.0)
		fence(Vector3(-9, 0, -11), Vector3(9, 0, -11), mat(Color(0.5, 0.52, 0.55), 0.6, 0.5))

func _ready() -> void:
	var m := ShowMap.new()
	add_child(m)
	for k in [["barrel", Vector3(1.4, 0.48, 0.0), Color(0.25, 0.35, 0.75)], ["cone", Vector3(1.9, 0.36, 1.0), Color(1.0, 0.45, 0.1)],
			["crate", Vector3(-1.6, 0.45, 1.4), Color(0.62, 0.45, 0.28)], ["ball", Vector3(0.0, 0.35, 2.6), Color(0.95, 0.8, 0.2)]]:
		var p := PhysicsProp.create(k[0], k[2])
		p.freeze = true
		add_child(p)
		p.position = k[1]
	var cam := Camera3D.new()
	cam.fov = 55
	add_child(cam)
	cam.position = Vector3(1.5, 2.6, 7.0)
	cam.look_at(Vector3(-0.5, 1.0, -2.5))
	cam.current = true
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/props.jpg"
	get_viewport().get_texture().get_image().save_jpg(out, 0.9)
	print("saved ", out)
	get_tree().quit()
