class_name LaneSide
extends Node
## One player of the "Битва баз" mode (you or the computer): resources (gold, wood, stone, food),
## castle, buildings and troops. Every wave the castle and every building bring their resources
## and send their troops toward the enemy castle; each trooper eats food on the way out.
## Building and upgrading go through `build` and `upgrade`; they answer with an error text
## ("" = done) that the HUD can show. A placed building is a site until a builder (LaneBuilder)
## walks up and builds it; upgrades take time and stop the building's troops meanwhile.

signal gold_changed(gold: int)
## Wood, stone or food changed.
signal resources_changed
## Not enough food: `missing` troopers stayed home this wave.
signal food_short(missing: int)
## A building was built, upgraded or destroyed.
signal buildings_changed
signal castle_destroyed
## The builder's items changed (bought, sold, dropped, picked up).
signal items_changed
## The hero was bought or died.
signal hero_changed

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
const RESOURCES: Array[StringName] = [&"gold", &"wood", &"stone", &"food"]
const RESOURCE_NAMES: Dictionary = {&"gold": "золото", &"wood": "дерево", &"stone": "камень", &"food": "еда"}
## Short marks for prices: "120з 40д 20к".
const RESOURCE_MARKS: Dictionary = {&"gold": "з", &"wood": "д", &"stone": "к", &"food": "е"}

var team: Unit.Team = Unit.Team.PLAYER
var faction: FactionData
var rules: LaneRules
var gold: int = 0
var wood: int = 0
var stone: int = 0
var food: int = 0
## Gold every wave bought at the bank, and how many times it was bought.
var bought_income: int = 0
var bank_purchases: int = 0
## Forge improvements done: "class/stat" -> level (see LaneForge).
var research: Dictionary = {}
## Behind the castle: where economy buildings stand.
var economy_zone: Rect2 = Rect2()
## The side's builder (one, can't be hurt, enemies ignore him).
var builder: Unit = null
## Which color of the building models this side uses ("blue", "red"…, see LaneRules).
var model_color: String = ""
## Chosen buyer at the castle (see get_shop_buyer).
var shop_buyer: Unit = null
## The side's heroes, one entry per LaneRules.heroes (null = not bought yet, or dead).
var heroes: Array[Hero] = []
## Per hero: level, experience and abilities it died with (empty = never bought); it comes back
## with them when bought again.
var hero_saved: Array[Dictionary] = []
## The builder's inventory: LaneRules.item_slots entries, null = empty slot.
var items: Array[LaneItemData] = []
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
	wood = rules.start_wood
	stone = rules.start_stone
	food = rules.start_food


## Puts the castle at `point` (once, at the start).
func place_castle(point: Vector3) -> void:
	castle = _make_building(faction.castle, point, true)
	castle.died.connect(func() -> void: castle_destroyed.emit())


## Starts the wave income.
func start() -> void:
	_running = true
	nuke_cooldown_left = rules.nuke_first_delay
	if items.size() != rules.item_slots:
		items.resize(rules.item_slots)
	if heroes.size() != rules.heroes.size():
		heroes.resize(rules.heroes.size())
		hero_saved.resize(rules.heroes.size())
	if builder == null:
		_spawn_builder()


func _physics_process(delta: float) -> void:
	if _running:
		nuke_cooldown_left = maxf(0.0, nuke_cooldown_left - delta)


func stop() -> void:
	_running = false


## Gold this side gets with the next wave: the castle plus every standing building.
func get_wave_income() -> int:
	return get_income(&"gold")


## How much of a resource comes with the next wave: the castle, every standing building and,
## for gold, the income bought at the bank.
func get_income(kind: StringName) -> int:
	if castle == null or castle.is_dead:
		return 0
	var income: int = castle.get_income(kind)
	for building: LaneBuilding in buildings:
		if building.is_working():
			income += building.get_income(kind)
	if kind == &"gold":
		income += bought_income
	return income


## Food the next wave needs if every building sends all its troops.
func get_food_need() -> int:
	if castle == null or castle.is_dead:
		return 0
	var need: int = castle.building.units_per_wave * castle.building.food_per_unit \
		if castle.building.unit_data != null else 0
	for building: LaneBuilding in buildings:
		if building.is_working() and not building.is_upgrading() and building.building.unit_data != null:
			need += building.building.units_per_wave * building.building.food_per_unit
	return need


func get_amount(kind: StringName) -> int:
	match kind:
		&"gold":
			return gold
		&"wood":
			return wood
		&"stone":
			return stone
		&"food":
			return food
	return 0


func add_resource(kind: StringName, amount: int) -> void:
	if amount == 0:
		return
	match kind:
		&"gold":
			add_gold(amount)
			return
		&"wood":
			wood += amount
		&"stone":
			stone += amount
		&"food":
			food += amount
	resources_changed.emit()


func can_pay(cost: Dictionary) -> bool:
	for kind: StringName in cost:
		if get_amount(kind) < int(cost[kind]):
			return false
	return true


func pay(cost: Dictionary) -> void:
	for kind: StringName in cost:
		add_resource(kind, -int(cost[kind]))


## "Не хватает: 40 дерева, 10 камня" for what `cost` lacks.
func missing_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for kind: StringName in cost:
		var lack: int = int(cost[kind]) - get_amount(kind)
		if lack > 0:
			parts.append("%d %s" % [lack, RESOURCE_NAMES[kind]])
	return "Не хватает: " + ", ".join(parts)


## "120з 40д" (zero parts are left out).
static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for kind: StringName in RESOURCES:
		if int(cost.get(kind, 0)) > 0:
			parts.append("%d%s" % [int(cost[kind]), RESOURCE_MARKS[kind]])
	return " ".join(parts) if not parts.is_empty() else "даром"


## Has a standing building that offers `service` (forge, bank).
func has_service(service: BuildingData.Service) -> bool:
	for building: LaneBuilding in buildings:
		if building.is_working() and building.building.service == service:
			return true
	return false


func count_of(building: BuildingData) -> int:
	return buildings.filter(func(b: LaneBuilding) -> bool: return b.building == building).size()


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
		return snap_to_grid(point, _area_for(building))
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
	return get_tower_spots() if building.is_tower else get_grid_spots(_area_for(building))


## Where a (non-tower) building may stand: the front zone, or behind the castle for economy.
func _area_for(building: BuildingData) -> Rect2:
	return economy_zone if building.behind_base else zone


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
func snap_to_grid(point: Vector3, area: Rect2 = Rect2()) -> Vector3:
	if area.size == Vector2.ZERO:
		area = zone
	var step: float = rules.build_grid_step
	var x: float = area.position.x + (floorf((point.x - area.position.x) / step) + 0.5) * step
	var z: float = area.position.y + (floorf((point.z - area.position.y) / step) + 0.5) * step
	return Vector3(x, 0.0, z)


## All grid spots of the build zone (or of `area`).
func get_grid_spots(area: Rect2 = Rect2()) -> Array[Vector3]:
	var grid_area: Rect2 = area if area.size != Vector2.ZERO else zone
	var spots: Array[Vector3] = []
	var step: float = rules.build_grid_step
	var columns: int = floori(grid_area.size.x / step)
	var rows: int = floori(grid_area.size.y / step)
	for column: int in columns:
		for row: int in rows:
			spots.append(Vector3(grid_area.position.x + (column + 0.5) * step, 0.0,
				grid_area.position.y + (row + 0.5) * step))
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
	if building.max_count > 0 and count_of(building) >= building.max_count:
		return "%s: можно не больше %d" % [building.display_name, building.max_count]
	if check_gold and not can_pay(building.get_cost()):
		return missing_text(building.get_cost())
	if building.is_tower:
		if not _on_tower_line(point):
			return "Башни строятся только на линии у дороги"
	elif building.behind_base:
		if not economy_zone.has_point(Vector2(point.x, point.z)):
			return "Это здание строится за замком"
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
	pay(building.get_cost())
	var instance: LaneBuilding = _make_building(building, spot, false)
	instance.start_construction(rules.work_time(building.get_cost(), rules.build_time_base,
		rules.build_seconds_per_100))
	buildings.append(instance)
	instance.died.connect(_on_building_died.bind(instance))
	buildings_changed.emit()
	return ""


## Upgrades a building of this side. Returns an error text, "" if done.
func upgrade(target: LaneBuilding) -> String:
	if target == null or not is_instance_valid(target) or target.is_dead or not buildings.has(target):
		return "Это не ваше здание"
	if not target.is_ready():
		return "Здание ещё строится"
	if target.is_upgrading():
		return "Здание уже улучшается"
	var next: BuildingUpgrade = target.get_next_upgrade()
	if next == null:
		return "Здание уже улучшено до предела"
	if not can_pay(next.get_cost()):
		return missing_text(next.get_cost())
	pay(next.get_cost())
	target.start_upgrade(rules.work_time(next.get_cost(), rules.upgrade_time_base, rules.upgrade_seconds_per_100))
	buildings_changed.emit()
	return ""


## What selling `target` gives back: a share of everything spent on it and its upgrades.
func get_sell_price(target: LaneBuilding) -> Dictionary:
	var spent: Dictionary = target.building.get_cost()
	for i: int in target.level:
		var upgrade_cost: Dictionary = target.building.upgrades[i].get_cost()
		for kind: StringName in upgrade_cost:
			spent[kind] = int(spent.get(kind, 0)) + int(upgrade_cost[kind])
	for kind: StringName in spent:
		spent[kind] = floori(int(spent[kind]) * rules.sell_refund)
	return spent


## Sells a building of this side. Returns an error text, "" if sold.
func sell(target: LaneBuilding) -> String:
	if target == null or not is_instance_valid(target) or target.is_dead or not buildings.has(target):
		return "Выберите своё здание"
	if target.is_castle:
		return "Замок нельзя продать"
	var refund: Dictionary = get_sell_price(target)
	for kind: StringName in refund:
		add_resource(kind, int(refund[kind]))
	buildings.erase(target)
	target.remove_sold()
	buildings_changed.emit()
	return ""


# --- Builders ---------------------------------------------------------------

## Sites (placed, not built yet) of this side.
func get_sites() -> Array[LaneBuilding]:
	return buildings.filter(func(b: LaneBuilding) -> bool: return not b.is_dead and not b.is_ready())


func is_builder_busy() -> bool:
	if builder == null:
		return false
	var brain: LaneBuilder = builder.get_node_or_null("LaneBuilder") as LaneBuilder
	return brain != null and brain.is_busy()


## How far toward the enemy the builder may go (X): the far end of the tower lines.
func get_builder_limit_x() -> float:
	var limit: float = castle.global_position.x if castle != null else 0.0
	for line: Rect2 in tower_lines:
		var far_end: float = line.end.x if forward > 0.0 else line.position.x
		limit = maxf(limit, far_end) if forward > 0.0 else minf(limit, far_end)
	return limit


## The oldest site nobody works on (sites are built in the order they were placed), now given
## to `unit` (or null).
func take_build_job(unit: Unit) -> LaneBuilding:
	for site: LaneBuilding in get_sites():
		var taken: bool = site.builder != null and is_instance_valid(site.builder) \
			and not site.builder.is_dead and site.builder != unit
		if not taken:
			site.builder = unit
			return site
	return null


## The builder and living heroes standing at the castle (they can buy there).
func get_shop_customers() -> Array[Unit]:
	var result: Array[Unit] = []
	if castle == null or castle.is_dead:
		return result
	var everyone: Array[Unit] = [builder]
	everyone.append_array(heroes)
	for unit: Unit in everyone:
		if is_at_shop(unit):
			result.append(unit)
	return result


func is_at_shop(unit: Unit) -> bool:
	return unit != null and is_instance_valid(unit) and not unit.is_dead and castle != null \
		and not castle.is_dead and unit.edge_distance_to(castle) <= rules.shop_range


## Who buys at the castle now: the chosen buyer if it stands there, else the first one standing
## there (null = nobody at the castle). The red arrow shows it.
func get_shop_buyer() -> Unit:
	if is_at_shop(shop_buyer):
		return shop_buyer
	var customers: Array[Unit] = get_shop_customers()
	return customers[0] if not customers.is_empty() else null


## The player picks the buyer: RMB on the castle with the unit selected, or "Лавка" on its card.
func set_shop_buyer(unit: Unit) -> void:
	shop_buyer = unit


## Where the idle builder waits: behind the castle.
func get_builder_home() -> Vector3:
	if castle == null:
		return Vector3.ZERO
	return castle.global_position - Vector3(forward, 0.0, 0.0) * (castle.data.body_radius + 3.0)


func _spawn_builder() -> void:
	if rules.builder_scene == null or rules.builder_data == null or castle == null:
		return
	var unit: Unit = rules.builder_scene.instantiate()
	var old_ai: Node = unit.get_node_or_null("EnemyAI")
	if old_ai != null:
		unit.remove_child(old_ai)
		old_ai.free()
	unit.data = rules.builder_data
	unit.team = team
	unit.set_team_color(color.lightened(0.45))
	var body: MeshInstance3D = unit.get_node_or_null("Visual/Body") as MeshInstance3D
	if body != null:
		var material := StandardMaterial3D.new()
		material.albedo_color = color.lightened(0.45)  # lighter than the troops
		body.material_override = material
	var brain := LaneBuilder.new()
	brain.name = "LaneBuilder"
	brain.side = self
	unit.add_child(brain)
	unit.position = _units_root.to_local(_find_spawn_spot(get_builder_home(), unit.data.body_radius))
	unit.invulnerable = true
	var bar: Node = unit.get_node_or_null("HealthBar")
	if bar != null:
		unit.remove_child(bar)
		bar.free()
	_units_root.add_child(unit, true)
	# Out of the unit group: nobody finds him as a target, no area effect touches him.
	unit.remove_from_group(Unit.GROUP)
	builder = unit
	var item_node := BuilderItems.new()
	item_node.name = "BuilderItems"
	item_node.side = self
	unit.add_child(item_node)
	unit.killed_unit.connect(_on_trooper_killed)  # wand kills pay like troop kills


# --- Hero -------------------------------------------------------------------

## Price of hero `index` now: the base price the first time, more for a higher level after it died.
func get_hero_price(index: int) -> int:
	if hero_saved[index].is_empty():
		return rules.hero_price
	return rules.hero_price + rules.hero_price_per_level * int(hero_saved[index].level)


func has_hero(index: int) -> bool:
	var hero: Hero = heroes[index] if index >= 0 and index < heroes.size() else null
	return hero != null and is_instance_valid(hero) and not hero.is_dead


func get_alive_heroes() -> Array[Hero]:
	var result: Array[Hero] = []
	for index: int in heroes.size():
		if has_hero(index):
			result.append(heroes[index])
	return result


## Level of hero `index`: alive, or the one it died with (0 = never bought).
func get_hero_level(index: int) -> int:
	if has_hero(index):
		return heroes[index].level
	return 0 if hero_saved[index].is_empty() else int(hero_saved[index].level)


## Buys hero `index` at the castle. Error text or "".
func buy_hero(index: int) -> String:
	if rules.hero_scene == null or index < 0 or index >= rules.heroes.size():
		return "Такого героя нет"
	if castle == null or castle.is_dead:
		return "Замок разрушен"
	if has_hero(index):
		return "Этот герой уже в бою"
	var price: int = get_hero_price(index)
	if gold < price:
		return missing_text({&"gold": price})
	add_gold(-price)
	var data: HeroData = rules.heroes[index]
	var unit: Hero = rules.hero_scene.instantiate()
	unit.data = data
	unit.team = team
	paint_hero(unit, data)
	var front: Vector3 = castle.global_position \
		+ Vector3(forward, 0.0, 0.0) * (castle.data.body_radius + SPAWN_GAP + unit.data.body_radius)
	unit.position = _units_root.to_local(_find_spawn_spot(front, unit.data.body_radius))
	unit.rotation.y = atan2(-forward, 0.0)
	var brain := LaneHeroBrain.new()
	brain.name = "LaneHeroBrain"
	brain.side = self
	brain.always_active = get_node_or_null("LaneAI") != null
	unit.add_child(brain)
	_units_root.add_child(unit, true)
	if not hero_saved[index].is_empty():
		unit.restore_progress(hero_saved[index])
	heroes[index] = unit
	unit.killed_unit.connect(_on_trooper_killed)
	unit.died.connect(_on_hero_died.bind(index, unit))
	hero_changed.emit()
	return ""


## Buys a potion into the bag of hero `index` (alive). Error text or "".
func buy_potion(item: ItemData, index: int) -> String:
	if castle == null or castle.is_dead:
		return "Замок разрушен"
	if not has_hero(index):
		return "Нет живого героя, которому купить"
	var hero: Hero = heroes[index]
	if not hero.can_add_item(item):
		if item.max_stack > 1 and hero.items.has(item):
			return "У героя уже %d — больше не помещается" % item.max_stack
		return "Сумка героя полна"
	if gold < item.cost:
		return missing_text({&"gold": item.cost})
	add_gold(-item.cost)
	hero.add_item(item)
	return ""


## Body in the side's color, nose and blade in the hero's own color.
func paint_hero(unit: Hero, data: HeroData) -> void:
	unit.set_team_color(color)
	if team != Unit.Team.PLAYER:
		unit.mark_as_enemy_hero(rules.enemy_hero_color)
	var body: MeshInstance3D = unit.get_node_or_null("Visual/Body") as MeshInstance3D
	if body != null:
		var material := StandardMaterial3D.new()
		material.albedo_color = color.darkened(0.25)
		material.metallic = 0.4
		body.material_override = material
	var accent := StandardMaterial3D.new()
	accent.albedo_color = data.accent_color
	for path: String in ["Visual/Nose", "Visual/Weapon/Blade"]:
		var part: MeshInstance3D = unit.get_node_or_null(path) as MeshInstance3D
		if part != null:
			part.material_override = accent


func _on_hero_died(index: int, unit: Hero) -> void:
	hero_saved[index] = unit.save_progress()
	if heroes[index] == unit:
		heroes[index] = null
	if enemy != null:
		enemy.give_hero_experience(unit)
	hero_changed.emit()


## An enemy of this side died: heroes close enough share the experience for it.
func give_hero_experience(victim: Unit) -> void:
	if victim == null or not is_instance_valid(victim):
		return
	var near: Array[Hero] = []
	for hero: Hero in get_alive_heroes():
		if UnitMover.flat_distance(hero.global_position, victim.global_position) <= rules.hero_xp_radius:
			near.append(hero)
	if near.is_empty():
		return
	var amount: float = victim.get_max_health() * rules.hero_xp_per_health / near.size()
	for hero: Hero in near:
		hero.gain_experience(amount)


# --- Items ------------------------------------------------------------------

func get_free_slot() -> int:
	return items.find(null)


## Buys an item at the castle into the builder's first free slot. Error text or "".
func buy_item(item: LaneItemData) -> String:
	if castle == null or castle.is_dead:
		return "Замок разрушен"
	if get_free_slot() < 0:
		return "У строителя нет свободных слотов"
	if gold < item.price:
		return missing_text({&"gold": item.price})
	add_gold(-item.price)
	items[get_free_slot()] = item
	items_changed.emit()
	return ""


func get_item_sell_price(item: LaneItemData) -> int:
	return roundi(item.price * rules.item_sell_share)


## Sells the item in `slot` at the castle. Error text or "".
func sell_item(slot: int) -> String:
	if slot < 0 or slot >= items.size() or items[slot] == null:
		return "Слот пуст"
	if castle == null or castle.is_dead:
		return "Замок разрушен"
	add_gold(get_item_sell_price(items[slot]))
	items[slot] = null
	items_changed.emit()
	return ""


## Sends the builder to put the item from `slot` on the ground at `point`, in a chest.
func drop_item(slot: int, point: Vector3) -> String:
	if slot < 0 or slot >= items.size() or items[slot] == null:
		return "Слот пуст"
	if not can_builder_reach(point):
		return "Строитель не ходит за линию башен"
	_builder_brain().give_task(LaneBuilder.Task.DROP, point, slot)
	return ""


## Sends the builder to pick up a chest.
func pick_up(chest: ItemChest) -> String:
	if not can_builder_reach(chest.global_position):
		return "Строитель не ходит за линию башен"
	if get_free_slot() < 0:
		return "У строителя нет свободных слотов"
	_builder_brain().give_task(LaneBuilder.Task.PICK_UP, chest.global_position, -1, chest)
	return ""


## Called by the builder next to the spot: the chest appears, the slot empties.
func put_item_down(slot: int, point: Vector3) -> void:
	if slot < 0 or slot >= items.size() or items[slot] == null:
		return
	var chest := ItemChest.new()
	chest.item = items[slot]
	items[slot] = null
	chest.position = _units_root.to_local(Vector3(point.x, 0.0, point.z))
	_units_root.add_child(chest)
	items_changed.emit()


## Called by the builder next to the chest.
func take_item(chest: ItemChest) -> bool:
	var slot: int = get_free_slot()
	if slot < 0 or chest == null or not is_instance_valid(chest) or chest.is_queued_for_deletion():
		return false
	items[slot] = chest.item
	chest.queue_free()
	items_changed.emit()
	return true


func can_builder_reach(point: Vector3) -> bool:
	return (point.x - get_builder_limit_x()) * forward <= 0.0


func _builder_brain() -> LaneBuilder:
	return builder.get_node("LaneBuilder") as LaneBuilder


# --- Forge and bank ---------------------------------------------------------

func get_research_level(troop_class: StringName, stat: StringName) -> int:
	return int(research.get(LaneForge.key(troop_class, stat), 0))


## Price of the next level of a forge improvement (empty at the top level).
func get_research_cost(troop_class: StringName, stat: StringName) -> Dictionary:
	var next: int = get_research_level(troop_class, stat) + 1
	if next > rules.forge_levels:
		return {}
	return {&"gold": rules.forge_gold * next, &"wood": rules.forge_wood * next, &"stone": rules.forge_stone * next}


## Forge improvement for a class of troops. Returns an error text, "" if done.
func do_research(troop_class: StringName, stat: StringName) -> String:
	if not has_service(BuildingData.Service.FORGE):
		return "Нужна кузница"
	var cost: Dictionary = get_research_cost(troop_class, stat)
	if cost.is_empty():
		return "Уже улучшено до предела"
	if not can_pay(cost):
		return missing_text(cost)
	pay(cost)
	research[LaneForge.key(troop_class, stat)] = get_research_level(troop_class, stat) + 1
	buildings_changed.emit()
	return ""


func get_bank_income_price() -> int:
	return rules.bank_income_price + rules.bank_income_price_step * bank_purchases


## Bank: pay gold for more gold every wave.
func buy_income() -> String:
	if not has_service(BuildingData.Service.BANK):
		return "Нужен банк"
	var price: int = get_bank_income_price()
	if gold < price:
		return missing_text({&"gold": price})
	add_gold(-price)
	bought_income += rules.bank_income_amount
	bank_purchases += 1
	return ""


## Bank: sell one lot of a resource for a little gold.
func sell_resource(kind: StringName) -> String:
	if not has_service(BuildingData.Service.BANK):
		return "Нужен банк"
	if get_amount(kind) < rules.bank_lot:
		return missing_text({kind: rules.bank_lot})
	add_resource(kind, -rules.bank_lot)
	add_gold(int(rules.bank_sell_price[kind]))
	return ""


## Bank: buy one lot of a resource for a lot of gold.
func buy_resource(kind: StringName) -> String:
	if not has_service(BuildingData.Service.BANK):
		return "Нужен банк"
	var price: int = int(rules.bank_buy_price[kind])
	if gold < price:
		return missing_text({&"gold": price})
	add_gold(-price)
	add_resource(kind, rules.bank_lot)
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
	instance.model_color = model_color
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
		for kind: StringName in RESOURCES:
			add_resource(kind, get_income(kind))
	var missing: int = _spawn_from(castle)
	for building: LaneBuilding in buildings:
		missing += _spawn_from(building)
	if missing > 0:
		food_short.emit(missing)


## Sends the building's troops while there is food; returns how many stayed home for lack of it.
func _spawn_from(building: LaneBuilding) -> int:
	var data: BuildingData = building.building
	if data.unit_scene == null or data.unit_data == null:
		return 0
	if building != castle and (not building.is_working() or building.is_upgrading()):
		return 0  # a site or an upgrade in progress sends nobody
	for i: int in data.units_per_wave:
		if _alive_troops >= rules.max_units_per_side:
			return 0
		if food < data.food_per_unit:
			return data.units_per_wave - i
		add_resource(&"food", -data.food_per_unit)
		_spawn_trooper(building)
	return 0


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
	LaneForge.apply(unit, research)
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
	unit.died.connect(func() -> void:
		if enemy != null:
			enemy.give_hero_experience(unit))


## Team color on the body, so both armies are easy to tell apart.
func _paint(unit: Unit) -> void:
	unit.set_team_color(color)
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
