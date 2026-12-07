class_name LaneController
extends Node
## Mouse and keys in the "Битва баз" mode.
##   With the builder selected (B): 1, 2, 3… or a build button → a see-through building follows the mouse
##     (green = can build here, red = can't); LMB builds, Shift+LMB builds and keeps going,
##     RMB or Esc cancels.
##   LMB on a building or a trooper selects it (the HUD shows its info), on the ground deselects.
##   U upgrades the selected building.
##   A click on an inventory slot takes the builder's item: LMB on the own castle sells it,
##     LMB on the ground sends the builder to drop it there in a chest; RMB or Esc puts it back.
##   LMB on a chest sends the builder to pick it up.
##   Heroes: LMB selects one, a frame dragged with LMB selects several (a squad), Shift+LMB adds or
##     removes one; F1 F2 F3 select a hero and point the camera at it. RMB on the ground walks,
##     RMB on an enemy attacks (the whole squad); Q W E R cast the abilities of the active hero
##     (the one whose abilities the HUD shows), S stops the squad.

## Emitted when the selected building or trooper changes (null = nothing selected).
signal selection_changed(selected: Unit)
## Double-click: all the player's buildings of one kind are selected (empty = single selection).
signal group_changed(group: Array[LaneBuilding])
## A short text for the player ("Не хватает золота").
signal message(text: String)
## The selected heroes and the active one (its abilities are shown and cast) changed.
## with_builder: the builder was framed together with the heroes (it walks with them on RMB).
signal squad_changed(squad: Array[Hero], active: Hero, with_builder: bool)
## The camera should look at this point.
signal focus_requested(point: Vector3)
## The selection frame being dragged (a zero size = none), in screen pixels.
signal box_changed(rect: Rect2)
## A warning right above the bottom panel ("Цель неуязвима").
signal notice(text: String)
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
## Selected heroes of the player; `selected` is the active one among them.
var squad: Array[Hero] = []

## The mouse moves this far with LMB held to start a selection frame, pixels.
const DRAG_START: float = 8.0
const HERO_SELECT_ACTIONS: Array[StringName] = [&"select_hero", &"select_hero_2", &"select_hero_3"]

var _press_position: Vector2 = Vector2.ZERO
var _pressing: bool = false
## The builder is in the framed group (with `squad`).
var squad_builder: bool = false
var _dragging: bool = false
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
	var hero: Hero = unit as Hero
	if hero != null and side != null and side.heroes.has(hero):
		var one: Array[Hero] = [hero]
		set_squad(one, hero)
		return
	_set_squad_highlight(false)
	squad.clear()
	squad_builder = false
	_select_one(unit)
	squad_changed.emit(squad, null, false)


## Selects several heroes at once; `active` (one of them) shows its abilities.
func set_squad(heroes: Array[Hero], active: Hero, with_builder: bool = false) -> void:
	_set_squad_highlight(false)
	squad.assign(heroes.filter(func(h: Hero) -> bool: return is_instance_valid(h) and not h.is_dead))
	if squad.is_empty():
		squad_builder = false
		_select_one(side.builder if with_builder and side != null else null)
		squad_changed.emit(squad, null, false)
		return
	squad_builder = with_builder and side != null and side.builder != null
	if not squad.has(active):
		active = squad[0]
	_select_one(active)
	_set_squad_highlight(true)
	squad_changed.emit(squad, active, squad_builder)


## Another hero of the squad becomes the active one.
func set_active_hero(hero: Hero) -> void:
	if not squad.has(hero) or hero == selected:
		return
	_select_one(hero)
	_set_squad_highlight(true)
	squad_changed.emit(squad, hero, squad_builder)


## B and the "Строитель" button: selects the builder (only he opens the build menus).
func select_builder() -> void:
	if side == null or side.builder == null:
		return
	select(side.builder)
	focus_requested.emit(side.builder.global_position)


## S and the "Стоп" button: the selected heroes stop (and are the player's again).
func stop_squad() -> void:
	for member: Hero in _live_squad():
		_take_control(member)
		member.order_stop()


## F1 F2 F3 and the portraits: selects hero `index` and points the camera at it.
func focus_hero(index: int) -> void:
	if side == null or index < 0 or index >= side.heroes.size():
		return
	if not side.has_hero(index):
		message.emit("%s не в бою — купите его в замке" % side.rules.heroes[index].display_name)
		return
	var hero: Hero = side.heroes[index]
	select(hero)
	focus_requested.emit(hero.global_position)


func _set_squad_highlight(value: bool) -> void:
	for hero: Hero in squad:
		if is_instance_valid(hero) and hero != selected:
			hero.set_highlighted(value)
	if squad_builder and side != null and side.builder != null and side.builder != selected:
		side.builder.set_highlighted(value)


func _select_one(unit: Unit) -> void:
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


## The active one died: the next hero of the squad takes its place.
func _on_selected_died() -> void:
	var rest: Array[Hero] = _live_squad()
	if rest.is_empty():
		select(null)
	else:
		set_squad(rest, rest[0], squad_builder)


func _input(event: InputEvent) -> void:
	# The frame is followed before the GUI: the mouse may be let go over the bottom panel.
	if _pressing and (event is InputEventMouseMotion or event is InputEventMouseButton):
		_handle_frame(event)
		return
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
	if event.is_action_pressed("select_builder"):
		select_builder()
		get_viewport().set_input_as_handled()
		return
	for i: int in BUILD_ACTIONS.size():
		if event.is_action_pressed(BUILD_ACTIONS[i]) and side.builder != null and selected == side.builder:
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
	for i: int in HERO_SELECT_ACTIONS.size():
		if event.is_action_pressed(HERO_SELECT_ACTIONS[i]):
			focus_hero(i)
			get_viewport().set_input_as_handled()
			return
	if _hero_selected() and _hero_key(event):
		get_viewport().set_input_as_handled()
		return
	var order_click: InputEventMouseButton = event as InputEventMouseButton
	if order_click != null and order_click.pressed and order_click.button_index == MOUSE_BUTTON_RIGHT \
			and _hero_selected():
		_order_squad(order_click.position)
		get_viewport().set_input_as_handled()
		return
	if order_click != null and order_click.pressed and order_click.button_index == MOUSE_BUTTON_RIGHT \
			and _builder_selected():
		_order_builder(order_click.position)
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
		_pressing = false
		select_all_like(_unit_at(click.position))
	else:
		# Selection waits for the release: the press may start a frame.
		_pressing = true
		_dragging = false
		_press_position = click.position


## LMB held and moved: a frame; released: selects what was clicked or framed. True if handled.
func _handle_frame(event: InputEvent) -> bool:
	if not _pressing:
		return false
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		if not _dragging and motion.position.distance_to(_press_position) >= DRAG_START:
			_dragging = true
		if _dragging:
			box_changed.emit(Rect2(_press_position, motion.position - _press_position).abs())
		return false
	var release: InputEventMouseButton = event as InputEventMouseButton
	if release == null or release.pressed or release.button_index != MOUSE_BUTTON_LEFT:
		return false
	_pressing = false
	get_viewport().set_input_as_handled()
	if _dragging:
		_dragging = false
		box_changed.emit(Rect2())
		_select_in_frame(Rect2(_press_position, release.position - _press_position).abs())
	else:
		_click_select(release.position, release.shift_pressed)
	return true


## The player's heroes and builder inside the frame become the selected group.
func _select_in_frame(frame: Rect2) -> void:
	var found: Array[Hero] = []
	for hero: Hero in side.get_alive_heroes():
		if _in_frame(hero, frame):
			found.append(hero)
	var builder_in: bool = side.builder != null and _in_frame(side.builder, frame)
	if found.is_empty():
		select(side.builder if builder_in else null)
	else:
		set_squad(found, found[0], builder_in)


func _in_frame(unit: Unit, frame: Rect2) -> bool:
	var aim: Vector3 = unit.global_position + Vector3(0.0, 1.0, 0.0)
	return not camera.is_position_behind(aim) and frame.has_point(camera.unproject_position(aim))


func _click_select(at: Vector2, shift: bool) -> void:
	var unit: Unit = _unit_at(at)
	var hero: Hero = unit as Hero
	if shift and hero != null and side.heroes.has(hero) and not squad.is_empty():
		var heroes: Array[Hero] = squad.duplicate()
		if heroes.has(hero):
			heroes.erase(hero)
		else:
			heroes.append(hero)
		set_squad(heroes, selected as Hero if heroes.has(selected) else hero, squad_builder)
		return
	if shift and unit != null and unit == side.builder and not squad.is_empty():
		set_squad(squad.duplicate(), selected as Hero, not squad_builder)
		return
	var point: Variant = _ground_point(at)
	var chest: ItemChest = null if unit != null or point == null else ItemChest.find_near(get_tree(), point)
	if chest != null:
		var problem: String = side.pick_up(chest)
		message.emit("Строитель идёт за предметом: %s" % chest.item.display_name if problem.is_empty() else problem)
	else:
		select(unit)


func _hero_selected() -> bool:
	return side != null and selected is Hero and side.heroes.has(selected) and not selected.is_dead


## Q W E R for the active hero, S for the squad. Returns true if the key was one of them.
func _hero_key(event: InputEvent) -> bool:
	var hero: Hero = selected as Hero
	for i: int in mini(HERO_ABILITY_ACTIONS.size(), hero.get_ability_count()):
		if event.is_action_pressed(HERO_ABILITY_ACTIONS[i]):
			cast_hero_ability(i)
			return true
	if event.is_action_pressed("stop"):
		stop_squad()
		return true
	return false


func _live_squad() -> Array[Hero]:
	var result: Array[Hero] = []
	result.assign(squad.filter(func(h: Hero) -> bool: return is_instance_valid(h) and not h.is_dead))
	return result


## An order from the player: the hero's automatic control lets go.
func _take_control(hero: Hero) -> void:
	var brain: LaneHeroBrain = hero.get_node_or_null("LaneHeroBrain") as LaneHeroBrain
	if brain != null:
		brain.take_manual_control()


func cast_hero_ability(index: int) -> void:
	if not _hero_selected():
		return
	var hero: Hero = selected as Hero
	var problem: String = hero.get_cast_problem(index)
	if not problem.is_empty():
		if problem == "Цель неуязвима":
			notice.emit(problem)
		else:
			message.emit(problem)
		return
	_take_control(hero)
	hero.cast_ability(index)


## Drinks the potion in `slot` of the active hero's bag.
func use_hero_item(slot: int) -> void:
	if _hero_selected() and not (selected as Hero).use_item(slot):
		message.emit("Этот предмет нельзя использовать")


func learn_hero_ability(index: int) -> void:
	if _hero_selected() and not (selected as Hero).learn_ability(index):
		message.emit("Нельзя изучить: нет очков навыков или нужен уровень героя выше")


## Switches the automatic control of the active hero.
func toggle_hero_auto() -> void:
	if not _hero_selected():
		return
	var brain: LaneHeroBrain = selected.get_node_or_null("LaneHeroBrain") as LaneHeroBrain
	if brain != null:
		brain.set_auto_enabled(not brain.auto_enabled)
		message.emit("Автоуправление %s: %s" % [selected.data.display_name, "вкл" if brain.auto_enabled else "выкл"])


func _builder_selected() -> bool:
	return side != null and side.builder != null and selected == side.builder and not side.builder.is_dead


## RMB with the builder selected: it walks there and stays (on the own castle: becomes its buyer).
func _order_builder(screen_position: Vector2) -> void:
	var brain: LaneBuilder = side.builder.get_node_or_null("LaneBuilder") as LaneBuilder
	if brain == null:
		return
	var unit: Unit = _unit_at(screen_position)
	if unit != null and unit == side.castle:
		side.set_shop_buyer(side.builder)
		brain.order_move(shop_point(side.builder))
		message.emit("Строитель идёт к замку за покупками")
		return
	var point: Variant = _ground_point(screen_position)
	if point != null:
		brain.order_move(point)


## The spot at the castle's edge facing `unit`, where it can buy.
func shop_point(unit: Unit) -> Vector3:
	var castle: Unit = side.castle
	var away: Vector3 = unit.global_position - castle.global_position
	away.y = 0.0
	if away.length() < 0.01:
		away = Vector3(-side.forward, 0.0, 0.0)
	return castle.global_position + away.normalized() * (castle.data.body_radius + unit.data.body_radius + 1.0)


## RMB with heroes selected: the squad attacks the enemy under the mouse, or walks there; RMB on the
## own castle sends them to it and makes the active hero the buyer.
func _order_squad(screen_position: Vector2) -> void:
	var unit: Unit = _unit_at(screen_position)
	var point: Variant = _ground_point(screen_position)
	if unit != null and unit.team != side.team and unit.is_invulnerable():
		notice.emit("Цель неуязвима")
		return
	if squad_builder and side.builder != null:
		var brain: LaneBuilder = side.builder.get_node_or_null("LaneBuilder") as LaneBuilder
		if brain != null and unit != null and unit == side.castle:
			brain.order_move(shop_point(side.builder))
		elif brain != null and point != null:
			brain.order_move(point)
	if unit != null and unit == side.castle:
		var buyer: Hero = selected as Hero if selected is Hero else null
		if buyer != null:
			side.set_shop_buyer(buyer)
		for hero: Hero in _live_squad():
			_take_control(hero)
			hero.order_move(shop_point(hero))
		return
	for hero: Hero in _live_squad():
		_take_control(hero)
		if unit != null and hero.is_hostile_to(unit) and hero.can_target(unit) and not unit.is_invisible():
			hero.order_attack(unit)
		elif point != null:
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


## The red arrow over the castle's buyer, shown while the castle or the buyer is selected.
var _shop_arrow: MeshInstance3D
var _arrow_time: float = 0.0
const ARROW_HEIGHT: float = 3.2


func _update_shop_arrow(delta: float) -> void:
	if _shop_arrow == null:
		_shop_arrow = MeshInstance3D.new()
		_shop_arrow.name = "ShopArrow"
		var cone := CylinderMesh.new()
		cone.top_radius = 0.45
		cone.bottom_radius = 0.0
		cone.height = 0.9
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.12, 0.1)
		material.no_depth_test = true
		cone.material = material
		_shop_arrow.mesh = cone
		_shop_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shop_arrow.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_shop_arrow)
	var buyer: Unit = side.get_shop_buyer() if side != null else null
	var show: bool = buyer != null and selected != null and is_instance_valid(selected) \
		and (selected == side.castle or selected == buyer)
	_shop_arrow.visible = show
	if show:
		_arrow_time += delta
		_shop_arrow.global_position = buyer.get_global_transform_interpolated().origin \
			+ Vector3(0.0, ARROW_HEIGHT + sin(_arrow_time * 5.0) * 0.2, 0.0)


func _process(_delta: float) -> void:
	_update_shop_arrow(_delta)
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
	var brain: LaneBuilder = side.builder.get_node_or_null("LaneBuilder") as LaneBuilder if side.builder != null else null
	if brain != null:
		brain.resume_work()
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
