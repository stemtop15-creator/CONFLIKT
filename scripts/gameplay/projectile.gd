class_name Projectile
extends Node3D
## Energy bolt. Moves every physics frame and ray-casts the travelled segment
## against the world (layer 1) and participants (layer 2).

var shooter: Node
var _whizzed := false
var velocity := Vector3.ZERO
var damage := 10.0
var life := 1.0
var color := Color.WHITE
## Network clients only show shots; the host applies the damage.
var visual_only := false
var _exclude: Array[RID] = []
## Grenade mode (NOVA LAUNCHER): falls under gravity and explodes with splash damage.
var gravity := 0.0
var splash := 0.0
var _orb: MeshInstance3D
var _trail: CPUParticles3D


func setup(p_shooter: Node, from: Vector3, dir: Vector3, speed: float, max_range: float, p_damage: float, p_color: Color) -> void:
	shooter = p_shooter
	velocity = dir.normalized() * speed
	damage = p_damage
	color = p_color
	life = max_range / speed
	_exclude.clear()
	if p_shooter and p_shooter is CollisionObject3D:
		_exclude.append(p_shooter.get_rid())
	var mi := MeshInstance3D.new()
	mi.mesh = _cached("bolt", color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	global_position = from
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	global_basis = Basis.looking_at(dir.normalized(), up)


## Turns the bolt into a glowing energy grenade.
func make_grenade(p_gravity: float, p_splash: float, fuse: float) -> void:
	gravity = p_gravity
	splash = p_splash
	life = fuse
	for c in get_children():
		c.queue_free()
	_orb = MeshInstance3D.new()
	_orb.mesh = _cached("orb", color)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orb)
	if int(Settings.data.graphics.quality) >= 1:
		var light := OmniLight3D.new()
		light.light_color = color.lightened(0.3)
		light.light_energy = 1.5
		light.omni_range = 3.5
		add_child(light)
	_trail = CPUParticles3D.new()
	_trail.amount = 24
	_trail.lifetime = 0.35
	_trail.local_coords = false
	_trail.direction = Vector3.ZERO
	_trail.spread = 180.0
	_trail.initial_velocity_min = 0.2
	_trail.initial_velocity_max = 0.6
	_trail.gravity = Vector3.ZERO
	_trail.scale_amount_min = 0.5
	_trail.scale_amount_max = 1.0
	_trail.mesh = _cached("spark", color)
	add_child(_trail)


static var _mesh_cache: Dictionary = {}


## Meshes and materials are shared by all projectiles of a colour (creating
## them for every shot cost time and caused small hitches).
static func _cached(kind: String, c: Color) -> Mesh:
	var key := kind + c.to_html()
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := StandardMaterial3D.new()
	var mesh: PrimitiveMesh
	match kind:
		"bolt":
			var bm := BoxMesh.new()
			bm.size = Vector3(0.07, 0.07, 0.55)
			m.albedo_color = Color.BLACK
			m.emission_enabled = true
			m.emission = c.lightened(0.45)
			m.emission_energy_multiplier = 6.0
			mesh = bm
		"orb":
			var sm := SphereMesh.new()
			sm.radius = 0.13
			sm.height = 0.26
			sm.radial_segments = 16
			sm.rings = 8
			m.albedo_color = c
			m.emission_enabled = true
			m.emission = c.lightened(0.4)
			m.emission_energy_multiplier = 5.0
			mesh = sm
		_:
			var pm := SphereMesh.new()
			pm.radius = 0.05
			pm.height = 0.1
			pm.radial_segments = 6
			pm.rings = 3
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = c.lightened(0.5)
			mesh = pm
	mesh.material = m
	_mesh_cache[key] = mesh
	return mesh


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0 or (shooter != null and not is_instance_valid(shooter)):
		if splash > 0.0 and life <= 0.0:
			explode(global_position)
		queue_free()
		return
	velocity.y -= gravity * delta
	if _orb:
		_orb.rotation += Vector3(7, 5, 3) * delta
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4)
	q.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not _whizzed and not (shooter is Actor and shooter.is_player):
		_whizzed = Audio.whiz(from, to if hit.is_empty() else hit.position)
	if hit.is_empty():
		global_position = to
		return
	var parent := get_parent()
	var col = hit.collider
	if splash > 0.0:
		explode(hit.position + hit.normal * 0.1)
		queue_free()
		return
	if col is Actor:
		if shooter.match_node and not visual_only:
			shooter.match_node.apply_damage(shooter, col, damage, hit.position)
	else:
		if col is PhysicsProp and not visual_only:
			col.hit(hit.position, velocity, damage * 0.35)
		if col is PhysicsProp:
			Audio.play_at("impact_metal", hit.position, -6.0, 26.0)
		Effects.impact_mark(parent, hit.position, hit.normal, color)
	Effects.burst(parent, hit.position, color.lightened(0.3), 8, 2.5)
	queue_free()


## Nova blast: splash damage with falloff (needs a clear line from the blast),
## knock-back on players and props, light flash, ring and debris.
func explode(at: Vector3) -> void:
	var parent := get_parent()
	if parent == null:
		return
	Effects.flash(parent, at, color)
	Effects.burst(parent, at, color.lightened(0.4), 60, 9.0)
	Effects.ring(parent, at + Vector3(0, 0.1, 0), color, splash * 1.1, 0.45)
	Effects.debris(parent, at, color, Vector3(0, 4, 0), 7)
	Audio.play_at("nova_boom", at, 2.0, 55.0)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var d := cam.global_position.distance_to(at)
		var pl = shooter.match_node.player if shooter and is_instance_valid(shooter) and shooter.match_node else null
		if pl and pl.has_method("add_shake") and d < 18.0:
			pl.add_shake(0.5 * (1.0 - d / 18.0))
	if visual_only or shooter == null or not is_instance_valid(shooter) or shooter.match_node == null:
		return
	var space := get_world_3d().direct_space_state
	for a in shooter.match_node.actors:
		if a.is_out:
			continue
		var c: Vector3 = a.get_chest_position()
		var d := c.distance_to(at)
		if d > splash:
			continue
		var q := PhysicsRayQueryParameters3D.create(at, c, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		var push := (c - at).normalized()
		if a != shooter and shooter.is_enemy(a):
			var dmg := lerpf(damage, damage * 0.3, clampf(d / splash, 0.0, 1.0))
			shooter.match_node.apply_damage(shooter, a, dmg, c)
		a.velocity += push * 7.0 * (1.0 - d / splash) + Vector3(0, 3.5 * (1.0 - d / splash), 0)
	for p in shooter.match_node.map.get_props():
		if is_instance_valid(p) and p.global_position.distance_to(at) < splash * 1.3:
			p.apply_central_impulse((p.global_position - at).normalized() * 6.0 + Vector3(0, 3, 0))
