class_name PhysicsProp
extends RigidBody3D
## Dynamic prop (crate, barrel, traffic cone, ball). Participants push it by
## walking into it and shots knock it around. Collision layer 3 ("props").

const LAYER := 4  # physics layer 3

var kind := "crate"


static func create(p_kind: String, color := Color.WHITE) -> PhysicsProp:
	var p := PhysicsProp.new()
	p.kind = p_kind
	p._build(color)
	return p


func _build(color: Color) -> void:
	collision_layer = LAYER
	collision_mask = 1 | 2 | LAYER
	can_sleep = true
	linear_damp = 0.15
	angular_damp = 0.6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.55
	pm.bounce = 0.1
	var mi := MeshInstance3D.new()
	var cs := CollisionShape3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	match kind:
		"barrel":
			mass = 12.0
			var cm := CylinderMesh.new()
			cm.top_radius = 0.34
			cm.bottom_radius = 0.34
			cm.height = 0.95
			cm.radial_segments = 10
			cm.rings = 1
			mi.mesh = cm
			var sh := CylinderShape3D.new()
			sh.radius = 0.34
			sh.height = 0.95
			cs.shape = sh
			mat.metallic = 0.35
			_band(0.25, 0.35, color.darkened(0.35))
			_band(-0.25, 0.35, color.darkened(0.35))
		"cone":
			mass = 2.0
			var cm2 := CylinderMesh.new()
			cm2.top_radius = 0.04
			cm2.bottom_radius = 0.22
			cm2.height = 0.7
			cm2.radial_segments = 8
			cm2.rings = 1
			mi.mesh = cm2
			var sh2 := CylinderShape3D.new()
			sh2.radius = 0.16
			sh2.height = 0.7
			cs.shape = sh2
			_band(0.05, 0.15, Color(0.95, 0.95, 0.95))
			var base := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, 0.05, 0.5)
			base.mesh = bm
			base.material_override = mat
			base.position.y = -0.33
			add_child(base)
		"ball":
			mass = 1.0
			pm.bounce = 0.6
			continuous_cd = true
			var sm := SphereMesh.new()
			sm.radius = 0.35
			sm.height = 0.7
			sm.radial_segments = 12
			sm.rings = 6
			mi.mesh = sm
			var sh3 := SphereShape3D.new()
			sh3.radius = 0.35
			cs.shape = sh3
			mat.roughness = 0.4
		_:
			mass = 8.0
			var bm2 := BoxMesh.new()
			bm2.size = Vector3(0.9, 0.9, 0.9)
			mi.mesh = bm2
			var sh4 := BoxShape3D.new()
			sh4.size = Vector3(0.9, 0.9, 0.9)
			cs.shape = sh4
			var slat := StandardMaterial3D.new()
			slat.albedo_color = color.darkened(0.3)
			for z in [-0.46, 0.46]:
				var s := MeshInstance3D.new()
				var sb := BoxMesh.new()
				sb.size = Vector3(0.86, 0.1, 0.03)
				s.mesh = sb
				s.material_override = slat
				s.position = Vector3(0, 0.0, z)
				add_child(s)
	physics_material_override = pm
	mi.material_override = mat
	add_child(mi)
	add_child(cs)


func _band(y: float, r: float, c: Color) -> void:
	var t := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r - 0.02
	tm.outer_radius = r + 0.015
	tm.rings = 12
	tm.ring_segments = 4
	t.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	t.material_override = m
	t.position.y = y
	add_child(t)


## Shots knock props around.
func hit(at: Vector3, dir: Vector3, force: float) -> void:
	apply_impulse(dir.normalized() * force, at - global_position)


func _physics_process(_delta: float) -> void:
	# Safety: a prop that leaves the world is removed.
	if global_position.y < -20.0:
		queue_free()
