class_name BotActor
extends Actor
## AI-controlled participant.
## Uses NavigationAgent3D for path finding and a small state machine:
##   OBJECTIVE – move to the goal chosen by the game mode (zone, core, relay…)
##   HOLD      – stay inside a zone, moving around and watching for enemies
##   CHASE     – pursue a visible enemy and tag it
##   EVADE     – back off from a close enemy while the own tag is cooling down
##   HUNT      – go to the last known enemy position (score modes)
##   ROAM      – patrol between map roam points when nothing else to do
## Difficulty changes reaction time, decision rate, vision, accuracy,
## aggression, prediction, coordination and speed — not only speed.

enum State { OBJECTIVE, HOLD, CHASE, EVADE, HUNT, ROAM }

const DIFF := [
	# EASY
	{"reaction": 0.9, "think": 1.1, "view": 15.0, "fov_cos": 0.42, "spread": 7.0, "aggr": 0.3, "speed": 0.86,
	 "sprint": 0.2, "predict": 0.0, "coord": false, "max_chasers": 3, "evade": 0.05, "turn": 5.0, "hunt_noise": 9.0},
	# NORMAL
	{"reaction": 0.45, "think": 0.65, "view": 21.0, "fov_cos": 0.25, "spread": 3.5, "aggr": 0.5, "speed": 0.95,
	 "sprint": 0.55, "predict": 0.45, "coord": true, "max_chasers": 2, "evade": 0.3, "turn": 8.0, "hunt_noise": 4.0},
	# HARD
	{"reaction": 0.2, "think": 0.35, "view": 28.0, "fov_cos": 0.05, "spread": 1.5, "aggr": 0.65, "speed": 1.0,
	 "sprint": 0.9, "predict": 0.9, "coord": true, "max_chasers": 2, "evade": 0.6, "turn": 12.0, "hunt_noise": 1.0},
]

var difficulty := 1
var P: Dictionary = {}
var state := State.ROAM
var agent: NavigationAgent3D

var goal: Dictionary = {}           # from the game mode: {pos, radius, kind, key}
var target_actor: Actor = null       # chase target
var threat: Actor = null             # evade source
var aggro_actor: Actor = null        # who attacked our team recently
var aggro_until := 0.0
var seen_since: Dictionary = {}      # Actor -> time first seen (reaction delay)
var assigned_key := ""               # zone / objective assignment (coordination)

var _think_timer := 0.0
var _repath_timer := 0.0
var _dest := Vector3.INF
var _hold_point := Vector3.INF
var _hold_timer := 0.0
var _sprint_wish := false
var _jump_wish := false
var _stuck_timer := 0.0
var _stuck_pos := Vector3.ZERO
var _stuck_count := 0
var _idle_checks := 0
var _evade_timer := 0.0
var _unreachable: Dictionary = {}    # key -> time until which it is ignored
var _now := 0.0
var _nav_ready := false
var _fire_target: Actor = null
var _crouch_wish := false
var _strafe := 1.0
var _strafe_timer := 0.0


func setup_bot(p_match: Node, p_team: int, p_color: Color, p_variant: int, p_name: String, p_difficulty: int) -> void:
	setup_actor(p_match, p_team, p_color, p_variant, p_name)
	difficulty = clampi(p_difficulty, 0, 2)
	P = DIFF[difficulty]
	speed_mult = P.speed
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.7
	agent.target_desired_distance = 0.8
	agent.radius = 0.4
	agent.height = 1.8
	agent.path_max_distance = 3.0
	agent.avoidance_enabled = false
	add_child(agent)
	_think_timer = randf_range(0.0, 0.5)


func _physics_process(delta: float) -> void:
	_now += delta
	actor_tick(delta)
	if frozen or is_out:
		move_actor(Vector3.ZERO, false, false, delta)
		return
	if not _nav_ready:
		_nav_ready = NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) > 0
	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = P.think * randf_range(0.8, 1.2)
		_think()
	var dir := _steer(delta)
	_update_facing(dir, delta)
	move_actor(dir, _sprint_wish, _jump_wish, delta)
	_jump_wish = false
	_try_fire()
	_check_stuck(delta, dir)


# ================================================================= decisions
func _think() -> void:
	_update_perception()
	var mode = match_node.mode
	goal = mode.get_bot_goal(self)
	var order: Dictionary = match_node.order_goal(self)
	if not order.is_empty():
		goal = order
	if not goal.is_empty() and _unreachable.get(goal.get("key", ""), 0.0) > _now:
		goal = {}

	var visible_enemy := _best_visible_enemy()
	var dist_enemy := INF
	if visible_enemy:
		dist_enemy = global_position.distance_to(visible_enemy.global_position)

	# Bonuses: low energy -> look for ENERGY; otherwise grab anything close when calm.
	var low := hp < 45.0
	var pk: Pickup = match_node.find_pickup(self, "energy" if low else "", 30.0 if low else 14.0)
	var focus: bool = goal.get("focus", false)
	if pk and (low or (visible_enemy == null and randf() < 0.5 and not focus)):
		goal = {"pos": pk.global_position, "radius": 0.8, "hold": false, "key": "pickup"}
		target_actor = null
		_set_state(State.OBJECTIVE)
		_go_to(pk.global_position, "")
		_sprint_wish = randf() < P.sprint
		return

	# Evade: enemy very close while our tag is on cooldown (smarter bots only).
	if visible_enemy and dist_enemy < 9.0 and (reload_left > 0.3 or hp < 35.0) and randf() < P.evade:
		threat = visible_enemy
		_evade_timer = 1.0
		_set_state(State.EVADE)
		return

	# Should we chase?
	var chase := false
	if visible_enemy:
		if goal.is_empty():
			chase = true
		else:
			var goal_dist := global_position.distance_to(goal.pos)
			var enemy_in_goal := visible_enemy.global_position.distance_to(goal.pos) < float(goal.get("radius", 4.0)) + 2.0
			chase = enemy_in_goal or dist_enemy < 10.0 or (dist_enemy < 22.0 and randf() < P.aggr and goal_dist > 6.0)
			if focus:
				chase = dist_enemy < 7.0 and goal_dist > 14.0
	if aggro_actor and is_instance_valid(aggro_actor) and aggro_until > _now and aggro_actor.can_be_tagged():
		var ad := global_position.distance_to(aggro_actor.global_position)
		if ad < P.view and (visible_enemy == null or ad < dist_enemy + 3.0):
			visible_enemy = aggro_actor
			chase = true
	if chase and visible_enemy and match_node.count_chasers(visible_enemy, self) < P.max_chasers:
		target_actor = visible_enemy
		_set_state(State.CHASE)
		return

	target_actor = null
	if not goal.is_empty():
		var inside := global_position.distance_to(goal.pos) < float(goal.get("radius", 2.0)) * 0.8
		if inside and goal.get("hold", false):
			_set_state(State.HOLD)
		else:
			_set_state(State.OBJECTIVE)
			_go_to(goal.pos, goal.get("key", ""))
		_sprint_wish = (randf() < P.sprint or focus) and global_position.distance_to(goal.pos) > 8.0
		return

	# No objective: hunt enemies (score modes) or roam.
	var prey: Actor = match_node.find_hunt_target(self)
	if prey and randf() < 0.85:
		var noise := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * float(P.hunt_noise)
		_set_state(State.HUNT)
		_go_to(prey.global_position + noise, "")
		_sprint_wish = randf() < P.sprint
		return
	_set_state(State.ROAM)
	if _dest == Vector3.INF or agent.is_navigation_finished():
		_go_to(match_node.random_roam_point(), "")
	_sprint_wish = false


func _set_state(s: State) -> void:
	if s != state:
		state = s
		_repath_timer = 0.0
		if s != State.HOLD:
			_hold_point = Vector3.INF


func _update_perception() -> void:
	var visible_now := {}
	for a in match_node.actors:
		if a == self or not is_enemy(a) or a.is_out:
			continue
		var to: Vector3 = a.global_position - global_position
		var d := to.length()
		if d > P.view:
			continue
		var in_fov: bool = d < 5.0 or get_forward().dot(Vector3(to.x, 0, to.z).normalized()) > P.fov_cos
		if not in_fov:
			continue
		if not has_line_of_sight_to(get_eye_position(), a.get_chest_position()):
			continue
		visible_now[a] = true
		if not seen_since.has(a):
			seen_since[a] = _now
	for a in seen_since.keys():
		if not visible_now.has(a):
			seen_since.erase(a)


## Nearest visible, taggable enemy whose reaction delay has passed.
func _best_visible_enemy() -> Actor:
	var best: Actor = null
	var best_d := INF
	for a in seen_since.keys():
		if not is_instance_valid(a) or not a.can_be_tagged():
			continue
		if _now - float(seen_since[a]) < P.reaction:
			continue
		var d := global_position.distance_to(a.global_position)
		if d < best_d:
			best_d = d
			best = a
	return best


## Called by the match when an ally was tagged nearby: react to the attacker.
func alert(attacker: Actor) -> void:
	if attacker == null or not is_enemy(attacker):
		return
	aggro_actor = attacker
	aggro_until = _now + 6.0
	if not seen_since.has(attacker):
		# Being alerted shortens the reaction delay.
		seen_since[attacker] = _now - P.reaction * 0.5
	_think_timer = minf(_think_timer, 0.15)


# ================================================================= steering
## Closest walkable ground point near p. If p is on top of / inside an
## obstacle (e.g. a fountain), nearby points around it are tried instead.
static func ground_point(map_rid: RID, p: Vector3) -> Vector3:
	var snapped := NavigationServer3D.map_get_closest_point(map_rid, p)
	if absf(snapped.y - p.y) < 0.9:
		return snapped
	for r: float in [2.2, 3.5, 5.0]:
		for i in 8:
			var a := i * TAU / 8.0
			var q := p + Vector3(cos(a), 0.0, sin(a)) * r
			var s := NavigationServer3D.map_get_closest_point(map_rid, q)
			if absf(s.y - p.y) < 0.9 and Vector2(s.x - q.x, s.z - q.z).length() < 1.0:
				return s
	return snapped


func _go_to(p: Vector3, key: String) -> void:
	var map_rid := get_world_3d().navigation_map
	var snapped := ground_point(map_rid, p)
	if snapped == Vector3.ZERO and p.length() > 1.0:
		snapped = p
	if _dest != Vector3.INF and _dest.distance_to(snapped) < 0.8 and not agent.is_navigation_finished():
		return
	_dest = snapped
	agent.target_position = snapped
	if key != "":
		_check_reachable.call_deferred(key)


func _check_reachable(key: String) -> void:
	await get_tree().physics_frame
	if not is_inside_tree() or agent == null:
		return
	if not agent.is_target_reachable():
		_unreachable[key] = _now + 6.0


func _steer(delta: float) -> Vector3:
	var dir := Vector3.ZERO
	match state:
		State.CHASE:
			if target_actor == null or not is_instance_valid(target_actor) or not target_actor.can_be_tagged():
				target_actor = null
				_think_timer = 0.0
				return Vector3.ZERO
			var lead: Vector3 = target_actor.velocity * float(P.predict) * 0.45
			lead.y = 0.0
			var aim: Vector3 = target_actor.global_position + lead
			var d := global_position.distance_to(aim)
			_sprint_wish = d > 18.0 and (difficulty > 0 or randf() < 0.5)
			if d < 16.0 and has_line_of_sight(target_actor):
				# In range: strafe around the target instead of running into it.
				_strafe_timer -= delta
				if _strafe_timer <= 0.0:
					_strafe_timer = randf_range(0.6, 1.8)
					_strafe = -_strafe if randf() < 0.6 else _strafe
				var to_t := (aim - global_position)
				to_t.y = 0.0
				var side := to_t.normalized().cross(Vector3.UP) * _strafe
				var close := 1.0 if d > 9.0 else (-0.6 if d < 5.0 else 0.0)
				dir = side * 0.8 + to_t.normalized() * close
			else:
				_repath_timer -= delta
				if _repath_timer <= 0.0:
					_repath_timer = 0.3
					_go_to(aim, "")
				dir = _path_dir()
		State.EVADE:
			_evade_timer -= delta
			if threat == null or not is_instance_valid(threat) or _evade_timer <= 0.0:
				_think_timer = 0.0
				return Vector3.ZERO
			_repath_timer -= delta
			if _repath_timer <= 0.0:
				_repath_timer = 0.5
				var away := (global_position - threat.global_position).normalized()
				_go_to(global_position + away * 7.0 + away.cross(Vector3.UP) * randf_range(-3, 3), "")
			dir = _path_dir()
			_sprint_wish = true
		State.HOLD:
			if goal.is_empty():
				return Vector3.ZERO
			_hold_timer -= delta
			if _hold_point == Vector3.INF or _hold_timer <= 0.0 or global_position.distance_to(_hold_point) < 0.6:
				_hold_timer = randf_range(1.5, 3.0)
				var r := float(goal.get("radius", 3.0)) * 0.6
				var a := randf() * TAU
				_hold_point = goal.pos + Vector3(cos(a), 0, sin(a)) * randf_range(0.0, r)
				_go_to(_hold_point, "")
			dir = _path_dir() * 0.6
			_sprint_wish = false
			if _hold_timer > 2.8:
				_crouch_wish = difficulty > 0 and randf() < 0.35
		_:
			dir = _path_dir()
	set_crouch(_crouch_wish and state == State.HOLD and dir.length() < 0.5)
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()
	dir += _separation() * 0.6
	if dir.length() > 1.0:
		dir = dir.normalized()
	return dir


func _path_dir() -> Vector3:
	if not _nav_ready or _dest == Vector3.INF:
		return Vector3.ZERO
	if agent.is_navigation_finished():
		return Vector3.ZERO
	var next := agent.get_next_path_position()
	var to := next - global_position
	if to.y > 0.45 and Vector2(to.x, to.z).length() < 1.6 and is_on_floor():
		_jump_wish = true
	to.y = 0.0
	if to.length() < 0.05:
		return Vector3.ZERO
	return to.normalized()


## Keeps bots from stacking on top of each other.
func _separation() -> Vector3:
	var push := Vector3.ZERO
	for a in match_node.actors:
		if a == self or a.is_out:
			continue
		var off: Vector3 = global_position - a.global_position
		off.y = 0.0
		var d := off.length()
		if d < 1.3 and d > 0.001:
			push += off / d * (1.3 - d)
	return push


func _update_facing(dir: Vector3, delta: float) -> void:
	var want := look_yaw
	var look_at_actor: Actor = null
	if state == State.CHASE and target_actor:
		look_at_actor = target_actor
	elif state != State.EVADE and _fire_target:
		look_at_actor = _fire_target
	elif state == State.HOLD:
		look_at_actor = _best_visible_enemy()
	if look_at_actor:
		var to := look_at_actor.global_position - global_position
		if Vector2(to.x, to.z).length() > 0.2:
			want = atan2(-to.x, -to.z)
	elif dir.length() > 0.15:
		want = atan2(-dir.x, -dir.z)
	look_yaw = lerp_angle(look_yaw, want, 1.0 - exp(-float(P.turn) * delta))
	model.rotation.y = look_yaw


func get_aim_direction() -> Vector3:
	var flat := get_forward()
	if target_actor and is_instance_valid(target_actor):
		var to := (target_actor.get_chest_position() - get_eye_position()).normalized()
		var flat_to := Vector3(to.x, 0, to.z).normalized()
		if flat.dot(flat_to) > 0.9:
			return to
	return flat


# ================================================================= shooting
func _try_fire() -> void:
	# Pick the target: the chase target, otherwise any visible enemy in range.
	var t: Actor = target_actor if (target_actor and is_instance_valid(target_actor) and target_actor.can_be_tagged()) else null
	if t == null:
		t = _best_visible_enemy()
	_fire_target = null
	if t == null:
		if ammo[weapon_index] < int(weapon().mag) / 2:
			start_reload()
		return
	var d := global_position.distance_to(t.global_position)
	# Weapon choice by distance
	# Weapon choice by distance and by the bot's own style:
	# 0 = classic (Blaster / Scatter / Rail), 1 = heavy (Arc close, Nova mid), 2 = mixed.
	var style := get_instance_id() % 3
	var want := 0
	if d < 8.0:
		want = 4 if style == 1 or (style == 2 and d < 5.0) else 1
	elif d > 26.0 and difficulty > 0:
		want = 2
	elif d > 9.0 and (style == 1 or (style == 2 and d > 16.0)):
		want = 3
	if match_node and not match_node.weapon_allowed(want):
		want = weapon_index if match_node.weapon_allowed(weapon_index) else int(match_node.allowed_weapons[0])
	if want != weapon_index and reload_left <= 0.0:
		select_weapon(want)
	if d > float(weapon().range) * 0.95:
		return
	_fire_target = t
	if not can_fire():
		return
	# Must be roughly facing the target and see it.
	var to := t.global_position - global_position
	var flat := Vector3(to.x, 0, to.z).normalized()
	if get_forward().dot(flat) < 0.93:
		return
	if not has_line_of_sight_to(get_eye_position(), t.get_chest_position()):
		return
	if not seen_since.has(t) or _now - float(seen_since[t]) < P.reaction:
		return
	var aim := t.get_chest_position()
	var spd := float(weapon().speed)
	if spd > 0.0:
		aim += t.velocity * (d / spd) * float(P.predict)
		if Weapons.kind(weapon_index) == "grenade":
			var tt := d / spd
			aim += Vector3(0, 0.5 * float(weapon().gravity) * tt * tt * 0.95, 0)
	var extra: float = float(P.spread) + (1.5 if velocity.length() > 2.0 else 0.0)
	fire_at(aim, extra)


func on_damaged(by: Actor, _amount: float) -> void:
	alert(by)


# ================================================================= stuck recovery
func _check_stuck(delta: float, dir: Vector3) -> void:
	_stuck_timer += delta
	if _stuck_timer < 1.2:
		return
	_stuck_timer = 0.0
	var moved := Vector2(global_position.x - _stuck_pos.x, global_position.z - _stuck_pos.z).length()
	_stuck_pos = global_position
	var wants_move := dir.length() > 0.3 and state != State.HOLD
	# Watchdog: a bot that has not moved for ~5 s
	# while roaming or hunting (e.g. an empty path) picks a fresh roam destination.
	if moved <= 0.5 and (state == State.ROAM or state == State.HUNT):
		_idle_checks += 1
		if _idle_checks >= 4:
			_idle_checks = 0
			_dest = Vector3.INF
			_go_to(match_node.random_roam_point(), "")
			_think_timer = 0.0
	else:
		_idle_checks = 0
	if not wants_move or moved > 0.5:
		_stuck_count = 0
		return
	_stuck_count += 1
	match _stuck_count:
		1:
			_jump_wish = true
		2:
			_jump_wish = true
			_dest = Vector3.INF
			_go_to(global_position + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)), "")
		3:
			if not goal.is_empty():
				_unreachable[goal.get("key", "")] = _now + 8.0
			_dest = Vector3.INF
			_go_to(match_node.random_roam_point(), "")
		_:
			# Last resort: snap back onto the navigation mesh.
			var p := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, global_position)
			if p != Vector3.ZERO:
				global_position = p + Vector3(0, 0.2, 0)
			_stuck_count = 0
			_dest = Vector3.INF
			_think_timer = 0.0


func on_respawned() -> void:
	_dest = Vector3.INF
	target_actor = null
	seen_since.clear()
	_stuck_count = 0
	_think_timer = 0.1


func aim_pitch_for_model() -> float:
	if state == State.CHASE or _fire_target != null:
		return clampf(asin(clampf(get_aim_direction().y, -1.0, 1.0)), -0.8, 0.8)
	return 0.0
