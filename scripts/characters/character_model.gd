class_name CharacterModel
extends Node3D
## Procedural low-poly humanoid built from primitive meshes, with a simple
## joint rig (hips, torso, head, arms, forearms, legs, shins) and procedural
## animations: Idle, Walk, Run, Jump, Land, Turn, Victory, Defeat.
## The model faces -Z (Godot's forward direction). Origin = between the feet.

const VARIANTS := [
	{"name": "STRIKER", "desc": "Balanced all-rounder with a sport cap and team vest.", "build": 1.0, "skin": Color(0.87, 0.68, 0.53), "pants": Color(0.16, 0.17, 0.2)},
	{"name": "RUNNER", "desc": "Light and agile, headband and racing stripes.", "build": 0.9, "skin": Color(0.55, 0.38, 0.27), "pants": Color(0.24, 0.24, 0.27)},
	{"name": "GUARDIAN", "desc": "Broad shoulders, full helmet with glowing visor.", "build": 1.12, "skin": Color(0.72, 0.53, 0.4), "pants": Color(0.12, 0.13, 0.15)},
	{"name": "ACE", "desc": "Jacket, goggles and a compact backpack.", "build": 1.0, "skin": Color(0.95, 0.8, 0.68), "pants": Color(0.2, 0.22, 0.3)},
]

const SMOOTH := 14.0

var variant := 0
var team_color := Color(0.2, 0.5, 1.0)

# --- animation inputs (set by the owner every frame)
var move_speed := 0.0
var on_floor := true
var vertical_velocity := 0.0
var turn_rate := 0.0
var emote := ""  # "", "victory", "defeat"
var crouch := false
var armed := true
var recoil := 0.0
var weapon_id := -1
var weapon_node: Node3D
## Accent trim: "standard", "gold", "neon", "carbon", "prism".
var trim := "standard"

# --- rig
var hips: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D

var _meshes: Array[MeshInstance3D] = []
var _team_mats: Array[StandardMaterial3D] = []
var _accent_mats: Array[StandardMaterial3D] = []
var _phase := 0.0
var _time := 0.0
var _land_timer := 0.0
var _was_on_floor := true
var _first_person := false
var _hips_base := 0.95
var _crouch_amt := 0.0


func build(p_variant: int, p_color: Color) -> void:
	for c in get_children():
		c.queue_free()
	_meshes.clear()
	_team_mats.clear()
	_accent_mats.clear()
	variant = clampi(p_variant, 0, VARIANTS.size() - 1)
	team_color = p_color
	var v: Dictionary = VARIANTS[variant]
	var w: float = v.build
	var m_team := _mat(team_color, 0.5, 0.05, true)
	var m_dark := _mat(Color(0.11, 0.12, 0.15), 0.7)
	var m_pants := _mat(v.pants, 0.85)
	var m_skin := _mat(v.skin, 0.75)
	var m_shoe := _mat(Color(0.93, 0.94, 0.96), 0.6)
	var m_sole := _mat(Color(0.08, 0.08, 0.09), 0.9)
	var m_accent := _accent_mat()
	var m_eye := _mat(Color(0.05, 0.05, 0.07), 0.3)

	# ---- hips / pelvis
	hips = _pivot(self, Vector3(0, _hips_base, 0))
	_box(hips, Vector3(0, -0.03, 0), Vector3(0.34 * w, 0.2, 0.22), m_pants)
	_box(hips, Vector3(0, 0.06, 0), Vector3(0.36 * w, 0.06, 0.24), m_dark)  # belt
	# ---- torso
	torso = _pivot(hips, Vector3(0, 0.08, 0))
	_box(torso, Vector3(0, 0.12, 0), Vector3(0.34 * w, 0.2, 0.21), m_team)  # abdomen
	_box(torso, Vector3(0, 0.34, 0), Vector3(0.42 * w, 0.28, 0.25), m_team)  # chest
	_box(torso, Vector3(0, 0.3, -0.128), Vector3(0.07, 0.34, 0.01), m_accent)  # front light strip
	_box(torso, Vector3(0, 0.32, 0.13), Vector3(0.26 * w, 0.3, 0.03), m_dark)  # back plate
	_box(torso, Vector3(0, 0.36, 0.148), Vector3(0.18 * w, 0.04, 0.01), m_accent)
	_cyl(torso, Vector3(0, 0.52, 0), 0.06, 0.08, m_skin)  # neck
	# ---- head
	head = _pivot(torso, Vector3(0, 0.56, 0))
	_sphere(head, Vector3(0, 0.13, 0), Vector3(0.125, 0.145, 0.13), m_skin)
	_box(head, Vector3(-0.045, 0.15, -0.118), Vector3(0.03, 0.025, 0.02), m_eye)
	_box(head, Vector3(0.045, 0.15, -0.118), Vector3(0.03, 0.025, 0.02), m_eye)
	_box(head, Vector3(0, 0.11, -0.13), Vector3(0.03, 0.04, 0.03), m_skin)  # nose
	_build_headgear(v, m_team, m_dark, m_accent)
	# ---- arms
	var sx := 0.21 * w + 0.05
	arm_l = _pivot(torso, Vector3(-sx, 0.45, 0))
	arm_r = _pivot(torso, Vector3(sx, 0.45, 0))
	for side in [arm_l, arm_r]:
		_sphere(side, Vector3(0, 0, 0), Vector3(0.08, 0.08, 0.08) * w, m_team)  # shoulder
		_capsule(side, Vector3(0, -0.15, 0), 0.055 * w, 0.3, m_team)  # upper arm sleeve
	fore_l = _pivot(arm_l, Vector3(0, -0.3, 0))
	fore_r = _pivot(arm_r, Vector3(0, -0.3, 0))
	for f in [fore_l, fore_r]:
		_capsule(f, Vector3(0, -0.12, 0), 0.047, 0.26, m_skin)
		_box(f, Vector3(0, -0.06, 0), Vector3(0.1, 0.05, 0.1), m_dark)  # wrist band
		_sphere(f, Vector3(0, -0.27, 0), Vector3(0.055, 0.06, 0.05), m_skin)  # hand
	# ---- legs
	leg_l = _pivot(hips, Vector3(-0.1 * w, -0.08, 0))
	leg_r = _pivot(hips, Vector3(0.1 * w, -0.08, 0))
	for l in [leg_l, leg_r]:
		_capsule(l, Vector3(0, -0.2, 0), 0.075 * w, 0.42, m_pants)
		_box(l, Vector3(0, -0.2, -0.07), Vector3(0.1, 0.06, 0.02), m_accent)
	shin_l = _pivot(leg_l, Vector3(0, -0.4, 0))
	shin_r = _pivot(leg_r, Vector3(0, -0.4, 0))
	for s in [shin_l, shin_r]:
		_box(s, Vector3(0, -0.01, -0.06), Vector3(0.13, 0.12, 0.05), m_team)  # knee pad
		_capsule(s, Vector3(0, -0.2, 0), 0.062, 0.36, m_pants)
		_box(s, Vector3(0, -0.405, -0.04), Vector3(0.13, 0.11, 0.27), m_shoe)
		_box(s, Vector3(0, -0.455, -0.04), Vector3(0.14, 0.03, 0.28), m_sole)
		_box(s, Vector3(0, -0.37, -0.12), Vector3(0.1, 0.03, 0.06), m_accent)
	weapon_node = null
	var prev_weapon := weapon_id
	weapon_id = -1
	set_weapon(maxi(prev_weapon, 0))
	if trim != "standard":
		set_trim(trim)
	set_first_person(_first_person)


## Puts the weapon model into the right hand.
func set_weapon(i: int) -> void:
	if i == weapon_id and weapon_node != null:
		return
	weapon_id = i
	if weapon_node:
		for mi in weapon_node.find_children("*", "MeshInstance3D", true, false):
			_meshes.erase(mi)
		weapon_node.queue_free()
	if fore_r == null:
		return
	weapon_node = Weapons.build_mesh(i, team_color)
	weapon_node.position = Vector3(0, -0.27, -0.02)
	weapon_node.rotation.x = -PI * 0.5
	fore_r.add_child(weapon_node)
	for mi in weapon_node.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
	set_first_person(_first_person)


func _build_headgear(v: Dictionary, m_team: Material, m_dark: Material, m_accent: Material) -> void:
	match variant:
		0:  # STRIKER: sport cap
			var cap := _sphere(head, Vector3(0, 0.19, 0), Vector3(0.135, 0.11, 0.14), m_team)
			cap.position.y = 0.2
			_box(head, Vector3(0, 0.22, -0.15), Vector3(0.2, 0.025, 0.14), m_dark)
			_box(head, Vector3(0, 0.29, 0), Vector3(0.04, 0.02, 0.04), m_accent)
		1:  # RUNNER: hair + headband
			_sphere(head, Vector3(0, 0.21, 0.01), Vector3(0.13, 0.09, 0.135), _mat(Color(0.1, 0.07, 0.05), 0.9))
			_box(head, Vector3(0, 0.19, 0), Vector3(0.27, 0.04, 0.27), m_team)
			_box(head, Vector3(0, 0.19, -0.137), Vector3(0.08, 0.03, 0.01), m_accent)
		2:  # GUARDIAN: full helmet with visor + shoulder pads
			_sphere(head, Vector3(0, 0.15, 0.0), Vector3(0.155, 0.17, 0.16), m_team)
			var visor := _mat(Color(0.05, 0.08, 0.1), 0.15, 0.6)
			visor.emission_enabled = true
			visor.emission = team_color.lightened(0.3)
			visor.emission_energy_multiplier = 0.8
			_accent_mats.append(visor)
			_box(head, Vector3(0, 0.15, -0.135), Vector3(0.22, 0.07, 0.06), visor)
			_box(head, Vector3(0, 0.3, 0.0), Vector3(0.05, 0.05, 0.22), m_dark)
			_box(torso, Vector3(-0.3, 0.5, 0), Vector3(0.18, 0.07, 0.24), m_dark)
			_box(torso, Vector3(0.3, 0.5, 0), Vector3(0.18, 0.07, 0.24), m_dark)
		3:  # ACE: spiky hair, goggles, backpack, collar
			var hair := _mat(Color(0.85, 0.7, 0.35), 0.9)
			for i in 5:
				var a := -0.5 + i * 0.25
				_cone(head, Vector3(sin(a) * 0.08, 0.27, cos(a) * 0.06 + 0.02), 0.05, 0.12, hair, Vector3(-0.5 + i * 0.05, 0, a * 0.6))
			_sphere(head, Vector3(0, 0.2, 0.02), Vector3(0.13, 0.08, 0.13), hair)
			_box(head, Vector3(0, 0.2, -0.005), Vector3(0.27, 0.035, 0.27), m_dark)
			_box(head, Vector3(-0.05, 0.2, -0.135), Vector3(0.07, 0.05, 0.03), m_accent)
			_box(head, Vector3(0.05, 0.2, -0.135), Vector3(0.07, 0.05, 0.03), m_accent)
			_box(torso, Vector3(0, 0.3, 0.19), Vector3(0.28, 0.32, 0.13), m_dark)
			_box(torso, Vector3(0, 0.36, 0.26), Vector3(0.2, 0.04, 0.01), m_accent)
			_box(torso, Vector3(0, 0.49, 0), Vector3(0.3, 0.06, 0.27), m_team)


# ---------------------------------------------------------------- appearance
func set_team_color(c: Color) -> void:
	team_color = c
	for m in _team_mats:
		m.albedo_color = c
	_apply_accent(_accent_color())


func set_trim(t: String) -> void:
	trim = t
	_apply_accent(_accent_color())
	for m in _team_mats:
		m.albedo_color = team_color.darkened(0.45) if trim == "carbon" else team_color
		m.metallic = 0.6 if trim == "gold" else 0.05


func _accent_color() -> Color:
	match trim:
		"gold": return Color(1.0, 0.8, 0.3)
		"neon": return Color(0.35, 1.0, 0.55)
		"carbon": return Color(0.75, 0.78, 0.82)
		"prism": return Color.from_hsv(fmod(_time * 0.25, 1.0), 0.75, 1.0)
	return team_color.lightened(0.35)


func _apply_accent(c: Color) -> void:
	for m in _accent_mats:
		m.emission = c
		if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			m.albedo_color = c


## In first person the body only casts shadows so it never blocks the camera.
func set_first_person(enable: bool) -> void:
	_first_person = enable
	for mi in _meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if enable else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func play_emote(e: String) -> void:
	emote = e


# ---------------------------------------------------------------- animation
func _process(delta: float) -> void:
	if hips == null:
		return
	_time += delta
	var k := 1.0 - exp(-SMOOTH * delta)
	if trim == "prism":
		_apply_accent(_accent_color())

	if on_floor and not _was_on_floor and vertical_velocity < -2.0:
		_land_timer = 0.22
	_was_on_floor = on_floor
	_land_timer = maxf(0.0, _land_timer - delta)

	_crouch_amt = move_toward(_crouch_amt, 1.0 if crouch else 0.0, delta * 6.0)
	recoil = maxf(0.0, recoil - delta * 8.0)
	if weapon_node:
		weapon_node.visible = emote == "" and armed
	if emote == "victory":
		_anim_victory(k)
		return
	if emote == "defeat":
		_anim_defeat(k)
		return
	if not on_floor:
		_anim_air(k)
		_arms_armed(k, 0.0)
		return

	var walk := clampf(move_speed / 4.0, 0.0, 1.0)
	var run := clampf((move_speed - 4.8) / 2.6, 0.0, 1.0)
	var turning := move_speed < 0.6 and absf(turn_rate) > 1.2
	if move_speed > 0.2:
		_phase += delta * (4.0 + move_speed * 1.25)
	elif turning:
		_phase += delta * 9.0
	var sw := sin(_phase)
	var leg_amp := 0.55 * walk + 0.4 * run
	var arm_amp := 0.45 * walk + 0.55 * run
	if turning:
		leg_amp = 0.25
		arm_amp = 0.1
	var land_c := _land_timer / 0.22
	var c := _crouch_amt
	if c > 0.01:
		leg_amp *= 0.5

	_rot(leg_l, sw * leg_amp - land_c * 0.6 + 1.05 * c, 0.0, k)
	_rot(leg_r, -sw * leg_amp - land_c * 0.6 + 1.05 * c, 0.0, k)
	_rot(shin_l, -maxf(0.0, -sw) * (0.6 * walk + 0.7 * run) - 0.08 - land_c * 1.1 - 1.55 * c, 0.0, k)
	_rot(shin_r, -maxf(0.0, sw) * (0.6 * walk + 0.7 * run) - 0.08 - land_c * 1.1 - 1.55 * c, 0.0, k)
	var breathe := sin(_time * 2.2) * 0.03 * (1.0 - walk)
	if not (armed and weapon_node):
		_rot(arm_l, -sw * arm_amp + breathe, -0.1 - breathe, k)
		_rot(arm_r, sw * arm_amp + breathe, 0.1 + breathe, k)
		_rot(fore_l, 0.25 + 0.9 * run + 0.2 * walk, 0.0, k)
		_rot(fore_r, 0.25 + 0.9 * run + 0.2 * walk, 0.0, k)
	_rot(torso, -0.05 * walk - 0.2 * run - land_c * 0.2 - 0.18 * c, 0.0, k)
	torso.rotation.y = lerpf(torso.rotation.y, clampf(turn_rate * 0.06, -0.35, 0.35) + sw * 0.08 * run, k)
	_rot(head, 0.05 * walk + 0.12 * run + 0.15 * c, 0.0, k)
	var bob := absf(cos(_phase)) * (0.035 * walk + 0.05 * run)
	var idle_bob := sin(_time * 2.2) * 0.008 * (1.0 - walk)
	hips.position.y = lerpf(hips.position.y, _hips_base - 0.02 * walk - 0.05 * run + bob + idle_bob - land_c * 0.14 - 0.4 * c, k)
	_arms_armed(k, run)


## Arms hold the weapon forward (lowered while sprinting). Recoil kicks it up.
func _arms_armed(k: float, run: float) -> void:
	if not armed or weapon_node == null:
		return
	var lift := 1.4 - 0.75 * run + recoil * 0.25
	_rot(arm_r, lift, 0.08, k)
	_rot(fore_r, 0.15 + recoil * 0.15, 0.0, k)
	_rot(arm_l, lift - 0.15, 0.55, k)
	_rot(fore_l, 0.55, 0.0, k)


func _anim_air(k: float) -> void:
	var rising := vertical_velocity > 0.0
	_rot(leg_l, 0.7 if rising else 0.35, 0.0, k)
	_rot(leg_r, -0.15 if rising else 0.1, 0.0, k)
	_rot(shin_l, -1.1 if rising else -0.5, 0.0, k)
	_rot(shin_r, -0.5 if rising else -0.4, 0.0, k)
	if not (armed and weapon_node):
		_rot(arm_l, 0.9, -0.5, k)
		_rot(arm_r, 0.9, 0.5, k)
		_rot(fore_l, 0.6, 0.0, k)
		_rot(fore_r, 0.6, 0.0, k)
	_rot(torso, -0.1, 0.0, k)
	_rot(head, 0.0, 0.0, k)
	hips.position.y = lerpf(hips.position.y, _hips_base, k)


func _anim_victory(k: float) -> void:
	var wave := sin(_time * 9.0)
	_rot(arm_l, 2.9 + wave * 0.15, -0.35, k)
	_rot(arm_r, 2.9 - wave * 0.15, 0.35, k)
	_rot(fore_l, 0.3, 0.0, k)
	_rot(fore_r, 0.3, 0.0, k)
	var hop := absf(sin(_time * 5.0))
	_rot(leg_l, 0.2 * hop, 0.0, k)
	_rot(leg_r, 0.2 * hop, 0.0, k)
	_rot(shin_l, -0.4 * hop, 0.0, k)
	_rot(shin_r, -0.4 * hop, 0.0, k)
	_rot(torso, 0.12, 0.0, k)
	torso.rotation.y = lerpf(torso.rotation.y, 0.0, k)
	_rot(head, 0.25, 0.0, k)
	hips.position.y = lerpf(hips.position.y, _hips_base + hop * 0.18, k)


func _anim_defeat(k: float) -> void:
	_rot(arm_l, 0.15, -0.05, k)
	_rot(arm_r, 0.15, 0.05, k)
	_rot(fore_l, 0.2, 0.0, k)
	_rot(fore_r, 0.2, 0.0, k)
	_rot(leg_l, 0.35, 0.0, k)
	_rot(leg_r, 0.35, 0.0, k)
	_rot(shin_l, -0.7, 0.0, k)
	_rot(shin_r, -0.7, 0.0, k)
	_rot(torso, -0.45, 0.0, k)
	torso.rotation.y = lerpf(torso.rotation.y, 0.0, k)
	_rot(head, -0.5, 0.0, k)
	hips.position.y = lerpf(hips.position.y, _hips_base - 0.13, k)


func _rot(n: Node3D, x: float, z: float, k: float) -> void:
	n.rotation.x = lerp_angle(n.rotation.x, x, k)
	n.rotation.z = lerp_angle(n.rotation.z, z, k)


# ---------------------------------------------------------------- mesh helpers
func _mat(c: Color, rough := 0.7, metal := 0.0, team := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if team:
		_team_mats.append(m)
	return m


func _accent_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = team_color.lightened(0.35)
	m.emission_enabled = true
	m.emission = team_color.lightened(0.35)
	_accent_mats.append(m)
	return m


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	_meshes.append(mi)
	return mi


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _add_mesh(parent, bm, pos, mat)


func _sphere(parent: Node3D, pos: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 10
	sm.rings = 6
	var mi := _add_mesh(parent, sm, pos, mat)
	mi.scale = radii
	return mi


func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = maxf(height, radius * 2.0 + 0.01)
	cm.radial_segments = 8
	cm.rings = 2
	return _add_mesh(parent, cm, pos, mat)


func _cyl(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	return _add_mesh(parent, cm, pos, mat)


func _cone(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 5
	cm.rings = 1
	var mi := _add_mesh(parent, cm, pos, mat)
	mi.rotation = rot
	return mi
