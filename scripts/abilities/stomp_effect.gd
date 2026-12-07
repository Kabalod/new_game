class_name StompEffect
extends AbilityEffect
## Hits every enemy around the caster (magic damage: ignores armor).

@export var damage: PackedFloat32Array = PackedFloat32Array([60.0, 100.0, 140.0])
## Meters from the caster's center.
@export var radius: float = 3.0
## Also hits flying units (a blast in the air). A stomp on the ground doesn't reach them.
@export var hits_air: bool = false
@export var wave_scene: PackedScene


func apply(caster: Unit, level: int) -> void:
	var amount: float = at_level(damage, level)
	for node: Node in caster.get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null or unit.is_dead or not caster.is_hostile_to(unit):
			continue
		if unit.is_flying() and not hits_air:
			continue
		var flat: Vector3 = unit.global_position - caster.global_position
		flat.y = 0.0
		if flat.length() <= radius + unit.data.body_radius:
			unit.take_damage(amount, caster, true)
	if wave_scene != null:
		var wave: Node3D = wave_scene.instantiate()
		caster.get_parent().add_child(wave)
		wave.global_position = caster.global_position + Vector3(0.0, 0.1, 0.0)
		wave.set("end_radius", radius)


func describe(level: int) -> String:
	var who: String = "всем врагам" if hits_air else "наземным врагам"
	return "%d урона %s в радиусе %.0f м" % [at_level(damage, level), who, radius]
