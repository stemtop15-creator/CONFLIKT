class_name RemoteActor
extends Actor
## HOST side: a participant controlled by a remote (network) player.
## It is simulated exactly like a bot or the local player, but its input
## (movement, view, buttons, aim point) comes from the client over the network.

var peer_id := 0
var yaw := 0.0
var pitch := 0.0
var _move := Vector2.ZERO
var _aim := Vector3.ZERO
var _sprint := false
var _crouch := false
var _fire := false
var _fire_prev := false
var _jump_req := false
var _want_weapon := 0


## arr = [move_x, move_y, yaw, pitch, aim_x, aim_y, aim_z, flags, weapon]
## flags: 1 sprint, 2 crouch, 4 jump (latched), 8 fire, 16 reload (latched)
func apply_input(arr: PackedFloat32Array) -> void:
	if arr.size() < 9:
		return
	_move = Vector2(arr[0], arr[1]).limit_length(1.0)
	yaw = arr[2]
	pitch = arr[3]
	_aim = Vector3(arr[4], arr[5], arr[6])
	var flags := int(arr[7])
	_sprint = flags & 1 != 0
	_crouch = flags & 2 != 0
	if flags & 4 != 0:
		_jump_req = true
	_fire = flags & 8 != 0
	if flags & 16 != 0:
		start_reload()
	_want_weapon = int(arr[8])


func _physics_process(delta: float) -> void:
	actor_tick(delta)
	if _want_weapon != weapon_index and _want_weapon >= 0:
		select_weapon(_want_weapon)
	var dir := Vector3.ZERO
	if not frozen and not is_out:
		set_crouch(_crouch)
		dir = Vector3(_move.x, 0.0, _move.y).rotated(Vector3.UP, yaw)
		if _fire and (weapon().auto or not _fire_prev):
			fire_at(_aim)
	_fire_prev = _fire
	move_actor(dir, _sprint and not crouching, _jump_req, delta)
	_jump_req = false
	look_yaw = yaw
	model.rotation.y = yaw
