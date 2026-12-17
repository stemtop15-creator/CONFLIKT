class_name ReplayViewer
extends Node3D
## Plays back a MatchRecorder with "ghost" character models.
##   KILLCAM — the last seconds before the player was tagged, seen over the
##             shoulder of the opponent who did it.
##   FULL    — the whole match: follow any participant or fly a free camera,
##             pause, change speed, scrub the timeline, take screenshots.
## Real actors are hidden while a replay runs and restored afterwards.

signal finished

const SPEEDS := [0.25, 0.5, 1.0, 2.0, 4.0]

var m: Node
var rec: MatchRecorder
var mode := "killcam"
var t := 0.0
var t0 := 0.0
var t1 := 0.0
var speed := 1.0
var paused := false
var focus := 0
var victim := -1
var free_cam := false

var _ghosts: Array = []
var _cam: Camera3D
var _prev_cam: Camera3D
var _hidden: Array = []
var _ui: CanvasLayer
var _title: Label
var _time_label: Label
var _hint: Label
var _slider: HSlider
var _yaw := 0.0
var _pitch := -0.3
var _cam_pos := Vector3.ZERO
var _scrubbing := false
var _hud_was_visible := true
var _active := false


func start(p_match: Node, p_rec: MatchRecorder, p_mode: String, from_t: float, to_t: float, p_focus := 0, p_victim := -1, p_speed := 1.0) -> void:
	m = p_match
	rec = p_rec
	mode = p_mode
	t0 = maxf(from_t, rec.start_time())
	t1 = minf(to_t, rec.end_time())
	t = t0
	focus = clampi(p_focus, 0, maxi(0, rec.meta.size() - 1))
	victim = p_victim
	speed = p_speed
	process_mode = Node.PROCESS_MODE_ALWAYS
	_active = true
	for i in rec.meta.size():
		var md: Dictionary = rec.meta[i]
		var g := CharacterModel.new()
		add_child(g)
		g.build(int(md.variant), md.color)
		if md.has("look") and not (md.look as Dictionary).is_empty() and g.has_method("apply_look"):
			g.apply_look(md.look)
		if String(md.trim) != "standard":
			g.set_trim(String(md.trim))
		g.visible = false
		_ghosts.append(g)
	for a in m.actors:
		if a.visible:
			a.visible = false
			_hidden.append(a)
	_prev_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.fov = 70.0
	add_child(_cam)
	if _prev_cam:
		_cam.global_transform = _prev_cam.global_transform
		_cam_pos = _prev_cam.global_position
	_cam.make_current()
	if m.hud:
		_hud_was_visible = m.hud.visible
		m.hud.visible = false
	_build_ui()
	_apply(t, true)
	if mode == "full":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func stop() -> void:
	if not _active:
		return
	_active = false
	for a in _hidden:
		if is_instance_valid(a):
			a.visible = true
	_hidden.clear()
	if m and m.hud and is_instance_valid(m.hud):
		m.hud.visible = _hud_was_visible
	if _prev_cam and is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	finished.emit()
	queue_free()


func is_active() -> bool:
	return _active


# ---------------------------------------------------------------- UI
func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 30
	add_child(_ui)
	var top := UIKit.panel(Color(0, 0, 0, 0.55), 10, 14)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(960 - 330, 24)
	top.custom_minimum_size = Vector2(660, 0)
	_ui.add_child(top)
	var v := VBoxContainer.new()
	top.add_child(v)
	_title = UIKit.label("", 26, Color(1, 0.45, 0.35) if mode == "killcam" else UIKit.ACCENT, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_time_label = UIKit.label("", 15, UIKit.MUTED)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_time_label)
	if mode == "killcam":
		var who := String(rec.meta[focus].name).to_upper() if focus < rec.meta.size() else ""
		_title.text = tr("KILLCAM") + "  •  " + tr("TAGGED BY %s") % who
		_hint = UIKit.label(tr("Press [Space] to skip"), 15, UIKit.MUTED)
		_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_hint)
		return
	_title.text = tr("MATCH REPLAY")
	var bottom := UIKit.panel(Color(0, 0, 0, 0.6), 10, 14)
	bottom.position = Vector2(160, 940)
	bottom.custom_minimum_size = Vector2(1600, 0)
	_ui.add_child(bottom)
	var bv := VBoxContainer.new()
	bottom.add_child(bv)
	_slider = HSlider.new()
	_slider.min_value = t0
	_slider.max_value = maxf(t1, t0 + 0.1)
	_slider.step = 0.05
	_slider.custom_minimum_size = Vector2(1560, 24)
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.drag_started.connect(func() -> void: _scrubbing = true)
	_slider.drag_ended.connect(func(_c: bool) -> void:
		_scrubbing = false
		_seek(_slider.value))
	bv.add_child(_slider)
	_hint = UIKit.label(tr("[P] pause   [ ← → ] ±5 s   [ - + ] speed   [Q / E] previous / next player   [F] free camera (WASD, right mouse to look)   [F12] screenshot   [Esc] exit"), 14, UIKit.MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_hint)


func _update_ui() -> void:
	if _time_label == null:
		return
	if mode == "killcam":
		_time_label.text = ""
		return
	var who := String(rec.meta[focus].name) if focus < rec.meta.size() else ""
	_time_label.text = "%s / %s   •   x%s%s   •   %s" % [
		UIKit.format_time(t - t0), UIKit.format_time(t1 - t0), str(speed),
		("   •   " + tr("PAUSED")) if paused else "",
		tr("FREE CAMERA") if free_cam else tr("FOLLOWING %s") % who.to_upper()]
	if _slider and not _scrubbing:
		_slider.set_value_no_signal(t)


# ---------------------------------------------------------------- playback
func _process(delta: float) -> void:
	if not _active:
		return
	var prev := t
	if not paused and not _scrubbing:
		t = minf(t + delta * speed, t1)
	_apply(prev, false)
	_update_camera(delta)
	_update_ui()
	if mode == "killcam" and t >= t1:
		stop()


func _seek(to: float) -> void:
	t = clampf(to, t0, t1)
	_apply(t, true)


func _apply(prev: float, silent: bool) -> void:
	for i in _ghosts.size():
		var g: CharacterModel = _ghosts[i]
		var s := rec.sample(i, t)
		if s.is_empty() or s.get("out", true):
			g.visible = false
			continue
		g.visible = true
		g.position = s.pos
		g.rotation.y = s.yaw
		g.move_speed = s.speed
		g.on_floor = s.floor
		g.vertical_velocity = s.vy
		g.crouch = s.crouch
		if g.weapon_id != int(s.weapon):
			g.set_weapon(int(s.weapon))
	if silent or t <= prev:
		return
	var space := get_world_3d().direct_space_state
	for sh in rec.shots:
		var st: float = sh[0]
		if st <= prev or st > t:
			continue
		var idx: int = sh[1]
		var col: Color = (rec.meta[idx].color as Color).lightened(0.2) if idx < rec.meta.size() else Color.WHITE
		var w := Weapons.def(int(sh[4]))
		var muzzle: Vector3 = sh[2]
		var wk := Weapons.kind(int(sh[4]))
		for d: Vector3 in sh[3]:
			if wk == "grenade":
				var pr := Projectile.new()
				pr.visual_only = true
				add_child(pr)
				pr.setup(null, muzzle, d, float(w.speed), float(w.range), 0.0, col)
				pr.make_grenade(float(w.gravity), float(w.splash), float(w.fuse))
				continue
			var reach := minf(float(w.range), 70.0)
			var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + d * reach, 1 | 4)
			var hit := space.intersect_ray(q)
			var end: Vector3 = muzzle + d * reach if hit.is_empty() else hit.position
			if wk == "arc":
				Effects.lightning(self, [muzzle, end], col, 0.4)
			else:
				Effects.beam(self, muzzle, end, col)
		Effects.flash(self, muzzle, col)
		Audio.play_at(String(w.sound), muzzle, -6.0, 40.0)
		if idx < _ghosts.size():
			_ghosts[idx].recoil = 1.0
	for tg in rec.tags:
		var tt: float = tg[0]
		if tt <= prev or tt > t:
			continue
		var ti: int = tg[2]
		if ti < _ghosts.size():
			var pos: Vector3 = (_ghosts[ti] as Node3D).position + Vector3(0, 1.2, 0)
			Effects.burst(self, pos, (rec.meta[ti].color as Color).lightened(0.3), 36, 6.0)
			Audio.play_at("tag", pos, -2.0)


func _update_camera(delta: float) -> void:
	if mode == "full" and free_cam:
		var dir := Vector3.ZERO
		var basis := Basis.from_euler(Vector3(_pitch, _yaw, 0))
		if Input.is_key_pressed(KEY_W): dir -= basis.z
		if Input.is_key_pressed(KEY_S): dir += basis.z
		if Input.is_key_pressed(KEY_A): dir -= basis.x
		if Input.is_key_pressed(KEY_D): dir += basis.x
		if Input.is_key_pressed(KEY_SPACE): dir += Vector3.UP
		if Input.is_key_pressed(KEY_C): dir -= Vector3.UP
		var sp := 24.0 if Input.is_key_pressed(KEY_SHIFT) else 9.0
		_cam_pos += dir.normalized() * sp * delta if dir.length() > 0.0 else Vector3.ZERO
		_cam.global_transform = Transform3D(basis, _cam_pos)
		return
	if focus >= _ghosts.size():
		return
	var g: Node3D = _ghosts[focus]
	var s := rec.sample(focus, t)
	var base: Vector3 = s.get("pos", g.position)
	var yaw: float = s.get("yaw", 0.0)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var want := base - fwd * 3.4 + Vector3(0, 2.1, 0) + right * 0.7
	var look := base + fwd * 6.0 + Vector3(0, 1.3, 0)
	if mode == "killcam" and victim >= 0 and victim < _ghosts.size():
		var vs := rec.sample(victim, t)
		if vs.has("pos"):
			look = look.lerp(vs.pos + Vector3(0, 1.1, 0), 0.75)
	# keep the camera out of walls
	var q := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.6, 0), want, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		want = hit.position + (base + Vector3(0, 1.6, 0) - want).normalized() * 0.3
	var k := clampf(delta * 8.0, 0.0, 1.0)
	_cam_pos = _cam.global_position.lerp(want, k) if _cam_pos != Vector3.ZERO else want
	_cam.global_position = _cam_pos
	if _cam_pos.distance_to(look) > 0.1:
		_cam.look_at(look, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if mode == "killcam":
		if event.is_action_pressed("jump") or (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE):
			get_viewport().set_input_as_handled()
			stop()
		return
	if event is InputEventMouseMotion and free_cam and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_yaw -= event.relative.x * 0.004
		_pitch = clampf(_pitch - event.relative.y * 0.004, -1.5, 1.5)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE, KEY_BACKSPACE:
			stop()
		KEY_P:
			paused = not paused
			if t >= t1:
				_seek(t0)
				paused = false
		KEY_LEFT:
			_seek(t - 5.0)
		KEY_RIGHT:
			_seek(t + 5.0)
		KEY_MINUS, KEY_KP_SUBTRACT:
			speed = SPEEDS[maxi(0, SPEEDS.find(speed) - 1)]
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			speed = SPEEDS[mini(SPEEDS.size() - 1, SPEEDS.find(speed) + 1)]
		KEY_Q:
			focus = posmod(focus - 1, maxi(1, _ghosts.size()))
			free_cam = false
		KEY_E:
			focus = posmod(focus + 1, maxi(1, _ghosts.size()))
			free_cam = false
		KEY_F:
			free_cam = not free_cam
			_cam_pos = _cam.global_position
			var e := _cam.global_transform.basis.get_euler()
			_pitch = e.x
			_yaw = e.y
		KEY_F12:
			PhotoMode.save_screenshot(get_viewport())
	get_viewport().set_input_as_handled()
