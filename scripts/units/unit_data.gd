class_name UnitData
extends Resource
## Parameters shared by all units (hero and enemies).
## Values live in .tres files in data/, not in code.

@export var display_name: String = "Unit"
@export_range(1.0, 100000.0, 1.0) var max_health: float = 100.0
## Movement speed in meters per second.
@export_range(0.5, 20.0, 0.1) var move_speed: float = 5.0
## How fast the unit turns, in degrees per second.
@export_range(30.0, 2000.0, 10.0) var turn_speed: float = 450.0
## The unit walks only when it faces the path within this angle;
## otherwise it first turns on the spot (like in WC3).
@export_range(5.0, 180.0, 1.0) var max_move_angle: float = 60.0
