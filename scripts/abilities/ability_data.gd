class_name AbilityData
extends Resource
## One hero ability: name, costs per level and the effect.
## Stored in data/abilities/*.tres.

@export var display_name: String = "Ability"
## Text on the ability button.
@export var short_name: String = "?"
@export_multiline var description: String = ""
@export var icon_color: Color = Color(0.4, 0.4, 0.5)
## Hero level needed for each ability level; the array size is the max ability level.
## Normal abilities: [1, 3, 5]. Ultimate: [6].
@export var required_hero_levels: PackedInt32Array = PackedInt32Array([1, 3, 5])
@export var mana_cost: PackedFloat32Array = PackedFloat32Array([50.0])
## Seconds.
@export var cooldown: PackedFloat32Array = PackedFloat32Array([10.0])
@export var effect: AbilityEffect
## The hero's (or trooper's) animation while casting; empty = its model's own cast animation.
@export var cast_animation: StringName = &""
## A short burst shown at the caster (gets `color` = icon_color), may be empty.
@export var cast_effect: PackedScene
## Passive: can't be cast; every level adds this much to all three attributes of the hero.
@export_range(0, 100) var passive_all_attributes: int = 0


func is_passive() -> bool:
	return passive_all_attributes > 0


func get_max_level() -> int:
	return required_hero_levels.size()


## Hero level needed to learn `ability_level` (1-based).
func get_required_hero_level(ability_level: int) -> int:
	return required_hero_levels[clampi(ability_level - 1, 0, required_hero_levels.size() - 1)]


func get_mana_cost(level: int) -> float:
	return AbilityEffect.at_level(mana_cost, level)


func get_cooldown(level: int) -> float:
	return AbilityEffect.at_level(cooldown, level)
