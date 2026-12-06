class_name LaneRules
extends Resource
## Numbers of the "Битва баз" mode: two bases face each other, every few seconds
## troops walk out of every building, players build and upgrade buildings.
## Stored in data/lane/rules.tres.

## Seconds between waves.
@export_range(1.0, 120.0, 0.5) var wave_interval: float = 10.0
## Seconds before the first wave.
@export_range(0.0, 120.0, 0.5) var first_wave_delay: float = 5.0

@export_group("Gold")
@export_range(0, 100000) var start_gold: int = 250
## Gold every player gets every `income_interval` seconds.
@export_range(0, 1000) var income_amount: int = 10
@export_range(0.5, 60.0, 0.5) var income_interval: float = 2.0

@export_group("Limits")
## Buildings per player (the castle doesn't count).
@export_range(1, 200) var max_buildings: int = 50
## A side's buildings stop sending troops while it has this many alive.
@export_range(10, 1000) var max_units_per_side: int = 120
## Building spots form a grid with this step, meters.
@export_range(1.0, 10.0, 0.5) var build_grid_step: float = 4.0

@export_group("Sides")
@export var player_color: Color = Color(0.25, 0.45, 0.95)
@export var enemy_color: Color = Color(0.9, 0.25, 0.2)
## Factions to choose from at the start (the computer takes another one).
@export var factions: Array[FactionData] = []
