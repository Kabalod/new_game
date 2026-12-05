class_name EnemyAI
extends Node
## Simple enemy brain. Put it as a child of an enemy Unit.
## - Attacks a hostile unit that comes within `acquire_range` (from UnitData).
## - Gives up the chase when it is `leash_range` away from where the chase started,
##   and for `ignore_after_leash` seconds doesn't pick new targets.
## - With a goal (wave enemies) it walks to the goal; without one (dummies) it walks home.

## How often the AI looks around, in seconds (cheaper than every frame).
@export var think_interval: float = 0.2
@export var ignore_after_leash: float = 3.0

var _unit: Unit
var _home: Vector3
var _goal: Vector3
var _has_goal: bool = false
var _chase_origin: Vector3
var _ignore_left: float = 0.0
var _think_left: float = 0.0


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null, "EnemyAI must be a direct child of a Unit")
	# Home is read one frame later: spawners set the position right after adding the unit.
	_set_home.call_deferred()
	_unit.order_changed.connect(_on_order_changed)


func _set_home() -> void:
	_home = _unit.global_position


## Wave enemies: where to walk when not fighting (the base).
func set_goal(point: Vector3) -> void:
	_goal = point
	_has_goal = true
	_resume()


func _physics_process(delta: float) -> void:
	_ignore_left = maxf(0.0, _ignore_left - delta)
	_think_left -= delta
	if _think_left > 0.0 or _unit.is_dead:
		return
	_think_left = think_interval

	if _unit.current_order == Unit.Order.ATTACK:
		if _unit.global_position.distance_to(_chase_origin) > _unit.data.leash_range:
			_ignore_left = ignore_after_leash
			_resume()
		return
	if _ignore_left <= 0.0:
		var target: Unit = _unit.find_nearest_hostile(_unit.data.acquire_range)
		if target != null:
			_unit.order_attack(target)
			return
	if _unit.current_order == Unit.Order.STOP and _unit.find_nearest_hostile(_unit.data.attack_range) == null:
		var destination: Vector3 = _goal if _has_goal else _home
		if _unit.global_position.distance_to(destination) > 1.0:
			_resume()


## Any attack order (ours or from outside) starts a chase from where the unit stands now.
func _on_order_changed(order: Unit.Order) -> void:
	if order == Unit.Order.ATTACK:
		_chase_origin = _unit.global_position


func _resume() -> void:
	_unit.order_move(_goal if _has_goal else _home)
