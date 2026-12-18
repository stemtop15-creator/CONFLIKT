extends Node
## Renders screenshots for visual checks:
##   godot --path . res://tests/screenshot.tscn -- <out_dir>
var out := "user://shots"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Settings.data.graphics.fullscreen = false
	Settings.apply_all()
	var what: String = args[1] if args.size() > 1 else "all"
	if what in ["all", "menu"]:
		await _shot_menu()
	if what in ["all", "maps"]:
		for i in 4:
			await _shot_map(i)
	if what == "new":
		await _shot_new()
	if what == "v3":
		await _shot_v3()
	if what == "v4":
		await _shot_v4()
	if what == "v5":
		await _shot_v5()
	if what == "v6":
		await _shot_v6()
	if what == "v7":
		await _shot_v7()
	if what == "menu2":
		await _shot_menu2()
	if what == "mp":
		await _shot_mp()
	if what.begins_with("map") and what != "maps":
		await _shot_map(int(what.substr(3)))
	get_tree().quit()

func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(out.path_join(name + ".jpg"), 0.85)
	print("saved ", name)

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot_menu() -> void:
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _wait(40)
	await _save("menu_home")
	menu.show_section("TRAINING")
	await _wait(30)
	await _save("menu_training")
	Stats.data.xp = 2600
	menu.show_section("CHARACTER")
	await _wait(30)
	await _save("menu_character")
	menu.show_section("GAME MODES")
	await _wait(30)
	await _save("menu_modes")

	menu.queue_free()
	await _wait(3)

func _shot_map(i: int) -> void:
	Game.map_index = i
	Game.mode = [1, 1, 2, 0][i]
	Game.team_size = 5
	Game.duration_override = 300.0
	var g: Node = load(Game.GAME_SCENE).instantiate()
	add_child(g)
	await _wait(30)
	# let the match run a little so bots spread out
	while g.state == "countdown":
		await _wait(1)
	g.player.input_enabled = false
	g.player.set_camera_mode(1)
	for k in 240:
		await get_tree().physics_frame
	g.player.yaw = g.player.look_yaw
	g.player.pitch = -0.2
	await _wait(10)
	await _save("map%d_tps" % i)
	g.player.set_crouch(true)
	g.player.force_fire = true
	await _wait(25)
	await _save("map%d_crouch_fire" % i)
	g.player.force_fire = false
	g.player.set_crouch(false)
	# Overview from above
	var cam := Camera3D.new()
	g.add_child(cam)
	cam.global_position = Vector3(48, 42, 48)
	cam.look_at(Vector3(0, 0, 0), Vector3.UP)
	cam.fov = 60
	cam.current = true
	g.hud.visible = false
	await _wait(5)
	await _save("map%d_overview" % i)
	cam.current = false
	g.hud.visible = true
	g.player.set_camera_mode(0)
	await _wait(10)
	await _save("map%d_fps" % i)
	if i == 0:
		g.player.set_camera_mode(1)
		g.mode.resolve_timeout()
		g._end_match()
		await _wait(200)
		await _save("results")
	g.queue_free()
	await _wait(5)


## Russian menu + night/rain match.
func _shot_new() -> void:
	Settings.data.gameplay.language = "ru"
	Settings.apply_ui()
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _wait(40)
	await _save("ru_menu_home")
	menu.show_section("MATCH RULES")
	await _wait(30)
	await _save("ru_menu_rules")
	menu.show_section("MULTIPLAYER")
	await _wait(30)
	await _save("ru_menu_multiplayer")
	menu.queue_free()
	await _wait(3)
	Settings.data.rules.time_of_day = 3
	Settings.data.rules.weather = 1
	Game.map_index = 2
	Game.mode = 1
	Game.team_size = 4
	Game.duration_override = 300.0
	var g: Node = load(Game.GAME_SCENE).instantiate()
	add_child(g)
	await _wait(400)
	g.player.cam_mode = 1
	await _wait(20)
	await _save("ru_night_rain_tps")
	g.queue_free()
	Settings.data.rules = Settings._defaults().rules
	Settings.data.gameplay.language = "en"


## Appearance editor, home screen with daily challenges, Harbor + Capture the Flag.
func _shot_v3() -> void:
	Settings.data.gameplay.language = "ru"
	Settings.apply_ui()
	Game.look = {"head": 2, "suit": 3, "visor": 1, "emblem": 1, "skin": 0}
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _wait(40)
	await _save("v3_menu_home")
	menu.show_section("CUSTOMIZE LOOK")
	await _wait(30)
	await _save("v3_customize")
	menu.queue_free()
	await _wait(3)
	Game.map_index = 4
	Game.mode = 4
	Game.team_size = 5
	Game.duration_override = 300.0
	var g: Node = load(Game.GAME_SCENE).instantiate()
	add_child(g)
	await _wait(300)
	g.player.cam_mode = 1
	await _wait(20)
	await _save("v3_harbor_ctf")
	# overview from above the cranes
	var cam := Camera3D.new()
	g.add_child(cam)
	cam.global_position = Vector3(-40, 30, 60)
	cam.look_at(Vector3(0, 0, -20))
	cam.make_current()
	g.hud.visible = false
	await _wait(10)
	await _save("v3_harbor_overview")
	g.queue_free()
	Settings.data.gameplay.language = "en"


## New weapons and characters in a real match.
func _shot_v4() -> void:
	Game.map_index = 0
	Game.mode = 0
	Game.team_size = 5
	Game.duration_override = 300.0
	var g: Node = load(Game.GAME_SCENE).instantiate()
	add_child(g)
	await _wait(240)
	g.player.set_camera_mode(0)
	g.player.select_weapon(0)
	await _wait(30)
	await _save("v4_fps_blaster")
	g.player.select_weapon(2)
	await _wait(30)
	await _save("v4_fps_rail")
	# close look at a teammate
	var mate: Node3D = null
	for a in g.actors:
		if a != g.player and a.team == g.player.team and not a.is_out:
			mate = a
			break
	var cam := Camera3D.new()
	g.add_child(cam)
	g.hud.visible = false
	for a in g.actors:
		a.set_frozen(true)
	await _wait(2)
	var fwd: Vector3 = mate.get_forward()
	cam.global_position = mate.global_position + fwd * 2.4 + Vector3(0.7, 1.5, 0)
	cam.look_at(mate.global_position + Vector3(0, 1.1, 0))
	cam.make_current()
	await _wait(20)
	await _save("v4_character")
	g.queue_free()


## Map detail close-ups (street level) on three maps.
func _shot_v5() -> void:
	var views := {
		0: [Vector3(-12, 1.7, 20), Vector3(-30, 3, -10)],
		2: [Vector3(8, 1.7, 30), Vector3(0, 6, -10)],
		4: [Vector3(-20, 1.8, 30), Vector3(0, 4, -30)],
	}
	for i in views.keys():
		Game.map_index = i
		Game.mode = 0
		Game.team_size = 2
		Game.duration_override = 300.0
		var g: Node = load(Game.GAME_SCENE).instantiate()
		add_child(g)
		await _wait(60)
		g.hud.visible = false
		var cam := Camera3D.new()
		cam.fov = 70.0
		g.add_child(cam)
		cam.global_position = views[i][0]
		cam.look_at(views[i][1])
		cam.make_current()
		await _wait(20)
		await _save("v5_map%d_street" % i)
		g.queue_free()
		await _wait(5)


## Rewards menu, new weapons in first person, results with medals.
func _shot_v6() -> void:
	Settings.data.gameplay.language = "ru"
	Settings.apply_ui()
	Stats.data.xp = 2600
	Stats.data.medals = {"mvp": 2, "boom": 1, "spark": 3}
	Stats.data.medals_total = 6
	Game.weapon_skin = "arctic"
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _wait(30)
	menu._preview_weapon = 3
	menu.show_section("REWARDS")
	await _wait(40)
	await _save("v6_rewards")
	menu.queue_free()
	await _wait(3)
	Game.map_index = 4
	Game.mode = 0
	Game.team_size = 4
	Game.duration_override = 300.0
	var g: Node = load(Game.GAME_SCENE).instantiate()
	add_child(g)
	await _wait(200)
	g.player.set_camera_mode(0)
	g.player.select_weapon(3)
	await _wait(25)
	g.player.fire_cooldown = 0.0
	g.player.fire_at(g.player.global_position + g.player.get_forward() * 14.0)
	await _wait(18)
	await _save("v6_fps_nova")
	g.player.select_weapon(4)
	await _wait(25)
	await _save("v6_fps_arc")
	g.medals_new = ["mvp", "boom", "survivor"]
	g.skins_new = ["JUNGLE"]
	g.time_left = 0.1
	await _wait(260)
	await _save("v6_results")
	g.queue_free()
	Settings.data.gameplay.language = "en"


## New main menu look.
func _shot_v7() -> void:
	Settings.data.gameplay.language = "ru"
	Settings.apply_ui()
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _wait(10)
	menu.show_section("CHARACTER")
	await _wait(150)
	await _save("v7_character")
	menu.show_section("REWARDS")
	await _wait(150)
	await _save("v7_rewards")
	menu.queue_free()
	Settings.data.gameplay.language = "en"


func _shot_mp() -> void:
	Settings.data.gameplay.language = "ru"
	Settings.data["online"] = {"relay": "ws://127.0.0.1:8090"}
	Settings.apply_ui()
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _wait(10)
	menu.show_section("MULTIPLAYER")
	await _wait(150)
	await _save("mp_menu")
	Net.host_online()
	menu._refresh_section()
	await _wait(150)
	await _save("mp_room")
	Net.leave()
	menu.queue_free()
	Settings.data.gameplay.language = "en"


func _shot_menu2() -> void:
	Settings.data.gameplay.language = "ru"
	Settings.apply_ui()
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _wait(60)
	await _save("menu_home")
	menu.show_section("CHARACTER")
	await _wait(90)
	await _save("menu_character")
	menu.show_section("PLAY")
	await _wait(90)
	await _save("menu_play")
	menu.queue_free()
	Settings.data.gameplay.language = "en"
