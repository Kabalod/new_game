class_name OnHitSkill
extends UnitSkill
## Passive: something extra happens on every hit (critical strike, life steal).

## 0.2 = every fifth hit on average is critical.
@export_range(0.0, 1.0, 0.05) var crit_chance: float = 0.0
## 2.0 = a critical hit deals double damage.
@export_range(1.0, 10.0, 0.1) var crit_multiplier: float = 2.0
## 0.25 = the unit heals 25% of the damage of every hit.
@export_range(0.0, 2.0, 0.05) var life_steal: float = 0.0


func describe() -> String:
	var parts: PackedStringArray = []
	if crit_chance > 0.0:
		parts.append("%d%% шанс ударить в %.1f раза сильнее" % [roundi(crit_chance * 100.0), crit_multiplier])
	if life_steal > 0.0:
		parts.append("лечится на %d%% нанесённого урона" % roundi(life_steal * 100.0))
	return ", ".join(parts)


func attach(unit: Unit) -> void:
	var watcher := OnHitWatcher.new()
	watcher.skill = self
	unit.add_child(watcher)
