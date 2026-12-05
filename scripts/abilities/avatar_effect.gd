class_name AvatarEffect
extends AbilityEffect
## The caster grows: more health (and healed by the same amount) and more damage.

const BUFF_ID: StringName = &"avatar"

@export var bonus_health: PackedFloat32Array = PackedFloat32Array([400.0])
@export var bonus_damage: PackedFloat32Array = PackedFloat32Array([20.0])
@export var scale: float = 1.5
@export var duration: PackedFloat32Array = PackedFloat32Array([20.0])


func apply(caster: Hero, level: int) -> void:
	var buff := UnitBuff.new(BUFF_ID, at_level(duration, level))
	buff.bonus_max_health = at_level(bonus_health, level)
	buff.bonus_damage = at_level(bonus_damage, level)
	buff.scale = scale
	caster.add_buff(buff)


func describe(level: int) -> String:
	return "На %.0f с: +%d здоровья, +%d урона, размер ×%.1f" % [
		at_level(duration, level), at_level(bonus_health, level), at_level(bonus_damage, level), scale]
