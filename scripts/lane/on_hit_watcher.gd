class_name OnHitWatcher
extends Node
## Child of a unit: does the extra things of an OnHitSkill when the unit hits.
## Listens to `attack_phase_changed`: BACKSWING starts right at the hit.

var skill: OnHitSkill

var _unit: Unit


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null and skill != null, "OnHitWatcher needs a Unit parent and a skill")
	_unit.attack_phase_changed.connect(_on_attack_phase_changed)


func _on_attack_phase_changed(phase: Unit.AttackPhase) -> void:
	if phase != Unit.AttackPhase.BACKSWING:
		return
	var damage: float = _unit.get_attack_damage()
	var target: Unit = _unit.get_attack_target()
	if skill.crit_chance > 0.0 and target != null and is_instance_valid(target) \
			and randf() < skill.crit_chance:
		target.take_damage(damage * (skill.crit_multiplier - 1.0), _unit, _unit.data.attack_is_magic)
	if skill.life_steal > 0.0:
		_unit.heal(damage * skill.life_steal)
