extends Node
## Network part of a match (child "NetMatch" of the match root on every peer).
##
## HOST:   runs the full simulation, receives client input, sends snapshots
##         (20 Hz) and events (shots, tags, announcements, end of match).
## CLIENT: sends its input (30 Hz), builds "puppet" participants and moves them
##         to the positions from the snapshots (with smoothing).

const SNAP_STRIDE := 20
const SNAPSHOT_EVERY := 3   # physics frames (60 / 3 = 20 Hz)
const INPUT_EVERY := 2      # physics frames (30 Hz)
const READY_TIMEOUT := 12.0

var m: Node
var by_idx: Dictionary = {}          # net index -> Actor
var _ready_peers: Dictionary = {}
var _wait := 0.0
var _frame := 0
var _snap_count := 0
var _last_whole := 4
var _jump_latch := false
var _reload_latch := false
var _props_frozen := false


func setup(p_match: Node) -> void:
	m = p_match
	Net.session_ended.connect(_on_session_ended)
	if not Net.is_host:
		_client_ready.rpc_id(1)
	else:
		multiplayer.peer_disconnected.connect(_on_peer_left)


func is_host() -> bool:
	return Net.is_host


func snapshots_received() -> int:
	return _snap_count


func register_actors() -> void:
	by_idx.clear()
	for i in m.actors.size():
		m.actors[i].net_idx = i
		by_idx[i] = m.actors[i]


# ================================================================= host
@rpc("any_peer", "reliable")
func _client_ready() -> void:
	if not Net.is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	_ready_peers[id] = true
	var specs: Array = []
	var mine := -1
	for a in m.actors:
		var peer := 0
		if a == m.player:
			peer = 1
		elif a is RemoteActor:
			peer = a.peer_id
		if peer == id:
			mine = a.net_idx
		specs.append({"idx": a.net_idx, "team": a.team, "color": a.team_color, "variant": a.variant,
			"name": a.display_name, "bot": a is BotActor, "trim": a.model.trim, "look": a.model.look, "wskin": a.model.weapon_skin})
	_spawn_list.rpc_id(id, specs, mine)


func _all_ready() -> bool:
	for id in Net.players.keys():
		if int(id) != 1 and not _ready_peers.has(int(id)):
			return false
	return true


@rpc("any_peer", "unreliable_ordered")
func _client_input(arr: PackedFloat32Array) -> void:
	if not Net.is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	for a in m.actors:
		if a is RemoteActor and a.peer_id == id:
			a.apply_input(arr)
			return


func _on_peer_left(id: int) -> void:
	for a in m.actors.duplicate():
		if a is RemoteActor and a.peer_id == id:
			m.actors.erase(a)
			by_idx.erase(a.net_idx)
			_despawn.rpc(a.net_idx)
			m.announce(tr("%s LEFT THE GAME") % a.display_name.to_upper(), Color(1, 0.8, 0.4))
			a.queue_free()


func _physics_process(delta: float) -> void:
	_frame += 1
	if Net.is_host:
		if m.state == "waiting":
			_wait += delta
			if _all_ready() or _wait > READY_TIMEOUT:
				m.state = "countdown"
		if _frame % SNAPSHOT_EVERY == 0 and multiplayer.get_peers().size() > 0:
			_snapshot.rpc(_build_snapshot())
	elif m.player and _frame % INPUT_EVERY == 0:
		_send_input()


func _build_snapshot() -> Dictionary:
	var arr := PackedFloat32Array()
	arr.resize(m.actors.size() * SNAP_STRIDE)
	var k := 0
	for a in m.actors:
		var flags := (1 if a.is_out else 0) | (2 if a.crouching else 0) | (4 if a.is_on_floor() else 0) | (8 if a.frozen else 0)
		var vals := [a.net_idx, a.global_position.x, a.global_position.y, a.global_position.z, a.look_yaw,
			Vector2(a.velocity.x, a.velocity.z).length(), a.velocity.y, flags, a.hp, a.armor, a.weapon_index,
			a.ammo[a.weapon_index], a.reload_left, a.score, a.tags, a.times_tagged, a.speed_boost, a.respawn_left,
			a.shield_time, a.captures]
		for v in vals:
			arr[k] = float(v)
			k += 1
	var pk := []
	for p in m.pickups:
		pk.append(p.available)
	var props := PackedFloat32Array()
	for pr in m.map.get_props():
		var q: Quaternion = pr.global_transform.basis.get_rotation_quaternion()
		props.append_array([pr.global_position.x, pr.global_position.y, pr.global_position.z, q.x, q.y, q.z, q.w])
	return {"a": arr, "s": m.state, "t": m.time_left, "c": m.countdown, "e": m.elapsed, "ts": m.team_scores,
		"m": m.mode.net_state(), "pk": pk, "pr": props}


## Called by Actor.fire_at on the host: show the shot on every client.
func broadcast_shot(a: Actor, muzzle: Vector3, dirs: Array) -> void:
	_event_shot.rpc(a.net_idx, muzzle, dirs, a.weapon_index)


func broadcast_tag(tagger: Actor, target: Actor) -> void:
	_event_tag.rpc(tagger.net_idx, target.net_idx)


func broadcast_announce(text: String, color: Color) -> void:
	_event_announce.rpc(text, color)


func broadcast_voice(ids: Dictionary) -> void:
	_event_voice.rpc(ids)


@rpc("authority", "reliable")
func _event_voice(ids: Dictionary) -> void:
	m.play_team_voice(ids)


func broadcast_end() -> void:
	_event_end.rpc(m.winner_team, m.winner_actor.net_idx if m.winner_actor else -1)


## Personal feedback for a remote player: "hit", "hurt", "pickup:<type>".
func feedback(a: Actor, kind: String) -> void:
	if a is RemoteActor:
		_feedback.rpc_id(a.peer_id, kind)


# ================================================================= client
func _send_input() -> void:
	var p: PlayerActor = m.player
	if Input.is_action_just_pressed("jump"):
		_jump_latch = true
	if Input.is_action_just_pressed("reload"):
		_reload_latch = true
	var mv := Vector2.ZERO
	if p.input_enabled:
		mv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if p.net_move_override != Vector2.ZERO:
		mv = p.net_move_override
	var aim := p.aim_point()
	var fire := p.force_fire or (Input.is_action_pressed("tag") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var flags := 0
	if p.input_enabled:
		if Input.is_action_pressed("sprint"):
			flags |= 1
		if Input.is_action_pressed("crouch"):
			flags |= 2
	if _jump_latch or p.net_jump_request:
		flags |= 4
	if fire and p.input_enabled:
		flags |= 8
	if _reload_latch or p.net_reload_request:
		flags |= 16
	_jump_latch = false
	_reload_latch = false
	p.net_jump_request = false
	p.net_reload_request = false
	var w := p.net_weapon if p.net_weapon >= 0 else p.weapon_index
	_client_input.rpc_id(1, PackedFloat32Array([mv.x, mv.y, p.yaw, p.pitch, aim.x, aim.y, aim.z, flags, w]))


@rpc("authority", "reliable")
func _spawn_list(specs: Array, mine: int) -> void:
	m.client_spawn(specs, mine)
	register_actors_from_specs(specs)


func register_actors_from_specs(specs: Array) -> void:
	by_idx.clear()
	for i in specs.size():
		var a: Actor = m.actors[i]
		a.net_idx = int(specs[i].idx)
		by_idx[a.net_idx] = a


@rpc("authority", "unreliable_ordered")
func _snapshot(d: Dictionary) -> void:
	if Net.is_host or m.player == null:
		return
	_snap_count += 1
	var prev_state: String = m.state
	m.state = String(d.s)
	m.time_left = float(d.t)
	m.countdown = float(d.c)
	m.elapsed = float(d.e)
	m.team_scores = d.ts
	m.mode.apply_net_state(d.m)
	# Countdown beeps and GO! on the client
	if m.state == "countdown":
		var whole := int(ceil(m.countdown))
		if whole < _last_whole and whole >= 1 and whole <= 3:
			_last_whole = whole
			Audio.play("beep")
			m.hud.big_message(str(whole), Color.WHITE, 0.9)
	elif m.state == "playing" and prev_state == "countdown":
		Audio.play("go")
		m.hud.big_message("GO!", UIKit.ACCENT, 1.0)
	var pk: Array = d.pk
	for i in mini(pk.size(), m.pickups.size()):
		if m.pickups[i].available != pk[i]:
			m.pickups[i]._set_available(pk[i])
	_apply_props(d.pr)
	var arr: PackedFloat32Array = d.a
	var n := arr.size() / SNAP_STRIDE
	for i in n:
		var o := i * SNAP_STRIDE
		var a: Actor = by_idx.get(int(arr[o]))
		if a == null:
			continue
		_apply_actor(a, arr, o)


func _apply_actor(a: Actor, arr: PackedFloat32Array, o: int) -> void:
	var pos := Vector3(arr[o + 1], arr[o + 2], arr[o + 3])
	a.set_meta("net_pos", pos)
	if a.global_position.distance_to(pos) > 4.0:
		a.global_position = pos  # teleport (respawn)
	if a != m.player:
		a.look_yaw = arr[o + 4]
	var flags := int(arr[o + 7])
	var out := flags & 1 != 0
	a.crouching = flags & 2 != 0
	a.model.crouch = a.crouching
	a.model.move_speed = arr[o + 5]
	a.model.vertical_velocity = arr[o + 6]
	a.model.on_floor = flags & 4 != 0
	a.frozen = flags & 8 != 0
	a.hp = arr[o + 8]
	a.armor = arr[o + 9]
	var w := int(arr[o + 10])
	if w != a.weapon_index:
		a.weapon_index = w
		a.model.set_weapon(w)
	a.ammo[a.weapon_index] = int(arr[o + 11])
	a.reload_left = arr[o + 12]
	a.score = int(arr[o + 13])
	a.tags = int(arr[o + 14])
	a.times_tagged = int(arr[o + 15])
	a.speed_boost = arr[o + 16]
	a.respawn_left = arr[o + 17]
	a.shield_time = arr[o + 18]
	a.captures = int(arr[o + 19])
	if a.shield_mesh:
		a.shield_mesh.visible = a.shield_time > 0.0 and not out
	if out and not a.is_out:
		a.on_tagged(null)
	elif not out and a.is_out:
		_client_respawn(a, pos)


func _client_respawn(a: Actor, pos: Vector3) -> void:
	a.is_out = false
	a.global_position = pos
	a.model.visible = true
	if a.name_label:
		a.name_label.visible = true
	a.collision_layer = 2
	Effects.ring(m, pos + Vector3(0, 0.1, 0), a.team_color, 2.0, 0.5)
	a.on_respawned()


func _apply_props(pr: PackedFloat32Array) -> void:
	var props: Array = m.map.get_props()
	if not _props_frozen:
		for p in props:
			p.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			p.freeze = true
		_props_frozen = true
	for i in mini(props.size(), pr.size() / 7):
		var o := i * 7
		props[i].global_transform = Transform3D(Basis(Quaternion(pr[o + 3], pr[o + 4], pr[o + 5], pr[o + 6])), Vector3(pr[o], pr[o + 1], pr[o + 2]))


func _process(delta: float) -> void:
	if Net.is_host:
		return
	# Smoothly move puppets toward their latest network position.
	var k := 1.0 - exp(-15.0 * delta)
	for a in m.actors:
		if a.has_meta("net_pos") and not a.is_out:
			a.global_position = a.global_position.lerp(a.get_meta("net_pos"), k)
		if a != m.player:
			a.model.rotation.y = lerp_angle(a.model.rotation.y, a.look_yaw, k)


@rpc("authority", "unreliable")
func _event_shot(idx: int, muzzle: Vector3, dirs: Array, weapon: int) -> void:
	var a: Actor = by_idx.get(idx)
	if a:
		a.visual_fire(muzzle, dirs, weapon)


@rpc("authority", "reliable")
func _event_tag(tagger_idx: int, target_idx: int) -> void:
	var tagger: Actor = by_idx.get(tagger_idx)
	var target: Actor = by_idx.get(target_idx)
	if tagger == null or target == null:
		return
	if not target.is_out:
		target.on_tagged(tagger)
	else:
		target.last_tagged_by = tagger
	m.tag_effects(tagger, target)


@rpc("authority", "reliable")
func _event_announce(text: String, color: Color) -> void:
	if m.hud:
		m.hud.announce(text, color)


@rpc("authority", "reliable")
func _feedback(kind: String) -> void:
	var p: PlayerActor = m.player
	if p == null:
		return
	if kind == "hit":
		Audio.play("hit", -4.0)
		m.hud.on_player_hit(null, false)
	elif kind == "hurt":
		Audio.play("hurt", -3.0)
		p.add_shake(0.25)
		p.rumble(0.5, 0.7, 0.18)
		m.hud.on_player_damaged(null)
	elif kind.begins_with("pickup:"):
		var t := kind.substr(7)
		m.hud.announce("%s!" % tr(Pickup.TYPES[t].name), Pickup.TYPES[t].color)
		m._player_pickups += 1


@rpc("authority", "reliable")
func _event_end(winner_team: int, winner_idx: int) -> void:
	m.winner_team = winner_team
	m.winner_actor = by_idx.get(winner_idx)
	m._end_match()


@rpc("authority", "reliable")
func _despawn(idx: int) -> void:
	var a: Actor = by_idx.get(idx)
	if a:
		m.actors.erase(a)
		by_idx.erase(idx)
		a.queue_free()


func _on_session_ended(reason: String) -> void:
	if not is_inside_tree():
		return
	Game.menu_notice = reason
	Game.go_to_menu("multiplayer")
