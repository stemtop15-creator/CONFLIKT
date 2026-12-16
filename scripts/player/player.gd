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
	camera_mode_changed.emit(cam_mode)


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
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			_do_tag()


func _do_tag() -> void:
	if frozen or is_out:
		return
	if cam_mode == 1:
		# In third person the character turns to face where the camera looks.
		look_yaw = yaw
		model.rotation.y = yaw
	var hit := try_tag()
	if hit == null and tag_cooldown > 0.0 and match_node:
		match_node.on_player_tag_attempt(false)


## Camera forward: the tag cone follows the crosshair.
func get_aim_direction() -> Vector3:
	if camera == null:
		return get_forward()
	return -camera.global_transform.basis.z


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
		_sprinting = Input.is_action_pressed("sprint") and iv.y < 0.3 and iv.length() > 0.1
		jump = Input.is_action_just_pressed("jump")
	move_actor(dir, _sprinting, jump, delta)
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
	var target := global_position + Vector3(0, EYE_HEIGHT if cam_mode == 0 else TPS_HEIGHT, 0)
	if not _pivot_ready:
		pivot.global_position = target
		_pivot_ready = true
	else:
		var k := 1.0 - exp(-(30.0 if cam_mode == 0 else 18.0) * delta)
		pivot.global_position = pivot.global_position.lerp(target, k)
	pivot.rotation = Vector3(pitch, yaw, 0.0)
	var want_fov := 80.0 if _sprinting and velocity.length() > 6.0 else 74.0
	camera.fov = lerpf(camera.fov, want_fov, 1.0 - exp(-6.0 * delta))


func on_respawned() -> void:
	yaw = look_yaw
	_pivot_ready = false
