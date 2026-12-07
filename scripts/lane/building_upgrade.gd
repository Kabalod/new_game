class_name BuildingUpgrade
extends Resource
## One upgrade of a building. Troops that walk out after it are stronger and know `skill`.

## Gold, wood and stone for the upgrade.
@export_range(0, 10000) var cost: int = 100
@export_range(0, 10000) var wood_cost: int = 0
@export_range(0, 10000) var stone_cost: int = 0
## +0.2 = troops get 20% more health.
@export_range(0.0, 5.0, 0.05) var health_bonus: float = 0.2
## +0.2 = troops hit 20% harder.
@export_range(0.0, 5.0, 0.05) var damage_bonus: float = 0.2
@export var skill: UnitSkill
## Extra gold every wave once this upgrade is done (about 5% of its cost).
@export_range(0, 1000) var gold_per_wave: int = 0
## Economy buildings: extra wood, stone or food every wave once this upgrade is done.
@export_range(0, 1000) var wood_per_wave: int = 0
@export_range(0, 1000) var stone_per_wave: int = 0
@export_range(0, 1000) var food_per_wave: int = 0


func get_cost() -> Dictionary:
	return {&"gold": cost, &"wood": wood_cost, &"stone": stone_cost}


func get_income(kind: StringName) -> int:
	match kind:
		&"gold":
			return gold_per_wave
		&"wood":
			return wood_per_wave
		&"stone":
			return stone_per_wave
		&"food":
			return food_per_wave
	return 0
