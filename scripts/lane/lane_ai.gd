class_name LaneAI
extends Node
## The computer player of the "Битва баз" mode. Every few seconds it spends its gold:
## builds a new building (in the front rows of its zone) or a tower (on its tower line),
## or upgrades one it has.
## Put it as a child of the LaneSide it plays for.

## Seconds between decisions.
@export var think_interval: float = 2.0
## Chance to upgrade instead of building when both are possible.
@export_range(0.0, 1.0, 0.05) var upgrade_chance: float = 0.4
## Chance to skip a turn and save gold for something expensive.
@export_range(0.0, 1.0, 0.05) var save_chance: float = 0.25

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
		if building.can_upgrade() and next.cost <= _side.gold:
			result.append(building)
	return result


func _affordable_buildings() -> Array[BuildingData]:
	var result: Array[BuildingData] = []
	var towers_full: bool = _side.get_tower_count() >= _side.rules.max_towers
	var buildings_full: bool = _side.get_building_count() >= _side.rules.max_buildings
	for building: BuildingData in _side.faction.get_build_list():
		if building.cost > _side.gold or (towers_full if building.is_tower else buildings_full):
			continue
		result.append(building)
	return result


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
