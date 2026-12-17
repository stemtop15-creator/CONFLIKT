class_name CTFFlag
extends Node3D
## Capture the Flag: a team flag with its base pad.
## state: "home" (on the base), "carried" (by an enemy), "dropped" (on the ground).

const PICK_RADIUS := 2.2
const RETURN_TIME := 20.0

var team := 0
var home := Vector3.ZERO
var state := "home"
var carrier: Node = null
var drop_left := 0.0

var _flag: Node3D
var _cloth: MeshInstance3D
var _beam: MeshInstance3D
var _label: Label3D
var _time := 0.0


func setup(p_team: int, p_home: Vector3) -> void:
	team = p_team
	home = p_home
	var c: Color = Game.team_color(team)
	# Base pad (stays at home)
	var pad := Node3D.new()
	pad.top_level = true
	add_child(pad)
	pad.global_position = home
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.2
	cm.bottom_radius = 2.4
	cm.height = 0.12
	cm.radial_segments = 24
	disc.mesh = cm
	disc.material_override = _glow(c.darkened(0.3), 0.6)
	disc.position.y = 0.06
	pad.add_child(disc)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.1
	tm.outer_radius = 2.3
	ring.mesh = tm
	ring.scale = Vector3(1, 0.3, 1)
	ring.position.y = 0.14
	ring.material_override = _glow(c, 2.5)
	pad.add_child(ring)
	# The flag itself
	_flag = Node3D.new()
	add_child(_flag)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.05
	pm.bottom_radius = 0.06
	pm.height = 2.6
	pole.mesh = pm
	pole.position.y = 1.3
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.85, 0.86, 0.9)
	pole_mat.metallic = 0.8
	pole_mat.roughness = 0.3
	pole.material_override = pole_mat
	_flag.add_child(pole)
	_cloth = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 0.75, 0.04)
	_cloth.mesh = bm
	_cloth.position = Vector3(0.62, 2.15, 0)
	_cloth.material_override = _glow(c, 0.9)
	_flag.add_child(_cloth)
	var top := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	top.mesh = sm
	top.position.y = 2.65
	top.material_override = _glow(c.lightened(0.4), 3.0)
	_flag.add_child(top)
	# Light beam so the flag is visible from far away
	_beam = MeshInstance3D.new()
	var beam_m := CylinderMesh.new()
	beam_m.top_radius = 0.18
	beam_m.bottom_radius = 0.18
	beam_m.height = 30.0
	_beam.mesh = beam_m
	_beam.position.y = 15.0
	var bmat := _glow(c, 1.5)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color.a = 0.18
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam.material_override = bmat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flag.add_child(_beam)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.outline_size = 10
	_label.modulate = c.lightened(0.3)
	_label.position.y = 3.3
	_flag.add_child(_label)
	global_position = home
	_refresh()


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.roughness = 0.6
	return m


func _refresh() -> void:
	_label.text = "" if state == "home" else ("!" if state == "dropped" else "")
	_beam.visible = state != "carried"


func pick_up(a: Node) -> void:
	state = "carried"
	carrier = a
	_refresh()


func drop(at: Vector3) -> void:
	state = "dropped"
	carrier = null
	drop_left = RETURN_TIME
	global_position = Vector3(at.x, maxf(at.y, 0.0), at.z)
	_refresh()


func return_home() -> void:
	state = "home"
	carrier = null
	global_position = home
	_refresh()


func _process(delta: float) -> void:
	_time += delta
	if state == "carried" and is_instance_valid(carrier):
		global_position = carrier.global_position + Vector3(0, 0.9, 0) - carrier.get_forward() * 0.35
		_flag.rotation.y = carrier.look_yaw + PI * 0.5
		_flag.scale = Vector3.ONE * 0.75
	else:
		_flag.scale = Vector3.ONE
		_flag.rotation.y += delta * 0.8
		_flag.position.y = 0.08 + sin(_time * 2.0) * 0.06
	_cloth.rotation.y = sin(_time * 5.0) * 0.12
	if state == "dropped":
		_label.text = "%d" % int(ceil(drop_left))
