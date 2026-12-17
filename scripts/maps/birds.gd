extends Node3D
## A few birds gliding in loose circles high above the map (flapping wings).

var _birds: Array = []
var _t := 0.0


func setup(count: int, center: Vector3, radius: float, color: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	for i in count:
		var bird := Node3D.new()
		add_child(bird)
		var wings: Array = []
		for side: float in [-1.0, 1.0]:
			var w := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(0.9, 0.03, 0.35)
			pm.left_to_right = 0.0 if side > 0 else 1.0
			w.mesh = pm
			w.material_override = m
			w.position = Vector3(0.45 * side, 0, 0)
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var pivot := Node3D.new()
			bird.add_child(pivot)
			pivot.add_child(w)
			wings.append(pivot)
		var body := MeshInstance3D.new()
		var bm := CapsuleMesh.new()
		bm.radius = 0.08
		bm.height = 0.5
		body.mesh = bm
		body.rotation.x = PI * 0.5
		body.material_override = m
		bird.add_child(body)
		_birds.append({"node": bird, "wings": wings, "r": radius * randf_range(0.5, 1.0), "h": center.y + randf_range(-6, 6),
			"c": center + Vector3(randf_range(-15, 15), 0, randf_range(-15, 15)), "a": randf() * TAU, "s": randf_range(0.15, 0.28) * (1 if randf() < 0.5 else -1),
			"f": randf() * TAU})


func _process(delta: float) -> void:
	_t += delta
	for b in _birds:
		b.a += b.s * delta
		var n: Node3D = b.node
		var p: Vector3 = b.c + Vector3(cos(b.a) * b.r, b.h + sin(_t * 0.3 + b.f) * 2.0, sin(b.a) * b.r)
		var tangent := Vector3(-sin(b.a), 0, cos(b.a)) * signf(b.s)
		n.position = p
		n.basis = Basis.looking_at(tangent, Vector3.UP).rotated(tangent, -0.25 * signf(b.s))
		var flap := sin(_t * 9.0 + b.f) * 0.5 if fmod(_t + b.f, 4.0) < 1.6 else 0.08
		(b.wings[0] as Node3D).rotation.z = flap
		(b.wings[1] as Node3D).rotation.z = -flap
