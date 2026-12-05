class_name WaveEntry
extends Resource
## One group inside a wave: which enemy, how many, how often.

@export var enemy_scene: PackedScene
@export_range(1, 200) var count: int = 5
## Seconds between two enemies of this group.
@export_range(0.05, 30.0, 0.05) var interval: float = 1.0
