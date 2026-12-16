class_name Effects
extends RefCounted
## Lightweight visual effects created in code (no external assets needed).


static func _glow_mat(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Energy beam between the tagger's hand and the target.
static func beam(parent: Node, from: Vector3, to: Vector3, color: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var dist := from.distance_to(to)
	if dist < 0.05:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.05
	cm.height = dist
	cm.radial_segments = 6
	cm.rings = 1
	var mat := _glow_mat(color, 0.9)
	cm.material = mat
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var dir := (to - from) / dist
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	mi.global_transform = Transform3D(Basis.looking_at(dir, up), (from + to) * 0.5)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var t := mi.create_tween()
	t.set_parallel(true)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	t.tween_property(mi, "scale", Vector3(3.0, 1.0, 3.0), 0.3)
	t.chain().tween_callback(mi.queue_free)


## Burst of glowing particles.
static func burst(parent: Node, pos: Vector3, color: Color, amount := 28, speed := 5.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.12
	bm.material = _glow_mat(color)
	p.mesh = bm
	p.amount = amount
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	parent.get_tree().create_timer(1.4, false).timeout.connect(p.queue_free)


## Expanding ring on the ground (tag success / respawn / capture).
static func ring(parent: Node, pos: Vector3, color: Color, radius := 1.5, time := 0.5) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	var mat := _glow_mat(color, 0.9)
	tm.material = mat
	mi.mesh = tm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * 0.2
	var t := mi.create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3(radius, 0.4, radius), time).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, time)
	t.chain().tween_callback(mi.queue_free)


## Small pulse in front of the actor when a tag misses.
static func miss_pulse(parent: Node, pos: Vector3, dir: Vector3, color: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.18
	sm.height = 0.36
	sm.radial_segments = 8
	sm.rings = 4
	var mat := _glow_mat(color, 0.7)
	sm.material = mat
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	var t := mi.create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "global_position", pos + dir * 4.0, 0.25)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	t.chain().tween_callback(mi.queue_free)


## Short muzzle flash.
static func flash(parent: Node, pos: Vector3, color: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	var mat := _glow_mat(color.lightened(0.5), 0.95)
	sm.material = mat
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	var t := mi.create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3.ONE * 2.2, 0.07)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	t.chain().tween_callback(mi.queue_free)
