class_name CastSkill
extends UnitSkill
## Active: the unit uses an ability by itself when an enemy comes close (see AutoCaster).

@export var ability: AbilityData
@export_range(1, 10) var ability_level: int = 1
## Edge-to-edge distance to the nearest enemy that makes the unit cast.
@export_range(0.5, 30.0, 0.5) var trigger_range: float = 2.0
## The mana the unit gets with its first active skill (see UnitMana).
@export_range(1.0, 1000.0, 1.0) var max_mana: float = 100.0
@export_range(0.0, 50.0, 0.1) var mana_regen: float = 1.5


func is_active() -> bool:
	return true


func describe() -> String:
	if ability == null or ability.effect == null:
		return ""
	var mana_cost: float = ability.get_mana_cost(ability_level)
	var mana_text: String = ", мана %d из %d, +%.1f/с" % [roundi(mana_cost), roundi(max_mana), mana_regen] \
		if mana_cost > 0.0 else ""
	return "%s (перезарядка %.0f с%s)" % [ability.effect.describe(ability_level),
		ability.get_cooldown(ability_level), mana_text]


func attach(unit: Unit) -> void:
	if ability == null or ability.effect == null:
		return
	UnitMana.of(unit, true, max_mana, mana_regen)
	var caster := AutoCaster.new()
	caster.ability = ability
	caster.ability_level = ability_level
	caster.trigger_range = trigger_range
	caster.first_delay = 0.5
	unit.add_child(caster)
