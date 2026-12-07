class_name LaneController
extends Node
## Mouse and keys in the "Битва баз" mode.
##   1, 2, 3… or a build button → a see-through building follows the mouse
##     (green = can build here, red = can't); LMB builds, Shift+LMB builds and keeps going,
##     RMB or Esc cancels.
##   LMB on a building or a trooper selects it (the HUD shows its info), on the ground deselects.
##   U upgrades the selected building.
##   A click on an inventory slot takes the builder's item: LMB on the own castle sells it,
##     LMB on the ground sends the builder to drop it there in a chest; RMB or Esc puts it back.
##   LMB on a chest sends the builder to pick it up.
##   The hero (F1 or LMB selects it): RMB on the ground walks, RMB on an enemy attacks,
##     Q W E R cast its abilities, S stops.

## Emitted when the selected building or trooper changes (null = nothing selected).
signal selection_changed(selected: Unit)
## Double-click: all the player's buildings of one kind are selected (empty = single selection).
signal group_changed(group: Array[LaneBuilding])
## A short text for the player ("Не хватает золота").
signal message(text: String)
## The inventory slot being moved changed (−1 = none).
signal held_item_changed(slot: int)

const RAY_LENGTH: float = 500.0
## Units and buildings are on physics layer 3 (value 4), flying units on layer 4 (value 8).
const UNIT_MASK: int = 4 | Unit.AIR_LAYER
const GHOST_OK_COLOR: Color = Color(0.3, 1.0, 0.4, 0.45)
const GHOST_BAD_COLOR: Color = Color(1.0, 0.25, 0.2, 0.45)
## Actions that start building the 1st, 2nd, 3rd… entry of the faction's build list
## (buildings, then towers).
## Abilities of the selected hero, in its ability order (the 5th one is passive).
const HERO_ABILITY_ACTIONS: Array[StringName] = [&"ability_1", &"ability_2", &"ability_3", &"ability_4"]
const BUILD_ACTIONS: Array[StringName] = [&"item_1", &"item_2", &"item_3", &"item_4", &"item_5", &"item_6",
	&"item_7", &"item_8"]

@export var camera: Camera3D
## The see-through building is added here.
@export var ghost_parent: Node3D

## The player's side; set by LaneMatch when the match starts.
var side: LaneSide
var selected: Unit = null
## Buildings selected together by a double-click (upgrade and sell act on all of them).
var group: Array[LaneBuilding] = []

var _placing: BuildingData = null
## Aiming the castle's nuclear strike (the ghost is then a flat circle of the blast).
var _aiming_nuke: bool = false
## Inventory slot of the item being moved (−1 = none).
var held_slot: int = -1
var _ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D
## Attack range of the tower being placed (child of the ghost).
var _ghost_ring: MeshInstance3D


func _ready() -> void:
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost = MeshInstance3D.new()
	_ghost.name = "BuildGhost"
	_ghost.visible = false
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Follows the mouse every frame: drawn where it is, not interpolated.
	_ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ghost_parent.add_child.call_deferred(_ghost)


func is_placing() -> bool:
	return _placing != null or _aiming_nuke or held_slot >= 0


## Takes the builder's item from `slot` (a second click on the same slot puts it back).
func hold_item(slot: int) -> void:
	if side == null:
		return
	if held_slot == slot:
		cancel_placement()
		return
	if slot < 0 or slot >= side.items.size() or side.items[slot] == null:
		message.emit("Слот пуст")
		return
	cancel_placement()
	held_slot = slot
	held_item_changed.emit(held_slot)
	message.emit("%s: щёлкните по замку — продать за %dз, по земле — выбросить в сундук" % [
		side.items[slot].display_name, side.get_item_sell_price(side.items[slot])])


## Starts aiming the castle's nuclear strike: LMB strikes, RMB/Esc cancels.
func start_nuke_targeting() -> void:
	if side == null:
		return
	if side.castle == null or side.castle.is_dead:
		message.emit("Замок разрушен")
		return
	if side.nuke_cooldown_left > 0.0:
		message.emit("Ядерный удар будет готов через %d с" % ceili(side.nuke_cooldown_left))
		return
	cancel_placement()
	if _ghost_ring != null:
		_ghost_ring.queue_free()
		_ghost_ring = null
	_aiming_nuke = true
	var disc := CylinderMesh.new()
	disc.top_radius = side.rules.nuke_radius
	disc.bottom_radius = side.rules.nuke_radius
	disc.height = 0.1
	disc.material = _ghost_material
	_ghost.mesh = disc
	_update_ghost()


## Sells the selected building of the player.
func sell_selected() -> void:
	var targets: Array[LaneBuilding] = _selected_buildings()
	if side == null or targets.is_empty():
		message.emit("Выберите своё здание")
		return
	var total: Dictionary = {}
	select(null)
	var sold: int = 0
	for building: LaneBuilding in targets:
		var price: Dictionary = side.get_sell_price(building)
		if side.sell(building).is_empty():
			sold += 1
			for kind: StringName in price:
				total[kind] = int(total.get(kind, 0)) + int(price[kind])
	if sold > 0:
		message.emit("Продано зданий: %d, получено %s" % [sold, LaneSide.cost_text(total)])


## The player's own buildings in the selection: the double-click group, or the one selected.
func _selected_buildings() -> Array[LaneBuilding]:
	if side == null:
		return []
	var result: Array[LaneBuilding] = []
	var candidates: Array[LaneBuilding] = group.duplicate()
	if candidates.is_empty() and selected is LaneBuilding:
		candidates.append(selected as LaneBuilding)
	for building: LaneBuilding in candidates:
		if is_instance_valid(building) and not building.is_dead and side.buildings.has(building):
			result.append(building)
	return result


## Starts placing entry number `index` (0-based) of the faction's build list.
func start_placement(index: int) -> void:
	if side == null:
		return
	var list: Array[BuildingData] = side.faction.get_build_list()
	if index < 0 or index >= list.size():
		return
	var building: BuildingData = list[index]
	_aiming_nuke = false
	if not side.can_pay(building.get_cost()):
		message.emit(side.missing_text(building.get_cost()))
		return
	_placing = building
	var mesh := CylinderMesh.new()
	mesh.top_radius = building.stats.body_radius
	mesh.bottom_radius = building.stats.body_radius
	mesh.height = building.height
	mesh.material = _ghost_material
	_ghost.mesh = mesh
	if _ghost_ring != null:
		_ghost_ring.queue_free()
		_ghost_ring = null
	if building.is_tower:
		_ghost_ring = LaneBuilding.make_range_ring(building.stats.body_radius + building.stats.attack_range)
		_ghost_ring.position.y = -building.height * 0.5 + 0.05
		_ghost.add_child(_ghost_ring)
	_update_ghost()


func cancel_placement() -> void:
	_placing = null
	_aiming_nuke = false
	_ghost.visible = false
	if held_slot >= 0:
		held_slot = -1
		held_item_changed.emit(held_slot)


func upgrade_selected() -> void:
	if selected is LaneBuilding and (selected as LaneBuilding).is_castle:
		message.emit("Замок не улучшается")
		return
	var targets: Array[LaneBuilding] = _selected_buildings()
	if targets.is_empty():
		message.emit("Выберите своё здание")
		return
	# Lowest level first, so a group evens out.
	targets.sort_custom(func(a: LaneBuilding, b: LaneBuilding) -> bool: return a.level < b.level)
	var done: int = 0
	var problem: String = ""
	for building: LaneBuilding in targets:
		var result: String = side.upgrade(building)
		if result.is_empty():
			done += 1
		elif problem.is_empty():
			problem = result
	if targets.size() > 1:
		message.emit("Улучшено: %d из %d%s" % [done, targets.size(),
			"" if problem.is_empty() else " (" + problem + ")"])
	elif not problem.is_empty():
		message.emit(problem)


func select(unit: Unit) -> void:
	_clear_group()
	if unit == selected:
		return
	if selected != null and is_instance_valid(selected):
		selected.set_highlighted(false)
		if selected is LaneBuilding:
			(selected as LaneBuilding).set_range_visible(false)
		if selected.died.is_connected(_on_selected_died):
			selected.died.disconnect(_on_selected_died)
	selected = unit
	if selected != null:
		selected.set_highlighted(true)
		if selected is LaneBuilding:
			(selected as LaneBuilding).set_range_visible(true)
		selected.died.connect(_on_selected_died)
	selection_changed.emit(selected)


func _on_selected_died() -> void:
	select(null)


func _input(event: InputEvent) -> void:
	# Before the GUI and before Esc-to-menu: Esc and RMB only cancel placing.
	if not is_placing():
		return
	var right_click: bool = event is InputEventMouseButton and event.pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT
	if right_click or event.is_action_pressed("cancel"):
		cancel_placement()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if side == null:
		return
	for i: int in BUILD_ACTIONS.size():
		if event.is_action_pressed(BUILD_ACTIONS[i]):
			start_placement(i)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("upgrade_building"):
		upgrade_selected()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("sell_building"):
		sell_selected()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("nuke"):
		start_nuke_targeting()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("select_hero"):
		if side.has_hero():
			select(side.hero)
		else:
			message.emit("Героя нет — его можно купить в замке")
		get_viewport().set_input_as_handled()
		return
	if _hero_selected() and _hero_key(event):
		get_viewport().set_input_as_handled()
		return
	var order_click: InputEventMouseButton = event as InputEventMouseButton
	if order_click != null and order_click.pressed and order_click.button_index == MOUSE_BUTTON_RIGHT \
			and _hero_selected():
		_order_hero(order_click.position)
		get_viewport().set_input_as_handled()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	if held_slot >= 0:
		_try_put_item(click.position)
	elif _aiming_nuke:
		_try_nuke(click.position)
	elif _placing != null:
		_try_place(click.position, click.shift_pressed)
	elif click.double_click:
		select_all_like(_unit_at(click.position))
	else:
		var unit: Unit = _unit_at(click.position)
		var point: Variant = _ground_point(click.position)
		var chest: ItemChest = null if unit != null or point == null else ItemChest.find_near(get_tree(), point)
		if chest != null:
			var problem: String = side.pick_up(chest)
			message.emit("Строитель идёт за предметом: %s" % chest.item.display_name if problem.is_empty() else problem)
		else:
			select(unit)


func _hero_selected() -> bool:
	return side != null and side.has_hero() and selected == side.hero


## Q W E R and S for the selected hero. Returns true if the key was one of them.
func _hero_key(event: InputEvent) -> bool:
	var hero: Hero = side.hero
	for i: int in mini(HERO_ABILITY_ACTIONS.size(), hero.get_ability_count()):
		if event.is_action_pressed(HERO_ABILITY_ACTIONS[i]):
			cast_hero_ability(i)
			return true
	if event.is_action_pressed("stop"):
		hero.order_stop()
		return true
	return false


func cast_hero_ability(index: int) -> void:
	if not side.has_hero():
		return
	var problem: String = side.hero.get_cast_problem(index)
	if not problem.is_empty():
		message.emit(problem)
		return
	side.hero.cast_ability(index)


func learn_hero_ability(index: int) -> void:
	if side.has_hero() and not side.hero.learn_ability(index):
		message.emit("Нельзя изучить: нет очков навыков или нужен уровень героя выше")


## RMB with the hero selected: attack the enemy under the mouse, or walk there.
func _order_hero(screen_position: Vector2) -> void:
	var hero: Hero = side.hero
	var unit: Unit = _unit_at(screen_position)
	if unit != null and hero.is_hostile_to(unit) and hero.can_target(unit) and not unit.is_invisible():
		hero.order_attack(unit)
		return
	var point: Variant = _ground_point(screen_position)
	if point != null:
		hero.order_move(point)


## Double-click on an own building: selects every building of the same kind.
func select_all_like(unit: Unit) -> void:
	var building: LaneBuilding = unit as LaneBuilding
	select(unit)
	if building == null or building.is_castle or side == null or not side.buildings.has(building):
		return
	for other: LaneBuilding in side.buildings:
		if other.building == building.building and not other.is_dead:
			group.append(other)
			if other != selected:
				other.set_highlighted(true)
				other.set_range_visible(true)
	group_changed.emit(group)


func _clear_group() -> void:
	if group.is_empty():
		return
	for other: LaneBuilding in group:
		if is_instance_valid(other) and other != selected:
			other.set_highlighted(false)
			other.set_range_visible(false)
	group.clear()
	group_changed.emit(group)


func _process(_delta: float) -> void:
	if is_placing():
		_update_ghost()


## Held item: on the own castle → sold; on the ground → the builder drops it there.
func _try_put_item(screen_position: Vector2) -> void:
	var slot: int = held_slot
	var unit: Unit = _unit_at(screen_position)
	if unit != null and unit == side.castle:
		var price: int = side.get_item_sell_price(side.items[slot])
		var item_name: String = side.items[slot].display_name
		var problem: String = side.sell_item(slot)
		message.emit("Продано: %s, +%dз" % [item_name, price] if problem.is_empty() else problem)
		cancel_placement()
		return
	if unit is LaneBuilding:
		message.emit("Продать предмет можно только в своём замке")
		return
	var point: Variant = _ground_point(screen_position)
	if point == null:
		return
	var result: String = side.drop_item(slot, point)
	if not result.is_empty():
		message.emit(result)
		return
	cancel_placement()


func _try_nuke(screen_position: Vector2) -> void:
	var point: Variant = _ground_point(screen_position)
	if point == null:
		return
	var problem: String = side.nuke(point)
	if not problem.is_empty():
		message.emit(problem)
		return
	cancel_placement()


func _try_place(screen_position: Vector2, keep_placing: bool) -> void:
	var point: Variant = _ground_point(screen_position)
	if point == null:
		return
	var building: BuildingData = _placing
	var problem: String = side.build(building, point)
	if not problem.is_empty():
		message.emit(problem)
		return
	if not keep_placing or not side.can_pay(building.get_cost()):
		cancel_placement()


func _update_ghost() -> void:
	if held_slot >= 0:
		_ghost.visible = false
		return
	var point: Variant = _ground_point(get_viewport().get_mouse_position())
	if point == null:
		_ghost.visible = false
		return
	if _aiming_nuke:
		_ghost.visible = true
		_ghost.global_position = (point as Vector3) + Vector3(0.0, 0.06, 0.0)
		_ghost_material.albedo_color = GHOST_OK_COLOR if side.check_nuke(point).is_empty() else GHOST_BAD_COLOR
		return
	var spot: Vector3 = side.snap(_placing, point)
	_ghost.visible = true
	_ghost.global_position = spot + Vector3(0.0, _placing.height * 0.5, 0.0)
	var ok: bool = side.check_build(_placing, spot).is_empty()
	_ghost_material.albedo_color = GHOST_OK_COLOR if ok else GHOST_BAD_COLOR


## Point on the flat ground (height 0) under the mouse, or null.
func _ground_point(screen_position: Vector2) -> Variant:
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var direction: Vector3 = camera.project_ray_normal(screen_position)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, direction)


func _unit_at(screen_position: Vector2) -> Unit:
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to, UNIT_MASK)
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var unit: Unit = hit.collider as Unit
	if unit == null or unit.is_dead:
		return null
	return unit
