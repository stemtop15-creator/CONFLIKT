extends Node3D
## Match manager (root of scenes/main/game.tscn).
## Loads the selected map, creates the game mode, spawns the player and bots,
## runs countdown → playing → ended, handles tags, and shows the results.

signal tag_event(tagger: Actor, target: Actor)
signal match_ended

const TRAINING_SCRIPT := preload("res://scripts/gameplay/modes/training_mode.gd")
const TRAINING_MAP := 3
const MODE_SCRIPTS := [
	preload("res://scripts/gameplay/modes/team_score_mode.gd"),
	preload("res://scripts/gameplay/modes/capture_point_mode.gd"),
	preload("res://scripts/gameplay/modes/objective_race_mode.gd"),
	preload("res://scripts/gameplay/modes/free_for_all_mode.gd"),
]
const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const PAUSE_SCRIPT := preload("res://scripts/ui/pause_menu.gd")
const RESULTS_SCRIPT := preload("res://scripts/ui/results_screen.gd")

var actors: Array = []
var player: PlayerActor
var map: MapBase
var mode: GameModeBase
var hud: CanvasLayer
var pause_menu: CanvasLayer
var results: CanvasLayer

var team_scores := [0, 0]
var state := "loading"   # loading, countdown, playing, ended
var countdown := 3.5
var time_left := 300.0
var elapsed := 0.0
var winner_team := -1
var winner_actor: Actor = null
var player_result := ""
var pickups: Array = []
## Filled at the end: {gained, old_level, new_level, unlocked, xp_before}
var xp_result: Dictionary = {}
var _last_beep := 4


func _ready() -> void:
	Audio.play_music("game")
	var packed: PackedScene = load(map_data().scene)
	map = packed.instantiate()
	add_child(map)
	mode = TRAINING_SCRIPT.new() if Game.training else MODE_SCRIPTS[Game.mode].new()
	mode.name = "Mode"
	add_child(mode)
	mode.setup(self)
	time_left = Game.duration_override if Game.duration_override > 0.0 else mode.duration
	_spawn_actors()
	mode.on_match_start()
	_spawn_pickups()
	hud = HUD_SCRIPT.new()
	add_child(hud)
	hud.setup(self)
	pause_menu = PAUSE_SCRIPT.new()
	add_child(pause_menu)
	pause_menu.setup(self)
	results = RESULTS_SCRIPT.new()
	add_child(results)
	for a in actors:
		a.set_frozen(true)
	if not Settings.is_headless():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	state = "countdown"


## Map of this match (TRAINING always uses BASE).
func map_data() -> Dictionary:
	return Game.MAPS[TRAINING_MAP] if Game.training else Game.get_map()


func is_ffa() -> bool:
	return mode != null and mode.is_ffa()


# ================================================================= spawning
func _spawn_actors() -> void:
	var ts := clampi(Game.team_size, 2, 10)
	var ffa := is_ffa()
	var names: Array = Game.BOT_NAMES.duplicate()
	names.shuffle()
	var show_names: bool = Settings.get_v("gameplay", "show_names")
	var used: Dictionary = {}

	player = PlayerActor.new()
	player.name = "Player"
	var pteam := 0 if ffa else Game.player_team
	var pcolor: Color = Game.FFA_COLORS[0] if ffa else Game.TEAM_COLORS[pteam]
	player.setup_player(self, pteam, pcolor, Game.character)
	player.model.set_trim(Game.active_trim_id())
	add_child(player)
	actors.append(player)

	var bot_specs: Array = []
	if Game.training:
		pass  # only the player; the training mode adds its targets
	elif ffa:
		for i in ts * 2 - 1:
			bot_specs.append({"team": i + 1, "color": Game.FFA_COLORS[(i + 1) % Game.FFA_COLORS.size()]})
	else:
		for t in 2:
			var n := ts - (1 if t == pteam else 0)
			for i in n:
				bot_specs.append({"team": t, "color": Game.TEAM_COLORS[t]})
	var i := 0
	for spec in bot_specs:
		var bot := BotActor.new()
		bot.name = "Bot_%d" % i
		bot.setup_bot(self, spec.team, spec.color, randi() % 4, names[i % names.size()], Game.difficulty)
		if show_names:
			bot.add_name_label()
		add_child(bot)
		actors.append(bot)
		i += 1

	# Initial positions: distinct spawn points.
	var team_index := [0, 0]
	var ffa_points: Array = map.all_spawn_points().duplicate()
	ffa_points.shuffle()
	var k := 0
	for a in actors:
		var p: Vector3
		if ffa:
			p = ffa_points[k % ffa_points.size()]
			k += 1
		else:
			var pts: Array = map.get_spawn_points(a.team)
			p = pts[team_index[a.team] % pts.size()]
			team_index[a.team] += 1
		a.global_position = p + Vector3(0, 0.1, 0)
		a.look_yaw = get_spawn_yaw(a)
		a.model.rotation.y = a.look_yaw
	player.set_view_yaw(player.look_yaw)
	# Ambient particles (dust, sand, leaves, embers) that follow the camera.
	var amb := Effects.ambient(map.ambient_kind)
	if int(Settings.data.graphics.quality) == 0:
		amb.amount = int(amb.amount * 0.4)
	player.pivot.add_child(amb)
	amb.emitting = true


func get_spawn_point(actor: Actor) -> Vector3:
	var pts: Array = map.all_spawn_points() if is_ffa() else map.get_spawn_points(actor.team)
	if pts.is_empty():
		return Vector3(0, 1, 0)
	var best: Vector3 = pts[0]
	var best_score := -INF
	for n in mini(8, pts.size()):
		var p: Vector3 = pts[randi() % pts.size()]
		var nearest := INF
		for a in actors:
			if a == actor or a.is_out:
				continue
			var d := p.distance_to(a.global_position)
			if is_ffa() or a.team != actor.team:
				nearest = minf(nearest, d)
			elif d < 1.5:
				nearest = minf(nearest, 2.0)  # avoid spawning inside a teammate
		if nearest > best_score:
			best_score = nearest
			best = p
	return best + Vector3(0, 0.1, 0)


func get_spawn_yaw(actor: Actor) -> float:
	if is_ffa():
		var p := actor.global_position
		if Vector2(p.x, p.z).length() < 0.5:
			return 0.0
		return atan2(p.x, p.z)  # face the map centre
	return map.spawn_yaw[clampi(actor.team, 0, 1)]


# ================================================================= loop
func _physics_process(delta: float) -> void:
	match state:
		"countdown":
			countdown -= delta
			var whole := int(ceil(countdown))
			if whole < _last_beep and whole >= 1 and whole <= 3:
				_last_beep = whole
				Audio.play("beep")
				hud.big_message(str(whole), Color.WHITE, 0.9)
			if countdown <= 0.0:
				state = "playing"
				for a in actors:
					a.set_frozen(false)
				Audio.play("go")
				hud.big_message("GO!", UIKit.ACCENT, 1.0)
		"playing":
			elapsed += delta
			time_left -= delta
			mode.tick(delta)
			for pk in pickups:
				var who: Actor = pk.tick(delta, actors)
				if who:
					_on_pickup(who, pk)
			if mode.check_end():
				_end_match()
			elif time_left <= 0.0:
				time_left = 0.0
				mode.resolve_timeout()
				_end_match()


# ================================================================= tags
func register_tag(tagger: Actor, target: Actor) -> void:
	if state != "playing":
		return
	if not target.can_be_tagged() or not tagger.is_enemy(target):
		return  # protection against double scoring
	target.on_tagged(tagger)
	tagger.tags += 1
	mode.on_tag(tagger, target)
	tag_event.emit(tagger, target)
	hud.add_feed(tagger, target)
	Audio.play_at("tag", target.get_chest_position(), -2.0)
	if tagger == player:
		Audio.play("tag")
		hud.on_player_tagged_someone(target)
	if target == player:
		Audio.play("tagged")
		hud.on_player_was_tagged(tagger)
	# Nearby allies of the victim react to the attacker.
	if not is_ffa():
		for a in actors:
			if a is BotActor and a.team == target.team and not a.is_out:
				if a.global_position.distance_to(tagger.global_position) < 22.0:
					a.alert(tagger)
	elif target is BotActor:
		target.alert(tagger)


## A weapon hit. Drains energy; at zero the target is tagged out.
func apply_damage(attacker: Actor, target: Actor, amount: float, at: Vector3) -> bool:
	if state != "playing" or attacker == null or target == null:
		return false
	if not attacker.is_enemy(target):
		return false  # no friendly fire
	if not target.can_be_tagged():
		if target.shield_time > 0.0 and attacker == player:
			hud.on_player_hit(target, false)
		return false
	var to_energy := amount
	if target.armor > 0.0:
		var absorbed := minf(target.armor, amount)
		target.armor -= absorbed
		to_energy -= absorbed
	target.hp -= to_energy
	target.regen_delay = Weapons.REGEN_DELAY
	# Knockback: hits shove the target away from the attacker.
	var push := target.global_position - attacker.global_position
	push.y = 0.0
	if push.length() > 0.01:
		target.velocity += push.normalized() * amount * 0.09 + Vector3(0, amount * 0.02, 0)
	target.on_damaged(attacker, amount)
	if attacker == player:
		Audio.play("hit", -4.0)
		hud.on_player_hit(target, target.hp <= 0.0)
	if target == player:
		Audio.play("hurt", -3.0)
		player.add_shake(0.12 + amount * 0.004)
		hud.on_player_damaged(attacker)
	if target.hp <= 0.0:
		register_tag(attacker, target)
	return true


func on_player_tag_attempt(_hit: bool) -> void:
	if hud:
		hud.on_player_missed()


func announce(text: String, color := Color.WHITE) -> void:
	if hud:
		hud.announce(text, color)


# ================================================================= helpers for bots
func count_chasers(target: Actor, me: Actor) -> int:
	var n := 0
	for a in actors:
		if a != me and a is BotActor and not a.is_out and a.state == BotActor.State.CHASE and a.target_actor == target:
			if is_ffa() or a.team == me.team:
				n += 1
	return n


func find_hunt_target(bot) -> Actor:
	var enemies: Array = []
	for a in actors:
		if bot.is_enemy(a) and not a.is_out:
			enemies.append(a)
	if enemies.is_empty():
		return null
	if bot.difficulty == 0:
		return enemies[randi() % enemies.size()]
	var best: Actor = null
	var best_d := INF
	for e in enemies:
		var d: float = bot.global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


# ================================================================= bonuses
## Places SPEED / ARMOR / ENERGY bonuses on reachable roam points of the map.
func _spawn_pickups() -> void:
	if not mode.uses_pickups():
		return
	var pts: Array = map.roam_points.duplicate()
	var types := ["energy", "speed", "armor"]
	var count := mini(6, pts.size())
	for i in count:
		# Spread them out: take every n-th roam point.
		var p: Vector3 = pts[int(i * pts.size() / float(count))]
		add_pickup(types[i % 3], p)


func add_pickup(type: String, p: Vector3) -> Pickup:
	var pk := Pickup.new()
	add_child(pk)
	pk.global_position = p
	pk.setup(type)
	pickups.append(pk)
	return pk


func _on_pickup(who: Actor, pk: Pickup) -> void:
	if who == player:
		hud.announce("%s!" % Pickup.TYPES[pk.type].name, Pickup.TYPES[pk.type].color)
	mode.on_pickup(who, pk)


## Nearest available bonus for a bot (optionally of one type) within max_dist.
func find_pickup(bot: Actor, want_type: String, max_dist: float) -> Pickup:
	var best: Pickup = null
	var best_d := max_dist
	for pk in pickups:
		if not pk.available or (want_type != "" and pk.type != want_type):
			continue
		var d := bot.global_position.distance_to(pk.global_position)
		if d < best_d:
			best_d = d
			best = pk
	return best


func random_roam_point() -> Vector3:
	if map.roam_points.is_empty():
		return Vector3.ZERO
	return map.roam_points[randi() % map.roam_points.size()]


# ================================================================= ending
func _end_match() -> void:
	if state == "ended":
		return
	state = "ended"
	for a in actors:
		if a.is_out:
			a.respawn()
		a.set_frozen(true)
	var ffa := is_ffa()
	if ffa:
		player_result = "draw" if winner_actor == null else ("win" if winner_actor == player else "loss")
	else:
		player_result = "draw" if winner_team < 0 else ("win" if winner_team == player.team else "loss")
	for a in actors:
		var won: bool = (a == winner_actor) if ffa else (winner_team >= 0 and a.team == winner_team)
		a.model.play_emote("victory" if won else ("defeat" if (ffa or winner_team >= 0) else ""))
	Audio.play("win" if player_result == "win" else "lose")
	var xp_before := int(Stats.data.xp)
	if Game.training:
		xp_result = Stats.add_xp(150 if not Stats.data.training_done else 25)
		Stats.data.training_done = true
		Stats.save_stats()
	else:
		Stats.record_match({
			"mode_id": mode.mode_id, "map_id": map_data().id, "result": player_result,
			"score": player.score, "tags": player.tags, "duration": elapsed,
		})
		xp_result = Stats.add_xp(match_xp())
	xp_result["xp_before"] = xp_before
	hud.show_end_banner()
	match_ended.emit()
	# Switch to a third-person view so the player sees their own emote.
	if player.cam_mode == 0:
		player.set_camera_mode(1)
	player.input_enabled = false
	await get_tree().create_timer(2.6).timeout
	if not is_inside_tree():
		return
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	results.show_results(self)


## XP for this match: participation + performance + result, scaled by difficulty.
func match_xp() -> int:
	var xp := 50 + player.score * 10 + player.tags * 5
	match player_result:
		"win": xp += 200
		"draw": xp += 100
	xp = int(xp * [0.75, 1.0, 1.5][clampi(Game.difficulty, 0, 2)])
	return xp


func winner_text() -> String:
	if Game.training:
		return "TRAINING COMPLETE"
	if is_ffa():
		if winner_actor == null:
			return "NO WINNER — TOP SCORES ARE TIED"
		return "YOU WIN!" if winner_actor == player else "%s WINS" % winner_actor.display_name.to_upper()
	if winner_team < 0:
		return "NO WINNER — SCORES ARE TIED"
	return "%s WINS" % Game.TEAM_NAMES[winner_team]


func sorted_actors() -> Array:
	var list := actors.duplicate()
	list.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.tags > b.tags))
	return list


func restart() -> void:
	Game.start_match()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
