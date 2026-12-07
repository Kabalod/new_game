class_name LaneHeroBrain
extends Node
## Automatic control of a hero of the "Битва баз" mode. Child of the hero.
## A player's hero with automatic control on takes over by itself after standing still with full
## health for IDLE_TIME seconds; any order from the player gives control back to the player.
## A computer's hero (always_active) is always controlled by it.
## In control it learns abilities, walks at the enemy castle, uses every ability in fights and
## goes home when badly hurt, unless enemies block the way. Next to its own castle every hero
## heals fast. Potions are drunk by every hero by itself, under the player's control too.
## It never buys anything: only the computer player (LaneAI) shops, for its own heroes.

const IDLE_TIME: float = 10.0
const THINK_TIME: float = 0.4
## Fights: enemies this close count, meters.
const FIGHT_RADIUS: float = 7.0
## Goes home below this share of health, back to the fight above the other one.
const RETREAT_HEALTH: float = 0.3
const RETURN_HEALTH: float = 0.9
## The way home counts as blocked with this many enemies close on the home side.
const BLOCKERS: int = 2
const BLOCK_RADIUS: float = 3.5
## Healing next to the own castle: share of maximum health and mana per second, and how close.
const CASTLE_HEAL: float = 0.05
const CASTLE_HEAL_RANGE: float = 9.0

var side: LaneSide
## The computer's hero: always in automatic control.
var always_active: bool = false
## The player's switch "Автоуправление".
var auto_enabled: bool = true
## In automatic control right now.
var active: bool = false
var retreating: bool = false

var _hero: Hero
var _idle_time: float = 0.0
var _think_left: float = 0.0
var _potion_left: float = 0.0


func _ready() -> void:
	_hero = get_parent() as Hero
	assert(_hero != null and side != null, "LaneHeroBrain needs a Hero parent and a side")
	active = always_active


## The player gave an order: the hero is the player's again until it idles again.
func take_manual_control() -> void:
	if always_active:
		return
	active = false
	retreating = false
	_idle_time = 0.0


func set_auto_enabled(value: bool) -> void:
	auto_enabled = value
	if not value:
		take_manual_control()


func _physics_process(delta: float) -> void:
	if _hero.is_dead:
		return
	_heal_at_castle(delta)
	_potion_left -= delta
	if _potion_left <= 0.0:
		_potion_left = THINK_TIME
		_drink_potions(_hero.health / _hero.get_max_health(), _count_foes(_hero.global_position, FIGHT_RADIUS))
	if not always_active:
		if not auto_enabled:
			return
		if not active:
			var idle: bool = _hero.current_order == Unit.Order.STOP and _hero.get_attack_target() == null \
				and _hero.health >= _hero.get_max_health() - 0.5
			_idle_time = _idle_time + delta if idle else 0.0
			if _idle_time < IDLE_TIME:
				return
			active = true
	_think_left -= delta
	if _think_left > 0.0:
		return
	_think_left = THINK_TIME
	_think()


func _heal_at_castle(delta: float) -> void:
	if side.castle == null or side.castle.is_dead:
		return
	if _hero.edge_distance_to(side.castle) > CASTLE_HEAL_RANGE:
		return
	_hero.heal(_hero.get_max_health() * CASTLE_HEAL * delta)
	if _hero.mana < _hero.get_max_mana():
		_hero.call("_set_mana", _hero.mana + _hero.get_max_mana() * CASTLE_HEAL * delta)


func _think() -> void:
	_learn_abilities()
	var health_share: float = _hero.health / _hero.get_max_health()
	var foes: int = _count_foes(_hero.global_position, FIGHT_RADIUS)
	if retreating:
		if health_share >= RETURN_HEALTH:
			retreating = false
		else:
			if _hero.current_order == Unit.Order.STOP:
				_go_home()
			return
	if health_share < RETREAT_HEALTH and not _way_home_blocked():
		retreating = true
		_drink_potions(health_share, _count_foes(_hero.global_position, FIGHT_RADIUS))
		_cast_where(func(ability: AbilityData) -> bool:
			return ability.effect is InvisibilityEffect or ability.effect is HasteEffect)
		_go_home()
		return
	if foes > 0:
		# Every ability it has, except hiding (kept for the way home).
		_cast_where(func(ability: AbilityData) -> bool: return not ability.effect is InvisibilityEffect)
	if _hero.current_order == Unit.Order.STOP and _hero.get_attack_target() == null \
			and side.enemy != null and side.enemy.castle != null:
		_hero.order_attack_move(side.enemy.castle.global_position)


## Healing when hurt (or wanting mana) in a fight, invulnerability when about to die with the way
## home blocked, invisibility to slip home.
func _drink_potions(health_share: float, foes: int) -> void:
	if _hero.has_buff(&"potion_invulnerable"):
		return
	var max_mana: float = _hero.get_max_mana()
	for slot: int in _hero.items.size():
		var item: ItemData = _hero.items[slot]
		if item == null or not item.is_consumable:
			continue
		var wanted: bool = false
		if item.heal_amount > 0.0:
			wanted = health_share < 0.45 and _hero.get_max_health() - _hero.health >= item.heal_amount * 0.6
		elif item.mana_amount > 0.0:
			wanted = foes > 0 and max_mana > 0.0 and _hero.mana < max_mana * 0.25
		elif item.invulnerable_time > 0.0:
			wanted = foes > 0 and health_share < 0.2 and (_way_home_blocked() or foes >= 3)
		elif item.invisible_time > 0.0:
			# Slipping away: going home hurt (by itself or sent by the player) with enemies around.
			wanted = foes > 0 and health_share < RETREAT_HEALTH and not _hero.is_invisible() \
				and (retreating or _hero.current_order == Unit.Order.MOVE)
		if wanted:
			_hero.use_item(slot)
			return


func _go_home() -> void:
	if side.castle == null:
		return
	_hero.order_move(side.castle.global_position + Vector3(side.forward, 0.0, 0.0) * (side.castle.data.body_radius + 2.0))


## Enemies close by on the side of the own castle.
func _way_home_blocked() -> bool:
	var here: Vector3 = _hero.global_position
	var count: int = 0
	for unit: Unit in UnitGrid.units_near(get_tree(), here, BLOCK_RADIUS):
		if unit.is_dead or not _hero.is_hostile_to(unit) or unit is LaneBuilding:
			continue
		if UnitMover.flat_distance(here, unit.global_position) > BLOCK_RADIUS:
			continue
		if (unit.global_position.x - here.x) * side.forward < 0.0:
			count += 1
	return count >= BLOCKERS


## Casts every learned, ready ability that `wanted` accepts.
func _cast_where(wanted: Callable) -> void:
	for i: int in _hero.get_ability_count():
		var ability: AbilityData = _hero.get_ability(i)
		if ability.is_passive() or not wanted.call(ability):
			continue
		if _hero.get_cast_problem(i).is_empty():
			_hero.cast_ability(i)


## Ultimate first, then the normal abilities evenly, then the passive.
func _learn_abilities() -> void:
	var guard: int = 0
	while _hero.skill_points > 0 and guard < 10:
		guard += 1
		var pick: int = -1
		for i: int in _hero.get_ability_count():
			if not _hero.can_learn_ability(i):
				continue
			if pick < 0 or _learn_rank(i) < _learn_rank(pick):
				pick = i
		if pick < 0 or not _hero.learn_ability(pick):
			return


## Lower = learned first: ultimate, then the least learned normal ability, then the passive.
func _learn_rank(index: int) -> int:
	var ability: AbilityData = _hero.get_ability(index)
	if ability.is_passive():
		return 1000
	if ability.get_required_hero_level(1) > 1:
		return -1
	return _hero.ability_levels[index]


func _count_foes(point: Vector3, radius: float) -> int:
	var count: int = 0
	for unit: Unit in UnitGrid.units_near(get_tree(), point, radius):
		if not unit.is_dead and _hero.is_hostile_to(unit) and not unit is LaneBuilding \
				and UnitMover.flat_distance(point, unit.global_position) <= radius:
			count += 1
	return count
