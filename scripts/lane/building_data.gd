class_name BuildingData
extends Resource
## A building of the "Битва баз" mode: what it costs (gold, wood, stone), what it brings every
## wave (gold, wood, stone, food), which troops it sends every wave (each costs food) and its
## upgrades (each upgrade makes its troops stronger and teaches them a skill).

## What an economy building offers when selected (besides upgrades).
enum Service { NONE, FORGE, BANK }
## Small decoration next to an economy building, to tell them apart at a glance.
enum Prop { NONE, FIELD, LOGS, STONES, ANVIL, COINS }

@export var display_name: String = "Building"
@export_multiline var description: String = ""
## Gold to build.
@export_range(0, 10000) var cost: int = 100
@export_range(0, 10000) var wood_cost: int = 0
@export_range(0, 10000) var stone_cost: int = 0
## Gold its owner gets every wave while the building stands (upgrades add their own).
@export_range(0, 1000) var gold_per_wave: int = 0
## Other resources it brings every wave (upgrades add their own).
@export_range(0, 1000) var wood_per_wave: int = 0
@export_range(0, 1000) var stone_per_wave: int = 0
@export_range(0, 1000) var food_per_wave: int = 0
## Economy building: built behind the castle, not in the front zone.
@export var behind_base: bool = false
## At most this many per player (0 = no limit besides the building limit).
@export_range(0, 50) var max_count: int = 0
@export var service: Service = Service.NONE
## Defense tower: stands on the tower line at the forest edge, shoots by itself (its attack is in
## `stats`), sends no troops; its upgrades make the tower itself stronger.
@export var is_tower: bool = false
## Towers: a tower with no health left falls asleep (can't be hit, doesn't shoot) and repairs
## itself in this many seconds, then wakes up at the same level.
@export_range(1.0, 300.0, 1.0) var repair_time: float = 25.0
## The building's own health, armor, size (body_radius) and the gold for destroying it.
@export var stats: UnitData

@export_group("Troops")
## How the troops look (any unit scene; its own data is replaced by `unit_data`).
@export var unit_scene: PackedScene
@export var unit_data: UnitData
## Troops sent every wave.
@export_range(0, 20) var units_per_wave: int = 1
## Food each trooper costs when it walks out. With no food left the rest stay home this wave.
@export_range(0, 20) var food_per_unit: int = 1

@export_group("Upgrades")
## In order: the first entry is upgrade 1. Usually three.
@export var upgrades: Array[BuildingUpgrade] = []

@export_group("Look")
@export_range(1.0, 10.0, 0.1) var height: float = 2.4
## Towers: color of the top piece, so tower kinds are easy to tell apart.
@export var accent_color: Color = Color(1.0, 1.0, 1.0)
## Model from assets/models/kaykit/buildings/<side color>/building_<model_name>_<color>.gltf
## (for example "barracks"); empty = the simple shapes.
@export var model_name: String = ""
## Width of the model as a share of the building's diameter.
@export_range(0.3, 3.0, 0.05) var model_width: float = 1.15
## Economy buildings: the roof takes `accent_color` and this decoration stands next to it.
@export var prop: Prop = Prop.NONE


## What building it takes: {&"gold": …, &"wood": …, &"stone": …}.
func get_cost() -> Dictionary:
	return {&"gold": cost, &"wood": wood_cost, &"stone": stone_cost}


## What it brings every wave by itself (without upgrades).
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


func get_max_level() -> int:
	return upgrades.size()


## The upgrade that takes a building from `level` to `level + 1`, or null at the top.
func get_next_upgrade(level: int) -> BuildingUpgrade:
	if level < 0 or level >= upgrades.size():
		return null
	return upgrades[level]
