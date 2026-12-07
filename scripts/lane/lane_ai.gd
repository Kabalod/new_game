class_name LaneAI
extends Node
## The computer player of the "Битва баз" mode. Every few seconds it spends its resources:
## first the economy it lacks (farms for the food its troops eat, lumber mills, quarries, then a
## forge and a bank), then a new building (in the front rows of its zone) or a tower (on its tower
## line), or an upgrade; it also uses the forge, the bank and the nuclear strike.
## It buys heroes when it can (and again after they die); they play by themselves (LaneHeroBrain).
## Put it as a child of the LaneSide it plays for.

## Seconds between decisions.
@export var think_interval: float = 2.0
## Chance to upgrade instead of building when both are possible.
@export_range(0.0, 1.0, 0.05) var upgrade_chance: float = 0.4
## Chance to skip a turn and save gold for something expensive.
@export_range(0.0, 1.0, 0.05) var save_chance: float = 0.25
## Chance to spend a turn on a forge improvement (when it has a forge).
@export_range(0.0, 1.0, 0.05) var research_chance: float = 0.25
## Uses the nuclear strike only if it kills at least this many more enemy troops than its own
## (own losses count double).
@export_range(1, 100) var nuke_min_kills: int = 8

var _side: LaneSide
var _think_left: float = 0.0


func _ready() -> void:
	_side = get_parent() as LaneSide
	assert(_side != null, "LaneAI must be a direct child of a LaneSide")
	_think_left = think_interval


func _process(delta: float) -> void:
	_think_left -= delta
	if _think_left > 0.0:
		return
	_think_left = think_interval
	if _side.castle == null or _side.castle.is_dead:
		return
	_try_nuke()
	_use_bank()
	_buy_items()
	_buy_potions()
	if _try_buy_hero():
		return
	if _build_needed_economy():
		return
	if randf() < research_chance and _try_research():
		return
	if randf() < save_chance:
		return
	var upgradable: Array[LaneBuilding] = _affordable_upgrades()
	var buildable: Array[BuildingData] = _affordable_buildings()
	var can_build: bool = not buildable.is_empty()
	if not upgradable.is_empty() and (not can_build or randf() < upgrade_chance):
		_side.upgrade(upgradable.pick_random())
	elif can_build:
		_build(buildable.pick_random())


func _affordable_upgrades() -> Array[LaneBuilding]:
	var result: Array[LaneBuilding] = []
	for building: LaneBuilding in _side.buildings:
		var next: BuildingUpgrade = building.get_next_upgrade()
		if building.can_upgrade() and _side.can_pay(next.get_cost()):
			result.append(building)
	return result


func _affordable_buildings() -> Array[BuildingData]:
	var result: Array[BuildingData] = []
	var towers_full: bool = _side.get_tower_count() >= _side.rules.max_towers
	var buildings_full: bool = _side.get_building_count() >= _side.rules.max_buildings
	for building: BuildingData in _side.faction.get_build_list():
		if not _side.can_pay(building.get_cost()) or (towers_full if building.is_tower else buildings_full):
			continue
		if building.behind_base:
			continue  # the economy is built by need, see _needed_economy
		result.append(building)
	return result


## The economy building the side lacks most right now, or null.
func _needed_economy() -> BuildingData:
	var troop_buildings: int = _side.buildings.filter(func(b: LaneBuilding) -> bool:
		return b.building.unit_data != null).size()
	for building: BuildingData in _side.faction.economy:
		var have: int = _side.count_of(building)
		if building.food_per_wave > 0 and _side.get_income(&"food") < _side.get_food_need() + 2:
			return building
		if building.wood_per_wave > 0 and have < 1 + floori(troop_buildings / 3.0):
			return building
		if building.stone_per_wave > 0 and have < floori((troop_buildings + 2) / 4.0):
			return building
		if building.service == BuildingData.Service.FORGE and have == 0 and troop_buildings >= 3:
			return building
		if building.service == BuildingData.Service.BANK and have == 0 and troop_buildings >= 6:
			return building
	return null


## Builds the needed economy building if it can; returns true if it should wait for it.
func _build_needed_economy() -> bool:
	var needed: BuildingData = _needed_economy()
	if needed == null or _side.get_building_count() >= _side.rules.max_buildings:
		return false
	if _side.can_pay(needed.get_cost()):
		_build(needed)
		return true
	return randf() < 0.5  # save up for it now and then


## A forge improvement for the class it has most troops of.
func _try_research() -> bool:
	if not _side.has_service(BuildingData.Service.FORGE):
		return false
	var counts: Dictionary = {}
	for building: LaneBuilding in _side.buildings:
		if building.building.unit_data != null:
			var troop_class: StringName = LaneForge.class_of(building.building.unit_data)
			counts[troop_class] = int(counts.get(troop_class, 0)) + 1
	if counts.is_empty():
		return false
	var best_class: StringName = counts.keys()[0]
	for troop_class: StringName in counts:
		if counts[troop_class] > counts[best_class]:
			best_class = troop_class
	var stats: Array[StringName] = LaneForge.STATS.duplicate()
	stats.shuffle()
	for stat: StringName in stats:
		var cost: Dictionary = _side.get_research_cost(best_class, stat)
		if not cost.is_empty() and _side.can_pay(cost):
			return _side.do_research(best_class, stat).is_empty()
	return false


## Buys (or buys back) a hero once it has a few buildings and the gold; the heroes play by
## themselves (LaneHeroBrain).
func _try_buy_hero() -> bool:
	if _side.get_building_count() < 3:
		return false
	for index: int in _side.heroes.size():
		if not _side.has_hero(index) and _side.gold >= _side.get_hero_price(index) + 50:
			return _side.buy_hero(index).is_empty()
	return false


## Keeps a few healing potions (and one of each other kind) on its heroes when gold is spare.
func _buy_potions() -> void:
	for index: int in _side.heroes.size():
		if not _side.has_hero(index):
			continue
		var hero: Hero = _side.heroes[index]
		for potion: ItemData in _side.rules.potions:
			var keep: int = 3 if potion.heal_amount > 0.0 else 1
			if hero.count_item(potion) < keep and _side.gold >= potion.cost + 250:
				_side.buy_potion(potion, index)
				return


## Spare gold buys an item it doesn't have yet (wand first).
func _buy_items() -> void:
	if _side.get_free_slot() < 0 or _side.get_building_count() < 4:
		return
	for item: LaneItemData in _side.rules.items:
		if not _side.items.has(item) and _side.gold >= item.price + 300:
			_side.buy_item(item)
			return


## Bank: buys income with spare gold, buys food it lacks, sells piles of wood and stone.
func _use_bank() -> void:
	if not _side.has_service(BuildingData.Service.BANK):
		return
	if _side.food < _side.get_food_need() and _side.gold > 300:
		_side.buy_resource(&"food")
	if _side.gold > _side.get_bank_income_price() + 400:
		_side.buy_income()
	for kind: StringName in [&"wood", &"stone"]:
		if _side.get_amount(kind) > 600:
			_side.sell_resource(kind)


## Builds in one of the free spots closest to the enemy.
func _build(building: BuildingData) -> void:
	var free_spots: Array[Vector3] = []
	for spot: Vector3 in _side.get_build_spots(building):
		if _side.check_build(building, spot).is_empty():
			free_spots.append(spot)
	if free_spots.is_empty():
		return
	var forward: float = _side.forward
	free_spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x * forward > b.x * forward)
	var pick: int = randi() % mini(free_spots.size(), 6)
	_side.build(building, free_spots[pick])


## Strikes where the most enemy troops (minus its own) would die, if that is worth it.
func _try_nuke() -> void:
	if _side.nuke_cooldown_left > 0.0 or _side.enemy == null:
		return
	var radius: float = _side.rules.nuke_radius
	var theirs: Array[Vector3] = []
	var ours: Array[Vector3] = []
	for node: Node in get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null or unit.is_dead or unit is LaneBuilding:
			continue
		var at: Vector3 = unit.global_position
		if _side.enemy.base_area.has_point(Vector2(at.x, at.z)):
			continue  # spared by the strike anyway
		(ours if unit.team == _side.team else theirs).append(at)
	var best_score: int = 0
	var best_point: Vector3 = Vector3.ZERO
	for center: Vector3 in theirs:
		var score: int = _count_near(theirs, center, radius) - 2 * _count_near(ours, center, radius)
		if score > best_score:
			best_score = score
			best_point = center
	if best_score >= nuke_min_kills:
		_side.nuke(best_point)


static func _count_near(points: Array[Vector3], center: Vector3, radius: float) -> int:
	var count: int = 0
	for point: Vector3 in points:
		if Vector2(point.x - center.x, point.z - center.z).length() <= radius:
			count += 1
	return count
