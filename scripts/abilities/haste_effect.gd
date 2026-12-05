class_name HasteEffect
extends AbilityEffect
## Faster running for a while.

const BUFF_ID: StringName = &"haste"

## +0.3 = 30% faster.
@export var speed_bonus: PackedFloat32Array = PackedFloat32Array([0.3, 0.45, 0.6])
@export var duration: PackedFloat32Array = PackedFloat32Array([5.0])


func apply(caster: Hero, level: int) -> void:
	var buff := UnitBuff.new(BUFF_ID, at_level(duration, level))
	buff.move_speed_bonus = at_level(speed_bonus, level)
	caster.add_buff(buff)


func describe(level: int) -> String:
	return "+%d%% к скорости бега на %.0f с" % [roundi(at_level(speed_bonus, level) * 100.0), at_level(duration, level)]
