class_name PlayerController
extends Node
## Turns player input into orders for the hero (WC3-style controls):
## RMB on the ground walks, RMB on an enemy attacks, S stops, H holds position.
## Enemies under the mouse are highlighted and the cursor changes.

## Physics layer 1 = "ground", layer 3 = "units" (Project Settings → Layer Names → 3D Physics).
const GROUND_LAYER_MASK: int = 1
const UNITS_LAYER_MASK: int = 4
const RAY_LENGTH: float = 1000.0
const ATTACK_CURSOR: Input.CursorShape = Input.CURSOR_CROSS

@export var camera: Camera3D
@export var hero: Unit
## Scene spawned at the clicked point.
@export var click_marker_scene: PackedScene
## Where click markers are added.
@export var effects_root: Node3D

var _hovered: Unit = null


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(_delta: float) -> void:
	_update_hover(get_viewport().get_mouse_position())


func _unhandled_input(event: InputEvent) -> void:
	if not _hero_can_act():
		return
	if event.is_action_pressed("command"):
		# Take the position from the click itself, not from the last mouse motion.
		var screen_position: Vector2 = get_viewport().get_mouse_position()
		if event is InputEventMouse:
			screen_position = (event as InputEventMouse).position
		_issue_command(screen_position)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("stop"):
		hero.order_stop()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hold"):
		hero.order_hold()
		get_viewport().set_input_as_handled()


func _hero_can_act() -> bool:
	return hero != null and is_instance_valid(hero) and not hero.is_dead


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


## Living hostile unit under the given screen point, or null.
func _enemy_at(screen_position: Vector2) -> Unit:
	if not _hero_can_act():
		return null
	var hit: Dictionary = _raycast(screen_position, UNITS_LAYER_MASK)
	if hit.is_empty():
		return null
	var unit: Unit = hit["collider"] as Unit
	if unit == null or unit.is_dead or not hero.is_hostile_to(unit):
		return null
	return unit


func _update_hover(screen_position: Vector2) -> void:
	var enemy: Unit = _enemy_at(screen_position)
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
