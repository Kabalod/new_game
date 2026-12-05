class_name Unit
extends CharacterBody3D
## Base unit: follows orders (move, attack, stop, hold), attacks with a windup,
## takes damage and dies. Hero and enemies are built on top of this script.
##
## Attack cycle (times come from UnitData):
##   WINDUP (attack_point) → hit → BACKSWING (attack_backswing) → wait for cooldown.
## A new order during WINDUP cancels the hit; during BACKSWING it frees the unit at once.

enum Order { STOP, MOVE, ATTACK, HOLD }
enum Team { PLAYER, ENEMY }
enum AttackPhase { NONE, WINDUP, BACKSWING }

## All living units are in this group (used to find targets).
const GROUP: StringName = &"units"
## The unit starts a swing only when it faces the target within this angle.
const ATTACK_FACING_ANGLE: float = deg_to_rad(25.0)
## How far a chased target must move before the path is rebuilt.
const REPATH_DISTANCE: float = 0.5
## Body scale at the end of the windup (the "tension" visual).
const WINDUP_SCALE: float = 1.2
const DEATH_SHRINK_TIME: float = 0.4

## Emitted when the unit reaches the destination of a move order.
signal move_finished
## Emitted whenever health changes (also once at start, so health bars can fill up).
signal health_changed(current: float, maximum: float)
## Emitted once when health drops to zero.
signal died
signal order_changed(order: Order)
signal attack_phase_changed(phase: AttackPhase)

@export var data: UnitData
@export var team: Team = Team.PLAYER
## Dead enemies disappear; the hero stays in the scene (РЕШИТЬ: what happens when the hero dies).
@export var free_on_death: bool = true

var health: float = 0.0
var is_dead: bool = false
var current_order: Order = Order.STOP
var attack_phase: AttackPhase = AttackPhase.NONE

## Unit given by an attack order (chased). Null for other orders.
var _order_target: Unit = null
## Unit being swung at right now (the order target, or one picked automatically when idle).
var _attack_target: Unit = null
var _phase_time_left: float = 0.0
var _cooldown_left: float = 0.0
var _last_repath_point: Vector3 = Vector3.INF
var _highlighted: bool = false
var _flash_left: float = 0.0

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _body: MeshInstance3D = get_node_or_null("Body") as MeshInstance3D

static var _highlight_material: StandardMaterial3D = _make_overlay(Color(1.0, 1.0, 1.0, 0.25))
static var _flash_material: StandardMaterial3D = _make_overlay(Color(1.0, 1.0, 1.0, 0.6))


func _ready() -> void:
	assert(data != null, "Unit '%s' has no UnitData assigned" % name)
	add_to_group(GROUP)
	health = data.max_health
	health_changed.emit(health, data.max_health)


# --- Orders -----------------------------------------------------------------

## Order: walk to a point on the ground.
func order_move(point: Vector3) -> void:
	if is_dead:
		return
	_cancel_attack()
	_order_target = null
	_agent.target_position = point
	_set_order(Order.MOVE)


## Order: walk up to `target` and attack it until it dies.
func order_attack(target: Unit) -> void:
	if is_dead or not _is_valid_target(target):
		return
	_cancel_attack()
	_order_target = target
	_last_repath_point = Vector3.INF
	_set_order(Order.ATTACK)


## Order: stop. The unit stands still but hits enemies already in attack range.
func order_stop() -> void:
	if is_dead:
		return
	_cancel_attack()
	_order_target = null
	_set_order(Order.STOP)


## Order: hold position. Like stop: hits enemies in range, never walks after them.
func order_hold() -> void:
	if is_dead:
		return
	_cancel_attack()
	_order_target = null
	_set_order(Order.HOLD)


# --- Combat -----------------------------------------------------------------

## Lowers health; at zero the unit dies (emits `died`).
func take_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	health_changed.emit(health, data.max_health)
	_flash_left = 0.1
	_update_overlay()
	if health <= 0.0:
		_die()


func is_hostile_to(other: Unit) -> bool:
	return other.team != team


## Distance between the edges of the two bodies (0 when they touch).
func edge_distance_to(other: Unit) -> float:
	var flat: Vector3 = other.global_position - global_position
	flat.y = 0.0
	return maxf(0.0, flat.length() - data.body_radius - other.data.body_radius)


## Closest living hostile unit whose edge is within `max_distance`, or null.
func find_nearest_hostile(max_distance: float) -> Unit:
	var best: Unit = null
	var best_distance: float = max_distance
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other: Unit = node as Unit
		if other == null or other == self or other.is_dead or not is_hostile_to(other):
			continue
		var distance: float = edge_distance_to(other)
		if distance <= best_distance:
			best = other
			best_distance = distance
	return best


## The unit this one is attacking or chasing right now (or null).
func get_attack_target() -> Unit:
	if _attack_target != null:
		return _attack_target
	return _order_target


## Mouse-over highlight (used by the player controller).
func set_highlighted(value: bool) -> void:
	_highlighted = value
	_update_overlay()


# --- Per-frame logic --------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	_update_flash(delta)

	if attack_phase != AttackPhase.NONE:
		_update_attack_phase(delta)
		if attack_phase != AttackPhase.NONE:
			return  # busy swinging: stand still

	match current_order:
		Order.MOVE:
			_process_move(delta)
		Order.ATTACK:
			_process_attack_order(delta)
		Order.STOP, Order.HOLD:
			_process_idle(delta)


func _process_move(delta: float) -> void:
	if _agent.is_navigation_finished():
		_set_order(Order.STOP)
		move_finished.emit()
		return
	_walk_along_path(delta)


func _process_attack_order(delta: float) -> void:
	if not _is_valid_target(_order_target):
		order_stop()
		return
	if edge_distance_to(_order_target) <= data.attack_range:
		_try_swing_at(_order_target, delta)
		return
	# Out of range: walk toward the target, rebuilding the path when it moves.
	var target_point: Vector3 = _order_target.global_position
	if target_point.distance_to(_last_repath_point) > REPATH_DISTANCE:
		_agent.target_position = target_point
		_last_repath_point = target_point
	_walk_along_path(delta)


## Stop and Hold: stand still, hit an enemy that is already in attack range.
func _process_idle(delta: float) -> void:
	var target: Unit = _attack_target
	if not _is_valid_target(target) or edge_distance_to(target) > data.attack_range:
		target = find_nearest_hostile(data.attack_range)
	_attack_target = target
	if target != null:
		_try_swing_at(target, delta)


## Turns to the target and starts a swing when facing it and the cooldown is over.
func _try_swing_at(target: Unit, delta: float) -> void:
	_attack_target = target
	var angle_left: float = _turn_towards(_flat_direction_to(target.global_position), delta)
	if angle_left <= ATTACK_FACING_ANGLE and _cooldown_left <= 0.0:
		_set_attack_phase(AttackPhase.WINDUP, data.attack_point)


func _update_attack_phase(delta: float) -> void:
	_phase_time_left -= delta
	if attack_phase == AttackPhase.WINDUP:
		if not _is_valid_target(_attack_target):
			_cancel_attack()
			return
		_turn_towards(_flat_direction_to(_attack_target.global_position), delta)
		if _body != null:
			var progress: float = 1.0 - clampf(_phase_time_left / maxf(data.attack_point, 0.001), 0.0, 1.0)
			_body.scale = Vector3.ONE * lerpf(1.0, WINDUP_SCALE, progress)
		if _phase_time_left <= 0.0:
			_hit(_attack_target)
	elif attack_phase == AttackPhase.BACKSWING:
		if _phase_time_left <= 0.0:
			_set_attack_phase(AttackPhase.NONE, 0.0)


func _hit(target: Unit) -> void:
	# The cooldown counts from the start of the swing, so the full cycle lasts attack_cooldown.
	_cooldown_left = maxf(0.0, data.attack_cooldown - data.attack_point)
	_set_attack_phase(AttackPhase.BACKSWING, data.attack_backswing)
	target.take_damage(data.attack_damage)


## Stops a swing in progress. In the windup no damage is dealt and no cooldown is spent.
func _cancel_attack() -> void:
	if attack_phase != AttackPhase.NONE:
		_set_attack_phase(AttackPhase.NONE, 0.0)
	_attack_target = null


func _set_attack_phase(phase: AttackPhase, duration: float) -> void:
	attack_phase = phase
	_phase_time_left = duration
	if phase != AttackPhase.WINDUP and _body != null:
		_body.scale = Vector3.ONE
	attack_phase_changed.emit(phase)


func _set_order(order: Order) -> void:
	if order == Order.STOP or order == Order.HOLD or order == Order.ATTACK:
		velocity = Vector3.ZERO
	if order != current_order:
		current_order = order
		order_changed.emit(order)


func _is_valid_target(target: Unit) -> bool:
	return target != null and is_instance_valid(target) and not target.is_dead and target != self


# --- Movement ---------------------------------------------------------------

func _walk_along_path(delta: float) -> void:
	var direction: Vector3 = _flat_direction_to(_agent.get_next_path_position())
	if direction == Vector3.ZERO:
		return
	var angle_left: float = _turn_towards(direction, delta)
	if angle_left > deg_to_rad(data.max_move_angle):
		velocity = Vector3.ZERO
		return
	velocity = direction * data.move_speed
	move_and_slide()


func _flat_direction_to(point: Vector3) -> Vector3:
	var direction: Vector3 = point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()


## Turns the unit toward `direction` (flat, normalized) no faster than turn_speed.
## Returns how many radians are still left to turn.
## The unit's front is -Z, the Godot convention.
func _turn_towards(direction: Vector3, delta: float) -> float:
	if direction == Vector3.ZERO:
		return 0.0
	var target_angle: float = atan2(-direction.x, -direction.z)
	rotation.y = rotate_toward(rotation.y, target_angle, deg_to_rad(data.turn_speed) * delta)
	return absf(angle_difference(rotation.y, target_angle))


# --- Death and visuals ------------------------------------------------------

func _die() -> void:
	_cancel_attack()
	_order_target = null
	_set_order(Order.STOP)
	is_dead = true
	velocity = Vector3.ZERO
	remove_from_group(GROUP)
	collision_layer = 0
	_flash_left = 0.0
	set_highlighted(false)
	died.emit()
	var tween: Tween = create_tween()
	if _body != null:
		tween.tween_property(_body, "scale", Vector3(1.3, 0.05, 1.3), DEATH_SHRINK_TIME)
	else:
		tween.tween_interval(DEATH_SHRINK_TIME)
	if free_on_death:
		tween.tween_callback(queue_free)


func _update_flash(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_update_overlay()


func _update_overlay() -> void:
	if _body == null:
		return
	if _flash_left > 0.0:
		_body.material_overlay = _flash_material
	elif _highlighted:
		_body.material_overlay = _highlight_material
	else:
		_body.material_overlay = null


static func _make_overlay(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material
