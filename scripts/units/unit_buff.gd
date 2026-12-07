class_name UnitBuff
extends RefCounted
## A temporary effect on a unit (from an ability). Created by code; the unit counts down
## `time_left` and removes the buff. A buff with the same id replaces the old one.

var id: StringName
var time_left: float = 0.0
## +0.3 = 30% faster.
var move_speed_bonus: float = 0.0
var bonus_max_health: float = 0.0
var bonus_damage: float = 0.0
## Share of the unit's normal attack damage it heals (0.15 = 15%).
var life_steal: float = 0.0
## Size of the unit's visual (1 = normal).
var scale: float = 1.0
## Enemies can't see or target the unit.
var invisible: bool = false
## Takes no damage.
var invulnerable: bool = false
## Removed when the unit attacks or casts.
var breaks_on_attack: bool = false


func _init(buff_id: StringName, duration: float) -> void:
	id = buff_id
	time_left = duration
