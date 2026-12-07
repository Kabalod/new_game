class_name AutoCaster
extends Node
## Lets a non-hero unit (a boss, a trooper, a tower) use an ability by itself: when a hostile unit
## is within `trigger_range` (and, if the unit has UnitMana, there is mana for it), the ability's
## effect fires, then waits for its cooldown.

@export var ability: AbilityData
@export var ability_level: int = 1
## Edge-to-edge distance to the nearest enemy that makes the unit cast.
@export var trigger_range: float = 2.5
## Delay before the first cast, so a boss doesn't cast the moment it appears.
@export var first_delay: float = 3.0

## With no enemy close, the next look is this much later, seconds.
const RECHECK_TIME: float = 0.2

var _unit: Unit
var _cooldown_left: float = 0.0


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null, "AutoCaster must be a direct child of a Unit")
	assert(ability != null and ability.effect != null, "AutoCaster needs an ability with an effect")
	_cooldown_left = first_delay


func _physics_process(delta: float) -> void:
	if _unit.is_dead:
		return
	_cooldown_left -= delta
	if _cooldown_left > 0.0:
		return
	var pool: UnitMana = UnitMana.of(_unit)
	var cost: float = ability.get_mana_cost(ability_level) if pool != null else 0.0
	if (pool != null and pool.mana < cost) or _unit.find_nearest_hostile(trigger_range) == null:
		# Look again a bit later, not every frame (many troops have casters).
		_cooldown_left = RECHECK_TIME
		return
	if pool != null:
		pool.spend(cost)
	_unit.play_cast_animation(ability.cast_animation)
	ability.effect.apply(_unit, ability_level)
	_cooldown_left = ability.get_cooldown(ability_level)
