class_name Actor
extends CharacterBody3D
## Base class for every match participant (player and bots).
## Handles physics movement, crouching, ENERGY (health), the three tag
## weapons, being tagged out, respawning and spawn protection.

const WALK_SPEED := 4.6
const RUN_SPEED := 7.4
const CROUCH_SPEED_MULT := 0.5
const GROUND_ACCEL := 12.0
const AIR_ACCEL := 2.5
const JUMP_VELOCITY := 5.8
const GRAVITY := 16.0
const RESPAWN_TIME := 3.0
const SHIELD_TIME := 2.0
const EYE_HEIGHT := 1.62
const CROUCH_EYE_HEIGHT := 1.05
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const KILL_Y := -12.0
const COYOTE_TIME := 0.12      # jump still allowed shortly after leaving a ledge
const JUMP_BUFFER := 0.13      # jump pressed shortly before landing still counts
const FALL_GRAVITY_MULT := 1.4 # falling is faster than rising (snappier jumps)
const JUMP_CUT_MULT := 2.2     # releasing jump early gives a lower jump
const PUSH_FORCE := 0.5        # how hard participants shove physics props
const ALIVE_MASK := 1 | 2 | 4  # world, actors, props

var match_node: Node = null
## Index used to identify this participant in network snapshots.
var net_idx := -1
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
var respawn_left := 0.0
var look_yaw := 0.0
var last_tagged_by: Actor = null
var crouching := false

# Bonuses
var speed_boost := 0.0   # seconds left
var armor := 0.0         # absorbs damage before energy
## Match time of the last shot (the minimap reveals enemies that fire).
var last_shot := -100.0

# Energy and weapons
var hp := Weapons.MAX_HP
var regen_delay := 0.0
var weapon_index := 0
var ammo: Array = []
var fire_cooldown := 0.0
var reload_left := 0.0

var model: CharacterModel
var shield_mesh: MeshInstance3D
var name_label: Label3D
var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _step_dist := 0.0
var _prev_vy := 0.0
var _prev_yaw := 0.0
var _air_time := 0.0
var _jump_buffer := 0.0
var _jumped := false
## Set by the player each frame (variable jump height). Bots keep it true.
var jump_held := true
## Speed of the last hard landing (used for camera shake).
var last_land_speed := 0.0


func setup_actor(p_match: Node, p_team: int, p_color: Color, p_variant: int, p_name: String) -> void:
	match_node = p_match
	team = p_team
	team_color = p_color
	variant = p_variant
	display_name = p_name
	collision_layer = 2
	collision_mask = ALIVE_MASK
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(46.0)
	floor_constant_speed = true
	_shape = CollisionShape3D.new()
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.36
	_capsule.height = STAND_HEIGHT
	_shape.shape = _capsule
	_shape.position = Vector3(0, STAND_HEIGHT * 0.5, 0)
	add_child(_shape)
	model = CharacterModel.new()
	add_child(model)
	model.build(variant, team_color)
	# The body moves 60 times a second (physics); on 120-144 Hz screens the model
	# is drawn between the last two physics positions so movement looks smooth.
	if not Settings.is_headless():
		model.top_level = true
		if is_inside_tree():
			model.global_position = global_position
	_build_shield()
	ammo.clear()
	for w in Weapons.DEFS:
		ammo.append(int(w.mag))
	weapon_index = -1
	var first := 0
	if match_node and "allowed_weapons" in match_node and not match_node.allowed_weapons.is_empty():
		first = int(match_node.allowed_weapons[0])
	select_weapon(first)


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


func eye_height() -> float:
	return CROUCH_EYE_HEIGHT if crouching else EYE_HEIGHT


func get_eye_position() -> Vector3:
	return global_position + Vector3(0, eye_height(), 0)


func get_chest_position() -> Vector3:
	return global_position + Vector3(0, 0.8 if crouching else 1.2, 0)


func get_forward() -> Vector3:
	return Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))


func get_muzzle_position() -> Vector3:
	var right := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	return global_position + Vector3(0, (0.95 if crouching else 1.35), 0) + get_forward() * 0.55 + right * 0.22


func has_line_of_sight(target: Actor) -> bool:
	return has_line_of_sight_to(get_eye_position(), target.get_chest_position())


func has_line_of_sight_to(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	return space.intersect_ray(q).is_empty()


func weapon() -> Dictionary:
	return Weapons.def(weapon_index)


# ---------------------------------------------------------------- crouch
func set_crouch(want: bool) -> void:
	if want == crouching:
		return
	if not want and not _has_headroom():
		return  # something above: stay crouched
	crouching = want
	if want:
		Audio.play_at("crouch", global_position, -6.0 if is_player else -16.0, 12.0)
	var h := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	_capsule.height = h
	_shape.position = Vector3(0, h * 0.5, 0)
	model.crouch = crouching


func _has_headroom() -> bool:
	var space := get_world_3d().direct_space_state
	for off in [Vector3.ZERO, Vector3(0.25, 0, 0), Vector3(-0.25, 0, 0), Vector3(0, 0, 0.25), Vector3(0, 0, -0.25)]:
		var from: Vector3 = global_position + off + Vector3(0, CROUCH_HEIGHT - 0.05, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, STAND_HEIGHT - CROUCH_HEIGHT + 0.1, 0), 1)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	return true


# ---------------------------------------------------------------- movement
func move_actor(dir: Vector3, sprint: bool, want_jump: bool, delta: float) -> void:
	var floor_now := is_on_floor()
	if floor_now:
		_air_time = 0.0
		if velocity.y <= 0.0:
			_jumped = false
	else:
		_air_time += delta
		var g := GRAVITY
		if velocity.y < 0.0:
			g *= FALL_GRAVITY_MULT
		elif _jumped and not jump_held:
			g *= JUMP_CUT_MULT
		velocity.y -= g * delta
	if want_jump:
		_jump_buffer = JUMP_BUFFER
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	var can_jump := (floor_now or (_air_time < COYOTE_TIME and not _jumped)) and not frozen and not is_out
	if _jump_buffer > 0.0 and can_jump:
		if crouching:
			set_crouch(false)
		if not crouching:
			velocity.y = JUMP_VELOCITY
			_jumped = true
			_jump_buffer = 0.0
			Audio.play_at("jump", global_position, -6.0 if not is_player else 0.0)
	var target_speed := (RUN_SPEED if sprint and not crouching else WALK_SPEED) * speed_mult
	if crouching:
		target_speed *= CROUCH_SPEED_MULT
	if speed_boost > 0.0:
		target_speed *= Pickup.SPEED_MULT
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
	_push_props(target)
	var landed := not floor_now and is_on_floor()
	if landed and _prev_vy < -4.0:
		last_land_speed = -_prev_vy
		Audio.play_at("land", global_position, -4.0 if is_player else -10.0)
	if is_on_floor() and hv.length() > 1.0:
		_step_dist += hv.length() * delta
		var stride := 2.4 if sprint else 1.8
		if _step_dist > stride:
			_step_dist = 0.0
			var vol := (-4.0 if is_player else -10.0) - (7.0 if crouching else 0.0) + (2.0 if sprint else 0.0)
			Audio.play_at("step_" + surface(), global_position, vol, 22.0)
			if match_node and match_node.get("map") and match_node.map.weather == "rain":
				Audio.play_at("step_wet", global_position, vol - 5.0, 16.0)
	if global_position.y < KILL_Y:
		return_to_area()
	_update_model(hv.length(), delta)


## Walking into a physics prop shoves it.
var _push_query: PhysicsShapeQueryParameters3D = null
func _push_props(hv: Vector3) -> void:
	if hv.length() < 0.5:
		return
	if _push_query == null:
		_push_query = PhysicsShapeQueryParameters3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 0.62
		_push_query.shape = sp
		_push_query.collision_mask = PhysicsProp.LAYER
	_push_query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, 0.55, 0) + hv.normalized() * 0.2)
	var hits := get_world_3d().direct_space_state.intersect_shape(_push_query, 6)
	for h in hits:
		var body = h.collider
		if not (body is RigidBody3D):
			continue
		var to: Vector3 = body.global_position - global_position
		to.y = 0.0
		if to.normalized().dot(hv.normalized()) < 0.2:
			continue
		var push := to.normalized().lerp(hv.normalized(), 0.5).normalized() * minf(hv.length(), 8.0) * PUSH_FORCE
		body.apply_central_impulse(push)


func _update_model(hspeed: float, delta: float) -> void:
	if model == null:
		return
	model.move_speed = hspeed
	var fwd := get_forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	model.move_local = Vector2(velocity.dot(right), velocity.dot(fwd))
	model.aim_pitch = aim_pitch_for_model()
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
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	speed_boost = maxf(0.0, speed_boost - delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			reload_left = 0.0
			ammo[weapon_index] = int(weapon().mag)
	if shield_time > 0.0:
		shield_time -= delta
		if shield_mesh:
			shield_mesh.visible = shield_time > 0.0
			shield_mesh.rotation.y += delta * 2.0
	if not is_out and hp < Weapons.MAX_HP:
		regen_delay -= delta
		if regen_delay <= 0.0:
			hp = minf(Weapons.MAX_HP, hp + Weapons.REGEN_RATE * delta)
	if is_out:
		respawn_left -= delta
		if respawn_left <= 0.0:
			respawn()


# ---------------------------------------------------------------- weapons
func select_weapon(i: int) -> void:
	i = clampi(i, 0, Weapons.DEFS.size() - 1)
	if match_node and match_node.has_method("weapon_allowed") and not match_node.weapon_allowed(i):
		return
	if i == weapon_index and model.weapon_id == i:
		return
	weapon_index = i
	reload_left = 0.0
	fire_cooldown = maxf(fire_cooldown, 0.25)
	model.set_weapon(i)
	if is_inside_tree():  # not during setup, before the actor is in the scene
		Audio.play_at("weapon_switch", global_position + Vector3(0, 1.2, 0), -3.0 if is_player else -14.0, 14.0)
	if ammo[i] <= 0:
		start_reload()


func start_reload() -> void:
	if reload_left > 0.0 or ammo[weapon_index] >= int(weapon().mag) or is_out:
		return
	reload_left = float(weapon().reload)
	Audio.play_at("reload_" + String(weapon().id), global_position + Vector3(0, 1.2, 0), -2.0 if is_player else -12.0, 20.0)


func can_fire() -> bool:
	return not is_out and not frozen and fire_cooldown <= 0.0 and reload_left <= 0.0


## Fires the current weapon toward `aim_point`. Returns true if a shot was fired.
func fire_at(aim_point: Vector3, extra_spread := 0.0) -> bool:
	if not can_fire() or match_node == null:
		return false
	var w := weapon()
	if ammo[weapon_index] <= 0:
		start_reload()
		if is_player:
			Audio.play("dry_fire", -4.0)
		return false
	ammo[weapon_index] -= 1
	fire_cooldown = float(w.rate)
	last_shot = float(match_node.elapsed)
	var muzzle := get_muzzle_position()
	var base_dir := (aim_point - muzzle)
	if base_dir.length() < 0.1:
		base_dir = get_forward()
	base_dir = base_dir.normalized()
	var spread := float(w.spread) + extra_spread + (0.0 if crouching else 0.4)
	var col := team_color.lightened(0.2)
	var dirs: Array = []
	var kind := Weapons.kind(weapon_index)
	for p in int(w.pellets):
		var d := Weapons.spread_dir(base_dir, spread)
		dirs.append(d)
		match kind:
			"hitscan":
				_hitscan(muzzle, d, float(w.range), float(w.damage), col)
			"arc":
				_arc(muzzle, d, w, col, false)
			_:
				var pr := Projectile.new()
				match_node.add_child(pr)
				pr.setup(self, muzzle, d, float(w.speed), float(w.range), float(w.damage), col)
				if kind == "grenade":
					pr.make_grenade(float(w.gravity), float(w.splash), float(w.fuse))
	if match_node.net and match_node.net.is_host():
		match_node.net.broadcast_shot(self, muzzle, dirs)
	if match_node.recorder:
		match_node.recorder.add_shot(self, muzzle, dirs, weapon_index)
	Effects.flash(match_node, muzzle, col)
	Audio.play_at(String(w.sound), muzzle, 0.0 if is_player else -6.0, 45.0)
	model.recoil = 1.0
	if ammo[weapon_index] <= 0:
		if is_player:
			Audio.play("dry_fire", -6.0)
		start_reload()
	return true


## CLIENT: show a shot that happened on the host (no damage is applied here).
func visual_fire(muzzle: Vector3, dirs: Array, weapon_i: int) -> void:
	var w := Weapons.def(weapon_i)
	if match_node and match_node.recorder:
		match_node.recorder.add_shot(self, muzzle, dirs, weapon_i)
	var col := team_color.lightened(0.2)
	var kind := Weapons.kind(weapon_i)
	for d in dirs:
		if kind == "arc":
			_arc(muzzle, d, w, col, true)
		elif float(w.speed) <= 0.0:
			var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + d * float(w.range), 1 | 2 | 4)
			q.exclude = [get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			var end: Vector3 = muzzle + d * float(w.range) if hit.is_empty() else hit.position
			if not is_player:
				Audio.whiz(muzzle, end)
			Effects.beam(match_node, muzzle, end, col)
			if not hit.is_empty():
				Effects.burst(match_node, end, col, 10, 3.0)
		else:
			var pr := Projectile.new()
			pr.visual_only = true
			match_node.add_child(pr)
			pr.setup(self, muzzle, d, float(w.speed), float(w.range), 0.0, col)
			if kind == "grenade":
				pr.make_grenade(float(w.gravity), float(w.splash), float(w.fuse))
	Effects.flash(match_node, muzzle, col)
	Audio.play_at(String(w.sound), muzzle, 0.0 if is_player else -6.0, 45.0)
	model.recoil = 1.0


## Ground type under the feet for footstep sounds: the map's ground, or metal /
## concrete when standing on something raised (containers, crates, roofs).
func surface() -> String:
	var m = match_node.get("map") if match_node else null
	var ground := String(m.surface) if m and "surface" in m else "concrete"
	if global_position.y > 0.45:
		return "metal" if m and String(m.raised_surface) == "metal" else "concrete"
	return ground


## ARC CASTER: lightning to the first thing in range; an opponent that is hit
## passes the arc on to the nearest other opponent within `chain` metres.
## With visual_only the same path is drawn but no damage is dealt (clients).
func _arc(from: Vector3, dir: Vector3, w: Dictionary, col: Color, visual_only: bool) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * float(w.range), ALIVE_MASK)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var pts: Array = [from]
	if hit.is_empty():
		# no target: a short crackle in the air
		pts.append(from + dir * randf_range(2.0, 4.0))
		Effects.lightning(match_node, pts, col, 0.25)
		return
	pts.append(hit.position)
	var first = hit.collider
	if first is Actor and is_enemy(first):
		if not visual_only:
			match_node.apply_damage(self, first, float(w.damage), hit.position)
		var best: Actor = null
		var best_d := float(w.chain)
		for a in match_node.actors:
			if a == first or a == self or a.is_out or not is_enemy(a):
				continue
			var dd: float = a.get_chest_position().distance_to(first.get_chest_position())
			if dd < best_d:
				var q2 := PhysicsRayQueryParameters3D.create(first.get_chest_position(), a.get_chest_position(), 1)
				if space.intersect_ray(q2).is_empty():
					best = a
					best_d = dd
		if best:
			pts.append(best.get_chest_position())
			if not visual_only:
				match_node.apply_damage(self, best, float(w.damage) * 0.6, best.get_chest_position())
	elif not visual_only and first is PhysicsProp:
		first.hit(hit.position, dir, float(w.damage) * 0.3)
	Effects.lightning(match_node, pts, col, 0.6 if pts.size() > 2 else 0.4)
	Effects.burst(match_node, pts[pts.size() - 1], col.lightened(0.4), 5, 2.0)


func _hitscan(from: Vector3, dir: Vector3, max_range: float, dmg: float, col: Color) -> void:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * max_range, ALIVE_MASK)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = from + dir * max_range
	if not hit.is_empty():
		end = hit.position
		if hit.collider is Actor:
			match_node.apply_damage(self, hit.collider, dmg, end)
		else:
			if hit.collider is PhysicsProp:
				hit.collider.hit(end, dir, dmg * 0.35)
				Audio.play_at("impact_metal", end, -6.0, 26.0)
			Effects.impact_mark(match_node, end, hit.normal, col)
		Effects.burst(match_node, end, col, 10, 3.0)
	if not is_player:
		Audio.whiz(from, end)
	Effects.beam(match_node, from, end, col)


# ---------------------------------------------------------------- damage / tag out
## Called by the match when energy reached zero. Out for RESPAWN_TIME seconds,
## then respawns with a short shield.
func on_tagged(by: Actor) -> void:
	is_out = true
	times_tagged += 1
	last_tagged_by = by
	respawn_left = float(match_node.respawn_time) if match_node and "respawn_time" in match_node else RESPAWN_TIME
	velocity = Vector3.ZERO
	hp = 0.0
	Effects.burst(match_node, get_chest_position(), team_color.lightened(0.3), 36, 6.0)
	Effects.ring(match_node, global_position + Vector3(0, 0.1, 0), team_color, 2.5, 0.6)
	Effects.debris(match_node, get_chest_position(), team_color, velocity + (global_position - by.global_position).normalized() * 3.0 if by else Vector3.ZERO)
	model.visible = false
	if name_label:
		name_label.visible = false
	collision_layer = 0
	collision_mask = 1


var _vis_prev := Vector3.INF
var _vis_curr := Vector3.INF
var _vis_frame := -1


## Interpolated position for everything drawn (model, camera). Call each frame.
func visual_position() -> Vector3:
	var pf := Engine.get_physics_frames()
	if pf != _vis_frame:
		_vis_frame = pf
		_vis_prev = _vis_curr
		_vis_curr = global_position
	if _vis_prev == Vector3.INF or _vis_prev.distance_squared_to(_vis_curr) > 9.0 or _vis_curr.distance_squared_to(global_position) > 0.0001:
		_vis_prev = global_position
		_vis_curr = global_position
		return global_position
	return _vis_prev.lerp(_vis_curr, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))


func _process(_delta: float) -> void:
	update_visual()


func update_visual() -> void:
	if model and model.top_level and is_inside_tree():
		model.global_position = visual_position()


func respawn() -> void:
	is_out = false
	set_crouch(false)
	global_position = match_node.get_spawn_point(self) if match_node else Vector3(0, 1, 0)
	velocity = Vector3.ZERO
	shield_time = SHIELD_TIME
	hp = Weapons.MAX_HP
	speed_boost = 0.0
	armor = 0.0
	for i in ammo.size():
		ammo[i] = int(Weapons.DEFS[i].mag)
	reload_left = 0.0
	model.visible = true
	if name_label:
		name_label.visible = true
	collision_layer = 2
	collision_mask = ALIVE_MASK
	look_yaw = match_node.get_spawn_yaw(self) if match_node else 0.0
	model.rotation.y = look_yaw
	Effects.ring(match_node, global_position + Vector3(0, 0.1, 0), team_color, 2.0, 0.5)
	on_respawned()


func on_respawned() -> void:
	pass


## Head / arm pitch for the character model (overridden by the player and bots).
func aim_pitch_for_model() -> float:
	return 0.0


func on_damaged(_by: Actor, _amount: float) -> void:
	pass


func set_frozen(v: bool) -> void:
	frozen = v
	if v:
		velocity.x = 0.0
		velocity.z = 0.0
