extends CanvasLayer
## ESC pause menu: Resume, Settings, Restart, Main Menu. Pauses the game tree.

var m: Node
var _dim: ColorRect
var _main: VBoxContainer
var _settings_holder: PanelContainer
var _settings: SettingsPanel
var _open := false


func setup(p_match: Node) -> void:
	m = p_match
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim = ColorRect.new()
	_dim.color = Color(0.01, 0.02, 0.04, 0.7)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.theme = UIKit.theme()
	_dim.visible = false
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.add_child(center)
	var panel := UIKit.panel(UIKit.PANEL, 16, 36)
	center.add_child(panel)
	_main = VBoxContainer.new()
	_main.custom_minimum_size = Vector2(420, 0)
	_main.add_theme_constant_override("separation", 14)
	panel.add_child(_main)
	var t := UIKit.label("PAUSED", 46, Color.WHITE, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main.add_child(t)
	var sub := UIKit.label("%s  •  %s" % [m.mode.title, m.map_data().name], 16, UIKit.MUTED, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main.add_child(sub)
	_main.add_child(UIKit.spacer(8))
	_main.add_child(UIKit.button("RESUME", close))
	_main.add_child(UIKit.button("SETTINGS", _show_settings))
	_main.add_child(UIKit.button("PHOTO MODE", func() -> void: m.open_photo_mode()))
	if not Net.is_online:
		_main.add_child(UIKit.button("RESTART MATCH", func() -> void: m.restart()))
		_main.add_child(UIKit.button("MAIN MENU", func() -> void: Game.go_to_menu()))
	else:
		_main.add_child(UIKit.button("LEAVE ONLINE GAME", func() -> void:
			Net.leave()
			Game.go_to_menu("multiplayer")))
	# Settings sub-panel
	_settings_holder = UIKit.panel(UIKit.PANEL, 16, 28)
	_settings_holder.custom_minimum_size = Vector2(900, 680)
	_settings_holder.visible = false
	center.add_child(_settings_holder)
	_settings = SettingsPanel.new()
	_settings_holder.add_child(_settings)
	_settings.back_pressed.connect(_hide_settings)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if m.state == "ended" or Scenes.is_busy() or m.photo or (m.replay and m.replay.mode == "full"):
			return
		if _settings_holder.visible:
			if not _settings.is_rebinding():
				_hide_settings()
		elif _open:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	_open = true
	_dim.visible = true
	_main.get_parent().visible = true
	_settings_holder.visible = false
	# Online matches keep running (other players are still playing).
	get_tree().paused = not Net.is_online
	m.player.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var first := _main.get_child(3)
	if first is Button and not Input.get_connected_joypads().is_empty():
		first.grab_focus()


func close() -> void:
	_open = false
	_dim.visible = false
	get_tree().paused = false
	if m.state != "ended":
		m.player.input_enabled = true
	if not Settings.is_headless():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_open() -> bool:
	return _open


func _show_settings() -> void:
	_main.get_parent().visible = false
	_settings_holder.visible = true


func _hide_settings() -> void:
	_settings_holder.visible = false
	_main.get_parent().visible = true
