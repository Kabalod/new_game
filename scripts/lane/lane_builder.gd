class_name LaneBuilder
extends Node
## Brain of the builder of the "Битва баз" mode. Child of the builder unit. Takes the building
## sites of its side in the order they were placed, walks up to each and builds it
## (LaneBuilding.add_work); with nothing to build it waits behind the castle. The player can
## send it anywhere (RMB): it goes there and stays (to buy at the castle or to guard with the wand)
## until a new building is placed. Never goes past the tower lines toward the enemy.

## Builds when its edge is this close to the site's edge, meters.
const WORK_REACH: float = 1.2
## Looks for a new job this often while idle, seconds.
const LOOK_INTERVAL: float = 0.3
## Hammer swing: the builder's visual bobs while working.
const SWING_SPEED: float = 9.0
const SWING_SIZE: float = 0.12

## Errands the player gives (they come before building): put an item down, pick a chest up.
enum Task { NONE, DROP, PICK_UP, MOVE }

## Does the errand when this close to its spot, meters.
const TASK_REACH: float = 1.0

var side: LaneSide
var job: LaneBuilding = null
var task: Task = Task.NONE
var task_point: Vector3 = Vector3.ZERO
var task_slot: int = -1
var task_chest: ItemChest = null
## The item being carried to the drop spot (the errand ends if it left its slot meanwhile).
var task_item: LaneItemData = null

var _unit: Unit
var _look_left: float = 0.0
var _walking_to: Vector3 = Vector3.INF
var _swing: float = 0.0
## Sent somewhere by the player: stays there and doesn't build until resume_work().
var holding: bool = false


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null and side != null, "LaneBuilder needs a Unit parent and a side")


func is_busy() -> bool:
	return job != null


## A new errand replaces the old one; building waits until it is done.
func give_task(kind: Task, point: Vector3, slot: int = -1, chest: ItemChest = null) -> void:
	task = kind
	task_point = point
	task_slot = slot
	task_chest = chest
	task_item = side.items[slot] if slot >= 0 else null
	if job != null:
		_drop_job()
	_walking_to = Vector3.INF


## RMB: walk to `point` and stay there (the current site waits in the queue).
func order_move(point: Vector3) -> void:
	give_task(Task.MOVE, _clamp(point))
	holding = true


## A new building was placed: back to building (and home when idle).
func resume_work() -> void:
	holding = false
	if task == Task.MOVE:
		task = Task.NONE
		_walking_to = Vector3.INF
	_look_left = 0.0


## Walks to the errand's spot and does it. Returns true while there is an errand.
func _do_task() -> bool:
	if task == Task.NONE:
		return false
	if task == Task.PICK_UP and (task_chest == null or not is_instance_valid(task_chest)):
		task = Task.NONE  # somebody took it
		return false
	if task == Task.DROP and side.items[task_slot] != task_item:
		task = Task.NONE  # sold meanwhile
		return false
	if UnitMover.flat_distance(_unit.global_position, task_point) > TASK_REACH + _unit.data.body_radius:
		_go_to(task_point)
		if task == Task.MOVE and _walking_to != Vector3.INF and _unit.current_order == Unit.Order.STOP:
			task = Task.NONE  # as close as it can get
		return true
	if task == Task.MOVE:
		pass
	elif task == Task.DROP:
		side.put_item_down(task_slot, task_point)
	else:
		side.take_item(task_chest)
	task = Task.NONE
	task_chest = null
	_unit.order_stop()
	_walking_to = Vector3.INF
	return true


func _physics_process(delta: float) -> void:
	if _unit.is_dead:
		_drop_job()
		return
	# Pushed past the towers by the crowd: back home side.
	var here: Vector3 = _unit.global_position
	if not _allowed(here):
		_walking_to = Vector3.INF
		_go_to(_clamp(here))
		return
	if _do_task():
		_set_swing(0.0)
		return
	if holding:
		_set_swing(0.0)
		return
	if job != null and (not is_instance_valid(job) or job.is_dead or job.is_ready()):
		job = null
	if job == null:
		_look_left -= delta
		if _look_left > 0.0:
			return
		_look_left = LOOK_INTERVAL
		job = side.take_build_job(_unit)
		if job == null:
			_go_to(side.get_builder_home())
			_set_swing(0.0)
			return
	var gap: float = _unit.edge_distance_to(job)
	if gap > WORK_REACH:
		_go_to(_approach_point())
		_set_swing(0.0)
		return
	if _unit.current_order != Unit.Order.STOP:
		_unit.order_stop()
		_walking_to = Vector3.INF
	_unit.turn_towards(_unit.flat_direction_to(job.global_position), delta)
	_swing += delta * SWING_SPEED
	_set_swing(absf(sin(_swing)))
	if job.add_work(delta):
		job = null
		_set_swing(0.0)


func _drop_job() -> void:
	if job != null and is_instance_valid(job) and job.builder == _unit:
		job.builder = null
	job = null


## The spot on the site's edge facing the builder.
func _approach_point() -> Vector3:
	var from_site: Vector3 = _unit.global_position - job.global_position
	from_site.y = 0.0
	if from_site.length() < 0.01:
		from_site = Vector3(1.0, 0.0, 0.0)
	return job.global_position + from_site.normalized() * (job.data.body_radius + _unit.data.body_radius + 0.4)


## On the own side of the tower lines.
func _allowed(point: Vector3) -> bool:
	return (point.x - side.get_builder_limit_x()) * side.forward <= 0.01


func _clamp(point: Vector3) -> Vector3:
	var limit: float = side.get_builder_limit_x() - side.forward * 0.5
	if (point.x - limit) * side.forward > 0.0:
		point.x = limit
	return point


func _go_to(point: Vector3) -> void:
	point = _clamp(point)
	if _walking_to.distance_to(point) < 0.5:
		return
	if UnitMover.flat_distance(_unit.global_position, point) < 0.6:
		return
	_walking_to = point
	_unit.order_move(point)


func _set_swing(amount: float) -> void:
	if _unit.model != null:
		_unit.model.working = amount > 0.0
		return
	var visual: Node3D = _unit.get_node_or_null("Visual") as Node3D
	if visual != null:
		visual.position.y = amount * SWING_SIZE
