extends Node
## Automated functional tests. Run (headless):
##   godot --headless --fixed-fps 60 --path . res://tests/test_runner.tscn
## Optional argument after "--":  quick   (fewer map/mode combinations)
## Prints a PASS/FAIL report and exits with code 0 (all passed) or 1.

var results: Array = []
var _fail_count := 0
var quick := false


var _settings_backup: Dictionary
var _stats_backup: Dictionary


func _ready() -> void:
	quick = "quick" in OS.get_cmdline_user_args()
	_settings_backup = Settings.data.duplicate(true)
	_stats_backup = Stats.data.duplicate(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	if "only" in args:
		# run one map/mode combination several times: -- only <map> <mode> <times>
		var k := args.find("only")
		for r in int(args[k + 3]):
			await _test_match(int(args[k + 1]), int(args[k + 2]))
		_report(Time.get_ticks_msec() - t0)
		return
	_test_scripts_compile()
	_test_scenes_load()
	_test_settings_persistence()
	_test_stats_persistence()
	await _test_main_menu()
	await _test_navigation_all_maps()
	await _test_player_and_tag()
	await _test_physics()
	_test_sounds_and_progression()
	await _test_bonuses_minimap_scoreboard()
	await _test_training()
	await _test_new_features()
	await _test_voice_replay_photo()
	await _test_daily_and_look()
	await _test_weapon_models()
	await _test_new_weapons_and_rewards()
	await _test_audio_world()
	var combos: Array = []
	if quick:
		combos = [[0, 0], [1, 1], [2, 2], [3, 3], [4, 4], [4, 5]]
	else:
		for map_i in Game.MAPS.size():
			for mode_i in Game.MODES.size():
				combos.append([map_i, mode_i])
	for c in combos:
		await _test_match(c[0], c[1])
	await _test_results_buttons()
	_report(Time.get_ticks_msec() - t0)


# ================================================================= helpers
func check(name: String, ok: bool, detail := "") -> void:
	results.append([name, ok, detail])
	if not ok:
		_fail_count += 1
	print(("  [PASS] " if ok else "  [FAIL] ") + name + ("" if detail == "" else "  — " + detail))


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func seconds(s: float) -> void:
	await frames(int(s * 60.0))


func _report(ms: int) -> void:
	print("\n==================== TEST SUMMARY ====================")
	print("Passed: %d / %d   (%.1f s)" % [results.size() - _fail_count, results.size(), ms / 1000.0])
	for r in results:
		if not r[1]:
			print("FAILED: %s %s" % [r[0], r[2]])
	print("RESULT: " + ("ALL TESTS PASSED" if _fail_count == 0 else "SOME TESTS FAILED"))
	# Restore the user's own settings and statistics.
	Settings.data = _settings_backup
	Settings.save_settings()
	Stats.data = _stats_backup
	Stats.save_stats()
	get_tree().quit(0 if _fail_count == 0 else 1)


func _list_files(dir: String, ext: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if d.current_is_dir():
			if not f.begins_with("."):
				_list_files(dir.path_join(f), ext, out)
		elif f.ends_with(ext):
			out.append(dir.path_join(f))
		f = d.get_next()


# ================================================================= static checks
func _test_scripts_compile() -> void:
	print("\n# Scripts compile")
	var files: Array = []
	_list_files("res://scripts", ".gd", files)
	var bad: Array = []
	for f in files:
		var s = load(f)
		if s == null or not (s is GDScript) or not s.can_instantiate():
			bad.append(f)
	check("All %d GDScript files compile" % files.size(), bad.is_empty(), str(bad))


func _test_scenes_load() -> void:
	print("\n# Scenes load")
	var files: Array = []
	_list_files("res://scenes", ".tscn", files)
	var bad: Array = []
	for f in files:
		var ps = load(f)
		if ps == null or not (ps is PackedScene) or not ps.can_instantiate():
			bad.append(f)
	check("All %d scenes load" % files.size(), bad.is_empty(), str(bad))
	for mp in Game.MAPS:
		check("Map scene exists: " + mp.name, ResourceLoader.exists(mp.scene))
	check("Main scene configured", ProjectSettings.get_setting("application/run/main_scene") == Game.MENU_SCENE)


func _test_settings_persistence() -> void:
	print("\n# Settings persistence")
	var backup: Dictionary = Settings.data.duplicate(true)
	Settings.data.audio.music = 0.33
	Settings.data.gameplay.team_size = 7
	Settings.data.graphics.quality = 1
	Settings.rebind("jump", {"type": "key", "code": KEY_J})
	Settings.save_settings()
	Settings.data = Settings._defaults()
	Settings.load_settings()
	check("Settings saved and reloaded (music volume)", is_equal_approx(Settings.data.audio.music, 0.33))
	check("Settings saved and reloaded (team size)", Settings.data.gameplay.team_size == 7)
	check("Key binding saved and reloaded", int(Settings.data.controls.bindings.jump.code) == KEY_J)
	Settings.apply_input_map()
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_J
	check("Rebound key triggers action", InputMap.event_is_action(ev, "jump"))
	Settings.rebind("jump", {"type": "key", "code": KEY_W})
	check("Rebinding to a used key swaps bindings", int(Settings.data.controls.bindings.move_forward.code) == KEY_J)
	Settings.data = backup
	Settings.apply_input_map()
	Settings.apply_all()
	Settings.save_settings()
	check("All required input actions exist", Settings.ACTION_ORDER.all(func(a): return InputMap.has_action(a)))


func _test_stats_persistence() -> void:
	print("\n# Statistics persistence")
	var backup: Dictionary = Stats.data.duplicate(true)
	Stats.reset()
	Stats.record_match({"mode_id": "team_score", "map_id": "industrial", "result": "win", "score": 12, "tags": 9, "duration": 100.0})
	Stats.record_match({"mode_id": "team_score", "map_id": "desert", "result": "loss", "score": 4, "tags": 3, "duration": 80.0})
	Stats.data = Stats._defaults()
	Stats.load_stats()
	check("Stats reload: matches", int(Stats.data.matches) == 2)
	check("Stats reload: wins/losses", int(Stats.data.wins) == 1 and int(Stats.data.losses) == 1)
	check("Stats: best score & per-map best", int(Stats.data.best_score) == 12 and Stats.map_best("industrial") == 12)
	check("Stats: favorite mode", Stats.favorite_mode_id() == "team_score")
	Stats.data = backup
	Stats.save_stats()


# ================================================================= menu
func _test_main_menu() -> void:
	print("\n# Main menu")
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await frames(10)
	check("Main menu loads with 3D background", menu.camera != null and menu.hero != null)
	for s in ["PLAY", "TRAINING", "MULTIPLAYER", "GAME MODES", "TEAM SELECTION", "CHARACTER", "MAP SELECTION", "SETTINGS", "STATISTICS"]:
		menu.nav_buttons[s].pressed.emit()
		await frames(3)
		check("Menu button opens section: " + s, menu.current_section == s and menu.current_panel != null)
	# Select things through the real card buttons
	var prev_mode: int = Game.mode
	menu.show_section("GAME MODES")
	await frames(3)
	var cards := _find_buttons(menu.current_panel).filter(func(b): return b.custom_minimum_size.y >= 150)
	if cards.size() >= 4:
		cards[2].pressed.emit()
		await frames(3)
	check("Game mode can be selected", Game.mode == 2)
	menu.show_section("TEAM SELECTION")
	await frames(3)
	cards = _find_buttons(menu.current_panel).filter(func(b): return b.custom_minimum_size.y >= 150)
	if cards.size() >= 2:
		cards[1].pressed.emit()
		await frames(3)
	check("Team can be selected", Game.player_team == 1)
	menu.show_section("MAP SELECTION")
	await frames(3)
	cards = _find_buttons(menu.current_panel).filter(func(b): return b.custom_minimum_size.y >= 150)
	if cards.size() >= 4:
		cards[3].pressed.emit()
		await frames(3)
	check("Map can be selected", Game.map_index == 3)
	menu.show_section("CHARACTER")
	await frames(3)
	cards = _find_buttons(menu.current_panel).filter(func(b): return b.custom_minimum_size.y >= 120)
	if cards.size() >= 4:
		cards[1].pressed.emit()
		await frames(3)
	check("Character can be selected", Game.character == 1 and menu.hero.variant == 1)
	# Back button
	var back := _find_buttons(menu.current_panel).filter(func(b): return b.text == "BACK")
	if not back.is_empty():
		back[0].pressed.emit()
	await frames(20)
	check("BACK button closes the section", menu.current_section == "")
	# Exit -> confirmation dialog, cancel keeps the game running
	menu.nav_buttons["EXIT"].pressed.emit()
	await frames(2)
	check("EXIT asks for confirmation", menu._confirm_layer != null)
	menu._close_confirm()
	# Statistics reset confirmation
	menu.show_section("STATISTICS")
	await frames(3)
	var reset := _find_buttons(menu.current_panel).filter(func(b): return b.text == "RESET STATISTICS")
	if not reset.is_empty():
		reset[0].pressed.emit()
	await frames(2)
	check("Reset statistics asks for confirmation", menu._confirm_layer != null)
	menu._close_confirm()
	Game.mode = prev_mode
	Game.player_team = 0
	Game.character = 0
	Game.map_index = 0
	menu.queue_free()
	await frames(3)


func _find_buttons(n: Node) -> Array:
	var out: Array = []
	if n == null:
		return out
	if n is Button:
		out.append(n)
	for c in n.get_children():
		out.append_array(_find_buttons(c))
	return out


# ================================================================= navigation
func _test_navigation_all_maps() -> void:
	print("\n# Maps: geometry, collisions and bot navigation")
	for mp in Game.MAPS:
		var t0 := Time.get_ticks_msec()
		var map: MapBase = load(mp.scene).instantiate()
		add_child(map)
		await frames(3)
		var load_ms := Time.get_ticks_msec() - t0
		var nm := map.nav_region.navigation_mesh
		check("%s builds (%d ms), navmesh polygons: %d, colliders: %d" % [mp.name, load_ms, nm.get_polygon_count(), map.static_body.get_child_count()], nm.get_polygon_count() > 50)
		check("%s has 10 spawn points per team" % mp.name, map.spawns[0].size() == 10 and map.spawns[1].size() == 10)
		var rid := map.get_world_3d().navigation_map
		var points: Array = []
		for z in map.zone_points:
			points.append(["zone " + z.id, z.pos])
		for i in map.core_points.size():
			points.append(["core %d" % i, map.core_points[i]])
		points.append(["relay", map.relay_point])
		points.append(["uplink", map.uplink_point])
		for i in map.roam_points.size():
			points.append(["roam %d" % i, map.roam_points[i]])
		var bad: Array = []
		for team in 2:
			for sp in map.spawns[team]:
				var cp := NavigationServer3D.map_get_closest_point(rid, sp)
				if Vector2(cp.x - sp.x, cp.z - sp.z).length() > 1.0:
					bad.append("spawn%d@%s" % [team, sp])
		for pt in points:
			var target: Vector3 = pt[1]
			var cp := BotActor.ground_point(rid, target)
			if Vector2(cp.x - target.x, cp.z - target.z).length() > 5.5 or absf(cp.y - target.y) > 1.0:
				bad.append("%s not on navmesh (%s -> %s)" % [pt[0], target, cp])
				continue
			for team in 2:
				var from: Vector3 = map.spawns[team][0]
				var path := NavigationServer3D.map_get_path(rid, from, cp, true)
				if path.is_empty() or path[path.size() - 1].distance_to(cp) > 1.5:
					bad.append("%s unreachable from team %d" % [pt[0], team])
		check("%s: all spawns/zones/objectives reachable by bots" % mp.name, bad.is_empty(), str(bad))
		# Ray down from above every objective must hit the floor (no holes)
		var space := map.get_world_3d().direct_space_state
		var holes := 0
		for pt in points:
			var q := PhysicsRayQueryParameters3D.create(pt[1] + Vector3(0, 30, 0), pt[1] + Vector3(0, -5, 0), 1)
			if space.intersect_ray(q).is_empty():
				holes += 1
		check("%s: solid floor under all markers" % mp.name, holes == 0)
		map.queue_free()
		await frames(3)


# ================================================================= player & tag
func _setup_game(map_i: int, mode_i: int, team_size := 3, duration := 60.0) -> Node:
	Game.map_index = map_i
	Game.mode = mode_i
	Game.team_size = team_size
	Game.difficulty = 1
	Game.player_team = 0
	Game.duration_override = duration
	var g: Node = load(Game.GAME_SCENE).instantiate()
	add_child(g)
	return g


func _test_player_and_tag() -> void:
	print("\n# Player, camera and tag mechanic")
	var g := await _start_game(0, 0, 2, 120.0)
	var p: PlayerActor = g.player
	check("Player spawns on the map", p != null and p.is_inside_tree() and p.global_position.y > -0.5)
	check("Bots spawn (2v2 = 3 bots)", g.actors.size() == 4)
	await frames(10)
	check("Player stands on the floor (no falling)", p.is_on_floor() and absf(p.global_position.y) < 0.5, str(p.global_position))
	# Movement
	var start := p.global_position
	p.yaw = 0.0
	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")
	var moved := start.distance_to(p.global_position)
	check("Player moves forward with W (%.1f m in 1 s)" % moved, moved > 3.0)
	# Sprint
	start = p.global_position
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await seconds(1.0)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	var sprint_moved := start.distance_to(p.global_position)
	check("Sprint is faster than walking (%.1f m)" % sprint_moved, sprint_moved > moved + 1.0)
	# Jump
	await seconds(0.5)
	var y0 := p.global_position.y
	Input.action_press("jump")
	await frames(20)
	Input.action_release("jump")
	var max_y := y0
	for i in 40:
		await frames(1)
		max_y = maxf(max_y, p.global_position.y)
	await seconds(1.0)
	check("Jump goes up and lands (peak +%.2f m)" % (max_y - y0), max_y - y0 > 0.6 and p.is_on_floor())
	# Camera
	p.set_camera_mode(1)
	await frames(30)
	var fwd := -p.pivot.global_transform.basis.z
	var to_cam := p.camera.global_position - p.global_position
	check("Third-person camera is behind the player", to_cam.dot(Vector3(fwd.x, 0, fwd.z)) < -1.0 and to_cam.length() > 2.0, str(to_cam))
	var ev := InputEventAction.new()
	ev.action = "toggle_camera"
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(30)
	check("V switches to first person", p.cam_mode == 0)
	var eye_d := p.camera.global_position.distance_to(p.get_eye_position())
	check("First-person camera at head height (%.2f m off)" % eye_d, eye_d < 0.3)
	p.set_camera_mode(1)
	# Third-person camera never goes through walls: push the player against a wall
	await frames(5)
	# Remove loose physics props so none can drift into the line of fire.
	for pr in g.map.get_props():
		pr.queue_free()
	# Freeze every bot so only the player acts during the weapon checks.
	for a in g.actors:
		if a != p:
			a.set_physics_process(false)
	var enemy: Actor = null
	var mate: Actor = null
	for a in g.actors:
		if a != p and a.team != p.team and enemy == null:
			enemy = a
		elif a != p and a.team == p.team:
			mate = a
	p.set_camera_mode(0)
	p.global_position = Vector3(0, 0.1, 30)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = -0.05
	for a in [enemy, mate]:
		if a and a.is_out:
			a.respawn()
		if a:
			a.hp = Weapons.MAX_HP
			a.shield_time = 0.0
	enemy.global_position = Vector3(0, 0.1, 22)
	# Park every other participant far away from the line of fire.
	var park := 0
	for a in g.actors:
		if a != p and a != enemy:
			a.global_position = Vector3(40 + park * 2.0, 0.1, 40)
			park += 1
	await frames(10)
	# Single shot with the blaster
	p.select_weapon(0)
	p.fire_cooldown = 0.0
	p.reload_left = 0.0
	var ammo0: int = p.ammo[0]
	var hp0: float = enemy.hp
	check("Weapon fires", p.fire_at(enemy.get_chest_position()))
	check("Ammo decreases after a shot", p.ammo[0] == ammo0 - 1)
	check("Fire rate limits shots", not p.fire_at(enemy.get_chest_position()))
	await frames(20)
	check("Projectile hit drains enemy energy (%.0f -> %.0f)" % [hp0, enemy.hp], enemy.hp < hp0)
	# Hold the fire button until the enemy is tagged out
	var before_score: int = g.team_scores[0]
	p.force_fire = true
	for k in 180:
		await frames(1)
		if enemy.is_out:
			break
	p.force_fire = false
	check("Enough hits tag the enemy out", enemy.is_out)
	check("Tag-out awards exactly one team point", g.team_scores[0] == before_score + 1, str(g.team_scores))
	check("Player tag counter increased", p.tags >= 1)
	# Reload
	p.ammo[0] = 0
	p.reload_left = 0.0
	p.start_reload()
	check("Reload starts when requested", p.reload_left > 0.0)
	await seconds(float(Weapons.def(0).reload) + 0.2)
	check("Reload refills the magazine", p.ammo[0] == int(Weapons.def(0).mag))
	# Weapon switching
	p.select_weapon(1)
	check("Weapon 2 (Scatter) selected", p.weapon_index == 1 and p.model.weapon_id == 1)
	p.select_weapon(2)
	check("Weapon 3 (Rail Lance) selected", p.weapon_index == 2)
	enemy.set_physics_process(true)
	await seconds(Actor.RESPAWN_TIME + 0.3)
	enemy.set_physics_process(false)
	check("Tagged participant respawns after %.0f s with full energy" % Actor.RESPAWN_TIME, not enemy.is_out and enemy.hp >= Weapons.MAX_HP)
	check("Respawn protection blocks damage", not g.apply_damage(p, enemy, 50.0, enemy.global_position))
	# Hitscan rail
	enemy.shield_time = 0.0
	enemy.global_position = p.global_position + Vector3(0, 0, -20)
	await frames(3)
	p.fire_cooldown = 0.0
	p.reload_left = 0.0
	var hp_r: float = enemy.hp
	p.fire_at(enemy.get_chest_position())
	check("Rail Lance hits instantly at 20 m", enemy.hp <= hp_r - 60.0)
	# Out of range: scatter pellets fade before 16 m+
	enemy.hp = Weapons.MAX_HP
	enemy.regen_delay = 99.0
	enemy.global_position = p.global_position + Vector3(0, 0, -30)
	p.select_weapon(1)
	await seconds(0.4)
	p.fire_cooldown = 0.0
	p.fire_at(enemy.get_chest_position())
	await seconds(1.0)
	check("Scatter does not reach 30 m", enemy.hp >= Weapons.MAX_HP)
	# Teammates take no damage
	if mate:
		mate.shield_time = 0.0
		var mhp: float = mate.hp
		check("No friendly fire", not g.apply_damage(p, mate, 50.0, mate.global_position) and mate.hp == mhp)
	# Walls block shots
	check("Line of sight check works through open air", p.has_line_of_sight(enemy))
	# Crouch
	p.set_camera_mode(1)
	var stand_eye := p.get_eye_position().y
	Input.action_press("crouch")
	await frames(10)
	check("C crouches (lower eye and collision)", p.crouching and p.get_eye_position().y < stand_eye - 0.4 and p._capsule.height < 1.5)
	var cstart := p.global_position
	p.yaw = PI
	Input.action_press("move_forward")
	await seconds(1.0)
	Input.action_release("move_forward")
	var cmoved := cstart.distance_to(p.global_position)
	check("Crouched movement is slower (%.1f m in 1 s)" % cmoved, cmoved < 3.0 and cmoved > 0.8)
	Input.action_release("crouch")
	await frames(5)
	check("Releasing C stands up", not p.crouching and p._capsule.height > 1.7)
	# Can't stand up under a low ceiling
	var ceiling := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4, 0.3, 4)
	cs.shape = bs
	ceiling.add_child(cs)
	g.add_child(ceiling)
	Input.action_press("crouch")
	await frames(3)
	ceiling.global_position = p.global_position + Vector3(0, 1.45, 0)
	await frames(3)
	Input.action_release("crouch")
	await frames(5)
	check("Cannot stand up under a low ceiling", p.crouching)
	ceiling.queue_free()
	await frames(5)
	check("Stands up once the ceiling is gone", not p.crouching)
	for a in g.actors:
		a.set_physics_process(true)
	# Fall-out safety
	p.global_position = Vector3(0, -30, 0)
	await frames(3)
	check("Player who falls off the map is returned to the arena", p.global_position.y > -1.0)
	g.queue_free()
	await frames(5)


func _test_physics() -> void:
	print("\n# Physics and visuals")
	var g := await _start_game(3, 0, 2, 120.0)
	var p: PlayerActor = g.player
	for a in g.actors:
		if a != p:
			a.set_physics_process(false)
	await seconds(1.5)
	var props: Array = g.map.get_props()
	check("Map has physics props (%d)" % props.size(), props.size() >= 8)
	var resting := props.all(func(pr): return pr.global_position.y > -0.2 and pr.global_position.y < 3.0)
	check("Physics props rest on the ground", resting)
	var grass: Array = g.map.find_children("*", "MultiMeshInstance3D", true, false)
	check("Ground detail (grass) is generated", grass.size() > 0 and grass[0].multimesh.instance_count > 100)
	var amb := p.pivot.find_children("*", "CPUParticles3D", true, false)
	check("Ambient particles follow the camera", amb.size() > 0)
	# Shots knock props
	var ball: PhysicsProp = null
	for pr in props:
		if pr.kind == "ball":
			ball = pr
	if ball:
		ball.global_position = p.global_position + Vector3(0, 0.4, -6)
		ball.linear_velocity = Vector3.ZERO
		await frames(30)
		var b0 := ball.global_position
		p.select_weapon(2)
		await seconds(0.4)
		p.fire_cooldown = 0.0
		p.reload_left = 0.0
		p.fire_at(ball.global_position)
		await seconds(0.5)
		check("A shot knocks a physics prop away (%.1f m)" % b0.distance_to(ball.global_position), b0.distance_to(ball.global_position) > 0.5)
	# Walking pushes props
	var crate: PhysicsProp = null
	for pr in props:
		if pr.kind == "crate":
			crate = pr
	if crate:
		p.global_position = Vector3(0, 0.1, 30)
		crate.global_position = Vector3(0, 0.5, 27.5)
		crate.linear_velocity = Vector3.ZERO
		crate.rotation = Vector3.ZERO
		await frames(30)
		var c0 := crate.global_position
		p.yaw = 0.0
		Input.action_press("move_forward")
		await seconds(1.5)
		Input.action_release("move_forward")
		check("Walking into a crate pushes it (%.1f m)" % c0.distance_to(crate.global_position), c0.distance_to(crate.global_position) > 0.6)
	# Coyote time: jump right after walking off a ledge
	p.global_position = Vector3(0, 6.0, 30)
	p.velocity = Vector3.ZERO
	await frames(3)
	p._air_time = 0.05
	p._jumped = false
	p.velocity.y = 0.0
	var vy_before := p.velocity.y
	p.move_actor(Vector3.ZERO, false, true, 1.0 / 60.0)
	check("Coyote time: jump allowed just after leaving the ground", p._jumped and p.velocity.y > 3.0)
	await seconds(1.5)
	# Jump buffer: press shortly before landing
	p.global_position = Vector3(0, 0.6, 30)
	p.velocity = Vector3(0, -3.0, 0)
	p._jumped = true
	p._jump_buffer = 0.0
	p.move_actor(Vector3.ZERO, false, true, 1.0 / 60.0)
	var jumped_late := false
	for i in 20:
		await frames(1)
		if p.velocity.y > 3.0:
			jumped_late = true
			break
	check("Jump buffer: early press jumps on landing", jumped_late)
	await seconds(1.0)
	# Knockback and tag-out debris
	var enemy: Actor = null
	for a in g.actors:
		if a.team != p.team:
			enemy = a
			break
	enemy.set_physics_process(true)
	enemy.shield_time = 0.0
	enemy.hp = Weapons.MAX_HP
	enemy.velocity = Vector3.ZERO
	enemy.global_position = p.global_position + Vector3(0, 0, -5)
	await frames(2)
	g.apply_damage(p, enemy, 40.0, enemy.global_position)
	check("Hits knock the target back", enemy.velocity.length() > 2.0)
	var before := g.get_children().filter(func(c): return c is RigidBody3D).size()
	g.apply_damage(p, enemy, 200.0, enemy.global_position)
	await frames(1)
	var after := g.get_children().filter(func(c): return c is RigidBody3D).size()
	check("Tag-out spawns physical debris (%d shards)" % (after - before), after - before >= 6)
	await seconds(3.5)
	var left := g.get_children().filter(func(c): return c is RigidBody3D).size()
	check("Debris is cleaned up", left <= before)
	# Camera shake
	p.trauma = 0.0
	p.add_shake(0.5)
	check("Camera shake is applied", p.trauma > 0.4)
	# ULTRA quality applies without errors
	var q0: int = Settings.data.graphics.quality
	Settings.data.graphics.quality = 3
	Settings.apply_all()
	check("ULTRA quality can be selected", Settings.QUALITY_NAMES.size() == 4)
	Settings.data.graphics.quality = q0
	Settings.apply_all()
	g.queue_free()
	await frames(5)


func _test_sounds_and_progression() -> void:
	print("\n# Sounds and progression")
	var ids := ["click", "hover", "step", "jump", "land", "shoot_blaster", "shoot_scatter", "shoot_rail", "reload", "hit",
		"hurt", "tag", "tagged", "respawn", "pickup", "capture", "zone_lost", "objective", "beep", "go", "win", "lose"]
	var bad: Array = []
	for id in ids:
		var st := Audio.get_stream(id)
		if st == null or not (st is AudioStreamWAV) or st.get_length() < 0.02:
			bad.append(id)
	check("All %d sound effects are generated" % ids.size(), bad.is_empty(), str(bad))
	var music: AudioStream = Audio._synth("music_menu")
	check("Menu music loop is generated (%.1f s)" % music.get_length(), music != null and music.get_length() > 5.0)
	var saved: Dictionary = Stats.data.duplicate(true)
	Stats.data.xp = 0
	check("New player is level 1", Stats.level() == 1 and Stats.title() == "ROOKIE")
	var r := Stats.add_xp(Stats.xp_for_level(1) + Stats.xp_for_level(2) + 10)
	check("XP raises the level (1 -> %d)" % int(r.new_level), int(r.new_level) == 3)
	check("Level 3 unlocks the GOLD trim", "GOLD" in r.unlocked and Stats.is_trim_unlocked(1) and not Stats.is_trim_unlocked(2))
	check("Title changes with level", Stats.title() == "CONTENDER")
	Stats.data = saved
	Stats.save_stats()


func _test_bonuses_minimap_scoreboard() -> void:
	print("\n# Bonuses, minimap and scoreboard")
	var g := await _start_game(0, 1, 3, 120.0)
	var p: PlayerActor = g.player
	check("Bonuses are placed on the map (%d)" % g.pickups.size(), g.pickups.size() >= 3)
	var types := {}
	for pk in g.pickups:
		types[pk.type] = pk
	check("All three bonus types exist", types.has("speed") and types.has("armor") and types.has("energy"))
	for a in g.actors:
		if a != p:
			a.set_physics_process(false)
			a.global_position = Vector3(50, 0.1, 50)
	# Energy
	p.hp = 30.0
	p.regen_delay = 99.0
	var e: Pickup = types["energy"]
	p.global_position = e.global_position + Vector3(0, 0.1, 0)
	await frames(3)
	check("ENERGY bonus restores full energy", p.hp >= Weapons.MAX_HP and not e.available)
	# Speed
	var sp: Pickup = types["speed"]
	p.global_position = sp.global_position + Vector3(0, 0.1, 0)
	await frames(3)
	check("SPEED bonus gives a speed boost", p.speed_boost > 5.0)
	# Armor
	var ar: Pickup = types["armor"]
	p.global_position = ar.global_position + Vector3(0, 0.1, 0)
	await frames(3)
	check("ARMOR bonus gives armor", p.armor >= Pickup.ARMOR_AMOUNT - 0.1)
	var enemy: Actor = null
	for a in g.actors:
		if a.team != p.team:
			enemy = a
			break
	enemy.shield_time = 0.0
	if enemy.is_out:
		enemy.respawn()
		enemy.shield_time = 0.0
	p.hp = Weapons.MAX_HP
	g.apply_damage(enemy, p, 40.0, p.global_position)
	check("Armor absorbs damage before energy", p.hp >= Weapons.MAX_HP - 0.1 and p.armor < Pickup.ARMOR_AMOUNT)
	check("Taken bonus respawns later", not e.available and e.respawn_left > 0.0)
	# Minimap & scoreboard
	check("Minimap is shown", g.hud.minimap != null and g.hud.minimap.is_visible_in_tree())
	Input.action_press("scoreboard")
	await frames(20)
	check("TAB shows the scoreboard", g.hud.scoreboard.visible and g.hud._sb_grid.get_child_count() >= 6 * (g.actors.size() + 1) - 6)
	Input.action_release("scoreboard")
	await frames(3)
	check("Releasing TAB hides the scoreboard", not g.hud.scoreboard.visible)
	g.queue_free()
	await frames(5)


func _test_training() -> void:
	print("\n# Training tutorial")
	var saved: Dictionary = Stats.data.duplicate(true)
	Game.training = true
	var g := await _start_game(0, 0, 2, 3600.0)
	check("Training runs on the BASE map", g.map.map_title == "BASE")
	check("Training spawns the player and 3 targets only", g.actors.size() == 4)
	var tm = g.mode
	check("Training starts at step 1", tm.step == 0)
	# Real input for the first steps
	var p: PlayerActor = g.player
	p.yaw += 3.0
	await frames(70)
	check("Step LOOK completes after looking around", tm.step >= 1)
	p.yaw = 0.0
	Input.action_press("move_forward")
	await seconds(2.5)
	Input.action_release("move_forward")
	await frames(70)
	check("Step MOVE completes after walking", tm.step >= 2)
	# Fast-forward the remaining steps
	var guard := 0
	while g.state == "playing" and guard < 40:
		tm.complete_step()
		await frames(60)
		guard += 1
	check("All training steps can be completed (%d)" % tm.STEPS.size(), tm.step >= tm.STEPS.size())
	check("Training ends with the results screen", g.state == "ended")
	await seconds(3.0)
	check("Training gives XP", int(g.xp_result.get("gained", 0)) > 0 and g.results.shown)
	Game.training = false
	g.queue_free()
	await frames(5)
	Stats.data = saved
	Stats.save_stats()


func _test_new_features() -> void:
	print("\n# Rules, weather, achievements, orders, spectator, gamepad, accessibility, language, lobby")
	var rules_backup: Dictionary = Settings.data.rules.duplicate()
	var stats_backup: Dictionary = Stats.data.duplicate(true)
	# Custom rules
	Settings.data.rules = {"time": 1, "target": 1, "weapons": 3, "pickups": false, "respawn": 0, "time_of_day": 3, "weather": 1}
	Game.duration_override = -1.0
	var g := _setup_game(2, 0, 3)
	await frames(3)
	while g.state == "countdown":
		await frames(1)
	check("Rule: match time 3 min", is_equal_approx(g.time_left + g.elapsed, 180.0) or absf(g.mode.duration - 180.0) < 0.1)
	check("Rule: score target x0.5", g.mode.target_score == maxi(1, int(round(clampi(3 * 6, 15, 50) * 0.5))))
	check("Rule: Rail Lance only", g.player.weapon_index == 2 and g.allowed_weapons == [2])
	g.player.select_weapon(0)
	check("Rule: disallowed weapons cannot be selected", g.player.weapon_index == 2)
	check("Rule: bonuses off", g.pickups.is_empty())
	check("Rule: fast respawn (1 s)", is_equal_approx(g.respawn_time, 1.0))
	check("Weather: rain at night", g.map.weather == "rain" and g.map.time_of_day == "night" and g.map.ambient_kind == "rain")
	var lights: int = g.map.find_children("*", "OmniLight3D", true, false).size()
	check("Night adds street lights (%d)" % lights, lights >= 6)
	g.queue_free()
	await frames(5)
	Settings.data.rules = rules_backup
	# Orders, spectator, achievements
	g = await _start_game(0, 1, 4, 120.0)
	var p: PlayerActor = g.player
	g.give_order("defend")
	var mate: BotActor = null
	for a in g.actors:
		if a is BotActor and a.team == p.team:
			mate = a
	check("Order DEFEND reaches teammates", mate != null and not g.order_goal(mate).is_empty())
	g.give_order("defend")
	check("Giving the same order again cancels it", g.team_order.is_empty())
	Stats.data.achievements = {}
	var enemy: Actor = null
	for a in g.actors:
		if a.team != p.team:
			enemy = a
			break
	if enemy.is_out:
		enemy.respawn()
	enemy.shield_time = 0.0
	g.apply_damage(p, enemy, 500.0, enemy.global_position)
	check("Achievement FIRST TAG unlocks", Stats.has_achievement("first_tag"))
	p.shield_time = 0.0
	if p.is_out:
		await seconds(1.5)
	p.shield_time = 0.0
	for a in g.actors:
		if a.team != p.team and not a.is_out:
			enemy = a
	g.apply_damage(enemy, p, 500.0, p.global_position)
	await frames(5)
	check("Spectator camera watches the tagger", p.is_out and p.spectating == enemy)
	await seconds(3.5)
	check("Camera returns after respawn", not p.is_out and p.spectating == null)
	# Gamepad
	var jm := InputEventJoypadMotion.new()
	jm.axis = JOY_AXIS_LEFT_Y
	jm.axis_value = -1.0
	Input.parse_input_event(jm)
	await frames(2)
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	check("Gamepad left stick moves (%.2f)" % iv.y, iv.y < -0.5)
	jm.axis_value = 0.0
	Input.parse_input_event(jm)
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_A
	check("Gamepad A = jump", InputMap.event_is_action(jb, "jump"))
	var rt := InputEventJoypadMotion.new()
	rt.axis = JOY_AXIS_TRIGGER_RIGHT
	rt.axis_value = 1.0
	check("Gamepad RT = fire", InputMap.event_is_action(rt, "tag"))
	g.queue_free()
	await frames(5)
	# Accessibility
	Settings.data.gameplay.colorblind = true
	check("Colour-blind palette (orange team)", Game.team_color(1).g > 0.5)
	Settings.data.gameplay.colorblind = false
	Settings.data.gameplay.ui_scale = 1.2
	Settings.apply_ui()
	check("Interface scale applied", is_equal_approx(get_tree().root.content_scale_factor, 1.2))
	Settings.data.gameplay.ui_scale = 1.0
	Settings.apply_ui()
	# Language
	Settings.data.gameplay.language = "ru"
	Settings.apply_ui()
	check("Russian language: menu", TranslationServer.translate("PLAY") == "ИГРАТЬ" and tr("SETTINGS") == "НАСТРОЙКИ")
	check("Russian language: formatted HUD text", (tr("FIRST TO %d") % 30) == "ДО 30 ОЧКОВ")
	var untranslated: Array = []
	for k in ["START MATCH", "VICTORY", "ENERGY", "MATCH RULES", "HOST GAME", "Tag opponents to score for your team"]:
		if tr(k) == k:
			untranslated.append(k)
	check("Russian translations present", untranslated.is_empty(), str(untranslated))
	Settings.data.gameplay.language = "en"
	Settings.apply_ui()
	check("Back to English", tr("PLAY") == "PLAY")
	# Lobby host / leave
	check("Can host an online game", Net.host(7790) and Net.is_online and Net.is_host and Net.players.size() == 1)
	Net.leave()
	check("Leaving closes the session", not Net.is_online)
	Stats.data = stats_backup
	Stats.save_stats()


func _test_voice_replay_photo() -> void:
	print("\n# Announcer, killcam, match replay, photo mode, new map and modes")
	var missing: Array = []
	for lang in ["en", "ru"]:
		for f in ["fight", "victory", "defeat", "draw", "zone_captured", "zone_lost", "flag_taken", "our_flag_taken", "flag_captured",
				"enemy_scored", "flag_returned", "hill_moved", "hill_ours", "one_minute", "ten_seconds", "double_tag", "triple_tag",
				"tagged", "achievement", "level_up", "order_attack", "order_defend", "order_follow", "lead_taken", "lead_lost",
				"challenge_done", "core_collected", "enemy_near"]:
			if not ResourceLoader.exists("res://assets/audio/voice/%s/%s.wav" % [lang, f]):
				missing.append(lang + "/" + f)
	check("Announcer voice lines exist (EN + RU)", missing.is_empty(), str(missing))
	Audio.voice_log.clear()
	Audio._voice_last.clear()
	var g := await _start_game(4, 5, 3, 90.0)
	check("Harbor map loads with navigation", g.map.map_title == "HARBOR" and NavigationServer3D.map_get_iteration_id(g.get_world_3d().navigation_map) > 0)
	check("Announcer says FIGHT at the start", "fight" in Audio.voice_log, str(Audio.voice_log))
	check("King of the Hill: hill placed", g.mode.hill != null and g.mode.zones.size() == 1)
	await seconds(2.0)
	check("Match is being recorded (%d frames)" % g.recorder.times.size(), g.recorder.times.size() >= 30)
	# Killcam: player gets tagged by an enemy
	var p: PlayerActor = g.player
	var enemy: Actor = null
	for a in g.actors:
		if a.team != p.team and not a.is_out:
			enemy = a
	p.shield_time = 0.0
	g.apply_damage(enemy, p, 500.0, p.global_position)
	await seconds(1.0)
	check("Killcam starts after being tagged", g.replay != null and g.replay.mode == "killcam" and g.replay.is_active())
	check("Killcam hides the real actors", not enemy.visible)
	await seconds(3.0)
	check("Killcam ends on respawn and restores actors", g.replay == null and enemy.visible and not p.is_out)
	check("Camera returns to the player", g.get_viewport().get_camera_3d() == p.camera)
	# Photo mode
	g.open_photo_mode()
	await frames(3)
	check("Photo mode pauses the match and hides the HUD", get_tree().paused and not g.hud.visible and g.photo != null)
	var path: String = await g.photo.take_shot()
	check("Photo mode saves a screenshot", FileAccess.file_exists(path), path)
	DirAccess.remove_absolute(path)
	g.photo.close()
	await frames(3)
	check("Photo mode closes and resumes", not get_tree().paused and g.hud.visible and g.photo == null)
	g.queue_free()
	await frames(5)
	# Full replay after a short CTF match
	g = await _start_game(4, 4, 3, 12.0)
	while g.state != "ended":
		await frames(10)
	await seconds(3.0)
	check("CTF: two flags on their bases", g.mode.flags.size() == 2)
	check("Results offer WATCH REPLAY", g.results.buttons.has("replay"))
	g.watch_replay()
	await frames(10)
	var r: ReplayViewer = g.replay
	check("Full replay starts and hides the results", r != null and r.mode == "full" and not g.results.visible)
	var t_before := r.t
	await seconds(1.0)
	check("Replay time advances", r.t > t_before)
	var ghosts_visible := 0
	for gh in r._ghosts:
		if gh.visible:
			ghosts_visible += 1
	check("Replay shows the participants (%d)" % ghosts_visible, ghosts_visible >= 4)
	r.stop()
	await frames(3)
	check("Closing the replay brings the results back", g.replay == null and g.results.visible)
	g.queue_free()
	await frames(5)


func _test_daily_and_look() -> void:
	print("\n# Daily challenges, appearance editor, character models")
	var stats_backup: Dictionary = Stats.data.duplicate(true)
	Stats.data.erase("daily")
	Stats.data["daily"] = {}
	var list := DailyChallenges.current()
	check("Three daily challenges for today", list.size() == 3 and String(Stats.data.daily.date) == DailyChallenges.today())
	var first: Dictionary = DailyChallenges.def(String(list[0].id))
	var xp_before := int(Stats.data.xp)
	var done := DailyChallenges.add(String(first.kind), int(first.target))
	check("Completing a challenge gives XP (+%d)" % int(first.xp), done.size() == 1 and int(Stats.data.xp) == xp_before + int(first.xp))
	check("Completed challenge is not counted twice", DailyChallenges.add(String(first.kind), 5).is_empty())
	check("Challenge texts are filled in", DailyChallenges.text(String(list[1].id)).find("%") < 0)
	Stats.data = stats_backup
	Stats.save_stats()
	# Appearance editor
	var look_backup: Dictionary = Game.look.duplicate()
	var cm := CharacterModel.new()
	add_child(cm)
	cm.build(0, Game.team_color(0))
	var meshes := 0
	var proxies := 0
	var fars := 0
	var casting := 0
	for mi in cm.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("ShadowProxy"):
			proxies += 1
		elif mi.name.begins_with("FarLOD"):
			fars += 1
		else:
			meshes += 1
			if mi.name == "Merged" and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casting += 1
	check("Character parts are merged into few meshes (%d)" % meshes, meshes <= 40)
	check("Shadows use one simple caster per bone (%d), detailed parts cast none" % proxies, proxies >= 8 and casting == 0)
	check("Far characters use a one-surface LOD per bone (%d)" % fars, fars == proxies)
	var before_aabb := _model_height(cm)
	cm.apply_look({"head": 6, "suit": 2, "visor": 3, "emblem": 1, "skin": 5})
	check("Look is applied (beanie, olive suit, emblem)", int(cm.look.head) == 6 and int(cm.look.suit) == 2)
	cm.apply_look({"head": 2})
	check("Full helmet changes the silhouette", absf(_model_height(cm) - before_aabb) > 0.001)
	cm.move_local = Vector2(1, 0)
	cm.move_speed = 4.0
	for i in 30:
		await frames(1)
	check("Strafing turns the hips", absf(cm.hips.rotation.y) > 0.2)
	cm.flinch(1.0)
	await frames(2)
	check("Hit flinch moves the torso", cm.torso.rotation.x > 0.05)
	cm.queue_free()
	Game.look = {"head": 5, "suit": 4, "visor": 2, "emblem": 3, "skin": 1}
	Game.save_selection()
	Settings.load_settings()
	Game._load_from_settings()
	check("Look is saved and loaded", int(Game.look.head) == 5 and int(Game.look.emblem) == 3)
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await frames(5)
	menu.show_section("CUSTOMIZE LOOK")
	await frames(5)
	check("CUSTOMIZE LOOK menu opens", menu.current_section == "CUSTOMIZE LOOK" and menu.current_panel != null)
	check("Menu shows daily challenges on the home screen", menu._daily_panel != null)
	menu.queue_free()
	await frames(3)
	Game.look = look_backup
	Game.save_selection()


func _test_weapon_models() -> void:
	print("\n# Detailed weapons, first-person hands and animations")
	for i in 3:
		var w := Weapons.build_mesh(i, Color(0.2, 0.5, 1.0))
		var body: MeshInstance3D = w.get_node_or_null("Body")
		var tris := 0
		if body:
			for si in body.mesh.get_surface_count():
				tris += body.mesh.surface_get_array_len(si) / 3
		check("%s model is detailed (%d triangles, %d materials)" % [Weapons.def(i).name, tris, body.mesh.get_surface_count() if body else 0],
			body != null and tris > 800 and tris < 20000 and w.has_node("FX"))
		w.free()
	var g := await _start_game(3, 0, 2, 60.0)
	var p: PlayerActor = g.player
	p.set_camera_mode(0)
	p.select_weapon(1)
	await frames(5)
	var vm := p.viewmodel
	check("First-person view shows both hands", vm.find_child("RightArm", true, false) != null and vm.find_child("LeftArm", true, false) != null)
	var leds := 0
	for n in vm.find_children("Led*", "", true, false):
		if (n as Node3D).visible:
			leds += 1
	check("Scatter ammo LEDs match the ammo (%d)" % leds, leds == p.ammo[1])
	var fx: WeaponFX = vm.find_child("FX", true, false)
	p.fire_cooldown = 0.0
	p.fire_at(p.global_position + p.get_forward() * 10.0 + Vector3(0, 1.3, 0))
	await frames(3)
	check("Barrel heats up after a shot", fx.heat_level > 0.2)
	var leds2 := 0
	for n in vm.find_children("Led*", "", true, false):
		if (n as Node3D).visible:
			leds2 += 1
	check("One LED goes out per shot", leds2 == leds - 1)
	p.select_weapon(0)
	await seconds(0.5)
	p.ammo[0] = 3
	p.start_reload()
	await frames(3)
	var cell: Node3D = vm.find_child("Cell", true, false)
	check("Reload hides the energy cell", cell != null and not cell.visible)
	await seconds(float(Weapons.def(0).reload) + 0.3)
	cell = vm.find_child("Cell", true, false)
	check("Cell is back after the reload", cell != null and cell.visible)
	var ev := InputEventAction.new()
	ev.action = "inspect"
	ev.pressed = true
	p._unhandled_input(ev)
	check("Inspect animation starts", p._vm_inspect > 0.0)
	p.select_weapon(2)
	await frames(3)
	check("Weapon switch plays the draw animation", p._vm_draw < 1.0)
	var rail_fx: WeaponFX = vm.find_child("FX", true, false)
	await seconds(1.5)
	var coil: MeshInstance3D = vm.find_child("Coil4", true, false)
	check("Rail Lance coils glow when charged", coil != null and (coil.material_override as StandardMaterial3D).emission_energy_multiplier > 1.5)
	g.queue_free()
	await frames(5)


func _test_new_weapons_and_rewards() -> void:
	print("\n# Nova Launcher, Arc Caster, medals, weapon skins, rewards menu")
	var g := await _start_game(3, 0, 3, 120.0)
	var p: PlayerActor = g.player
	var enemies: Array = []
	for a in g.actors:
		if a.team != p.team:
			enemies.append(a)
			a.set_physics_process(false)
	for a in g.actors:
		if a is BotActor and a.team == p.team:
			a.global_position = Vector3(40, 0.2, 40)
			a.set_physics_process(false)
	var e1: Actor = enemies[0]
	var e2: Actor = enemies[1]
	var fwd := p.get_forward()
	var right := Vector3(-fwd.z, 0, fwd.x)
	e1.global_position = p.global_position + fwd * 7.0
	e2.global_position = p.global_position + fwd * 7.0 + right * 1.6
	enemies[2].global_position = Vector3(-40, 0.2, -40)
	for e in [e1, e2]:
		e.shield_time = 0.0
		e.hp = 100.0
	await frames(5)
	p.select_weapon(3)
	await seconds(0.4)
	p.fire_cooldown = 0.0
	p.fire_at(e1.global_position + Vector3(0, 0.3, 0))
	await seconds(1.2)
	check("Nova grenade hurts the target (energy %.0f)" % e1.hp, e1.hp < 100.0 or e1.is_out)
	check("Nova splash also hits the neighbour (energy %.0f)" % e2.hp, e2.hp < 100.0 or e2.is_out)
	await seconds(4.0)
	for e in [e1, e2]:
		if e.is_out:
			e.respawn()
		e.shield_time = 0.0
		e.hp = 100.0
		e.armor = 0.0
	e1.global_position = p.global_position + fwd * 6.0
	e2.global_position = p.global_position + fwd * 6.0 + right * 2.0
	await frames(5)
	p.select_weapon(4)
	await seconds(0.4)
	p.fire_cooldown = 0.0
	p.fire_at(e1.get_chest_position())
	await frames(3)
	check("Arc Caster hits the target (energy %.0f)" % e1.hp, e1.hp < 100.0)
	check("Arc jumps to a second opponent (energy %.0f)" % e2.hp, e2.hp < 100.0)
	g.queue_free()
	await frames(5)
	# bots pick the new weapons
	g = await _start_game(0, 0, 5, 60.0)
	var used := {}
	for k in 60:
		await frames(30)
		for a in g.actors:
			if a is BotActor:
				used[a.weapon_index] = true
	check("Bots use the Nova Launcher and the Arc Caster (%s)" % str(used.keys()), used.has(3) and used.has(4))
	g.queue_free()
	await frames(5)
	# medals and skins
	var medals := Rewards.evaluate({"is_best": true, "score": 12, "tags_w": [0, 4, 3, 3, 4], "streak": 5, "captures": 3,
		"times_tagged": 0, "duration": 120.0, "pickups": 3})
	check("All medal rules work (%d)" % medals.size(), medals.size() == Rewards.MEDALS.size())
	var stats_backup: Dictionary = Stats.data.duplicate(true)
	Stats.data.xp = 0
	check("Gold skin is locked at level 1", not Rewards.is_unlocked(Rewards.skin_index("gold")))
	Game.weapon_skin = "gold"
	check("Locked skin falls back to STANDARD", Game.active_skin_id() == "standard")
	Stats.data.xp = 99999
	check("Gold skin unlocks at a high level", Rewards.is_unlocked(Rewards.skin_index("gold")) and Game.active_skin_id() == "gold")
	var w := Weapons.build_mesh(0, Color(0.2, 0.5, 1.0), "gold")
	var body: MeshInstance3D = w.get_node("Body")
	var golden := false
	for si in body.mesh.get_surface_count():
		var mm: StandardMaterial3D = body.mesh.surface_get_material(si)
		if mm.metallic >= 0.99 and mm.albedo_color.r > 0.9:
			golden = true
	check("Gold skin paints the weapon", golden)
	w.free()
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await frames(5)
	menu.show_section("REWARDS")
	await frames(5)
	check("REWARDS menu opens and the hero shows the weapon", menu.current_section == "REWARDS" and menu.hero.armed)
	menu.queue_free()
	await frames(3)
	Game.weapon_skin = "standard"
	Stats.data = stats_backup
	Stats.save_stats()


func _model_height(n: Node3D) -> float:
	var top := -INF
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var ab: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		top = maxf(top, ab.end.y)
	return top


func _test_audio_world() -> void:
	print("\n# Sound design: recorded effects, variations, 3D sound, ambience, music")
	var need := ["shoot_blaster", "shoot_scatter", "shoot_rail", "shoot_nova", "shoot_arc", "nova_boom", "shot_far",
		"reload_blaster", "reload_scatter", "reload_rail", "reload_nova", "reload_arc", "dry_fire", "weapon_switch",
		"whiz_1", "impact_1", "impact_metal_1", "heartbeat", "whoosh", "back", "locked", "unlock", "medal", "level_up",
		"achievement", "chat", "crouch", "thunder_1"]
	var missing: Array = []
	for id in need:
		if Audio._load_override(id) == null:
			missing.append(id)
	check("All %d recorded sound effects load" % need.size(), missing.is_empty(), str(missing))
	var surf_ok := true
	for s in ["concrete", "metal", "sand", "grass", "wet"]:
		var seen := {}
		for i in 40:
			seen[Audio.pick("step_" + s)] = true
		surf_ok = surf_ok and seen.size() >= 3
	check("Footsteps have several variations for each ground type", surf_ok)
	var loops := ["amb_city", "amb_desert", "amb_harbor", "amb_industrial", "amb_base", "amb_menu", "amb_night", "rain",
		"music_menu", "music_game", "music_tension"]
	var bad: Array = []
	for id in loops:
		var st := Audio._load_override(id)
		if st == null or st.get_length() < 10.0:
			bad.append(id)
	check("Ambience loops and 3 music tracks load (ogg)", bad.is_empty(), str(bad))
	for mi in Game.MAPS.size():
		var g := await _start_game(mi, 0, 2, 90.0)
		var amb := Audio.ambience_id()
		check("%s: ambience '%s', footsteps on %s" % [g.map.map_title, amb, g.player.surface()],
			amb == String(g.map.ambience) and amb.begins_with("amb_") and g.player.surface() in ["concrete", "sand", "grass", "metal"])
		if mi < Game.MAPS.size() - 1:
			g.queue_free()
			await frames(3)
			continue
		var p: PlayerActor = g.player
		Audio.log_3d.clear()
		p.select_weapon(2)
		await seconds(0.3)
		p.select_weapon(0)
		await seconds(0.4)
		p.fire_at(p.global_position + p.get_forward() * 20.0 + Vector3(0, 1.2, 0))
		await frames(2)
		check("Weapon switch and shot play positional 3D sounds", "weapon_switch" in Audio.log_3d and "shoot_blaster" in Audio.log_3d, str(Audio.log_3d))
		var cam := get_viewport().get_camera_3d()
		var c := cam.global_position
		var side := cam.global_transform.basis.x
		var whizzed := Audio.whiz(c + side * 0.8 - cam.global_transform.basis.z * 20.0, c + side * 0.8 + cam.global_transform.basis.z * 20.0)
		var far_miss := Audio.whiz(c + side * 9.0 - cam.global_transform.basis.z * 20.0, c + side * 9.0 + cam.global_transform.basis.z * 20.0)
		check("Near miss whizzes past the head, a far shot does not", whizzed and not far_miss)
		p.hp = 20.0
		await frames(3)
		check("Low energy plays a heartbeat", Audio.heartbeat_on())
		p.hp = 100.0
		await frames(3)
		check("Heartbeat stops when energy is back", not Audio.heartbeat_on())
		Audio.set_player_state(true, 0.0)
		var muffled := Audio.is_muffled()
		Audio.set_player_state(false, 1.0)
		check("World sound is muffled while tagged out", muffled and not Audio.is_muffled())
		g.time_left = 61.0
		g._voice_prev_time = 61.0
		await seconds(1.2)
		check("Last minute switches to the tension music", Audio.music_id() == "tension", Audio.music_id())
		g.queue_free()
		await frames(3)


func _start_game(map_i: int, mode_i: int, team_size := 3, duration := 60.0) -> Node:
	var g := _setup_game(map_i, mode_i, team_size, duration)
	await frames(2)
	# Skip the countdown
	while g.state == "countdown":
		await frames(1)
	return g


# ================================================================= full matches
func _test_match(map_i: int, mode_i: int) -> void:
	var label := "%s / %s" % [Game.MAPS[map_i].name, Game.MODES[mode_i].name]
	print("\n# Match: " + label)
	var duration := 75.0
	var t0 := Time.get_ticks_msec()
	var matches_before: int = int(Stats.data.matches)
	var g := await _start_game(map_i, mode_i, 4, duration)
	var bots: Array = g.actors.filter(func(a): return a is BotActor)
	check("[%s] all participants spawned (%d)" % [label, g.actors.size()], g.actors.size() == 8)
	var start_pos := {}
	for b in bots:
		start_pos[b] = b.global_position
	# Player keeps walking in a small circle so they participate a bit.
	var max_spin := 0.0
	var fell := 0
	var stuck_far := 0
	var bot_dist := {}
	for b in bots:
		bot_dist[b] = 0.0
	var last := {}
	for b in bots:
		last[b] = b.global_position
	var yaw_samples := {}
	var t := 0.0
	while g.state == "playing":
		await frames(30)
		t += 0.5
		for b in bots:
			if not is_instance_valid(b):
				continue
			if b.global_position.y < -2.0:
				fell += 1
			if not b.is_out:
				bot_dist[b] += Vector2(b.global_position.x - last[b].x, b.global_position.z - last[b].z).length()
			last[b] = b.global_position
			if not bounds_ok(g.map, b.global_position):
				stuck_far += 1
		if t > duration + 5.0:
			break
	var avg := 0.0
	var min_d := INF
	for b in bots:
		avg += bot_dist[b]
		min_d = minf(min_d, bot_dist[b])
	avg /= maxf(1.0, bots.size())
	check("[%s] bots move around the map (avg %.0f m, min %.0f m)" % [label, avg, min_d], avg > 60.0 and min_d > 15.0)
	check("[%s] no bot fell off the map" % label, fell == 0)
	check("[%s] all participants stay inside the arena" % label, stuck_far == 0)
	var total_tags := 0
	for a in g.actors:
		total_tags += a.tags
	check("[%s] tags happen during the match (%d)" % [label, total_tags], total_tags > 0)
	match Game.MODES[mode_i].id:
		"team_score":
			check("[%s] team points equal tags between teams" % label, g.team_scores[0] + g.team_scores[1] == total_tags)
		"capture_point":
			var owned := 0
			for z in g.mode.zones:
				if z.owner_team >= 0:
					owned += 1
			check("[%s] zones get captured (owned now: %d, scores %s)" % [label, owned, str(g.team_scores)], g.team_scores[0] + g.team_scores[1] > 0)
		"objective_race":
			check("[%s] objectives progress (cores %s, stages %s)" % [label, str(g.mode.cores_count), str(g.mode.stage)], g.mode.cores_count[0] + g.mode.cores_count[1] > 0)
		"free_for_all":
			var sum := 0
			for a in g.actors:
				sum += a.score
			check("[%s] individual scores equal tags (FFA)" % label, sum == total_tags)
		"ctf":
			check("[%s] flags get taken (%d, captures %s)" % [label, g.mode.taken_count, str(g.team_scores)], g.mode.taken_count > 0)
		"koth":
			check("[%s] the hill is held and scores (%s)" % [label, str(g.team_scores)], g.team_scores[0] + g.team_scores[1] > 0)
	check("[%s] match ends (timer or score)" % label, g.state == "ended", "state=" + g.state)
	check("[%s] timer counted down" % label, g.time_left < duration)
	check("[%s] statistics recorded" % label, int(Stats.data.matches) == matches_before + 1)
	await seconds(3.0)
	check("[%s] results screen shown" % label, g.results.shown and g.results.buttons.size() >= 3)
	print("    (simulated %.0f s of play in %.1f s real time)" % [g.elapsed, (Time.get_ticks_msec() - t0) / 1000.0])
	g.queue_free()
	await frames(5)


func bounds_ok(map: MapBase, p: Vector3) -> bool:
	return p.x > map.bounds.position.x - 1.0 and p.x < map.bounds.end.x + 1.0 and p.z > map.bounds.position.y - 1.0 and p.z < map.bounds.end.y + 1.0


func _test_results_buttons() -> void:
	print("\n# Results screen buttons")
	var g := await _start_game(1, 0, 2, 3.0)
	while g.state != "ended":
		await frames(10)
	await seconds(3.0)
	check("Results screen has PLAY AGAIN / CHANGE MAP / MAIN MENU", g.results.buttons.has("play_again") and g.results.buttons.has("change_map") and g.results.buttons.has("main_menu"))
	g.queue_free()
	await frames(5)
	# The menu opens MAP SELECTION when coming from CHANGE MAP
	Game.menu_open_panel = "map"
	var menu: Node = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await frames(5)
	check("CHANGE MAP opens the menu on MAP SELECTION", menu.current_section == "MAP SELECTION")
	menu.queue_free()
	await frames(3)
	Game.duration_override = -1.0
	# Pressing the real button starts the scene transition (last test: runner is replaced)
	var g2 := await _start_game(1, 0, 2, 2.0)
	while g2.state != "ended":
		await frames(10)
	await seconds(3.0)
	g2.results.buttons.main_menu.pressed.emit()
	await frames(2)
	check("MAIN MENU button starts the transition to the menu", Scenes.is_busy() and Game.menu_open_panel == "")
	g2.queue_free()
