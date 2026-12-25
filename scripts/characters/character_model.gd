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

## Appearance editor options (CHARACTER → CUSTOMIZE LOOK).
const HEADGEAR := ["CLASS DEFAULT", "SPORT CAP", "HEADBAND", "FULL HELMET", "GOGGLES", "SHORT HAIR", "MOHAWK", "BEANIE"]
const SUITS := [
	{"name": "CHARCOAL", "dark": Color(0.11, 0.12, 0.15), "pants": Color(-1, 0, 0)},
	{"name": "ARCTIC", "dark": Color(0.78, 0.8, 0.84), "pants": Color(0.66, 0.68, 0.72)},
	{"name": "OLIVE", "dark": Color(0.2, 0.24, 0.14), "pants": Color(0.3, 0.33, 0.2)},
	{"name": "NAVY", "dark": Color(0.07, 0.09, 0.2), "pants": Color(0.12, 0.15, 0.3)},
	{"name": "SAND", "dark": Color(0.45, 0.38, 0.26), "pants": Color(0.62, 0.55, 0.4)},
	{"name": "GRAPHITE", "dark": Color(0.3, 0.31, 0.33), "pants": Color(0.2, 0.2, 0.22)},
]
const VISORS := [
	{"name": "TEAM", "color": Color(-1, 0, 0)}, {"name": "CYAN", "color": Color(0.2, 0.95, 1.0)},
	{"name": "LIME", "color": Color(0.55, 1.0, 0.3)}, {"name": "AMBER", "color": Color(1.0, 0.7, 0.2)},
	{"name": "MAGENTA", "color": Color(1.0, 0.3, 0.85)}, {"name": "WHITE", "color": Color(0.95, 0.95, 1.0)},
]
const EMBLEMS := ["NONE", "STAR", "BOLT", "RING", "CHEVRON", "DIAMOND", "CROSS"]
const SKINS := [Color(-1, 0, 0), Color(0.96, 0.82, 0.7), Color(0.87, 0.68, 0.53), Color(0.72, 0.53, 0.4), Color(0.55, 0.38, 0.27), Color(0.36, 0.25, 0.18)]
const SKIN_NAMES := ["CLASS DEFAULT", "LIGHT", "FAIR", "TAN", "BROWN", "DARK"]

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
## Weapon skin id (Rewards.SKINS).
var weapon_skin := "standard"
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
## Shared material of the low-cost shadow casters (one per bone, see _merge_bone).
static var _shadow_mat: StandardMaterial3D
static var _far_mat: StandardMaterial3D
## Distance where characters switch to their simplified one-surface-per-bone look.
const FAR_LOD := 24.0
var _team_mats: Array[StandardMaterial3D] = []
var _accent_mats: Array[StandardMaterial3D] = []
var _phase := 0.0
var _time := 0.0
var _land_timer := 0.0
var _was_on_floor := true
var _first_person := false
var _hips_base := 0.95
var _crouch_amt := 0.0

var _face_mat: StandardMaterial3D
var _face_expr := ""
var _blink_t := 2.0
static var _faces: Dictionary = {}


## Procedurally painted face texture (transparent background).
static func face_texture(expr: String) -> Texture2D:
	if _faces.has(expr):
		return _faces[expr]
	var w := 128
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var dark := Color(0.12, 0.08, 0.06)
	var mouth_c := Color(0.45, 0.16, 0.14)
	for sx: int in [-1, 1]:
		var cx := 64 + sx * 26
		var cy := 40
		match expr:
			"blink":
				_ellipse(img, cx, cy + 2, 11, 2, dark)
			"hurt":
				for k in 9:  # squeezed eyes ><
					_ellipse(img, cx - 6 + k + 0, cy - 4 + (k if sx < 0 else 8 - k) / 2, 2, 2, dark)
			"happy":
				for k in 17:  # ^ ^
					var x := cx - 8 + k
					_ellipse(img, x, cy + 2 - int(5.0 * sin(PI * k / 16.0)), 2, 2, dark)
			_:
				_ellipse(img, cx, cy, 13, 11, Color(0.97, 0.97, 0.95))
				_ellipse(img, cx + (1 if expr == "sad" else 0), cy + 1, 8, 9, Color(0.24, 0.16, 0.1))
				_ellipse(img, cx, cy + 1, 4, 5, Color(0.04, 0.03, 0.03))
				_ellipse(img, cx + 3, cy - 4, 2, 2, Color(1, 1, 1))
		# brows
		var tilt := 0.0
		match expr:
			"hurt": tilt = 0.35
			"sad": tilt = -0.35
			"happy": tilt = -0.1
		for k in 20:
			var x := cx - 10 + k
			var y := cy - 16 - int(tilt * (k - 10) * sx)
			_ellipse(img, x, y, 1, 2, dark)
	# mouth
	match expr:
		"happy":
			for k in 25:
				_ellipse(img, 52 + k, 79 + int(7.0 * sin(PI * k / 24.0)), 2, 2, mouth_c)
		"sad":
			for k in 21:
				_ellipse(img, 54 + k, 86 - int(5.0 * sin(PI * k / 20.0)), 1, 2, mouth_c)
		"hurt":
			_ellipse(img, 64, 83, 9, 6, mouth_c)
			_ellipse(img, 64, 81, 7, 2, Color(0.95, 0.95, 0.92))
		_:
			for k in 21:
				_ellipse(img, 54 + k, 82 + int(2.0 * sin(PI * k / 20.0)), 1, 2, mouth_c)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_faces[expr] = t
	return t


static func _ellipse(img: Image, cx: int, cy: int, rx: int, ry: int, c: Color) -> void:
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var dx := float(x - cx) / maxf(0.5, rx)
			var dy := float(y - cy) / maxf(0.5, ry)
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, c)


func _update_face(delta: float) -> void:
	if _face_mat == null:
		return
	_blink_t -= delta
	var want := "idle"
	if emote == "victory":
		want = "happy"
	elif emote == "defeat":
		want = "sad"
	elif _flinch > 0.35:
		want = "hurt"
	elif _blink_t < 0.0:
		want = "blink"
		if _blink_t < -0.12:
			_blink_t = randf_range(2.0, 5.0)
	if want != _face_expr:
		_face_expr = want
		_face_mat.albedo_texture = face_texture(want)


## Customisation: {head, suit, visor, emblem, skin} (indices into the lists above).
var look: Dictionary = {}
## Animation inputs added for smoother motion.
var move_local := Vector2.ZERO   # x = strafe (right +), y = forward (+)
var aim_pitch := 0.0             # radians, + = looking up
var _flinch := 0.0
var _sway_t := 0.0


## Random look for bots (variety on the field).
static func random_look() -> Dictionary:
	return {"head": randi_range(-1, HEADGEAR.size() - 2), "suit": randi() % SUITS.size(), "visor": randi() % VISORS.size(),
		"emblem": randi() % EMBLEMS.size(), "skin": randi() % SKINS.size()}


static func default_look() -> Dictionary:
	return {"head": -1, "suit": 0, "visor": 0, "emblem": 0, "skin": 0}


func apply_look(l: Dictionary) -> void:
	look = default_look()
	for k in l.keys():
		look[k] = int(l[k])
	if hips != null:
		build(variant, team_color)


func flinch(amount := 1.0) -> void:
	_flinch = clampf(_flinch + amount, 0.0, 1.2)


func build(p_variant: int, p_color: Color) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_meshes.clear()
	_team_mats.clear()
	_accent_mats.clear()
	if look.is_empty():
		look = default_look()
	variant = clampi(p_variant, 0, VARIANTS.size() - 1)
	team_color = p_color
	var v: Dictionary = VARIANTS[variant]
	var w: float = v.build
	var suit: Dictionary = SUITS[clampi(int(look.get("suit", 0)), 0, SUITS.size() - 1)]
	var skin_i := clampi(int(look.get("skin", 0)), 0, SKINS.size() - 1)
	var skin_c: Color = v.skin if skin_i == 0 else SKINS[skin_i]
	var pants_c: Color = v.pants if (suit.pants as Color).r < 0.0 else suit.pants
	var m_team := _mat(team_color, 0.45, 0.08, true)
	var m_dark := _mat(suit.dark, 0.65)
	var m_pants := _mat(pants_c, 0.85)
	var m_skin := _mat(skin_c, 0.72)
	var m_shoe := _mat(Color(0.93, 0.94, 0.96), 0.55)
	var m_sole := _mat(Color(0.08, 0.08, 0.09), 0.9)
	var m_glove := _mat(suit.dark.darkened(0.25), 0.6)
	var m_accent := _accent_mat()
	var m_eye := _mat(Color(0.05, 0.05, 0.07), 0.3)
	var m_white := _mat(Color(0.95, 0.95, 0.97), 0.4)

	# ---- hips / pelvis
	hips = _pivot(self, Vector3(0, _hips_base, 0))
	_box(hips, Vector3(0, -0.03, 0), Vector3(0.34 * w, 0.2, 0.22), m_pants)
	_box(hips, Vector3(0, 0.06, 0), Vector3(0.37 * w, 0.06, 0.245), m_dark)       # belt
	_box(hips, Vector3(0, 0.06, -0.125), Vector3(0.07, 0.045, 0.012), m_accent)  # buckle light
	for sx: float in [-1.0, 1.0]:
		_box(hips, Vector3(0.17 * w * sx, -0.05, 0.02), Vector3(0.03, 0.14, 0.12), m_dark)  # side pouches
	# ---- torso (abdomen + chest plate with bevels, back plate, collar)
	torso = _pivot(hips, Vector3(0, 0.08, 0))
	_lathe_y(torso, Vector3.ZERO, [Vector2(0.11, 0.0), Vector2(0.125, 0.1), Vector2(0.15, 0.28), Vector2(0.155, 0.42), Vector2(0.12, 0.5), Vector2(0.06, 0.54)],
		_fabric(m_dark), Vector2(1.25 * w, 0.78))                                     # rounded under-suit
	_bevel(torso, Vector3(0, 0.13, -0.012), Vector3(0.29 * w, 0.15, 0.2), m_team, 0.025)    # abdomen plate
	_bevel(torso, Vector3(0, 0.335, 0), Vector3(0.42 * w, 0.26, 0.25), m_team, 0.04)       # chest plate
	_bevel(torso, Vector3(0, 0.46, 0.0), Vector3(0.36 * w, 0.05, 0.22), m_team, 0.018)      # upper chest
	_box(torso, Vector3(0, 0.22, 0), Vector3(0.38 * w, 0.04, 0.23), m_dark)        # waist seam
	for sx: float in [-1.0, 1.0]:
		_box(torso, Vector3(0.205 * w * sx, 0.33, 0), Vector3(0.025, 0.22, 0.2), m_dark)  # side panels
	_box(torso, Vector3(0, 0.3, -0.128), Vector3(0.06, 0.3, 0.012), m_accent)      # front light strip
	_box(torso, Vector3(0, 0.32, 0.13), Vector3(0.27 * w, 0.3, 0.035), m_dark)     # back plate
	_box(torso, Vector3(0, 0.38, 0.15), Vector3(0.18 * w, 0.035, 0.012), m_accent)
	_box(torso, Vector3(0, 0.26, 0.15), Vector3(0.12 * w, 0.025, 0.012), m_accent)
	var collar := _torus(torso, Vector3(0, 0.5, 0), 0.07, 0.105, m_dark)
	collar.scale = Vector3(1.0, 0.6, 0.95)
	_cyl(torso, Vector3(0, 0.53, 0), 0.058, 0.08, m_skin)                          # neck
	_build_emblem(int(look.get("emblem", 0)), m_white)
	# ---- head (skull, jaw, ears, eyes, brows, nose, mouth)
	head = _pivot(torso, Vector3(0, 0.57, 0))
	_sphere(head, Vector3(0, 0.135, 0), Vector3(0.122, 0.142, 0.128), m_skin)
	_sphere(head, Vector3(0, 0.075, -0.02), Vector3(0.1, 0.075, 0.105), m_skin)   # jaw
	for sx: float in [-1.0, 1.0]:
		_sphere(head, Vector3(0.122 * sx, 0.13, 0.01), Vector3(0.022, 0.035, 0.02), m_skin)  # ears

	_box(head, Vector3(0, 0.128, -0.131), Vector3(0.022, 0.03, 0.022), m_skin)     # nose
	# Painted face (eyes, brows, mouth) with expressions and blinking
	_face_mat = StandardMaterial3D.new()
	_face_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_face_mat.alpha_scissor_threshold = 0.5
	_face_mat.albedo_texture = face_texture("idle")
	_face_mat.roughness = 0.6
	var fq := QuadMesh.new()
	fq.size = Vector2(0.16, 0.12)
	var face := MeshInstance3D.new()
	face.name = "Face"
	face.mesh = fq
	face.material_override = _face_mat
	face.position = Vector3(0, 0.132, -0.1335)
	face.rotation.y = PI
	head.add_child(face)
	_meshes.append(face)
	_face_expr = "idle"
	var style := int(look.get("head", -1))
	if style < 0:
		style = [0, 1, 2, 3][variant]
	_build_headgear(style, m_team, m_dark, m_accent)
	_build_body_extras(m_team, m_dark, m_accent)
	# ---- arms (shoulder armour, sleeves, elbow pads, gloves)
	var sx2 := 0.21 * w + 0.05
	arm_l = _pivot(torso, Vector3(-sx2, 0.45, 0))
	arm_r = _pivot(torso, Vector3(sx2, 0.45, 0))
	for side in [arm_l, arm_r]:
		var sgn := -1.0 if side == arm_l else 1.0
		_sphere(side, Vector3(0, 0, 0), Vector3(0.085, 0.085, 0.085) * w, m_team)
		var pad := _box(side, Vector3(0.03 * sgn, 0.035, 0), Vector3(0.12, 0.05, 0.15) * w, m_dark)  # shoulder plate
		pad.rotation.z = 0.35 * sgn
		_lathe_y(side, Vector3.ZERO, [Vector2(0.05 * w, 0.02), Vector2(0.06 * w, -0.03), Vector2(0.056 * w, -0.13), Vector2(0.047 * w, -0.26), Vector2(0.043, -0.31)], m_team)
		_box(side, Vector3(0.0, -0.17, -0.052 * w), Vector3(0.02, 0.16, 0.01), m_accent)  # sleeve stripe
	fore_l = _pivot(arm_l, Vector3(0, -0.3, 0))
	fore_r = _pivot(arm_r, Vector3(0, -0.3, 0))
	for f in [fore_l, fore_r]:
		_sphere(f, Vector3(0, 0.0, 0.01), Vector3(0.05, 0.05, 0.055), m_dark)   # elbow pad
		_lathe_y(f, Vector3.ZERO, [Vector2(0.045, 0.01), Vector2(0.05, -0.05), Vector2(0.043, -0.17), Vector2(0.035, -0.245)], m_skin)
		_box(f, Vector3(0, -0.07, 0), Vector3(0.105, 0.06, 0.105), m_dark)       # wrist guard
		_box(f, Vector3(0, -0.07, -0.054), Vector3(0.05, 0.02, 0.006), m_accent)
		_sphere(f, Vector3(0, -0.265, 0), Vector3(0.058, 0.064, 0.052), m_glove)  # glove
		_box(f, Vector3(0, -0.31, -0.012), Vector3(0.07, 0.05, 0.06), m_glove)    # fingers
	# ---- legs (thighs with stripe, knee pads, shins, detailed sneakers)
	leg_l = _pivot(hips, Vector3(-0.1 * w, -0.08, 0))
	leg_r = _pivot(hips, Vector3(0.1 * w, -0.08, 0))
	for l in [leg_l, leg_r]:
		var sgn2 := -1.0 if l == leg_l else 1.0
		_lathe_y(l, Vector3.ZERO, [Vector2(0.075 * w, 0.03), Vector2(0.088 * w, -0.04), Vector2(0.08 * w, -0.24), Vector2(0.062 * w, -0.39), Vector2(0.058, -0.42)], _fabric(m_pants))
		_box(l, Vector3(0.075 * w * sgn2, -0.2, 0), Vector3(0.012, 0.3, 0.035), m_accent)  # side stripe
		_box(l, Vector3(0.06 * w * sgn2, -0.12, 0.01), Vector3(0.04, 0.1, 0.1), m_dark)   # thigh pocket
	shin_l = _pivot(leg_l, Vector3(0, -0.4, 0))
	shin_r = _pivot(leg_r, Vector3(0, -0.4, 0))
	for s in [shin_l, shin_r]:
		_box(s, Vector3(0, -0.01, -0.062), Vector3(0.135, 0.13, 0.05), m_team)  # knee pad
		_box(s, Vector3(0, 0.03, -0.088), Vector3(0.1, 0.015, 0.006), m_accent)
		_lathe_y(s, Vector3.ZERO, [Vector2(0.058, 0.01), Vector2(0.066, -0.09), Vector2(0.056, -0.24), Vector2(0.045, -0.33)], _fabric(m_pants))
		_box(s, Vector3(0, -0.3, 0), Vector3(0.12, 0.06, 0.12), m_dark)          # ankle cuff
		_box(s, Vector3(0, -0.4, -0.04), Vector3(0.13, 0.11, 0.27), m_shoe)
		_box(s, Vector3(0, -0.38, -0.175), Vector3(0.12, 0.07, 0.03), m_shoe)    # toe cap
		_box(s, Vector3(0, -0.455, -0.04), Vector3(0.142, 0.032, 0.285), m_sole)
		_box(s, Vector3(0, -0.355, -0.1), Vector3(0.08, 0.012, 0.1), m_dark)     # laces
		_box(s, Vector3(0.067, -0.4, -0.04), Vector3(0.006, 0.05, 0.18), m_accent)
		_box(s, Vector3(-0.067, -0.4, -0.04), Vector3(0.006, 0.05, 0.18), m_accent)
	# Merge the many small parts of every bone into one mesh (few draw calls).
	for bone in [hips, torso, head, arm_l, arm_r, fore_l, fore_r, leg_l, leg_r, shin_l, shin_r]:
		_merge_bone(bone)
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
	weapon_node = Weapons.build_mesh(i, team_color, weapon_skin)
	weapon_node.position = Vector3(0, -0.27, -0.02)
	weapon_node.rotation.x = -PI * 0.5
	fore_r.add_child(weapon_node)
	for mi in weapon_node.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
		mi.set_meta("no_shadow", true)   # small detailed parts: not worth extra shadow draws
		(mi as MeshInstance3D).visibility_range_end = 30.0   # far weapons are barely visible: skip them
	set_first_person(_first_person)


func _visor_color() -> Color:
	var vc: Color = VISORS[clampi(int(look.get("visor", 0)), 0, VISORS.size() - 1)].color
	return team_color.lightened(0.3) if vc.r < 0.0 else vc


func _visor_mat() -> StandardMaterial3D:
	var visor := _mat(Color(0.05, 0.08, 0.1), 0.12, 0.6)
	visor.emission_enabled = true
	visor.emission = _visor_color()
	visor.emission_energy_multiplier = 1.0
	return visor


func _build_headgear(style: int, m_team: Material, m_dark: Material, m_accent: Material) -> void:
	var hair := _mat(Color(0.1, 0.07, 0.05), 0.9)
	match style:
		0:  # SPORT CAP
			var cap := _sphere(head, Vector3(0, 0.2, 0), Vector3(0.135, 0.11, 0.14), m_team)
			cap.position.y = 0.205
			_box(head, Vector3(0, 0.222, -0.15), Vector3(0.2, 0.022, 0.14), m_dark)
			_box(head, Vector3(0, 0.292, 0), Vector3(0.04, 0.02, 0.04), m_accent)
			_box(head, Vector3(0, 0.25, -0.13), Vector3(0.06, 0.04, 0.01), m_accent)
		1:  # HEADBAND + hair
			_sphere(head, Vector3(0, 0.215, 0.012), Vector3(0.13, 0.09, 0.135), hair)
			_box(head, Vector3(0, 0.195, 0), Vector3(0.265, 0.04, 0.27), m_team)
			_box(head, Vector3(0, 0.195, -0.137), Vector3(0.08, 0.03, 0.01), m_accent)
			_box(head, Vector3(0, 0.2, 0.15), Vector3(0.04, 0.03, 0.06), m_team)   # knot
		2:  # FULL HELMET with visor
			_sphere(head, Vector3(0, 0.15, 0.0), Vector3(0.155, 0.17, 0.16), m_team)
			_box(head, Vector3(0, 0.15, -0.135), Vector3(0.22, 0.07, 0.06), _visor_mat())
			_box(head, Vector3(0, 0.3, 0.0), Vector3(0.05, 0.05, 0.22), m_dark)
			for sx: float in [-1.0, 1.0]:
				_cyl(head, Vector3(0.15 * sx, 0.14, 0), 0.03, 0.02, m_dark).rotation.z = PI * 0.5
		3:  # GOGGLES + spiky hair
			var hc := _mat(Color(0.85, 0.7, 0.35), 0.9)
			for i in 5:
				var a := -0.5 + i * 0.25
				_cone(head, Vector3(sin(a) * 0.08, 0.27, cos(a) * 0.06 + 0.02), 0.05, 0.12, hc, Vector3(-0.5 + i * 0.05, 0, a * 0.6))
			_sphere(head, Vector3(0, 0.2, 0.02), Vector3(0.13, 0.08, 0.13), hc)
			_box(head, Vector3(0, 0.2, -0.005), Vector3(0.27, 0.035, 0.27), m_dark)
			var lens := _visor_mat()
			_box(head, Vector3(-0.05, 0.2, -0.135), Vector3(0.07, 0.05, 0.03), lens)
			_box(head, Vector3(0.05, 0.2, -0.135), Vector3(0.07, 0.05, 0.03), lens)
		4:  # SHORT HAIR
			_sphere(head, Vector3(0, 0.215, 0.015), Vector3(0.13, 0.085, 0.134), hair)
			_box(head, Vector3(0, 0.235, -0.11), Vector3(0.18, 0.03, 0.04), hair)
		5:  # MOHAWK
			_sphere(head, Vector3(0, 0.2, 0.015), Vector3(0.126, 0.07, 0.13), _mat(Color(0.25, 0.2, 0.16), 0.9))
			var mo := _mat(team_color.lightened(0.15), 0.7)
			for i in 6:
				var z := -0.09 + i * 0.04
				_box(head, Vector3(0, 0.27 + sin(i * 0.6) * 0.015, z), Vector3(0.035, 0.1 - absf(i - 2.5) * 0.012, 0.035), mo)
		6:  # BEANIE
			_sphere(head, Vector3(0, 0.21, 0.01), Vector3(0.135, 0.12, 0.14), m_team)
			var rim := _torus(head, Vector3(0, 0.18, 0.005), 0.12, 0.14, m_dark)
			rim.scale = Vector3(1.0, 0.8, 1.04)
			_sphere(head, Vector3(0, 0.335, 0.01), Vector3(0.04, 0.04, 0.04), m_accent)
		_:
			_sphere(head, Vector3(0, 0.215, 0.015), Vector3(0.13, 0.085, 0.134), hair)


## Class-specific body parts that do not depend on the chosen headgear.
func _build_body_extras(m_team: Material, m_dark: Material, m_accent: Material) -> void:
	match variant:
		1:  # RUNNER: racing number plate on the back
			_box(torso, Vector3(0, 0.3, 0.152), Vector3(0.2, 0.16, 0.01), _mat(Color(0.95, 0.95, 0.97), 0.5))
		2:  # GUARDIAN: big shoulder pads
			_box(torso, Vector3(-0.3, 0.5, 0), Vector3(0.18, 0.07, 0.24), m_dark)
			_box(torso, Vector3(0.3, 0.5, 0), Vector3(0.18, 0.07, 0.24), m_dark)
			_box(torso, Vector3(-0.3, 0.54, 0), Vector3(0.12, 0.02, 0.18), m_team)
			_box(torso, Vector3(0.3, 0.54, 0), Vector3(0.12, 0.02, 0.18), m_team)
		3:  # ACE: backpack and collar
			_box(torso, Vector3(0, 0.3, 0.19), Vector3(0.28, 0.32, 0.13), m_dark)
			_box(torso, Vector3(0, 0.36, 0.26), Vector3(0.2, 0.04, 0.01), m_accent)
			_box(torso, Vector3(0, 0.49, 0), Vector3(0.3, 0.06, 0.27), m_team)


## Chest emblem chosen in the appearance editor.
func _build_emblem(e: int, m: Material) -> void:
	var p := Vector3(0.09, 0.37, -0.128)
	match e:
		1:  # STAR
			for i in 3:
				var b := _box(torso, p, Vector3(0.07, 0.018, 0.006), m)
				b.rotation.z = i * PI / 3.0
		2:  # BOLT
			var a := _box(torso, p + Vector3(0.008, 0.018, 0), Vector3(0.016, 0.045, 0.006), m)
			a.rotation.z = -0.5
			var b2 := _box(torso, p + Vector3(-0.008, -0.018, 0), Vector3(0.016, 0.045, 0.006), m)
			b2.rotation.z = -0.5
			_box(torso, p, Vector3(0.03, 0.012, 0.006), m)
		3:  # RING
			var r := _torus(torso, p, 0.022, 0.034, m)
			r.rotation.x = PI * 0.5
		4:  # CHEVRON
			for sgn: float in [-1.0, 1.0]:
				var c := _box(torso, p + Vector3(0.016 * sgn, 0, 0), Vector3(0.04, 0.014, 0.006), m)
				c.rotation.z = 0.6 * sgn
		5:  # DIAMOND
			var d := _box(torso, p, Vector3(0.045, 0.045, 0.006), m)
			d.rotation.z = PI * 0.25
		6:  # CROSS
			_box(torso, p, Vector3(0.06, 0.016, 0.006), m)
			_box(torso, p, Vector3(0.016, 0.06, 0.006), m)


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
		if mi.has_meta("proxied"):
			# the bone's ShadowProxy casts the shadow; hide the mesh itself in first person
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = not enable
		elif mi.has_meta("no_shadow"):
			# held weapon: invisible in first person (the view model is drawn instead), no shadow in third
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if enable else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if enable else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func play_emote(e: String) -> void:
	emote = e


# ---------------------------------------------------------------- animation
var _skip_acc := 0.0
var _frame_parity := 0


func _process(delta: float) -> void:
	if hips == null:
		return
	# Far-away or hidden characters animate at half rate (saves CPU, not visible).
	_frame_parity += 1
	if not visible or (_frame_parity % 2 == 1 and _is_far()):
		_skip_acc += delta
		return
	delta += _skip_acc
	_skip_acc = 0.0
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
	_flinch = move_toward(_flinch, 0.0, delta * 4.5)
	_update_face(delta)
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
	# Direction of travel relative to facing: strafing turns the hips,
	# walking backwards plays the cycle in reverse.
	var ang := 0.0
	var back := 1.0
	if move_local.length() > 0.3 and move_speed > 0.4:
		ang = atan2(move_local.x, move_local.y)
		if absf(ang) > 1.95:
			back = -1.0
			ang = ang - signf(ang) * PI
	var hip_twist := clampf(-ang * 0.55, -0.7, 0.7) * walk
	hips.rotation.y = lerp_angle(hips.rotation.y, hip_twist, k * 0.6)
	var sw := sin(_phase) * back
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
	var sway := sin(_time * 0.8) * 0.03 * (1.0 - walk)
	_rot(torso, -0.05 * walk - 0.2 * run * back - land_c * 0.2 - 0.18 * c + _flinch * 0.35 + aim_pitch * 0.15, sway - hip_twist * 0.1, k)
	torso.rotation.y = lerpf(torso.rotation.y, clampf(turn_rate * 0.06, -0.35, 0.35) + sw * 0.08 * run - hip_twist, k)
	_rot(head, 0.05 * walk + 0.12 * run + 0.15 * c + aim_pitch * 0.45 + _flinch * 0.25, -sway * 0.6, k)
	hips.position.x = lerpf(hips.position.x, sin(_time * 0.8) * 0.014 * (1.0 - walk), k)
	var bob := absf(cos(_phase)) * (0.035 * walk + 0.05 * run)
	var idle_bob := sin(_time * 2.2) * 0.008 * (1.0 - walk)
	hips.position.y = lerpf(hips.position.y, _hips_base - 0.02 * walk - 0.05 * run + bob + idle_bob - land_c * 0.14 - 0.4 * c, k)
	_arms_armed(k, run)


## Arms hold the weapon forward (lowered while sprinting). Recoil kicks it up.
func _arms_armed(k: float, run: float) -> void:
	if not armed or weapon_node == null:
		return
	var lift := 1.4 - 0.75 * run + recoil * 0.25 + aim_pitch * 0.8 - _flinch * 0.3 + sin(_phase * 2.0) * 0.035 * clampf(move_speed / 4.0, 0.0, 1.0)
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
## Smooth lathe shape around the bone's Y axis (limbs, torso). profile = [Vector2(radius, y), …] top to bottom.
func _lathe_y(parent: Node3D, pos: Vector3, profile: Array, mat: Material, scale_xz := Vector2.ONE, seg := 14) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := profile.size()
	# side: smooth normals from the profile slope (averaged over neighbouring segments)
	for r in rows:
		var pr: Vector2 = profile[r]
		var prev: Vector2 = profile[maxi(0, r - 1)]
		var next: Vector2 = profile[mini(rows - 1, r + 1)]
		var d := next - prev     # (dr, dy), profile goes top → bottom
		for k in seg + 1:
			var a := TAU * k / seg
			var radial := Vector3(cos(a) / scale_xz.x, 0.0, sin(a) / scale_xz.y).normalized()
			st.set_normal((radial * -d.y + Vector3.UP * d.x).normalized())
			st.set_uv(Vector2(float(k) / seg, float(r) / (rows - 1)))
			st.add_vertex(Vector3(cos(a) * pr.x * scale_xz.x, pr.y, sin(a) * pr.x * scale_xz.y))
	for r in rows - 1:
		for k in seg:
			var i0 := r * (seg + 1) + k
			var i1 := i0 + seg + 1
			# clockwise seen from outside (Godot front faces)
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i0 + 1)
			st.add_index(i0 + 1)
			st.add_index(i1)
			st.add_index(i1 + 1)
	# flat caps
	for end in [0, rows - 1]:
		var pr2: Vector2 = profile[end]
		var up := Vector3.UP if end == 0 else Vector3.DOWN
		var base := rows * (seg + 1) + (0 if end == 0 else seg + 2)
		st.set_normal(up)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(0, pr2.y, 0))
		for k in seg + 1:
			var a := TAU * k / seg
			st.set_normal(up)
			st.add_vertex(Vector3(cos(a) * pr2.x * scale_xz.x, pr2.y, sin(a) * pr2.x * scale_xz.y))
		for k in seg:
			if end == 0:
				st.add_index(base)
				st.add_index(base + 1 + k)
				st.add_index(base + 2 + k)
			else:
				st.add_index(base)
				st.add_index(base + 2 + k)
				st.add_index(base + 1 + k)
	return _add_mesh(parent, st.commit(), pos, mat)


## Bevelled box (chamfered armour plate) built with the weapon builder.
func _bevel(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, bevel: float) -> MeshInstance3D:
	var tmp := Node3D.new()
	var b := WeaponBuilder.new(tmp)
	b.bbox(Vector3.ZERO, size, mat, bevel)
	var mi := b.finish(tmp)
	var mesh := mi.mesh
	tmp.free()
	return _add_mesh(parent, mesh, pos, mat)


## Same colour, fabric texture (woven normal map).
func _fabric(base: StandardMaterial3D) -> StandardMaterial3D:
	var m: StandardMaterial3D = base.duplicate()
	m.normal_enabled = true
	m.normal_texture = WeaponBuilder._noise_tex("fabric", 0.9, 1, true)
	m.normal_scale = 0.45
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 16.0
	return m


func _mat(c: Color, rough := 0.7, metal := 0.0, team := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# soft rim light so characters read well against any background
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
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
	sm.radial_segments = 14
	sm.rings = 8
	var mi := _add_mesh(parent, sm, pos, mat)
	mi.scale = radii
	return mi


func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = maxf(height, radius * 2.0 + 0.01)
	cm.radial_segments = 12
	cm.rings = 3
	return _add_mesh(parent, cm, pos, mat)


## Merges the parts of a bone into at most two meshes: the main shapes and the
## small details (which disappear beyond 30 m — a simple LOD). Parts are grouped
## by material and vertex format so meshes of different kinds never mix.
func _merge_bone(bone: Node3D) -> void:
	var groups := {}       # key -> {st, mat, detail}
	var parts: Array = []
	for c in bone.get_children():
		if not (c is MeshInstance3D) or c.mesh == null or c.name.begins_with("Face"):
			continue
		parts.append(c)
		var mesh: Mesh = c.mesh
		var detail: bool = (mesh.get_aabb().size * c.scale).length() < 0.075
		for si in mesh.get_surface_count():
			var mat: Material = c.material_override if c.material_override else mesh.surface_get_material(si)
			var fmt: int = (mesh.surface_get_format(si) if mesh is ArrayMesh else 0xFFFF) & (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TANGENT)
			var key := "%d_%d_%s" % [mat.get_instance_id() if mat else 0, fmt, detail]
			if not groups.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = {"st": st, "mat": mat, "detail": detail}
			(groups[key].st as SurfaceTool).append_from(mesh, si, c.transform)
	if parts.size() < 2:
		return
	var meshes := {false: ArrayMesh.new(), true: ArrayMesh.new()}
	var mats := {false: [], true: []}
	for key in groups.keys():
		var g: Dictionary = groups[key]
		(g.st as SurfaceTool).commit(meshes[g.detail])
		mats[g.detail].append(g.mat)
	for c in parts:
		_meshes.erase(c)
		bone.remove_child(c)
		c.free()
	for detail in [false, true]:
		var am: ArrayMesh = meshes[detail]
		if am.get_surface_count() == 0:
			continue
		for i in mats[detail].size():
			am.surface_set_material(i, mats[detail][i])
		var mi := MeshInstance3D.new()
		mi.name = "Details" if detail else "Merged"
		mi.mesh = am
		mi.visibility_range_end = FAR_LOD
		mi.visibility_range_end_margin = 2.0
		bone.add_child(mi)
		_meshes.append(mi)
		mi.set_meta("proxied", true)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_shadow_proxy(bone, meshes[false])


## Shadows are drawn up to 4 more times per frame (cascades). Instead of the
## detailed multi-material mesh, every bone casts its shadow with one simple
## single-surface copy (positions only) — far fewer draw calls.
func _add_shadow_proxy(bone: Node3D, src: ArrayMesh) -> void:
	if src.get_surface_count() == 0:
		return
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var base := verts.size()
		verts.append_array(v)
		var nn = arr[Mesh.ARRAY_NORMAL]
		if nn != null and (nn as PackedVector3Array).size() == v.size():
			norms.append_array(nn)
		else:
			for k in v.size():
				norms.append(Vector3.UP)
		var c := _flat_color(src.surface_get_material(si))
		for k in v.size():
			cols.append(c)
		var ii = arr[Mesh.ARRAY_INDEX]
		if ii != null and (ii as PackedInt32Array).size() > 0:
			for k in (ii as PackedInt32Array):
				idx.append(base + k)
		else:
			for k in v.size():
				idx.append(base + k)
	var out := [] 
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	if _shadow_mat == null:
		_shadow_mat = StandardMaterial3D.new()
		_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.surface_set_material(0, _shadow_mat)
	var mi := MeshInstance3D.new()
	mi.name = "ShadowProxy"
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	mi.visibility_range_end = 70.0
	bone.add_child(mi)
	# Far look: the same shape as one vertex-coloured surface (1 draw call per bone).
	var far_arr := []
	far_arr.resize(Mesh.ARRAY_MAX)
	far_arr[Mesh.ARRAY_VERTEX] = verts
	far_arr[Mesh.ARRAY_NORMAL] = norms
	far_arr[Mesh.ARRAY_COLOR] = cols
	far_arr[Mesh.ARRAY_INDEX] = idx
	var fm := ArrayMesh.new()
	fm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, far_arr)
	if _far_mat == null:
		_far_mat = StandardMaterial3D.new()
		_far_mat.vertex_color_use_as_albedo = true
		_far_mat.roughness = 0.75
	fm.surface_set_material(0, _far_mat)
	var far := MeshInstance3D.new()
	far.name = "FarLOD"
	far.mesh = fm
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.visibility_range_begin = FAR_LOD
	far.visibility_range_begin_margin = 2.0
	far.set_meta("proxied", true)
	bone.add_child(far)
	_meshes.append(far)


func _is_far() -> bool:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	return cam != null and cam.global_position.distance_squared_to(global_position) > FAR_LOD * FAR_LOD


## Representative flat colour of a material (for the far LOD).
func _flat_color(m: Material) -> Color:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.emission_enabled and b.emission_energy_multiplier > 0.5:
			return b.emission.lerp(b.albedo_color, 0.3)
		return b.albedo_color
	return Color(0.6, 0.6, 0.6)


func _torus(parent: Node3D, pos: Vector3, inner: float, outer: float, mat: Material) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 18
	tm.ring_segments = 8
	return _add_mesh(parent, tm, pos, mat)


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
