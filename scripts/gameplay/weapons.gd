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
	# Energy grenade on an arc: explodes on impact (or after the fuse) and hurts everyone around.
	{"id": "nova", "name": "NOVA LAUNCHER", "damage": 55.0, "rate": 0.95, "mag": 3, "reload": 2.4,
	 "speed": 28.0, "range": 60.0, "pellets": 1, "spread": 0.6, "auto": false, "sound": "shoot_nova",
	 "kind": "grenade", "gravity": 16.0, "splash": 4.5, "fuse": 2.2},
	# Short-range lightning that jumps from the target to one more opponent nearby.
	{"id": "arc", "name": "ARC CASTER", "damage": 8.0, "rate": 0.09, "mag": 45, "reload": 2.0,
	 "speed": 0.0, "range": 15.0, "pellets": 1, "spread": 0.4, "auto": true, "sound": "shoot_arc",
	 "kind": "arc", "chain": 6.5},
]


static func kind(i: int) -> String:
	var d := def(i)
	if d.has("kind"):
		return String(d.kind)
	return "hitscan" if float(d.speed) <= 0.0 else "bolt"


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


## Detailed weapon model pointing along local -Z (characters and the FPS view).
static func build_mesh(i: int, color: Color, skin := "standard") -> Node3D:
	return WeaponModels.build(i, color, skin)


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
