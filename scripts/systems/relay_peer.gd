class_name RelayPeer
extends MultiplayerPeerExtension
## Online multiplayer through the CONFLICT relay server (relay/server.js).
##
## Works like ENet for the rest of the game: the host is peer 1, clients get
## their own ids, and Godot's RPCs go through unchanged. Every packet travels
## over one WebSocket to the relay, which forwards it inside a room that is
## identified by a short code. No port forwarding is needed, it works between
## different networks and also in the browser version.

signal relay_event(op: String, data: Dictionary)   # "hosted", "joined", "error", "closed"

const HEADER := 6   # int32 peer id + channel + transfer mode

var ws := WebSocketPeer.new()
var code := ""
var _status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _id := 0
var _server := false
var _target := 0
var _channel := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _refuse := false
var _incoming: Array = []        # [from, channel, mode, PackedByteArray]
var _peers: Dictionary = {}
var _first: Dictionary = {}
var _sent_first := false
var _opened := false


## Opens the connection; `first` is the control message sent once it is open
## ({"op": "host", ...} or {"op": "join", "code": ...}).
func start(url: String, first: Dictionary) -> Error:
	ws.inbound_buffer_size = 4 * 1024 * 1024
	ws.outbound_buffer_size = 4 * 1024 * 1024
	ws.max_queued_packets = 8192
	_first = first
	_server = String(first.get("op", "")) == "host"
	var err := ws.connect_to_url(url)
	if err == OK:
		_status = MultiplayerPeer.CONNECTION_CONNECTING
	return err


func send_control(msg: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(msg))


func is_open() -> bool:
	return _opened and ws.get_ready_state() == WebSocketPeer.STATE_OPEN


# ---------------------------------------------------------------- MultiplayerPeer API
func _poll() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED and ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		_opened = true
		if not _sent_first:
			_sent_first = true
			ws.send_text(JSON.stringify(_first))
		while ws.get_available_packet_count() > 0:
			var pkt := ws.get_packet()
			if ws.was_string_packet():
				_on_control(pkt.get_string_from_utf8())
			elif pkt.size() >= HEADER:
				_incoming.append([pkt.decode_s32(0), pkt[4], pkt[5], pkt.slice(HEADER)])
	elif st == WebSocketPeer.STATE_CLOSED:
		_on_closed()


func _on_control(text: String) -> void:
	var msg = JSON.parse_string(text)
	if typeof(msg) != TYPE_DICTIONARY:
		return
	match String(msg.get("op", "")):
		"hosted":
			code = String(msg.code)
			_id = 1
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			relay_event.emit("hosted", msg)
		"joined":
			code = String(msg.code)
			_id = int(msg.id)
			_peers[1] = true
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			peer_connected.emit(1)
			relay_event.emit("joined", msg)
		"peer_connected":
			var id := int(msg.id)
			if _refuse:
				send_control({"op": "kick", "id": id})
				return
			_peers[id] = true
			peer_connected.emit(id)
		"peer_disconnected":
			var id := int(msg.id)
			if _peers.erase(id):
				peer_disconnected.emit(id)
		"error":
			relay_event.emit("error", msg)
			ws.close()
		_:
			relay_event.emit(String(msg.get("op", "")), msg)


func _on_closed() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	for id in _peers.keys():
		peer_disconnected.emit(int(id))
	_peers.clear()
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	relay_event.emit("closed", {"code": ws.get_close_code(), "reason": ws.get_close_reason()})


func _get_available_packet_count() -> int:
	return _incoming.size()


func _get_packet_script() -> PackedByteArray:
	if _incoming.is_empty():
		return PackedByteArray()
	return _incoming.pop_front()[3]


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if ws.get_ready_state() != WebSocketPeer.STATE_OPEN or _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	var out := PackedByteArray()
	out.resize(HEADER)
	out.encode_s32(0, _target if _server else 1)
	out[4] = _channel
	out[5] = _mode
	out.append_array(buffer)
	return ws.send(out, WebSocketPeer.WRITE_MODE_BINARY)


func _get_packet_peer() -> int:
	return int(_incoming[0][0]) if not _incoming.is_empty() else 0


func _get_packet_channel() -> int:
	return int(_incoming[0][1]) if not _incoming.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return int(_incoming[0][2]) if not _incoming.is_empty() else MultiplayerPeer.TRANSFER_MODE_RELIABLE


func _set_transfer_channel(ch: int) -> void:
	_channel = ch


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(m: MultiplayerPeer.TransferMode) -> void:
	_mode = m


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _set_target_peer(peer: int) -> void:
	_target = peer


func _is_server() -> bool:
	return _server


func _is_server_relay_supported() -> bool:
	return true


func _get_unique_id() -> int:
	return _id


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status


func _get_max_packet_size() -> int:
	return 1 << 22


func _set_refuse_new_connections(enable: bool) -> void:
	_refuse = enable


func _is_refusing_new_connections() -> bool:
	return _refuse


func _disconnect_peer(peer: int, _force: bool) -> void:
	if _server:
		send_control({"op": "kick", "id": peer})
		if _peers.erase(peer):
			peer_disconnected.emit(peer)


func _close() -> void:
	ws.close()
	_peers.clear()
	_incoming.clear()
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
