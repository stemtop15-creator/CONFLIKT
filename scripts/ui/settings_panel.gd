class_name SettingsPanel
extends VBoxContainer
## Full settings UI (Graphics / Audio / Controls / Gameplay) used by the main
## menu and the pause menu. Every change is applied and saved immediately.

signal back_pressed

var _tabs: TabContainer
var _bind_buttons: Dictionary = {}
var _waiting_action := ""
var _sens_label: Label


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.custom_minimum_size = Vector2(0, 520)
	add_child(_tabs)
	_tabs.add_child(_graphics_tab())
	_tabs.add_child(_audio_tab())
	_tabs.add_child(_controls_tab())
	_tabs.add_child(_gameplay_tab())
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	add_child(bottom)
	bottom.add_child(UIKit.button("RESET TO DEFAULTS", _on_reset_all, Vector2(240, 50)))
	bottom.add_child(UIKit.button("BACK", func() -> void: back_pressed.emit(), Vector2(160, 50)))
	set_process_input(true)


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	scroll.add_child(v)
	return v


func _row(parent: Control, text: String, control: Control) -> void:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, 48)
	var l := UIKit.label(text, 19, UIKit.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, 320)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(control)
	parent.add_child(h)


func _option(items: Array, selected: int, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.select(selected)
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(cb)
	o.custom_minimum_size = Vector2(320, 44)
	return o


func _check(value: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.button_pressed = value
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(cb)
	c.text = "ON" if value else "OFF"
	c.toggled.connect(func(on: bool) -> void: c.text = "ON" if on else "OFF")
	return c


func _slider(value: float, min_v: float, max_v: float, step: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(320, 28)
	s.value_changed.connect(cb)
	return s


# ----------------------------------------------------------------- tabs
func _graphics_tab() -> Control:
	var v := _page("GRAPHICS")
	var g: Dictionary = Settings.data.graphics
	var res_names: Array = []
	for r in Settings.RESOLUTIONS:
		res_names.append("%d × %d" % [r.x, r.y])
	_row(v, "Resolution (windowed)", _option(res_names, g.resolution, func(i: int) -> void: Settings.set_v("graphics", "resolution", i)))
	_row(v, "Fullscreen", _check(g.fullscreen, func(on: bool) -> void: Settings.set_v("graphics", "fullscreen", on)))
	_row(v, "Graphics quality", _option(Settings.QUALITY_NAMES, g.quality, func(i: int) -> void: Settings.set_v("graphics", "quality", i)))
	_row(v, "Shadow quality", _option(Settings.SHADOW_NAMES, g.shadows, func(i: int) -> void: Settings.set_v("graphics", "shadows", i)))
	_row(v, "Render scale", _option(Settings.RENDER_SCALE_NAMES, int(g.get("render_scale", 0)), func(i: int) -> void: Settings.set_v("graphics", "render_scale", i)))
	_row(v, "FPS limit", _option(Settings.FPS_LIMIT_NAMES, int(g.get("fps_limit", 0)), func(i: int) -> void: Settings.set_v("graphics", "fps_limit", i)))
	_row(v, "VSync", _check(g.vsync, func(on: bool) -> void: Settings.set_v("graphics", "vsync", on)))
	var tip := UIKit.label("Game too slow? Choose LOW quality and render scale 60–70% (the picture is upscaled with FSR and stays sharp). FPS limit 60 keeps the PC cooler and quieter.", 15, UIKit.MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(500, 0)
	v.add_child(tip)
	v.add_child(UIKit.button("DETECT BEST SETTINGS", func() -> void:
		Settings.auto_detect_quality()
		Settings.apply_all()
		_rebuild(), Vector2(320, 46)))
	return v.get_parent()


func _audio_tab() -> Control:
	var v := _page("AUDIO")
	var a: Dictionary = Settings.data.audio
	_row(v, "Master volume", _slider(a.master, 0, 1, 0.01, func(x: float) -> void: Settings.set_v("audio", "master", x)))
	_row(v, "Music", _slider(a.music, 0, 1, 0.01, func(x: float) -> void: Settings.set_v("audio", "music", x)))
	var sfx := _slider(a.sfx, 0, 1, 0.01, func(x: float) -> void: Settings.set_v("audio", "sfx", x))
	sfx.drag_ended.connect(func(_c: bool) -> void: Audio.play("tag"))
	_row(v, "Sound effects", sfx)
	var vo := _slider(a.voice, 0, 1, 0.01, func(x: float) -> void: Settings.set_v("audio", "voice", x))
	vo.drag_ended.connect(func(_c: bool) -> void: Audio.voice("fight", true))
	_row(v, "Announcer voice", vo)
	_row(v, "Ambience", _slider(float(a.get("ambience", 0.7)), 0, 1, 0.01, func(x: float) -> void: Settings.set_v("audio", "ambience", x)))
	_row(v, "Announcer voice lines", _check(a.announcer, func(on: bool) -> void: Settings.set_v("audio", "announcer", on, false)))
	return v.get_parent()


func _controls_tab() -> Control:
	var v := _page("CONTROLS")
	var c: Dictionary = Settings.data.controls
	var sens_box := HBoxContainer.new()
	var s := _slider(c.sensitivity, 0.2, 3.0, 0.05, func(x: float) -> void:
		Settings.set_v("controls", "sensitivity", x, false)
		_sens_label.text = "%.2f" % x)
	s.custom_minimum_size = Vector2(250, 28)
	sens_box.add_child(s)
	_sens_label = UIKit.label("%.2f" % c.sensitivity, 18, UIKit.ACCENT, true)
	_sens_label.custom_minimum_size = Vector2(60, 0)
	sens_box.add_child(_sens_label)
	_row(v, "Mouse sensitivity", sens_box)
	_row(v, "Invert mouse Y", _check(c.invert_y, func(on: bool) -> void: Settings.set_v("controls", "invert_y", on, false)))
	var gp: Dictionary = Settings.data.gameplay
	_row(v, "Gamepad look sensitivity", _slider(gp.pad_sensitivity, 0.3, 2.5, 0.05, func(x: float) -> void: Settings.set_v("gameplay", "pad_sensitivity", x, false)))
	_row(v, "Gamepad vibration", _check(gp.vibration, func(on: bool) -> void: Settings.set_v("gameplay", "vibration", on, false)))
	v.add_child(UIKit.label("GAMEPAD: left stick move • right stick look • RT fire • A jump • B crouch • X reload • Y camera • LB/RB weapon • L3 sprint • D-pad orders • Back scoreboard • Start pause", 14, UIKit.MUTED))
	v.add_child(UIKit.label("KEY BINDINGS — click a key, then press the new key or mouse button (Esc cancels).", 15, UIKit.MUTED))
	for action in Settings.ACTION_ORDER:
		var b := Button.new()
		b.custom_minimum_size = Vector2(320, 44)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_start_rebind.bind(action))
		UIKit.fx(b)
		_bind_buttons[action] = b
		_row(v, Settings.ACTION_LABELS[action], b)
	v.add_child(UIKit.button("RESET KEY BINDINGS", func() -> void:
		Settings.reset_bindings()
		_refresh_bindings(), Vector2(0, 46)))
	_refresh_bindings()
	return v.get_parent()


func _gameplay_tab() -> Control:
	var v := _page("GAMEPLAY")
	var gp: Dictionary = Settings.data.gameplay
	_row(v, "Default camera", _option(Settings.CAMERA_NAMES, gp.camera, func(i: int) -> void: Settings.set_v("gameplay", "camera", i, false)))
	_row(v, "Bot difficulty", _option(Game.DIFFICULTIES, Game.difficulty, func(i: int) -> void:
		Game.difficulty = i
		Settings.set_v("gameplay", "difficulty", i, false)))
	var team_opts: Array = []
	for n in range(2, 11):
		team_opts.append("%d vs %d  (%d bots)" % [n, n, n * 2 - 1])
	_row(v, "Players per team", _option(team_opts, Game.team_size - 2, func(i: int) -> void:
		Game.team_size = i + 2
		Settings.set_v("gameplay", "team_size", i + 2, false)))
	_row(v, "Show bot names", _check(gp.show_names, func(on: bool) -> void: Settings.set_v("gameplay", "show_names", on, false)))
	v.add_child(UIKit.label("ACCESSIBILITY", 17, UIKit.ACCENT, true))
	_row(v, "Language", _option(["English", "Русский"], 1 if gp.language == "ru" else 0, func(i: int) -> void:
		Settings.set_v("gameplay", "language", "ru" if i == 1 else "en")))
	_row(v, "Colour-blind mode (blue / orange teams)", _check(gp.colorblind, func(on: bool) -> void: Settings.set_v("gameplay", "colorblind", on, false)))
	_row(v, "Killcam (replay of your tag-out)", _check(bool(gp.get("killcam", true)), func(on: bool) -> void: Settings.set_v("gameplay", "killcam", on, false)))
	_row(v, "Show FPS counter", _check(gp.show_fps, func(on: bool) -> void: Settings.set_v("gameplay", "show_fps", on, false)))
	var ui_box := HBoxContainer.new()
	var ui_val := UIKit.label("%d%%" % int(gp.ui_scale * 100.0), 18, UIKit.ACCENT, true)
	var ui_s := _slider(gp.ui_scale, 0.8, 1.3, 0.05, func(x: float) -> void:
		ui_val.text = "%d%%" % int(round(x * 100.0)))
	ui_s.drag_ended.connect(func(_c: bool) -> void: Settings.set_v("gameplay", "ui_scale", ui_s.value))
	ui_s.custom_minimum_size = Vector2(250, 28)
	ui_box.add_child(ui_s)
	ui_val.custom_minimum_size = Vector2(60, 0)
	ui_box.add_child(ui_val)
	_row(v, "Interface scale", ui_box)
	v.add_child(UIKit.label("Difficulty changes bot reaction time, vision, accuracy, teamwork and speed.", 15, UIKit.MUTED))
	return v.get_parent()


# ----------------------------------------------------------------- rebinding
func _start_rebind(action: String) -> void:
	_refresh_bindings()
	_waiting_action = action
	_bind_buttons[action].text = "PRESS A KEY…"


func _refresh_bindings() -> void:
	for action in _bind_buttons.keys():
		_bind_buttons[action].text = Settings.binding_text(Settings.data.controls.bindings[action])


func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not is_visible_in_tree():
		return
	var bind := {}
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE and _waiting_action != "pause":
			_waiting_action = ""
			_refresh_bindings()
			get_viewport().set_input_as_handled()
			return
		bind = Settings.event_to_binding(event)
	elif event is InputEventMouseButton and event.pressed:
		bind = Settings.event_to_binding(event)
	if bind.is_empty():
		return
	Settings.rebind(_waiting_action, bind)
	_waiting_action = ""
	_refresh_bindings()
	get_viewport().set_input_as_handled()


func is_rebinding() -> bool:
	return _waiting_action != ""


func _on_reset_all() -> void:
	Settings.reset_all()
	_rebuild()


## Rebuilds the panel so every widget shows the current values.
func _rebuild() -> void:
	var idx := _tabs.current_tab
	for c in get_children():
		c.queue_free()
	_bind_buttons.clear()
	await get_tree().process_frame
	_ready()
	_tabs.current_tab = idx
