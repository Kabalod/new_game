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
## Melee units look for a free spot around the target in steps of this angle.
const SLOT_STEP: float = deg_to_rad(15.0)
## How often a melee unit looks for a free spot again, seconds.
const SLOT_REFRESH_TIME: float = 0.25
## Two bodies count as overlapping a spot when closer than this share of their radii.
const SLOT_CLEARANCE: float = 0.9
## A melee unit with no free spot waits once it is this close (meters past the spot ring):
## right behind the front row.
const WAIT_DISTANCE: float = 1.4
## A melee unit that can't get to its spot for this long stops and waits too.
const SLOT_GIVE_UP_TIME: float = 1.5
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
## A move order counts as done when the unit is blocked this long this close to the point.
const BLOCKED_TIME: float = 0.8
const BLOCKED_FINISH_DISTANCE: float = 2.5
## Body scale at the end of the windup (the "tension" visual).
const WINDUP_SCALE: float = 1.2
const DEATH_SHRINK_TIME: float = 0.4

## Emitted when the unit reaches the destination of a move order.
signal move_finished
## Emitted whenever health changes (also once at start, so health bars can fill up).
signal health_changed(current: float, maximum: float)
## Emitted once when health drops to zero.
signal died
## Emitted by the killer when its damage finished off `victim`.
signal killed_unit(victim: Unit)
## Emitted when anything that changes the numbers (buffs, level) changes.
signal stats_changed
## Emitted when a dead unit is brought back (heroes).
signal revived
signal order_changed(order: Order)
signal attack_phase_changed(phase: AttackPhase)

@export var data: UnitData
@export var team: Team = Team.PLAYER
## Dead enemies disappear; the hero stays in the scene (РЕШИТЬ: what happens when the hero dies).
@export var free_on_death: bool = true

var health: float = 0.0
var is_dead: bool = false
## Set by the wave spawner before the unit enters the scene (later waves are stronger).
var health_multiplier: float = 1.0
var damage_multiplier: float = 1.0
var current_order: Order = Order.STOP
var attack_phase: AttackPhase = AttackPhase.NONE
## Melee unit that can't reach its target because others take all spots around it.
var is_waiting: bool = false

## Unit given by an attack order (chased). Null for other orders.
var _order_target: Unit = null
## Unit being swung at right now (the order target, or one picked automatically when idle).
var _attack_target: Unit = null
var _phase_time_left: float = 0.0
var _cooldown_left: float = 0.0
var _last_repath_point: Vector3 = Vector3.INF
var _highlighted: bool = false
var _flash_left: float = 0.0
var _buffs: Dictionary[StringName, UnitBuff] = {}
var _alive_collision_layer: int = 0
## Set every frame by the movement code; false = the unit stands still this frame.
var _wants_move: bool = false
## Last velocity from the avoidance system (steers around other units); it answers only
## when the wanted velocity changes, so the last answer is kept and reused.
var _safe_velocity: Vector3 = Vector3.ZERO
var _has_safe_velocity: bool = false
var _nudge_sign: float = 1.0
var _repath_block_left: float = 0.0
var _blocked_time: float = 0.0
## Free spot next to the attack target that this melee unit is walking to.
var _slot_point: Vector3 = Vector3.ZERO
var _has_slot: bool = false
var _slot_refresh_left: float = 0.0
## Visual scale from the attack windup (multiplied by the buffs' scale).
var _windup_scale: float = 1.0

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
## Everything the unit looks like; scaled for windup, buffs and death.
@onready var _visual: Node3D = get_node_or_null("Visual") as Node3D
@onready var _body: MeshInstance3D = get_node_or_null("Visual/Body") as MeshInstance3D

static var _highlight_material: StandardMaterial3D = _make_overlay(Color(1.0, 1.0, 1.0, 0.25))
static var _flash_material: StandardMaterial3D = _make_overlay(Color(1.0, 1.0, 1.0, 0.6))


func _ready() -> void:
	assert(data != null, "Unit '%s' has no UnitData assigned" % name)
	_alive_collision_layer = collision_layer
	add_to_group(GROUP)
	# Avoidance (RVO): units steer around each other instead of walking into each other.
	_agent.radius = data.body_radius + 0.05
	_agent.path_desired_distance = maxf(_agent.path_desired_distance, PATH_CORNER_DISTANCE)
	_agent.neighbor_distance = 6.0
	_agent.max_neighbors = 12
	_agent.time_horizon_agents = 0.8
	_agent.avoidance_enabled = true
	_agent.velocity_computed.connect(_on_velocity_computed)
	health = get_max_health()
	health_changed.emit(health, get_max_health())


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

## Lowers health; at zero the unit dies (emits `died`, and `killed_unit` on the source).
## Armor lowers the damage unless `ignore_armor` (spells).
func take_damage(amount: float, source: Unit = null, ignore_armor: bool = false) -> void:
	if is_dead or amount <= 0.0:
		return
	if not ignore_armor:
		amount *= get_damage_multiplier()
	health = maxf(0.0, health - amount)
	health_changed.emit(health, get_max_health())
	_flash_left = 0.1
	_update_overlay()
	if health <= 0.0:
		_die()
		if source != null and is_instance_valid(source) and source != self:
			source.killed_unit.emit(self)


## Restores health, not above the maximum.
func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	var old: float = health
	health = minf(get_max_health(), health + amount)
	if health != old:
		health_changed.emit(health, get_max_health())


# --- Stats (heroes override these to add attributes) -------------------------

func get_max_health() -> float:
	return data.max_health * health_multiplier + _buff_total(&"bonus_max_health")


func get_attack_damage() -> float:
	return data.attack_damage * damage_multiplier + _buff_total(&"bonus_damage")


func get_armor() -> float:
	return data.armor


func get_health_regen() -> float:
	return data.health_regen


## 1.0 = normal; 1.5 = attacks 50% faster (shorter cooldown, windup and backswing).
func get_attack_speed() -> float:
	return 1.0


func get_move_speed() -> float:
	return data.move_speed * (1.0 + _buff_total(&"move_speed_bonus"))


## How much of physical damage gets through armor (WC3 formula).
func get_damage_multiplier() -> float:
	var armor: float = get_armor()
	if armor >= 0.0:
		return 1.0 - (0.06 * armor) / (1.0 + 0.06 * armor)
	return 2.0 - pow(0.94, -armor)


# --- Buffs ------------------------------------------------------------------

## Adds a temporary effect; one with the same id is replaced.
func add_buff(buff: UnitBuff) -> void:
	if is_dead:
		return
	var old_max: float = get_max_health()
	_buffs[buff.id] = buff
	_on_buffs_changed(old_max)


func remove_buff(id: StringName) -> void:
	if not _buffs.has(id):
		return
	var old_max: float = get_max_health()
	_buffs.erase(id)
	_on_buffs_changed(old_max)


func has_buff(id: StringName) -> bool:
	return _buffs.has(id)


func get_buff_time_left(id: StringName) -> float:
	return _buffs[id].time_left if _buffs.has(id) else 0.0


func is_invisible() -> bool:
	for buff: UnitBuff in _buffs.values():
		if buff.invisible:
			return true
	return false


## Ends effects like invisibility (called on attack and cast).
func break_stealth() -> void:
	for id: StringName in _buffs.keys():
		if _buffs[id].breaks_on_attack:
			remove_buff(id)


func _buff_total(property: StringName) -> float:
	var total: float = 0.0
	for buff: UnitBuff in _buffs.values():
		total += buff.get(property)
	return total


func _update_buffs(delta: float) -> void:
	for id: StringName in _buffs.keys():
		var buff: UnitBuff = _buffs[id]
		buff.time_left -= delta
		if buff.time_left <= 0.0:
			remove_buff(id)


func _on_buffs_changed(old_max_health: float) -> void:
	_on_max_health_changed(old_max_health)
	_update_visual()
	stats_changed.emit()


## Keeps the missing health the same when the maximum grows (like WC3),
## and caps health when the maximum shrinks.
func _on_max_health_changed(old_max_health: float) -> void:
	var new_max: float = get_max_health()
	if new_max > old_max_health:
		health += new_max - old_max_health
	health = minf(health, new_max)
	health_changed.emit(health, new_max)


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
		if other == null or other == self or other.is_dead or not is_hostile_to(other) or other.is_invisible():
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
	_update_buffs(delta)
	if health < get_max_health():
		heal(get_health_regen() * delta)

	_wants_move = false
	_process_order(delta)
	if not _wants_move:
		velocity = Vector3.ZERO
		_agent.velocity = Vector3.ZERO
		_has_safe_velocity = false
		_blocked_time = 0.0


func _process_order(delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		_update_attack_phase(delta)
		if attack_phase != AttackPhase.NONE:
			return  # busy swinging: stand still
	if current_order != Order.ATTACK:
		is_waiting = false
	match current_order:
		Order.MOVE:
			_process_move(delta)
		Order.ATTACK:
			_process_attack_order(delta)
		Order.STOP, Order.HOLD:
			_process_idle(delta)


func _process_move(delta: float) -> void:
	var blocked_near_point: bool = _blocked_time > BLOCKED_TIME \
		and _flat_distance(global_position, _agent.target_position) < BLOCKED_FINISH_DISTANCE
	if _agent.is_navigation_finished() or blocked_near_point:
		_set_order(Order.STOP)
		move_finished.emit()
		return
	_walk_along_path(delta)


func _process_attack_order(delta: float) -> void:
	if not _is_valid_target(_order_target):
		order_stop()
		return
	is_waiting = false
	if edge_distance_to(_order_target) <= data.attack_range:
		_has_slot = false
		_try_swing_at(_order_target, delta)
		return
	# Out of range: walk toward the target, rebuilding the path when it moves.
	var target_point: Vector3 = _order_target.global_position
	if not is_ranged():
		# Melee: walk to a free spot next to the target; if there is none, wait behind the others.
		_slot_refresh_left -= delta
		if _slot_refresh_left <= 0.0:
			_slot_refresh_left = SLOT_REFRESH_TIME
			_has_slot = _find_attack_slot(_order_target)
		var close: bool = _flat_distance(global_position, _order_target.global_position) \
			<= _slot_ring_radius(_order_target) + WAIT_DISTANCE
		var stuck_near_slot: bool = _has_slot and close and _blocked_time > SLOT_GIVE_UP_TIME
		if _has_slot and not stuck_near_slot:
			target_point = _slot_point
		elif close:
			is_waiting = true
			_turn_towards(_flat_direction_to(_order_target.global_position), delta)
			return
	if target_point.distance_to(_last_repath_point) > REPATH_DISTANCE:
		_agent.target_position = target_point
		_last_repath_point = target_point
	_walk_along_path(delta)


## Ranged units (with a projectile) shoot over others; melee units need a free spot.
func is_ranged() -> bool:
	return data.projectile_scene != null


## The spot this melee unit is heading to next to its target (others avoid taking it).
func get_claimed_slot() -> Variant:
	if _has_slot and current_order == Order.ATTACK:
		return _slot_point
	return null


## Distance from the target's center at which melee attackers stand.
func _slot_ring_radius(target: Unit) -> float:
	return target.data.body_radius + data.body_radius + data.attack_range * 0.4


## Looks for a free spot around `target`, starting from the side facing this unit.
func _find_attack_slot(target: Unit) -> bool:
	var ring: float = _slot_ring_radius(target)
	var center: Vector3 = target.global_position
	var to_me: Vector3 = global_position - center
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
			if _flat_distance(on_mesh, spot) > 0.3:
				continue
			_slot_point = spot
			return true
	return false


func _is_spot_free(spot: Vector3, target: Unit) -> bool:
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other: Unit = node as Unit
		if other == null or other == self or other == target:
			continue
		var clearance: float = (other.data.body_radius + data.body_radius) * SLOT_CLEARANCE
		if _flat_distance(spot, other.global_position) < clearance:
			return false
		var claimed: Variant = other.get_claimed_slot()
		if claimed != null and _flat_distance(spot, claimed as Vector3) < clearance:
			return false
	return true


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Stop and Hold: stand still, hit an enemy that is already in attack range.
func _process_idle(delta: float) -> void:
	var target: Unit = _attack_target if _is_valid_target(_attack_target) else null
	if target == null or edge_distance_to(target) > data.attack_range:
		target = find_nearest_hostile(data.attack_range)
	_attack_target = target
	if target != null:
		_try_swing_at(target, delta)


## Turns to the target and starts a swing when facing it and the cooldown is over.
func _try_swing_at(target: Unit, delta: float) -> void:
	_attack_target = target
	var angle_left: float = _turn_towards(_flat_direction_to(target.global_position), delta)
	if angle_left <= ATTACK_FACING_ANGLE and _cooldown_left <= 0.0:
		_set_attack_phase(AttackPhase.WINDUP, data.attack_point / get_attack_speed())


func _update_attack_phase(delta: float) -> void:
	_phase_time_left -= delta
	if attack_phase == AttackPhase.WINDUP:
		if not _is_valid_target(_attack_target):
			_cancel_attack()
			return
		_turn_towards(_flat_direction_to(_attack_target.global_position), delta)
		var windup_time: float = maxf(data.attack_point / get_attack_speed(), 0.001)
		var progress: float = 1.0 - clampf(_phase_time_left / windup_time, 0.0, 1.0)
		_windup_scale = lerpf(1.0, WINDUP_SCALE, progress)
		_update_visual()
		if _phase_time_left <= 0.0:
			_hit(_attack_target)
	elif attack_phase == AttackPhase.BACKSWING:
		if _phase_time_left <= 0.0:
			_set_attack_phase(AttackPhase.NONE, 0.0)


func _hit(target: Unit) -> void:
	# The cooldown counts from the start of the swing, so the full cycle lasts attack_cooldown.
	var speed: float = get_attack_speed()
	_cooldown_left = maxf(0.0, (data.attack_cooldown - data.attack_point) / speed)
	_set_attack_phase(AttackPhase.BACKSWING, data.attack_backswing / speed)
	break_stealth()
	if data.projectile_scene != null:
		var projectile: Projectile = data.projectile_scene.instantiate()
		get_parent().add_child(projectile)
		projectile.launch(self, target, get_attack_damage(), data.projectile_speed, data.attack_is_magic)
	else:
		target.take_damage(get_attack_damage(), self)


## Stops a swing in progress. In the windup no damage is dealt and no cooldown is spent.
func _cancel_attack() -> void:
	if attack_phase != AttackPhase.NONE:
		_set_attack_phase(AttackPhase.NONE, 0.0)
	_attack_target = null


func _set_attack_phase(phase: AttackPhase, duration: float) -> void:
	attack_phase = phase
	_phase_time_left = duration
	if phase != AttackPhase.WINDUP:
		_windup_scale = 1.0
		_update_visual()
	attack_phase_changed.emit(phase)


func _set_order(order: Order) -> void:
	if order == Order.STOP or order == Order.HOLD or order == Order.ATTACK:
		velocity = Vector3.ZERO
	_has_slot = false
	_slot_refresh_left = 0.0
	_blocked_time = 0.0
	if order != current_order:
		current_order = order
		order_changed.emit(order)


## Untyped on purpose: the target may already be freed (a typed argument would error).
func _is_valid_target(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var unit: Unit = target as Unit
	if unit == null or unit.is_dead or unit == self:
		return false
	# Enemies can't target an invisible unit.
	return not (unit.is_invisible() and is_hostile_to(unit))


# --- Movement ---------------------------------------------------------------

## Moves along the path. The avoidance system (RVO) bends the velocity so units go around
## each other; the bodies also collide, so they can never overlap.
func _walk_along_path(delta: float) -> void:
	var next_point: Vector3 = _agent.get_next_path_position()
	if _agent.is_navigation_finished():
		next_point = _agent.target_position  # last little step: straight to the point
	var direction: Vector3 = _flat_direction_to(next_point)
	if direction == Vector3.ZERO:
		return
	var angle_left: float = _turn_towards(direction, delta)
	if angle_left > deg_to_rad(data.max_move_angle):
		return
	_wants_move = true
	var wanted: Vector3 = direction * get_move_speed()
	_agent.max_speed = get_move_speed()
	_nudge_sign = -_nudge_sign
	_agent.velocity = wanted.rotated(Vector3.UP, AVOIDANCE_NUDGE * _nudge_sign)
	if _blocked_time > REPATH_WHEN_BLOCKED_TIME:
		_repath_block_left -= delta
		if _repath_block_left <= 0.0:
			_repath_block_left = REPATH_WHEN_BLOCKED_TIME
			_agent.target_position = _agent.target_position  # same goal, new path from here
	var before: Vector3 = global_position
	var use_avoidance: bool = _has_safe_velocity and _blocked_time < UNSTICK_TIME
	velocity = _safe_velocity if use_avoidance else wanted
	move_and_slide()
	# Blocked = moving much slower than wanted (others are in the way).
	if _flat_distance(before, global_position) < get_move_speed() * delta * 0.25:
		_blocked_time += delta
	else:
		_blocked_time = 0.0


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	_safe_velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	_has_safe_velocity = true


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
	_agent.avoidance_enabled = false
	_flash_left = 0.0
	set_highlighted(false)
	died.emit()
	_buffs.clear()
	_windup_scale = 1.0
	_update_visual()
	var tween: Tween = create_tween()
	if _visual != null:
		tween.tween_property(_visual, "scale", _visual.scale * Vector3(1.3, 0.05, 1.3), DEATH_SHRINK_TIME)
	else:
		tween.tween_interval(DEATH_SHRINK_TIME)
	if free_on_death:
		tween.tween_callback(queue_free)


## Brings a dead unit back at `point` with full health (heroes; enemies are freed instead).
func revive(point: Vector3) -> void:
	if not is_dead:
		return
	is_dead = false
	global_position = point
	collision_layer = _alive_collision_layer
	_agent.avoidance_enabled = true
	add_to_group(GROUP)
	_cooldown_left = 0.0
	_set_attack_phase(AttackPhase.NONE, 0.0)
	_set_order(Order.STOP)
	health = get_max_health()
	_update_visual()
	health_changed.emit(health, get_max_health())
	revived.emit()


## Size of the unit's look (buffs × windup).
func get_visual_scale() -> float:
	var result: float = 1.0
	for buff: UnitBuff in _buffs.values():
		result *= buff.scale
	return result


func _update_visual() -> void:
	if _visual == null:
		return
	_visual.scale = Vector3.ONE * get_visual_scale() * _windup_scale
	var alpha_cut: float = 0.6 if is_invisible() else 0.0
	for child: Node in _visual.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).transparency = alpha_cut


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
