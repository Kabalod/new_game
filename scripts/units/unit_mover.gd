class_name UnitMover
extends RefCounted
## Movement of one unit in a crowd. Owned by Unit (not a node).
## Walks the navigation path and steers around other units with RVO avoidance.
## Flying units fly straight to the point (over the forest) without the path and avoidance.
## Gets unstuck at walls and picks free spots around a melee target.
## Bodies also collide, so units can never overlap.

## Melee units look for a free spot around the target in steps of this angle.
const SLOT_STEP: float = deg_to_rad(15.0)
## How often a melee unit looks for a free spot again, seconds.
const SLOT_REFRESH_TIME: float = 0.25
## A body overlaps a spot when it is closer than this share of the two radii.
const SLOT_CLEARANCE: float = 0.9
## After this long without real progress the unit ignores avoidance and walks the path directly
## (slides along walls instead of pushing into a corner).
const UNSTICK_TIME: float = 0.4
## Blocked this long → build a new path from where the unit stands now.
const REPATH_WHEN_BLOCKED_TIME: float = 0.6
## Path corners count as reached from this far (so a crowd doesn't fight for one corner point).
const PATH_CORNER_DISTANCE: float = 1.0
## Tiny turn of the wanted velocity every frame, so the avoidance system answers every frame
## (it stays silent while the wanted velocity doesn't change).
const AVOIDANCE_NUDGE: float = 0.0005

## How long the unit has been walking much slower than it wants (others in the way).
var blocked_time: float = 0.0
## Free spot next to the attack target that this melee unit is walking to.
var slot_point: Vector3 = Vector3.ZERO
var has_slot: bool = false

var _unit: Unit
var _agent: NavigationAgent3D
var _flying: bool = false
## Set by walk() every frame; false = the unit stands still this frame.
var _wants_move: bool = false
## Last velocity from the avoidance system. It answers only when the wanted velocity
## changes, so the last answer is kept and reused.
var _safe_velocity: Vector3 = Vector3.ZERO
var _has_safe_velocity: bool = false
var _nudge_sign: float = 1.0
var _repath_block_left: float = 0.0
var _slot_refresh_left: float = 0.0


func _init(unit: Unit, agent: NavigationAgent3D) -> void:
	_unit = unit
	_agent = agent
	_agent.radius = unit.data.body_radius + 0.05
	_agent.path_desired_distance = maxf(_agent.path_desired_distance, PATH_CORNER_DISTANCE)
	_agent.neighbor_distance = 6.0
	_agent.max_neighbors = 12
	_agent.time_horizon_agents = 0.8
	_flying = unit.is_flying()
	_agent.avoidance_enabled = not _flying
	_agent.velocity_computed.connect(_on_velocity_computed)


## Call before the unit's per-frame logic.
func begin_frame() -> void:
	_wants_move = false


## Call after the unit's per-frame logic: if nothing walked this frame, the unit stands still.
func end_frame() -> void:
	if _wants_move:
		return
	_unit.velocity = Vector3.ZERO
	_agent.velocity = Vector3.ZERO
	_has_safe_velocity = false
	blocked_time = 0.0


## Forgets the slot and the "blocked" timer (on every new order).
func reset() -> void:
	has_slot = false
	_slot_refresh_left = 0.0
	blocked_time = 0.0


func set_target(point: Vector3) -> void:
	_agent.target_position = point


func get_target() -> Vector3:
	return _agent.target_position


func is_finished() -> bool:
	if _flying:
		return flat_distance(_unit.global_position, _agent.target_position) <= _agent.target_desired_distance
	return _agent.is_navigation_finished()


## Dead units drop out of avoidance (others walk through the corpse).
func set_avoidance(enabled: bool) -> void:
	_agent.avoidance_enabled = enabled and not _flying
	if not enabled:
		_has_safe_velocity = false  # no more avoidance answers: the last one is stale


## Moves along the path. The avoidance system (RVO) bends the velocity so units go around
## each other.
func walk(delta: float) -> void:
	var next_point: Vector3 = _agent.target_position
	if not _flying and not _agent.is_navigation_finished():
		next_point = _agent.get_next_path_position()
	var direction: Vector3 = _unit.flat_direction_to(next_point)
	if direction == Vector3.ZERO:
		return
	var angle_left: float = _unit.turn_towards(direction, delta)
	if angle_left > deg_to_rad(_unit.data.max_move_angle):
		return
	_wants_move = true
	var speed: float = _unit.get_move_speed()
	var wanted: Vector3 = direction * speed
	_agent.max_speed = speed
	_nudge_sign = -_nudge_sign
	_agent.velocity = wanted.rotated(Vector3.UP, AVOIDANCE_NUDGE * _nudge_sign)
	if blocked_time > REPATH_WHEN_BLOCKED_TIME:
		_repath_block_left -= delta
		if _repath_block_left <= 0.0:
			_repath_block_left = REPATH_WHEN_BLOCKED_TIME
			_agent.target_position = _agent.target_position  # same goal, new path from here
	var before: Vector3 = _unit.global_position
	var use_avoidance: bool = not _flying and _agent.avoidance_enabled and _has_safe_velocity \
		and blocked_time < UNSTICK_TIME
	_unit.velocity = _safe_velocity if use_avoidance else wanted
	_unit.move_and_slide()
	# Blocked = moving much slower than wanted.
	if flat_distance(before, _unit.global_position) < speed * delta * 0.25:
		blocked_time += delta
	else:
		blocked_time = 0.0


## Looks again for a free spot around `target` a few times per second.
func update_slot(target: Unit, delta: float) -> void:
	_slot_refresh_left -= delta
	if _slot_refresh_left <= 0.0:
		_slot_refresh_left = SLOT_REFRESH_TIME
		has_slot = _find_attack_slot(target)


## Distance from the target's center at which melee attackers stand.
func slot_ring_radius(target: Unit) -> float:
	return target.data.body_radius + _unit.data.body_radius + _unit.data.attack_range * 0.4


## Looks for a free spot around `target`, starting from the side facing this unit.
func _find_attack_slot(target: Unit) -> bool:
	var ring: float = slot_ring_radius(target)
	var center: Vector3 = target.global_position
	var to_me: Vector3 = _unit.global_position - center
	var base_angle: float = atan2(to_me.z, to_me.x)
	var steps: int = ceili(PI / SLOT_STEP)
	var map: RID = _agent.get_navigation_map()
	for i: int in steps + 1:
		for side: int in [1, -1]:
			if i == 0 and side == -1:
				continue
			var angle: float = base_angle + side * i * SLOT_STEP
			var spot: Vector3 = center + Vector3(cos(angle), 0.0, sin(angle)) * ring
			if not _is_spot_free(spot, target):
				continue
			var on_mesh: Vector3 = NavigationServer3D.map_get_closest_point(map, spot)
			if flat_distance(on_mesh, spot) > 0.3:
				continue
			slot_point = spot
			return true
	return false


func _is_spot_free(spot: Vector3, target: Unit) -> bool:
	var tree: SceneTree = _unit.get_tree()
	var reach: float = (UnitGrid.get_max_radius(tree) + _unit.data.body_radius) * SLOT_CLEARANCE
	for other: Unit in UnitGrid.units_near(tree, spot, _unit.data.body_radius):
		if other == _unit or other == target:
			continue
		var clearance: float = (other.data.body_radius + _unit.data.body_radius) * SLOT_CLEARANCE
		if flat_distance(spot, other.global_position) < clearance:
			return false
	for other: Unit in UnitGrid.claims_near(tree, spot, reach):
		if other == _unit or other == target:
			continue
		var clearance: float = (other.data.body_radius + _unit.data.body_radius) * SLOT_CLEARANCE
		var claimed: Variant = other.get_claimed_slot()
		if claimed != null and flat_distance(spot, claimed as Vector3) < clearance:
			return false
	return true


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	_safe_velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	_has_safe_velocity = true


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
