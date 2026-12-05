class_name WaveSet
extends Resource
## The list of waves. Endless mode: after the last wave the list starts again,
## and every wave is stronger than the one before.

@export var waves: Array[WaveData] = []
## Pause before the first wave, seconds.
@export var first_pause: float = 20.0
## Pause between waves, seconds (the player can call the next wave earlier).
@export var pause_between_waves: float = 30.0
## Enemy health grows by this share every wave: 0.12 = +12% per wave.
@export var health_growth_per_wave: float = 0.12
## Enemy damage grows by this share every wave.
@export var damage_growth_per_wave: float = 0.06
## Each full pass through the list adds this many enemies to every group.
@export var extra_count_per_cycle: int = 2


## Wave number `number` (1-based) from the list, cycling.
func get_wave(number: int) -> WaveData:
	return waves[(number - 1) % waves.size()]


## How many times the list has been gone through before wave `number`.
func get_cycle(number: int) -> int:
	return (number - 1) / waves.size()


func get_health_multiplier(number: int) -> float:
	return 1.0 + health_growth_per_wave * (number - 1)


func get_damage_multiplier(number: int) -> float:
	return 1.0 + damage_growth_per_wave * (number - 1)
