extends GameModeBase
## MODE 2 — CAPTURE POINT
## Zones A/B/C. Standing in a zone moves its capture value toward your team
## (more teammates = faster, capped at 3). Both teams inside = contested.
## Each owned zone gives its team 1 point per second.

const CAPTURE_RATE := 0.2      # per second per player (max 3 players)
const SCORE_INTERVAL := 1.0
const ZONE_RADIUS := 5.5

var zones: Array[CaptureZone] = []
var _score_timer := 0.0


func setup(p_match: Node) -> void:
	super.setup(p_match)
	mode_id = "capture_point"
	title = "CAPTURE POINT"
	target_score = 150
	duration = 360.0


func on_match_start() -> void:
	for zp in m.map.zone_points:
		var z := CaptureZone.new()
		m.add_child(z)
		z.global_position = zp.pos
		z.setup(zp.id, ZONE_RADIUS)
		zones.append(z)


func tick(delta: float) -> void:
	for z in zones:
		var counts := alive_in(z)
		var blue: int = counts[0]
		var red: int = counts[1]
		z.contested = blue > 0 and red > 0
		var before_owner := z.owner_team
		if not z.contested and (blue > 0 or red > 0):
			var dir := 1.0 if blue > 0 else -1.0
			var n := mini(maxi(blue, red), 3)
			z.capture = clampf(z.capture + dir * CAPTURE_RATE * n * delta, -1.0, 1.0)
		elif blue == 0 and red == 0:
			# Unattended zones slowly drift back to their owner / neutral.
			var rest := 0.0
			if z.owner_team == 0:
				rest = 1.0
			elif z.owner_team == 1:
				rest = -1.0
			z.capture = move_toward(z.capture, rest, 0.05 * delta)
		# Ownership rules
		if z.capture >= 1.0 and z.owner_team != 0:
			z.owner_team = 0
		elif z.capture <= -1.0 and z.owner_team != 1:
			z.owner_team = 1
		elif z.owner_team == 0 and z.capture <= 0.0:
			z.owner_team = -1
		elif z.owner_team == 1 and z.capture >= 0.0:
			z.owner_team = -1
		if z.owner_team != before_owner:
			_on_owner_changed(z, before_owner)
		z.update_visual()
	_score_timer += delta
	if _score_timer >= SCORE_INTERVAL:
		_score_timer -= SCORE_INTERVAL
		for z in zones:
			if z.owner_team >= 0:
				m.team_scores[z.owner_team] += 1


func _on_owner_changed(z: CaptureZone, before: int) -> void:
	if z.owner_team >= 0:
		for a in m.actors:
			if not a.is_out and a.team == z.owner_team and z.contains(a.global_position):
				a.score += 5
				a.captures += 1
		m.announce(tr("%s CAPTURED ZONE %s") % [Game.TEAM_SHORT[z.owner_team], z.zone_id], Game.team_color(z.owner_team))
		m.voice_event({z.owner_team: "zone_captured", 1 - z.owner_team: "zone_lost"})
		Effects.ring(m, z.global_position + Vector3(0, 0.2, 0), Game.team_color(z.owner_team), z.radius * 1.4, 0.8)
		Audio.play("capture" if z.owner_team == m.player.team else "zone_lost", -2.0)
	elif before >= 0:
		m.announce(tr("ZONE %s NEUTRALIZED") % z.zone_id, Color(0.9, 0.9, 0.9))


func net_state() -> Dictionary:
	var z := []
	for zone in zones:
		z.append([zone.capture, zone.owner_team, zone.contested])
	return {"z": z}


func apply_net_state(d: Dictionary) -> void:
	var z: Array = d.get("z", [])
	for i in mini(z.size(), zones.size()):
		var before := zones[i].owner_team
		zones[i].capture = float(z[i][0])
		zones[i].owner_team = int(z[i][1])
		zones[i].contested = bool(z[i][2])
		zones[i].update_visual()
		if before != zones[i].owner_team and zones[i].owner_team >= 0:
			Audio.play("capture" if zones[i].owner_team == m.player.team else "zone_lost", -2.0)


func on_tag(tagger: Actor, target: Actor) -> void:
	if tagger.team != target.team:
		tagger.score += 2


func check_end() -> bool:
	for t in 2:
		if m.team_scores[t] >= target_score:
			m.winner_team = t
			return true
	return false


func get_bot_goal(bot) -> Dictionary:
	if zones.is_empty():
		return {}
	var keep: bool = bot.assigned_key != "" and bot.get_meta("assign_until", 0.0) > bot._now
	var current: CaptureZone = null
	for z in zones:
		if "zone_" + z.zone_id == bot.assigned_key:
			current = z
	# Re-evaluate when the assignment expired or the zone is now safely ours.
	if current and keep and not (current.owner_team == bot.team and current.capture * (1 if bot.team == 0 else -1) > 0.99 and _teammates_on(current, bot) > 0):
		return _goal_for(current)
	var best: CaptureZone = null
	var best_score := -INF
	for z in zones:
		var s := 0.0
		var ours: bool = z.owner_team == bot.team
		if not ours:
			s += 3.0
			if z.owner_team >= 0:
				s += 1.0
		if z.contested:
			s += 1.5
		s -= bot.global_position.distance_to(z.global_position) / 30.0
		if bot.P.coord:
			var assigned := _assigned_count(z, bot)
			s -= assigned * (1.6 if ours else 0.7)
			if ours and assigned == 0:
				s += 1.2  # keep one defender
		else:
			s += randf_range(-1.0, 1.0)
		if s > best_score:
			best_score = s
			best = z
	bot.assigned_key = "zone_" + best.zone_id
	bot.set_meta("assign_until", bot._now + randf_range(6.0, 10.0))
	return _goal_for(best)


func _goal_for(z: CaptureZone) -> Dictionary:
	return {"pos": z.global_position, "radius": z.radius, "hold": true, "key": "zone_" + z.zone_id}


func _assigned_count(z: CaptureZone, except) -> int:
	var n := 0
	for a in m.actors:
		if a != except and a is BotActor and a.team == except.team and a.assigned_key == "zone_" + z.zone_id:
			n += 1
	return n


func _teammates_on(z: CaptureZone, bot) -> int:
	var n := 0
	for a in m.actors:
		if a != bot and a.team == bot.team and not a.is_out and z.contains(a.global_position):
			n += 1
	return n


func player_hint() -> String:
	for z in zones:
		if z.contains(m.player.global_position):
			if z.contested:
				return tr("Zone %s is contested — tag the opponents!") % z.zone_id
			if z.owner_team != m.player.team:
				return tr("Capturing zone %s…") % z.zone_id
			return tr("Holding zone %s") % z.zone_id
	return tr("Capture and hold zones A, B and C")


func hud_items() -> Array:
	var out: Array = []
	for z in zones:
		var c := Color(0.85, 0.87, 0.9)
		if z.owner_team >= 0:
			c = Game.team_color(z.owner_team)
		out.append({"text": z.zone_id, "color": c, "progress": absf(z.capture), "fill": z.team_color(), "contested": z.contested})
	return out
