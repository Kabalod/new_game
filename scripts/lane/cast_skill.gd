class_name CastSkill
extends UnitSkill
## Active: the unit uses an ability by itself when an enemy comes close (see AutoCaster).

@export var ability: AbilityData
@export_range(1, 10) var ability_level: int = 1
## Edge-to-edge distance to the nearest enemy that makes the unit cast.
@export_range(0.5, 30.0, 0.5) var trigger_range: float = 2.0


func is_active() -> bool:
	return true


func describe() -> String:
	if ability == null or ability.effect == null:
		return ""
	return "%s (раз в %.0f с)" % [ability.effect.describe(ability_level), ability.get_cooldown(ability_level)]


func attach(unit: Unit) -> void:
	if ability == null or ability.effect == null:
		return
	var caster := AutoCaster.new()
	caster.ability = ability
	caster.ability_level = ability_level
	caster.trigger_range = trigger_range
	caster.first_delay = 0.5
	unit.add_child(caster)
