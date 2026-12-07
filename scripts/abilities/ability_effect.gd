class_name AbilityEffect
extends Resource
## What an ability does. Each ability has its own subclass with its own numbers.
## Values are arrays: one entry per ability level (index 0 = level 1).


## Does the effect. `level` starts at 1.
func apply(_caster: Unit, _level: int) -> void:
	pass


## Why the effect can't be used by `caster` right now ("" = it can), e.g. no enemy in range.
func get_cast_problem(_caster: Unit) -> String:
	return ""


## Short text about what this level does, for the tooltip.
func describe(_level: int) -> String:
	return ""


## Value for the given level; past the end of the array the last value is used.
static func at_level(values: PackedFloat32Array, level: int) -> float:
	if values.is_empty():
		return 0.0
	return values[clampi(level - 1, 0, values.size() - 1)]
