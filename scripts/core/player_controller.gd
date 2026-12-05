class_name PlayerController
extends Node
## Turns player input into selection and orders (WC3-style controls):
## LMB selects a unit or a shop, F1 selects the hero.
## Orders go to the hero only while the hero is selected:
## RMB on the ground walks, RMB on an enemy attacks, S stops, H holds, Q/W/E/R cast,
## 1–6 use items.
## Enemies under the mouse are highlighted and the cursor changes.

## Emitted when the selection changes: a Unit, a Shop or null.
signal selection_changed(selected: Node3D)

## Physics layer 1 = "ground", layer 3 = "units" (Project Settings → Layer Names → 3D Physics).
const GROUND_LAYER_MASK: int = 1
const UNITS_LAYER_MASK: int = 4
const RAY_LENGTH: float = 1000.0
const ATTACK_CURSOR: Input.CursorShape = Input.CURSOR_CROSS
const ABILITY_ACTIONS: Array[StringName] = [&"ability_1", &"ability_2", &"ability_3", &"ability_4"]
const ITEM_ACTIONS: Array[StringName] = [&"item_1", &"item_2", &"item_3", &"item_4", &"item_5", &"item_6"]

@export var camera: Camera3D
@export var hero: Hero
## Gold for shop purchases.
@export var game_state: GameState
## Scene spawned at the clicked point.
@export var click_marker_scene: PackedScene
## Ring shown under the selected unit.
@export var selection_ring_scene: PackedScene
## Where click markers are added.
@export var effects_root: Node3D

var selected: Node3D = null

var _hovered: Unit = null
var _selection_ring: SelectionRing = null


func _ready() -> void:
	# Start with the hero selected (after the HUD has connected to our signal).
	select.call_deferred(hero)


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(_delta: float) -> void:
	_update_hover(get_viewport().get_mouse_position())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("select"):
		var target: Node3D = _selectable_at(_event_position(event))
		if target != null:
			select(target)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("select_hero"):
		select(hero)
		get_viewport().set_input_as_handled()
		return
	if not _hero_selected_and_alive():
		return
	if event.is_action_pressed("command"):
		_issue_command(_event_position(event))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("stop"):
		hero.order_stop()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hold"):
		hero.order_hold()
		get_viewport().set_input_as_handled()
	else:
		for i: int in ABILITY_ACTIONS.size():
			if event.is_action_pressed(ABILITY_ACTIONS[i]):
				cast_ability(i)
				get_viewport().set_input_as_handled()
				return
		for i: int in ITEM_ACTIONS.size():
			if event.is_action_pressed(ITEM_ACTIONS[i]):
				use_item(i)
				get_viewport().set_input_as_handled()
				return


## Selects a unit or a shop (or nothing with null) and moves the selection ring to it.
func select(target: Node3D) -> void:
	if target != null and not is_instance_valid(target):
		target = null
	var unit: Unit = target as Unit
	if unit != null and unit.is_dead and unit != hero:
		target = null
	if target == selected:
		return
	var old_unit: Unit = selected as Unit
	if old_unit != null and is_instance_valid(old_unit) and old_unit.died.is_connected(_on_selected_died):
		old_unit.died.disconnect(_on_selected_died)
	if _selection_ring != null and is_instance_valid(_selection_ring):
		_selection_ring.queue_free()
	_selection_ring = null
	selected = target
	if selected != null and selection_ring_scene != null:
		_selection_ring = selection_ring_scene.instantiate()
		selected.add_child(_selection_ring)
		if selected is Unit:
			var selected_unit: Unit = selected as Unit
			_selection_ring.setup(selected_unit.data.body_radius + 0.25, hero != null and hero.is_hostile_to(selected_unit))
		elif selected is Shop:
			_selection_ring.setup((selected as Shop).selection_radius, false)
	if selected is Unit:
		(selected as Unit).died.connect(_on_selected_died)
	selection_changed.emit(selected)


## Casts the hero's ability `index` if the hero is selected (also used by HUD buttons).
func cast_ability(index: int) -> void:
	if _hero_selected_and_alive() and index < hero.get_ability_count():
		hero.cast_ability(index)


## Uses the item in inventory slot `slot` (keys 1–6 and HUD slot buttons).
func use_item(slot: int) -> void:
	if _hero_selected_and_alive():
		hero.use_item(slot)


## Buys the selected shop's item `index` for the hero (HUD shop buttons).
func buy_item(index: int) -> void:
	var shop: Shop = selected as Shop
	if shop == null or index >= shop.items.size():
		return
	var item: ItemData = shop.items[index]
	if shop.get_buy_problem(hero, item, game_state.gold) != "":
		return
	if game_state.spend_gold(item.cost):
		hero.add_item(item)


## Learns the hero's ability `index` (HUD "+" buttons).
func learn_ability(index: int) -> void:
	if selected == hero and hero != null and index < hero.get_ability_count():
		hero.learn_ability(index)


func _hero_selected_and_alive() -> bool:
	return hero != null and is_instance_valid(hero) and selected == hero and not hero.is_dead


func _on_selected_died() -> void:
	if selected != hero:
		select(null)


func _event_position(event: InputEvent) -> Vector2:
	# Take the position from the click itself, not from the last mouse motion.
	if event is InputEventMouse:
		return (event as InputEventMouse).position
	return get_viewport().get_mouse_position()


func _issue_command(screen_position: Vector2) -> void:
	var enemy: Unit = _enemy_at(screen_position)
	if enemy != null:
		hero.order_attack(enemy)
		return
	var hit: Dictionary = _raycast(screen_position, GROUND_LAYER_MASK)
	if hit.is_empty():
		return
	var point: Vector3 = hit["position"]
	hero.order_move(point)
	_spawn_click_marker(point)


## Unit or shop under the given screen point, or null.
func _selectable_at(screen_position: Vector2) -> Node3D:
	var hit: Dictionary = _raycast(screen_position, UNITS_LAYER_MASK)
	if hit.is_empty():
		return null
	if hit["collider"] is Shop:
		return hit["collider"] as Shop
	return _unit_at(screen_position)


## Living unit under the given screen point, or null.
func _unit_at(screen_position: Vector2) -> Unit:
	var hit: Dictionary = _raycast(screen_position, UNITS_LAYER_MASK)
	if hit.is_empty():
		return null
	var unit: Unit = hit["collider"] as Unit
	if unit == null or unit.is_dead:
		return null
	if hero != null and unit.is_invisible() and hero.is_hostile_to(unit):
		return null
	return unit


## Living hostile unit under the given screen point, or null.
func _enemy_at(screen_position: Vector2) -> Unit:
	if hero == null or not is_instance_valid(hero):
		return null
	var unit: Unit = _unit_at(screen_position)
	if unit == null or not hero.is_hostile_to(unit):
		return null
	return unit


func _update_hover(screen_position: Vector2) -> void:
	var enemy: Unit = _enemy_at(screen_position) if _hero_selected_and_alive() else null
	if enemy == _hovered:
		return
	if _hovered != null and is_instance_valid(_hovered):
		_hovered.set_highlighted(false)
	_hovered = enemy
	if _hovered != null:
		_hovered.set_highlighted(true)
	Input.set_default_cursor_shape(ATTACK_CURSOR if _hovered != null else Input.CURSOR_ARROW)


func _raycast(screen_position: Vector2, mask: int) -> Dictionary:
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	return camera.get_world_3d().direct_space_state.intersect_ray(query)


func _spawn_click_marker(point: Vector3) -> void:
	if click_marker_scene == null or effects_root == null:
		return
	var marker: Node3D = click_marker_scene.instantiate()
	effects_root.add_child(marker)
	marker.global_position = point + Vector3(0.0, 0.05, 0.0)
