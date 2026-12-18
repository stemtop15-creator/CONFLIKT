extends Node3D
## Main menu: animated 3D background with team characters and an orbiting
## camera, the CONFLICT logo, and the sections
## PLAY, GAME MODES, TEAM SELECTION, CHARACTER, MAP SELECTION, SETTINGS,
## STATISTICS and EXIT. Every section is functional and has a BACK button.

const BACKDROP := preload("res://scripts/maps/menu_backdrop.gd")
const MENU_FX := preload("res://scripts/ui/menu_fx.gd")
const SECTIONS := ["PLAY", "TRAINING", "MULTIPLAYER", "GAME MODES", "TEAM SELECTION", "CHARACTER", "REWARDS", "MAP SELECTION", "SETTINGS", "STATISTICS", "EXIT"]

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
var _fx: Node3D
var _cam_pos := Vector3(0.9, 1.45, 5.0)
var _cam_look := Vector3(0.85, 1.0, -0.6)
var _logo: Label
var _logo_shine: ColorRect
var _glitch: Array = []
var _ticker_label: Label
var _ticker_x := 0.0
var _last_emote := ["", ""]
var _cam_attr: CameraAttributesPractical
var _backdrop: MapBase
var _glass_mat: ShaderMaterial

## Frosted glass for menu panels: the panel's own background is replaced by a
## blurred copy of the 3D scene behind it, tinted with the panel colour.
const GLASS_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur = 3.2;
uniform float tint_mix = 0.62;
void fragment() {
	vec3 bg = textureLod(screen_tex, SCREEN_UV, blur).rgb;
	bg += textureLod(screen_tex, SCREEN_UV + vec2(0.004, 0.0), blur + 0.6).rgb;
	bg += textureLod(screen_tex, SCREEN_UV - vec2(0.0, 0.006), blur + 0.6).rgb;
	bg /= 3.0;
	COLOR = vec4(mix(bg * 0.9, COLOR.rgb, tint_mix), COLOR.a);
}
"""
const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float strength = 0.6;
void fragment() {
	vec2 c = UV - 0.5;
	float v = smoothstep(0.32, 0.86, length(c * vec2(1.0, 0.8)));
	float bottom = smoothstep(0.7, 1.0, UV.y) * 0.35;
	COLOR = vec4(0.0, 0.005, 0.02, clamp(v * strength + bottom, 0.0, 0.85));
}
"""
## Camera framing per menu section: [position, look-at]. The UI panel covers
## the right half of the screen, so the subject is kept left of centre.
const CAM_SHOTS := {
	"": [Vector3(0.9, 1.45, 5.0), Vector3(0.85, 1.0, -0.6)],
	"PLAY": [Vector3(2.6, 1.6, 5.4), Vector3(1.9, 1.1, -0.8)],
	"TRAINING": [Vector3(3.0, 2.4, 6.5), Vector3(2.2, 1.0, -1.0)],
	"MULTIPLAYER": [Vector3(4.2, 3.2, 7.0), Vector3(2.8, 1.4, -2.0)],
	"GAME MODES": [Vector3(-1.0, 4.5, 8.5), Vector3(2.8, 1.5, -4.0)],
	"TEAM SELECTION": [Vector3(2.8, 1.9, 6.3), Vector3(2.0, 1.1, -1.8)],
	"CHARACTER": [Vector3(0.9, 1.3, 4.3), Vector3(0.95, 1.0, 0.0)],
	"CUSTOMIZE LOOK": [Vector3(0.6, 1.6, 2.7), Vector3(0.6, 1.4, 0.0)],
	"REWARDS": [Vector3(0.8, 1.3, 3.5), Vector3(0.78, 1.1, 0.0)],
	"MAP SELECTION": [Vector3(-3.0, 6.0, 9.0), Vector3(3.5, 3.0, -12.0)],
	"MATCH RULES": [Vector3(2.6, 1.6, 5.4), Vector3(1.9, 1.1, -0.8)],
	"SETTINGS": [Vector3(5.0, 2.0, 4.5), Vector3(2.2, 1.6, -3.0)],
	"STATISTICS": [Vector3(-2.0, 2.2, 5.0), Vector3(1.8, 2.5, -8.0)],
}
const NAV_ICONS := {"PLAY": "play", "TRAINING": "target", "MULTIPLAYER": "globe", "GAME MODES": "grid", "TEAM SELECTION": "flag",
	"CHARACTER": "person", "REWARDS": "star", "MAP SELECTION": "map", "SETTINGS": "gear", "STATISTICS": "chart", "EXIT": "exit"}


func _ready() -> void:
	Audio.play_music("menu")
	Audio.play_ambience("amb_menu", -10.0)
	Audio.play_ambience_layer("")
	Audio.set_player_state(false, 1.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	_build_world()
	_build_ui()
	var open: String = Game.menu_open_panel
	Game.menu_open_panel = ""
	match open:
		"map": show_section("MAP SELECTION")
		"multiplayer": show_section("MULTIPLAYER")
		"play": show_section("PLAY")


# ================================================================= 3D world
func _build_world() -> void:
	var backdrop := BACKDROP.new()
	backdrop.bake_nav = false
	add_child(backdrop)
	_backdrop = backdrop
	camera = Camera3D.new()
	camera.fov = 48.0
	camera.position = Vector3(0.9, 1.45, 5.0)
	add_child(camera)
	camera.current = true
	# Cinematic look (Forward+ renderer): depth of field keeps the heroes sharp
	# against a soft background, screen-space reflections on the wet floor.
	_cam_attr = CameraAttributesPractical.new()
	_cam_attr.dof_blur_amount = 0.07
	_cam_attr.dof_blur_far_transition = 7.0
	camera.attributes = _cam_attr
	if backdrop.env:
		backdrop.env.ssr_max_steps = 56
		backdrop.env.ssr_fade_in = 0.15
		backdrop.env.ssr_fade_out = 2.0
		backdrop.env.ssr_depth_tolerance = 0.25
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
	_fx = MENU_FX.new()
	add_child(_fx)
	_fx.build()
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


## Effects that only the Forward+ renderer has, following the quality setting.
func _update_post() -> void:
	var rd := RenderingServer.get_rendering_device() != null
	var q := int(Settings.data.graphics.quality)
	if _cam_attr:
		_cam_attr.dof_blur_far_enabled = rd and q >= 1
		if _cam_attr.dof_blur_far_enabled and hero:
			_cam_attr.dof_blur_far_distance = camera.global_position.distance_to(hero.global_position) + 2.4
	if _backdrop and _backdrop.env:
		_backdrop.env.ssr_enabled = rd and q >= 2


func _glass(p: Control) -> void:
	if _glass_mat == null:
		_glass_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = GLASS_SHADER
		_glass_mat.shader = sh
	p.material = _glass_mat


func _refresh_characters() -> void:
	var team: int = Game.player_team
	hero.look = Game.look.duplicate()
	hero.build(Game.character, Game.team_color(team))
	hero.set_trim(Game.active_trim_id())
	mate.look = {"head": -1, "suit": 3, "visor": 1, "emblem": 2, "skin": 4}
	mate.build((Game.character + 1) % 4, Game.team_color(team))
	rival.look = {"head": 5, "suit": 5, "visor": 3, "emblem": 4, "skin": 2}
	rival.build((Game.character + 2) % 4, Game.team_color(1 - team))
	# Relaxed poses in the menu (no weapons pointed at the viewer);
	# in REWARDS the hero shows the chosen weapon skin.
	for c in [hero, mate, rival]:
		c.armed = false
	if current_section == "REWARDS":
		hero.armed = true
		hero.weapon_skin = Game.active_skin_id()
		hero.weapon_id = -1
		hero.set_weapon(_preview_weapon)


func _process(delta: float) -> void:
	_time += delta
	# Cinematic camera: glides to the framing of the open section, drifts
	# slowly and leans toward the mouse (parallax).
	var shot: Array = CAM_SHOTS.get(current_section, CAM_SHOTS[""])
	var k := 1.0 - exp(-2.2 * delta)
	_cam_pos = _cam_pos.lerp(shot[0], k)
	_cam_look = _cam_look.lerp(shot[1], k)
	var sway := Vector3(sin(_time * 0.12) * 0.5, sin(_time * 0.17) * 0.12, cos(_time * 0.1) * 0.3)
	var mouse := Vector2.ZERO
	var vp := get_viewport()
	if vp and not Settings.is_headless():
		var sz := vp.get_visible_rect().size
		mouse = (vp.get_mouse_position() / sz - Vector2(0.5, 0.5)) * 2.0
		mouse = mouse.clamp(Vector2(-1, -1), Vector2(1, 1))
	camera.position = _cam_pos + sway * 0.4 + Vector3(mouse.x * 0.2, -mouse.y * 0.1, 0)
	camera.look_at(_cam_look + sway * 0.15 + Vector3(mouse.x * 0.08, -mouse.y * 0.04, 0), Vector3.UP)
	_update_post()
	_animate_ui(delta)
	# Character animations
	if current_section == "CHARACTER" or current_section == "TEAM SELECTION":
		_hero_spin += delta * 0.6
	else:
		_hero_spin = lerp_angle(_hero_spin, sin(_time * 0.4) * 0.35, delta * 2.0)
	hero.rotation.y = PI + _hero_spin
	hero.turn_rate = 0.0
	var cycle := fmod(_time, 12.0)
	var e_rival := "victory" if cycle > 8.0 and cycle < 10.5 else ""
	var e_mate := "victory" if cycle > 2.0 and cycle < 4.0 else ""
	if e_mate == "victory" and _last_emote[0] != "victory" and _fx:
		_fx.burst(0)
	if e_rival == "victory" and _last_emote[1] != "victory" and _fx:
		_fx.burst(1)
	_last_emote = [e_mate, e_rival]
	rival.play_emote(e_rival)
	mate.play_emote(e_mate)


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
	# chromatic "glitch" copies (shown for a split second now and then)
	for gc: Color in [Color(0.1, 0.9, 1.0, 0.7), Color(1.0, 0.2, 0.35, 0.7)]:
		var gl := Label.new()
		gl.text = "CONFLICT"
		gl.add_theme_font_override("font", fv)
		gl.add_theme_font_size_override("font_size", 104)
		gl.add_theme_color_override("font_color", gc)
		gl.visible = false
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo.add_child(gl)
		_glitch.append(gl)
	logo_box.add_child(logo)
	_logo = logo
	# light sweep across the letters (clipped to the text)
	logo.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_logo_shine = ColorRect.new()
	var sh_mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment() { float d = abs(UV.x - 0.5) * 2.0; COLOR = vec4(1.0, 1.0, 1.0, (1.0 - d) * 0.85); }"
	sh_mat.shader = sh
	_logo_shine.material = sh_mat
	_logo_shine.size = Vector2(90, 220)
	_logo_shine.position = Vector2(-300, -40)
	_logo_shine.rotation = 0.35
	_logo_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.add_child(_logo_shine)
	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 12)
	logo_box.add_child(tag_row)
	var bar_l := ColorRect.new()
	bar_l.color = Game.team_color(0)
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
	bar_r.color = Game.team_color(1)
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
	# Navigation buttons: slanted plates with an index, an icon and a hover slide
	var nav := Control.new()
	nav.position = Vector2(80, 286)
	nav.size = Vector2(420, SECTIONS.size() * 58 + 20)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(nav)
	var y := 0.0
	for i in SECTIONS.size():
		var s: String = SECTIONS[i]
		var h := 66.0 if s == "PLAY" else 50.0
		var b := _nav_button(s, i, h)
		b.position = Vector2(0, y)
		nav.add_child(b)
		nav_buttons[s] = b
		y += h + 7.0
	# Summary of the current setup (bottom-left)
	summary_label = UIKit.label("", 17, UIKit.MUTED, true)
	summary_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	summary_label.position = Vector2(80, -100)
	summary_label.size = Vector2(900, 30)
	ui.add_child(summary_label)
	var ver := UIKit.label("v1.0  •  Godot 4  •  Press ESC to go back", 14, Color(0.5, 0.55, 0.62))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position = Vector2(80, -70)
	ver.size = Vector2(700, 24)
	ui.add_child(ver)
	# Right content area
	content_holder = Control.new()
	content_holder.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	content_holder.position = Vector2(-980, 0)
	content_holder.size = Vector2(940, 1080)
	content_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(content_holder)
	_build_daily_panel()
	_build_frame()
	_update_summary()
	# Gamepad: focus the first button so the D-pad / stick can navigate.
	if not Input.get_connected_joypads().is_empty():
		nav_buttons["PLAY"].grab_focus.call_deferred()
	Input.joy_connection_changed.connect(func(_d: int, connected: bool) -> void:
		if connected and is_inside_tree():
			nav_buttons["PLAY"].grab_focus())
	# Intro animation
	nav.modulate.a = 0.0
	logo_box.modulate.a = 0.0
	var t := create_tween().set_parallel(true)
	t.tween_property(logo_box, "modulate:a", 1.0, 0.8).set_delay(0.2)
	t.tween_property(nav, "modulate:a", 1.0, 0.8).set_delay(0.45)
	t.tween_property(nav, "position:x", 80.0, 0.6).from(40.0).set_delay(0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


var _daily_panel: Control


## Daily challenges card on the home screen (bottom right).
func _build_daily_panel() -> void:
	var p := UIKit.panel(Color(0.04, 0.06, 0.09, 0.82), 12, 18)
	p.add_theme_stylebox_override("panel", UIKit.box(Color(0.035, 0.05, 0.08, 1.0), 12, 1, Color(0.45, 0.75, 1.0, 0.3), 18))
	_glass(p)
	p.position = Vector2(1920 - 40 - 520, 1080 - 40 - 250)
	p.custom_minimum_size = Vector2(520, 0)
	ui.add_child(p)
	_daily_panel = p
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := UIKit.label("DAILY CHALLENGES", 18, Color(0.4, 1.0, 0.6), true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var left := DailyChallenges.seconds_left()
	head.add_child(UIKit.label(tr("new in %dh %02dm") % [left / 3600, (left % 3600) / 60], 13, UIKit.MUTED))
	for e in DailyChallenges.current():
		var c := DailyChallenges.def(String(e.id))
		if c.is_empty():
			continue
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		v.add_child(row)
		var h := HBoxContainer.new()
		row.add_child(h)
		var done: bool = e.done
		var l := UIKit.label(("✓  " if done else "") + DailyChallenges.text(String(e.id)), 15, Color(0.55, 1.0, 0.65) if done else UIKit.TEXT, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		h.add_child(l)
		h.add_child(UIKit.label("%d / %d   +%d XP" % [int(e.progress), int(c.target), int(c.xp)], 13, UIKit.GOLD if not done else UIKit.MUTED, true))
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 6)
		bar.show_percentage = false
		bar.max_value = float(c.target)
		bar.value = float(e.progress)
		bar.add_theme_stylebox_override("fill", UIKit.box(Color(0.4, 1.0, 0.6) if done else UIKit.ACCENT, 3, 0, Color.TRANSPARENT, 0))
		row.add_child(bar)


# ================================================================= menu styling
func _nav_button(s: String, index: int, h: float) -> Button:
	var play := s == "PLAY"
	var b := Button.new()
	b.text = s
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size = Vector2(400 if play else 380, h)
	b.custom_minimum_size = b.size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 30 if play else 22)
	var base_c := Color(0.06, 0.45, 0.62, 0.96) if play else Color(0.05, 0.07, 0.1, 0.72)
	var hover_c := Color(0.1, 0.6, 0.8, 0.98) if play else Color(0.08, 0.2, 0.28, 0.9)
	for st_name in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = base_c if st_name == "normal" else (hover_c if st_name != "focus" else Color(0, 0, 0, 0))
		sb.skew = Vector2(0.28, 0)
		sb.content_margin_left = 96 if not play else 104
		sb.corner_radius_top_right = 6
		sb.corner_radius_bottom_left = 6
		if st_name != "normal":
			sb.border_width_bottom = 3
			sb.border_color = UIKit.ACCENT if not play else Color(0.7, 0.95, 1.0)
		if play:
			sb.border_width_left = 0
			sb.shadow_color = Color(0.1, 0.7, 1.0, 0.45)
			sb.shadow_size = 14
		if st_name == "focus":
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_color = UIKit.ACCENT
		b.add_theme_stylebox_override(st_name, sb)
	b.add_theme_color_override("font_color", Color.WHITE if play else Color(0.88, 0.92, 0.98))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	# index number and vector icon
	var num := UIKit.label("%02d" % (index + 1), 13, Color(1, 1, 1, 0.45) if not play else Color(1, 1, 1, 0.8), true)
	num.position = Vector2(18, h * 0.5 - 9)
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(num)
	var ic := NavIcon.new()
	ic.kind = NAV_ICONS.get(s, "play")
	ic.position = Vector2(50, h * 0.5 - 13)
	ic.size = Vector2(26, 26)
	ic.color = Color.WHITE if play else UIKit.ACCENT
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	# selection bar on the left
	var bar := ColorRect.new()
	bar.name = "Bar"
	bar.color = UIKit.ACCENT
	bar.size = Vector2(5, h - 12)
	bar.position = Vector2(-14, 6)
	bar.visible = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bar)
	b.pressed.connect(show_section.bind(s))
	UIKit.fx(b)
	b.mouse_entered.connect(func() -> void:
		var t := b.create_tween().set_parallel(true)
		t.tween_property(b, "position:x", 16.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(ic, "rotation", 0.25, 0.16)
		ic.pivot_offset = Vector2(13, 13))
	b.mouse_exited.connect(func() -> void:
		var t := b.create_tween().set_parallel(true)
		t.tween_property(b, "position:x", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(ic, "rotation", 0.0, 0.22))
	if play:
		var glow := ColorRect.new()
		glow.name = "Glow"
		glow.color = Color(0.2, 0.8, 1.0, 0.0)
		glow.size = b.size + Vector2(24, 18)
		glow.position = Vector2(-12, -9)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.show_behind_parent = true
		b.add_child(glow)
	return b


## Small vector icons for the menu buttons.
class NavIcon extends Control:
	var kind := "play"
	var color := Color.WHITE

	func _draw() -> void:
		var c := Vector2(13, 13)
		var w := 2.2
		match kind:
			"play":
				draw_colored_polygon(PackedVector2Array([Vector2(6, 3), Vector2(22, 13), Vector2(6, 23)]), color)
			"target":
				draw_arc(c, 10, 0, TAU, 24, color, w)
				draw_arc(c, 5, 0, TAU, 16, color, w)
				draw_circle(c, 1.8, color)
			"globe":
				draw_arc(c, 10, 0, TAU, 24, color, w)
				draw_line(Vector2(3, 13), Vector2(23, 13), color, w)
				draw_arc(c, 10, -PI * 0.5, PI * 0.5, 12, color, 1.5)
				draw_line(Vector2(13, 3), Vector2(13, 23), color, 1.5)
			"grid":
				for gx in 2:
					for gy in 2:
						draw_rect(Rect2(3 + gx * 11, 3 + gy * 11, 9, 9), color, false, w)
			"flag":
				draw_line(Vector2(5, 3), Vector2(5, 24), color, w)
				draw_colored_polygon(PackedVector2Array([Vector2(6, 4), Vector2(22, 8), Vector2(6, 13)]), color)
			"person":
				draw_circle(Vector2(13, 8), 4.5, color)
				draw_arc(Vector2(13, 24), 9, PI, TAU, 16, color, w)
			"star":
				var pts := PackedVector2Array()
				for k in 10:
					var r := 11.0 if k % 2 == 0 else 4.8
					var a := -PI * 0.5 + k * PI / 5.0
					pts.append(c + Vector2(cos(a), sin(a)) * r)
				draw_colored_polygon(pts, color)
			"map":
				draw_polyline(PackedVector2Array([Vector2(3, 6), Vector2(10, 3), Vector2(16, 6), Vector2(23, 3), Vector2(23, 20), Vector2(16, 23), Vector2(10, 20), Vector2(3, 23), Vector2(3, 6)]), color, w)
				draw_line(Vector2(10, 3), Vector2(10, 20), color, 1.4)
				draw_line(Vector2(16, 6), Vector2(16, 23), color, 1.4)
			"gear":
				draw_arc(c, 6, 0, TAU, 16, color, 3.0)
				for k in 8:
					var a := k * TAU / 8.0
					draw_line(c + Vector2(cos(a), sin(a)) * 7.5, c + Vector2(cos(a), sin(a)) * 11.5, color, 3.0)
			"chart":
				draw_rect(Rect2(4, 14, 4, 9), color)
				draw_rect(Rect2(11, 8, 4, 15), color)
				draw_rect(Rect2(18, 4, 4, 19), color)
			"exit":
				draw_rect(Rect2(3, 3, 12, 20), color, false, w)
				draw_line(Vector2(10, 13), Vector2(24, 13), color, w)
				draw_colored_polygon(PackedVector2Array([Vector2(24, 13), Vector2(19, 8), Vector2(19, 18)]), color)


## HUD-like frame: corner brackets, faint scan lines and a news ticker.
func _build_frame() -> void:
	# soft vignette behind every menu element (keeps text readable, frames the scene)
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	var vsh := Shader.new()
	vsh.code = VIGNETTE_SHADER
	vm.shader = vsh
	vig.material = vm
	ui.add_child(vig)
	ui.move_child(vig, 0)
	var col := Color(UIKit.ACCENT.r, UIKit.ACCENT.g, UIKit.ACCENT.b, 0.55)
	for corner in 4:
		var x := 22.0 if corner % 2 == 0 else 1920.0 - 22.0
		var yy := 22.0 if corner < 2 else 1080.0 - 22.0
		var sx := 1.0 if corner % 2 == 0 else -1.0
		var sy := 1.0 if corner < 2 else -1.0
		var h1 := ColorRect.new()
		h1.color = col
		h1.size = Vector2(46, 3)
		h1.position = Vector2(x if sx > 0 else x - 46, yy if sy > 0 else yy - 3)
		h1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(h1)
		var v1 := ColorRect.new()
		v1.color = col
		v1.size = Vector2(3, 46)
		v1.position = Vector2(x if sx > 0 else x - 3, yy if sy > 0 else yy - 46)
		v1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(v1)
	# scan lines
	var img := Image.create(1, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.set_pixel(0, 0, Color(0, 0, 0, 0.18))
	var scan := TextureRect.new()
	scan.texture = ImageTexture.create_from_image(img)
	scan.stretch_mode = TextureRect.STRETCH_TILE
	scan.set_anchors_preset(Control.PRESET_FULL_RECT)
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan.modulate.a = 0.35
	ui.add_child(scan)
	# news ticker along the bottom edge
	var strip := Panel.new()
	strip.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.03, 0.05, 0.82), 0, 0, Color.TRANSPARENT, 0))
	strip.position = Vector2(0, 1080 - 34)
	strip.size = Vector2(1920, 34)
	strip.clip_contents = true
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(strip)
	var tag := UIKit.label("  " + tr("NEWS") + "  ", 14, Color(0.02, 0.03, 0.05), true)
	tag.add_theme_stylebox_override("normal", UIKit.box(UIKit.ACCENT, 0, 0, Color.TRANSPARENT, 6))
	tag.position = Vector2(0, 5)
	tag.z_index = 2
	strip.add_child(tag)
	_ticker_label = UIKit.label(_ticker_text(), 15, Color(0.82, 0.88, 0.95), true)
	_ticker_label.position = Vector2(1920, 7)
	strip.add_child(_ticker_label)
	_ticker_x = 1920.0


func _ticker_text() -> String:
	var parts: Array = []
	for e in DailyChallenges.current():
		if not bool(e.done):
			parts.append(tr("DAILY") + ": " + DailyChallenges.text(String(e.id)))
			break
	var li: Dictionary = Stats.level_info()
	parts.append(tr("LEVEL %d") % int(li.level) + " — " + tr("%d XP to the next level") % (int(li.need) - int(li.into)))
	parts.append(tr("Matches played: %d") % int(Stats.data.matches) + "  •  " + tr("Wins: %d") % int(Stats.data.wins))
	var tips := ["Tip: hold C to crouch — less spread and a smaller target.", "Tip: the Arc Caster jumps to a second opponent.",
		"Tip: Nova grenades fly in an arc — aim a little higher at long range.", "Tip: press F to inspect your weapon.",
		"Tip: Z / X / B give orders to your bot teammates.", "Tip: medals give bonus XP — try for SURVIVOR!",
		"Tip: unlock weapon skins in the REWARDS menu.", "Tip: in Capture the Flag your own flag must be home to score."]
	tips.shuffle()
	for k in 3:
		parts.append(tr(tips[k]))
	return "      •      ".join(parts)


func _animate_ui(delta: float) -> void:
	if _ticker_label:
		_ticker_x -= delta * 90.0
		if _ticker_x < -_ticker_label.size.x:
			_ticker_x = 1920.0
			_ticker_label.text = _ticker_text()
		_ticker_label.position.x = _ticker_x + 70.0
	if _logo_shine:
		var cyc := fmod(_time, 5.5)
		_logo_shine.position.x = -300.0 + cyc / 1.2 * 1300.0 if cyc < 1.2 else -300.0
	if not _glitch.is_empty():
		var g := fmod(_time, 6.3)
		var on := g > 6.0 or (g > 3.1 and g < 3.18)
		(_glitch[0] as Label).visible = on
		(_glitch[1] as Label).visible = on
		if on:
			(_glitch[0] as Label).position = Vector2(randf_range(-6, -2), randf_range(-2, 2))
			(_glitch[1] as Label).position = Vector2(randf_range(2, 6), randf_range(-2, 2))
	if nav_buttons.has("PLAY"):
		var glow: ColorRect = (nav_buttons["PLAY"] as Node).get_node_or_null("Glow")
		if glow:
			glow.color.a = 0.08 + (sin(_time * 3.0) * 0.5 + 0.5) * 0.14
	for k in nav_buttons.keys():
		var bar: Control = (nav_buttons[k] as Node).get_node_or_null("Bar")
		if bar:
			bar.visible = k == current_section


func _update_summary() -> void:
	var team_text: String = Game.TEAM_SHORT[Game.player_team] if Game.MODES[Game.mode].id != "free_for_all" else "SOLO"
	summary_label.text = "%s  •  %s  •  %s  •  %s  •  %d vs %d  •  %s" % [
		Game.get_mode().name, Game.get_map().name, tr(team_text), CharacterModel.VARIANTS[Game.character].name,
		Game.team_size, Game.team_size, tr(Game.DIFFICULTIES[Game.difficulty])]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _settings_panel and _settings_panel.is_rebinding():
			return
		if _confirm_layer:
			_close_confirm()
		elif current_section != "":
			show_section("")
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	Net.stop_discovery()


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
	if s != "MULTIPLAYER" or Net.is_online:
		Net.stop_discovery()
	if is_inside_tree() and s != current_section and not _quiet_switch:
		Audio.play("whoosh" if s != "" else "back", -8.0 if s != "" else -4.0)
	current_section = s
	_settings_panel = null
	if _daily_panel:
		_daily_panel.visible = s == ""
	if hero and (s == "REWARDS") != hero.armed:
		_refresh_characters.call_deferred()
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
	panel.add_theme_stylebox_override("panel", UIKit.box(Color(0.035, 0.05, 0.08, 1.0), 18, 1, Color(0.55, 0.8, 1.0, 1.0), 30))
	(panel.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(0.45, 0.75, 1.0, 0.35)
	_glass(panel)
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
		"MATCH RULES": _build_rules(v)
		"CUSTOMIZE LOOK": _build_customize(v)
		"MULTIPLAYER": _build_multiplayer(v)
		"GAME MODES": _build_modes(v)
		"TEAM SELECTION": _build_teams(v)
		"CHARACTER": _build_characters(v)
		"MAP SELECTION": _build_maps(v)
		"SETTINGS": _build_settings(v)
		"REWARDS":
			var sc2 := ScrollContainer.new()
			sc2.custom_minimum_size = Vector2(0, 780)
			sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			v.add_child(sc2)
			var inner2 := VBoxContainer.new()
			inner2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			inner2.add_theme_constant_override("separation", 12)
			sc2.add_child(inner2)
			_build_rewards(inner2)
		"STATISTICS":
			var sc := ScrollContainer.new()
			sc.custom_minimum_size = Vector2(0, 760)
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			v.add_child(sc)
			var inner := VBoxContainer.new()
			inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			inner.add_theme_constant_override("separation", 12)
			sc.add_child(inner)
			_build_stats(inner)
	# long single-line texts wrap instead of stretching the panel off screen
	for lb in v.find_children("*", "Label", true, false):
		var l := lb as Label
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF and not l.clip_text and l.get_parent() is VBoxContainer and l.text.length() > 50:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = maxf(l.custom_minimum_size.x, 300.0)
	current_panel = panel
	# children appear one after another
	var kids := v.get_children()
	for ci in kids.size():
		var c: CanvasItem = kids[ci]
		c.modulate.a = 0.0
		var ct := c.create_tween()
		ct.tween_interval(0.08 + ci * 0.045)
		ct.tween_property(c, "modulate:a", 1.0, 0.22)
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
	_quiet_switch = true
	show_section(s)
	_quiet_switch = false


# ---------------------------------------------------------------- shared widgets
func _card(title: String, body: String, selected: bool, accent: Color, cb: Callable, min_size := Vector2(420, 150)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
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
		val.text = tr("%d vs %d   (%d bots)") % [Game.team_size, Game.team_size, Game.team_size * 2 - 1]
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
	var rules_row := HBoxContainer.new()
	v.add_child(rules_row)
	var rl := UIKit.label(_rules_summary(), 16, UIKit.MUTED, true)
	rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules_row.add_child(rl)
	rules_row.add_child(UIKit.button("MATCH RULES", show_section.bind("MATCH RULES"), Vector2(220, 46)))
	v.add_child(UIKit.spacer(4))
	var start := UIKit.button("START MATCH", _start_match, Vector2(0, 76))
	start.add_theme_font_size_override("font_size", 32)
	start.add_theme_stylebox_override("normal", UIKit.box(Color(0.05, 0.55, 0.75, 0.98), 10, 2, UIKit.ACCENT, 18))
	start.add_theme_stylebox_override("hover", UIKit.box(Color(0.1, 0.65, 0.88, 1.0), 10, 3, Color.WHITE, 18))
	v.add_child(start)
	v.add_child(UIKit.label("WASD move • Shift sprint • Space jump • C crouch • LMB fire • R reload • 1-5 weapon • V camera • Esc pause", 15, UIKit.MUTED))


func _rules_summary() -> String:
	return "%s  •  %s  •  %s  •  %s  •  %s  •  %s" % [
		tr(Game.RULE_TIME_NAMES[int(Game.rule("time"))]), tr(Game.RULE_TARGET_NAMES[int(Game.rule("target"))]),
		tr(Game.RULE_WEAPON_NAMES[int(Game.rule("weapons"))]), tr("BONUSES ON") if Game.rule("pickups") else tr("BONUSES OFF"),
		tr(Game.TIME_OF_DAY_NAMES[int(Game.rule("time_of_day"))]), tr(Game.WEATHER_NAMES[int(Game.rule("weather"))])]


# ---------------------------------------------------------------- MULTIPLAYER
var _mp_status: Label
var _mp_list: VBoxContainer


func _build_multiplayer(v: VBoxContainer) -> void:
	_mp_status = null
	_mp_code = null
	_mp_notice = UIKit.label("", 17, Color(1, 0.6, 0.4), true)
	_mp_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Game.menu_notice != "":
		_mp_notice.text = tr(Game.menu_notice)
		Game.menu_notice = ""
	if not Net.is_online:
		var intro := UIKit.label("Play with friends anywhere — different networks, different devices. Create an online room and send your friends the code.\nThe host's game runs the match and fills empty slots with bots.", 16, UIKit.MUTED)
		intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		intro.custom_minimum_size = Vector2(600, 0)
		v.add_child(intro)
		v.add_child(_mp_notice)
		var nh := HBoxContainer.new()
		v.add_child(nh)
		var nl := UIKit.label("YOUR NAME", 18, UIKit.TEXT, true)
		nl.custom_minimum_size = Vector2(200, 0)
		nh.add_child(nl)
		var name_edit := LineEdit.new()
		name_edit.text = Net.my_name
		name_edit.max_length = 16
		name_edit.custom_minimum_size = Vector2(360, 44)
		name_edit.text_changed.connect(func(t: String) -> void: Net.my_name = t if t.strip_edges() != "" else "Player")
		nh.add_child(name_edit)
		# ---- ONLINE (internet, room code)
		v.add_child(UIKit.label("ONLINE — OVER THE INTERNET", 20, UIKit.ACCENT, true))
		var oh := HBoxContainer.new()
		oh.add_theme_constant_override("separation", 12)
		v.add_child(oh)
		var host_btn := UIKit.button("CREATE ONLINE ROOM", func() -> void:
			if Net.host_online():
				_refresh_section(), Vector2(330, 62))
		host_btn.add_theme_stylebox_override("normal", UIKit.box(Color(0.05, 0.55, 0.75, 0.98), 10, 2, UIKit.ACCENT, 18))
		oh.add_child(host_btn)
		var code_edit := LineEdit.new()
		code_edit.placeholder_text = tr("CODE")
		code_edit.max_length = 6
		code_edit.custom_minimum_size = Vector2(150, 62)
		code_edit.add_theme_font_size_override("font_size", 28)
		code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		code_edit.text_changed.connect(func(t: String) -> void:
			var up := t.to_upper()
			if up != t:
				var c := code_edit.caret_column
				code_edit.text = up
				code_edit.caret_column = c)
		oh.add_child(code_edit)
		var join_code := func() -> void:
			if Net.join_code(code_edit.text):
				_refresh_section()
		code_edit.text_submitted.connect(func(_t: String) -> void: join_code.call())
		oh.add_child(UIKit.button("JOIN BY CODE", join_code, Vector2(220, 62)))
		var rh := HBoxContainer.new()
		v.add_child(rh)
		var rl := UIKit.label("OPEN ROOMS", 18, UIKit.TEXT, true)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		rh.add_child(UIKit.button("REFRESH", func() -> void: Net.refresh_rooms(), Vector2(160, 40)))
		_room_list = VBoxContainer.new()
		_room_list.add_theme_constant_override("separation", 6)
		v.add_child(_room_list)
		if not Net.rooms_changed.is_connected(_fill_rooms):
			Net.rooms_changed.connect(_fill_rooms)
		Net.refresh_rooms()
		_fill_rooms()
		# ---- LAN (same network, Windows version)
		if Net.available():
			v.add_child(UIKit.label("SAME NETWORK (LAN) OR BY IP", 18, UIKit.TEXT, true))
			var jh := HBoxContainer.new()
			jh.add_theme_constant_override("separation", 12)
			v.add_child(jh)
			jh.add_child(UIKit.button("HOST LAN GAME", func() -> void:
				if Net.host():
					_refresh_section(), Vector2(260, 50)))
			var ip_edit := LineEdit.new()
			ip_edit.placeholder_text = "Host IP, e.g. 192.168.1.20"
			ip_edit.text = "127.0.0.1"
			ip_edit.custom_minimum_size = Vector2(180, 50)
			ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			jh.add_child(ip_edit)
			jh.add_child(UIKit.button("JOIN", func() -> void:
				if Net.join(ip_edit.text):
					_refresh_section(), Vector2(140, 50)))
			_lan_list = VBoxContainer.new()
			_lan_list.add_theme_constant_override("separation", 6)
			v.add_child(_lan_list)
			Net.start_discovery()
			if not Net.servers_changed.is_connected(_fill_lan):
				Net.servers_changed.connect(_fill_lan)
			_fill_lan()
		# ---- advanced: which online server to use
		var sh := HBoxContainer.new()
		v.add_child(sh)
		var sl := UIKit.label("ONLINE SERVER", 13, UIKit.MUTED, true)
		sl.custom_minimum_size = Vector2(150, 0)
		sh.add_child(sl)
		var srv := LineEdit.new()
		srv.text = Net.relay_url()
		srv.add_theme_font_size_override("font_size", 13)
		srv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh.add_child(srv)
		sh.add_child(UIKit.button("SAVE", func() -> void:
			Net.set_relay_url("" if srv.text.strip_edges() == Net.DEFAULT_RELAY else srv.text)
			Net.refresh_rooms(), Vector2(100, 36)))
	else:
		_mp_status = UIKit.label("", 17, UIKit.ACCENT, true)
		_mp_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(_mp_status)
		if Net.transport == "online":
			var ch := HBoxContainer.new()
			ch.add_theme_constant_override("separation", 16)
			v.add_child(ch)
			_mp_code = UIKit.label("", 54, UIKit.GOLD, true)
			ch.add_child(_mp_code)
			var copy := UIKit.button("COPY CODE", func() -> void:
				if Net.room_code != "":
					DisplayServer.clipboard_set(Net.room_code)
					Audio.play("pickup", -6.0), Vector2(200, 50))
			copy.name = "CopyCode"
			ch.add_child(copy)
			_update_code_label()
		elif Net.is_host:
			_mp_status.text = tr("HOSTING — friends join with IP %s") % Net.local_ip()
		v.add_child(UIKit.label("PLAYERS IN LOBBY", 18, UIKit.TEXT, true))
		_mp_list = VBoxContainer.new()
		v.add_child(_mp_list)
		_fill_lobby()
		var bh := HBoxContainer.new()
		v.add_child(bh)
		_build_chat(v)
		bh.add_child(UIKit.button("SWITCH TEAM", func() -> void: Net.switch_team(), Vector2(220, 52)))
		bh.add_child(UIKit.button("LEAVE", func() -> void:
			Net.leave()
			_refresh_section(), Vector2(160, 52)))
		if Net.is_host:
			v.add_child(UIKit.label(tr("Match: %s  •  %s  •  %d vs %d  •  bots %s") % [Game.get_mode().name, Game.get_map().name, Game.team_size, Game.team_size, tr(Game.DIFFICULTIES[Game.difficulty])], 16, UIKit.MUTED, true))
			var st := UIKit.button("START ONLINE MATCH", func() -> void: Net.start_match(), Vector2(0, 70))
			st.add_theme_font_size_override("font_size", 28)
			st.add_theme_stylebox_override("normal", UIKit.box(Color(0.05, 0.55, 0.75, 0.98), 10, 2, UIKit.ACCENT, 18))
			v.add_child(st)
			v.add_child(UIKit.label("Change mode, map, team size and rules in PLAY / GAME MODES / MAP SELECTION before starting.", 14, UIKit.MUTED))
		else:
			v.add_child(UIKit.label("Waiting for the host to start the match…", 17, UIKit.MUTED, true))
	if not Net.lobby_changed.is_connected(_on_lobby_changed):
		Net.lobby_changed.connect(_on_lobby_changed)
		Net.status_changed.connect(_on_net_status)


var _lan_list: VBoxContainer
var _chat_box: VBoxContainer
var _room_list: VBoxContainer
var _quiet_switch := false
var _mp_code: Label
var _mp_notice: Label


func _update_code_label() -> void:
	if _mp_code == null or not is_instance_valid(_mp_code):
		return
	if Net.room_code == "":
		_mp_code.text = tr("CONNECTING…")
		_mp_code.add_theme_font_size_override("font_size", 30)
		if _mp_status and is_instance_valid(_mp_status) and _mp_status.text == "":
			_mp_status.text = tr("Connecting to the online server… (the first time it can take up to a minute)")
	else:
		_mp_code.text = Net.room_code if Net.is_host else tr("ROOM %s") % Net.room_code
		_mp_code.add_theme_font_size_override("font_size", 54 if Net.is_host else 34)
		if Net.is_host and _mp_status and is_instance_valid(_mp_status):
			_mp_status.text = tr("ROOM CODE — send it to your friends. They choose JOIN BY CODE.")


func _fill_rooms() -> void:
	if _room_list == null or not is_instance_valid(_room_list):
		return
	for c in _room_list.get_children():
		c.queue_free()
	if Net.rooms_error == "…":
		_room_list.add_child(UIKit.label("Contacting the online server… (it may take up to a minute to wake up)", 15, UIKit.MUTED))
		return
	if Net.rooms_error != "":
		_room_list.add_child(UIKit.label(Net.rooms_error, 15, Color(1, 0.6, 0.4)))
		return
	var shown := 0
	for r in Net.rooms:
		if String(r.get("state", "lobby")) != "lobby":
			continue
		shown += 1
		var h := HBoxContainer.new()
		_room_list.add_child(h)
		var l := UIKit.label("%s   •   %s   •   %s   •   %d/%d   [%s]" % [String(r.get("name", "?")), String(r.get("mode", "")), String(r.get("map", "")),
			int(r.get("players", 1)), int(r.get("max", 10)), String(r.get("code", ""))], 16, UIKit.TEXT, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		h.add_child(l)
		var code := String(r.get("code", ""))
		h.add_child(UIKit.button("JOIN", func() -> void:
			if Net.join_code(code):
				_refresh_section(), Vector2(140, 44)))
	if shown == 0:
		_room_list.add_child(UIKit.label("No open rooms right now. Create one!", 15, UIKit.MUTED))


func _fill_lan() -> void:
	if _lan_list == null or not is_instance_valid(_lan_list):
		return
	for c in _lan_list.get_children():
		c.queue_free()
	if Net.servers.is_empty():
		_lan_list.add_child(UIKit.label("Searching… no games found yet.", 15, UIKit.MUTED))
		return
	for ip in Net.servers.keys():
		var s: Dictionary = Net.servers[ip]
		var h := HBoxContainer.new()
		_lan_list.add_child(h)
		var l := UIKit.label("%s   •   %s   •   %s   •   %d %s   (%s)" % [String(s.get("name", "?")), String(s.get("mode", "")), String(s.get("map", "")),
			int(s.get("players", 1)), tr("players"), tr(String(s.get("state", "lobby")).to_upper())], 16, UIKit.TEXT, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		h.add_child(l)
		var port := int(s.get("port", Net.DEFAULT_PORT))
		var target_ip: String = ip
		h.add_child(UIKit.button("JOIN", func() -> void:
			if Net.join(target_ip, port):
				_refresh_section(), Vector2(140, 44)))


func _build_chat(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("CHAT", 16, UIKit.TEXT, true))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 130)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_chat_box = VBoxContainer.new()
	_chat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_chat_box)
	for e in Net.chat_log:
		_add_chat_line(e[0], e[1], e[2])
	var h := HBoxContainer.new()
	v.add_child(h)
	var edit := LineEdit.new()
	edit.placeholder_text = tr("Type a message…")
	edit.max_length = 120
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size = Vector2(0, 44)
	h.add_child(edit)
	var send := func() -> void:
		Net.send_chat(edit.text)
		edit.text = ""
	edit.text_submitted.connect(func(_t: String) -> void: send.call())
	h.add_child(UIKit.button("SEND", send, Vector2(120, 44)))
	if not Net.chat_received.is_connected(_on_chat):
		Net.chat_received.connect(_on_chat)


func _add_chat_line(sender: String, text: String, c: Color) -> void:
	if _chat_box == null or not is_instance_valid(_chat_box):
		return
	var l := UIKit.label("%s: %s" % [sender, text], 15, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chat_box.add_child(l)
	while _chat_box.get_child_count() > 30:
		_chat_box.get_child(0).free()
	var sc := _chat_box.get_parent() as ScrollContainer
	if sc:
		await get_tree().process_frame
		if is_instance_valid(sc):
			sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)


func _on_chat(sender: String, text: String, c: Color) -> void:
	_add_chat_line(sender, text, c)


func _fill_lobby() -> void:
	if _mp_list == null or not is_instance_valid(_mp_list):
		return
	for c in _mp_list.get_children():
		c.queue_free()
	for id in Net.players.keys():
		var p: Dictionary = Net.players[id]
		var t := clampi(int(p.team), 0, 1)
		var me: bool = int(id) == Net.my_id()
		var l := UIKit.label("%s%s   —   %s%s" % [p.name, "  (YOU)" if me else "", Game.TEAM_SHORT[t], "  •  HOST" if int(id) == 1 else ""], 20, Game.team_color(t).lightened(0.3), me)
		_mp_list.add_child(l)


func _on_lobby_changed() -> void:
	if current_section == "MULTIPLAYER" and is_inside_tree():
		if Net.is_online and (_mp_list == null or not is_instance_valid(_mp_list)):
			_refresh_section()
		elif not Net.is_online and _mp_list != null and is_instance_valid(_mp_list):
			_refresh_section()
		else:
			_fill_lobby()
			_update_code_label()


func _on_net_status(text: String) -> void:
	if not Net.is_online:
		if _mp_notice and is_instance_valid(_mp_notice) and _mp_notice.is_inside_tree() and not _mp_notice.is_queued_for_deletion():
			_mp_notice.text = tr(text)
		elif current_section == "MULTIPLAYER" and is_inside_tree():
			Game.menu_notice = text
			_refresh_section.call_deferred()
		return
	if _mp_status and is_instance_valid(_mp_status):
		_mp_status.text = tr(text)
		_update_code_label()
	elif current_section == "MULTIPLAYER" and is_inside_tree():
		Game.menu_notice = text
		_refresh_section()


# ---------------------------------------------------------------- MATCH RULES
func _build_rules(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("Customise the next match. Settings are remembered.", 18, UIKit.MUTED))
	var rows := [
		["MATCH TIME", "time", Game.RULE_TIME_NAMES],
		["SCORE TARGET", "target", Game.RULE_TARGET_NAMES],
		["WEAPONS", "weapons", Game.RULE_WEAPON_NAMES],
		["RESPAWN DELAY", "respawn", Game.RULE_RESPAWN_NAMES],
		["TIME OF DAY", "time_of_day", Game.TIME_OF_DAY_NAMES],
		["WEATHER", "weather", Game.WEATHER_NAMES],
	]
	for r in rows:
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(0, 50)
		v.add_child(h)
		var l := UIKit.label(r[0], 18, UIKit.TEXT, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		var o := OptionButton.new()
		for item in r[2]:
			o.add_item(item)
		o.select(int(Game.rule(r[1])))
		o.custom_minimum_size = Vector2(360, 44)
		var key: String = r[1]
		o.item_selected.connect(func(i: int) -> void:
			Game.set_rule(key, i)
			_update_summary())
		h.add_child(o)
	var hp := HBoxContainer.new()
	hp.custom_minimum_size = Vector2(0, 50)
	v.add_child(hp)
	var pl := UIKit.label("BONUSES ON THE MAP", 18, UIKit.TEXT, true)
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp.add_child(pl)
	var cb := CheckButton.new()
	cb.button_pressed = bool(Game.rule("pickups"))
	cb.text = "ON" if cb.button_pressed else "OFF"
	cb.toggled.connect(func(on: bool) -> void:
		Game.set_rule("pickups", on)
		cb.text = "ON" if on else "OFF")
	hp.add_child(cb)
	var h2 := HBoxContainer.new()
	v.add_child(h2)
	h2.add_child(UIKit.button("RESET RULES", func() -> void:
		Settings.data.rules = Settings._defaults().rules
		Settings.save_settings()
		_refresh_section(), Vector2(220, 50)))
	var back := UIKit.button("BACK TO PLAY", show_section.bind("PLAY"), Vector2(0, 50))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(back)


func _start_match() -> void:
	Game.start_match()


# ---------------------------------------------------------------- TRAINING
func _build_training(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("A guided tutorial on the BASE map. Learn every control step by step.", 18, UIKit.MUTED))
	var steps := preload("res://scripts/gameplay/modes/training_mode.gd").STEPS
	var g := _grid(v, 2)
	for i in steps.size():
		var row := UIKit.label("%2d.  %s" % [i + 1, tr(steps[i].title)], 19, Color.WHITE, true)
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
		g.add_child(_card(md.name, tr(md.desc) + "\n" + tr(md.rules), i == Game.mode, UIKit.ACCENT, func() -> void:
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
		var c: Color = Game.team_color(t)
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
		g.add_child(_card(cv.name, cv.desc, i == Game.character, Game.team_color(Game.player_team), func() -> void:
			Game.character = i
			Game.save_selection()
			_refresh_characters()
			_update_summary()
			_refresh_section(), Vector2(430, 130)))
	v.add_child(UIKit.label("All characters have identical abilities — the choice is cosmetic.", 15, UIKit.MUTED))
	var cl := UIKit.button("CUSTOMIZE LOOK", show_section.bind("CUSTOMIZE LOOK"), Vector2(0, 52))
	cl.add_theme_stylebox_override("normal", UIKit.box(Color(0.06, 0.42, 0.58, 0.95), 8, 2, UIKit.ACCENT, 18))
	v.add_child(cl)
	# Accent trims unlocked by level
	v.add_child(UIKit.label(tr("ACCENT TRIM  —  your level: %d") % Stats.level(), 18, UIKit.TEXT, true))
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


# ---------------------------------------------------------------- REWARDS
var _preview_weapon := 0


func _build_rewards(v: VBoxContainer) -> void:
	var li: Dictionary = Stats.level_info()
	v.add_child(UIKit.label(tr("LEVEL %d") % int(li.level) + "  •  " + Stats.title() + "  •  %d / %d XP" % [int(li.into), int(li.need)], 20, UIKit.GOLD, true))
	# Level road: what every level unlocks
	v.add_child(UIKit.label("LEVEL ROAD", 18, UIKit.TEXT, true))
	var road := HBoxContainer.new()
	road.add_theme_constant_override("separation", 4)
	v.add_child(road)
	var by_level := {}
	for t in Game.TRIMS:
		if int(t.level) > 1:
			by_level[int(t.level)] = by_level.get(int(t.level), []) + [tr("TRIM") + " " + tr(String(t.name))]
	for s in Rewards.SKINS:
		if String(s.type) == "level" and int(s.value) > 1:
			by_level[int(s.value)] = by_level.get(int(s.value), []) + [tr("SKIN") + " " + tr(String(s.name))]
	for t in Game.TITLES:
		if int(t.level) > 1:
			by_level[int(t.level)] = by_level.get(int(t.level), []) + [tr(String(t.name))]
	var levels: Array = by_level.keys()
	levels.sort()
	for lv: int in levels:
		var got := Stats.level() >= lv
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", UIKit.box(Color(0.1, 0.13, 0.1, 0.95) if got else Color(0.08, 0.09, 0.12, 0.95), 8, 2, UIKit.GOLD if got else Color(1, 1, 1, 0.1), 8))
		cell.custom_minimum_size = Vector2(98, 92)
		var cv := VBoxContainer.new()
		cell.add_child(cv)
		cv.add_child(UIKit.label(("✓ " if got else "") + "LVL %d" % lv, 15, UIKit.GOLD if got else UIKit.MUTED, true))
		for txt in by_level[lv]:
			var l := UIKit.label(String(txt), 11, UIKit.TEXT if got else UIKit.MUTED)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(84, 0)
			cv.add_child(l)
		road.add_child(cell)
	# Weapon skins
	var head := HBoxContainer.new()
	v.add_child(head)
	var hl := UIKit.label("WEAPON SKIN", 18, UIKit.TEXT, true)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	head.add_child(UIKit.label(tr("Preview:"), 14, UIKit.MUTED))
	for wi in Weapons.DEFS.size():
		var pb := UIKit.button(str(wi + 1), func() -> void:
			_preview_weapon = wi
			_refresh_characters(), Vector2(40, 36))
		head.add_child(pb)
	var g := _grid(v, 4)
	for i in Rewards.SKINS.size():
		var sk: Dictionary = Rewards.SKINS[i]
		var unlocked := Rewards.is_unlocked(i)
		var selected := Game.active_skin_id() == String(sk.id)
		var body := tr(String(sk.desc)) + "\n" + (tr("UNLOCKED") if unlocked else Rewards.unlock_text(i))
		var card := _card(tr(String(sk.name)), body, selected, UIKit.ACCENT if unlocked else Color(0.4, 0.4, 0.45), func() -> void:
			if Rewards.is_unlocked(i):
				Game.weapon_skin = String(Rewards.SKINS[i].id)
				Game.save_selection()
				_refresh_characters()
				_refresh_section()
				Audio.play("unlock", -6.0)
			else:
				Audio.play("locked", -4.0), Vector2(205, 168))
		card.modulate = Color(1, 1, 1, 1) if unlocked else Color(0.75, 0.75, 0.8, 1)
		# compact card: smaller fonts, the border already marks the selected skin
		var labels := card.find_children("*", "Label", true, false)
		for li2 in labels.size():
			var lb: Label = labels[li2]
			if lb.text == "SELECTED" or lb.text == tr("SELECTED"):
				lb.visible = false
			elif li2 == 0:
				lb.add_theme_font_size_override("font_size", 20)
			else:
				lb.add_theme_font_size_override("font_size", 14)
		g.add_child(card)
	# Medals collection
	v.add_child(UIKit.label(tr("MEDALS  (%d earned)") % int(Stats.data.get("medals_total", 0)), 18, UIKit.TEXT, true))
	var mg := _grid(v, 3)
	for md in Rewards.MEDALS:
		var n := int((Stats.data.get("medals", {}) as Dictionary).get(md.id, 0))
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UIKit.box(Color(0.16, 0.12, 0.03, 0.95) if n > 0 else Color(0.08, 0.09, 0.12, 0.95), 10, 2, UIKit.GOLD if n > 0 else Color(1, 1, 1, 0.08), 10))
		chip.custom_minimum_size = Vector2(286, 64)
		var cv2 := VBoxContainer.new()
		chip.add_child(cv2)
		cv2.add_child(UIKit.label("%s   x%d   +%d XP" % [tr(String(md.name)), n, int(md.xp)], 15, UIKit.GOLD if n > 0 else UIKit.MUTED, true))
		var dl := UIKit.label(tr(String(md.desc)), 12, UIKit.MUTED)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(266, 0)
		cv2.add_child(dl)
		mg.add_child(chip)


# ---------------------------------------------------------------- CUSTOMIZE LOOK
func _build_customize(v: VBoxContainer) -> void:
	var intro := UIKit.label("Headgear, suit colours, visor glow, chest emblem and skin tone. Team colours stay the same so everyone can tell the teams apart.", 16, UIKit.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(860, 0)
	v.add_child(intro)
	var rows := [
		["HEADGEAR", "head", CharacterModel.HEADGEAR, -1],
		["SUIT", "suit", CharacterModel.SUITS.map(func(x): return x.name), 0],
		["VISOR / GOGGLES GLOW", "visor", CharacterModel.VISORS.map(func(x): return x.name), 0],
		["CHEST EMBLEM", "emblem", CharacterModel.EMBLEMS, 0],
		["SKIN TONE", "skin", CharacterModel.SKIN_NAMES, 0],
	]
	for r in rows:
		var key: String = r[1]
		var names: Array = r[2]
		var offset: int = r[3]
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		var l := UIKit.label(r[0], 18, UIKit.TEXT, true)
		l.custom_minimum_size = Vector2(380, 0)
		h.add_child(l)
		var val := UIKit.label(tr(String(names[int(Game.look[key]) - offset])), 18, UIKit.ACCENT, true)
		val.custom_minimum_size = Vector2(300, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var step := func(d: int) -> void:
			var n := names.size()
			var idx := posmod(int(Game.look[key]) - offset + d, n)
			Game.look[key] = idx + offset
			val.text = tr(String(names[idx]))
			Game.save_selection()
			_refresh_characters()
		h.add_child(UIKit.button("◀", step.bind(-1), Vector2(56, 48)))
		h.add_child(val)
		h.add_child(UIKit.button("▶", step.bind(1), Vector2(56, 48)))
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	v.add_child(bh)
	bh.add_child(UIKit.button("RANDOMIZE", func() -> void:
		Game.look = CharacterModel.random_look()
		Game.save_selection()
		_refresh_characters()
		_refresh_section(), Vector2(240, 52)))
	bh.add_child(UIKit.button("RESET LOOK", func() -> void:
		Game.look = CharacterModel.default_look()
		Game.save_selection()
		_refresh_characters()
		_refresh_section(), Vector2(240, 52)))
	bh.add_child(UIKit.button("BACK TO CHARACTER", show_section.bind("CHARACTER"), Vector2(330, 52)))


# ---------------------------------------------------------------- MAPS
func _build_maps(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("Five handcrafted arenas with their own layout and lighting.", 18, UIKit.MUTED))
	var g := _grid(v, 2)
	for i in Game.MAPS.size():
		var mp: Dictionary = Game.MAPS[i]
		var best := Stats.map_best(mp.id)
		var card := _card(mp.name, tr(mp.desc) + ("\n" + tr("Best score: %d") % best if best > 0 else ""), i == Game.map_index, mp.colors[1], func() -> void:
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
		vb.add_child(UIKit.label(tr("BEST %d") % Stats.map_best(mp.id), 22, Color.WHITE, true))
		vb.add_child(UIKit.label(tr("%d played") % played, 13, UIKit.MUTED))
		mg.add_child(p)
	var got := 0
	for a in Game.ACHIEVEMENTS:
		if Stats.has_achievement(a.id):
			got += 1
	v.add_child(UIKit.label(tr("ACHIEVEMENTS  %d / %d") % [got, Game.ACHIEVEMENTS.size()], 18, UIKit.TEXT, true))
	var ag := _grid(v, 4)
	for a in Game.ACHIEVEMENTS:
		var has := Stats.has_achievement(a.id)
		var ap := UIKit.panel(Color(0.12, 0.1, 0.03, 0.95) if has else Color(0.07, 0.08, 0.11, 0.9), 8, 10)
		ap.custom_minimum_size = Vector2(205, 64)
		ap.tooltip_text = a.desc
		var av := VBoxContainer.new()
		av.add_theme_constant_override("separation", 0)
		ap.add_child(av)
		av.add_child(UIKit.label(a.name, 14, UIKit.GOLD if has else Color(0.45, 0.48, 0.52), true))
		var dl := UIKit.label(tr(a.desc), 11, UIKit.MUTED if has else Color(0.38, 0.4, 0.44))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(185, 0)
		av.add_child(dl)
		ag.add_child(ap)
	v.add_child(UIKit.label(tr("Total play time: %s   •   Saved to %s") % [UIKit.format_time(float(d.play_time)), ProjectSettings.globalize_path(Stats.SAVE_PATH)], 14, UIKit.MUTED))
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
