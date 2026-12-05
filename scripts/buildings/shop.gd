class_name Shop
extends StaticBody3D
## A shop building. Select it (LMB) to see its goods in the bottom panel.
## The hero must stand within `buy_range` meters to buy (like in WC3).

@export var display_name: String = "Лавка"
@export var items: Array[ItemData] = []
@export var buy_range: float = 7.0
## Radius of the selection ring.
@export var selection_radius: float = 2.2


func is_hero_in_range(hero: Hero) -> bool:
	if hero == null or not is_instance_valid(hero) or hero.is_dead:
		return false
	var flat: Vector3 = hero.global_position - global_position
	flat.y = 0.0
	return flat.length() <= buy_range


## Why the hero can't buy `item` now ("" = can).
func get_buy_problem(hero: Hero, item: ItemData, gold: int) -> String:
	if hero == null or not is_instance_valid(hero) or hero.is_dead:
		return "Герой мёртв"
	if not is_hero_in_range(hero):
		return "Герой слишком далеко от лавки"
	if gold < item.cost:
		return "Не хватает золота"
	if not hero.has_free_item_slot():
		return "Инвентарь полон"
	return ""
