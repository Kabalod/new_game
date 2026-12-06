class_name HealWaveEffect
extends AbilityEffect
## Heals the caster and every friendly unit around it.

@export var heal_amount: PackedFloat32Array = PackedFloat32Array([60.0, 90.0, 120.0])
## Meters from the caster's center.
@export var radius: float = 5.0
@export var wave_scene: PackedScene


func apply(caster: Unit, level: int) -> void:
	var amount: float = at_level(heal_amount, level)
	for node: Node in caster.get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null or unit.is_dead or caster.is_hostile_to(unit):
			continue
		var flat: Vector3 = unit.global_position - caster.global_position
		flat.y = 0.0
		if flat.length() <= radius + unit.data.body_radius:
			unit.heal(amount)
	if wave_scene != null:
		var wave: Node3D = wave_scene.instantiate()
		caster.get_parent().add_child(wave)
		wave.global_position = caster.global_position + Vector3(0.0, 0.1, 0.0)
		wave.set("end_radius", radius)


func describe(level: int) -> String:
	return "лечит союзников вокруг (%.0f м) на %d" % [radius, at_level(heal_amount, level)]
