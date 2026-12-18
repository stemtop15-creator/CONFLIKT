extends Node
## Net (autoload "Net") — multiplayer: ONLINE by room code through the relay
## server (any network, also in the browser) and LAN / direct-IP using ENet.
## The HOST runs the whole simulation (bots, physics, scoring). CLIENTS send
## their input and receive snapshots 20 times per second (see match.gd).
## Lobby: players connect, pick a team, the host starts the match for everyone.

signal lobby_changed
signal status_changed(text: String)
signal session_ended(reason: String)

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 9
## Online relay (relay/server.js, deployed on Render). Can be changed in the menu.
const DEFAULT_RELAY := "wss://conflict-relay.onrender.com"
## Players with a different value cannot join each other's online rooms.
const NET_VERSION := "conflict-net-1"
const CONNECT_TIMEOUT := 75.0   # a sleeping free server may need ~1 minute to wake up

signal rooms_changed
## "lan" (ENet) or "online" (relay, room code)
var transport := "lan"
var room_code := ""
var rooms: Array = []              # public online rooms from the relay
var rooms_error := ""
var _connect_time := 0.0
var _room_update := 0.0
var _rooms_req: HTTPRequest

var is_online := false
var is_host := false
var my_name := "Player"
## peer_id -> {name, team, character, trim}
var players: Dictionary = {}
## Config sent by the host when the match starts.
var match_config: Dictionary = {}


## LAN discovery: the host broadcasts a small beacon, the multiplayer menu
## listens for it and lists the games found in the local network.
const DISCOVERY_PORT := 7778
signal servers_changed
signal chat_received(sender: String, text: String, color: Color)

var servers: Dictionary = {}          # ip -> {name, players, mode, map, state, port, seen}
var chat_log: Array = []              # [sender, text, color]
var _beacon: PacketPeerUDP
var _beacon_timer := 0.0
var _listener: PacketPeerUDP


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func my_id() -> int:
	return multiplayer.get_unique_id() if is_online else 1


func my_info() -> Dictionary:
	return {"name": my_name.substr(0, 16), "team": Game.player_team, "character": Game.character, "trim": Game.trim, "look": Game.look, "wskin": Game.active_skin_id()}


# ---------------------------------------------------------------- online (relay, room code)
func relay_url() -> String:
	var u := String(Settings.data.get("online", {}).get("relay", "")).strip_edges()
	return u if u != "" else DEFAULT_RELAY


func set_relay_url(u: String) -> void:
	if not Settings.data.has("online"):
		Settings.data["online"] = {}
	Settings.data.online["relay"] = u.strip_edges()
	Settings.save_settings()


static func online_available() -> bool:
	return ClassDB.class_exists("WebSocketPeer")


## Creates an online room; friends join with the code shown in the lobby.
func host_online() -> bool:
	return _start_relay({"op": "host", "name": my_name.substr(0, 16), "ver": NET_VERSION, "info": _room_info()}, true)


## Joins a friend's online room by its 5-letter code.
func join_code(code: String) -> bool:
	code = code.strip_edges().to_upper().replace(" ", "")
	if code.length() < 4:
		status_changed.emit("Enter the room code your friend sees (5 letters).")
		return false
	return _start_relay({"op": "join", "code": code, "ver": NET_VERSION}, false)


func _start_relay(first: Dictionary, as_host: bool) -> bool:
	leave()
	if not online_available():
		status_changed.emit("Online play is not available on this device.")
		return false
	var peer := RelayPeer.new()
	peer.relay_event.connect(_on_relay_event)
	var err := peer.start(relay_url(), first)
	if err != OK:
		status_changed.emit("Cannot reach the online server (error %d)." % err)
		return false
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = as_host
	transport = "online"
	room_code = ""
	players = {1: my_info()} if as_host else {}
	_connect_time = 0.0
	status_changed.emit("Connecting to the online server… (the first time it can take up to a minute)")
	lobby_changed.emit()
	return true


func is_connecting() -> bool:
	var p := multiplayer.multiplayer_peer
	return is_online and p != null and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING


func _on_relay_event(op: String, data: Dictionary) -> void:
	match op:
		"hosted":
			room_code = String(data.code)
			status_changed.emit(tr("ROOM CODE: %s — tell it to your friends") % room_code)
			lobby_changed.emit()
		"joined":
			room_code = String(data.code)
		"error":
			var msg := tr(String(data.get("msg", "Online error.")))
			leave()
			status_changed.emit(msg)
			session_ended.emit(msg)
		"closed":
			if is_online and transport == "online":
				var was_connected := room_code != ""
				leave()
				var msg := "Connection to the online server was lost." if was_connected else "Cannot reach the online server. Check your internet and try again."
				status_changed.emit(msg)
				session_ended.emit(msg)


func _room_info() -> Dictionary:
	var cs := get_tree().current_scene if is_inside_tree() else null
	var in_match: bool = cs != null and cs.scene_file_path == Game.GAME_SCENE
	return {"mode": Game.get_mode().name, "map": Game.get_map().name, "state": "playing" if in_match else "lobby",
		"players": players.size()}


## Downloads the list of public online rooms (also wakes the server up).
func refresh_rooms() -> void:
	if _rooms_req == null:
		_rooms_req = HTTPRequest.new()
		_rooms_req.timeout = CONNECT_TIMEOUT
		add_child(_rooms_req)
		_rooms_req.request_completed.connect(_on_rooms)
	_rooms_req.cancel_request()
	var url := relay_url().replace("wss://", "https://").replace("ws://", "http://").trim_suffix("/") + "/rooms"
	rooms_error = "…"
	if _rooms_req.request(url) != OK:
		rooms_error = "Cannot reach the online server."
		rooms_changed.emit()


func _on_rooms(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	rooms.clear()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		rooms_error = "Online server is not reachable right now."
	else:
		var d = JSON.parse_string(body.get_string_from_utf8())
		rooms_error = ""
		if typeof(d) == TYPE_DICTIONARY:
			for r in d.get("rooms", []):
				if String(r.get("ver", "")) in ["", NET_VERSION]:
					rooms.append(r)
	rooms_changed.emit()


# ---------------------------------------------------------------- host / join / leave
## ENet is not compiled into web builds, so the peer is created by name.
static func available() -> bool:
	return ClassDB.class_exists("ENetMultiplayerPeer") and OS.get_name() != "Web"


func _new_peer() -> MultiplayerPeer:
	return ClassDB.instantiate("ENetMultiplayerPeer") if available() else null


func host(port := DEFAULT_PORT) -> bool:
	leave()
	var peer = _new_peer()
	if peer == null:
		status_changed.emit("Online play is not available in the browser version.")
		return false
	var err: int = peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		status_changed.emit("Cannot host on port %d (error %d)" % [port, err])
		return false
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = true
	transport = "lan"
	room_code = ""
	players = {1: my_info()}
	status_changed.emit("Hosting on port %d. Your IP: %s" % [port, local_ip()])
	lobby_changed.emit()
	return true


func join(ip: String, port := DEFAULT_PORT) -> bool:
	leave()
	var peer = _new_peer()
	if peer == null:
		status_changed.emit("Online play is not available in the browser version.")
		return false
	var err: int = peer.create_client(ip.strip_edges(), port)
	if err != OK:
		status_changed.emit("Cannot connect (error %d)" % err)
		return false
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = false
	transport = "lan"
	room_code = ""
	players = {}
	status_changed.emit("Connecting to %s:%d…" % [ip, port])
	return true


func leave() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_online = false
	is_host = false
	room_code = ""
	transport = "lan"
	players = {}
	chat_log.clear()
	lobby_changed.emit()


func local_ip() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and not a.begins_with("172.17.")):
			return a
	return "127.0.0.1"


# ---------------------------------------------------------------- events
func _on_peer_connected(_id: int) -> void:
	pass


func _on_connected() -> void:
	status_changed.emit("Connected. Waiting for the host…")
	_register.rpc_id(1, my_info())


func _on_connection_failed() -> void:
	if transport == "online":
		return   # reported by _on_relay_event
	leave()
	status_changed.emit("Connection failed. Check the IP address and that the host is running.")


func _on_server_disconnected() -> void:
	if transport == "online" and not is_online:
		return
	leave()
	session_ended.emit("The host closed the game.")


func _on_peer_disconnected(id: int) -> void:
	if is_host and players.has(id):
		players.erase(id)
		_broadcast_lobby()


# ---------------------------------------------------------------- lobby RPCs
@rpc("any_peer", "reliable")
func _register(info: Dictionary) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	var counts := [0, 0]
	for p in players.values():
		counts[int(p.team)] += 1
	info["team"] = 0 if counts[0] <= counts[1] else 1
	info["name"] = String(info.get("name", "Player")).substr(0, 16)
	players[id] = info
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	lobby_changed.emit()
	_lobby_update.rpc(players)


@rpc("authority", "reliable")
func _lobby_update(p: Dictionary) -> void:
	players = p
	status_changed.emit("In lobby — %d player(s). Waiting for the host to start." % players.size())
	lobby_changed.emit()


## Ask the host to put me in the other team.
func switch_team() -> void:
	if is_host:
		players[1].team = 1 - int(players[1].team)
		_broadcast_lobby()
	else:
		_request_switch.rpc_id(1)


@rpc("any_peer", "reliable")
func _request_switch() -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host and players.has(id):
		players[id].team = 1 - int(players[id].team)
		_broadcast_lobby()


## Host only: start (or restart) the match for everybody.
func start_match() -> void:
	if not is_host:
		return
	players[1] = my_info().merged({"team": players[1].team}, true)
	var weather := int(Game.rule("weather"))
	if weather == 3:
		weather = [0, 0, 1, 2][randi() % 4]
	var cfg := {
		"mode": Game.mode, "map": Game.map_index, "team_size": Game.team_size, "difficulty": Game.difficulty,
		"rules": Settings.data.rules.duplicate(), "weather": weather, "players": players,
		"seed": randi(),
	}
	_start.rpc(cfg)


@rpc("authority", "call_local", "reliable")
func _start(cfg: Dictionary) -> void:
	match_config = cfg
	players = cfg.players
	Game.mode = int(cfg.mode)
	Game.map_index = int(cfg.map)
	Game.team_size = int(cfg.team_size)
	Game.difficulty = int(cfg.difficulty)
	Game.training = false
	var r: Dictionary = cfg.rules.duplicate()
	r["weather"] = int(cfg.weather)
	match_config["rules_resolved"] = r
	Scenes.change_scene(Game.GAME_SCENE)


## Host only: send everybody back to the lobby (main menu, multiplayer section).
func back_to_lobby() -> void:
	if is_host:
		_to_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func _to_lobby() -> void:
	Game.go_to_menu("multiplayer")


# ---------------------------------------------------------------- LAN discovery
func _process(delta: float) -> void:
	if is_online and transport == "online":
		var p := multiplayer.multiplayer_peer
		if p is RelayPeer:
			if p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
				_connect_time += delta
				if _connect_time > CONNECT_TIMEOUT:
					leave()
					status_changed.emit("The online server did not answer. Try again in a minute.")
					session_ended.emit("The online server did not answer.")
			elif is_host:
				_room_update -= delta
				if _room_update <= 0.0:
					_room_update = 2.0
					(p as RelayPeer).send_control({"op": "update", "name": my_name.substr(0, 16), "info": _room_info()})
	if is_online and is_host and available() and transport == "lan":
		_beacon_timer -= delta
		if _beacon_timer <= 0.0:
			_beacon_timer = 1.0
			_send_beacon()
	if _listener:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var pkt := _listener.get_packet()
			var ip := _listener.get_packet_ip()
			var info = JSON.parse_string(pkt.get_string_from_utf8())
			if typeof(info) != TYPE_DICTIONARY or info.get("game", "") != "CONFLICT":
				continue
			if ip == "" or (is_online and is_host and int(info.get("id", 0)) == _host_token):
				continue
			info["seen"] = Time.get_ticks_msec()
			var dup := false
			for other in servers.keys():
				if other != ip and int(servers[other].get("id", -1)) == int(info.get("id", -2)):
					servers[other].seen = info.seen   # same host heard on another address
					dup = true
			if dup:
				continue
			if not servers.has(ip):
				changed = true
			servers[ip] = info
		for ip in servers.keys():
			if Time.get_ticks_msec() - int(servers[ip].seen) > 4000:
				servers.erase(ip)
				changed = true
		if changed:
			servers_changed.emit()


var _host_token := randi()


func _send_beacon() -> void:
	if _beacon == null:
		_beacon = PacketPeerUDP.new()
		_beacon.set_broadcast_enabled(true)
	var cs := get_tree().current_scene
	var in_match: bool = cs != null and cs.scene_file_path == Game.GAME_SCENE
	var info := {
		"game": "CONFLICT", "id": _host_token, "name": my_name.substr(0, 16), "players": players.size(),
		"mode": Game.get_mode().name, "map": Game.get_map().name, "state": "playing" if in_match else "lobby",
		"port": DEFAULT_PORT,
	}
	var bytes := JSON.stringify(info).to_utf8_buffer()
	for addr in ["255.255.255.255", "127.0.0.1"]:
		_beacon.set_dest_address(addr, DISCOVERY_PORT)
		_beacon.put_packet(bytes)


func start_discovery() -> bool:
	if not available():
		return false
	if _listener:
		return true
	_listener = PacketPeerUDP.new()
	var err := _listener.bind(DISCOVERY_PORT, "*")
	if err != OK:
		_listener = null
		return false
	servers.clear()
	return true


func stop_discovery() -> void:
	if _listener:
		_listener.close()
		_listener = null
	servers.clear()


# ---------------------------------------------------------------- chat
func send_chat(text: String) -> void:
	text = text.strip_edges().substr(0, 120)
	if text == "" or not is_online:
		return
	if is_host:
		_chat_from(1, text)
	else:
		_chat_request.rpc_id(1, text)


@rpc("any_peer", "reliable")
func _chat_request(text: String) -> void:
	if is_host:
		_chat_from(multiplayer.get_remote_sender_id(), text)


func _chat_from(id: int, text: String) -> void:
	var info: Dictionary = players.get(id, {})
	var sender := String(info.get("name", "Player"))
	var team := int(info.get("team", 0))
	_chat_msg.rpc(sender, text.strip_edges().substr(0, 120), team)


@rpc("authority", "call_local", "reliable")
func _chat_msg(sender: String, text: String, team: int) -> void:
	var c: Color = Game.team_color(team).lightened(0.35)
	chat_log.append([sender, text, c])
	if chat_log.size() > 40:
		chat_log.pop_front()
	chat_received.emit(sender, text, c)
