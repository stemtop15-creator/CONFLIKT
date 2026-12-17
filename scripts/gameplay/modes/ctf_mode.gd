extends GameModeBase
## MODE 5 — CAPTURE THE FLAG
## Each team has a flag on its base. Run into the enemy flag to take it and
## bring it to your own base while your flag is at home to score a capture.
## Tagging the carrier drops the flag; touching your dropped flag returns it,
## otherwise it returns by itself after 20 s.

const CAPTURE_RADIUS := 2.4

var flags: Array[CTFFlag] = []
var taken_count := 0


func setup(p_match: Node) -> void:
	super.setup(p_match)
	mode_id = "ctf"
	title = "CAPTURE THE FLAG"
	target_score = 3
	duration = 420.0


func on_match_start() -> void:
	# Longer default respawn gives attackers a window to grab the flag.
	if is_equal_approx(m.respawn_time, 3.0):
		m.respawn_time = 5.0
	for t in 2:
		var f := CTFFlag.new()
		m.add_child(f)
		f.setup(t, m.map.get_flag_point(t))
		flags.append(f)


func _enemy_flag(team: int) -> CTFFlag:
	return flags[1 - clampi(team, 0, 1)]


func carried_by(a: Node) -> CTFFlag:
	for f in flags:
		if f.state == "carried" and f.carrier == a:
			return f
	return null


func tick(delta: float) -> void:
	for f in flags:
		if f.state == "carried" and (not is_instance_valid(f.carrier) or f.carrier.is_out):
			f.drop(f.global_position - Vector3(0, 0.9, 0))
		elif f.state == "dropped":
			f.drop_left -= delta
			if f.drop_left <= 0.0:
				_return(f, null)
	for a in m.actors:
		if a.is_out:
			continue
		for f in flags:
			var d := Vector2(a.global_position.x - f.global_position.x, a.global_position.z - f.global_position.z).length()
			if a.team != f.team and f.state != "carried" and d <= CTFFlag.PICK_RADIUS and absf(a.global_position.y - f.global_position.y) < 2.5:
				if carried_by(a) == null:
					_take(f, a)
			elif a.team == f.team and f.state == "dropped" and d <= CTFFlag.PICK_RADIUS:
				_return(f, a)
		# capture: carrier reaches own base while own flag is home
		var carried := carried_by(a)
		if carried:
			var own: CTFFlag = flags[a.team]
			var hd := Vector2(a.global_position.x - own.home.x, a.global_position.z - own.home.z).length()
			if hd <= CAPTURE_RADIUS and own.state == "home":
				_capture(a, carried)


func _take(f: CTFFlag, a: Actor) -> void:
	f.pick_up(a)
	taken_count += 1
	a.score += 3
	m.announce(tr("%s TOOK THE %s FLAG") % [a.display_name.to_upper(), tr(Game.TEAM_SHORT[f.team])], Game.team_color(a.team))
	m.voice_event({a.team: "flag_taken", f.team: "our_flag_taken"})
	Audio.play("objective" if a.team == m.player.team else "zone_lost", -2.0)


func _return(f: CTFFlag, by: Actor) -> void:
	f.return_home()
	if by:
		by.score += 3
	m.announce(tr("%s FLAG RETURNED") % tr(Game.TEAM_SHORT[f.team]), Game.team_color(f.team))
	m.voice_event({f.team: "flag_returned"})
	Effects.ring(m, f.home + Vector3(0, 0.2, 0), Game.team_color(f.team), 3.0, 0.6)


func _capture(a: Actor, f: CTFFlag) -> void:
	m.team_scores[a.team] += 1
	a.score += 10
	a.captures += 1
	if a == m.player and not Game.training:
		m._achieve("flag_runner")
	f.return_home()
	var own: CTFFlag = flags[a.team]
	Effects.burst(m, own.home + Vector3(0, 1.5, 0), Game.team_color(a.team), 60, 8.0)
	Effects.ring(m, own.home + Vector3(0, 0.2, 0), Game.team_color(a.team), 6.0, 0.9)
	m.announce(tr("%s CAPTURED THE FLAG!") % a.display_name.to_upper(), Game.team_color(a.team))
	m.voice_event({a.team: "flag_captured", 1 - a.team: "enemy_scored"})
	Audio.play("capture" if a.team == m.player.team else "zone_lost", 0.0)


func on_tag(tagger: Actor, target: Actor) -> void:
	if tagger.team == target.team:
		return
	tagger.score += 2
	var f := carried_by(target)
	if f:
		tagger.score += 3
		f.drop(target.global_position)
		m.announce(tr("%s FLAG DROPPED") % tr(Game.TEAM_SHORT[f.team]), Color(0.95, 0.95, 0.95))


func check_end() -> bool:
	for t in 2:
		if m.team_scores[t] >= target_score:
			m.winner_team = t
			return true
	return false


func goal_text() -> String:
	return tr("FIRST TO %d CAPTURES") % target_score


func player_hint() -> String:
	var me: Actor = m.player
	if carried_by(me):
		if flags[me.team].state != "home":
			return tr("You have the flag! Your own flag must be home to score.")
		return tr("You have the flag! Bring it to your base.")
	var own: CTFFlag = flags[me.team]
	if own.state == "carried":
		return tr("Your flag was taken — tag the carrier!")
	if own.state == "dropped":
		return tr("Your flag is on the ground — touch it to return it.")
	return tr("Take the enemy flag and bring it to your base")


func hud_items() -> Array:
	var out: Array = []
	for f in flags:
		var st: String = {"home": "HOME", "carried": "TAKEN", "dropped": "DROPPED"}.get(f.state, "")
		var prog: float = 1.0 if f.state == "home" else (f.drop_left / CTFFlag.RETURN_TIME if f.state == "dropped" else 0.0)
		out.append({"text": "%s: %s" % [tr(Game.TEAM_SHORT[f.team]), tr(st)], "color": Game.team_color(f.team),
			"progress": prog, "fill": Game.team_color(f.team), "contested": f.state == "carried", "width": 150})
	return out


# ---------------------------------------------------------------- bots
func get_bot_goal(bot) -> Dictionary:
	if flags.is_empty():
		return {}
	var t: int = bot.team
	var own: CTFFlag = flags[t]
	var enemy: CTFFlag = _enemy_flag(t)
	if carried_by(bot):
		return {"pos": own.home, "radius": 1.2, "hold": false, "key": "ctf_home", "focus": true}
	if not bot.has_meta("ctf_role"):
		var defenders := 0
		for a in m.actors:
			if a != bot and a is BotActor and a.team == t and a.get_meta("ctf_role", "") == "defend":
				defenders += 1
		var mates := 0
		for a in m.actors:
			if a.team == t:
				mates += 1
		bot.set_meta("ctf_role", "defend" if defenders < maxi(1, mates / 4) and bot.P.coord else "attack")
	var role: String = bot.get_meta("ctf_role")
	if own.state == "dropped":
		if bot.global_position.distance_to(own.global_position) < 35.0 or role == "defend":
			return {"pos": own.global_position, "radius": 0.8, "hold": false, "key": "ctf_return"}
	if own.state == "carried" and is_instance_valid(own.carrier):
		if role == "defend" or bot.global_position.distance_to(own.carrier.global_position) < 30.0:
			return {"pos": own.carrier.global_position, "radius": 2.0, "hold": false, "key": "ctf_chase"}
	if role == "defend":
		return {"pos": own.home, "radius": 5.0, "hold": true, "key": "ctf_defend"}
	if enemy.state == "carried" and is_instance_valid(enemy.carrier):
		return {"pos": enemy.carrier.global_position, "radius": 4.0, "hold": false, "key": "ctf_escort"}
	return {"pos": enemy.global_position, "radius": 0.8, "hold": false, "key": "ctf_take", "focus": true}


# ---------------------------------------------------------------- network
func net_state() -> Dictionary:
	var out: Array = []
	for f in flags:
		var idx: int = f.carrier.net_idx if f.state == "carried" and is_instance_valid(f.carrier) else -1
		out.append([["home", "carried", "dropped"].find(f.state), idx, f.global_position.x, f.global_position.y, f.global_position.z, f.drop_left])
	return {"f": out}


func apply_net_state(d: Dictionary) -> void:
	var arr: Array = d.get("f", [])
	for i in mini(arr.size(), flags.size()):
		var f: CTFFlag = flags[i]
		var e: Array = arr[i]
		var st: String = ["home", "carried", "dropped"][clampi(int(e[0]), 0, 2)]
		if st == "carried":
			var who: Node = null
			for a in m.actors:
				if a.net_idx == int(e[1]):
					who = a
			if who and (f.state != "carried" or f.carrier != who):
				f.pick_up(who)
		elif st == "dropped":
			if f.state != "dropped":
				f.drop(Vector3(e[2], e[3], e[4]))
			f.drop_left = float(e[5])
		elif f.state != "home":
			f.return_home()
