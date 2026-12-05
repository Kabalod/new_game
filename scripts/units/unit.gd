class_name Unit
extends CharacterBody3D
## Base unit: moves along the navigation mesh by orders.
## Hero and enemies are built on top of this script.

## Emitted when the unit reaches the destination of a move order.
signal move_finished

@export var data: UnitData

@onready var _agent: NavigationAgent3D = $NavigationAgent3D

var _is_moving: bool = false


func _ready() -> void:
	assert(data != null, "Unit '%s' has no UnitData assigned" % name)


## Order: walk to a point on the ground.
func order_move(point: Vector3) -> void:
	_agent.target_position = point
	_is_moving = true


## Order: stop immediately.
func order_stop() -> void:
	_is_moving = false
	velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if not _is_moving:
		return
	if _agent.is_navigation_finished():
		order_stop()
		move_finished.emit()
		return

	var direction: Vector3 = _agent.get_next_path_position() - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	direction = direction.normalized()
	var angle_left: float = _turn_towards(direction, delta)
	if angle_left > deg_to_rad(data.max_move_angle):
		velocity = Vector3.ZERO
		return
	velocity = direction * data.move_speed
	move_and_slide()


## Turns the unit toward `direction` (flat, normalized) no faster than turn_speed.
## Returns how many radians are still left to turn.
## The unit's front is -Z, the Godot convention.
func _turn_towards(direction: Vector3, delta: float) -> float:
	var target_angle: float = atan2(-direction.x, -direction.z)
	rotation.y = rotate_toward(rotation.y, target_angle, deg_to_rad(data.turn_speed) * delta)
	return absf(angle_difference(rotation.y, target_angle))
