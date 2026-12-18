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
	preload("res://scripts/gameplay/modes/ctf_mode.gd"),
	preload("res://scripts/gameplay/modes/koth_mode.gd"),
]
const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const PAUSE_SCRIPT := preload("res://scripts/ui/pause_menu.gd")
const RESULTS_SCRIPT := preload("res://scripts/ui/results_screen.gd")
const NET_SCRIPT := preload("res://scripts/managers/net_match.gd")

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
var respawn_time := 3.0
var achievements_new: Array = []
var daily_new: Array = []
var medals_new: Array = []
var skins_new: Array = []
var _skins_before: Array = []
var _tags_w := [0, 0, 0, 0, 0]
var _best_streak := 0
var _streak := 0
## Current order for the player's bot teammates: {type, pos, until}
var team_order: Dictionary = {}
var _order_marker: Node3D
var _player_pickups := 0
var allowed_weapons: Array = [0, 1, 2, 3, 4]
var _last_beep := 4
# announcer bookkeeping
var _voice_prev_state := ""
var _voice_prev_time := 9999.0
var _voice_leader := -1
var _voice_lead_cd := 0.0
var _multi_count := 0
var _multi_last := -99.0
var _enemy_near_cd := 8.0
## Network component (only in online matches).
var net: Node = null
var recorder: MatchRecorder
var replay: ReplayViewer
var photo: PhotoMode
var _killcam_timer := -1.0
var _killcam_tagger: Actor = null


func _ready() -> void:
	Audio.play_music("game")
	var packed: PackedScene = load(map_data().scene)
	map = packed.instantiate()
	add_child(map)
	if not Game.training:
		map.apply_conditions(int(Game.rule("time_of_day")), int(Game.rule("weather")))
	Audio.play_ambience(String(map.ambience))
	if map.weather == "rain":
		Audio.play_ambience_layer("rain", -4.0)
	elif map.time_of_day == "night":
		Audio.play_ambience_layer("amb_night", -6.0)
	else:
		Audio.play_ambience_layer("")
	mode = TRAINING_SCRIPT.new() if Game.training else MODE_SCRIPTS[Game.mode].new()
	mode.name = "Mode"
	add_child(mode)
	mode.setup(self)
	_apply_rules()
	time_left = Game.duration_override if Game.duration_override > 0.0 else mode.duration
	if Net.is_online:
		seed(int(Net.match_config.get("seed", 0)))
		net = NET_SCRIPT.new()
		net.name = "NetMatch"
		add_child(net)
	if is_client():
		# Clients wait for the host's participant list (see client_spawn).
		mode.on_match_start()
		_spawn_pickups()
		state = "loading"
		net.setup(self)
		return
	_spawn_actors()
	_prebuild_weapons()
	mode.on_match_start()
	_spawn_pickups()
	if net:
		net.setup(self)
		net.register_actors()
	_finish_setup()
	state = "waiting" if net else "countdown"
	_warmup.call_deferred()


## Every weapon model of both teams is built during loading (see WeaponModels).
func _prebuild_weapons() -> void:
	var t := Time.get_ticks_msec()
	var seen := {}
	for a in actors:
		var key := "%s|%s" % [a.model.team_color.to_html(), a.model.weapon_skin]
		if not seen.has(key):
			seen[key] = true
			WeaponModels.prebuild([a.model.team_color], [a.model.weapon_skin])
	print("Weapons prebuilt for %d colour/skin sets in %d ms" % [seen.size(), Time.get_ticks_msec() - t])


## GPU warm-up: while the loading screen is still black, every effect and every
## weapon model is drawn once right in front of the camera so the graphics
## driver compiles their shaders now, not in the middle of the first fight.
func _warmup() -> void:
	if Settings.is_headless():
		return
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var fwd := -cam.global_transform.basis.z
	var at := cam.global_position + fwd * 3.0
	var col := Color(0.4, 0.75, 1.0)
	var holder := Node3D.new()
	add_child(holder)
	Effects.flash(holder, at, col)
	Effects.burst(holder, at, col, 6, 2.0)
	Effects.beam(holder, at - fwd, at + fwd, col)
	Effects.impact_mark(holder, at, -fwd, col)
	Effects.lightning(holder, [at, at + cam.global_transform.basis.x], col, 0.3)
	Effects.ring(holder, at, col, 0.5, 0.3)
	Effects.miss_pulse(holder, at, fwd, col)
	Effects.debris(holder, at, col, Vector3.ZERO, 3)
	for grenade in [false, true]:
		var pr := Projectile.new()
		pr.visual_only = true
		holder.add_child(pr)
		pr.setup(player, at, fwd, 0.5, 1.0, 0.0, col)
		if grenade:
			pr.make_grenade(0.0, 1.0, 5.0)
	for i in Weapons.DEFS.size():
		var w := Weapons.build_mesh(i, Game.team_color(player.team) if player else col, Game.active_skin_id())
		holder.add_child(w)
		w.global_position = at + cam.global_transform.basis.x * (i - 2) * 0.4
	for k in 4:
		await get_tree().process_frame
	holder.queue_free()


func is_client() -> bool:
	return Net.is_online and not Net.is_host


func _finish_setup() -> void:
	hud = HUD_SCRIPT.new()
	add_child(hud)
	hud.setup(self)
	pause_menu = PAUSE_SCRIPT.new()
	add_child(pause_menu)
	pause_menu.setup(self)
	results = RESULTS_SCRIPT.new()
	add_child(results)
	for si in Rewards.SKINS.size():
		if Rewards.is_unlocked(si):
			_skins_before.append(Rewards.SKINS[si].id)
	recorder = MatchRecorder.new()
	add_child(recorder)
	recorder.setup(self)
	for a in actors:
		a.set_frozen(true)
	if not Settings.is_headless():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Ambient particles (dust, sand, leaves, embers, rain) that follow the camera.
	var amb := Effects.ambient(map.ambient_kind)
	if int(Settings.data.graphics.quality) == 0:
		amb.amount = int(amb.amount * 0.4)
	player.pivot.add_child(amb)
	amb.emitting = true


## CLIENT: build the participants announced by the host.
func client_spawn(specs: Array, mine: int) -> void:
	var show_names: bool = Settings.get_v("gameplay", "show_names")
	for sp in specs:
		var a: Actor
		if int(sp.idx) == mine:
			player = PlayerActor.new()
			player.name = "Player"
			player.net_client = true
			player.setup_player(self, int(sp.team), sp.color, int(sp.variant))
			player.display_name = "YOU"
			a = player
		else:
			a = Actor.new()
			a.name = "Net_%d" % int(sp.idx)
			a.setup_actor(self, int(sp.team), sp.color, int(sp.variant), String(sp.name))
			if show_names:
				a.add_name_label()
		a.model.set_trim(String(sp.get("trim", "standard")))
		a.model.weapon_skin = String(sp.get("wskin", "standard"))
		if typeof(sp.get("look")) == TYPE_DICTIONARY:
			a.model.apply_look(sp.look)
		add_child(a)
		actors.append(a)
		a.global_position = map.get_spawn_points(clampi(int(sp.team), 0, 1))[0]
	if player == null:
		push_error("Net: no local player in the spawn list")
		return
	player.set_view_yaw(get_spawn_yaw(player))
	_finish_setup()
	state = "countdown"


## Map of this match (TRAINING always uses BASE).
func map_data() -> Dictionary:
	return Game.MAPS[TRAINING_MAP] if Game.training else Game.get_map()


## Custom rules chosen in the menu (time, score target, weapons, respawn).
func _apply_rules() -> void:
	if Game.training:
		return
	var minutes: int = Game.RULE_TIME[clampi(int(Game.rule("time")), 0, Game.RULE_TIME.size() - 1)]
	if minutes > 0:
		mode.duration = minutes * 60.0
	var mult: float = Game.RULE_TARGET[clampi(int(Game.rule("target")), 0, Game.RULE_TARGET.size() - 1)]
	mode.target_score = maxi(1, int(round(mode.target_score * mult)))
	if mode.has_method("scale_objectives"):
		mode.scale_objectives(mult)
	var w := int(Game.rule("weapons"))
	allowed_weapons = range(Weapons.DEFS.size()) if w <= 0 else [clampi(w - 1, 0, Weapons.DEFS.size() - 1)]
	respawn_time = Game.RULE_RESPAWN[clampi(int(Game.rule("respawn")), 0, 2)]


func weapon_allowed(i: int) -> bool:
	return i in allowed_weapons


func pickups_enabled() -> bool:
	return mode.uses_pickups() and (Game.training or bool(Game.rule("pickups")))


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
	var pcolor: Color = Game.FFA_COLORS[0] if ffa else Game.team_color(pteam)
	player.setup_player(self, pteam, pcolor, Game.character)
	player.model.set_trim(Game.active_trim_id())
	player.model.weapon_skin = Game.active_skin_id()
	player.model.apply_look(Game.look)
	player._view_weapon = -1
	player._refresh_viewmodel()
	add_child(player)
	actors.append(player)
	# Online: one RemoteActor per connected client.
	var humans := [0, 0]
	humans[clampi(pteam, 0, 1)] += 1
	var human_count := 1
	if Net.is_online:
		var ci := 1
		for id in Net.players.keys():
			if int(id) == 1:
				continue
			var info: Dictionary = Net.players[id]
			var t := ci if ffa else clampi(int(info.team), 0, 1)
			var ra := RemoteActor.new()
			ra.name = "Remote_%d" % int(id)
			ra.peer_id = int(id)
			ra.setup_actor(self, t, Game.FFA_COLORS[ci % Game.FFA_COLORS.size()] if ffa else Game.team_color(t), int(info.get("character", 0)), String(info.name))
			ra.model.set_trim(Game.TRIMS[clampi(int(info.get("trim", 0)), 0, Game.TRIMS.size() - 1)].id)
			ra.model.weapon_skin = String(info.get("wskin", "standard"))
			if typeof(info.get("look")) == TYPE_DICTIONARY:
				ra.model.apply_look(info.look)
			if show_names:
				ra.add_name_label()
			add_child(ra)
			actors.append(ra)
			if not ffa:
				humans[t] += 1
			human_count += 1
			ci += 1

	var bot_specs: Array = []
	if Game.training:
		pass  # only the player; the training mode adds its targets
	elif ffa:
		for i in maxi(0, ts * 2 - human_count):
			var fi := i + human_count
			bot_specs.append({"team": fi, "color": Game.FFA_COLORS[fi % Game.FFA_COLORS.size()]})
	else:
		for t in 2:
			var n: int = maxi(0, ts - humans[t])
			for i in n:
				bot_specs.append({"team": t, "color": Game.team_color(t)})
	var i := 0
	for spec in bot_specs:
		var bot := BotActor.new()
		bot.name = "Bot_%d" % i
		bot.setup_bot(self, spec.team, spec.color, randi() % 4, names[i % names.size()], Game.difficulty)
		bot.model.weapon_skin = Rewards.SKINS[randi() % Rewards.SKINS.size()].id
		bot.model.apply_look(CharacterModel.random_look())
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
	if is_client():
		return  # clients mirror the host (net_match.gd)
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
	if net:
		net.broadcast_tag(tagger, target)
	tag_effects(tagger, target)
	# Nearby allies of the victim react to the attacker.
	if not is_ffa():
		for a in actors:
			if a is BotActor and a.team == target.team and not a.is_out:
				if a.global_position.distance_to(tagger.global_position) < 22.0:
					a.alert(tagger)
	elif target is BotActor:
		target.alert(tagger)


## Feed, sounds, HUD messages and achievements for a tag-out (host and clients).
func tag_effects(tagger: Actor, target: Actor) -> void:
	tag_event.emit(tagger, target)
	if recorder:
		recorder.add_tag(tagger, target)
	hud.add_feed(tagger, target)
	Audio.play_at("tag", target.get_chest_position(), -2.0)
	if tagger == player:
		Audio.play("tag")
		hud.on_player_tagged_someone(target)
		_streak += 1
		_best_streak = maxi(_best_streak, _streak)
		_tags_w[clampi(player.weapon_index, 0, 4)] += 1
		var now := Time.get_ticks_msec() / 1000.0
		if not Game.training:
			_daily(DailyChallenges.add("tags"))
			_daily(DailyChallenges.add("tags_w%d" % player.weapon_index))
			if _streak == 3:
				_daily(DailyChallenges.add("streak3"))
		_multi_count = _multi_count + 1 if now - _multi_last < 4.0 else 1
		_multi_last = now
		if _multi_count == 2:
			Audio.voice("double_tag")
		elif _multi_count >= 3:
			Audio.voice("triple_tag")
		if not Game.training:
			_achieve("first_tag")
			if _streak >= 5:
				_achieve("streak5")
			if player.weapon_index == 2 and player.global_position.distance_to(target.global_position) >= 40.0:
				_achieve("sharpshooter")
	if target == player:
		Audio.play("tagged")
		Audio.voice("tagged")
		_schedule_killcam(tagger)
		hud.on_player_was_tagged(tagger)
		_streak = 0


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
	if target.model:
		target.model.flinch(minf(1.0, amount / 30.0))
	if net:
		net.feedback(attacker, "hit")
		net.feedback(target, "hurt")
	if attacker == player:
		Audio.play("hit", -4.0)
		hud.on_player_hit(target, target.hp <= 0.0)
	if target == player:
		Audio.play("hurt", -3.0)
		player.add_shake(0.12 + amount * 0.004)
		player.rumble(0.5, 0.7, 0.18)
		hud.on_player_damaged(attacker)
	if target.hp <= 0.0:
		register_tag(attacker, target)
	return true


func on_player_tag_attempt(_hit: bool) -> void:
	if hud:
		hud.on_player_missed()


func _award_medals() -> void:
	var best := true
	for a in actors:
		if a != player and a.score > player.score:
			best = false
	medals_new = Rewards.evaluate({
		"is_best": best, "score": player.score, "tags_w": _tags_w, "streak": _best_streak, "captures": player.captures,
		"times_tagged": player.times_tagged, "duration": elapsed, "pickups": _player_pickups})
	var bonus := 0
	for id in medals_new:
		var md := Rewards.medal(id)
		bonus += int(md.xp)
		Stats.data.medals[id] = int(Stats.data.medals.get(id, 0)) + 1
	Stats.data["medals_total"] = int(Stats.data.get("medals_total", 0)) + medals_new.size()
	if bonus > 0:
		var xr := Stats.add_xp(bonus)
		xp_result["gained"] = int(xp_result.get("gained", 0)) + bonus
		xp_result["new_level"] = xr.new_level
		(xp_result.get("unlocked", []) as Array).append_array(xr.unlocked)
	Stats.save_stats()
	for si in Rewards.SKINS.size():
		if Rewards.is_unlocked(si) and not Rewards.SKINS[si].id in _skins_before:
			skins_new.append(Rewards.SKINS[si].name)


func _daily(done: Array) -> void:
	for d in done:
		daily_new.append(d)
		if hud:
			hud.achievement("%s  +%d XP" % [DailyChallenges.text(d.id), int(d.xp)], tr("DAILY CHALLENGE COMPLETE"), Color(0.4, 1.0, 0.6))
		Audio.voice("challenge_done")


# ================================================================= killcam / replay / photo
func _schedule_killcam(tagger: Actor) -> void:
	if Game.training or not bool(Settings.data.gameplay.get("killcam", true)) or recorder == null:
		return
	if respawn_time < 2.4 or tagger == null:
		return
	_killcam_tagger = tagger
	_killcam_timer = 0.6


func _update_killcam(delta: float) -> void:
	if _killcam_timer < 0.0:
		return
	_killcam_timer -= delta
	if _killcam_timer > 0.0:
		return
	_killcam_timer = -1.0
	if state != "playing" or not player.is_out or replay or photo or not is_instance_valid(_killcam_tagger):
		return
	var window := player.respawn_left - 0.25
	if window < 1.2:
		return
	var clip := 2.8
	var end_t := recorder.t - 0.5
	start_replay("killcam", end_t - clip, end_t + 0.3, recorder.index_of(_killcam_tagger), recorder.index_of(player), maxf(1.0, (clip + 0.3) / window))


func start_replay(kind: String, from_t: float, to_t: float, focus := 0, victim := -1, spd := 1.0) -> ReplayViewer:
	if replay:
		replay.stop()
	replay = ReplayViewer.new()
	add_child(replay)
	replay.finished.connect(func() -> void: replay = null)
	replay.start(self, recorder, kind, from_t, to_t, focus, victim, spd)
	return replay


## Full replay from the results screen.
func watch_replay() -> void:
	if recorder == null or recorder.times.size() < 2:
		return
	if results:
		results.visible = false
	var r := start_replay("full", recorder.start_time(), recorder.end_time(), recorder.index_of(player), -1, 1.0)
	r.finished.connect(func() -> void:
		if results and is_instance_valid(results):
			results.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)


func open_photo_mode() -> void:
	if photo:
		return
	if pause_menu.is_open():
		pause_menu.close()
	if replay:
		replay.stop()
	photo = PhotoMode.new()
	add_child(photo)
	player.input_enabled = false
	photo.closed.connect(func() -> void:
		photo = null
		if state != "ended":
			player.input_enabled = true
		if not Settings.is_headless():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	photo.open(self)


## Announcer line that depends on the listener's team: {team: id, -1: id for everyone}.
func voice_event(ids: Dictionary) -> void:
	play_team_voice(ids)
	if net and Net.is_host:
		net.broadcast_voice(ids)


func play_team_voice(ids: Dictionary) -> void:
	if player == null or Game.training:
		return
	var id: String = ids.get(player.team, ids.get(-1, ""))
	if id != "":
		Audio.voice(id)


## Announcer lines driven by the match state; runs on the host and on clients.
func _process(delta: float) -> void:
	if player and replay and replay.mode == "killcam" and not player.is_out:
		replay.stop()
	if player:
		_update_killcam(delta)
		Audio.set_player_state(player.is_out and state == "playing", player.hp / Weapons.MAX_HP if state == "playing" else 1.0)
	if player == null or Game.training:
		_voice_prev_state = state
		return
	if state == "playing" and _voice_prev_state == "countdown":
		Audio.voice("fight", true)
	if state == "ended" and _voice_prev_state != "ended" and _voice_prev_state != "":
		var res := player_result
		if res == "":
			if is_ffa():
				res = "draw" if winner_actor == null else ("win" if winner_actor == player else "loss")
			else:
				res = "draw" if winner_team < 0 else ("win" if winner_team == player.team else "loss")
		Audio.voice({"win": "victory", "loss": "defeat"}.get(res, "draw"), true)
	_voice_prev_state = state
	if state != "playing":
		return
	if _voice_prev_time > 60.0 and time_left <= 60.0 and mode.duration > 90.0:
		Audio.voice("one_minute")
		Audio.play_music("tension")
	elif _voice_prev_time > 10.0 and time_left <= 10.0:
		Audio.voice("ten_seconds")
	_voice_prev_time = time_left
	# Lead changes (team modes)
	_voice_lead_cd -= delta
	if not is_ffa() and elapsed > 15.0:
		var leader := -1
		if team_scores[0] > team_scores[1]:
			leader = 0
		elif team_scores[1] > team_scores[0]:
			leader = 1
		if leader >= 0 and leader != _voice_leader:
			if _voice_leader >= 0 and _voice_lead_cd <= 0.0:
				Audio.voice("lead_taken" if leader == player.team else "lead_lost")
				_voice_lead_cd = 20.0
			_voice_leader = leader
		elif _voice_leader < 0:
			_voice_leader = leader
	# Enemy close by and visible
	_enemy_near_cd -= delta
	if _enemy_near_cd <= 0.0 and not player.is_out:
		_enemy_near_cd = 0.5
		var fwd := -player.global_transform.basis.z
		for a in actors:
			if a == player or a.is_out or not player.is_enemy(a):
				continue
			var d: Vector3 = a.global_position - player.global_position
			if d.length() < 9.0 and fwd.dot(d.normalized()) < -0.2:
				Audio.voice("enemy_near")
				_enemy_near_cd = 30.0
				break


func announce(text: String, color := Color.WHITE) -> void:
	if hud:
		hud.announce(text, color)
	if net and Net.is_host:
		net.broadcast_announce(text, color)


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
	if not pickups_enabled():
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


# ================================================================= team orders
const ORDER_TIME := 45.0

## Orders for bot teammates. Giving the same order again cancels it.
func give_order(type: String) -> void:
	if state != "playing":
		return
	if is_ffa():
		hud.announce(tr("No teammates in Free for All"), Color(1, 0.8, 0.4))
		return
	if not team_order.is_empty() and team_order.type == type:
		team_order = {}
		_update_order_marker()
		hud.announce(tr("ORDER CANCELLED — bots act on their own"), Color(0.85, 0.85, 0.9))
		return
	var pos := player.global_position
	if type == "attack":
		pos = player.aim_point()
	pos = BotActor.ground_point(get_world_3d().navigation_map, pos)
	team_order = {"type": type, "pos": pos, "until": elapsed + ORDER_TIME}
	_update_order_marker()
	var names := {"attack": "ATTACK THE MARKED POINT", "defend": "DEFEND MY POSITION", "follow": "FOLLOW ME"}
	hud.announce(tr("ORDER: ") + tr(names[type]), UIKit.ACCENT)
	Audio.voice("order_" + type, true)
	Audio.play("beep", -4.0)
	for a in actors:
		if a is BotActor and a.team == player.team:
			a._think_timer = minf(a._think_timer, 0.2)


## Goal for a bot that follows the current team order ({} = no order).
func order_goal(bot) -> Dictionary:
	if team_order.is_empty() or bot.team != player.team or is_ffa():
		return {}
	if elapsed > float(team_order.until):
		team_order = {}
		_update_order_marker()
		return {}
	match String(team_order.type):
		"follow":
			var i := int(bot.get_instance_id() % 6)
			var off := Vector3(cos(i * 1.05), 0, sin(i * 1.05)) * 2.6
			return {"pos": player.global_position + off, "radius": 2.0, "hold": true, "key": "order"}
		"defend":
			return {"pos": team_order.pos, "radius": 5.0, "hold": true, "key": "order"}
	return {"pos": team_order.pos, "radius": 6.0, "hold": true, "key": "order"}


func _update_order_marker() -> void:
	if _order_marker:
		_order_marker.queue_free()
		_order_marker = null
	if team_order.is_empty() or team_order.type == "follow":
		return
	_order_marker = CaptureZone.new()
	add_child(_order_marker)
	_order_marker.global_position = team_order.pos
	_order_marker.setup("!", 2.0, "ATTACK" if team_order.type == "attack" else "DEFEND")
	_order_marker.set_color(UIKit.ACCENT)


func _achieve(id: String) -> void:
	if Stats.unlock(id):
		achievements_new.append(id)
		if hud:
			hud.achievement(Game.achievement_name(id))
		Audio.voice("achievement")


func _on_pickup(who: Actor, pk: Pickup) -> void:
	if who == player:
		_player_pickups += 1
	if net:
		net.feedback(who, "pickup:" + pk.type)
	if who == player:
		hud.announce("%s!" % tr(Pickup.TYPES[pk.type].name), Pickup.TYPES[pk.type].color)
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
	if net and Net.is_host:
		net.broadcast_end()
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
	Audio.stop_music(1.5)
	Audio.set_player_state(false, 1.0)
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
		_daily(DailyChallenges.add("matches"))
		if player_result == "win":
			_daily(DailyChallenges.add("wins"))
		_daily(DailyChallenges.add("captures", player.captures))
		_daily(DailyChallenges.add("pickups", _player_pickups))
		_daily(DailyChallenges.add("mode_" + mode.mode_id))
		_daily(DailyChallenges.add("map_" + map_data().id))
		_award_medals()
	xp_result["xp_before"] = xp_before
	for id in Stats.evaluate_match({
		"result": player_result, "mode_id": mode.mode_id, "times_tagged": player.times_tagged, "tags": player.tags,
		"difficulty": Game.difficulty, "captures": player.captures if not Game.training else 0,
		"pickups": _player_pickups, "weather": map.weather}):
		achievements_new.append(id)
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
		return tr("TRAINING COMPLETE")
	if is_ffa():
		if winner_actor == null:
			return tr("NO WINNER — TOP SCORES ARE TIED")
		return tr("YOU WIN!") if winner_actor == player else tr("%s WINS") % winner_actor.display_name.to_upper()
	if winner_team < 0:
		return tr("NO WINNER — SCORES ARE TIED")
	return tr("%s WINS") % Game.TEAM_NAMES[winner_team]


func sorted_actors() -> Array:
	var list := actors.duplicate()
	list.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.tags > b.tags))
	return list


func restart() -> void:
	Game.start_match()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.stop_ambience()
	Audio.set_player_state(false, 1.0)
