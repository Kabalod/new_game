class_name UnitSkill
extends Resource
## A skill that troops of the "Битва баз" mode get from building upgrades.
## Passive skills work all the time; active ones the unit uses by itself.

@export var display_name: String = "Skill"


## True if the unit uses it by itself now and then (has a cooldown).
func is_active() -> bool:
	return false


## Short text for the info panel.
func describe() -> String:
	return ""


## Gives the skill to a unit that is already in the scene.
func attach(_unit: Unit) -> void:
	pass
