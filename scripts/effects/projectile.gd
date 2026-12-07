class_name Projectile
extends Node3D
## Flies to a unit and deals damage on arrival (ranged attacks).
## If the target disappears on the way, the projectile flies to its last position and vanishes.

const HIT_DISTANCE: float = 0.3

var _source: Unit
var _target: Unit
var _damage: float = 0.0
var _speed: float = 14.0
var _ignore_armor: bool = false
var _last_target_point: Vector3


## Call right after adding the projectile to the scene.
func launch(source: Unit, target: Unit, damage: float, speed: float, ignore_armor: bool = false) -> void:
	_ignore_armor = ignore_armor
	_source = source
	_target = target
	_damage = damage
	_speed = speed
	global_position = source.get_aim_point()
	_last_target_point = target.get_aim_point()


func _physics_process(delta: float) -> void:
	var target_alive: bool = _target != null and is_instance_valid(_target) and not _target.is_dead
	if target_alive:
		_last_target_point = _target.get_aim_point()
	var to_target: Vector3 = _last_target_point - global_position
	var step: float = _speed * delta
	if to_target.length() <= maxf(step, HIT_DISTANCE):
		if target_alive:
			var source: Unit = _source if is_instance_valid(_source) else null
			_target.take_damage(_damage, source, _ignore_armor)
		queue_free()
		return
	global_position += to_target.normalized() * step
	var ahead: Vector3 = _last_target_point - global_position
	# look_at fails when the point is (almost) here or straight above/below.
	if ahead.length() > 0.01 and Vector2(ahead.x, ahead.z).length() > 0.001:
		look_at(_last_target_point)
