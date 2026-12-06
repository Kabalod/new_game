class_name LaneSoldier
extends Node
## Mind of a trooper in the "Битва баз" mode: walks to the enemy castle and fights
## everything on the way (attack-move). Added to the unit by LaneSide.

## How often it checks that it still has something to do, seconds.
const THINK_INTERVAL: float = 0.5

## Where the enemy castle stands.
var goal: Vector3 = Vector3.ZERO
## Building that sent this unit (for the info panel).
var source_name: String = ""
## Skills from the building's upgrades (for the info panel).
var skills: Array[UnitSkill] = []

var _unit: Unit
var _think_left: float = 0.0


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null, "LaneSoldier must be a direct child of a Unit")
	_think_left = randf() * THINK_INTERVAL
	_unit.order_attack_move.call_deferred(goal)


func _physics_process(delta: float) -> void:
	_think_left -= delta
	if _think_left > 0.0 or _unit.is_dead:
		return
	_think_left = THINK_INTERVAL
	# The attack-move ended (reached the point, or the castle target is gone): go on.
	# Never in the middle of a swing: a new order would cancel the hit.
	var idle: bool = _unit.current_order == Unit.Order.STOP or _unit.current_order == Unit.Order.HOLD
	if idle and _unit.attack_phase == Unit.AttackPhase.NONE:
		_unit.order_attack_move(goal)
