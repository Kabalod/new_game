class_name UnitData
extends Resource
## Parameters shared by all units (hero and enemies).
## Values live in .tres files in data/, not in code.

@export var display_name: String = "Unit"
## Movement speed in meters per second.
@export_range(0.5, 20.0, 0.1) var move_speed: float = 5.0
