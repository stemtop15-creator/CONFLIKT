class_name Projectile
extends Node3D
## Energy bolt. Moves every physics frame and ray-casts the travelled segment
## against the world (layer 1) and participants (layer 2).

var shooter: Actor
var velocity := Vector3.ZERO
var damage := 10.0
var life := 1.0
var color := Color.WHITE
## Network clients only show shots; the host applies the damage.
var visual_only := false
var _exclude: Array[RID] = []


func setup(p_shooter: Actor, from: Vector3, dir: Vector3, speed: float, max_range: float, p_damage: float, p_color: Color) -> void:
	shooter = p_shooter
	velocity = dir.normalized() * speed
	damage = p_damage
	color = p_color
	life = max_range / speed
	_exclude = [p_shooter.get_rid()]
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, 0.55)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = color.lightened(0.45)
	m.emission_energy_multiplier = 6.0
	bm.material = m
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	global_position = from
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	global_basis = Basis.looking_at(dir.normalized(), up)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0 or not is_instance_valid(shooter):
		queue_free()
		return
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4)
	q.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		return
	var parent := get_parent()
	var col = hit.collider
	if col is Actor:
		if shooter.match_node and not visual_only:
			shooter.match_node.apply_damage(shooter, col, damage, hit.position)
	else:
		if col is PhysicsProp and not visual_only:
			col.hit(hit.position, velocity, damage * 0.35)
		Effects.impact_mark(parent, hit.position, hit.normal, color)
	Effects.burst(parent, hit.position, color.lightened(0.3), 8, 2.5)
	queue_free()
