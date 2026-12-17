class_name TargetDummy
extends Actor
## Stationary training target. Can be tagged out and returns to its post.

var home := Vector3.ZERO
var _sway := 0.0


func setup_dummy(p_match: Node, pos: Vector3, yaw: float, idx: int) -> void:
	setup_actor(p_match, 1, Color(1.0, 0.45, 0.2), idx % 4, "TARGET %d" % (idx + 1))
	home = pos
	look_yaw = yaw
	model.armed = false
	add_name_label()


func _ready() -> void:
	global_position = home
	model.rotation.y = look_yaw


func _physics_process(delta: float) -> void:
	actor_tick(delta)
	_sway += delta
	move_actor(Vector3.ZERO, false, false, delta)
	model.rotation.y = look_yaw + sin(_sway * 0.8) * 0.2


func on_respawned() -> void:
	global_position = home
	look_yaw = PI
	shield_time = 0.6
