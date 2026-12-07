class_name LaneSide
extends Node
## One player of the "Битва баз" mode (you or the computer): gold, castle, buildings and troops.
## Every wave the castle and every building bring gold and send their troops toward the
## enemy castle.
## Building and upgrading go through `build` and `upgrade`; they answer with an error text
## ("" = done) that the HUD can show.

signal gold_changed(gold: int)
## A building was built, upgraded or destroyed.
signal buildings_changed
signal castle_destroyed

## How many random spots to try when placing a new trooper.
const SPAWN_ATTEMPTS: int = 20
## Troops appear this far in front of the building's wall.
const SPAWN_GAP: float = 1.2
## Two buildings must stand at least this far apart (wall to wall), so troops fit between them.
const BUILDING_GAP: float = 1.0
## Physics layer 2 (value 2): obstacles such as the forest. Troops never appear inside them.
const OBSTACLE_MASK: int = 2
## Height of the body check for obstacles above the ground, meters.
const OBSTACLE_CHECK_HEIGHT: float = 1.0

var team: Unit.Team = Unit.Team.PLAYER
var faction: FactionData
var rules: LaneRules
var gold: int = 0
var castle: LaneBuilding
## Built buildings and towers, without the castle.
var buildings: Array[LaneBuilding] = []
## Where this side may build (X and Z on the ground).
var zone: Rect2 = Rect2()
## Strips along the forest edge where towers stand (X and Z on the ground).
var tower_lines: Array[Rect2] = []

## This side's base (X and Z on the ground): the enemy's nuclear strike can't be aimed here.
var base_area: Rect2 = Rect2()
## Seconds until the castle's nuclear strike is ready.
var nuke_cooldown_left: float = 0.0

var _troop_material: StandardMaterial3D
## +1: troops walk toward +X; −1: toward −X.
var forward: float = 1.0
var enemy: LaneSide
var color: Color = Color.WHITE
## Gathering zone at the start of the road: troops pass it on the way to the enemy.
var rally_point: Vector3 = Vector3.ZERO
var rally_radius: float = 3.5

var _building_scene: PackedScene
var _buildings_root: Node3D
var _units_root: Node3D
var _alive_troops: int = 0
var _running: bool = false


func setup(side_team: Unit.Team, side_faction: FactionData, match_rules: LaneRules, side_color: Color,
		build_zone: Rect2, direction: float, building_scene: PackedScene, buildings_root: Node3D,
		units_root: Node3D) -> void:
	team = side_team
	faction = side_faction
	rules = match_rules
	color = side_color
	zone = build_zone
	forward = direction
	_building_scene = building_scene
	_buildings_root = buildings_root
	_units_root = units_root
	gold = rules.start_gold


## Puts the castle at `point` (once, at the start).
func place_castle(point: Vector3) -> void:
	castle = _make_building(faction.castle, point, true)
	castle.died.connect(func() -> void: castle_destroyed.emit())


## Starts the wave income.
func start() -> void:
	_running = true
	nuke_cooldown_left = rules.nuke_first_delay


func _physics_process(delta: float) -> void:
	if _running:
		nuke_cooldown_left = maxf(0.0, nuke_cooldown_left - delta)


func stop() -> void:
	_running = false


## Gold this side gets with the next wave: the castle plus every standing building.
func get_wave_income() -> int:
	if castle == null or castle.is_dead:
		return 0
	var income: int = castle.building.gold_per_wave
	for building: LaneBuilding in buildings:
		if not building.is_dead:
			income += building.get_gold_per_wave()
	return income


func add_gold(amount: int) -> void:
	if amount == 0:
		return
	gold += amount
	gold_changed.emit(gold)


func get_alive_troops() -> int:
	return _alive_troops


# --- Building ---------------------------------------------------------------

## Built buildings that count toward the building limit (towers don't).
func get_building_count() -> int:
	return buildings.filter(func(b: LaneBuilding) -> bool: return not b.building.is_tower).size()


func get_tower_count() -> int:
	return buildings.filter(func(b: LaneBuilding) -> bool: return b.building.is_tower).size()


## The spot nearest to `point` where `building` could stand: a tower spot or a grid spot.
func snap(building: BuildingData, point: Vector3) -> Vector3:
	if not building.is_tower:
		return snap_to_grid(point)
	var best: Vector3 = point
	var best_distance: float = INF
	for spot: Vector3 in get_tower_spots():
		var distance: float = Vector2(spot.x - point.x, spot.z - point.z).length()
		if distance < best_distance:
			best = spot
			best_distance = distance
	return best


## Every spot where `building` may be put (free or not).
func get_build_spots(building: BuildingData) -> Array[Vector3]:
	return get_tower_spots() if building.is_tower else get_grid_spots()


## Spots along the middle of every tower line (along its long side), `LaneRules.tower_spot_step` apart.
func get_tower_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var step: float = rules.tower_spot_step
	for line: Rect2 in tower_lines:
		var center: Vector2 = line.get_center()
		var along_x: bool = line.size.x >= line.size.y
		var length: float = line.size.x if along_x else line.size.y
		var count: int = floori(length / step)
		var start: float = (line.position.x if along_x else line.position.y) + (length - count * step) * 0.5
		for i: int in count:
			var at: float = start + (i + 0.5) * step
			spots.append(Vector3(at, 0.0, center.y) if along_x else Vector3(center.x, 0.0, at))
	return spots


func _on_tower_line(point: Vector3) -> bool:
	for line: Rect2 in tower_lines:
		if line.grow(0.01).has_point(Vector2(point.x, point.z)):
			return true
	return false


## The grid spot nearest to `point` (buildings stand only on grid spots).
func snap_to_grid(point: Vector3) -> Vector3:
	var step: float = rules.build_grid_step
	var x: float = zone.position.x + (floorf((point.x - zone.position.x) / step) + 0.5) * step
	var z: float = zone.position.y + (floorf((point.z - zone.position.y) / step) + 0.5) * step
	return Vector3(x, 0.0, z)


## All grid spots of the build zone.
func get_grid_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var step: float = rules.build_grid_step
	var columns: int = floori(zone.size.x / step)
	var rows: int = floori(zone.size.y / step)
	for column: int in columns:
		for row: int in rows:
			spots.append(Vector3(zone.position.x + (column + 0.5) * step, 0.0,
				zone.position.y + (row + 0.5) * step))
	return spots


## Why `building` can't be built at `point` (already snapped), or "" if it can.
## `check_gold = false` checks only the place.
func check_build(building: BuildingData, point: Vector3, check_gold: bool = true) -> String:
	if castle == null or castle.is_dead:
		return "Замок разрушен"
	if building.is_tower:
		if get_tower_count() >= rules.max_towers:
			return "Достигнут лимит башен (%d)" % rules.max_towers
	elif get_building_count() >= rules.max_buildings:
		return "Достигнут лимит построек (%d)" % rules.max_buildings
	if check_gold and gold < building.cost:
		return "Не хватает золота"
	if building.is_tower:
		if not _on_tower_line(point):
			return "Башни строятся только на линии у кромки леса"
	elif not zone.has_point(Vector2(point.x, point.z)):
		return "Строить можно только на своей площадке"
	var radius: float = building.stats.body_radius
	# Sleeping towers are out of the unit group but still hold their spot.
	var blockers: Array[Node] = get_tree().get_nodes_in_group(Unit.GROUP)
	blockers.append_array(buildings.filter(func(b: LaneBuilding) -> bool: return b.is_repairing()))
	for node: Node in blockers:
		var unit: Unit = node as Unit
		if unit == null or (unit.is_dead and not (unit is LaneBuilding and (unit as LaneBuilding).is_repairing())) \
				or unit.is_flying():
			continue
		var flat := Vector2(unit.global_position.x - point.x, unit.global_position.z - point.z)
		var gap: float = BUILDING_GAP if unit is LaneBuilding else 0.1
		if flat.length() < radius + unit.data.body_radius + gap:
			return "Место занято"
	return ""


## Builds `building` at `point` (snapped to the grid). Returns an error text, "" if built.
func build(building: BuildingData, point: Vector3) -> String:
	var spot: Vector3 = snap(building, point)
	var problem: String = check_build(building, spot)
	if not problem.is_empty():
		return problem
	add_gold(-building.cost)
	var instance: LaneBuilding = _make_building(building, spot, false)
	buildings.append(instance)
	instance.died.connect(_on_building_died.bind(instance))
	buildings_changed.emit()
	return ""


## Upgrades a building of this side. Returns an error text, "" if done.
func upgrade(target: LaneBuilding) -> String:
	if target == null or not is_instance_valid(target) or target.is_dead or not buildings.has(target):
		return "Это не ваше здание"
	var next: BuildingUpgrade = target.get_next_upgrade()
	if next == null:
		return "Здание уже улучшено до предела"
	if gold < next.cost:
		return "Не хватает золота"
	add_gold(-next.cost)
	target.apply_upgrade()
	buildings_changed.emit()
	return ""


## Gold back for selling `target`: a share of its cost and of the upgrades done.
func get_sell_price(target: LaneBuilding) -> int:
	var spent: int = target.building.cost
	for i: int in target.level:
		spent += target.building.upgrades[i].cost
	return floori(spent * rules.sell_refund)


## Sells a building of this side. Returns an error text, "" if sold.
func sell(target: LaneBuilding) -> String:
	if target == null or not is_instance_valid(target) or target.is_dead or not buildings.has(target):
		return "Выберите своё здание"
	if target.is_castle:
		return "Замок нельзя продать"
	add_gold(get_sell_price(target))
	buildings.erase(target)
	target.remove_sold()
	buildings_changed.emit()
	return ""


# --- Nuclear strike ---------------------------------------------------------

## Why the nuclear strike can't hit `point` now, or "" if it can.
func check_nuke(point: Vector3) -> String:
	if castle == null or castle.is_dead or not _running:
		return "Замок разрушен"
	if nuke_cooldown_left > 0.0:
		return "Ядерный удар будет готов через %d с" % ceili(nuke_cooldown_left)
	if enemy != null and enemy.base_area.has_point(Vector2(point.x, point.z)):
		return "Нельзя бить по базе противника"
	return ""


## Strikes `point`: after a short warning every unit in the circle dies (buildings stay).
func nuke(point: Vector3) -> String:
	var problem: String = check_nuke(point)
	if not problem.is_empty():
		return problem
	nuke_cooldown_left = rules.nuke_cooldown
	var strike := NukeStrike.new()
	strike.name = "NukeStrike"
	strike.caster = castle
	strike.radius = rules.nuke_radius
	strike.delay = rules.nuke_delay
	strike.protected_area = enemy.base_area if enemy != null else Rect2()
	strike.position = Vector3(point.x, 0.0, point.z)
	_units_root.add_child(strike, true)
	return ""


func _make_building(building: BuildingData, point: Vector3, as_castle: bool) -> LaneBuilding:
	var instance: LaneBuilding = _building_scene.instantiate()
	instance.setup(building, team, color, faction.color, as_castle)
	_buildings_root.add_child(instance, true)
	instance.global_position = point
	# The door (front, −Z) looks at the enemy.
	instance.rotation.y = atan2(-forward, 0.0)
	return instance


func _on_building_died(building: LaneBuilding) -> void:
	if building.building.is_tower:
		buildings_changed.emit()
		return  # it sleeps and repairs itself; stays in the list and keeps its spot
	buildings.erase(building)
	buildings_changed.emit()


# --- Waves ------------------------------------------------------------------

## Pays the wave income, then every building (castle first) sends its troops.
func spawn_wave() -> void:
	if castle == null or castle.is_dead:
		return
	if _running:
		add_gold(get_wave_income())
	_spawn_from(castle)
	for building: LaneBuilding in buildings:
		_spawn_from(building)


func _spawn_from(building: LaneBuilding) -> void:
	var data: BuildingData = building.building
	if data.unit_scene == null or data.unit_data == null:
		return
	for i: int in data.units_per_wave:
		if _alive_troops >= rules.max_units_per_side:
			return
		_spawn_trooper(building)


func _spawn_trooper(building: LaneBuilding) -> void:
	var data: BuildingData = building.building
	var unit: Unit = data.unit_scene.instantiate()
	# The scene may be a wave enemy: its own brain and stats are replaced.
	var old_ai: Node = unit.get_node_or_null("EnemyAI")
	if old_ai != null:
		unit.remove_child(old_ai)
		old_ai.free()
	unit.data = data.unit_data
	unit.team = team
	unit.health_multiplier = 1.0 + building.get_troop_health_bonus()
	unit.damage_multiplier = 1.0 + building.get_troop_damage_bonus()
	_paint(unit)
	var soldier := LaneSoldier.new()
	soldier.name = "LaneSoldier"
	soldier.goal = enemy.castle.global_position if enemy != null and enemy.castle != null else Vector3.ZERO
	soldier.rally = rally_point
	soldier.rally_radius = rally_radius
	soldier.source_name = data.display_name
	soldier.skills = building.get_troop_skills()
	unit.add_child(soldier)
	# The spot is found before the unit joins the scene, so it doesn't count itself.
	var front: Vector3 = building.global_position \
		+ Vector3(forward, 0.0, 0.0) * (building.data.body_radius + SPAWN_GAP + unit.data.body_radius)
	unit.position = _units_root.to_local(_find_spawn_spot(front, unit.data.body_radius))
	unit.rotation.y = atan2(-forward, 0.0)
	_units_root.add_child(unit, true)
	for skill: UnitSkill in soldier.skills:
		skill.attach(unit)
	_alive_troops += 1
	unit.tree_exited.connect(func() -> void: _alive_troops -= 1)
	unit.killed_unit.connect(_on_trooper_killed)


## Team color on the body, so both armies are easy to tell apart.
func _paint(unit: Unit) -> void:
	var body: MeshInstance3D = unit.get_node_or_null("Visual/Body") as MeshInstance3D
	if body == null:
		return
	# One material for the whole side: the renderer can draw all bodies together.
	if _troop_material == null:
		_troop_material = StandardMaterial3D.new()
		_troop_material.albedo_color = color
	body.material_override = _troop_material


func _on_trooper_killed(victim: Unit) -> void:
	add_gold(victim.data.gold_reward)


## A free spot near `center` (bodies must not overlap). The circle grows if it is crowded.
func _find_spawn_spot(center: Vector3, radius: float) -> Vector3:
	for attempt: int in SPAWN_ATTEMPTS:
		var reach: float = 0.5 + attempt * 0.3
		var offset := Vector2.from_angle(randf() * TAU) * randf() * reach
		var spot: Vector3 = center + Vector3(offset.x, 0.0, offset.y)
		if _is_spot_free(spot, radius):
			return spot
	return center


func _is_spot_free(spot: Vector3, radius: float) -> bool:
	if _touches_obstacle(spot, radius):
		return false
	for unit: Unit in UnitGrid.units_near(get_tree(), spot, radius + 0.05):
		if unit.is_dead:
			continue
		var flat := Vector2(unit.global_position.x - spot.x, unit.global_position.z - spot.z)
		if flat.length() < unit.data.body_radius + radius + 0.05:
			return false
	return true


## True if a body of `radius` at `spot` would stand in an obstacle (the forest).
func _touches_obstacle(spot: Vector3, radius: float) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, spot + Vector3(0.0, OBSTACLE_CHECK_HEIGHT, 0.0))
	query.collision_mask = OBSTACLE_MASK
	var space: PhysicsDirectSpaceState3D = _units_root.get_world_3d().direct_space_state
	return not space.intersect_shape(query, 1).is_empty()
