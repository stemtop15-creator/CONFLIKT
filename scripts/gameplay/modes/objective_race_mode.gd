extends GameModeBase
## MODE 3 — OBJECTIVE RACE
## Each team must complete three stages in order:
##   1. Collect 3 data cores (each core can be collected once per team)
##   2. Activate the RELAY (stand in it for RELAY_TIME without enemies)
##   3. Hold the UPLINK zone for UPLINK_TIME seconds (cumulative)
## The first team to finish wins. At time-out, more progress wins.

const CORES_NEEDED := 3
const RELAY_TIME := 6.0
const UPLINK_TIME := 40.0
const RELAY_RADIUS := 3.5
const UPLINK_RADIUS := 5.0

var cores: Array[ObjectiveCore] = []
var relay: CaptureZone
var uplink: CaptureZone
var stage := [0, 0]
var cores_count := [0, 0]
var relay_progress := [0.0, 0.0]
var uplink_progress := [0.0, 0.0]


func setup(p_match: Node) -> void:
	super.setup(p_match)
	mode_id = "objective_race"
	title = "OBJECTIVE RACE"
	target_score = 100
	duration = 420.0


func on_match_start() -> void:
	var i := 0
	for p in m.map.core_points:
		var c := ObjectiveCore.new()
		m.add_child(c)
		c.global_position = p
		c.setup(i)
		cores.append(c)
		i += 1
	relay = CaptureZone.new()
	m.add_child(relay)
	relay.global_position = m.map.relay_point
	relay.setup("R", RELAY_RADIUS, "RELAY")
	uplink = CaptureZone.new()
	m.add_child(uplink)
	uplink.global_position = m.map.uplink_point
	uplink.setup("U", UPLINK_RADIUS, "UPLINK")
	_refresh()


func tick(delta: float) -> void:
	# Stage 1: cores
	for a in m.actors:
		if a.is_out:
			continue
		var t: int = a.team
		if stage[t] != 0:
			continue
		for c in cores:
			if c.collected[t]:
				continue
			if a.global_position.distance_to(c.global_position) < ObjectiveCore.PICKUP_RADIUS:
				c.collected[t] = true
				c.update_visual()
				cores_count[t] += 1
				a.score += 5
				Effects.burst(m, c.global_position + Vector3(0, 1.3, 0), Game.TEAM_COLORS[t], 30, 5.0)
				if t == m.player.team:
					Audio.play("objective", -2.0)
				m.announce("%s COLLECTED A DATA CORE (%d/%d)" % [Game.TEAM_SHORT[t], cores_count[t], CORES_NEEDED], Game.TEAM_COLORS[t])
				if cores_count[t] >= CORES_NEEDED:
					stage[t] = 1
					m.announce("%s: ACTIVATE THE RELAY!" % Game.TEAM_SHORT[t], Game.TEAM_COLORS[t])
				break
	# Stage 2 and 3: relay / uplink
	_zone_stage(relay, 1, relay_progress, RELAY_TIME, delta)
	_zone_stage(uplink, 2, uplink_progress, UPLINK_TIME, delta)
	_refresh()


func _zone_stage(z: CaptureZone, needed_stage: int, progress: Array, total: float, delta: float) -> void:
	var counts := alive_in(z)
	z.contested = counts[0] > 0 and counts[1] > 0
	for t in 2:
		if stage[t] != needed_stage or counts[t] == 0 or counts[1 - t] > 0:
			continue
		var speed := 1.0 + 0.25 * (mini(counts[t], 3) - 1)
		progress[t] = minf(total, progress[t] + delta * speed)
		if progress[t] >= total:
			stage[t] = needed_stage + 1
			for a in m.actors:
				if a.team == t and not a.is_out and z.contains(a.global_position):
					a.score += 10
					a.captures += 1
			Effects.ring(m, z.global_position + Vector3(0, 0.2, 0), Game.TEAM_COLORS[t], z.radius * 1.6, 0.8)
			Audio.play("capture" if t == m.player.team else "zone_lost", -2.0)
			if needed_stage == 1:
				m.announce("%s ACTIVATED THE RELAY — HOLD THE UPLINK!" % Game.TEAM_SHORT[t], Game.TEAM_COLORS[t])
			else:
				m.announce("%s UPLINK COMPLETE!" % Game.TEAM_SHORT[t], Game.TEAM_COLORS[t])


func progress_percent(t: int) -> int:
	var p := 0.3 * float(cores_count[t]) / CORES_NEEDED
	p += 0.2 * relay_progress[t] / RELAY_TIME
	p += 0.5 * uplink_progress[t] / UPLINK_TIME
	return int(round(p * 100.0))


func _refresh() -> void:
	for t in 2:
		m.team_scores[t] = progress_percent(t)
	# Zone colours show who is working on them
	for pair in [[relay, 1, relay_progress, RELAY_TIME], [uplink, 2, uplink_progress, UPLINK_TIME]]:
		var z: CaptureZone = pair[0]
		var st: int = pair[1]
		var prog: Array = pair[2]
		var total: float = pair[3]
		var active := []
		for t in 2:
			if stage[t] == st:
				active.append(t)
		if z.contested:
			z.set_color(Color(1.0, 0.8, 0.3))
			z.set_sub_text("CONTESTED", Color(1, 0.85, 0.3))
		elif active.size() == 1:
			var t: int = active[0]
			z.set_color(Game.TEAM_COLORS[t])
			z.set_sub_text("%d%%" % int(prog[t] / total * 100.0) if prog[t] > 0.0 else "", Color.WHITE)
		elif active.size() == 2:
			z.set_color(Color(0.85, 0.5, 0.9))
			z.set_sub_text("B %d%%  R %d%%" % [int(prog[0] / total * 100.0), int(prog[1] / total * 100.0)], Color.WHITE)
		else:
			z.set_color(Color(0.6, 0.62, 0.66), false)
			z.set_sub_text("LOCKED" if stage[0] < st and stage[1] < st else "DONE", Color(0.7, 0.7, 0.75))


func on_tag(tagger: Actor, target: Actor) -> void:
	if tagger.team != target.team:
		tagger.score += 2


func check_end() -> bool:
	for t in 2:
		if stage[t] >= 3:
			m.winner_team = t
			return true
	return false


func resolve_timeout() -> void:
	var a := progress_percent(0)
	var b := progress_percent(1)
	m.winner_team = 0 if a > b else (1 if b > a else -1)


func score_text(team: int) -> String:
	return "%d%%" % progress_percent(team)


func goal_text() -> String:
	return "CORES  >  RELAY  >  UPLINK"


func get_bot_goal(bot) -> Dictionary:
	var t: int = bot.team
	var enemy := 1 - t
	# Some aggressive bots go and contest the enemy objective when the enemy is ahead.
	if stage[enemy] > stage[t] and stage[enemy] >= 1 and stage[enemy] <= 2 and int(bot.get_instance_id()) % 3 == 0 and bot.P.aggr > 0.4:
		var ez: CaptureZone = relay if stage[enemy] == 1 else uplink
		return {"pos": ez.global_position, "radius": ez.radius, "hold": true, "key": "contest"}
	match int(stage[t]):
		0:
			var best: ObjectiveCore = null
			var best_d := INF
			for c in cores:
				if c.collected[t]:
					continue
				var d: float = bot.global_position.distance_to(c.global_position)
				if bot.P.coord:
					d += _assigned_count("core_%d" % c.index, bot) * 25.0
				if d < best_d:
					best_d = d
					best = c
			if best:
				bot.assigned_key = "core_%d" % best.index
				return {"pos": best.global_position, "radius": 1.2, "hold": false, "key": bot.assigned_key}
		1:
			bot.assigned_key = "relay"
			return {"pos": relay.global_position, "radius": relay.radius, "hold": true, "key": "relay"}
		2:
			bot.assigned_key = "uplink"
			return {"pos": uplink.global_position, "radius": uplink.radius, "hold": true, "key": "uplink"}
	return {}


func _assigned_count(key: String, except) -> int:
	var n := 0
	for a in m.actors:
		if a != except and not a.is_player and a.team == except.team and a.assigned_key == key:
			n += 1
	return n


func player_hint() -> String:
	var t: int = m.player.team
	match int(stage[t]):
		0: return "Collect data cores: %d / %d" % [cores_count[t], CORES_NEEDED]
		1: return "Stand in the RELAY to activate it (%d%%)" % int(relay_progress[t] / RELAY_TIME * 100.0)
		2: return "Hold the UPLINK zone (%d%%)" % int(uplink_progress[t] / UPLINK_TIME * 100.0)
	return "All objectives complete!"


func hud_items() -> Array:
	var out: Array = []
	for t in 2:
		var names := ["CORES %d/3" % cores_count[t], "RELAY", "UPLINK", "DONE"]
		out.append({"text": "%s  %s" % [Game.TEAM_SHORT[t], names[mini(stage[t], 3)]], "color": Game.TEAM_COLORS[t], "progress": progress_percent(t) / 100.0, "fill": Game.TEAM_COLORS[t], "contested": false})
	return out
