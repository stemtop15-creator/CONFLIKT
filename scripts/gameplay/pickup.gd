class_name Pickup
extends Node3D
## Bonus on the map. Walk through it to collect.
##   SPEED  – move 35 % faster for 8 s
##   ARMOR  – absorbs the next 60 damage
##   ENERGY – instantly restores full energy
## Respawns RESPAWN seconds after it was taken.

const TYPES := {
	"speed": {"name": "SPEED BOOST", "color": Color(1.0, 0.82, 0.2)},
	"armor": {"name": "ARMOR", "color": Color(0.35, 0.65, 1.0)},
	"energy": {"name": "ENERGY", "color": Color(0.35, 1.0, 0.5)},
}
const RADIUS := 1.4
const RESPAWN := 20.0
const SPEED_TIME := 8.0
const SPEED_MULT := 1.35
const ARMOR_AMOUNT := 60.0

var type := "energy"
var available := true
var respawn_left := 0.0
var _icon: Node3D
var _beam_mat: StandardMaterial3D
var _label: Label3D
var _time := 0.0


func setup(p_type: String) -> void:
	type = p_type
	var c: Color = TYPES[type].color
	# Base pad
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 0.9
	cm.height = 0.14
	cm.radial_segments = 8
	cm.rings = 1
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.14, 0.15, 0.19)
	pm.metallic = 0.5
	pm.roughness = 0.4
	cm.material = pm
	pad.mesh = cm
	pad.position.y = 0.07
	add_child(pad)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.7
	tm.outer_radius = 0.8
	tm.rings = 16
	tm.ring_segments = 4
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = c
	tm.material = gm
	ring.mesh = tm
	ring.position.y = 0.15
	ring.scale = Vector3(1, 0.4, 1)
	add_child(ring)
	# Icon
	_icon = Node3D.new()
	_icon.position.y = 1.1
	add_child(_icon)
	var im := StandardMaterial3D.new()
	im.albedo_color = c
	im.emission_enabled = true
	im.emission = c
	im.emission_energy_multiplier = 2.2
	im.metallic = 0.3
	im.roughness = 0.3
	match type:
		"speed":
			for k in 2:
				var pr := MeshInstance3D.new()
				var prism := PrismMesh.new()
				prism.size = Vector3(0.5, 0.35, 0.14)
				prism.material = im
				pr.mesh = prism
				pr.position = Vector3(0, 0.12 - k * 0.28, 0)
				_icon.add_child(pr)
		"armor":
			var sh := MeshInstance3D.new()
			var sc := CylinderMesh.new()
			sc.top_radius = 0.32
			sc.bottom_radius = 0.32
			sc.height = 0.12
			sc.radial_segments = 6
			sc.rings = 1
			sc.material = im
			sh.mesh = sc
			sh.rotation.x = PI * 0.5
			_icon.add_child(sh)
		_:
			for s in [Vector3(0.18, 0.55, 0.14), Vector3(0.55, 0.18, 0.14)]:
				var b := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = s
				bm.material = im
				b.mesh = bm
				_icon.add_child(b)
	# Light beam
	var beam := MeshInstance3D.new()
	var bm2 := CylinderMesh.new()
	bm2.top_radius = 0.15
	bm2.bottom_radius = 0.6
	bm2.height = 4.0
	bm2.radial_segments = 10
	bm2.rings = 1
	bm2.cap_top = false
	bm2.cap_bottom = false
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.albedo_color = Color(c, 0.12)
	bm2.material = _beam_mat
	beam.mesh = bm2
	beam.position.y = 2.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	_label = Label3D.new()
	_label.text = TYPES[type].name
	_label.font_size = 44
	_label.pixel_size = 0.008
	_label.outline_size = 10
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = c.lightened(0.3)
	_label.position.y = 2.0
	_label.font = UIKit.font(true)
	add_child(_label)


func _process(delta: float) -> void:
	_time += delta
	if available:
		_icon.rotation.y = _time * 2.0
		_icon.position.y = 1.1 + sin(_time * 2.4) * 0.12


## Called by the match every physics frame.
func tick(delta: float, actors: Array) -> Actor:
	if not available:
		respawn_left -= delta
		if respawn_left <= 0.0:
			_set_available(true)
		return null
	for a in actors:
		if a.is_out or a.frozen:
			continue
		if Vector2(a.global_position.x - global_position.x, a.global_position.z - global_position.z).length() < RADIUS and absf(a.global_position.y - global_position.y) < 2.0:
			apply_to(a)
			return a
	return null


func apply_to(a: Actor) -> void:
	match type:
		"speed":
			a.speed_boost = SPEED_TIME
		"armor":
			a.armor = ARMOR_AMOUNT
		_:
			a.hp = Weapons.MAX_HP
	_set_available(false)
	respawn_left = RESPAWN
	Effects.ring(get_parent(), global_position + Vector3(0, 0.2, 0), TYPES[type].color, 2.2, 0.5)
	Audio.play_at("pickup", global_position, 0.0 if a.is_player else -8.0)


func _set_available(v: bool) -> void:
	available = v
	_icon.visible = v
	_label.visible = v
	_beam_mat.albedo_color.a = 0.12 if v else 0.0
