class_name WeaponFX
extends Node
## Brings a weapon model to life. It looks up the actor holding it (if any) and
## animates from its state: energy glow pulse, barrel heat after shooting,
## Scatter pump and ammo LEDs, Rail Lance coil charge sequence and gauge,
## energy cell ejected on reload (a small physics object) and slid back in.

var kind := "blaster"
var actor: Node = null
var glow: StandardMaterial3D
var heat: StandardMaterial3D
var team_color := Color.WHITE
var heat_level := 0.0
var _t := 0.0
var _last_ammo := -1
var _was_reloading := false
var _pump_kick := 0.0
var _pump: Node3D
var _cell: Node3D
var _cell_home := Vector3.ZERO
var _leds: Array = []
var _coils: Array = []
var _gauge: Node3D
var _orb: Node3D
var _prongs: Array = []
var _plasma: Node3D
var _fire_flash := 0.0
var _mats: Dictionary = {}
var _looked_up := false


func setup(p_kind: String, mats: Dictionary, color: Color) -> void:
	kind = p_kind
	glow = mats.glow
	heat = mats.heat
	team_color = color
	_mats = mats


func _ready() -> void:
	var w := get_parent()
	_pump = w.get_node_or_null("Pump")
	_cell = w.get_node_or_null("Cell")
	if _cell:
		_cell_home = _cell.position
	_gauge = w.get_node_or_null("Gauge")
	_orb = w.get_node_or_null("Orb")
	_plasma = w.get_node_or_null("Plasma")
	for k in 2:
		var pr := w.get_node_or_null("Prong%d" % k)
		if pr:
			_prongs.append(pr)
	for k in 6:
		var l := w.get_node_or_null("Led%d" % k)
		if l:
			_leds.append(l)
	for k in 5:
		var c := w.get_node_or_null("Coil%d" % k)
		if c:
			_coils.append(c)


func _find_actor() -> void:
	_looked_up = true
	var n := get_parent()
	while n:
		if "ammo" in n and "weapon_index" in n:
			actor = n
			return
		n = n.get_parent()


func _process(delta: float) -> void:
	_t += delta
	if not _looked_up:
		_find_actor()
	var ready_k := 1.0
	var reloading := false
	var ammo := -1
	var mag := 1
	if actor and is_instance_valid(actor):
		var wi: int = actor.weapon_index
		ammo = int(actor.ammo[wi])
		mag = int(Weapons.def(wi).mag)
		reloading = float(actor.reload_left) > 0.0
		ready_k = 1.0 - clampf(float(actor.fire_cooldown) / maxf(0.01, float(Weapons.def(wi).rate)), 0.0, 1.0)
		if _last_ammo >= 0 and ammo < _last_ammo:
			_on_shot()
		_last_ammo = ammo
		if reloading and not _was_reloading:
			_on_reload_start()
		if _cell:
			if reloading:
				var left: float = actor.reload_left
				# the cell slides back in during the last 0.45 s
				_cell.visible = left < 0.45
				_cell.position = _cell_home + Vector3(0, -0.12 * clampf(left / 0.45, 0.0, 1.0), 0)
			else:
				_cell.visible = true
				_cell.position = _cell_home
		_was_reloading = reloading
	# Glow: gentle pulse, dims while reloading or empty
	var e := 2.0 + sin(_t * 3.0) * 0.35
	if reloading:
		e = 0.4 + sin(_t * 14.0) * 0.3
	glow.emission_energy_multiplier = e
	# Barrel heat
	heat_level = maxf(0.0, heat_level - delta * 0.55)
	heat.emission_energy_multiplier = heat_level * 3.0
	heat.albedo_color = Color(0.2, 0.2, 0.22).lerp(Color(1.0, 0.5, 0.2), clampf(heat_level, 0.0, 1.0))
	_fire_flash = maxf(0.0, _fire_flash - delta * 6.0)
	if _mats.has("paint") and (_mats.paint as StandardMaterial3D).has_meta("prism"):
		var pc := Color.from_hsv(fmod(_t * 0.15, 1.0), 0.7, 1.0)
		(_mats.paint as StandardMaterial3D).albedo_color = pc
		(_mats.paint as StandardMaterial3D).emission = pc
	match kind:
		"nova":
			if _orb:
				_orb.visible = ammo != 0 and not reloading
				_orb.rotation += Vector3(2.0, 3.0, 1.0) * delta
				var sc := 1.0 + sin(_t * 5.0) * 0.08
				_orb.scale = Vector3.ONE * sc
		"arc":
			if _plasma:
				_plasma.scale = Vector3(1.0 + _fire_flash * 1.5 + sin(_t * 31.0) * 0.15, 1.0, 1.0 + _fire_flash * 1.5)
			for k in _prongs.size():
				var pr: Node3D = _prongs[k]
				pr.rotation.y = (0.08 if k == 0 else -0.08) * _fire_flash * sin(_t * 60.0)
			if _fire_flash > 0.0:
				glow.emission_energy_multiplier = 3.0 + randf() * 3.0 * _fire_flash
		"scatter":
			_pump_kick = maxf(0.0, _pump_kick - delta * 3.5)
			if _pump:
				# back and forth once per shot (0.29 s)
				var p := sin(clampf(1.0 - _pump_kick, 0.0, 1.0) * PI) if _pump_kick > 0.0 else 0.0
				_pump.position.z = p * 0.06
			for k in _leds.size():
				(_leds[k] as Node3D).visible = ammo < 0 or k < ammo
		"rail":
			var charge := ready_k if not reloading else 0.0
			for k in _coils.size():
				var cm: StandardMaterial3D = (_coils[k] as MeshInstance3D).material_override
				var on := clampf(charge * _coils.size() - k, 0.0, 1.0)
				cm.emission_energy_multiplier = 0.2 + on * (2.4 + sin(_t * 10.0 + k) * 0.4)
			if _gauge:
				_gauge.scale = Vector3(1, 1, maxf(0.05, charge))
			if charge >= 1.0 and not reloading:
				glow.emission_energy_multiplier = 2.6 + sin(_t * 6.0) * 0.6


func _on_shot() -> void:
	_fire_flash = 1.0
	heat_level = minf(1.3, heat_level + (0.22 if kind == "blaster" else (0.05 if kind == "arc" else 0.5)))
	if kind == "scatter":
		_pump_kick = 1.0


func _on_reload_start() -> void:
	if _cell == null or not _cell.is_inside_tree():
		return
	# In first person only the view model throws the cell (the body copy is hidden).
	if "viewmodel" in actor and actor.viewmodel and int(actor.cam_mode) == 0 and not actor.viewmodel.is_ancestor_of(self):
		return
	# Throw a copy of the cell out of the weapon (visual only).
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(_cell.global_position) > 25.0:
		return
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.2
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.04, 0.08, 0.04)
	cs.shape = sh
	body.add_child(cs)
	var vis := Node3D.new()
	body.add_child(vis)
	WeaponModels._cell_mesh(vis, _mats, 0.021, 0.075)
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	scene_root.add_child(body)
	body.global_transform = _cell.global_transform
	var right: Vector3 = _cell.global_transform.basis.x
	body.linear_velocity = right * 1.6 + Vector3(0, -0.8, 0)
	body.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	var tw := body.create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(vis, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(body.queue_free)
