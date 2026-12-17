class_name PlayerActor
extends Actor
## The human-controlled participant: keyboard/mouse movement and a camera rig
## with FIRST PERSON and THIRD PERSON modes (toggle with V).
## The third-person camera sits on a SpringArm3D so it never goes through walls.

signal camera_mode_changed(mode: int)

const FPS_PITCH := Vector2(-1.45, 1.45)
const TPS_PITCH := Vector2(-1.25, 0.75)
const TPS_DISTANCE := 4.3
const TPS_HEIGHT := 1.75

var cam_mode := 1  # 0 = first person, 1 = third person
var yaw := 0.0
var pitch := -0.15
var pivot: Node3D
var arm: SpringArm3D
var camera: Camera3D
var input_enabled := true
var _sprinting := false
var _pivot_ready := false
var _eye := EYE_HEIGHT
var viewmodel: Node3D
var _view_weapon := -1
var _bob := 0.0
## Tests can force the fire button without real input.
var force_fire := false
## Participant being watched while out of the round (null otherwise).
var spectating: Actor = null
## Network client mode: the host simulates this player; we only send input.
var net_client := false
var net_weapon := -1
var net_jump_request := false
var net_reload_request := false
## Tests can drive the networked player without a keyboard.
var net_move_override := Vector2.ZERO
var trauma := 0.0      # camera shake amount 0..1
var _land_dip := 0.0
var _shake_t := 0.0


func setup_player(p_match: Node, p_team: int, p_color: Color, p_variant: int) -> void:
	is_player = true
	setup_actor(p_match, p_team, p_color, p_variant, "YOU")
	pivot = Node3D.new()
	pivot.name = "CameraPivot"
	pivot.top_level = true
	add_child(pivot)
	arm = SpringArm3D.new()
	arm.collision_mask = 1
	var sh := SphereShape3D.new()
	sh.radius = 0.25
	arm.shape = sh
	arm.margin = 0.15
	arm.add_excluded_object(get_rid())
	pivot.add_child(arm)
	camera = Camera3D.new()
	camera.fov = 74.0
	camera.near = 0.05
	camera.far = 600.0
	arm.add_child(camera)
	viewmodel = Node3D.new()
	camera.add_child(viewmodel)
	_refresh_viewmodel()
	set_camera_mode(int(Settings.get_v("gameplay", "camera")))


func _ready() -> void:
	camera.current = true


func set_camera_mode(m: int) -> void:
	cam_mode = clampi(m, 0, 1)
	if cam_mode == 0:
		arm.spring_length = 0.0
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		pitch = clampf(pitch, FPS_PITCH.x, FPS_PITCH.y)
	else:
		# Over-the-shoulder framing: the crosshair is not covered by the character.
		arm.spring_length = TPS_DISTANCE
		camera.h_offset = 0.55
		camera.v_offset = 0.25
		pitch = clampf(pitch, TPS_PITCH.x, TPS_PITCH.y)
	model.set_first_person(cam_mode == 0)
	if viewmodel:
		viewmodel.visible = cam_mode == 0
	camera_mode_changed.emit(cam_mode)


## Weapon shown in front of the camera in first person.
func _refresh_viewmodel() -> void:
	if viewmodel == null or _view_weapon == weapon_index:
		return
	_view_weapon = weapon_index
	for c in viewmodel.get_children():
		c.queue_free()
	var w := Weapons.build_mesh(weapon_index, team_color)
	w.scale = Vector3.ONE * 0.85
	viewmodel.add_child(w)
	for mi in w.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_view_yaw(y: float) -> void:
	yaw = y
	look_yaw = y
	model.rotation.y = y


# ---------------------------------------------------------------- input
func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := Settings.mouse_sensitivity()
		var inv := -1.0 if Settings.get_v("controls", "invert_y") else 1.0
		yaw -= event.relative.x * sens
		pitch -= event.relative.y * sens * inv
		var lim := FPS_PITCH if cam_mode == 0 else TPS_PITCH
		pitch = clampf(pitch, lim.x, lim.y)
		yaw = wrapf(yaw, -PI, PI)
	elif event.is_action_pressed("toggle_camera"):
		set_camera_mode(1 - cam_mode)
	elif event.is_action_pressed("tag"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Settings.is_headless():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			_try_fire()
	elif event.is_action_pressed("reload"):
		_req_reload()
	elif event.is_action_pressed("weapon_1"):
		_req_weapon(0)
	elif event.is_action_pressed("weapon_2"):
		_req_weapon(1)
	elif event.is_action_pressed("weapon_3"):
		_req_weapon(2)
	elif event.is_action_pressed("weapon_next"):
		_cycle_weapon(1)
	elif event.is_action_pressed("weapon_prev"):
		_cycle_weapon(-1)
	elif event.is_action_pressed("order_attack"):
		match_node.give_order("attack")
	elif event.is_action_pressed("order_defend"):
		match_node.give_order("defend")
	elif event.is_action_pressed("order_follow"):
		match_node.give_order("follow")


func _cycle_weapon(dir: int) -> void:
	for k in range(1, Weapons.DEFS.size()):
		var i := posmod(weapon_index + dir * k, Weapons.DEFS.size())
		if match_node.weapon_allowed(i):
			_req_weapon(i)
			return


func _req_weapon(i: int) -> void:
	if net_client:
		if match_node.weapon_allowed(i):
			net_weapon = i
	else:
		select_weapon(i)


func _req_reload() -> void:
	if net_client:
		net_reload_request = true
	else:
		start_reload()


## The ray through the crosshair (accounts for the over-the-shoulder offset).
func aim_ray() -> Array:
	var vp := get_viewport()
	var centre := vp.get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(centre)
	var dir := camera.project_ray_normal(centre)
	return [origin, dir]


## World point under the crosshair (or far away along it).
func aim_point() -> Vector3:
	var r := aim_ray()
	var origin: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var q := PhysicsRayQueryParameters3D.create(origin + dir * 0.3, origin + dir * 120.0, 1 | 2)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else origin + dir * 120.0


## Enemy currently under the crosshair (for the red crosshair), or null.
func aimed_enemy() -> Actor:
	if camera == null:
		return null
	var r := aim_ray()
	var origin: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var q := PhysicsRayQueryParameters3D.create(origin + dir * 0.3, origin + dir * float(weapon().range), 1 | 2)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.collider is Actor and is_enemy(hit.collider):
		return hit.collider
	return null


func _try_fire() -> void:
	if net_client:
		return  # the host fires for us from the input stream
	if frozen or is_out or not can_fire():
		return
	if cam_mode == 1:
		# In third person the character turns to face where the camera looks.
		look_yaw = yaw
		model.rotation.y = yaw
	if fire_at(aim_point()):
		pitch = minf(pitch + 0.004 * (3.0 if weapon_index == 2 else 1.0), 1.4)
		add_shake([0.07, 0.22, 0.32][weapon_index])
		rumble(0.15, [0.1, 0.45, 0.6][weapon_index], 0.08)


## Right stick look (gamepad).
func _gamepad_look(delta: float) -> void:
	if not input_enabled or Input.get_connected_joypads().is_empty():
		return
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if v.length() < 0.15:
		return
	v = v * (v.length() - 0.15) / (0.85 * v.length())
	var speed := 2.8 * float(Settings.data.gameplay.pad_sensitivity)
	yaw = wrapf(yaw - v.x * speed * delta, -PI, PI)
	var lim := FPS_PITCH if cam_mode == 0 else TPS_PITCH
	pitch = clampf(pitch - v.y * speed * 0.7 * delta, lim.x, lim.y)


## Controller rumble (respects the Vibration setting).
func rumble(weak: float, strong: float, time: float) -> void:
	if Settings.data.gameplay.vibration and not Input.get_connected_joypads().is_empty():
		Input.start_joy_vibration(0, weak, strong, time)


## Camera shake (firing, hits, hard landings).
func add_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


# ---------------------------------------------------------------- physics
func _physics_process(delta: float) -> void:
	if net_client:
		# Position comes from host snapshots; only the view is local.
		_refresh_viewmodel()
		if cam_mode == 1 and Vector2(velocity.x, velocity.z).length() > 0.1:
			look_yaw = yaw
		model.rotation.y = yaw if not is_out else model.rotation.y
		return
	actor_tick(delta)
	var dir := Vector3.ZERO
	var jump := false
	_sprinting = false
	if input_enabled and not frozen and not is_out:
		var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		dir = Vector3(iv.x, 0.0, iv.y).rotated(Vector3.UP, yaw)
		if dir.length() > 1.0:
			dir = dir.normalized()
		set_crouch(Input.is_action_pressed("crouch"))
		_sprinting = Input.is_action_pressed("sprint") and iv.y < 0.3 and iv.length() > 0.1 and not crouching
		jump = Input.is_action_just_pressed("jump")
		var trigger := force_fire or (Input.is_action_pressed("tag") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
		if trigger and (weapon().auto or force_fire or Input.is_action_just_pressed("tag")):
			_try_fire()
	elif is_out:
		set_crouch(false)
	jump_held = Input.is_action_pressed("jump")
	move_actor(dir, _sprinting, jump, delta)
	if last_land_speed > 0.0:
		if last_land_speed > 7.0:
			add_shake((last_land_speed - 6.0) / 14.0)
		_land_dip = clampf(last_land_speed * 0.025, 0.0, 0.3)
		last_land_speed = 0.0
	_refresh_viewmodel()
	# Body orientation
	if cam_mode == 0:
		look_yaw = yaw
	elif dir.length() > 0.1:
		var target_yaw := atan2(-dir.x, -dir.z)
		look_yaw = lerp_angle(look_yaw, target_yaw, 1.0 - exp(-12.0 * delta))
	model.rotation.y = look_yaw


func _process(delta: float) -> void:
	if pivot == null:
		return
	_gamepad_look(delta)
	# Spectator camera: while out of the round, watch whoever tagged you.
	var spectate: Actor = null
	if is_out and last_tagged_by and is_instance_valid(last_tagged_by) and not last_tagged_by.is_out and last_tagged_by != self:
		spectate = last_tagged_by
	spectating = spectate
	if spectate:
		arm.spring_length = lerpf(arm.spring_length, TPS_DISTANCE + 1.0, 1.0 - exp(-4.0 * delta))
		yaw = lerp_angle(yaw, spectate.look_yaw, 1.0 - exp(-3.0 * delta))
		pitch = lerpf(pitch, -0.28, 1.0 - exp(-3.0 * delta))
		pivot.global_position = pivot.global_position.lerp(spectate.global_position + Vector3(0, TPS_HEIGHT, 0), 1.0 - exp(-8.0 * delta))
		pivot.rotation = Vector3(pitch, yaw, 0.0)
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		viewmodel.visible = false
		return
	if is_out:
		return
	arm.spring_length = 0.0 if cam_mode == 0 else TPS_DISTANCE
	camera.h_offset = 0.0 if cam_mode == 0 else 0.55
	camera.v_offset = 0.0 if cam_mode == 0 else 0.25
	viewmodel.visible = cam_mode == 0
	_eye = lerpf(_eye, eye_height(), 1.0 - exp(-14.0 * delta))
	_land_dip = move_toward(_land_dip, 0.0, delta * 0.9)
	var hspeed := Vector2(velocity.x, velocity.z).length()
	var head_bob := sin(_bob * 2.0) * 0.022 * minf(hspeed, 7.0) / 7.0 if cam_mode == 0 and is_on_floor() else 0.0
	var target := global_position + Vector3(0, (_eye if cam_mode == 0 else TPS_HEIGHT - (EYE_HEIGHT - _eye)) - _land_dip + head_bob, 0)
	if not _pivot_ready:
		pivot.global_position = target
		_pivot_ready = true
	else:
		var k := 1.0 - exp(-(30.0 if cam_mode == 0 else 18.0) * delta)
		pivot.global_position = pivot.global_position.lerp(target, k)
	# Camera shake: trauma² scaled smooth noise
	trauma = maxf(0.0, trauma - delta * 1.6)
	_shake_t += delta * 30.0
	var sh := trauma * trauma
	var shake := Vector3(sin(_shake_t * 1.1) * 0.035, sin(_shake_t * 0.9 + 1.7) * 0.035, sin(_shake_t * 1.3 + 3.1) * 0.05) * sh
	pivot.rotation = Vector3(pitch + shake.x, yaw + shake.y, shake.z)
	var want_fov := 80.0 if _sprinting and velocity.length() > 6.0 else 74.0
	camera.fov = lerpf(camera.fov, want_fov, 1.0 - exp(-6.0 * delta))
	if viewmodel:
		var speed := Vector2(velocity.x, velocity.z).length()
		_bob += delta * speed * 1.6
		var reload_dip := 0.0
		if reload_left > 0.0:
			reload_dip = sin(clampf(1.0 - reload_left / float(weapon().reload), 0.0, 1.0) * PI) * 0.18
		viewmodel.position = Vector3(0.2 + sin(_bob) * 0.01 * minf(speed, 6.0) / 6.0, -0.17 - absf(cos(_bob)) * 0.008 - reload_dip, -0.42 + model.recoil * 0.05)
		viewmodel.rotation = Vector3(model.recoil * 0.12 - reload_dip, 0.0, 0.0)


func on_respawned() -> void:
	yaw = look_yaw
	_pivot_ready = false


func aim_pitch_for_model() -> float:
	return clampf(pitch, -1.0, 1.0)
