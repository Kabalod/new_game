class_name LaneMinimap
extends Control
## Minimap of the "Битва баз" mode (bottom left of LaneHud): ground, forest, both bases, buildings
## as squares and troops as dots in their side's color, heroes bigger, the camera's view as a
## frame. LMB (click or drag) points the camera there.

signal point_clicked(point: Vector3)

## The map in world meters (X and Z).
const MAP: Rect2 = Rect2(-120.0, -30.0, 240.0, 60.0)
const REDRAW_TIME: float = 0.15
const GROUND: Color = Color(0.32, 0.45, 0.25)
const FOREST: Color = Color(0.12, 0.25, 0.13)
const VIEW: Color = Color(1.0, 1.0, 1.0, 0.85)
## The camera sees about this many meters across per meter of zoom (wide, deep).
const VIEW_PER_ZOOM: Vector2 = Vector2(1.9, 1.1)

var _forest: Array[Rect2] = []
var _sides: Array[LaneSide] = []
var _camera: CameraRig
var _redraw_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func setup(forest: Array[Rect2], sides: Array[LaneSide], camera: CameraRig) -> void:
	_forest = forest
	_sides = sides
	_camera = camera
	queue_redraw()


func _process(delta: float) -> void:
	_redraw_left -= delta
	if _redraw_left <= 0.0:
		_redraw_left = REDRAW_TIME
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	var drag: InputEventMouseMotion = event as InputEventMouseMotion
	var at: Vector2 = Vector2.INF
	if press != null and press.pressed and press.button_index == MOUSE_BUTTON_LEFT:
		at = press.position
	elif drag != null and (drag.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		at = drag.position
	if at == Vector2.INF:
		return
	var world: Vector2 = MAP.position + at / size * MAP.size
	point_clicked.emit(Vector3(world.x, 0.0, world.y))
	accept_event()


func _to_screen(x: float, z: float) -> Vector2:
	return (Vector2(x, z) - MAP.position) / MAP.size * size


func _rect_to_screen(rect: Rect2) -> Rect2:
	return Rect2(_to_screen(rect.position.x, rect.position.y), rect.size / MAP.size * size)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GROUND)
	for block: Rect2 in _forest:
		draw_rect(_rect_to_screen(block), FOREST)
	for side: LaneSide in _sides:
		if side == null:
			continue
		var tint: Color = side.color
		for building: LaneBuilding in side.buildings:
			if building.is_dead and not building.shows_health_when_dead():
				continue
			var at: Vector2 = _to_screen(building.global_position.x, building.global_position.z)
			var half: float = maxf(2.0, building.data.body_radius / MAP.size.x * size.x)
			var color: Color = tint.darkened(0.5) if building.is_dead or not building.is_ready() else tint
			draw_rect(Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), color)
		if side.castle != null:
			var castle_at: Vector2 = _to_screen(side.castle.global_position.x, side.castle.global_position.z)
			draw_rect(Rect2(castle_at - Vector2(4, 4), Vector2(8, 8)), tint.lightened(0.3))
	for node: Node in get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null or unit.is_dead or unit is LaneBuilding:
			continue
		var color: Color = _color_of(unit.team)
		var at: Vector2 = _to_screen(unit.global_position.x, unit.global_position.z)
		if unit is Hero:
			draw_circle(at, 3.0, Color.WHITE)
			draw_circle(at, 2.2, color)
		else:
			draw_rect(Rect2(at - Vector2.ONE, Vector2(2, 2)), color.lightened(0.2))
	for side: LaneSide in _sides:
		if side != null and side.builder != null and is_instance_valid(side.builder):
			var at: Vector2 = _to_screen(side.builder.global_position.x, side.builder.global_position.z)
			draw_circle(at, 2.0, side.color.lightened(0.6))
	if _camera != null:
		var view: Vector2 = VIEW_PER_ZOOM * _camera.get_zoom()
		var center: Vector3 = _camera.global_position
		var corner: Vector2 = _to_screen(center.x - view.x * 0.5, center.z - view.y * 0.5)
		draw_rect(Rect2(corner, view / MAP.size * size), VIEW, false, 1.0)


func _color_of(team: int) -> Color:
	for side: LaneSide in _sides:
		if side != null and side.team == team:
			return side.color
	return Color.GRAY
