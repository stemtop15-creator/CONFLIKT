class_name Weapons
extends RefCounted
## Stylised sci-fi tag weapons (no real-world firearms).
## Hits drain the target's ENERGY; at zero the target is tagged out.

const MAX_HP := 100.0
const REGEN_DELAY := 3.5
const REGEN_RATE := 30.0

const DEFS := [
	{"id": "blaster", "name": "PULSE BLASTER", "damage": 20.0, "rate": 0.16, "mag": 24, "reload": 1.6,
	 "speed": 75.0, "range": 45.0, "pellets": 1, "spread": 0.7, "auto": true, "sound": "shoot_blaster"},
	{"id": "scatter", "name": "SCATTER", "damage": 13.0, "rate": 0.8, "mag": 6, "reload": 2.0,
	 "speed": 55.0, "range": 16.0, "pellets": 7, "spread": 5.5, "auto": false, "sound": "shoot_scatter"},
	{"id": "rail", "name": "RAIL LANCE", "damage": 70.0, "rate": 1.1, "mag": 4, "reload": 2.3,
	 "speed": 0.0, "range": 80.0, "pellets": 1, "spread": 0.0, "auto": false, "sound": "shoot_rail"},
]


static func def(i: int) -> Dictionary:
	return DEFS[clampi(i, 0, DEFS.size() - 1)]


## Random direction inside a cone of `degrees` around dir.
static func spread_dir(dir: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return dir.normalized()
	var a := deg_to_rad(degrees) * sqrt(randf())
	var t := randf() * TAU
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var side := dir.cross(up).normalized()
	var up2 := side.cross(dir).normalized()
	return (dir.normalized() * cos(a) + (side * cos(t) + up2 * sin(t)) * sin(a)).normalized()


## Low-poly weapon mesh pointing along local -Z (used by characters and the FPS view).
static func build_mesh(i: int, color: Color) -> Node3D:
	var root := Node3D.new()
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.13, 0.14, 0.17)
	dark.metallic = 0.6
	dark.roughness = 0.4
	var light := StandardMaterial3D.new()
	light.albedo_color = Color(0.78, 0.8, 0.84)
	light.metallic = 0.4
	light.roughness = 0.35
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color.lightened(0.35)
	match def(i).id:
		"blaster":
			_box(root, Vector3(0, 0, -0.08), Vector3(0.08, 0.11, 0.34), light)
			_box(root, Vector3(0, 0.065, -0.1), Vector3(0.05, 0.03, 0.22), dark)
			_cyl(root, Vector3(0, 0.01, -0.33), 0.025, 0.2, dark)
			_box(root, Vector3(0.042, 0.0, -0.08), Vector3(0.01, 0.03, 0.26), glow)
			_box(root, Vector3(0, -0.09, 0.03), Vector3(0.05, 0.12, 0.06), dark)
		"scatter":
			_box(root, Vector3(0, 0, -0.1), Vector3(0.12, 0.12, 0.4), dark)
			_cyl(root, Vector3(-0.03, 0.02, -0.36), 0.028, 0.16, light)
			_cyl(root, Vector3(0.03, 0.02, -0.36), 0.028, 0.16, light)
			_cyl(root, Vector3(0, -0.05, -0.12), 0.06, 0.12, light)
			_box(root, Vector3(0, 0.07, -0.1), Vector3(0.13, 0.015, 0.3), glow)
			_box(root, Vector3(0, -0.1, 0.05), Vector3(0.055, 0.13, 0.06), dark)
		_:
			_box(root, Vector3(0, 0, -0.12), Vector3(0.07, 0.09, 0.56), dark)
			_cyl(root, Vector3(0, 0.0, -0.55), 0.022, 0.36, light)
			for k in 3:
				var ring := _cyl(root, Vector3(0, 0, -0.42 - k * 0.09), 0.04, 0.025, glow)
				ring.scale = Vector3.ONE
			_box(root, Vector3(0, 0.07, -0.05), Vector3(0.04, 0.05, 0.16), light)
			_box(root, Vector3(0, -0.09, 0.06), Vector3(0.05, 0.12, 0.06), dark)
	return root


static func _box(parent: Node3D, pos: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, pos: Vector3, r: float, length: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation.x = PI * 0.5
	parent.add_child(mi)
	return mi
