extends CanvasLayer
## End-of-match results: winner, final score, duration, per-participant table
## and the PLAY AGAIN / CHANGE MAP / MAIN MENU buttons.

var m: Node
var root: Control
var shown := false
var buttons: Dictionary = {}


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


func show_results(p_match: Node) -> void:
	m = p_match
	shown = true
	root = ColorRect.new()
	(root as ColorRect).color = Color(0.01, 0.02, 0.04, 0.72)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UIKit.theme()
	add_child(root)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := UIKit.panel(UIKit.PANEL, 18, 36)
	panel.custom_minimum_size = Vector2(1060, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var r: String = m.player_result
	var head_text := "VICTORY" if r == "win" else ("DEFEAT" if r == "loss" else "DRAW")
	if Game.training:
		head_text = "WELL DONE!"
	var head_col := Color(0.5, 1.0, 0.6) if r == "win" else (Color(1.0, 0.45, 0.4) if r == "loss" else Color(1, 0.85, 0.3))
	var head := UIKit.label(head_text, 64, head_col, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var win := UIKit.label(m.winner_text(), 26, Color.WHITE, true)
	win.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(win)
	var info := ""
	if m.is_ffa():
		info = tr("Your score: %d") % m.player.score + "   •   "
	else:
		info = "%s  %s  %s : %s  %s   •   " % [tr("Final score"), Game.TEAM_SHORT[0], m.mode.score_text(0), m.mode.score_text(1), Game.TEAM_SHORT[1]]
	info += tr("Duration %s") % UIKit.format_time(m.elapsed) + "   •   %s   •   %s   •   %s" % [m.mode.title, m.map_data().name, tr(Game.DIFFICULTIES[Game.difficulty])]
	var il := UIKit.label(info, 18, UIKit.MUTED, true)
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(il)
	v.add_child(UIKit.spacer(6))

	# Table
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 430)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	var headers := ["#", "NAME", "TEAM", "CHARACTER", "POINTS", "TAGS", "TAGGED"]
	for h in headers:
		var hl := UIKit.label(h, 15, UIKit.MUTED, true)
		if h == "NAME":
			hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(hl)
	var list: Array = m.sorted_actors()
	for i in list.size():
		var a: Actor = list[i]
		var is_me: bool = a == m.player
		var col: Color = Color.WHITE if is_me else a.team_color.lightened(0.35)
		var team_name: String = "SOLO" if m.is_ffa() else Game.TEAM_SHORT[a.team]
		var cells := [str(i + 1), a.display_name + ("  (YOU)" if is_me and a.display_name != "YOU" else ""), team_name, CharacterModel.VARIANTS[a.variant].name, str(a.score), str(a.tags), str(a.times_tagged)]
		for c in cells.size():
			var l := UIKit.label(cells[c], 19, col, is_me or c == 4)
			grid.add_child(l)
	v.add_child(UIKit.spacer(4))
	_build_xp(v)
	v.add_child(UIKit.spacer(8))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	if Net.is_online and Net.is_host:
		buttons.play_again = UIKit.button("PLAY AGAIN", func() -> void: Net.start_match(), Vector2(260, 58))
		buttons.change_map = UIKit.button("BACK TO LOBBY", func() -> void: Net.back_to_lobby(), Vector2(260, 58))
		buttons.main_menu = UIKit.button("CLOSE SERVER", func() -> void:
			Net.leave()
			Game.go_to_menu("multiplayer"), Vector2(260, 58))
	elif Net.is_online:
		buttons.play_again = UIKit.button("WAITING FOR HOST…", Callable(), Vector2(260, 58))
		buttons.play_again.disabled = true
		buttons.change_map = UIKit.button("STAY IN LOBBY", Callable(), Vector2(260, 58))
		buttons.change_map.disabled = true
		buttons.main_menu = UIKit.button("LEAVE", func() -> void:
			Net.leave()
			Game.go_to_menu("multiplayer"), Vector2(260, 58))
	else:
		buttons.play_again = UIKit.button("PLAY AGAIN", func() -> void: Game.start_match(), Vector2(260, 58))
		buttons.change_map = UIKit.button("CHANGE MAP", func() -> void: Game.go_to_menu("map"), Vector2(260, 58))
		buttons.main_menu = UIKit.button("MAIN MENU", func() -> void: Game.go_to_menu(), Vector2(260, 58))
	row.add_child(buttons.play_again)
	row.add_child(buttons.change_map)
	row.add_child(buttons.main_menu)
	if m.recorder and m.recorder.times.size() > 20:
		var row2 := HBoxContainer.new()
		row2.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row2)
		buttons.replay = UIKit.button("WATCH REPLAY", func() -> void: m.watch_replay(), Vector2(320, 46))
		row2.add_child(buttons.replay)
	if not Input.get_connected_joypads().is_empty():
		buttons.play_again.grab_focus.call_deferred()
	# Entrance animation
	root.modulate.a = 0.0
	panel.scale = Vector2.ONE * 0.94
	panel.pivot_offset = Vector2(530, 380)
	var t := create_tween().set_parallel(true)
	t.tween_property(root, "modulate:a", 1.0, 0.35)
	t.tween_property(panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## XP gained this match with an animated level bar, level-up and unlocks.
func _build_xp(v: VBoxContainer) -> void:
	var xr: Dictionary = m.xp_result
	if xr.is_empty():
		return
	var box := UIKit.panel(Color(0.07, 0.09, 0.13, 0.95), 10, 16)
	v.add_child(box)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	box.add_child(bv)
	var h := HBoxContainer.new()
	bv.add_child(h)
	var gained := UIKit.label("+%d XP" % int(xr.gained), 26, UIKit.GOLD, true)
	h.add_child(gained)
	var lvl := UIKit.label("", 20, Color.WHITE, true)
	lvl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(lvl)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 14)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("fill", UIKit.box(UIKit.GOLD, 5, 0, Color.TRANSPARENT, 0))
	bv.add_child(bar)
	var before: Dictionary = Stats.level_info(int(xr.xp_before))
	var after: Dictionary = Stats.level_info()
	lvl.text = tr("LEVEL %d") % int(after.level) + "  •  " + Stats.title()
	bar.max_value = float(before.need)
	bar.value = float(before.into)
	var t := create_tween()
	t.tween_interval(0.5)
	if int(after.level) > int(before.level):
		t.tween_property(bar, "value", float(before.need), 0.6)
		t.tween_callback(func() -> void:
			bar.max_value = float(after.need)
			bar.value = 0.0
			Audio.play("objective"))
	t.tween_property(bar, "value", float(after.into), 0.7)
	if int(xr.new_level) > int(xr.old_level):
		Audio.voice("level_up")
		Audio.play("level_up", -4.0)
		var up := UIKit.label(tr("LEVEL UP!  %d  >  %d") % [int(xr.old_level), int(xr.new_level)], 22, Color(0.5, 1.0, 0.6), true)
		bv.add_child(up)
	for u in xr.unlocked:
		bv.add_child(UIKit.label(tr("UNLOCKED: %s TRIM  (CHARACTER menu)") % u, 18, UIKit.ACCENT, true))
	if not m.medals_new.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		bv.add_child(flow)
		var k := 0
		for id in m.medals_new:
			var md := Rewards.medal(id)
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel", UIKit.box(Color(0.16, 0.12, 0.03, 0.95), 18, 2, UIKit.GOLD, 10))
			var cl := UIKit.label("%s  +%d XP" % [tr(String(md.name)), int(md.xp)], 16, UIKit.GOLD, true)
			chip.add_child(cl)
			chip.tooltip_text = tr(String(md.desc))
			flow.add_child(chip)
			chip.modulate.a = 0.0
			chip.pivot_offset = Vector2(60, 14)
			var ct := chip.create_tween()
			ct.tween_interval(0.9 + k * 0.25)
			ct.tween_callback(func() -> void: Audio.play("medal", -5.0))
			ct.tween_property(chip, "modulate:a", 1.0, 0.2)
			ct.parallel().tween_property(chip, "scale", Vector2.ONE, 0.3).from(Vector2.ONE * 1.4).set_trans(Tween.TRANS_BACK)
			k += 1
	for sk in m.skins_new:
		bv.add_child(UIKit.label(tr("NEW WEAPON SKIN: %s  (REWARDS menu)") % tr(String(sk)), 18, UIKit.ACCENT, true))
	for id in m.achievements_new:
		bv.add_child(UIKit.label(tr("ACHIEVEMENT: %s") % Game.achievement_name(id), 18, UIKit.GOLD, true))
	for d in m.daily_new:
		bv.add_child(UIKit.label(tr("DAILY CHALLENGE: %s  +%d XP") % [DailyChallenges.text(d.id), int(d.xp)], 17, Color(0.4, 1.0, 0.6), true))
