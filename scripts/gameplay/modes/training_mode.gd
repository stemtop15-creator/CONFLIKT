extends GameModeBase
## TRAINING — step-by-step tutorial on the BASE map.
## Each step watches what the player actually does and moves on when done.

const STEPS := [
	{"id": "look", "title": "LOOK AROUND", "hint": "Move the mouse to look around"},
	{"id": "move", "title": "MOVE", "hint": "Walk with [move_forward] [move_left] [move_back] [move_right]"},
	{"id": "sprint", "title": "SPRINT", "hint": "Hold [sprint] while moving forward"},
	{"id": "jump", "title": "JUMP", "hint": "Press [jump] to jump (2 times)"},
	{"id": "crouch", "title": "CROUCH", "hint": "Hold [crouch] to crouch"},
	{"id": "camera", "title": "CAMERA", "hint": "Press [toggle_camera] to switch first / third person"},
	{"id": "weapons", "title": "WEAPONS", "hint": "Press [weapon_1] [weapon_2] [weapon_3] to try every weapon"},
	{"id": "shoot", "title": "SHOOT", "hint": "Tag out the 3 orange targets with [tag]"},
	{"id": "reload", "title": "RELOAD", "hint": "Press [reload] to reload"},
	{"id": "pickup", "title": "BONUS", "hint": "Walk into the glowing bonus"},
	{"id": "zone", "title": "CAPTURE", "hint": "Stand inside zone B until it is captured"},
]

var step := 0
var step_progress := 0.0
var dummies: Array = []
var zone: CaptureZone
var bonus: Pickup
var _prev_yaw := 0.0
var _prev_pos := Vector3.ZERO
var _jumps := 0
var _was_jumped := false
var _cam0 := -1
var _weapons_tried: Dictionary = {}
var _tags := 0
var _picked := false
var _delay := 0.0


func setup(p_match: Node) -> void:
	super.setup(p_match)
	mode_id = "training"
	title = "TRAINING"
	target_score = 0
	duration = 3600.0


func uses_pickups() -> bool:
	return false


func on_match_start() -> void:
	var p: Actor = m.player
	_prev_yaw = m.player.yaw
	_prev_pos = p.global_position
	# Targets in front of the blue spawn, on the field
	var spots := [Vector3(-6, 0, 20), Vector3(0, 0, 18), Vector3(6, 0, 20)]
	for i in spots.size():
		var d := TargetDummy.new()
		d.setup_dummy(m, spots[i], PI, i)
		d.home = spots[i]
		m.add_child(d)
		m.actors.append(d)
		dummies.append(d)
	zone = CaptureZone.new()
	m.add_child(zone)
	zone.global_position = m.map.zone_points[1].pos
	zone.setup("B", 5.5)
	zone.visible = false
	_enter_step()


func _enter_step() -> void:
	step_progress = 0.0
	if step >= STEPS.size():
		return
	var id: String = STEPS[step].id
	match id:
		"camera":
			_cam0 = m.player.cam_mode
		"weapons":
			_weapons_tried = {m.player.weapon_index: true}
		"shoot":
			_tags = 0
			m.player.select_weapon(0)
		"reload":
			m.player.ammo[m.player.weapon_index] = maxi(0, int(m.player.weapon().mag) - 5)
		"pickup":
			bonus = m.add_pickup("speed", Vector3(3, 0, 34))
		"zone":
			zone.visible = true
	m.announce(tr("STEP %d / %d — %s") % [step + 1, STEPS.size(), tr(STEPS[step].title)], UIKit.ACCENT)


func tick(delta: float) -> void:
	if step >= STEPS.size():
		return
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			step += 1
			_enter_step()
		return
	var p: PlayerActor = m.player
	var moved := Vector2(p.global_position.x - _prev_pos.x, p.global_position.z - _prev_pos.z).length()
	_prev_pos = p.global_position
	var turned := absf(wrapf(p.yaw - _prev_yaw, -PI, PI))
	_prev_yaw = p.yaw
	match STEPS[step].id:
		"look":
			step_progress += turned / 2.5
		"move":
			step_progress += moved / 8.0
		"sprint":
			if p._sprinting and moved > 0.05:
				step_progress += delta / 1.5
		"jump":
			if p._jumped and not _was_jumped:
				_jumps += 1
			step_progress = _jumps / 2.0
		"crouch":
			if p.crouching:
				step_progress += delta / 1.0
		"camera":
			step_progress = 1.0 if p.cam_mode != _cam0 else 0.0
		"weapons":
			_weapons_tried[p.weapon_index] = true
			step_progress = (_weapons_tried.size() - 1) / 2.0
		"shoot":
			step_progress = _tags / 3.0
		"reload":
			step_progress = 1.0 if p.reload_left > 0.0 or p.ammo[p.weapon_index] >= int(p.weapon().mag) else 0.0
		"pickup":
			step_progress = 1.0 if _picked else 0.0
		"zone":
			if zone.contains(p.global_position) and not p.is_out:
				zone.capture = minf(1.0, zone.capture + delta / 4.0)
			zone.owner_team = 0 if zone.capture >= 1.0 else -1
			zone.update_visual()
			step_progress = zone.capture
	_was_jumped = p._jumped
	step_progress = clampf(step_progress, 0.0, 1.0)
	if step_progress >= 1.0:
		complete_step()


## Marks the current step as done (also used by automated tests).
func complete_step() -> void:
	if _delay > 0.0 or step >= STEPS.size():
		return
	step_progress = 1.0
	Audio.play("objective", -2.0)
	m.announce(tr("DONE: %s") % tr(STEPS[step].title), Color(0.5, 1.0, 0.6))
	_delay = 0.9


func on_tag(tagger: Actor, _target: Actor) -> void:
	if tagger == m.player and step < STEPS.size() and STEPS[step].id == "shoot":
		_tags += 1
		tagger.score += 1


func on_pickup(who: Actor, _pk: Pickup) -> void:
	if who == m.player:
		_picked = true


func check_end() -> bool:
	if step >= STEPS.size():
		m.winner_team = m.player.team
		return true
	return false


func timer_text() -> String:
	return "%d / %d" % [mini(step + 1, STEPS.size()), STEPS.size()]


func goal_text() -> String:
	return tr("TRAINING")


func score_text(team: int) -> String:
	return str(m.player.score) if team == 0 else str(_tags)


func player_hint() -> String:
	if step >= STEPS.size():
		return tr("Training complete!")
	var t: String = tr(STEPS[step].hint)
	for action in Settings.ACTION_ORDER:
		t = t.replace("[%s]" % action, "[" + Settings.binding_text(Settings.data.controls.bindings[action]) + "]")
	return t


func hud_items() -> Array:
	if step >= STEPS.size():
		return [{"text": tr("TRAINING COMPLETE"), "color": Color(0.5, 1.0, 0.6), "progress": 1.0, "fill": Color(0.5, 1.0, 0.6), "contested": false}]
	return [{"text": tr("STEP %d / %d   %s") % [step + 1, STEPS.size(), tr(STEPS[step].title)], "color": UIKit.ACCENT, "progress": step_progress, "fill": UIKit.ACCENT, "contested": false}]
