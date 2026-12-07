class_name HealthBar
extends Control
## Health bar over a unit. Always the same size on screen, like in WC3.
## Make it a direct child of a Unit; it follows the unit and listens to `health_changed`.

## Height above the unit's feet, in meters.
@export var height: float = 2.3
@export var fill_color: Color = Color(0.85, 0.2, 0.2)

@onready var _unit: Unit = get_parent() as Unit
@onready var _fill: ColorRect = $Fill

## "Битва баз": bars over troops show only while Alt (show_health_bars) is held; heroes and
## buildings always show theirs.
## Set by LaneMatch while the match is open.
static var only_on_alt: bool = false

const MANA_HEIGHT: float = 3.0
const MANA_COLOR: Color = Color(0.3, 0.55, 1.0)

## Thin blue strip under the bar, for units with mana (UnitMana); made when the mana appears.
var _mana_fill: ColorRect
var _mana_watched: bool = false
## Yellow strip above the bar while the unit is busy with work (Unit.get_progress).
var _progress_back: ColorRect
var _progress_fill: ColorRect

const PROGRESS_HEIGHT: float = 3.0
const PROGRESS_COLOR: Color = Color(1.0, 0.8, 0.25)


func _ready() -> void:
	assert(_unit != null, "HealthBar must be a direct child of a Unit")
	_fill.color = fill_color
	# Connected before the Unit's own _ready, so the first health_changed is received.
	_unit.health_changed.connect(_on_health_changed)
	_unit.died.connect(_on_unit_died)
	_unit.revived.connect(show)
	_update_frame()


func _process(_delta: float) -> void:
	if _unit.is_dead and not _unit.shows_health_when_dead():
		visible = false
		return
	if only_on_alt and not _unit is LaneBuilding and not _unit is Hero \
			and not Input.is_action_pressed("show_health_bars"):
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
	if not _mana_watched:
		_watch_mana()
		if _mana_watched:
			_update_frame()
	_update_progress()


func _update_progress() -> void:
	var progress: float = _unit.get_progress()
	if progress < 0.0:
		if _progress_back != null:
			_progress_back.visible = false
		return
	if _progress_back == null:
		_progress_back = ColorRect.new()
		_progress_back.color = Color(0.05, 0.05, 0.05, 0.85)
		_progress_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_progress_back.position = Vector2(0.0, -PROGRESS_HEIGHT - 1.0)
		_progress_back.size = Vector2(size.x, PROGRESS_HEIGHT)
		add_child(_progress_back)
		_progress_fill = ColorRect.new()
		_progress_fill.color = PROGRESS_COLOR
		_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_progress_fill.position = Vector2(1.0, 0.0)
		_progress_back.add_child(_progress_fill)
	_progress_back.visible = true
	_progress_fill.size = Vector2((size.x - 2.0) * clampf(progress, 0.0, 1.0), PROGRESS_HEIGHT - 1.0)


func _watch_mana() -> void:
	var pool: UnitMana = UnitMana.of(_unit)
	var hero: Hero = _unit as Hero
	if pool == null and hero == null:
		return
	_mana_watched = true
	var back := ColorRect.new()
	back.color = Color(0.05, 0.05, 0.05, 0.85)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.position = Vector2(0.0, size.y)
	back.size = Vector2(size.x, MANA_HEIGHT)
	add_child(back)
	_mana_fill = ColorRect.new()
	_mana_fill.color = MANA_COLOR
	_mana_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mana_fill.position = Vector2(1.0, size.y)
	add_child(_mana_fill)
	if pool != null:
		pool.changed.connect(_on_mana_changed)
		_on_mana_changed(pool.mana, pool.max_mana)
	else:
		hero.mana_changed.connect(_on_mana_changed)
		_on_mana_changed(hero.mana, hero.get_max_mana())


## A frame around the bar (and the mana strip): red for enemy heroes. Transparent = none.
func set_frame_color(color: Color) -> void:
	_frame_color = color
	if not is_node_ready():
		return
	_update_frame()


var _frame_color: Color = Color(0, 0, 0, 0)
var _frame: Panel
const FRAME_WIDTH: int = 2


func _update_frame() -> void:
	if _frame_color.a <= 0.0:
		if _frame != null:
			_frame.visible = false
		return
	if _frame == null:
		_frame = Panel.new()
		_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_frame)
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = _frame_color
	style.set_border_width_all(FRAME_WIDTH)
	_frame.add_theme_stylebox_override("panel", style)
	var bottom: float = size.y + (MANA_HEIGHT if _mana_watched else 0.0)
	_frame.position = Vector2(-FRAME_WIDTH, -FRAME_WIDTH)
	_frame.size = Vector2(size.x + FRAME_WIDTH * 2, bottom + FRAME_WIDTH * 2)
	_frame.visible = true


func _on_mana_changed(current: float, maximum: float) -> void:
	var share: float = clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	_mana_fill.size = Vector2((size.x - 2.0) * share, MANA_HEIGHT - 1.0)


func _on_health_changed(current: float, maximum: float) -> void:
	_fill.anchor_right = clampf(current / maximum, 0.0, 1.0)
	_fill.offset_right = 0.0


func _on_unit_died() -> void:
	if _unit.free_on_death:
		queue_free()
	else:
		hide()
