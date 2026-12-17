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
	return {"name": my_name.substr(0, 16), "team": Game.player_team, "character": Game.character, "trim": Game.trim}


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
