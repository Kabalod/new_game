class_name GhostWalk
extends Node
## While its unit has the GhostWalk buff (invisibility potion), the unit walks through its own
## side's units: collisions with allies nearby are switched off both ways and the unit stops
## steering around others. Enemies still block it. Removes itself (and the exceptions) when the
## buff ends.

const BUFF_ID: StringName = &"potion_invisibility"
const NODE_NAME: StringName = &"GhostWalk"
## Allies this close get the collision exception, meters.
const REACH: float = 5.0
const INTERVAL: float = 0.2

var _unit: Unit
var _ignored: Array[Unit] = []
var _left: float = 0.0


## Starts (or keeps) ghost walking on `unit`.
static func start(unit: Unit) -> void:
	if unit.get_node_or_null(NodePath(NODE_NAME)) != null:
		return
	var walker := GhostWalk.new()
	walker.name = NODE_NAME
	unit.add_child(walker)


func _ready() -> void:
	_unit = get_parent() as Unit
	_unit.set_avoidance_enabled(false)


func _physics_process(delta: float) -> void:
	if _unit.is_dead or not _unit.has_buff(BUFF_ID):
		_stop()
		return
	_left -= delta
	if _left > 0.0:
		return
	_left = INTERVAL
	for other: Unit in UnitGrid.units_near(get_tree(), _unit.global_position, REACH):
		if other == _unit or other.team != _unit.team or _ignored.has(other):
			continue
		_unit.add_collision_exception_with(other)
		other.add_collision_exception_with(_unit)
		_ignored.append(other)


func _stop() -> void:
	for other: Unit in _ignored:
		if is_instance_valid(other):
			_unit.remove_collision_exception_with(other)
			other.remove_collision_exception_with(_unit)
	_ignored.clear()
	_unit.set_avoidance_enabled(true)
	queue_free()
