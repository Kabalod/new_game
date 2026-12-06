class_name StatSkill
extends UnitSkill
## Passive: permanently more health, damage or speed.

@export_range(0.0, 10000.0, 1.0) var bonus_health: float = 0.0
@export_range(0.0, 1000.0, 0.5) var bonus_damage: float = 0.0
## +0.2 = 20% faster.
@export_range(0.0, 3.0, 0.05) var speed_bonus: float = 0.0


func describe() -> String:
	var parts: PackedStringArray = []
	if bonus_health > 0.0:
		parts.append("+%d к здоровью" % roundi(bonus_health))
	if bonus_damage > 0.0:
		parts.append("+%d к урону" % roundi(bonus_damage))
	if speed_bonus > 0.0:
		parts.append("+%d%% к скорости" % roundi(speed_bonus * 100.0))
	return ", ".join(parts)


func attach(unit: Unit) -> void:
	# A buff that never runs out.
	var buff := UnitBuff.new(StringName("skill_%d" % get_instance_id()), INF)
	buff.bonus_max_health = bonus_health
	buff.bonus_damage = bonus_damage
	buff.move_speed_bonus = speed_bonus
	unit.add_buff(buff)
