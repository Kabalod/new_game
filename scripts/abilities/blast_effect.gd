class_name BlastEffect
extends AbilityEffect
## Strikes the nearest enemy within `cast_range` of the caster: magic damage (ignores armor)
## to every enemy around it, and optionally slows them (spells of the magic tower).

@export var damage: PackedFloat32Array = PackedFloat32Array([60.0])
## Meters around the struck enemy.
@export var radius: float = 2.5
## The caster looks for the nearest enemy this far (edge to edge).
@export var cast_range: float = 9.0
## 0.4 = the ones hit move 40% slower for `slow_time` seconds. 0 = no slow.
@export_range(0.0, 0.9, 0.05) var slow: float = 0.0
@export var slow_time: float = 3.0
## Flying units are hit too.
@export var hits_air: bool = true
## Shown where it strikes (an expanding ring; its `end_radius` is set to `radius`).
@export var blast_scene: PackedScene


func get_cast_problem(caster: Unit) -> String:
	if caster.find_nearest_hostile(cast_range) == null:
		if caster.find_invulnerable_hostile(cast_range) != null:
			return "Цель неуязвима"
		return "Нет врага ближе %d м" % roundi(cast_range)
	return ""


func apply(caster: Unit, level: int) -> void:
	var target: Unit = caster.find_nearest_hostile(cast_range)
	if target == null:
		return
	var center: Vector3 = target.global_position
	var amount: float = at_level(damage, level)
	for node: Node in caster.get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null or unit.is_dead or not caster.is_hostile_to(unit):
			continue
		if unit.is_flying() and not hits_air:
			continue
		var flat := Vector2(unit.global_position.x - center.x, unit.global_position.z - center.z)
		if flat.length() > radius + unit.data.body_radius:
			continue
		unit.take_damage(amount, caster, true)
		if slow > 0.0 and not unit.is_dead:
			var buff := UnitBuff.new(&"blast_slow", slow_time)
			buff.move_speed_bonus = -slow
			unit.add_buff(buff)
	if blast_scene != null:
		var ring: Node3D = blast_scene.instantiate()
		ring.set("end_radius", radius)
		caster.get_parent().add_child(ring)
		ring.global_position = center + Vector3(0.0, 0.1, 0.0)


func describe(level: int) -> String:
	var text: String = "%d урона по площади (радиус %.1f м) у ближайшего врага в %.0f м" % [
		at_level(damage, level), radius, cast_range]
	if slow > 0.0:
		text += ", замедляет на %d%% на %.0f с" % [roundi(slow * 100.0), slow_time]
	return text
