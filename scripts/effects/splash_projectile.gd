class_name SplashProjectile
extends Projectile
## Area attack on the ground (catapults): the shell flies in an arc to the spot where the target
## stood at the shot and hits every enemy on the ground around that spot. Full damage at the spot,
## less and less farther from it, none past `UnitData.splash_radius` of the shooter.
## Flying units are never hit. A target that walked away in time takes no damage.

## Arc height as a share of the flight distance.
@export_range(0.0, 1.0, 0.05) var arc_height: float = 0.3
## Shown where the shell lands (an expanding ring; its `end_radius` is set to the splash radius).
@export var impact_scene: PackedScene

var _team: Unit.Team = Unit.Team.PLAYER
var _radius: float = 0.0
var _from: Vector3 = Vector3.ZERO
var _to: Vector3 = Vector3.ZERO
var _distance: float = 0.0
var _flight_time: float = 0.1
var _time: float = 0.0


func launch(source: Unit, target: Unit, damage: float, speed: float, ignore_armor: bool = false) -> void:
	_source = source
	_team = source.team
	_damage = damage
	_ignore_armor = ignore_armor
	_radius = source.data.splash_radius
	_from = source.get_aim_point()
	_to = Vector3(target.global_position.x, 0.0, target.global_position.z)
	_distance = Vector2(_to.x - _from.x, _to.z - _from.z).length()
	_flight_time = maxf(_distance / speed, 0.1)
	global_position = _from


func _physics_process(delta: float) -> void:
	_time += delta
	var t: float = clampf(_time / _flight_time, 0.0, 1.0)
	var point: Vector3 = _from.lerp(_to, t)
	point.y += arc_height * _distance * 4.0 * t * (1.0 - t)
	global_position = point
	if t >= 1.0:
		_explode()
		queue_free()


## How much of the damage a body gets: 1 at the spot, down to 0 at the splash radius edge.
## Distance is counted to the body's edge, so big bodies (buildings) are easier to hit.
static func falloff(distance_to_edge: float, radius: float) -> float:
	if radius <= 0.0:
		return 1.0 if distance_to_edge <= 0.0 else 0.0
	return clampf(1.0 - distance_to_edge / radius, 0.0, 1.0)


func _explode() -> void:
	var source: Unit = _source if is_instance_valid(_source) else null
	for node: Node in get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null or unit.is_dead or unit.team == _team or unit.is_flying():
			continue
		var flat := Vector2(unit.global_position.x - _to.x, unit.global_position.z - _to.z)
		var factor: float = falloff(maxf(0.0, flat.length() - unit.data.body_radius), _radius)
		if factor > 0.0:
			unit.take_damage(_damage * factor, source, _ignore_armor)
	if impact_scene != null:
		var ring: Node3D = impact_scene.instantiate()
		ring.set("end_radius", maxf(_radius, 0.5))
		get_parent().add_child(ring)
		ring.global_position = _to + Vector3(0.0, 0.1, 0.0)
