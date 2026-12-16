class_name CaptureZone
extends Node3D
## Visual + logical control zone (used by CAPTURE POINT and OBJECTIVE RACE).
## capture value: -1 = red owns, 0 = neutral, +1 = blue owns.

var zone_id := "A"
var radius := 5.5
var owner_team := -1
var capture := 0.0
var contested := false
var label_text := ""

var _disc_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var _label: Label3D
var _sub_label: Label3D
var _ring: MeshInstance3D
var _time := 0.0


func setup(id: String, p_radius: float, text := "") -> void:
	zone_id = id
	radius = p_radius
	label_text = text if text != "" else id
	_build()
	update_visual()


func _build() -> void:
	# Ground disc
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.06
	cm.radial_segments = 32
	cm.rings = 1
	_disc_mat = StandardMaterial3D.new()
	_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.material = _disc_mat
	disc.mesh = cm
	disc.position.y = 0.04
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	# Glowing edge ring
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius - 0.12
	tm.outer_radius = radius + 0.12
	tm.rings = 48
	tm.ring_segments = 6
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.emission_enabled = true
	tm.material = _ring_mat
	_ring.mesh = tm
	_ring.position.y = 0.08
	_ring.scale = Vector3(1, 0.3, 1)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	# Corner posts
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.18, 1.1, 0.18)
	post_mesh.material = _ring_mat
	for i in 8:
		var a := i * TAU / 8.0
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.position = Vector3(cos(a) * radius, 0.55, sin(a) * radius)
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(post)
	# Light beam
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.5
	bm.bottom_radius = 0.9
	bm.height = 14.0
	bm.radial_segments = 12
	bm.rings = 1
	bm.cap_top = false
	bm.cap_bottom = false
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.material = _beam_mat
	beam.mesh = bm
	beam.position.y = 7.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	# Letter
	_label = Label3D.new()
	_label.text = label_text
	_label.font_size = 160
	_label.pixel_size = 0.012
	_label.outline_size = 24
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 4.2
	_label.font = UIKit.font(true)
	_label.no_depth_test = false
	add_child(_label)
	_sub_label = Label3D.new()
	_sub_label.font_size = 56
	_sub_label.pixel_size = 0.01
	_sub_label.outline_size = 12
	_sub_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sub_label.position.y = 3.0
	_sub_label.font = UIKit.font(true)
	add_child(_sub_label)


func team_color() -> Color:
	if capture > 0.001:
		return Game.TEAM_COLORS[0]
	if capture < -0.001:
		return Game.TEAM_COLORS[1]
	return Color(0.9, 0.92, 0.95)


func update_visual() -> void:
	if _disc_mat == null:
		return
	var neutral := Color(0.9, 0.92, 0.95)
	var c := neutral.lerp(team_color(), absf(capture))
	if owner_team >= 0:
		c = Game.TEAM_COLORS[owner_team].lerp(neutral, 1.0 - absf(capture))
	_disc_mat.albedo_color = Color(c, 0.22)
	_ring_mat.albedo_color = c
	_ring_mat.emission = c
	_ring_mat.emission_energy_multiplier = 2.0
	_beam_mat.albedo_color = Color(c, 0.12 if owner_team >= 0 else 0.06)
	_label.modulate = c.lightened(0.2)
	_label.outline_modulate = Color(0, 0, 0, 0.7)
	if contested:
		_sub_label.text = "CONTESTED"
		_sub_label.modulate = Color(1, 0.85, 0.3)
	elif absf(capture) > 0.01 and absf(capture) < 0.999:
		_sub_label.text = "%d%%" % int(absf(capture) * 100.0)
		_sub_label.modulate = Color.WHITE
	else:
		_sub_label.text = ""


## Generic progress text (used by OBJECTIVE RACE relay/uplink).
func set_sub_text(t: String, c := Color.WHITE) -> void:
	if _sub_label:
		_sub_label.text = t
		_sub_label.modulate = c


func set_color(c: Color, strong := true) -> void:
	_disc_mat.albedo_color = Color(c, 0.22 if strong else 0.12)
	_ring_mat.albedo_color = c
	_ring_mat.emission = c
	_beam_mat.albedo_color = Color(c, 0.12 if strong else 0.05)
	_label.modulate = c.lightened(0.2)


func _process(delta: float) -> void:
	_time += delta
	if _ring:
		_ring.rotation.y = _time * 0.4
		_label.position.y = 4.2 + sin(_time * 1.6) * 0.15


func contains(p: Vector3) -> bool:
	var d := Vector2(p.x - global_position.x, p.z - global_position.z).length()
	return d <= radius and absf(p.y - global_position.y) < 4.0
