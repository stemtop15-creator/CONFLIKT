extends Node3D
## Living decorations for the main-menu scene: a hologram above the hero's
## platform, sweeping search-light beams, a giant video wall with a scrolling
## ticker, neon signs, patrol drones and confetti bursts.

var _t := 0.0
var _holo: Node3D
var _rings: Array = []
var _beams: Array = []
var _drones: Array = []
var _ticker: Label3D
var _ticker_x := 0.0
var _screen_mat: StandardMaterial3D
var _confetti: Array = []
var _signs: Array = []
const TICKER := "   5 GAME MODES  •  5 ARENAS  •  5 WEAPONS  •  CAPTURE THE FLAG  •  KING OF THE HILL  •  DAILY CHALLENGES  •  MEDALS  •  WEAPON SKINS  •  LAN PLAY  •  "


func build() -> void:
	_build_hologram()
	_build_beams()
	_build_video_wall()
	_build_neon()
	_build_drones()
	_build_confetti()


# ---------------------------------------------------------------- hologram
func _build_hologram() -> void:
	_holo = Node3D.new()
	_holo.position = Vector3(0.6, 2.6, -6.5)
	_holo.scale = Vector3.ONE * 1.3
	add_child(_holo)
	for k in 3:
		var r := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.55 + k * 0.22
		tm.outer_radius = 0.58 + k * 0.22
		tm.rings = 48
		tm.ring_segments = 4
		r.mesh = tm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(0.25, 0.85, 1.0, 0.55) if k != 1 else Color(1.0, 0.4, 0.35, 0.5)
		r.material_override = m
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holo.add_child(r)
		_rings.append(r)
	var core := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.32, 0.42, 0.32)
	core.mesh = pm
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cm.albedo_color = Color(0.5, 0.95, 1.0, 0.7)
	core.material_override = cm
	core.name = "Core"
	_holo.add_child(core)
	# light shaft from the platform up to the hologram
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 1.6
	cyl.height = 2.8
	cyl.cap_top = false
	cyl.cap_bottom = false
	shaft.mesh = cyl
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.albedo_color = Color(0.2, 0.7, 1.0, 0.05)
	shaft.material_override = sm
	shaft.position = Vector3(0.6, 1.4, -6.5)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)


# ---------------------------------------------------------------- search lights
func _build_beams() -> void:
	var cols := [Color(0.3, 0.7, 1.0), Color(1.0, 0.35, 0.3), Color(1.0, 0.85, 0.4), Color(0.6, 0.4, 1.0)]
	var spots := [Vector3(-22, 0, -30), Vector3(24, 0, -34), Vector3(-40, 0, -50), Vector3(42, 0, -52)]
	for i in spots.size():
		var pivot := Node3D.new()
		pivot.position = spots[i]
		add_child(pivot)
		var beam := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 4.0
		cyl.bottom_radius = 0.4
		cyl.height = 90.0
		cyl.cap_top = false
		cyl.cap_bottom = false
		cyl.radial_segments = 12
		beam.mesh = cyl
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color((cols[i] as Color).r, (cols[i] as Color).g, (cols[i] as Color).b, 0.07)
		beam.material_override = m
		beam.position = Vector3(0, 45, 0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(beam)
		_beams.append({"node": pivot, "phase": i * 1.7, "speed": 0.25 + i * 0.07})


# ---------------------------------------------------------------- video wall
func _build_video_wall() -> void:
	var wall := Node3D.new()
	wall.position = Vector3(14, 0, -24)
	wall.rotation.y = -0.45
	add_child(wall)
	var frame_m := StandardMaterial3D.new()
	frame_m.albedo_color = Color(0.1, 0.11, 0.14)
	frame_m.metallic = 0.6
	frame_m.roughness = 0.4
	for x: float in [-6.4, 6.4]:
		var leg := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(0.4, 12, 0.4)
		leg.mesh = lb
		leg.material_override = frame_m
		leg.position = Vector3(x, 6, 0)
		wall.add_child(leg)
	var fr := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(13.2, 6.6, 0.4)
	fr.mesh = fb
	fr.material_override = frame_m
	fr.position = Vector3(0, 8.5, -0.05)
	wall.add_child(fr)
	var screen := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(12.6, 6.0)
	screen.mesh = qm
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.05, 0.2, 0.55))
	g.set_color(1, Color(0.55, 0.08, 0.12))
	gt.gradient = g
	_screen_mat.albedo_texture = gt
	screen.material_override = _screen_mat
	screen.position = Vector3(0, 8.5, 0.16)
	wall.add_child(screen)
	var big := Label3D.new()
	big.text = "CONFLICT"
	big.font = UIKit.font(true)
	big.font_size = 300
	big.pixel_size = 0.006
	big.outline_size = 0
	big.modulate = Color(1, 1, 1, 0.95)
	big.position = Vector3(0, 9.3, 0.2)
	big.name = "Big"
	wall.add_child(big)
	_ticker = Label3D.new()
	_ticker.font = UIKit.font(true)
	_ticker.font_size = 120
	_ticker.pixel_size = 0.006
	_ticker.outline_size = 0
	_ticker.modulate = Color(1.0, 0.85, 0.35)
	_ticker.text = ""
	_ticker.text = "   5 MODES  •  5 ARENAS  •  5 WEAPONS  •  CAPTURE THE FLAG  •  KING OF THE HILL  •  DAILY CHALLENGES  •  MEDALS  •  WEAPON SKINS  •  LAN PLAY   "
	_ticker.position = Vector3(0, 6.6, 0.2)
	wall.add_child(_ticker)
	_signs.append(big)


# ---------------------------------------------------------------- neon signs
func _build_neon() -> void:
	var defs := [
		["ARENA", Vector3(13.5, 7.8, -4.6), -0.5, Color(1.0, 0.3, 0.6)],
		["VS", Vector3(9.5, 5.2, -6.5), -0.5, Color(0.3, 0.9, 1.0)],
	]
	for d in defs:
		var l := Label3D.new()
		l.text = d[0]
		l.font = UIKit.font(true)
		l.font_size = 220
		l.pixel_size = 0.008
		l.outline_size = 18
		l.outline_modulate = (d[3] as Color).darkened(0.3)
		l.modulate = (d[3] as Color).lightened(0.4)
		l.position = d[1]
		l.rotation.y = d[2]
		add_child(l)
		_signs.append(l)
		var light := OmniLight3D.new()
		light.light_color = d[3]
		light.light_energy = 2.0
		light.omni_range = 6.0
		light.position = (d[1] as Vector3) + Vector3(0, 0, 1.0)
		add_child(light)


# ---------------------------------------------------------------- drones
func _build_drones() -> void:
	var body_m := StandardMaterial3D.new()
	body_m.albedo_color = Color(0.12, 0.13, 0.16)
	body_m.metallic = 0.7
	body_m.roughness = 0.3
	for i in 3:
		var d := Node3D.new()
		add_child(d)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.12, 0.5)
		body.mesh = bm
		body.material_override = body_m
		d.add_child(body)
		for k in 4:
			var arm := MeshInstance3D.new()
			var am := CylinderMesh.new()
			am.top_radius = 0.16
			am.bottom_radius = 0.16
			am.height = 0.02
			arm.mesh = am
			var pm := StandardMaterial3D.new()
			pm.albedo_color = Color(0.6, 0.65, 0.7, 0.5)
			pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			arm.material_override = pm
			arm.position = Vector3(0.32 if k % 2 == 0 else -0.32, 0.08, 0.32 if k < 2 else -0.32)
			d.add_child(arm)
		var led := OmniLight3D.new()
		led.light_color = Color(1.0, 0.2, 0.15) if i % 2 == 0 else Color(0.2, 0.6, 1.0)
		led.light_energy = 1.5
		led.omni_range = 3.0
		d.add_child(led)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.12
		bulb.mesh = sm
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.albedo_color = led.light_color
		bulb.material_override = em
		bulb.position = Vector3(0, -0.08, 0)
		d.add_child(bulb)
		_drones.append({"node": d, "led": led, "bulb": em, "r": 6.0 + i * 3.5, "h": 4.5 + i * 1.6, "s": 0.18 + i * 0.05, "p": i * 2.1, "c": Vector3(0, 0, -5 - i * 2)})


# ---------------------------------------------------------------- confetti
func _build_confetti() -> void:
	for pos: Vector3 in [Vector3(-1.1, 2.6, -2.6), Vector3(1.9, 2.6, -3.4)]:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = 70
		p.lifetime = 2.6
		p.explosiveness = 0.95
		p.position = pos
		p.direction = Vector3.UP
		p.spread = 50.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 6.0
		p.gravity = Vector3(0, -4.0, 0)
		p.angular_velocity_min = -400.0
		p.angular_velocity_max = 400.0
		p.damping_min = 1.0
		p.damping_max = 2.0
		var qm := QuadMesh.new()
		qm.size = Vector2(0.06, 0.1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		qm.material = m
		p.mesh = qm
		var g := Gradient.new()
		g.set_color(0, Color(0.3, 0.8, 1.0))
		g.add_point(0.33, Color(1.0, 0.85, 0.3))
		g.add_point(0.66, Color(1.0, 0.35, 0.5))
		g.set_color(1, Color(0.5, 1.0, 0.5))
		p.color_initial_ramp = g
		add_child(p)
		_confetti.append(p)


func burst(i: int) -> void:
	if i >= 0 and i < _confetti.size():
		(_confetti[i] as CPUParticles3D).restart()
		(_confetti[i] as CPUParticles3D).emitting = true


# ---------------------------------------------------------------- animation
func _process(delta: float) -> void:
	_t += delta
	if _holo:
		_holo.position.y = 2.6 + sin(_t * 1.3) * 0.1
		for k in _rings.size():
			var r: Node3D = _rings[k]
			r.rotation = Vector3(sin(_t * 0.7 + k) * 0.6 + k * 0.5, _t * (0.6 + k * 0.35) * (1.0 if k % 2 == 0 else -1.0), cos(_t * 0.5 + k) * 0.4)
		var core: Node3D = _holo.get_node("Core")
		core.rotation.y = _t * 1.6
	for b in _beams:
		var n: Node3D = b.node
		n.rotation = Vector3(sin(_t * b.speed + b.phase) * 0.45, 0, cos(_t * b.speed * 0.8 + b.phase) * 0.35)
	for d in _drones:
		var n: Node3D = d.node
		var a: float = _t * d.s + d.p
		n.position = d.c + Vector3(cos(a) * d.r, d.h + sin(_t * 1.7 + d.p) * 0.3, sin(a) * d.r * 0.5)
		n.rotation = Vector3(0.15, -a, 0.1 * sin(_t))
		var blink := fmod(_t * 1.5 + d.p, 1.0) < 0.15
		(d.led as OmniLight3D).light_energy = 2.5 if blink else 0.3
	if _ticker:
		# marquee: a 24-character window scrolling over the message
		_ticker_x += delta * 7.0
		var n := TICKER.length()
		var start := int(_ticker_x) % n
		var win := (TICKER + TICKER).substr(start, 24)
		if _ticker.text != win:
			_ticker.text = win
	if _screen_mat:
		var k := 0.85 + sin(_t * 0.8) * 0.15
		_screen_mat.albedo_color = Color(k, k, k)
	# neon flicker
	for i in _signs.size():
		var s: Label3D = _signs[i]
		var flick := 1.0
		if i > 0 and fmod(_t * 0.37 + i, 7.0) < 0.25:
			flick = 0.35 if fmod(_t * 23.0, 1.0) < 0.5 else 1.0
		s.modulate.a = flick
