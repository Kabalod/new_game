class_name ItemData
extends Resource
## A shop item. Bonuses work while the item is in the hero's inventory.
## Consumables (potions) are used from the inventory and disappear when out of charges.

@export var display_name: String = "Item"
## Text on the item button.
@export var short_name: String = "?"
@export_multiline var description: String = ""
@export var icon_color: Color = Color(0.5, 0.5, 0.5)
@export_range(0, 100000) var cost: int = 100

@export_group("Bonuses")
@export var bonus_strength: int = 0
@export var bonus_agility: int = 0
@export var bonus_intelligence: int = 0
@export var bonus_damage: float = 0.0
@export var bonus_armor: float = 0.0
@export var bonus_max_health: float = 0.0
@export var bonus_max_mana: float = 0.0
## Meters per second added to running speed.
@export var bonus_move_speed: float = 0.0
## 0.15 = 15% faster attacks.
@export var bonus_attack_speed: float = 0.0
@export var bonus_health_regen: float = 0.0
@export var bonus_mana_regen: float = 0.0

@export_group("Consumable")
@export var is_consumable: bool = false
@export var charges: int = 1
@export var heal_amount: float = 0.0
@export var mana_amount: float = 0.0
## More than 1: bought again, it adds a charge to the same slot, up to this many.
@export_range(1, 99) var max_stack: int = 1
## Seconds of no damage at all.
@export_range(0.0, 120.0, 0.5) var invulnerable_time: float = 0.0
## Seconds of invisibility (enemies lose the hero; an attack or a cast ends it). The hero also
## walks through its own troops meanwhile; enemies still block the way.
@export_range(0.0, 120.0, 0.5) var invisible_time: float = 0.0


## Lines like "+6 к силе" for the tooltip.
func describe_bonuses() -> String:
	var lines: PackedStringArray = []
	if bonus_strength != 0: lines.append("+%d к силе" % bonus_strength)
	if bonus_agility != 0: lines.append("+%d к ловкости" % bonus_agility)
	if bonus_intelligence != 0: lines.append("+%d к интеллекту" % bonus_intelligence)
	if bonus_damage != 0.0: lines.append("+%d к урону" % roundi(bonus_damage))
	if bonus_armor != 0.0: lines.append("+%s к броне" % _num(bonus_armor))
	if bonus_max_health != 0.0: lines.append("+%d к здоровью" % roundi(bonus_max_health))
	if bonus_max_mana != 0.0: lines.append("+%d к мане" % roundi(bonus_max_mana))
	if bonus_move_speed != 0.0: lines.append("+%s м/с к скорости бега" % _num(bonus_move_speed))
	if bonus_attack_speed != 0.0: lines.append("+%d%% к скорости атаки" % roundi(bonus_attack_speed * 100.0))
	if bonus_health_regen != 0.0: lines.append("+%s здоровья в секунду" % _num(bonus_health_regen))
	if bonus_mana_regen != 0.0: lines.append("+%s маны в секунду" % _num(bonus_mana_regen))
	if is_consumable:
		if heal_amount > 0.0: lines.append("Использовать: +%d здоровья" % roundi(heal_amount))
		if mana_amount > 0.0: lines.append("Использовать: +%d маны" % roundi(mana_amount))
		if invulnerable_time > 0.0: lines.append("Использовать: неуязвимость на %d с" % roundi(invulnerable_time))
		if invisible_time > 0.0: lines.append("Использовать: невидимость на %d с, проход сквозь своих" % roundi(invisible_time))
		if max_stack > 1: lines.append("В сумке до %d штук" % max_stack)
		if charges > 1: lines.append("Зарядов: %d" % charges)
	return "\n".join(lines)


func get_tooltip() -> String:
	var text: String = "%s — %d золота" % [display_name, cost]
	if description != "":
		text += "\n" + description
	var bonuses: String = describe_bonuses()
	if bonuses != "":
		text += "\n" + bonuses
	return text


static func _num(value: float) -> String:
	return str(snappedf(value, 0.1))
