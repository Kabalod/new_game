class_name LaneSoldier
extends Node
## Mind of a trooper in the "Битва баз" mode: walks through its side's gathering zone onto the
## road, then on to the enemy castle, fighting everything on the way (attack-move).
## Added to the unit by LaneSide.

## How often it checks that it still has something to do, seconds.
const THINK_INTERVAL: float = 0.5

## Where the enemy castle stands.
var goal: Vector3 = Vector3.ZERO
## Gathering zone at the start of the road (passed first).
var rally: Vector3 = Vector3.ZERO
var rally_radius: float = 3.5
## Building that sent this unit (for the info panel).
var source_name: String = ""
## Skills from the building's upgrades (for the info panel).
var skills: Array[UnitSkill] = []

var _unit: Unit
var _think_left: float = 0.0
var _past_rally: bool = false


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null, "LaneSoldier must be a direct child of a Unit")
	_think_left = randf() * THINK_INTERVAL
	_unit.order_attack_move.call_deferred(_next_point())


func _physics_process(delta: float) -> void:
	_think_left -= delta
	if _think_left > 0.0 or _unit.is_dead:
		return
	_think_left = THINK_INTERVAL
	var was_past: bool = _past_rally
	var point: Vector3 = _next_point()
	# The attack-move ended (reached the point, or the castle target is gone): go on.
	# Never in the middle of a swing: a new order would cancel the hit.
	var idle: bool = _unit.current_order == Unit.Order.STOP or _unit.current_order == Unit.Order.HOLD
	var walking_to_rally: bool = _unit.current_order == Unit.Order.ATTACK_MOVE and _past_rally and not was_past
	if (idle or walking_to_rally) and _unit.attack_phase == Unit.AttackPhase.NONE:
		_unit.order_attack_move(point)


## The gathering zone until it is passed, then the enemy castle.
func _next_point() -> Vector3:
	if not _past_rally:
		var here: Vector3 = _unit.global_position
		var flat := Vector2(here.x - rally.x, here.z - rally.z)
		var ahead: float = (here - rally).dot(goal - rally)
		if flat.length() <= rally_radius or ahead > 0.0:
			_past_rally = true
	return goal if _past_rally else rally
