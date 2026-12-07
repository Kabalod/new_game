class_name Unit
extends CharacterBody3D
## Base unit: follows orders (move, attack, attack-move, stop, hold), attacks with a windup,
## takes damage and dies. Hero and enemies are built on top of this script.
## Walking in a crowd lives in UnitMover, the looks in UnitLook.
##
## Attack cycle (times come from UnitData):
##   WINDUP (attack_point) → hit → BACKSWING (attack_backswing) → wait for cooldown.
## A new order during WINDUP cancels the hit; during BACKSWING it frees the unit at once.
##
## Orders given with `queued = true` (Shift) wait until the current one is done.

enum Order { STOP, MOVE, ATTACK, HOLD, ATTACK_MOVE }
enum Team { PLAYER, ENEMY }
enum AttackPhase { NONE, WINDUP, BACKSWING }

## All living units are in this group (used to find targets).
const GROUP: StringName = &"units"
## The unit starts a swing only when it faces the target within this angle.
const ATTACK_FACING_ANGLE: float = deg_to_rad(25.0)
## How far a chased target must move before the path is rebuilt.
const REPATH_DISTANCE: float = 0.5
## A melee unit with no free spot waits once it is this close (meters past the spot ring):
## right behind the front row.
const WAIT_DISTANCE: float = 1.4
## A melee unit that can't get to its spot for this long stops and waits too.
const SLOT_GIVE_UP_TIME: float = 1.5
## A move order counts as done when the unit is blocked this long this close to the point.
const BLOCKED_TIME: float = 0.8
const BLOCKED_FINISH_DISTANCE: float = 2.5
## Body scale at the end of the windup (the "tension" visual).
const WINDUP_SCALE: float = 1.2
## How often a unit on attack-move looks around for enemies, seconds.
const ATTACK_MOVE_SCAN_TIME: float = 0.25
## At most this many orders wait in the queue.
const MAX_QUEUED_ORDERS: int = 12
## Attack-move gives up a chase when the enemy gets this much farther than acquire range.
const ATTACK_MOVE_GIVE_UP_EXTRA: float = 4.0
## Height above the unit's feet (or above its flying body) that projectiles aim at.
const AIM_HEIGHT: float = 1.0
## Flying units are on physics layer 4 (value 8): they bump only into each other.
const AIR_LAYER: int = 8


## One order waiting in the queue.
class QueuedOrder:
	var order: Order
	var point: Vector3
	## Untyped: the unit may be freed while the order waits.
	var target: Variant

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
## Emitted when orders are added to or taken from the queue.
signal queue_changed
signal attack_phase_changed(phase: AttackPhase)

@export var data: UnitData
@export var team: Team = Team.PLAYER
## Dead enemies disappear; the hero stays in the scene to be revived.
@export var free_on_death: bool = true

var health: float = 0.0
var is_dead: bool = false
## Set by the wave spawner before the unit enters the scene (later waves are stronger).
var health_multiplier: float = 1.0
var damage_multiplier: float = 1.0
## Extra armor (forge improvements of the "Битва баз" mode).
var armor_bonus: float = 0.0
## 1.2 = attacks 20% faster (heroes count their own attack speed instead).
var attack_speed_multiplier: float = 1.0
## Mana regeneration of a unit with UnitMana is multiplied by this (forge "Мана" improvement).
var mana_regen_multiplier: float = 1.0
## Takes no damage at all (the builder of the "Битва баз" mode).
var invulnerable: bool = false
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
var _queue: Array[QueuedOrder] = []
## Attack-move: where the unit is going while it fights whatever it meets.
var _attack_move_point: Vector3 = Vector3.ZERO
var _attack_move_scan_left: float = 0.0
## Attack-move: the path must be set to the point again (after a fight).
var _attack_move_resume: bool = false
var _buffs: Dictionary[StringName, UnitBuff] = {}
var _alive_collision_layer: int = 0
var _mover: UnitMover
var _look: UnitLook


## The 3D model with animations (UnitData.model), or null for the simple shapes.
var model: UnitModel = null
var _ring_color: Color = Color(0, 0, 0, 0)


## The side's color: a ring under the feet of a unit with a model (call before or after adding).
func set_team_color(color: Color) -> void:
	_ring_color = color
	if model != null:
		model.set_team_color(color)


const ENEMY_TINT_SHADER: Shader = preload("res://assets/shaders/enemy_tint.gdshader")
var _enemy_tint: ShaderMaterial = null


## Enemy heroes: a red gradient over the body (strong at the feet) and a red frame around the
## health bar, so they can't be taken for the player's own heroes.
func mark_as_enemy_hero(color: Color) -> void:
	_enemy_tint = ShaderMaterial.new()
	_enemy_tint.shader = ENEMY_TINT_SHADER
	_enemy_tint.set_shader_parameter(&"tint_color", color)
	var model_height: float = 2.2 * (data.model.scale if data != null and data.model != null else 0.9)
	_enemy_tint.set_shader_parameter(&"model_height", model_height)
	if _look != null:
		_look.set_tint(_enemy_tint)
	var bar: HealthBar = get_node_or_null("HealthBar") as HealthBar
	if bar != null:
		bar.set_frame_color(color)


## A cast animation (heroes and troops that cast); `animation` empty = the model's own.
func play_cast_animation(animation: StringName = &"") -> void:
	if model != null:
		model.play_cast(animation)


func _ready() -> void:
	assert(data != null, "Unit '%s' has no UnitData assigned" % name)
	if is_flying():
		_lift_into_air()
	_alive_collision_layer = collision_layer
	add_to_group(GROUP)
	_mover = UnitMover.new(self, $NavigationAgent3D as NavigationAgent3D)
	model = UnitModel.attach(self)
	if model != null and _ring_color.a > 0.0:
		model.set_team_color(_ring_color)
	_look = UnitLook.new(self)
	if _enemy_tint != null:
		_look.set_tint(_enemy_tint)
	health = get_max_health()
	health_changed.emit(health, get_max_health())


# --- Orders -----------------------------------------------------------------

## Order: walk to a point on the ground.
func order_move(point: Vector3, queued: bool = false) -> void:
	_give_order(Order.MOVE, point, null, queued)


## Order: walk up to `target` and attack it until it dies.
func order_attack(target: Unit, queued: bool = false) -> void:
	if not _is_valid_target(target):
		return
	_give_order(Order.ATTACK, Vector3.ZERO, target, queued)


## Order: walk to a point and fight every enemy met on the way (A + click).
func order_attack_move(point: Vector3, queued: bool = false) -> void:
	_give_order(Order.ATTACK_MOVE, point, null, queued)


## Order: stop. The unit stands still but hits enemies already in attack range.
func order_stop() -> void:
	_give_order(Order.STOP, Vector3.ZERO, null, false)


## Order: hold position. Like stop: hits enemies in range, never walks after them.
func order_hold() -> void:
	_give_order(Order.HOLD, Vector3.ZERO, null, false)


## How many orders wait after the current one.
func get_queued_order_count() -> int:
	return _queue.size()


## Points of the waiting orders, in order (for markers); attack orders give the target's spot.
func get_queued_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for entry: QueuedOrder in _queue:
		if entry.order == Order.ATTACK:
			if is_instance_valid(entry.target):
				points.append((entry.target as Node3D).global_position)
		else:
			points.append(entry.point)
	return points


## A queued order waits while the unit is busy (walking or attacking); otherwise it starts now.
## Any order without `queued` throws the queue away.
func _give_order(order: Order, point: Vector3, target: Unit, queued: bool) -> void:
	if is_dead:
		return
	var busy: bool = current_order == Order.MOVE or current_order == Order.ATTACK \
		or current_order == Order.ATTACK_MOVE
	if queued and busy:
		if _queue.size() < MAX_QUEUED_ORDERS:
			var entry := QueuedOrder.new()
			entry.order = order
			entry.point = point
			entry.target = target
			_queue.append(entry)
			queue_changed.emit()
		return
	if not _queue.is_empty():
		_queue.clear()
		queue_changed.emit()
	_start_order(order, point, target)


func _start_order(order: Order, point: Vector3, target: Unit) -> void:
	_cancel_attack()
	_order_target = target
	_last_repath_point = Vector3.INF
	match order:
		Order.MOVE:
			_mover.set_target(point)
		Order.ATTACK_MOVE:
			_attack_move_point = point
			_attack_move_scan_left = 0.0
			_mover.set_target(point)
			_attack_move_resume = false
	_set_order(order)


## The current order is done: take the next one from the queue, or stop.
func _finish_order() -> void:
	while not _queue.is_empty():
		var entry: QueuedOrder = _queue.pop_front()
		queue_changed.emit()
		if entry.order == Order.ATTACK and not _is_valid_target(entry.target):
			continue  # that target is gone already
		_start_order(entry.order, entry.point, entry.target if entry.order == Order.ATTACK else null)
		return
	_order_target = null
	_set_order(Order.STOP)


# --- Health -----------------------------------------------------------------

## Lowers health; at zero the unit dies (emits `died`, and `killed_unit` on the source).
## Armor lowers the damage unless `ignore_armor` (spells).
func take_damage(amount: float, source: Unit = null, ignore_armor: bool = false) -> void:
	if is_dead or amount <= 0.0 or is_invulnerable():
		return
	if not ignore_armor:
		amount *= get_damage_multiplier()
	health = maxf(0.0, health - amount)
	health_changed.emit(health, get_max_health())
	_look.flash()
	if health <= 0.0:
		_die()
		if source != null and is_instance_valid(source) and source != self:
			source.killed_unit.emit(self)


## True if the health bar stays on screen while the unit is dead (a repairing tower).
func shows_health_when_dead() -> bool:
	return false


## 0..1 of some work the unit is busy with (a building being built or upgraded), shown as a strip
## under its health bar; −1 = none.
func get_progress() -> float:
	return -1.0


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
	return data.armor + armor_bonus


func get_health_regen() -> float:
	return data.health_regen


## 1.0 = normal; 1.5 = attacks 50% faster (shorter cooldown, windup and backswing).
func get_attack_speed() -> float:
	return attack_speed_multiplier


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


## Keeps a buff of this id going for at least `time` more seconds (no change of stats, so no
## refresh); returns false if the unit has no such buff.
func extend_buff(id: StringName, time: float) -> bool:
	var buff: UnitBuff = _buffs.get(id) as UnitBuff
	if buff == null:
		return false
	buff.time_left = maxf(buff.time_left, time)
	return true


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


## An enemy within `max_distance` (edge to edge) that is invulnerable, or null (for "Цель неуязвима").
func find_invulnerable_hostile(max_distance: float) -> Unit:
	for other: Unit in UnitGrid.units_near(get_tree(), global_position, max_distance + data.body_radius):
		if not other.is_dead and is_hostile_to(other) and other.is_invulnerable() and not other.is_invisible() \
				and edge_distance_to(other) <= max_distance:
			return other
	return null


func is_invulnerable() -> bool:
	if invulnerable:
		return true
	for buff: UnitBuff in _buffs.values():
		if buff.invulnerable:
			return true
	return false


## Avoidance (RVO) on or off for a living unit (GhostWalk turns it off to walk through allies).
func set_avoidance_enabled(enabled: bool) -> void:
	if not is_dead:
		_mover.set_avoidance(enabled)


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


## Size of the unit's look from buffs (the attack windup adds its own swell on top).
func get_visual_scale() -> float:
	var result: float = 1.0
	for buff: UnitBuff in _buffs.values():
		result *= buff.scale
	return result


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
	_look.refresh()
	stats_changed.emit()


## Keeps the missing health the same when the maximum grows (like WC3),
## and caps health when the maximum shrinks.
func _on_max_health_changed(old_max_health: float) -> void:
	var new_max: float = get_max_health()
	if new_max > old_max_health:
		health += new_max - old_max_health
	health = minf(health, new_max)
	health_changed.emit(health, new_max)


# --- Targets ----------------------------------------------------------------

func is_hostile_to(other: Unit) -> bool:
	return other.team != team


func is_flying() -> bool:
	return data.is_flying


## How high the body is above the feet: the flying height, or 0 on the ground.
func get_flying_offset() -> float:
	return data.flying_height if data.is_flying else 0.0


## The point projectiles fly to (and start from).
func get_aim_point() -> Vector3:
	return global_position + Vector3(0.0, get_flying_offset() + AIM_HEIGHT * get_visual_scale(), 0.0)


## Flying units can be hit only by ranged units that hit air.
## Whether this unit's attack can go at `other`: nobody aims at an invulnerable unit, and a
## flying one needs a ranged attack that hits air.
func can_target(other: Unit) -> bool:
	if other.is_invulnerable() and is_hostile_to(other):
		return false
	return not other.is_flying() or (is_ranged() and data.hits_air)


## Distance between the edges of the two bodies (0 when they touch).
func edge_distance_to(other: Unit) -> float:
	var flat: Vector3 = other.global_position - global_position
	flat.y = 0.0
	return maxf(0.0, flat.length() - data.body_radius - other.data.body_radius)


## Closest living hostile unit whose edge is within `max_distance`, or null.
func find_nearest_hostile(max_distance: float) -> Unit:
	var best: Unit = null
	var best_distance: float = max_distance
	var here: Vector3 = global_position
	for other: Unit in UnitGrid.units_near(get_tree(), here, max_distance + data.body_radius):
		# Cheap checks first: in a big crowd most candidates are allies or too far.
		if other.team == team or other.is_dead:
			continue
		var there: Vector3 = other.global_position
		var distance: float = maxf(0.0, Vector2(there.x - here.x, there.z - here.z).length()
			- data.body_radius - other.data.body_radius)
		if distance > best_distance or other.is_invisible() or not can_target(other):
			continue
		if distance <= best_distance:
			best = other
			best_distance = distance
	return best


## The unit this one is attacking or chasing right now (or null).
func get_attack_target() -> Unit:
	if _attack_target != null:
		return _attack_target
	return _order_target


## Units with no damage (buildings) never swing.
func can_attack() -> bool:
	return data.attack_damage > 0.0


## Ranged units (with a projectile) shoot over others; melee units need a free spot.
func is_ranged() -> bool:
	return data.projectile_scene != null


## The spot this melee unit is heading to next to its target (others avoid taking it).
func get_claimed_slot() -> Variant:
	if _mover.has_slot and _order_target != null \
			and (current_order == Order.ATTACK or current_order == Order.ATTACK_MOVE):
		return _mover.slot_point
	return null


## Mouse-over highlight (used by the player controller).
func set_highlighted(value: bool) -> void:
	_look.set_highlighted(value)


## Untyped on purpose: the target may already be freed (a typed argument would error).
func _is_valid_target(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var unit: Unit = target as Unit
	if unit == null or unit.is_dead or unit == self:
		return false
	if is_hostile_to(unit) and not can_target(unit):
		return false
	# Enemies can't target an invisible unit.
	return not (unit.is_invisible() and is_hostile_to(unit))


# --- Per-frame logic --------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if model != null:
		model.update(delta)
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	_look.update(delta)
	_update_buffs(delta)
	if health < get_max_health():
		heal(get_health_regen() * delta)
	_mover.begin_frame()
	_process_order(delta)
	_mover.end_frame()


func _process_order(delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		_update_attack_phase(delta)
		if attack_phase != AttackPhase.NONE:
			return  # busy swinging: stand still
	if current_order != Order.ATTACK and current_order != Order.ATTACK_MOVE:
		is_waiting = false
	match current_order:
		Order.MOVE:
			_process_move(delta)
		Order.ATTACK:
			_process_attack_order(delta)
		Order.ATTACK_MOVE:
			_process_attack_move(delta)
		Order.STOP, Order.HOLD:
			_process_idle(delta)


func _process_move(delta: float) -> void:
	var blocked_near_point: bool = _mover.blocked_time > BLOCKED_TIME \
		and UnitMover.flat_distance(global_position, _mover.get_target()) < BLOCKED_FINISH_DISTANCE
	if _mover.is_finished() or blocked_near_point:
		move_finished.emit()
		_finish_order()
		return
	_mover.walk(delta)


func _process_attack_order(delta: float) -> void:
	if not _is_valid_target(_order_target):
		_finish_order()
		return
	_chase_and_attack(delta)


## Attack-move: walk to the point; fight any enemy that comes within acquire range,
## then go on walking.
func _process_attack_move(delta: float) -> void:
	# Drop a target that died, hid or ran away, and walk on.
	if _order_target != null and (not _is_valid_target(_order_target) \
			or edge_distance_to(_order_target) > data.acquire_range + ATTACK_MOVE_GIVE_UP_EXTRA):
		_order_target = null
		_attack_move_resume = true
	if _order_target == null:
		_attack_move_scan_left -= delta
		if _attack_move_scan_left <= 0.0:
			_attack_move_scan_left = ATTACK_MOVE_SCAN_TIME
			var enemy: Unit = find_nearest_hostile(data.acquire_range)
			if enemy != null:
				_order_target = enemy
				_last_repath_point = Vector3.INF
				_mover.reset()
	if _order_target != null:
		_chase_and_attack(delta)
		return
	is_waiting = false
	if _attack_move_resume:
		_attack_move_resume = false
		_mover.reset()
		_mover.set_target(_attack_move_point)
	var blocked_near_point: bool = _mover.blocked_time > BLOCKED_TIME \
		and UnitMover.flat_distance(global_position, _attack_move_point) < BLOCKED_FINISH_DISTANCE
	if _mover.is_finished() or blocked_near_point:
		move_finished.emit()
		_finish_order()
		return
	_mover.walk(delta)


## Walks up to `_order_target` (melee units to a free spot next to it) and hits it.
func _chase_and_attack(delta: float) -> void:
	is_waiting = false
	if edge_distance_to(_order_target) <= data.attack_range:
		_mover.has_slot = false
		_try_swing_at(_order_target, delta)
		return
	# Out of range: walk toward the target, rebuilding the path when it moves.
	var target_point: Vector3 = _order_target.global_position
	if not is_ranged():
		# Melee: walk to a free spot next to the target; if there is none, wait behind the others.
		_mover.update_slot(_order_target, delta)
		var close: bool = UnitMover.flat_distance(global_position, _order_target.global_position) \
			<= _mover.slot_ring_radius(_order_target) + WAIT_DISTANCE
		var stuck_near_slot: bool = _mover.has_slot and close and _mover.blocked_time > SLOT_GIVE_UP_TIME
		if _mover.has_slot and not stuck_near_slot:
			target_point = _mover.slot_point
		elif close:
			is_waiting = true
			turn_towards(flat_direction_to(_order_target.global_position), delta)
			return
	if target_point.distance_to(_last_repath_point) > REPATH_DISTANCE:
		_mover.set_target(target_point)
		_last_repath_point = target_point
	_mover.walk(delta)


## Stop and Hold: stand still, hit an enemy that is already in attack range.
func _process_idle(delta: float) -> void:
	if not can_attack():
		return
	var target: Unit = _attack_target if _is_valid_target(_attack_target) else null
	if target == null or edge_distance_to(target) > data.attack_range:
		target = find_nearest_hostile(data.attack_range)
	_attack_target = target
	if target != null:
		_try_swing_at(target, delta)


# --- Attack cycle -----------------------------------------------------------

## Turns to the target and starts a swing when facing it and the cooldown is over.
func _try_swing_at(target: Unit, delta: float) -> void:
	_attack_target = target
	var angle_left: float = turn_towards(flat_direction_to(target.global_position), delta)
	if angle_left <= ATTACK_FACING_ANGLE and _cooldown_left <= 0.0:
		_set_attack_phase(AttackPhase.WINDUP, data.attack_point / get_attack_speed())


func _update_attack_phase(delta: float) -> void:
	_phase_time_left -= delta
	if attack_phase == AttackPhase.WINDUP:
		if not _is_valid_target(_attack_target):
			_cancel_attack()
			return
		turn_towards(flat_direction_to(_attack_target.global_position), delta)
		var windup_time: float = maxf(data.attack_point / get_attack_speed(), 0.001)
		var progress: float = 1.0 - clampf(_phase_time_left / windup_time, 0.0, 1.0)
		_look.set_windup_scale(lerpf(1.0, WINDUP_SCALE, progress))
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
	var life_steal: float = _buff_total(&"life_steal")
	if life_steal > 0.0:
		heal(get_attack_damage() * life_steal)


## Stops a swing in progress. In the windup no damage is dealt and no cooldown is spent.
func _cancel_attack() -> void:
	if attack_phase != AttackPhase.NONE:
		_set_attack_phase(AttackPhase.NONE, 0.0)
	_attack_target = null


func _set_attack_phase(phase: AttackPhase, duration: float) -> void:
	attack_phase = phase
	_phase_time_left = duration
	if phase != AttackPhase.WINDUP:
		_look.set_windup_scale(1.0)
	if model != null:
		if phase == AttackPhase.WINDUP:
			model.play_attack((data.attack_point + data.attack_backswing) / get_attack_speed())
		elif phase == AttackPhase.NONE and duration <= 0.0:
			model.stop_action()
	attack_phase_changed.emit(phase)


func _set_order(order: Order) -> void:
	if order == Order.STOP or order == Order.HOLD or order == Order.ATTACK:
		velocity = Vector3.ZERO
	_mover.reset()
	if order != current_order:
		current_order = order
		order_changed.emit(order)


# --- Turning ----------------------------------------------------------------

## Flat (no height) direction to `point`, normalized; zero when already there.
func flat_direction_to(point: Vector3) -> Vector3:
	var direction: Vector3 = point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()


## Turns the unit toward `direction` (flat, normalized) no faster than turn_speed.
## Returns how many radians are still left to turn.
## The unit's front is -Z, the Godot convention.
func turn_towards(direction: Vector3, delta: float) -> float:
	if direction == Vector3.ZERO:
		return 0.0
	var target_angle: float = atan2(-direction.x, -direction.z)
	rotation.y = rotate_toward(rotation.y, target_angle, deg_to_rad(data.turn_speed) * delta)
	return absf(angle_difference(rotation.y, target_angle))


# --- Death ------------------------------------------------------------------

## Flying unit: body and looks go up by the flying height, a shadow stays on the ground,
## and the body moves to the air layer (it bumps only into other flying units).
func _lift_into_air() -> void:
	var offset: float = get_flying_offset()
	collision_layer = AIR_LAYER
	collision_mask = AIR_LAYER
	for path: String in ["Visual", "CollisionShape3D"]:
		var node: Node3D = get_node_or_null(path) as Node3D
		if node != null:
			node.position.y += offset
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.0, 0.0, 0.0, 0.35)
	var disc := CylinderMesh.new()
	disc.top_radius = data.body_radius * 1.3
	disc.bottom_radius = disc.top_radius
	disc.height = 0.02
	disc.material = material
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	shadow.mesh = disc
	shadow.position.y = 0.03
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)


func _die() -> void:
	_cancel_attack()
	_order_target = null
	if not _queue.is_empty():
		_queue.clear()
		queue_changed.emit()
	_set_order(Order.STOP)
	is_dead = true
	velocity = Vector3.ZERO
	remove_from_group(GROUP)
	collision_layer = 0
	_mover.set_avoidance(false)
	died.emit()
	_buffs.clear()
	_look.play_death(free_on_death)


## Brings a dead unit back at `point` with full health (heroes; enemies are freed instead).
func revive(point: Vector3) -> void:
	if not is_dead:
		return
	is_dead = false
	global_position = point
	collision_layer = _alive_collision_layer
	_mover.set_avoidance(true)
	add_to_group(GROUP)
	_cooldown_left = 0.0
	_set_attack_phase(AttackPhase.NONE, 0.0)
	_set_order(Order.STOP)
	health = get_max_health()
	if model != null:
		model.reset()
	_look.set_tint(_enemy_tint)
	_look.refresh()
	health_changed.emit(health, get_max_health())
	revived.emit()
