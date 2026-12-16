class_name ObjectiveCore
extends Node3D
## Floating data core for OBJECTIVE RACE. Each team collects it separately:
## the two indicator lights show which teams already have it.

const PICKUP_RADIUS := 1.8

var index := 0
var collected := [false, false]
var _gem: MeshInstance3D
var _ind: Array[StandardMaterial3D] = []
var _gem_mat: StandardMaterial3D
var _time := 0.0


func setup(i: int) -> void:
	index = i
	_time = i * 0.7
	var base := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.7
	cm.bottom_radius = 0.9
	cm.height = 0.3
	cm.radial_segments = 8
	cm.rings = 1
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.2, 0.22, 0.26)
	base_mat.metallic = 0.6
	base_mat.roughness = 0.4
	cm.material = base_mat
	base.mesh = cm
	base.position.y = 0.15
	add_child(base)
	_gem = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.45
	sm.height = 1.1
	sm.radial_segments = 4
	sm.rings = 2
	_gem_mat = StandardMaterial3D.new()
	_gem_mat.albedo_color = Color(0.3, 0.95, 1.0)
	_gem_mat.emission_enabled = true
	_gem_mat.emission = Color(0.2, 0.9, 1.0)
	_gem_mat.emission_energy_multiplier = 2.5
	_gem_mat.metallic = 0.3
	_gem_mat.roughness = 0.2
	sm.material = _gem_mat
	_gem.mesh = sm
	_gem.position.y = 1.3
	_gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_gem)
	for t in 2:
		var dot := MeshInstance3D.new()
		var dm := SphereMesh.new()
		dm.radius = 0.12
		dm.height = 0.24
		dm.radial_segments = 8
		dm.rings = 4
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.material = m
		dot.mesh = dm
		dot.position = Vector3(-0.45 if t == 0 else 0.45, 0.4, 0)
		add_child(dot)
		_ind.append(m)
	var l := Label3D.new()
	l.text = "DATA CORE"
	l.font_size = 48
	l.pixel_size = 0.008
	l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 2.3
	l.modulate = Color(0.6, 0.95, 1.0)
	l.font = UIKit.font(true)
	add_child(l)
	update_visual()


func update_visual() -> void:
	for t in 2:
		_ind[t].albedo_color = Game.TEAM_COLORS[t] if collected[t] else Color(0.25, 0.25, 0.28)
	var both: bool = collected[0] and collected[1]
	_gem_mat.emission_energy_multiplier = 0.6 if both else 2.5


func _process(delta: float) -> void:
	_time += delta
	if _gem:
		_gem.rotation.y = _time * 1.5
		_gem.position.y = 1.3 + sin(_time * 2.0) * 0.15
