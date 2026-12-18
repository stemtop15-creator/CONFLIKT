extends Node
## Two-process network test:
##   godot --headless --path . res://tests/net_test.tscn -- host  /tmp/net_host.json
##   godot --headless --path . res://tests/net_test.tscn -- client /tmp/net_client.json
## The runner moves itself to the scene root so it survives scene changes.

var role := "host"
var out_path := "/tmp/net.json"
var res := {}
var t := 0.0
var phase := "start"
var start_pos := Vector3.ZERO
var g: Node = null


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "host"
	out_path = args[1] if args.size() > 1 else "/tmp/net_%s.json" % role
	var runner := Node.new()
	runner.set_script(get_script())
	runner.set_meta("is_runner", true)
	if not has_meta("is_runner"):
		set_process(false)
		get_tree().root.add_child.call_deferred(runner)
		return
	Net.my_name = role.to_upper()
	Net.status_changed.connect(func(msg: String) -> void: print("[", role, "] ", msg))
	Settings.data.rules = Settings._defaults().rules
	var relay := OS.get_environment("NET_TRANSPORT") == "relay"
	if relay:
		Settings.data["online"] = {"relay": OS.get_environment("RELAY_URL") if OS.get_environment("RELAY_URL") != "" else "ws://127.0.0.1:8090"}
		res["transport"] = "relay"
		if role == "host":
			Net.host_online()
			while Net.room_code == "" and Net.is_online:
				await get_tree().create_timer(0.1).timeout
			res["room_code"] = Net.room_code
			var f := FileAccess.open("/tmp/net_code.txt", FileAccess.WRITE)
			f.store_string(Net.room_code)
			f.close()
		else:
			var waited := 0.0
			while not FileAccess.file_exists("/tmp/net_code.txt") and waited < 20.0:
				await get_tree().create_timer(0.2).timeout
				waited += 0.2
			var code := FileAccess.get_file_as_string("/tmp/net_code.txt").strip_edges()
			res["room_code"] = code
			# a wrong code must be refused cleanly first
			Net.join_code("ZZZZZ")
			var w2 := 0.0
			while Net.is_online and w2 < 10.0:
				await get_tree().create_timer(0.1).timeout
				w2 += 0.1
			res["bad_code_refused"] = not Net.is_online
			Net.join_code(code.to_lower())
	elif role == "host":
		Net.host(7777)
	else:
		# Find the host through LAN discovery first.
		Net.start_discovery()
		var waited := 0.0
		while Net.servers.is_empty() and waited < 6.0:
			await get_tree().create_timer(0.25).timeout
			waited += 0.25
		res["discovered"] = Net.servers.size()
		var ip := "127.0.0.1"
		if not Net.servers.is_empty():
			ip = Net.servers.keys()[0]
			res["discovered_name"] = String(Net.servers[ip].get("name", ""))
		Net.stop_discovery()
		Net.join(ip, 7777)
	Net.chat_received.connect(func(sender: String, text: String, _c: Color) -> void:
		res["chat_" + role] = res.get("chat_" + role, []) + ["%s:%s" % [sender, text]])


func _process(delta: float) -> void:
	if not has_meta("is_runner"):
		return
	t += delta
	if t > 60.0:
		_finish("timeout in phase " + phase)
		return
	if role == "host":
		_host_step()
	else:
		_client_step()


func _game() -> Node:
	var cs := get_tree().current_scene
	return cs if cs and cs.scene_file_path == Game.GAME_SCENE else null


func _host_step() -> void:
	match phase:
		"start":
			if Net.players.size() >= 2:
				res["lobby_players"] = Net.players.size()
				Net.send_chat("hello from host")
				Game.mode = int(OS.get_environment("NET_MODE")) if OS.get_environment("NET_MODE") != "" else 1
				Game.map_index = 0
				Game.team_size = 2
				Game.difficulty = 1
				Net.start_match()
				phase = "loading"
		"loading":
			g = _game()
			if g and g.state == "playing":
				var ra: Actor = null
				for a in g.actors:
					if a is RemoteActor:
						ra = a
				res["remote_actor_spawned"] = ra != null
				res["actors_host"] = g.actors.size()
				if ra:
					start_pos = ra.global_position
					res["remote_ammo_start"] = ra.ammo[ra.weapon_index]
				phase = "playing"
				t = 0.0
		"playing":
			if t > 10.0:
				for a in g.actors:
					if a is RemoteActor:
						res["remote_moved_m"] = a.global_position.distance_to(start_pos)
						res["remote_ammo_end"] = a.ammo[a.weapon_index]
						res["remote_reloading"] = a.reload_left > 0.0
				res["host_state"] = g.state
				phase = "linger"
				t = 0.0
		"linger":
			# Keep the server alive so the client can finish its checks.
			if t > 8.0:
				_finish("")


func _client_step() -> void:
	match phase:
		"start":
			if Net.players.size() >= 2:
				res["client_in_lobby"] = true
				Net.send_chat("hi from client")
				phase = "loading"
		"loading":
			g = _game()
			if g and g.player and g.state == "playing":
				res["client_actors"] = g.actors.size()
				res["client_has_local_player"] = g.player.net_client
				start_pos = g.player.global_position
				g.player.net_move_override = Vector2(0, -1)
				g.player.force_fire = true
				phase = "playing"
				t = 0.0
		"playing":
			if t > 3.0:
				g.player.net_move_override = Vector2.ZERO
				g.player.force_fire = false
			if t > 13.0:
				res["client_moved_m"] = g.player.global_position.distance_to(start_pos)
				res["snapshots"] = g.net.snapshots_received()
				res["client_state"] = g.state
				res["zones_on_client"] = g.mode.zones.size() if "zones" in g.mode else 0
				res["timer_running"] = g.time_left < g.mode.duration
				var bots_moved := 0
				for a in g.actors:
					if a != g.player and a.has_meta("net_pos"):
						bots_moved += 1
				res["puppets_updated"] = bots_moved
				_finish("")


func _finish(err: String) -> void:
	res["error"] = err
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "  "))
	f.close()
	print("NET TEST ", role, " ", JSON.stringify(res))
	set_process(false)
	await get_tree().create_timer(1.0).timeout
	Net.leave()
	get_tree().quit()
