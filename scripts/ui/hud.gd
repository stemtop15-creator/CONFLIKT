extends CanvasLayer
## In-match HUD: team scores, timer, mode/map, player stats, zone/objective
## status, kill-feed style event list, crosshair with cooldown and target lock,
## big messages (countdown, captures), respawn overlay and control hints.

var m: Node
var root: Control
var _blue_score: Label
var _red_score: Label
var _blue_name: Label
var _red_name: Label
var _timer: Label
var _mode_line: Label
var _goal_line: Label
var _player_card: Label
var _player_sub: Label
var _items_box: HBoxContainer
var _feed: VBoxContainer
var _leaderboard: VBoxContainer
var _big: Label
var _announce: Label
var _hint: Label
var _cam_label: Label
var _out_overlay: ColorRect
var _out_label: Label
var _crosshair: Crosshair
var _hit_label: Label
var _item_widgets: Array = []
var _announce_tween: Tween
var _big_tween: Tween
var _hit_tween: Tween
var _slow_timer := 0.0
var _hp_bar: ProgressBar
var _hp_label: Label
var _weapon_name: Label
var _ammo_label: Label
var _reload_bar: ProgressBar
var _slots: Array = []
var _damage_vignette: ColorRect
var _buffs: Label
var minimap: Minimap
var scoreboard: PanelContainer
var _sb_grid: GridContainer
var _sb_timer := 0.0
var _fps: Label
var _vignette_tween: Tween


class Crosshair extends Control:
	var cooldown := 0.0     # 0..1 remaining
	var locked := false
	var hit_flash := 0.0
	var color := Color.WHITE

	func _draw() -> void:
		var c := size * 0.5
		var col := Color(1.0, 0.35, 0.3) if locked else color
		var gap := 6.0 if not locked else 4.0
		var length := 10.0
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * gap, c + d * (gap + length), Color(0, 0, 0, 0.5), 4.0, true)
			draw_line(c + d * gap, c + d * (gap + length), col, 2.0, true)
		draw_circle(c, 2.0, col)
		if cooldown > 0.0:
			draw_arc(c, 22.0, -PI * 0.5, -PI * 0.5 + TAU * cooldown, 32, Color(1, 1, 1, 0.55), 3.0, true)
		if hit_flash > 0.0:
			var a := hit_flash
			for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d.normalized() * 10.0, c + d.normalized() * 20.0, Color(1, 1, 1, a), 3.0, true)


func setup(p_match: Node) -> void:
	m = p_match
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	add_child(root)
	_build_scoreboard()
	_build_player_card()
	_build_feed()
	_build_center()
	_build_bottom()
	_build_combat()
	_build_minimap_and_scoreboard()
	_fps = UIKit.label("", 14, Color(0.7, 1.0, 0.7), true)
	_fps.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps.position = Vector2(-110, 4)
	_fps.size = Vector2(100, 20)
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_fps)
	m.player.camera_mode_changed.connect(_on_cam_mode)
	_on_cam_mode(m.player.cam_mode)
	_build_chat()


# ----------------------------------------------------------------- chat (online)
var _chat_lines: VBoxContainer
var _chat_edit: LineEdit
var chat_open := false


func _build_chat() -> void:
	_chat_lines = VBoxContainer.new()
	_chat_lines.position = Vector2(28, 640)
	_chat_lines.custom_minimum_size = Vector2(560, 0)
	_chat_lines.add_theme_constant_override("separation", 2)
	_chat_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_chat_lines)
	_chat_edit = LineEdit.new()
	_chat_edit.position = Vector2(28, 880)
	_chat_edit.size = Vector2(560, 40)
	_chat_edit.max_length = 120
	_chat_edit.placeholder_text = tr("Message to everyone — Enter to send, Esc to cancel")
	_chat_edit.visible = false
	_chat_edit.text_submitted.connect(func(t: String) -> void:
		Net.send_chat(t)
		close_chat())
	root.add_child(_chat_edit)
	if not Net.chat_received.is_connected(_on_chat):
		Net.chat_received.connect(_on_chat)


func _on_chat(sender: String, text: String, c: Color) -> void:
	if _chat_lines == null or not is_instance_valid(_chat_lines):
		return
	var l := UIKit.label("%s: %s" % [sender, text], 16, c, true)
	Audio.play("chat", -8.0)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	_chat_lines.add_child(l)
	while _chat_lines.get_child_count() > 6:
		_chat_lines.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_interval(9.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)
	Audio.play("click", -6.0)


func open_chat() -> void:
	chat_open = true
	_chat_edit.visible = true
	_chat_edit.text = ""
	_chat_edit.grab_focus()
	m.player.input_enabled = false


func close_chat() -> void:
	chat_open = false
	_chat_edit.visible = false
	_chat_edit.release_focus()
	if m.state != "ended":
		m.player.input_enabled = true


func _input(event: InputEvent) -> void:
	if not Net.is_online or m == null or m.player == null:
		return
	if chat_open:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			close_chat()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("chat") and m.state in ["playing", "countdown", "ended"] and not m.pause_menu.is_open():
		open_chat()
		get_viewport().set_input_as_handled()


# ----------------------------------------------------------------- layout
func _build_scoreboard() -> void:
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-350, 18)
	top.size = Vector2(700, 140)
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	root.add_child(top)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 0)
	top.add_child(row)
	var ffa: bool = m.is_ffa()
	var left_color: Color = Game.FFA_COLORS[0] if ffa else Game.team_color(0)
	var right_color: Color = Color(1.0, 0.82, 0.3) if ffa else Game.team_color(1)
	var lp := _score_box(left_color, true)
	_blue_name = lp[0]
	_blue_score = lp[1]
	row.add_child(lp[2])
	var tp := UIKit.panel(Color(0.03, 0.04, 0.06, 0.88), 0, 14)
	tp.custom_minimum_size = Vector2(150, 74)
	_timer = UIKit.label("5:00", 40, Color.WHITE, true)
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tp.add_child(_timer)
	row.add_child(tp)
	var rp := _score_box(right_color, false)
	_red_name = rp[0]
	_red_score = rp[1]
	row.add_child(rp[2])
	if ffa:
		_blue_name.text = "YOU"
		_red_name.text = "LEADER"
	else:
		_blue_name.text = Game.TEAM_NAMES[0] + ("\n" + tr("YOUR TEAM") if m.player.team == 0 else "")
		_red_name.text = Game.TEAM_NAMES[1] + ("\n" + tr("YOUR TEAM") if m.player.team == 1 else "")
	_mode_line = UIKit.label("%s  •  %s" % [m.mode.title, m.map_data().name], 16, UIKit.MUTED, true)
	_mode_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_mode_line)
	_goal_line = UIKit.label(m.mode.goal_text(), 15, Color(0.8, 0.86, 0.95))
	_goal_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_goal_line)
	_items_box = HBoxContainer.new()
	_items_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_items_box.add_theme_constant_override("separation", 12)
	top.add_child(_items_box)
	for it in m.mode.hud_items():
		_item_widgets.append(_make_item(it))


func _score_box(c: Color, left: bool) -> Array:
	var p := PanelContainer.new()
	var sb := UIKit.box(Color(c.r * 0.35, c.g * 0.35, c.b * 0.35, 0.85), 0, 0, Color.TRANSPARENT, 14)
	if left:
		sb.corner_radius_top_left = 12
		sb.corner_radius_bottom_left = 12
	else:
		sb.corner_radius_top_right = 12
		sb.corner_radius_bottom_right = 12
	sb.border_width_bottom = 4
	sb.border_color = c
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(270, 74)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END if left else BoxContainer.ALIGNMENT_BEGIN
	p.add_child(h)
	var n := UIKit.label("", 13, c.lightened(0.5), true)
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.clip_text = true
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if left else HORIZONTAL_ALIGNMENT_LEFT
	var s := UIKit.label("0", 44, Color.WHITE, true)
	s.custom_minimum_size = Vector2(80, 0)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if left:
		h.add_child(n)
		h.add_child(s)
	else:
		h.add_child(s)
		h.add_child(n)
	return [n, s, p]


func _make_item(it: Dictionary) -> Dictionary:
	var p := UIKit.panel(Color(0.04, 0.05, 0.07, 0.85), 8, 8)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	var l := UIKit.label(it.text, 16, it.color, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(float(it.get("width", 300 if m.mode.mode_id == "training" else (120 if m.mode.mode_id == "objective_race" else 64))), 8)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	v.add_child(bar)
	_items_box.add_child(p)
	return {"label": l, "bar": bar, "panel": p}


func _build_player_card() -> void:
	var card := UIKit.panel(Color(0.03, 0.04, 0.06, 0.78), 12, 16)
	card.position = Vector2(24, 24)
	card.custom_minimum_size = Vector2(290, 0)
	root.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	var team_text: String = "FREE FOR ALL" if m.is_ffa() else Game.TEAM_NAMES[m.player.team]
	var col: Color = m.player.team_color
	var head := UIKit.label("%s  •  %s" % [CharacterModel.VARIANTS[Game.character].name, team_text], 14, col.lightened(0.4), true)
	v.add_child(head)
	_player_card = UIKit.label("POINTS 0", 30, Color.WHITE, true)
	v.add_child(_player_card)
	_player_sub = UIKit.label("TAGS 0   •   TAGGED 0", 15, UIKit.MUTED)
	v.add_child(_player_sub)


func _build_feed() -> void:
	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-470, 24)
	_feed.size = Vector2(446, 200)
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	_feed.add_theme_constant_override("separation", 4)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_feed)
	if m.is_ffa():
		var lb := UIKit.panel(Color(0.03, 0.04, 0.06, 0.78), 12, 14)
		lb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		lb.position = Vector2(-294, 250)
		lb.custom_minimum_size = Vector2(270, 0)
		root.add_child(lb)
		_leaderboard = VBoxContainer.new()
		_leaderboard.add_theme_constant_override("separation", 2)
		lb.add_child(_leaderboard)


func _build_center() -> void:
	_crosshair = Crosshair.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.position = Vector2(-40, -40)
	_crosshair.size = Vector2(80, 80)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair)
	_hit_label = UIKit.label("", 30, Color.WHITE, true)
	_hit_label.set_anchors_preset(Control.PRESET_CENTER)
	_hit_label.position = Vector2(-300, 40)
	_hit_label.size = Vector2(600, 40)
	_hit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hit_label.add_theme_constant_override("outline_size", 8)
	_hit_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_hit_label.modulate.a = 0.0
	root.add_child(_hit_label)
	_big = UIKit.label("", 120, Color.WHITE, true)
	_big.set_anchors_preset(Control.PRESET_CENTER)
	_big.position = Vector2(-500, -230)
	_big.size = Vector2(1000, 160)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.add_theme_constant_override("outline_size", 16)
	_big.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_big.modulate.a = 0.0
	root.add_child(_big)
	_announce = UIKit.label("", 26, Color.WHITE, true)
	_announce.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_announce.position = Vector2(-500, 230)
	_announce.size = Vector2(1000, 40)
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce.add_theme_constant_override("outline_size", 8)
	_announce.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_announce.modulate.a = 0.0
	root.add_child(_announce)
	_out_overlay = ColorRect.new()
	_out_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_out_overlay.color = Color(0.05, 0.02, 0.04, 0.45)
	_out_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_out_overlay.visible = false
	root.add_child(_out_overlay)
	_out_label = UIKit.label("", 34, Color.WHITE, true)
	_out_label.set_anchors_preset(Control.PRESET_CENTER)
	_out_label.position = Vector2(-500, 80)
	_out_label.size = Vector2(1000, 100)
	_out_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_out_overlay.add_child(_out_label)


func _build_bottom() -> void:
	_hint = UIKit.label("", 20, Color(0.9, 0.95, 1.0), true)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position = Vector2(-500, -96)
	_hint.size = Vector2(1000, 30)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	root.add_child(_hint)
	var keys := UIKit.label(_controls_text(), 15, Color(0.75, 0.8, 0.88))
	keys.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	keys.position = Vector2(-500, -52)
	keys.size = Vector2(1000, 24)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(keys)
	_cam_label = UIKit.label("", 15, UIKit.ACCENT, true)
	_cam_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_cam_label.position = Vector2(24, -44)
	_cam_label.size = Vector2(300, 24)
	root.add_child(_cam_label)


func _build_minimap_and_scoreboard() -> void:
	minimap = Minimap.new()
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.position = Vector2(-254, -400)
	root.add_child(minimap)
	minimap.setup(m)
	# Scoreboard (hidden until TAB)
	scoreboard = UIKit.panel(Color(0.03, 0.04, 0.06, 0.92), 16, 26)
	scoreboard.set_anchors_preset(Control.PRESET_CENTER)
	scoreboard.position = Vector2(-470, -330)
	scoreboard.custom_minimum_size = Vector2(940, 0)
	scoreboard.visible = false
	root.add_child(scoreboard)
	var v := VBoxContainer.new()
	scoreboard.add_child(v)
	var t := UIKit.label("%s  •  %s  •  %s" % [tr("SCOREBOARD"), m.mode.title, m.map_data().name], 22, Color.WHITE, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_sb_grid = GridContainer.new()
	_sb_grid.columns = 6
	_sb_grid.add_theme_constant_override("h_separation", 30)
	_sb_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(_sb_grid)


func _refresh_scoreboard() -> void:
	for c in _sb_grid.get_children():
		c.queue_free()
	for h in ["NAME", "TEAM", "POINTS", "TAGS", "TAGGED", "STATUS"]:
		var hl := UIKit.label(h, 14, UIKit.MUTED, true)
		if h == "NAME":
			hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sb_grid.add_child(hl)
	var list: Array = m.sorted_actors()
	if not m.is_ffa():
		list.sort_custom(func(a, b): return a.team < b.team or (a.team == b.team and a.score > b.score))
	for a in list:
		var me: bool = a == m.player
		var col: Color = Color.WHITE if me else a.team_color.lightened(0.35)
		var status: String = tr("OUT %.0fs") % a.respawn_left if a.is_out else (tr("SHIELD") if a.shield_time > 0.0 else "%d%%" % int(a.hp))
		for cell in [a.display_name, "SOLO" if m.is_ffa() else Game.TEAM_SHORT[a.team], str(a.score), str(a.tags), str(a.times_tagged), status]:
			_sb_grid.add_child(UIKit.label(cell, 18, col, me))


func _controls_text() -> String:
	var b: Dictionary = Settings.data.controls.bindings
	return tr("[%s] Fire   [%s] Reload   [1-5] Weapon   [%s] Crouch   [%s] Sprint   [%s] Jump   [%s] Camera   [%s] Menu") % [
		Settings.binding_text(b.tag), Settings.binding_text(b.reload), Settings.binding_text(b.crouch),
		Settings.binding_text(b.sprint), Settings.binding_text(b.jump), Settings.binding_text(b.toggle_camera),
		Settings.binding_text(b.pause)]


func _build_combat() -> void:
	# Energy (health) — bottom left
	var hp_box := UIKit.panel(Color(0.03, 0.04, 0.06, 0.78), 10, 12)
	hp_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hp_box.position = Vector2(24, -130)
	hp_box.custom_minimum_size = Vector2(330, 0)
	root.add_child(hp_box)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	hp_box.add_child(hv)
	var hh := HBoxContainer.new()
	hv.add_child(hh)
	var t := UIKit.label("ENERGY", 14, UIKit.MUTED, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(t)
	_hp_label = UIKit.label("100", 20, Color.WHITE, true)
	hh.add_child(_hp_label)
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(300, 14)
	_hp_bar.max_value = Weapons.MAX_HP
	_hp_bar.show_percentage = false
	hv.add_child(_hp_bar)
	# Weapon — bottom right
	var wp := UIKit.panel(Color(0.03, 0.04, 0.06, 0.78), 10, 14)
	wp.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wp.position = Vector2(-344, -150)
	wp.custom_minimum_size = Vector2(320, 0)
	root.add_child(wp)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 4)
	wp.add_child(wv)
	var wh := HBoxContainer.new()
	wv.add_child(wh)
	_weapon_name = UIKit.label("", 18, UIKit.ACCENT, true)
	_weapon_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wh.add_child(_weapon_name)
	_ammo_label = UIKit.label("", 30, Color.WHITE, true)
	wh.add_child(_ammo_label)
	_reload_bar = ProgressBar.new()
	_reload_bar.custom_minimum_size = Vector2(290, 6)
	_reload_bar.max_value = 1.0
	_reload_bar.show_percentage = false
	wv.add_child(_reload_bar)
	var slots := GridContainer.new()
	slots.columns = 3
	slots.add_theme_constant_override("h_separation", 6)
	slots.add_theme_constant_override("v_separation", 2)
	wv.add_child(slots)
	for i in Weapons.DEFS.size():
		var sl := UIKit.label("%d  %s" % [i + 1, Weapons.DEFS[i].name.split(" ")[-1]], 13, UIKit.MUTED, true)
		sl.custom_minimum_size = Vector2(92, 0)
		slots.add_child(sl)
		_slots.append(sl)
	_buffs = UIKit.label("", 18, Color(1.0, 0.85, 0.35), true)
	_buffs.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_buffs.position = Vector2(28, -168)
	_buffs.size = Vector2(400, 28)
	_buffs.add_theme_constant_override("outline_size", 6)
	_buffs.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	root.add_child(_buffs)
	# Red flash when hit
	_damage_vignette = ColorRect.new()
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.color = Color(1.0, 0.1, 0.05, 0.0)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_damage_vignette)


func _on_cam_mode(mode: int) -> void:
	_cam_label.text = tr("CAMERA: ") + tr(Settings.CAMERA_NAMES[mode])


# ----------------------------------------------------------------- update
## Sets a label's colour only when it changes (each change re-lays out the UI).
func _col(c: Control, col: Color) -> void:
	if c.get_meta("_col", Color(-1, -1, -1)) != col:
		c.set_meta("_col", col)
		c.add_theme_color_override("font_color", col)


func _process(delta: float) -> void:
	if m == null or m.player == null:
		return
	var p: PlayerActor = m.player
	var tt: String = m.mode.timer_text()
	_timer.text = tt if tt != "" else UIKit.format_time(m.time_left)
	_col(_timer, Color(1.0, 0.4, 0.35) if m.time_left < 30.0 and m.state == "playing" else Color.WHITE)
	_blue_score.text = m.mode.score_text(0)
	_red_score.text = m.mode.score_text(1)
	_player_card.text = "%s %d" % [tr("POINTS"), p.score]
	_player_sub.text = "%s %d   •   %s %d" % [tr("TAGS"), p.tags, tr("TAGGED"), p.times_tagged]
	_hint.text = m.mode.player_hint() if m.state == "playing" else (tr("GET READY") if m.state == "countdown" else "")
	var items: Array = m.mode.hud_items()
	for i in mini(items.size(), _item_widgets.size()):
		var w: Dictionary = _item_widgets[i]
		var it: Dictionary = items[i]
		w.label.text = ("! " if it.contested else "") + it.text
		_col(w.label, it.color)
		w.bar.value = it.progress
		# Only rebuild the bar style when its colour actually changes.
		if w.get("fill_color", Color.BLACK) != it.fill:
			w["fill_color"] = it.fill
			w.bar.add_theme_stylebox_override("fill", UIKit.box(it.fill, 4, 0, Color.TRANSPARENT, 0))
	# Crosshair
	_crosshair.cooldown = p.fire_cooldown / maxf(0.01, float(p.weapon().rate)) if p.weapon_index != 0 else 0.0
	_crosshair.locked = m.state == "playing" and not p.is_out and p.aimed_enemy() != null
	# Energy & weapon
	_hp_bar.value = p.hp
	_fps.visible = Settings.data.gameplay.show_fps
	if _fps.visible:
		_fps.text = "%d FPS  •  %.1f ms  •  %d draws" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]
	var buffs: Array = []
	if p.speed_boost > 0.0:
		buffs.append(tr("SPEED %ds") % int(ceil(p.speed_boost)))
	if p.armor > 0.0:
		buffs.append(tr("ARMOR %d") % int(ceil(p.armor)))
	_buffs.text = "   ".join(buffs)
	# Scoreboard while TAB is held
	var want_sb: bool = Input.is_action_pressed("scoreboard") and m.state != "ended"
	scoreboard.visible = want_sb
	if want_sb:
		_sb_timer -= delta
		if _sb_timer <= 0.0:
			_sb_timer = 0.25
			_refresh_scoreboard()
	_hp_label.text = str(int(ceil(p.hp)))
	var hp_col := UIKit.ACCENT if p.hp > 50.0 else (Color(1.0, 0.8, 0.3) if p.hp > 25.0 else Color(1.0, 0.35, 0.3))
	if _hp_bar.get_meta("col", Color.BLACK) != hp_col:
		_hp_bar.set_meta("col", hp_col)
		_hp_bar.add_theme_stylebox_override("fill", UIKit.box(hp_col, 5, 0, Color.TRANSPARENT, 0))
	var w: Dictionary = p.weapon()
	_weapon_name.text = w.name
	_cam_label.text = tr("CAMERA: ") + tr(Settings.CAMERA_NAMES[p.cam_mode]) + ("   •   " + tr("CROUCHING") if p.crouching else "")
	if p.reload_left > 0.0:
		_ammo_label.text = tr("RELOAD")
		_reload_bar.value = 1.0 - p.reload_left / float(w.reload)
	else:
		_ammo_label.text = "%d / %d" % [p.ammo[p.weapon_index], int(w.mag)]
		_reload_bar.value = float(p.ammo[p.weapon_index]) / float(w.mag)
	for i in _slots.size():
		_col(_slots[i], Color.WHITE if i == p.weapon_index else UIKit.MUTED)
	_crosshair.hit_flash = maxf(0.0, _crosshair.hit_flash - delta * 3.0)
	_crosshair.queue_redraw()
	_crosshair.visible = not p.is_out
	# Respawn overlay
	_out_overlay.visible = p.is_out and m.state == "playing"
	if p.is_out:
		var by: String = p.last_tagged_by.display_name if p.last_tagged_by else "?"
		_out_label.text = tr("TAGGED BY %s") % by.to_upper() + "\n" + tr("BACK IN %.1f") % maxf(0.0, p.respawn_left)
		if p.spectating:
			_out_label.text += "\n" + tr("WATCHING %s") % p.spectating.display_name.to_upper()
	# Feed fade
	for c in _feed.get_children():
		var age: float = c.get_meta("born", 0.0)
		age += delta
		c.set_meta("born", age)
		if age > 5.0:
			c.modulate.a = maxf(0.0, 1.0 - (age - 5.0))
			if age > 6.0:
				c.queue_free()
	_slow_timer -= delta
	if _leaderboard and _slow_timer <= 0.0:
		_slow_timer = 0.25
		_update_leaderboard()


func _update_leaderboard() -> void:
	for c in _leaderboard.get_children():
		c.queue_free()
	var title := UIKit.label(tr("LEADERBOARD  (FIRST TO %d)") % m.mode.target_score, 13, UIKit.MUTED, true)
	_leaderboard.add_child(title)
	var list: Array = m.sorted_actors()
	for i in mini(6, list.size()):
		var a: Actor = list[i]
		var l := UIKit.label("%d. %s   %d" % [i + 1, a.display_name, a.score], 17, a.team_color.lightened(0.35) if a != m.player else Color.WHITE, a == m.player)
		_leaderboard.add_child(l)


# ----------------------------------------------------------------- events
func add_feed(tagger: Actor, target: Actor) -> void:
	var row := UIKit.panel(Color(0.03, 0.04, 0.06, 0.72), 8, 8)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_theme_constant_override("separation", 8)
	row.add_child(h)
	h.add_child(UIKit.label(tagger.display_name, 17, tagger.team_color.lightened(0.35), true))
	h.add_child(UIKit.label("TAGGED", 14, UIKit.MUTED, true))
	h.add_child(UIKit.label(target.display_name, 17, target.team_color.lightened(0.35), true))
	row.set_meta("born", 0.0)
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	_feed.add_child(row)
	while _feed.get_child_count() > 5:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


func on_player_tagged_someone(target: Actor) -> void:
	_crosshair.hit_flash = 1.0
	_show_hit(tr("TAGGED %s  +%s") % [target.display_name.to_upper(), _points_for_tag()], Color(0.55, 1.0, 0.6))


func _points_for_tag() -> String:
	match m.mode.mode_id:
		"capture_point", "objective_race", "ctf", "koth": return "2"
	return "1"


func on_player_missed() -> void:
	pass


## Hit marker when the player's shot lands.
func on_player_hit(_target: Actor, _killed: bool) -> void:
	_crosshair.hit_flash = 1.0


## Red flash when the player takes damage.
func on_player_damaged(_by: Actor) -> void:
	if _vignette_tween:
		_vignette_tween.kill()
	_damage_vignette.color.a = 0.28
	_vignette_tween = create_tween()
	_vignette_tween.tween_property(_damage_vignette, "color:a", 0.0, 0.45)


func on_player_was_tagged(by: Actor) -> void:
	_show_hit("", Color.WHITE)
	big_message("TAGGED!", Color(1.0, 0.4, 0.35), 0.8)


func _show_hit(text: String, c: Color) -> void:
	_hit_label.text = text
	_hit_label.add_theme_color_override("font_color", c)
	if _hit_tween:
		_hit_tween.kill()
	_hit_label.modulate.a = 1.0
	_hit_label.scale = Vector2.ONE
	_hit_tween = create_tween()
	_hit_tween.tween_interval(0.9)
	_hit_tween.tween_property(_hit_label, "modulate:a", 0.0, 0.4)


func big_message(text: String, c: Color, hold := 1.0) -> void:
	_big.text = text
	_big.add_theme_color_override("font_color", c)
	_big.pivot_offset = _big.size * 0.5
	if _big_tween:
		_big_tween.kill()
	_big.modulate.a = 1.0
	_big.scale = Vector2.ONE * 1.4
	_big_tween = create_tween()
	_big_tween.tween_property(_big, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_big_tween.tween_interval(hold)
	_big_tween.tween_property(_big, "modulate:a", 0.0, 0.3)


func announce(text: String, c: Color) -> void:
	_announce.text = text
	_announce.add_theme_color_override("font_color", c.lightened(0.3))
	if _announce_tween:
		_announce_tween.kill()
	_announce.modulate.a = 1.0
	_announce_tween = create_tween()
	_announce_tween.tween_interval(2.2)
	_announce_tween.tween_property(_announce, "modulate:a", 0.0, 0.5)


## Achievement toast (slides in at the top).
func achievement(name: String, header := "ACHIEVEMENT UNLOCKED", col := UIKit.GOLD) -> void:
	var p := UIKit.panel(Color(0.08, 0.07, 0.02, 0.92), 10, 16)
	p.add_theme_stylebox_override("panel", UIKit.box(Color(0.1, 0.08, 0.02, 0.94) if col == UIKit.GOLD else Color(0.02, 0.08, 0.06, 0.94), 10, 2, col, 16))
	p.set_anchors_preset(Control.PRESET_CENTER_TOP)
	p.position = Vector2(-220, 290)
	p.custom_minimum_size = Vector2(440, 0)
	var v := VBoxContainer.new()
	p.add_child(v)
	var t := UIKit.label(header, 14, col, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var n := UIKit.label(name, 26 if name.length() < 34 else 18, Color.WHITE, true)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	root.add_child(p)
	Audio.play("achievement" if col == UIKit.GOLD else "medal", -3.0)
	p.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval(2.8)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)


func show_end_banner() -> void:
	var r: String = m.player_result
	var txt := "VICTORY" if r == "win" else ("DEFEAT" if r == "loss" else "DRAW")
	var c := Color(0.5, 1.0, 0.6) if r == "win" else (Color(1.0, 0.4, 0.35) if r == "loss" else Color(1, 0.85, 0.3))
	big_message(tr(txt), c, 2.0)
	announce(m.winner_text(), Color.WHITE)
	_out_overlay.visible = false
