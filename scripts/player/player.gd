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
		start_reload()
	elif event.is_action_pressed("weapon_1"):
		select_weapon(0)
	elif event.is_action_pressed("weapon_2"):
		select_weapon(1)
	elif event.is_action_pressed("weapon_3"):
		select_weapon(2)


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
	if frozen or is_out or not can_fire():
		return
	if cam_mode == 1:
		# In third person the character turns to face where the camera looks.
		look_yaw = yaw
		model.rotation.y = yaw
	if fire_at(aim_point()):
		pitch = minf(pitch + 0.004 * (3.0 if weapon_index == 2 else 1.0), 1.4)
		add_shake([0.07, 0.22, 0.32][weapon_index])


## Camera shake (firing, hits, hard landings).
func add_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


# ---------------------------------------------------------------- physics
func _physics_process(delta: float) -> void:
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
