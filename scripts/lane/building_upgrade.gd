class_name BuildingUpgrade
extends Resource
## One upgrade of a building. Troops that walk out after it are stronger and know `skill`.

@export_range(0, 10000) var cost: int = 100
## +0.2 = troops get 20% more health.
@export_range(0.0, 5.0, 0.05) var health_bonus: float = 0.2
## +0.2 = troops hit 20% harder.
@export_range(0.0, 5.0, 0.05) var damage_bonus: float = 0.2
@export var skill: UnitSkill
## Extra gold every wave once this upgrade is done (about 5% of its cost).
@export_range(0, 1000) var gold_per_wave: int = 0
