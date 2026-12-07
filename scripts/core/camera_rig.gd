class_name CameraRig
extends Node3D
## WC3-style camera: looks down at an angle, pans with arrows or the screen edge,
## zooms with the mouse wheel. WASD pans too, but only while the hero is not selected
## (with the hero selected those keys are orders: W skill, A attack-move, S stop).
## The rig itself stays on the ground at the point the camera looks at.
## The child Camera3D sits behind and above that point, `zoom` units away.

@export_group("Pan")
## Pan speed in units per second at the default zoom (faster when zoomed out).
@export var pan_speed: float = 18.0
## How close to the window edge (in pixels) the mouse must be to pan.
@export var edge_margin: int = 8
@export var edge_pan_enabled: bool = true

@export_group("View")
## How steeply the camera looks down: 90 = straight down.
@export_range(20.0, 89.0) var pitch_degrees: float = 52.0

@export_group("Zoom")
@export var zoom_min: float = 10.0
@export var zoom_max: float = 30.0
@export var zoom_default: float = 20.0
## How much one wheel notch changes the distance.
@export var zoom_step: float = 2.0
## How fast the zoom catches up with the wheel: bigger = snappier.
@export var zoom_smoothing: float = 10.0

@export_group("Centering")
## What the "camera_center" action (Space) jumps to; usually the hero.
@export var center_target: Node3D
## Its selection decides whether WASD pans the camera.
@export var selection_source: PlayerController

@export_group("Limits")
## Area (X and Z on the ground) the look point cannot leave.
@export var bounds: Rect2 = Rect2(-20.0, -20.0, 40.0, 40.0)

var _zoom: float = 0.0
var _target_zoom: float = 0.0
var _mouse_in_window: bool = true
## True while the center target (the hero) is not selected.
var _wasd_enabled: bool = false

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	_target_zoom = clampf(zoom_default, zoom_min, zoom_max)
	_zoom = _target_zoom
	var window: Window = get_window()
	window.mouse_entered.connect(func() -> void: _mouse_in_window = true)
	window.mouse_exited.connect(func() -> void: _mouse_in_window = false)
	# Without a hero to select (the "Битва баз" mode) WASD always pans.
	_wasd_enabled = selection_source == null
	if selection_source != null:
		selection_source.selection_changed.connect(_on_selection_changed)
		_on_selection_changed(selection_source.selected)
	_clamp_to_bounds()
	_update_camera()


func _on_selection_changed(selected: Node3D) -> void:
	_wasd_enabled = selected == null or selected != center_target


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_center"):
		if center_target != null:
			focus_on(center_target.global_position)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_zoom_in"):
		_target_zoom = clampf(_target_zoom - zoom_step, zoom_min, zoom_max)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_zoom_out"):
		_target_zoom = clampf(_target_zoom + zoom_step, zoom_min, zoom_max)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var direction: Vector2 = Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	if _wasd_enabled:
		direction += Input.get_vector("camera_alt_left", "camera_alt_right", "camera_alt_up", "camera_alt_down")
	direction += _edge_direction()
	if direction != Vector2.ZERO:
		var speed: float = pan_speed * _zoom / zoom_default
		var step: Vector2 = direction.limit_length(1.0) * speed * delta
		position += Vector3(step.x, 0.0, step.y)
		_clamp_to_bounds()
	_zoom = lerpf(_zoom, _target_zoom, minf(1.0, zoom_smoothing * delta))
	_update_camera()


## Current distance of the camera (bigger = sees more), for the minimap's view frame.
func get_zoom() -> float:
	return _zoom


## WASD moves the camera unless a unit that uses those keys is selected (the lane hero).
func set_wasd_enabled(value: bool) -> void:
	_wasd_enabled = value


## Moves the look point to `point` right away (for example, to center on the hero).
func focus_on(point: Vector3) -> void:
	position = Vector3(point.x, position.y, point.z)
	_clamp_to_bounds()


## Direction from the mouse touching a window edge; zero if the mouse is outside the window.
func _edge_direction() -> Vector2:
	if not edge_pan_enabled or not _mouse_in_window or not get_window().has_focus():
		return Vector2.ZERO
	var viewport: Viewport = get_viewport()
	var size: Vector2 = viewport.get_visible_rect().size
	var mouse: Vector2 = viewport.get_mouse_position()
	if not Rect2(Vector2.ZERO, size).has_point(mouse):
		return Vector2.ZERO
	var result := Vector2.ZERO
	if mouse.x <= edge_margin:
		result.x = -1.0
	elif mouse.x >= size.x - 1.0 - edge_margin:
		result.x = 1.0
	if mouse.y <= edge_margin:
		result.y = -1.0
	elif mouse.y >= size.y - 1.0 - edge_margin:
		result.y = 1.0
	return result


func _clamp_to_bounds() -> void:
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)


func _update_camera() -> void:
	var pitch: float = deg_to_rad(pitch_degrees)
	_camera.position = Vector3(0.0, sin(pitch) * _zoom, cos(pitch) * _zoom)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
