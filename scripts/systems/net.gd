extends Node
## Net (autoload "Net") — LAN / direct-IP multiplayer using ENet.
## The HOST runs the whole simulation (bots, physics, scoring). CLIENTS send
## their input and receive snapshots 20 times per second (see match.gd).
## Lobby: players connect, pick a team, the host starts the match for everyone.

signal lobby_changed
signal status_changed(text: String)
signal session_ended(reason: String)

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 9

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
	players = {}
	status_changed.emit("Connecting to %s:%d…" % [ip, port])
	return true


func leave() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_online = false
	is_host = false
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
	leave()
	status_changed.emit("Connection failed. Check the IP address and that the host is running.")


func _on_server_disconnected() -> void:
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
	if is_online and is_host and available():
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
