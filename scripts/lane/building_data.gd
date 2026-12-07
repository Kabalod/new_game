class_name BuildingData
extends Resource
## A building of the "Битва баз" mode: what it costs, the gold it brings every wave,
## which troops it sends every wave and its upgrades (each upgrade makes its troops stronger
## and teaches them a skill).

@export var display_name: String = "Building"
@export_multiline var description: String = ""
@export_range(0, 10000) var cost: int = 100
## Gold its owner gets every wave while the building stands (upgrades add their own).
@export_range(0, 1000) var gold_per_wave: int = 0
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

@export_group("Upgrades")
## In order: the first entry is upgrade 1. Usually three.
@export var upgrades: Array[BuildingUpgrade] = []

@export_group("Look")
@export_range(1.0, 10.0, 0.1) var height: float = 2.4
## Towers: color of the top piece, so tower kinds are easy to tell apart.
@export var accent_color: Color = Color(1.0, 1.0, 1.0)


func get_max_level() -> int:
	return upgrades.size()


## The upgrade that takes a building from `level` to `level + 1`, or null at the top.
func get_next_upgrade(level: int) -> BuildingUpgrade:
	if level < 0 or level >= upgrades.size():
		return null
	return upgrades[level]
