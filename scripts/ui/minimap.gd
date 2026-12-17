class_name Minimap
extends Control
## Top-down minimap: building footprints (pre-rendered once), zones and
## objectives, bonuses, teammates, spotted enemies and the player arrow.
## Enemies appear when they are close to the player, seen by a teammate bot,
## or have fired in the last 1.5 s.

const SIZE := 230
const SPOT_RANGE := 14.0

var m: Node
var _tex: ImageTexture
var _bounds: Rect2
var _redraw := 0.0


func setup(p_match: Node) -> void:
	m = p_match
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bounds = m.map.bounds
	_build_texture()


func _build_texture() -> void:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.06, 0.08, 0.11, 0.82))
	for r in m.map._solid_rects:
		var a := _to_map(Vector3(r.position.x, 0, r.position.y))
		var b := _to_map(Vector3(r.end.x, 0, r.end.y))
		var rect := Rect2i(Vector2i(a.floor()), Vector2i((b - a).ceil()).max(Vector2i.ONE))
		rect = rect.intersection(Rect2i(0, 0, SIZE, SIZE))
		if rect.size.x > 0 and rect.size.y > 0:
			img.fill_rect(rect, Color(0.36, 0.4, 0.47, 0.95))
	# Team spawn pads
	for t in 2:
		for p in m.map.spawns[t]:
			var q := _to_map(p)
			img.fill_rect(Rect2i(int(q.x) - 1, int(q.y) - 1, 3, 3), Color(Game.team_color(t), 0.55))
	_tex = ImageTexture.create_from_image(img)


func _to_map(p: Vector3) -> Vector2:
	return Vector2((p.x - _bounds.position.x) / _bounds.size.x * SIZE, (p.z - _bounds.position.y) / _bounds.size.y * SIZE)


func _process(delta: float) -> void:
	_redraw -= delta
	if _redraw <= 0.0:
		_redraw = 1.0 / 15.0
		queue_redraw()


func _is_spotted(e: Actor) -> bool:
	var p: Actor = m.player
	if e.global_position.distance_to(p.global_position) < SPOT_RANGE:
		return true
	if float(m.elapsed) - e.last_shot < 1.5:
		return true
	if not m.is_ffa():
		for a in m.actors:
			if a is BotActor and a.team == p.team and not a.is_out and a.seen_since.has(e):
				return true
	return false


func _draw() -> void:
	if m == null:
		return
	draw_texture(_tex, Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(1, 1, 1, 0.18), false, 2.0)
	var font := UIKit.font(true)
	var mode = m.mode
	# Zones and objectives
	if "zones" in mode:
		for z in mode.zones:
			var c: Color = Color(0.85, 0.87, 0.9) if z.owner_team < 0 else Game.team_color(z.owner_team)
			var zp := _to_map(z.global_position)
			var zr: float = z.radius / _bounds.size.x * SIZE
			draw_circle(zp, zr, Color(c, 0.35))
			draw_arc(zp, zr, 0, TAU, 20, c, 1.5)
			draw_string(font, zp + Vector2(-4, 5), z.zone_id, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	if "cores" in mode:
		for c in mode.cores:
			var cp := _to_map(c.global_position)
			var done: bool = c.collected[m.player.team]
			draw_rect(Rect2(cp - Vector2(3, 3), Vector2(6, 6)), Color(0.3, 0.95, 1.0, 0.35 if done else 1.0))
		for z in [mode.relay, mode.uplink]:
			if z:
				var zp2 := _to_map(z.global_position)
				draw_arc(zp2, z.radius / _bounds.size.x * SIZE, 0, TAU, 16, Color(1, 0.85, 0.4), 1.5)
				draw_string(font, zp2 + Vector2(-4, 5), "R" if z == mode.relay else "U", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if "flags" in mode:
		for f in mode.flags:
			var fc: Color = Game.team_color(f.team)
			var hp := _to_map(f.home)
			draw_arc(hp, 6.0, 0, TAU, 16, fc, 1.5)
			var fp := _to_map(f.global_position)
			draw_line(fp, fp + Vector2(0, -10), Color.WHITE, 1.5)
			draw_colored_polygon(PackedVector2Array([fp + Vector2(0, -10), fp + Vector2(8, -7), fp + Vector2(0, -4)]), fc)
	# Team order marker
	if not m.team_order.is_empty() and m.team_order.type != "follow":
		var op := _to_map(m.team_order.pos)
		draw_arc(op, 7.0, 0, TAU, 16, UIKit.ACCENT, 2.0)
		draw_string(font, op + Vector2(-3, 5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.ACCENT)
	# Bonuses
	for pk in m.pickups:
		if pk.available:
			var pp := _to_map(pk.global_position)
			var col: Color = Pickup.TYPES[pk.type].color
			draw_colored_polygon(PackedVector2Array([pp + Vector2(0, -4), pp + Vector2(4, 0), pp + Vector2(0, 4), pp + Vector2(-4, 0)]), col)
	# Participants
	var me: Actor = m.player
	for a in m.actors:
		if a == me or a.is_out:
			continue
		var ap := _to_map(a.global_position)
		if a.is_enemy(me):
			if _is_spotted(a):
				draw_circle(ap, 3.5, Color(0, 0, 0, 0.6))
				draw_circle(ap, 2.6, Color(1.0, 0.3, 0.25) if not m.is_ffa() else a.team_color)
		else:
			draw_circle(ap, 3.5, Color(0, 0, 0, 0.6))
			draw_circle(ap, 2.6, a.team_color.lightened(0.2))
	# Player arrow
	var pp2 := _to_map(me.global_position)
	var yaw: float = m.player.yaw
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(fwd.y, -fwd.x)
	var tri := PackedVector2Array([pp2 + fwd * 8.0, pp2 - fwd * 5.0 + side * 5.0, pp2 - fwd * 2.5, pp2 - fwd * 5.0 - side * 5.0])
	draw_colored_polygon(tri, Color.WHITE)
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]), Color(0, 0, 0, 0.8), 1.2)
