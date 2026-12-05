class_name WaveData
extends Resource
## One wave: groups spawned one after another.

@export var entries: Array[WaveEntry] = []
## Shown in the HUD as a boss wave.
@export var is_boss: bool = false
