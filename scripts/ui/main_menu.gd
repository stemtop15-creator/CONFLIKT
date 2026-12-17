extends Node3D
## Main menu: animated 3D background with team characters and an orbiting
## camera, the CONFLICT logo, and the sections
## PLAY, GAME MODES, TEAM SELECTION, CHARACTER, MAP SELECTION, SETTINGS,
## STATISTICS and EXIT. Every section is functional and has a BACK button.

const BACKDROP := preload("res://scripts/maps/menu_backdrop.gd")
const SECTIONS := ["PLAY", "TRAINING", "GAME MODES", "TEAM SELECTION", "CHARACTER", "MAP SELECTION", "SETTINGS", "STATISTICS", "EXIT"]

var camera: Camera3D
var hero: CharacterModel
var mate: CharacterModel
var rival: CharacterModel
var ui: Control
var content_holder: Control
var current_panel: Control = null
var current_section := ""
var nav_buttons: Dictionary = {}
var summary_label: Label
var _time := 0.0
var _hero_spin := 0.0
var _confirm_layer: Control = null
var _settings_panel: SettingsPanel = null


func _ready() -> void:
	Audio.play_music("menu")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	_build_world()
	_build_ui()
	var open: String = Game.menu_open_panel
	Game.menu_open_panel = ""
	match open:
		"map": show_section("MAP SELECTION")
		"play": show_section("PLAY")


# ================================================================= 3D world
func _build_world() -> void:
	var backdrop := BACKDROP.new()
	backdrop.bake_nav = false
	add_child(backdrop)
	camera = Camera3D.new()
	camera.fov = 48.0
	camera.position = Vector3(0.9, 1.45, 5.0)
	add_child(camera)
	camera.current = true
	hero = CharacterModel.new()
	add_child(hero)
	hero.position = Vector3(0, 0.25, 0)
	mate = CharacterModel.new()
	add_child(mate)
	mate.position = Vector3(-1.1, 0.18, -2.6)
	mate.rotation.y = PI + 0.25
	rival = CharacterModel.new()
	add_child(rival)
	rival.position = Vector3(1.9, 0.18, -3.4)
	rival.rotation.y = PI - 0.35
	_refresh_characters()
	var dust := CPUParticles3D.new()
	dust.amount = 80
	dust.lifetime = 8.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(10, 3, 6)
	dust.direction = Vector3(0.3, 1, 0)
	dust.spread = 40.0
	dust.initial_velocity_min = 0.1
	dust.initial_velocity_max = 0.35
	dust.gravity = Vector3.ZERO
	var dm := BoxMesh.new()
	dm.size = Vector3.ONE * 0.03
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.albedo_color = Color(1.0, 0.85, 0.6, 0.8)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.emission_enabled = true
	dmat.emission = Color(1.0, 0.8, 0.5)
	dm.material = dmat
	dust.mesh = dm
	dust.position = Vector3(0, 2, -1)
	add_child(dust)
	dust.emitting = true


func _refresh_characters() -> void:
	var team: int = Game.player_team
	hero.build(Game.character, Game.TEAM_COLORS[team])
	hero.set_trim(Game.active_trim_id())
	mate.build((Game.character + 1) % 4, Game.TEAM_COLORS[team])
	rival.build((Game.character + 2) % 4, Game.TEAM_COLORS[1 - team])
	# Relaxed poses in the menu (no weapons pointed at the viewer)
	for c in [hero, mate, rival]:
		c.armed = false


func _process(delta: float) -> void:
	_time += delta
	# Slow cinematic camera drift
	var sway := Vector3(sin(_time * 0.12) * 0.5, sin(_time * 0.17) * 0.12, cos(_time * 0.1) * 0.3)
	camera.position = Vector3(0.9, 1.45, 5.0) + sway * 0.6
	camera.look_at(Vector3(0.85, 1.0, -0.6) + sway * 0.2, Vector3.UP)
	# Character animations
	if current_section == "CHARACTER" or current_section == "TEAM SELECTION":
		_hero_spin += delta * 0.6
	else:
		_hero_spin = lerp_angle(_hero_spin, sin(_time * 0.4) * 0.35, delta * 2.0)
	hero.rotation.y = PI + _hero_spin
	hero.turn_rate = 0.0
	var cycle := fmod(_time, 12.0)
	rival.play_emote("victory" if cycle > 8.0 and cycle < 10.5 else "")
	mate.play_emote("victory" if cycle > 2.0 and cycle < 4.0 else "")


# ================================================================= UI
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.theme = UIKit.theme()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	# Left gradient for readability
	var grad := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.03, 0.05, 0.85))
	g.set_color(1, Color(0.02, 0.03, 0.05, 0.0))
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	grad.texture = gt
	grad.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	grad.size = Vector2(760, 1080)
	grad.custom_minimum_size = Vector2(760, 0)
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(grad)
	# Logo
	var logo_box := VBoxContainer.new()
	logo_box.position = Vector2(80, 60)
	logo_box.add_theme_constant_override("separation", 0)
	logo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(logo_box)
	var logo := Label.new()
	logo.text = "CONFLICT"
	var fv := FontVariation.new()
	fv.base_font = UIKit.font(true)
	fv.spacing_glyph = 10
	fv.variation_embolden = 0.6
	logo.add_theme_font_override("font", fv)
	logo.add_theme_font_size_override("font_size", 104)
	logo.add_theme_color_override("font_color", Color.WHITE)
	logo.add_theme_color_override("font_shadow_color", Color(0.1, 0.6, 1.0, 0.5))
	logo.add_theme_constant_override("shadow_offset_x", 0)
	logo.add_theme_constant_override("shadow_offset_y", 0)
	logo.add_theme_constant_override("shadow_outline_size", 22)
	logo_box.add_child(logo)
	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 12)
	logo_box.add_child(tag_row)
	var bar_l := ColorRect.new()
	bar_l.color = Game.TEAM_COLORS[0]
	bar_l.custom_minimum_size = Vector2(70, 5)
	bar_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_row.add_child(bar_l)
	var tagline := Label.new()
	tagline.text = "3D TEAM ARENA"
	var fv2 := FontVariation.new()
	fv2.base_font = UIKit.font(true)
	fv2.spacing_glyph = 8
	tagline.add_theme_font_override("font", fv2)
	tagline.add_theme_font_size_override("font_size", 22)
	tagline.add_theme_color_override("font_color", UIKit.ACCENT)
	tag_row.add_child(tagline)
	var bar_r := ColorRect.new()
	bar_r.color = Game.TEAM_COLORS[1]
	bar_r.custom_minimum_size = Vector2(70, 5)
	bar_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_row.add_child(bar_r)
	# Player profile: level, title and XP bar
	var prof := HBoxContainer.new()
	prof.add_theme_constant_override("separation", 12)
	logo_box.add_child(UIKit.spacer(14))
	logo_box.add_child(prof)
	var li: Dictionary = Stats.level_info()
	var lv := UIKit.label("LVL %d" % int(li.level), 22, UIKit.GOLD, true)
	prof.add_child(lv)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 2)
	prof.add_child(pv)
	pv.add_child(UIKit.label("%s   •   %d / %d XP" % [Stats.title(), int(li.into), int(li.need)], 14, UIKit.MUTED, true))
	var xb := ProgressBar.new()
	xb.custom_minimum_size = Vector2(260, 8)
	xb.show_percentage = false
	xb.max_value = float(li.need)
	xb.value = float(li.into)
	xb.add_theme_stylebox_override("fill", UIKit.box(UIKit.GOLD, 4, 0, Color.TRANSPARENT, 0))
	pv.add_child(xb)
	# Navigation buttons
	var nav := VBoxContainer.new()
	nav.position = Vector2(80, 290)
	nav.custom_minimum_size = Vector2(380, 0)
	nav.add_theme_constant_override("separation", 10)
	ui.add_child(nav)
	for s in SECTIONS:
		var b := UIKit.button(s, show_section.bind(s), Vector2(380, 56))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 24)
		if s == "PLAY":
			b.add_theme_stylebox_override("normal", UIKit.box(Color(0.06, 0.42, 0.58, 0.95), 8, 2, UIKit.ACCENT, 18))
		nav_buttons[s] = b
		nav.add_child(b)
	# Summary of the current setup (bottom-left)
	summary_label = UIKit.label("", 17, UIKit.MUTED, true)
	summary_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	summary_label.position = Vector2(80, -70)
	summary_label.size = Vector2(900, 30)
	ui.add_child(summary_label)
	var ver := UIKit.label("v1.0  •  Godot 4  •  Press ESC to go back", 14, Color(0.5, 0.55, 0.62))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position = Vector2(80, -40)
	ver.size = Vector2(700, 24)
	ui.add_child(ver)
	# Right content area
	content_holder = Control.new()
	content_holder.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	content_holder.position = Vector2(-980, 0)
	content_holder.size = Vector2(940, 1080)
	content_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(content_holder)
	_update_summary()
	# Intro animation
	nav.modulate.a = 0.0
	logo_box.modulate.a = 0.0
	var t := create_tween().set_parallel(true)
	t.tween_property(logo_box, "modulate:a", 1.0, 0.8).set_delay(0.2)
	t.tween_property(nav, "modulate:a", 1.0, 0.8).set_delay(0.45)
	t.tween_property(nav, "position:x", 80.0, 0.6).from(40.0).set_delay(0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _update_summary() -> void:
	var team_text: String = Game.TEAM_SHORT[Game.player_team] if Game.MODES[Game.mode].id != "free_for_all" else "SOLO"
	summary_label.text = "%s  •  %s  •  %s  •  %s  •  %d vs %d  •  %s" % [
		Game.get_mode().name, Game.get_map().name, team_text, CharacterModel.VARIANTS[Game.character].name,
		Game.team_size, Game.team_size, Game.DIFFICULTIES[Game.difficulty]]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _settings_panel and _settings_panel.is_rebinding():
			return
		if _confirm_layer:
			_close_confirm()
		elif current_section != "":
			show_section("")
		get_viewport().set_input_as_handled()


# ================================================================= sections
func show_section(s: String) -> void:
	if s == "EXIT":
		_confirm("EXIT THE GAME?", "Your settings and statistics are saved automatically.", func() -> void: get_tree().quit())
		return
	if s == current_section and current_panel != null:
		return
	for k in nav_buttons.keys():
		var b: Button = nav_buttons[k]
		if k == s:
			b.add_theme_color_override("font_color", UIKit.ACCENT)
		else:
			b.remove_theme_color_override("font_color")
	current_section = s
	_settings_panel = null
	if current_panel:
		var old := current_panel
		var t := create_tween().set_parallel(true)
		t.tween_property(old, "modulate:a", 0.0, 0.18)
		t.tween_property(old, "position:x", old.position.x + 50.0, 0.18)
		t.chain().tween_callback(old.queue_free)
		current_panel = null
	if s == "":
		return
	var panel := UIKit.panel(UIKit.PANEL, 18, 30)
	panel.position = Vector2(0, 110)
	panel.custom_minimum_size = Vector2(940, 0)
	panel.size = Vector2(940, 0)
	content_holder.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UIKit.label(s, 40, Color.WHITE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if s != "SETTINGS":
		head.add_child(UIKit.button("BACK", show_section.bind(""), Vector2(140, 46)))
	var accent := ColorRect.new()
	accent.color = UIKit.ACCENT
	accent.custom_minimum_size = Vector2(80, 4)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(accent)
	match s:
		"PLAY": _build_play(v)
		"TRAINING": _build_training(v)
		"GAME MODES": _build_modes(v)
		"TEAM SELECTION": _build_teams(v)
		"CHARACTER": _build_characters(v)
		"MAP SELECTION": _build_maps(v)
		"SETTINGS": _build_settings(v)
		"STATISTICS": _build_stats(v)
	current_panel = panel
	panel.modulate.a = 0.0
	var t2 := create_tween().set_parallel(true)
	t2.tween_property(panel, "modulate:a", 1.0, 0.25)
	t2.tween_property(panel, "position:x", 0.0, 0.3).from(60.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _refresh_section() -> void:
	var s := current_section
	current_section = ""
	if current_panel:
		current_panel.queue_free()
		current_panel = null
	show_section(s)


# ---------------------------------------------------------------- shared widgets
func _card(title: String, body: String, selected: bool, accent: Color, cb: Callable, min_size := Vector2(420, 150)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = false
	var normal := UIKit.box(Color(0.08, 0.1, 0.14, 0.95), 12, 3 if selected else 1, accent if selected else Color(1, 1, 1, 0.08), 18)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", UIKit.box(Color(0.11, 0.15, 0.21, 0.98), 12, 3, accent, 18))
	b.add_theme_stylebox_override("pressed", UIKit.box(Color(0.12, 0.2, 0.28, 0.98), 12, 3, accent, 18))
	b.pressed.connect(cb)
	UIKit.fx(b)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 20
	v.offset_top = 14
	v.offset_right = -20
	v.offset_bottom = -12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	b.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var t := UIKit.label(title, 24, accent.lightened(0.3) if selected else Color.WHITE, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(t)
	if selected:
		var chip := UIKit.label("SELECTED", 13, accent.lightened(0.3), true)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(chip)
	var d := UIKit.label(body, 16, UIKit.MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	return b


func _grid(parent: Control, cols := 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 16)
	parent.add_child(g)
	return g


func _team_size_row(parent: Control) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := UIKit.label("PLAYERS PER TEAM", 18, UIKit.TEXT, true)
	l.custom_minimum_size = Vector2(240, 0)
	h.add_child(l)
	var val := UIKit.label("", 18, UIKit.ACCENT, true)
	val.custom_minimum_size = Vector2(260, 0)
	var s := HSlider.new()
	s.min_value = 2
	s.max_value = 10
	s.step = 1
	s.value = Game.team_size
	s.custom_minimum_size = Vector2(320, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var upd := func(x: float) -> void:
		Game.team_size = int(x)
		val.text = "%d vs %d   (%d bots)" % [Game.team_size, Game.team_size, Game.team_size * 2 - 1]
		Game.save_selection()
		_update_summary()
	s.value_changed.connect(upd)
	h.add_child(s)
	h.add_child(val)
	upd.call(s.value)


func _difficulty_row(parent: Control) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := UIKit.label("BOT DIFFICULTY", 18, UIKit.TEXT, true)
	l.custom_minimum_size = Vector2(240, 0)
	h.add_child(l)
	for i in 3:
		var b := UIKit.button(Game.DIFFICULTIES[i], func() -> void:
			Game.difficulty = i
			Game.save_selection()
			_update_summary()
			_refresh_section(), Vector2(150, 46))
		if i == Game.difficulty:
			b.add_theme_stylebox_override("normal", UIKit.box(Color(0.06, 0.42, 0.58, 0.95), 8, 2, UIKit.ACCENT, 18))
		h.add_child(b)


# ---------------------------------------------------------------- PLAY
func _build_play(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("Review your match setup and start.", 18, UIKit.MUTED))
	var rows := [
		["GAME MODE", Game.get_mode().name, "GAME MODES"],
		["MAP", Game.get_map().name, "MAP SELECTION"],
		["TEAM", "SOLO (Free for All)" if Game.get_mode().id == "free_for_all" else Game.TEAM_NAMES[Game.player_team] + "  (" + Game.TEAM_SHORT[Game.player_team] + ")", "TEAM SELECTION"],
		["CHARACTER", CharacterModel.VARIANTS[Game.character].name, "CHARACTER"],
		["CAMERA", Settings.CAMERA_NAMES[Settings.get_v("gameplay", "camera")], "SETTINGS"],
	]
	for r in rows:
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(0, 50)
		v.add_child(h)
		var k := UIKit.label(r[0], 16, UIKit.MUTED, true)
		k.custom_minimum_size = Vector2(240, 0)
		k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(k)
		var val := UIKit.label(r[1], 24, Color.WHITE, true)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(val)
		h.add_child(UIKit.button("CHANGE", show_section.bind(r[2]), Vector2(140, 44)))
	v.add_child(UIKit.spacer(4))
	_team_size_row(v)
	_difficulty_row(v)
	v.add_child(UIKit.spacer(8))
	var start := UIKit.button("START MATCH", _start_match, Vector2(0, 76))
	start.add_theme_font_size_override("font_size", 32)
	start.add_theme_stylebox_override("normal", UIKit.box(Color(0.05, 0.55, 0.75, 0.98), 10, 2, UIKit.ACCENT, 18))
	start.add_theme_stylebox_override("hover", UIKit.box(Color(0.1, 0.65, 0.88, 1.0), 10, 3, Color.WHITE, 18))
	v.add_child(start)
	v.add_child(UIKit.label("WASD move • Shift sprint • Space jump • C crouch • LMB fire • R reload • 1-3 weapon • V camera • Esc pause", 15, UIKit.MUTED))


func _start_match() -> void:
	Game.start_match()


# ---------------------------------------------------------------- TRAINING
func _build_training(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("A guided tutorial on the BASE map. Learn every control step by step.", 18, UIKit.MUTED))
	var steps := preload("res://scripts/gameplay/modes/training_mode.gd").STEPS
	var g := _grid(v, 2)
	for i in steps.size():
		var row := UIKit.label("%2d.  %s" % [i + 1, steps[i].title], 19, Color.WHITE, true)
		row.custom_minimum_size = Vector2(420, 30)
		g.add_child(row)
	var done: bool = Stats.data.training_done
	v.add_child(UIKit.label("Reward: +150 XP for the first completion" if not done else "Completed before — replay anytime (+25 XP).", 17, UIKit.GOLD, true))
	var start := UIKit.button("START TRAINING", func() -> void: Game.start_training(), Vector2(0, 70))
	start.add_theme_font_size_override("font_size", 28)
	start.add_theme_stylebox_override("normal", UIKit.box(Color(0.05, 0.55, 0.75, 0.98), 10, 2, UIKit.ACCENT, 18))
	v.add_child(start)


# ---------------------------------------------------------------- MODES
func _build_modes(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("Each mode has its own rules, scoring, HUD and end condition.", 18, UIKit.MUTED))
	var g := _grid(v, 2)
	for i in Game.MODES.size():
		var md: Dictionary = Game.MODES[i]
		g.add_child(_card(md.name, md.desc + "\n" + md.rules, i == Game.mode, UIKit.ACCENT, func() -> void:
			Game.mode = i
			Game.save_selection()
			_update_summary()
			_refresh_section(), Vector2(430, 190)))
	v.add_child(UIKit.button("CONTINUE TO PLAY", show_section.bind("PLAY"), Vector2(0, 54)))


# ---------------------------------------------------------------- TEAMS
func _build_teams(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("Choose your side. Both factions are fictional sports teams.", 18, UIKit.MUTED))
	var g := _grid(v, 2)
	for t in 2:
		var c: Color = Game.TEAM_COLORS[t]
		var card := _card(Game.TEAM_SHORT[t] + " TEAM — " + Game.TEAM_NAMES[t], Game.TEAM_DESC[t], t == Game.player_team, c, func() -> void:
			Game.player_team = t
			Game.save_selection()
			_refresh_characters()
			_update_summary()
			_refresh_section(), Vector2(430, 200))
		var band := ColorRect.new()
		band.color = c
		band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		band.offset_top = -10
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(band)
		g.add_child(card)
	if Game.get_mode().id == "free_for_all":
		v.add_child(UIKit.label("Note: in FREE FOR ALL there are no teams — everyone plays solo.", 16, UIKit.GOLD))
	v.add_child(UIKit.spacer(4))
	_team_size_row(v)
	v.add_child(UIKit.label("Team size 2–10. The remaining slots are filled with bots.", 15, UIKit.MUTED))
	v.add_child(UIKit.button("CONTINUE TO PLAY", show_section.bind("PLAY"), Vector2(0, 54)))


# ---------------------------------------------------------------- CHARACTERS
func _build_characters(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("Pick your look. The preview on the platform updates instantly.", 18, UIKit.MUTED))
	var g := _grid(v, 2)
	for i in CharacterModel.VARIANTS.size():
		var cv: Dictionary = CharacterModel.VARIANTS[i]
		g.add_child(_card(cv.name, cv.desc, i == Game.character, Game.TEAM_COLORS[Game.player_team], func() -> void:
			Game.character = i
			Game.save_selection()
			_refresh_characters()
			_update_summary()
			_refresh_section(), Vector2(430, 130)))
	v.add_child(UIKit.label("All characters have identical abilities — the choice is cosmetic.", 15, UIKit.MUTED))
	# Accent trims unlocked by level
	v.add_child(UIKit.label("ACCENT TRIM  —  your level: %d" % Stats.level(), 18, UIKit.TEXT, true))
	var tg := _grid(v, 5)
	for i in Game.TRIMS.size():
		var tr: Dictionary = Game.TRIMS[i]
		var unlocked := Stats.is_trim_unlocked(i)
		var b := UIKit.button(tr.name if unlocked else "LVL %d" % int(tr.level), func() -> void:
			if Stats.is_trim_unlocked(i):
				Game.trim = i
				Game.save_selection()
				_refresh_characters()
				_refresh_section(), Vector2(160, 50))
		b.disabled = not unlocked
		b.tooltip_text = tr.desc
		if i == Game.trim and unlocked:
			b.add_theme_stylebox_override("normal", UIKit.box(Color(0.06, 0.42, 0.58, 0.95), 8, 2, UIKit.ACCENT, 18))
		tg.add_child(b)
	v.add_child(UIKit.button("CONTINUE TO PLAY", show_section.bind("PLAY"), Vector2(0, 54)))


# ---------------------------------------------------------------- MAPS
func _build_maps(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("Four handcrafted arenas with their own layout and lighting.", 18, UIKit.MUTED))
	var g := _grid(v, 2)
	for i in Game.MAPS.size():
		var mp: Dictionary = Game.MAPS[i]
		var best := Stats.map_best(mp.id)
		var card := _card(mp.name, mp.desc + ("\nBest score: %d" % best if best > 0 else ""), i == Game.map_index, mp.colors[1], func() -> void:
			Game.map_index = i
			Game.save_selection()
			_update_summary()
			_refresh_section(), Vector2(430, 200))
		var thumb := TextureRect.new()
		var gt := GradientTexture2D.new()
		var gr := Gradient.new()
		gr.set_color(0, mp.colors[0])
		gr.set_color(1, mp.colors[1])
		gt.gradient = gr
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(1, 1)
		gt.width = 64
		gt.height = 64
		thumb.texture = gt
		thumb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		thumb.offset_left = -84
		thumb.offset_top = 52
		thumb.offset_right = -20
		thumb.offset_bottom = 116
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(thumb)
		g.add_child(card)
	v.add_child(UIKit.button("CONTINUE TO PLAY", show_section.bind("PLAY"), Vector2(0, 54)))


# ---------------------------------------------------------------- SETTINGS
func _build_settings(v: VBoxContainer) -> void:
	_settings_panel = SettingsPanel.new()
	_settings_panel.custom_minimum_size = Vector2(0, 700)
	v.add_child(_settings_panel)
	_settings_panel.back_pressed.connect(show_section.bind(""))


# ---------------------------------------------------------------- STATISTICS
func _build_stats(v: VBoxContainer) -> void:
	var d: Dictionary = Stats.data
	var matches: int = int(d.matches)
	var winrate := 0.0 if matches == 0 else float(d.wins) / matches * 100.0
	var fav_id := Stats.favorite_mode_id()
	var fav := "—"
	for md in Game.MODES:
		if md.id == fav_id:
			fav = md.name
	var tiles := [
		["MATCHES", str(matches)], ["WINS", str(int(d.wins))], ["LOSSES", str(int(d.losses))],
		["DRAWS", str(int(d.draws))], ["WIN RATE", "%d%%" % int(winrate)], ["TOTAL POINTS", str(int(d.total_points))],
		["TOTAL TAGS", str(int(d.total_tags))], ["BEST SCORE", str(int(d.best_score))], ["FAVORITE MODE", fav],
	]
	var g := _grid(v, 3)
	for t in tiles:
		var p := UIKit.panel(Color(0.08, 0.1, 0.14, 0.95), 10, 14)
		p.custom_minimum_size = Vector2(282, 86)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		p.add_child(vb)
		vb.add_child(UIKit.label(t[0], 14, UIKit.MUTED, true))
		vb.add_child(UIKit.label(t[1], 30 if t[0] != "FAVORITE MODE" else 20, Color.WHITE, true))
		g.add_child(p)
	v.add_child(UIKit.label("BEST RESULT PER MAP", 18, UIKit.TEXT, true))
	var mg := _grid(v, 4)
	for mp in Game.MAPS:
		var info = d.maps.get(mp.id, {})
		var played := int(info.get("played", 0)) if typeof(info) == TYPE_DICTIONARY else 0
		var p := UIKit.panel(Color(0.08, 0.1, 0.14, 0.95), 10, 12)
		p.custom_minimum_size = Vector2(205, 80)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		p.add_child(vb)
		vb.add_child(UIKit.label(mp.name, 13, mp.colors[1], true))
		vb.add_child(UIKit.label("BEST %d" % Stats.map_best(mp.id), 22, Color.WHITE, true))
		vb.add_child(UIKit.label("%d played" % played, 13, UIKit.MUTED))
		mg.add_child(p)
	v.add_child(UIKit.label("Total play time: %s   •   Saved to %s" % [UIKit.format_time(float(d.play_time)), ProjectSettings.globalize_path(Stats.SAVE_PATH)], 14, UIKit.MUTED))
	v.add_child(UIKit.button("RESET STATISTICS", func() -> void:
		_confirm("RESET STATISTICS?", "All matches, wins and best scores will be erased. This cannot be undone.", func() -> void:
			Stats.reset()
			_refresh_section()), Vector2(0, 50)))


# ---------------------------------------------------------------- confirmation
func _confirm(title: String, text: String, on_yes: Callable) -> void:
	_close_confirm()
	_confirm_layer = ColorRect.new()
	(_confirm_layer as ColorRect).color = Color(0, 0, 0, 0.65)
	_confirm_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(_confirm_layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.add_child(center)
	var p := UIKit.panel(UIKit.PANEL, 16, 32)
	p.custom_minimum_size = Vector2(620, 0)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	v.add_child(UIKit.label(title, 34, Color.WHITE, true))
	var l := UIKit.label(text, 18, UIKit.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	h.add_child(UIKit.button("CANCEL", _close_confirm, Vector2(180, 52)))
	var yes := UIKit.button("CONFIRM", func() -> void:
		_close_confirm()
		on_yes.call(), Vector2(180, 52))
	yes.add_theme_stylebox_override("normal", UIKit.box(Color(0.6, 0.15, 0.15, 0.95), 8, 2, Color(1, 0.4, 0.35), 18))
	h.add_child(yes)


func _close_confirm() -> void:
	if _confirm_layer:
		_confirm_layer.queue_free()
		_confirm_layer = null
