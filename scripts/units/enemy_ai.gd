class_name EnemyAI
extends Node
## Simple enemy brain. Put it as a child of an enemy Unit.
## - Attacks a hostile unit that comes within `acquire_range` (from UnitData).
## - Gives up when it is `leash_range` away from where it stood, and walks back.
##   While walking back it ignores everything.

## How often the AI looks around, in seconds (cheaper than every frame).
@export var think_interval: float = 0.2

var _unit: Unit
var _home: Vector3
var _returning: bool = false
var _think_left: float = 0.0


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null, "EnemyAI must be a direct child of a Unit")
	_home = _unit.global_position
	_unit.move_finished.connect(_on_move_finished)


func _physics_process(delta: float) -> void:
	_think_left -= delta
	if _think_left > 0.0 or _unit.is_dead:
		return
	_think_left = think_interval

	if _returning:
		return
	if _unit.global_position.distance_to(_home) > _unit.data.leash_range:
		_returning = true
		_unit.order_move(_home)
		return
	if _unit.current_order == Unit.Order.ATTACK:
		return
	var target: Unit = _unit.find_nearest_hostile(_unit.data.acquire_range)
	if target != null:
		_unit.order_attack(target)


func _on_move_finished() -> void:
	_returning = false
