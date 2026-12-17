class_name MatchRecorder
extends Node
## Records the whole match at 20 Hz (positions, poses, shots, tags) so it can be
## replayed: the killcam shows the last seconds before the player was tagged out,
## and the results screen offers a full match replay with a free camera.
## Works the same on the host, offline and on network clients (it only reads
## the actors' visible state).

const RATE := 20.0
const STRIDE := 10   # x, y, z, yaw, speed, on_floor, vy, crouch, weapon, out
const MAX_SECONDS := 20.0 * 60.0

var m: Node
var meta: Array = []                    # per actor: {name, team, variant, color, trim}
var actor_refs: Array = []
var times := PackedFloat32Array()
var frames: Array[PackedFloat32Array] = []
var shots: Array = []                   # [t, idx, muzzle, dirs, weapon]
var tags: Array = []                    # [t, tagger_idx, target_idx]
var t := 0.0
var _acc := 0.0
var recording := true


func setup(p_match: Node) -> void:
	m = p_match
	name = "Recorder"


func index_of(a: Node) -> int:
	var i := actor_refs.find(a)
	if i >= 0:
		return i
	actor_refs.append(a)
	meta.append({
		"name": String(a.display_name), "team": int(a.team), "variant": int(a.variant),
		"color": a.team_color, "trim": String(a.model.trim) if a.model else "standard",
		"look": a.model.look.duplicate() if a.model and "look" in a.model else {},
	})
	return actor_refs.size() - 1


func _physics_process(delta: float) -> void:
	if not recording or m == null or m.state in ["loading", "waiting"]:
		return
	t += delta
	_acc += delta
	if _acc < 1.0 / RATE:
		return
	_acc = 0.0
	for a in m.actors:
		index_of(a)
	var f := PackedFloat32Array()
	f.resize(actor_refs.size() * STRIDE)
	for i in actor_refs.size():
		var a = actor_refs[i]
		var o := i * STRIDE
		if not is_instance_valid(a):
			f[o + 9] = 1.0
			continue
		var p: Vector3 = a.global_position
		f[o] = p.x
		f[o + 1] = p.y
		f[o + 2] = p.z
		f[o + 3] = a.model.rotation.y if a.model else a.look_yaw
		f[o + 4] = Vector2(a.velocity.x, a.velocity.z).length()
		f[o + 5] = 1.0 if a.is_on_floor() else 0.0
		f[o + 6] = a.velocity.y
		f[o + 7] = 1.0 if a.crouching else 0.0
		f[o + 8] = float(a.weapon_index)
		f[o + 9] = 1.0 if a.is_out else 0.0
	times.append(t)
	frames.append(f)
	if times.size() > int(MAX_SECONDS * RATE):
		times = times.slice(1)
		frames.pop_front()
		while not shots.is_empty() and float(shots[0][0]) < times[0]:
			shots.pop_front()


func add_shot(a: Node, muzzle: Vector3, dirs: Array, weapon_i: int) -> void:
	if recording:
		shots.append([t, index_of(a), muzzle, dirs.duplicate(), weapon_i])


func add_tag(tagger: Node, target: Node) -> void:
	if recording and tagger and target:
		tags.append([t, index_of(tagger), index_of(target)])


func duration() -> float:
	return times[times.size() - 1] - times[0] if times.size() > 1 else 0.0


func start_time() -> float:
	return times[0] if times.size() > 0 else 0.0


func end_time() -> float:
	return times[times.size() - 1] if times.size() > 0 else 0.0


## Interpolated pose of actor `i` at time `at`: {pos, yaw, speed, floor, vy, crouch, weapon, out}
func sample(i: int, at: float) -> Dictionary:
	var n := times.size()
	if n == 0:
		return {}
	var hi := times.bsearch(at)
	hi = clampi(hi, 1, n - 1) if n > 1 else 0
	var lo := maxi(0, hi - 1)
	var fa: PackedFloat32Array = frames[lo]
	var fb: PackedFloat32Array = frames[hi]
	var o := i * STRIDE
	if o + STRIDE > fa.size() or o + STRIDE > fb.size():
		if o + STRIDE > fb.size():
			return {"out": true}
		fa = fb
	var k := 0.0
	if hi != lo:
		k = clampf((at - times[lo]) / maxf(times[hi] - times[lo], 0.0001), 0.0, 1.0)
	var pa := Vector3(fa[o], fa[o + 1], fa[o + 2])
	var pb := Vector3(fb[o], fb[o + 1], fb[o + 2])
	var out := (fa[o + 9] if k < 0.5 else fb[o + 9]) > 0.5
	if pa.distance_to(pb) > 6.0:   # respawn jump: no sliding across the map
		pa = pb if k >= 0.5 else pa
		pb = pa
	return {
		"pos": pa.lerp(pb, k),
		"yaw": lerp_angle(fa[o + 3], fb[o + 3], k),
		"speed": lerpf(fa[o + 4], fb[o + 4], k),
		"floor": (fa[o + 5] if k < 0.5 else fb[o + 5]) > 0.5,
		"vy": lerpf(fa[o + 6], fb[o + 6], k),
		"crouch": (fa[o + 7] if k < 0.5 else fb[o + 7]) > 0.5,
		"weapon": int(fb[o + 8]),
		"out": out,
	}
