class_name Actor
extends CharacterBody3D
## Base class for every match participant (player and bots).
## Handles physics movement, the Tag mechanic, being tagged, respawning,
## spawn protection and the procedural character model.

const WALK_SPEED := 4.6
const RUN_SPEED := 7.4
const GROUND_ACCEL := 12.0
const AIR_ACCEL := 2.5
const JUMP_VELOCITY := 5.8
const GRAVITY := 16.0
const TAG_RANGE := 7.0
const TAG_COS := 0.866  # 30° half-angle cone in front of the actor
const TAG_COOLDOWN := 0.9
const RESPAWN_TIME := 3.0
const SHIELD_TIME := 2.0
const EYE_HEIGHT := 1.62
const KILL_Y := -12.0

var match_node: Node = null
var team := 0
var team_color := Color.WHITE
var display_name := "Player"
var variant := 0
var is_player := false
var speed_mult := 1.0

# Score / statistics
var score := 0
var tags := 0
var times_tagged := 0
var captures := 0

# State
var is_out := false
var frozen := true
var shield_time := 0.0
var tag_cooldown := 0.0
var respawn_left := 0.0
var look_yaw := 0.0
var last_tagged_by: Actor = null

var model: CharacterModel
var shield_mesh: MeshInstance3D
var name_label: Label3D
var _shape: CollisionShape3D
var _step_dist := 0.0
var _prev_vy := 0.0
var _prev_yaw := 0.0


func setup_actor(p_match: Node, p_team: int, p_color: Color, p_variant: int, p_name: String) -> void:
	match_node = p_match
	team = p_team
	team_color = p_color
	variant = p_variant
	display_name = p_name
	collision_layer = 2
	collision_mask = 1 | 2
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(46.0)
	floor_constant_speed = true
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	_shape.shape = cap
	_shape.position = Vector3(0, 0.9, 0)
	add_child(_shape)
	model = CharacterModel.new()
	add_child(model)
	model.build(variant, team_color)
	_build_shield()


func _build_shield() -> void:
	shield_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.05
	sm.height = 2.3
	sm.radial_segments = 16
	sm.rings = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(team_color.lightened(0.4), 0.18)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.rim_enabled = false
	sm.material = mat
	shield_mesh.mesh = sm
	shield_mesh.position = Vector3(0, 0.95, 0)
	shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mesh.visible = false
	add_child(shield_mesh)


func add_name_label() -> void:
	name_label = Label3D.new()
	name_label.text = display_name
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.position = Vector3(0, 2.2, 0)
	name_label.pixel_size = 0.006
	name_label.font_size = 40
	name_label.outline_size = 10
	name_label.modulate = team_color.lightened(0.45)
	name_label.outline_modulate = Color(0, 0, 0, 0.8)
	name_label.no_depth_test = false
	name_label.fixed_size = false
	name_label.font = UIKit.font(true)
	add_child(name_label)


# ---------------------------------------------------------------- queries
func is_enemy(other: Actor) -> bool:
	if other == self:
		return false
	if match_node != null and match_node.is_ffa():
		return true
	return other.team != team


func can_be_tagged() -> bool:
	return not is_out and shield_time <= 0.0 and not frozen


func get_eye_position() -> Vector3:
	return global_position + Vector3(0, EYE_HEIGHT, 0)


func get_chest_position() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


func get_forward() -> Vector3:
	return Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))


## Direction used for the tag cone. Overridden by the player (camera) and bots.
func get_aim_direction() -> Vector3:
	return get_forward()


func has_line_of_sight(target: Actor) -> bool:
	return has_line_of_sight_to(get_eye_position(), target.get_chest_position())


func has_line_of_sight_to(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	return space.intersect_ray(q).is_empty()


# ---------------------------------------------------------------- movement
func move_actor(dir: Vector3, sprint: bool, want_jump: bool, delta: float) -> void:
	var floor_now := is_on_floor()
	if not floor_now:
		velocity.y -= GRAVITY * delta
	elif want_jump and not frozen and not is_out:
		velocity.y = JUMP_VELOCITY
		Audio.play_at("jump", global_position, -6.0 if not is_player else 0.0)
	var target_speed := (RUN_SPEED if sprint else WALK_SPEED) * speed_mult
	if frozen or is_out:
		dir = Vector3.ZERO
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var target := dir * target_speed
	var accel := GROUND_ACCEL if floor_now else AIR_ACCEL
	hv = hv.lerp(target, 1.0 - exp(-accel * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	_prev_vy = velocity.y
	move_and_slide()
	var landed := not floor_now and is_on_floor()
	if landed and _prev_vy < -4.0:
		Audio.play_at("land", global_position, -4.0 if is_player else -10.0)
	if is_on_floor() and hv.length() > 1.0:
		_step_dist += hv.length() * delta
		var stride := 2.4 if sprint else 1.8
		if _step_dist > stride:
			_step_dist = 0.0
			Audio.play_at("step", global_position, -6.0 if is_player else -14.0, 18.0)
	if global_position.y < KILL_Y:
		return_to_area()
	_update_model(hv.length(), delta)


func _update_model(hspeed: float, delta: float) -> void:
	if model == null:
		return
	model.move_speed = hspeed
	model.on_floor = is_on_floor()
	model.vertical_velocity = velocity.y
	var yaw_delta := wrapf(look_yaw - _prev_yaw, -PI, PI)
	model.turn_rate = yaw_delta / maxf(delta, 0.0001)
	_prev_yaw = look_yaw


## Safety net: puts a lost or fallen actor back into the playable area.
func return_to_area() -> void:
	velocity = Vector3.ZERO
	if match_node != null:
		global_position = match_node.get_spawn_point(self)
	else:
		global_position = Vector3(0, 1, 0)


# ---------------------------------------------------------------- timers
func actor_tick(delta: float) -> void:
	tag_cooldown = maxf(0.0, tag_cooldown - delta)
	if shield_time > 0.0:
		shield_time -= delta
		if shield_mesh:
			shield_mesh.visible = shield_time > 0.0
			shield_mesh.rotation.y += delta * 2.0
	if is_out:
		respawn_left -= delta
		if respawn_left <= 0.0:
			respawn()


# ---------------------------------------------------------------- tag mechanic
## Attempts a tag. Returns the tagged actor or null (miss / cooldown).
func try_tag() -> Actor:
	if is_out or frozen or tag_cooldown > 0.0 or match_node == null:
		return null
	tag_cooldown = TAG_COOLDOWN
	var target := find_tag_target()
	var hand := global_position + Vector3(0, 1.3, 0) + get_forward() * 0.4
	if target != null:
		Effects.beam(match_node, hand, target.get_chest_position(), team_color.lightened(0.3))
		match_node.register_tag(self, target)
	else:
		Effects.miss_pulse(match_node, hand, get_aim_direction(), team_color.lightened(0.3))
		if is_player:
			Audio.play("miss", -6.0)
	return target


## Best enemy inside the tag cone: within TAG_RANGE, in front, visible, taggable.
func find_tag_target() -> Actor:
	if match_node == null:
		return null
	var origin := get_eye_position()
	var fwd := get_aim_direction()
	var best: Actor = null
	var best_score := -INF
	for a in match_node.actors:
		if a == self or not is_instance_valid(a):
			continue
		if not is_enemy(a) or not a.can_be_tagged():
			continue
		var to: Vector3 = a.get_chest_position() - origin
		var d := to.length()
		if d > TAG_RANGE or d < 0.01:
			continue
		var dot := fwd.dot(to / d)
		if dot < TAG_COS:
			continue
		if not has_line_of_sight(a):
			continue
		var s := dot * 2.0 - d / TAG_RANGE
		if s > best_score:
			best_score = s
			best = a
	return best


## Called by the match when this actor was tagged. The actor is out of the
## round for RESPAWN_TIME seconds and then respawns with a short shield.
func on_tagged(by: Actor) -> void:
	is_out = true
	times_tagged += 1
	last_tagged_by = by
	respawn_left = RESPAWN_TIME
	velocity = Vector3.ZERO
	Effects.burst(match_node, get_chest_position(), team_color.lightened(0.3), 36, 6.0)
	Effects.ring(match_node, global_position + Vector3(0, 0.1, 0), team_color, 2.5, 0.6)
	model.visible = false
	if name_label:
		name_label.visible = false
	collision_layer = 0
	collision_mask = 1


func respawn() -> void:
	is_out = false
	global_position = match_node.get_spawn_point(self) if match_node else Vector3(0, 1, 0)
	velocity = Vector3.ZERO
	shield_time = SHIELD_TIME
	model.visible = true
	if name_label:
		name_label.visible = true
	collision_layer = 2
	collision_mask = 1 | 2
	look_yaw = match_node.get_spawn_yaw(self) if match_node else 0.0
	model.rotation.y = look_yaw
	Effects.ring(match_node, global_position + Vector3(0, 0.1, 0), team_color, 2.0, 0.5)
	on_respawned()


func on_respawned() -> void:
	pass


func set_frozen(v: bool) -> void:
	frozen = v
	if v:
		velocity.x = 0.0
		velocity.z = 0.0
