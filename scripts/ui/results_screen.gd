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
	var head_col := Color(0.5, 1.0, 0.6) if r == "win" else (Color(1.0, 0.45, 0.4) if r == "loss" else Color(1, 0.85, 0.3))
	var head := UIKit.label(head_text, 64, head_col, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var win := UIKit.label(m.winner_text(), 26, Color.WHITE, true)
	win.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(win)
	var info := ""
	if m.is_ffa():
		info = "Your score: %d   •   " % m.player.score
	else:
		info = "Final score  %s  %s : %s  %s   •   " % [Game.TEAM_SHORT[0], m.mode.score_text(0), m.mode.score_text(1), Game.TEAM_SHORT[1]]
	info += "Duration %s   •   %s   •   %s   •   %s" % [UIKit.format_time(m.elapsed), m.mode.title, Game.get_map().name, Game.DIFFICULTIES[Game.difficulty]]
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
	v.add_child(UIKit.spacer(8))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	buttons.play_again = UIKit.button("PLAY AGAIN", func() -> void: Game.start_match(), Vector2(260, 58))
	buttons.change_map = UIKit.button("CHANGE MAP", func() -> void: Game.go_to_menu("map"), Vector2(260, 58))
	buttons.main_menu = UIKit.button("MAIN MENU", func() -> void: Game.go_to_menu(), Vector2(260, 58))
	row.add_child(buttons.play_again)
	row.add_child(buttons.change_map)
	row.add_child(buttons.main_menu)
	# Entrance animation
	root.modulate.a = 0.0
	panel.scale = Vector2.ONE * 0.94
	panel.pivot_offset = Vector2(530, 380)
	var t := create_tween().set_parallel(true)
	t.tween_property(root, "modulate:a", 1.0, 0.35)
	t.tween_property(panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
