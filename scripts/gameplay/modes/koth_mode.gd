extends GameModeBase
## MODE 6 — KING OF THE HILL
## One zone (the hill). A team scores 1 point per second while only its
## players stand on it. Every 60 s the hill moves to another spot of the map.

const RADIUS := 6.0
const MOVE_EVERY := 60.0

var zones: Array[CaptureZone] = []   # one element: the hill (minimap/HUD reuse it)
var hill: CaptureZone
var points: Array = []
var hill_index := 0
var move_left := MOVE_EVERY
var controller := -1
var _score_timer := 0.0
var _warned := false


func setup(p_match: Node) -> void:
	super.setup(p_match)
	mode_id = "koth"
	title = "KING OF THE HILL"
	target_score = 100
	duration = 360.0


func on_match_start() -> void:
	points = m.map.get_hill_points().duplicate()
	if points.is_empty():
		points = [Vector3.ZERO]
	hill = CaptureZone.new()
	m.add_child(hill)
	hill.setup("H", RADIUS, tr("HILL"))
	zones.append(hill)
	hill_index = 0 if points.size() < 2 else 1 % points.size()
	# Start on the most central point.
	var best := INF
	for i in points.size():
		var d: float = Vector2(points[i].x, points[i].z).length()
		if d < best:
			best = d
			hill_index = i
	_place()


func _place() -> void:
	hill.global_position = points[hill_index]
	hill.owner_team = -1
	hill.capture = 0.0
	hill.contested = false
	hill.update_visual()
	move_left = MOVE_EVERY
	_warned = false


func _move() -> void:
	if points.size() > 1:
		var next := hill_index
		while next == hill_index:
			next = randi() % points.size()
		hill_index = next
	_place()
	controller = -1
	Effects.ring(m, hill.global_position + Vector3(0, 0.2, 0), UIKit.ACCENT, RADIUS * 1.6, 0.9)
	m.announce(tr("THE HILL HAS MOVED!"), UIKit.ACCENT)
	m.voice_event({-1: "hill_moved"})
	Audio.play("objective", -2.0)


func tick(delta: float) -> void:
	move_left -= delta
	if move_left <= 10.0 and not _warned:
		_warned = true
		m.announce(tr("THE HILL MOVES IN 10 SECONDS"), Color(0.9, 0.9, 0.95))
	if move_left <= 0.0:
		_move()
		return
	var counts := alive_in(hill)
	var blue: int = counts[0]
	var red: int = counts[1]
	hill.contested = blue > 0 and red > 0
	var now := -1
	if not hill.contested:
		now = 0 if blue > 0 else (1 if red > 0 else -1)
	if now != controller:
		controller = now
		if now >= 0:
			m.voice_event({now: "hill_ours"})
			Audio.play("capture" if now == m.player.team else "zone_lost", -4.0)
	hill.owner_team = controller
	hill.capture = 0.0 if controller < 0 else (1.0 if controller == 0 else -1.0)
	hill.update_visual()
	_score_timer += delta
	if _score_timer >= 1.0:
		_score_timer -= 1.0
		if controller >= 0:
			m.team_scores[controller] += 1
			for a in m.actors:
				if not a.is_out and a.team == controller and hill.contains(a.global_position):
					a.score += 1
					if randf() < 0.1:
						a.captures += 1


func on_tag(tagger: Actor, target: Actor) -> void:
	if tagger.team != target.team:
		tagger.score += 2 if hill.contains(target.global_position) or hill.contains(tagger.global_position) else 1


func check_end() -> bool:
	for t in 2:
		if m.team_scores[t] >= target_score:
			m.winner_team = t
			return true
	return false


func player_hint() -> String:
	if hill and hill.contains(m.player.global_position):
		if hill.contested:
			return tr("The hill is contested — tag the opponents!")
		return tr("Holding the hill — stay inside!")
	return tr("Go to the hill and hold it (it moves every minute)")


func hud_items() -> Array:
	if hill == null:
		return [{"text": tr("HILL"), "color": Color.WHITE, "progress": 1.0, "fill": Color.WHITE, "contested": false, "width": 220}]
	var c := Color(0.85, 0.87, 0.9) if controller < 0 else Game.team_color(controller)
	return [{"text": "%s  •  %s %d" % [tr("HILL"), tr("MOVES IN"), int(ceil(maxf(0.0, move_left)))], "color": c,
		"progress": move_left / MOVE_EVERY, "fill": c, "contested": hill.contested, "width": 220}]


func get_bot_goal(bot) -> Dictionary:
	if hill == null:
		return {}
	# A few coordinated bots hunt around the hill instead of standing in it.
	if bot.P.coord and (bot.get_instance_id() % 4) == 0 and controller == bot.team:
		return {"pos": hill.global_position, "radius": RADIUS + 6.0, "hold": false, "key": "koth_guard"}
	return {"pos": hill.global_position, "radius": RADIUS - 1.5, "hold": true, "key": "koth_hill_%d" % hill_index}


func net_state() -> Dictionary:
	return {"h": [hill_index, controller, hill.contested if hill else false, move_left]}


func apply_net_state(d: Dictionary) -> void:
	var h: Array = d.get("h", [])
	if h.size() < 4 or hill == null:
		return
	if int(h[0]) != hill_index:
		hill_index = clampi(int(h[0]), 0, points.size() - 1)
		_place()
		Effects.ring(m, hill.global_position + Vector3(0, 0.2, 0), UIKit.ACCENT, RADIUS * 1.6, 0.9)
	controller = int(h[1])
	hill.contested = bool(h[2])
	move_left = float(h[3])
	hill.owner_team = controller
	hill.capture = 0.0 if controller < 0 else (1.0 if controller == 0 else -1.0)
	hill.update_visual()
