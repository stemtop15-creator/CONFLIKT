extends Node
## Performance probe: plays a match with bots and reports timings.
##   godot --headless --path . res://tests/perf_test.tscn -- <map> <team_size> <seconds>

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var map_i := int(args[0]) if args.size() > 0 else 0
	var ts := int(args[1]) if args.size() > 1 else 5
	var secs := float(args[2]) if args.size() > 2 else 15.0
	Engine.max_fps = 0
	Game.map_index = map_i
	Game.mode = 0
	Game.team_size = ts
	Game.difficulty = 1
	Game.player_team = 0
	Game.duration_override = 300.0
	var g: Node = load(Game.GAME_SCENE).instantiate()
	add_child(g)
	while g.state == "countdown":
		await get_tree().process_frame
	for i in 60:
		await get_tree().process_frame
	if args.size() > 3 and args[3] == "census":
		var groups := {}
		for n in g.find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			var owner_kind := "other"
			var p: Node = gi
			while p and p != g:
				if p is Actor:
					owner_kind = "actor"
					break
				if p == g.map:
					owner_kind = "map"
					break
				p = p.get_parent()
			var key := "%s/%s/%s" % [owner_kind, gi.get_class(), "shadow" if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "noshadow"]
			var tris := 0
			if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
				var m: Mesh = (gi as MeshInstance3D).mesh
				for si in m.get_surface_count():
					var arr = m.surface_get_arrays(si)
					if arr.size() > 0 and arr[Mesh.ARRAY_INDEX] != null and arr[Mesh.ARRAY_INDEX].size() > 0:
						tris += arr[Mesh.ARRAY_INDEX].size() / 3
					elif arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
						tris += arr[Mesh.ARRAY_VERTEX].size() / 3
			var e: Array = groups.get(key, [0, 0, 0])
			e[0] += 1
			e[1] += tris
			e[2] += (gi as MeshInstance3D).mesh.get_surface_count() if gi is MeshInstance3D and (gi as MeshInstance3D).mesh else 1
			groups[key] = e
		for k in groups:
			print("CENSUS %-45s nodes=%5d surfaces=%5d tris=%7d" % [k, groups[k][0], groups[k][2], groups[k][1]])
		var lights := 0
		var shadow_lights := 0
		for l in g.find_children("*", "Light3D", true, false):
			lights += 1
			if (l as Light3D).shadow_enabled:
				shadow_lights += 1
		print("CENSUS lights=%d with_shadow=%d" % [lights, shadow_lights])
		get_tree().quit()
		return
	if args.size() > 3 and args[3] == "phases":
		for phase in ["base", "no_models", "no_hud", "no_bots", "no_map_proc"]:
			match phase:
				"no_models":
					for a in g.actors:
						a.model.set_process(false)
						a.model.set_physics_process(false)
				"no_hud":
					if g.hud:
						g.hud.process_mode = Node.PROCESS_MODE_DISABLED
				"no_bots":
					for a in g.actors:
						if a is BotActor:
							a.set_physics_process(false)
				"no_map_proc":
					for n in g.map.find_children("*", "", true, false):
						n.set_process(false)
						n.set_physics_process(false)
					g.map.set_process(false)
			var f := 0
			var p := 0.0
			var ph := 0.0
			var tt := Time.get_ticks_usec()
			while Time.get_ticks_usec() - tt < 5e6:
				await get_tree().process_frame
				f += 1
				p += Performance.get_monitor(Performance.TIME_PROCESS)
				ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			print("PHASE %-12s frame_ms=%.2f process_ms=%.2f physics_ms=%.2f" % [phase, (Time.get_ticks_usec() - tt) / 1000.0 / f, p / f * 1000.0, ph / f * 1000.0])
		get_tree().quit()
		return
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var proc := 0.0
	var phys := 0.0
	var worst := 0.0
	var last := t0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var fms := (now - last) / 1000.0
		worst = maxf(worst, fms)
		if fms > 8.0 and args.size() > 3 and args[3] == "spikes":
			print("SPIKE %.1f ms at t=%.2f s" % [fms, (now - t0) / 1e6])
		last = now
		frames += 1
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var dt := (Time.get_ticks_usec() - t0) / 1000.0 / frames
	print("PERF map=%d team=%d frames=%d avg_frame_ms=%.2f fps=%.0f process_ms=%.2f physics_ms=%.2f worst_ms=%.1f nodes=%d objects=%d draw_calls=%d prims=%d" % [
		map_i, ts, frames, dt, 1000.0 / dt, proc / frames * 1000.0, phys / frames * 1000.0, worst,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
