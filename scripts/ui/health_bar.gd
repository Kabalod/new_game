class_name HealthBar
extends Control
## Health bar over a unit. Always the same size on screen, like in WC3.
## Make it a direct child of a Unit; it follows the unit and listens to `health_changed`.

## Height above the unit's feet, in meters.
@export var height: float = 2.3
@export var fill_color: Color = Color(0.85, 0.2, 0.2)

@onready var _unit: Unit = get_parent() as Unit
@onready var _fill: ColorRect = $Fill


func _ready() -> void:
	assert(_unit != null, "HealthBar must be a direct child of a Unit")
	_fill.color = fill_color
	# Connected before the Unit's own _ready, so the first health_changed is received.
	_unit.health_changed.connect(_on_health_changed)
	_unit.died.connect(_on_unit_died)
	_unit.revived.connect(show)


func _process(_delta: float) -> void:
	if _unit.is_dead and not _unit.shows_health_when_dead():
		visible = false
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	# The drawn (interpolated) place of the unit, so the bar doesn't shake when physics
	# interpolation is on.
	var point: Vector3 = _unit.get_global_transform_interpolated().origin \
		+ Vector3(0.0, height * _unit.get_visual_scale() + _unit.get_flying_offset(), 0.0)
	if camera == null or camera.is_position_behind(point):
		visible = false
		return
	visible = true
	position = (camera.unproject_position(point) - size * 0.5).round()


func _on_health_changed(current: float, maximum: float) -> void:
	_fill.anchor_right = clampf(current / maximum, 0.0, 1.0)
	_fill.offset_right = 0.0


func _on_unit_died() -> void:
	if _unit.free_on_death:
		queue_free()
	else:
		hide()
