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
