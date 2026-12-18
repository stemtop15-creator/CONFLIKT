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
## Jagged lightning through the given points (ARC CASTER), fades in ~0.1 s.
static func lightning(parent: Node, points: Array, color: Color, thickness := 0.4) -> void:
	if parent == null or not parent.is_inside_tree() or points.size() < 2:
		return
	var im := ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color.lightened(0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = false
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cam := parent.get_viewport().get_camera_3d()
	for strand in 2:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, m)
		var w := (0.05 if strand == 0 else 0.018) * thickness * 2.5
		for s in points.size() - 1:
			var a: Vector3 = points[s]
			var b: Vector3 = points[s + 1]
			var segs := maxi(3, int(a.distance_to(b) / 0.6))
			var prev := a
			for k in range(1, segs + 1):
				var t := float(k) / segs
				var p := a.lerp(b, t)
				if k < segs:
					p += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.22 * (1.0 if strand == 0 else 0.6)
				var dir := (p - prev).normalized()
				var view := (cam.global_position - p).normalized() if cam else Vector3.UP
				var side := dir.cross(view).normalized() * w
				im.surface_add_vertex(prev - side)
				im.surface_add_vertex(prev + side)
				im.surface_add_vertex(p + side)
				im.surface_add_vertex(prev - side)
				im.surface_add_vertex(p + side)
				im.surface_add_vertex(p - side)
				prev = p
		im.surface_end()
	parent.add_child(mi)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.12)
	# dynamic light only on MEDIUM and up (lights are costly on weak GPUs)
	if int(Settings.data.graphics.quality) >= 1:
		var light := OmniLight3D.new()
		light.light_color = color.lightened(0.4)
		light.light_energy = 2.0
		light.omni_range = 4.0
		mi.add_child(light)
		light.global_position = points[points.size() - 1]
		tw.parallel().tween_property(light, "light_energy", 0.0, 0.12)
	tw.tween_callback(mi.queue_free)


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


## Physical shards that fly apart when a participant is tagged out.
static func debris(parent: Node, pos: Vector3, color: Color, base_vel := Vector3.ZERO, count := 9) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.8
	mat.roughness = 0.4
	for i in count:
		var rb := RigidBody3D.new()
		rb.collision_layer = 0
		rb.collision_mask = 1 | 4
		rb.mass = 0.3
		var s := randf_range(0.12, 0.24)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(s, s * randf_range(0.5, 1.0), s)
		bm.material = mat
		mi.mesh = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rb.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bm.size
		cs.shape = sh
		rb.add_child(cs)
		parent.add_child(rb)
		rb.global_position = pos + Vector3(randf_range(-0.25, 0.25), randf_range(-0.4, 0.4), randf_range(-0.25, 0.25))
		var out := Vector3(randf_range(-1, 1), randf_range(0.6, 1.4), randf_range(-1, 1)).normalized()
		rb.linear_velocity = base_vel * 0.5 + out * randf_range(3.0, 6.5)
		rb.angular_velocity = Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10))
		var t := rb.create_tween()
		t.tween_interval(2.6)
		t.tween_property(mi, "scale", Vector3.ZERO, 0.5)
		t.tween_callback(rb.queue_free)


static var _marks: Array = []

## Scorch mark where a shot hits the world (a small pool, oldest removed first).
static func impact_mark(parent: Node, pos: Vector3, normal: Vector3, color: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	Audio.play_at("impact", pos, -8.0, 26.0)
	while _marks.size() >= 48:
		var old = _marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var s := randf_range(0.22, 0.32)
	qm.size = Vector2(s, s)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.05, 0.05, 0.06, 0.75)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.5
	mat.roughness = 1.0
	qm.material = mat
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var n := normal.normalized() if normal.length() > 0.1 else Vector3.UP
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	# QuadMesh faces +Z: align +Z with the surface normal
	mi.global_transform = Transform3D(Basis.looking_at(-n, up), pos + n * 0.015)
	mi.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	_marks.append(mi)
	var t := mi.create_tween()
	t.tween_property(mat, "emission_energy_multiplier", 0.0, 0.6)
	t.tween_interval(5.0)
	t.tween_property(mat, "albedo_color:a", 0.0, 1.5)
	t.tween_callback(mi.queue_free)


## Ambient floating particles that follow the camera (dust, leaves, embers…).
static func ambient(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 6, 18)
	p.amount = 160
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.gravity = Vector3.ZERO
	p.spread = 180.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var mesh := QuadMesh.new()
	match kind:
		"sand":
			mesh.size = Vector2(0.05, 0.05)
			mat.albedo_color = Color(1.0, 0.88, 0.65, 0.55)
			p.direction = Vector3(1, 0.05, 0.3)
			p.spread = 15.0
			p.initial_velocity_min = 1.5
			p.initial_velocity_max = 3.5
			p.amount = 260
		"leaves":
			mesh.size = Vector2(0.12, 0.08)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.albedo_color = Color(0.55, 0.75, 0.3, 0.9)
			p.gravity = Vector3(0.3, -0.35, 0.1)
			p.initial_velocity_min = 0.2
			p.initial_velocity_max = 0.6
			p.angular_velocity_min = -90.0
			p.angular_velocity_max = 90.0
			p.amount = 90
		"rain":
			mesh.size = Vector2(0.015, 0.55)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			mat.albedo_color = Color(0.75, 0.82, 0.95, 0.45)
			p.direction = Vector3(0.05, -1, 0.02)
			p.spread = 2.0
			p.initial_velocity_min = 16.0
			p.initial_velocity_max = 20.0
			p.gravity = Vector3(0, -6, 0)
			p.lifetime = 1.2
			p.preprocess = 1.2
			p.amount = 1400
			p.emission_box_extents = Vector3(16, 1, 16)
			p.position = Vector3(0, 9, 0)
		"embers":
			mesh.size = Vector2(0.04, 0.04)
			mat.albedo_color = Color(1.0, 0.75, 0.45, 0.85)
			p.gravity = Vector3(0, 0.15, 0)
			p.initial_velocity_min = 0.1
			p.initial_velocity_max = 0.4
			p.amount = 140
		_:
			mesh.size = Vector2(0.035, 0.035)
			mat.albedo_color = Color(1.0, 0.95, 0.85, 0.4)
			p.initial_velocity_min = 0.05
			p.initial_velocity_max = 0.3
	mesh.material = mat
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
