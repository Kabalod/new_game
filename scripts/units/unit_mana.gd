class_name UnitMana
extends Node
## Mana of a non-hero unit that has active abilities (troops of the "Битва баз" mode, the magic
## tower). Casting spends it (AbilityData.mana_cost), it comes back slowly; the unit's
## `Unit.mana_regen_multiplier` (forge "Мана" improvement) makes it come back faster.
## Child of the Unit, named "UnitMana"; made by CastSkill.attach when the first active skill comes.

signal changed(current: float, maximum: float)

const NODE_NAME: StringName = &"UnitMana"

@export var max_mana: float = 100.0
## Mana per second before the unit's multiplier.
@export var regen: float = 1.5

var mana: float = 0.0

var _unit: Unit


## The unit's mana pool, made on first use.
static func of(unit: Unit, create: bool = false, start_max: float = 100.0, start_regen: float = 1.5) -> UnitMana:
	var pool: UnitMana = unit.get_node_or_null(NodePath(NODE_NAME)) as UnitMana
	if pool == null and create:
		pool = UnitMana.new()
		pool.name = NODE_NAME
		pool.max_mana = start_max
		pool.regen = start_regen
		pool.mana = start_max  # troops walk out with full mana
		unit.add_child(pool)
	return pool


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null, "UnitMana must be a direct child of a Unit")


func get_regen() -> float:
	return regen * _unit.mana_regen_multiplier


func spend(amount: float) -> bool:
	if amount > mana:
		return false
	mana -= amount
	changed.emit(mana, max_mana)
	return true


func _physics_process(delta: float) -> void:
	if _unit.is_dead or mana >= max_mana:
		return
	mana = minf(max_mana, mana + get_regen() * delta)
	changed.emit(mana, max_mana)
