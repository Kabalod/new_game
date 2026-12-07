class_name LaneForge
extends RefCounted
## Forge improvements of the "Битва баз" mode: for each class of troops (melee, ranged, flying,
## siege) five stats, each with `LaneRules.forge_levels` levels. They work on troopers that walk
## out after the improvement. Levels are kept in `LaneSide.research` as "class/stat" -> level.

const CLASSES: Array[StringName] = [&"melee", &"ranged", &"flying", &"siege"]
const CLASS_NAMES: Dictionary = {&"melee": "Ближний бой", &"ranged": "Дальний бой",
	&"flying": "Летающие", &"siege": "Осадные"}
const STATS: Array[StringName] = [&"attack", &"armor", &"attack_speed", &"health", &"mana"]
const STAT_NAMES: Dictionary = {&"attack": "Атака", &"armor": "Защита", &"attack_speed": "Скорость атаки",
	&"health": "Здоровье", &"mana": "Мана"}
## Gain per level.
const ATTACK_PER_LEVEL: float = 0.1
const ARMOR_PER_LEVEL: float = 1.0
const ATTACK_SPEED_PER_LEVEL: float = 0.1
const HEALTH_PER_LEVEL: float = 0.1
## Mana: troops with active skills get mana back this much faster per level (more casts).
const MANA_PER_LEVEL: float = 0.25


static func key(troop_class: StringName, stat: StringName) -> String:
	return "%s/%s" % [troop_class, stat]


## The class a trooper belongs to: flying, siege (hits an area), ranged or melee.
static func class_of(data: UnitData) -> StringName:
	if data.is_flying:
		return &"flying"
	if data.splash_radius > 0.0:
		return &"siege"
	if data.attack_range > 2.5:
		return &"ranged"
	return &"melee"


## "+10% урона за уровень" and the like.
static func describe(stat: StringName) -> String:
	match stat:
		&"attack":
			return "+%d%% к урону за уровень" % roundi(ATTACK_PER_LEVEL * 100.0)
		&"armor":
			return "+%.0f к броне за уровень" % ARMOR_PER_LEVEL
		&"attack_speed":
			return "+%d%% к скорости атаки за уровень" % roundi(ATTACK_SPEED_PER_LEVEL * 100.0)
		&"health":
			return "+%d%% к здоровью за уровень" % roundi(HEALTH_PER_LEVEL * 100.0)
		&"mana":
			return "+%d%% к восстановлению маны за уровень (у воинов с активными умениями)" % roundi(MANA_PER_LEVEL * 100.0)
	return ""


## Gives a new trooper (not yet in the scene) the side's improvements for its class.
static func apply(unit: Unit, research: Dictionary) -> void:
	var troop_class: StringName = class_of(unit.data)
	var level := func(stat: StringName) -> int: return int(research.get(key(troop_class, stat), 0))
	unit.damage_multiplier += ATTACK_PER_LEVEL * level.call(&"attack")
	unit.armor_bonus += ARMOR_PER_LEVEL * level.call(&"armor")
	unit.attack_speed_multiplier += ATTACK_SPEED_PER_LEVEL * level.call(&"attack_speed")
	unit.health_multiplier += HEALTH_PER_LEVEL * level.call(&"health")
	unit.mana_regen_multiplier += MANA_PER_LEVEL * level.call(&"mana")
