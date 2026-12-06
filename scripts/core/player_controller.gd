class_name PlayerController
extends Node
## Turns player input into selection and orders (WC3-style controls).
## Selection: LMB on a unit or a shop selects it, LMB on empty ground selects nothing,
## dragging with LMB selects the hero if the frame covers it, F1 selects the hero.
## Orders go to the hero only while the hero is selected:
## RMB on the ground walks, RMB on an enemy attacks, S stops, H holds, Q/W/E/R cast,
## 1–6 use items. A, then LMB: attack-move (on an enemy: attack). RMB or Esc cancels A.
## Holding Shift puts the order in the queue instead of replacing the current one.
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
## The mouse must move this many pixels with LMB held to start an area selection.
const DRAG_THRESHOLD: float = 6.0
## Height on the hero's body that must be inside the selection frame, meters.
const BOX_AIM_HEIGHT: float = 1.0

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
## A was pressed: the next LMB gives an attack-move order.
var _targeting: bool = false
## LMB went down on the world (not on the interface) and is still held.
var _pressing: bool = false
var _dragging: bool = false
var _press_position: Vector2 = Vector2.ZERO
var _box: SelectionBox


func _ready() -> void:
	_box = SelectionBox.new()
	add_child(_box)
	# Start with the hero selected (after the HUD has connected to our signal).
	select.call_deferred(hero)


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(_delta: float) -> void:
	_update_hover(get_viewport().get_mouse_position())


## Runs before the interface: finishes an area selection even when LMB is released over
## a panel, and lets Esc cancel A before Esc opens the menu.
func _input(event: InputEvent) -> void:
	if _targeting and event.is_action_pressed("cancel"):
		_set_targeting(false)
		get_viewport().set_input_as_handled()
		return
	if not _pressing:
		return
	if event is InputEventMouseMotion:
		var position: Vector2 = (event as InputEventMouseMotion).position
		if not _dragging and position.distance_to(_press_position) > DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			_box.show_box(_drag_rect(position))
	elif event.is_action_released("select"):
		_finish_selection(_event_position(event))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("select"):
		if _targeting:
			_issue_attack_move(_event_position(event), _is_queued(event))
			_set_targeting(false)
		else:
			_pressing = true
			_dragging = false
			_press_position = _event_position(event)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("select_hero"):
		select(hero)
		get_viewport().set_input_as_handled()
		return
	if not _hero_selected_and_alive():
		return
	if event.is_action_pressed("command"):
		if _targeting:
			_set_targeting(false)  # RMB cancels A, like in WC3
		else:
			_issue_command(_event_position(event), _is_queued(event))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("attack_move"):
		_set_targeting(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("stop"):
		_set_targeting(false)
		hero.order_stop()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hold"):
		_set_targeting(false)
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
	_set_targeting(false)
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


## True while A waits for a click (the HUD can show a hint).
func is_targeting() -> bool:
	return _targeting


func _set_targeting(value: bool) -> void:
	_targeting = value
	_update_cursor()


## LMB released: a click selects what is under the mouse (empty ground = nothing),
## a drag selects the hero if the frame covers it.
func _finish_selection(screen_position: Vector2) -> void:
	_pressing = false
	_box.hide_box()
	if not _dragging:
		select(_selectable_at(screen_position))
		return
	_dragging = false
	var rect: Rect2 = _drag_rect(screen_position)
	var hero_in_box: bool = false
	if hero != null and is_instance_valid(hero) and not hero.is_dead:
		var aim: Vector3 = hero.global_position + Vector3(0.0, BOX_AIM_HEIGHT, 0.0)
		hero_in_box = not camera.is_position_behind(aim) and rect.has_point(camera.unproject_position(aim))
	select(hero if hero_in_box else null)


func _drag_rect(screen_position: Vector2) -> Rect2:
	return Rect2(_press_position, Vector2.ZERO).expand(screen_position)


## Shift held: the order goes to the queue.
func _is_queued(event: InputEvent) -> bool:
	return event is InputEventWithModifiers and (event as InputEventWithModifiers).shift_pressed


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


func _issue_command(screen_position: Vector2, queued: bool) -> void:
	var enemy: Unit = _enemy_at(screen_position)
	if enemy != null:
		hero.order_attack(enemy, queued)
		return
	var hit: Dictionary = _raycast(screen_position, GROUND_LAYER_MASK)
	if hit.is_empty():
		return
	var point: Vector3 = hit["position"]
	hero.order_move(point, queued)
	_spawn_click_marker(point)


## A + LMB: on an enemy attacks it, on the ground walks there fighting everyone on the way.
func _issue_attack_move(screen_position: Vector2, queued: bool) -> void:
	if not _hero_selected_and_alive():
		return
	var enemy: Unit = _enemy_at(screen_position)
	if enemy != null:
		hero.order_attack(enemy, queued)
		return
	var hit: Dictionary = _raycast(screen_position, GROUND_LAYER_MASK)
	if hit.is_empty():
		return
	var point: Vector3 = hit["position"]
	hero.order_attack_move(point, queued)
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
	_update_cursor()


func _update_cursor() -> void:
	var attack_cursor: bool = _targeting or (_hovered != null and is_instance_valid(_hovered))
	Input.set_default_cursor_shape(ATTACK_CURSOR if attack_cursor else Input.CURSOR_ARROW)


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
