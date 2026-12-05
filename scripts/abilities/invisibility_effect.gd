class_name InvisibilityEffect
extends AbilityEffect
## Enemies stop seeing the caster. Attacking or casting ends it.

const BUFF_ID: StringName = &"invisibility"

@export var duration: PackedFloat32Array = PackedFloat32Array([8.0, 10.0, 12.0])


func apply(caster: Hero, level: int) -> void:
	var buff := UnitBuff.new(BUFF_ID, at_level(duration, level))
	buff.invisible = true
	buff.breaks_on_attack = true
	caster.add_buff(buff)


func describe(level: int) -> String:
	return "Невидимость на %.0f с. Атака или навык снимают её" % at_level(duration, level)
