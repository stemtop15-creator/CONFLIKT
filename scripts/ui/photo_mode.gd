class_name PhotoMode
extends Node3D
## Photo mode: freezes the match (offline), hides the HUD and gives a free
## camera. WASD move, right mouse look, Space/C up/down, Shift fast,
## mouse wheel zoom, [F12] or [Enter] saves a screenshot, [Esc] exits.

signal closed

var m: Node
var _cam: Camera3D
var _prev_cam: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _ui: CanvasLayer
var _flash: ColorRect
var _msg: Label
var _was_paused := false
var _hud_was_visible := true


static func screenshot_dir() -> String:
	return OS.get_user_data_dir().path_join("screenshots")


## Saves the current frame as PNG in user://screenshots and returns the path.
static func save_screenshot(vp: Viewport) -> String:
	DirAccess.make_dir_recursive_absolute(screenshot_dir())
	var img: Image = vp.get_texture().get_image()
	if img == null or img.is_empty():   # headless / dummy renderer
		img = Image.create(64, 36, false, Image.FORMAT_RGB8)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := screenshot_dir().path_join("conflict_%s_%03d.png" % [stamp, Time.get_ticks_msec() % 1000])
	img.save_png(path)
	Audio.play("click")
	return path


func open(p_match: Node) -> void:
	m = p_match
	process_mode = Node.PROCESS_MODE_ALWAYS
	_prev_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.fov = 70.0
	add_child(_cam)
	if _prev_cam:
		_cam.global_transform = _prev_cam.global_transform
		_cam.fov = _prev_cam.fov
	var e := _cam.global_transform.basis.get_euler()
	_pitch = e.x
	_yaw = e.y
	_cam.make_current()
	if m.hud:
		_hud_was_visible = m.hud.visible
		m.hud.visible = false
	_was_paused = get_tree().paused
	if not Net.is_online:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ui = CanvasLayer.new()
	_ui.layer = 40
	add_child(_ui)
	var p := UIKit.panel(Color(0, 0, 0, 0.5), 10, 12)
	p.position = Vector2(24, 24)
	_ui.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UIKit.label(tr("PHOTO MODE"), 22, UIKit.ACCENT, true))
	v.add_child(UIKit.label(tr("WASD move • right mouse look • Space / C up / down • Shift fast • wheel zoom • H hide this panel"), 14, UIKit.MUTED))
	v.add_child(UIKit.label(tr("[F12] or [Enter] save screenshot   •   [Esc] exit"), 14, UIKit.TEXT))
	_msg = UIKit.label("", 14, Color(0.5, 1.0, 0.6))
	v.add_child(_msg)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_flash)


func close() -> void:
	if m and m.hud and is_instance_valid(m.hud):
		m.hud.visible = _hud_was_visible
	if _prev_cam and is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	get_tree().paused = _was_paused
	closed.emit()
	queue_free()


func take_shot() -> String:
	_ui.visible = false
	if Settings.is_headless():
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	var path := save_screenshot(get_viewport())
	_ui.visible = true
	_msg.text = tr("Saved: %s") % path
	_flash.color.a = 0.6
	return path


func _process(delta: float) -> void:
	if _flash:
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 3.0)
	var basis := Basis.from_euler(Vector3(_pitch, _yaw, 0))
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): dir -= basis.z
	if Input.is_key_pressed(KEY_S): dir += basis.z
	if Input.is_key_pressed(KEY_A): dir -= basis.x
	if Input.is_key_pressed(KEY_D): dir += basis.x
	if Input.is_key_pressed(KEY_SPACE): dir += Vector3.UP
	if Input.is_key_pressed(KEY_C): dir -= Vector3.UP
	var pad := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	dir += basis.x * pad.x + basis.z * pad.y
	var sp := 20.0 if Input.is_key_pressed(KEY_SHIFT) else 6.0
	var pos := _cam.global_position
	if dir.length() > 0.01:
		pos += dir.normalized() * sp * delta
	_cam.global_transform = Transform3D(basis, pos)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_yaw -= event.relative.x * 0.004
		_pitch = clampf(_pitch - event.relative.y * 0.004, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam.fov = clampf(_cam.fov - 3.0, 20.0, 100.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam.fov = clampf(_cam.fov + 3.0, 20.0, 100.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				close()
			KEY_F12, KEY_ENTER, KEY_KP_ENTER:
				take_shot()
			KEY_H:
				for c in _ui.get_children():
					if c != _flash:
						c.visible = not c.visible
	get_viewport().set_input_as_handled()
