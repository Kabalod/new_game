class_name PlayerController
extends Node
## Turns player input into orders for the hero (WC3-style controls).

## Physics layer 1 = "ground" (see Project Settings → Layer Names → 3D Physics).
const GROUND_LAYER_MASK: int = 1
const RAY_LENGTH: float = 1000.0

@export var camera: Camera3D
@export var hero: Unit
## Scene spawned at the clicked point.
@export var click_marker_scene: PackedScene
## Where click markers are added.
@export var effects_root: Node3D


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("command"):
		# Take the position from the click itself: in the browser the viewport's
		# mouse position may not be updated yet when the click arrives.
		var screen_position: Vector2 = get_viewport().get_mouse_position()
		if event is InputEventMouse:
			screen_position = (event as InputEventMouse).position
		_issue_command(screen_position)
		get_viewport().set_input_as_handled()


func _issue_command(screen_position: Vector2) -> void:
	var hit: Dictionary = _raycast_ground(screen_position)
	if hit.is_empty():
		return
	var point: Vector3 = hit["position"]
	hero.order_move(point)
	_spawn_click_marker(point)


func _raycast_ground(screen_position: Vector2) -> Dictionary:
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to, GROUND_LAYER_MASK)
	return camera.get_world_3d().direct_space_state.intersect_ray(query)


func _spawn_click_marker(point: Vector3) -> void:
	if click_marker_scene == null or effects_root == null:
		return
	var marker: Node3D = click_marker_scene.instantiate()
	effects_root.add_child(marker)
	marker.global_position = point + Vector3(0.0, 0.05, 0.0)
