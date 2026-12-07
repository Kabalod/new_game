class_name UnitLook
extends RefCounted
## How a unit looks. Owned by Unit (not a node).
## Covers the body size (buffs × attack windup), see-through when invisible,
## the white flash on a hit, the mouse-over highlight and the death shrink.

const DEATH_SHRINK_TIME: float = 0.4
const FLASH_TIME: float = 0.1

## Extra size from the attack windup (1 = none).
var windup_scale: float = 1.0

var _unit: Unit
## Everything the unit looks like; scaled for windup, buffs and death.
var _visual: Node3D
var _body: MeshInstance3D
## Parts of a model (when there is no single "Body").
var _parts: Array[MeshInstance3D] = []
var _highlighted: bool = false
## Shown when there is no highlight or flash (the red of an enemy hero), may be null.
var _tint: Material = null
var _flash_left: float = 0.0

static var _highlight_material: StandardMaterial3D = _make_overlay(Color(1.0, 1.0, 1.0, 0.25))
static var _flash_material: StandardMaterial3D = _make_overlay(Color(1.0, 1.0, 1.0, 0.6))


func _init(unit: Unit) -> void:
	_unit = unit
	_visual = unit.get_node_or_null("Visual") as Node3D
	_body = unit.get_node_or_null("Visual/Body") as MeshInstance3D
	if _body == null and _visual != null:
		# A model: every part of it lights up (selection) and flashes (hits).
		for node: Node in _visual.find_children("*", "MeshInstance3D", true, false):
			if node.name != "TeamRing":
				_parts.append(node as MeshInstance3D)


## Applies size and see-through from the unit's buffs and the windup.
func refresh() -> void:
	if _visual == null:
		return
	# A model shows the windup with its attack animation instead of swelling.
	_visual.scale = Vector3.ONE * _unit.get_visual_scale() * (windup_scale if _unit.model == null else 1.0)
	var alpha_cut: float = 0.6 if _unit.is_invisible() else 0.0
	for child: Node in _visual.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).transparency = alpha_cut


func set_windup_scale(value: float) -> void:
	windup_scale = value
	refresh()


## A lasting overlay on the model (enemy heroes: red gradient); null = none.
func set_tint(material: Material) -> void:
	_tint = material
	_update_overlay()


func set_highlighted(value: bool) -> void:
	_highlighted = value
	_update_overlay()


## Short white flash (when hit).
func flash() -> void:
	_flash_left = FLASH_TIME
	_update_overlay()


func update(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_update_overlay()


## Clears effects and flattens the body; frees the unit afterwards if `then_free`.
func play_death(then_free: bool) -> void:
	_flash_left = 0.0
	_highlighted = false
	_tint = null
	_update_overlay()
	windup_scale = 1.0
	refresh()
	var tween: Tween = _unit.create_tween()
	var lie_time: float = _unit.model.play_death() if _unit.model != null else 0.0
	if lie_time > 0.0:
		tween.tween_interval(lie_time + 0.6)
	if _visual != null:
		tween.tween_property(_visual, "scale", _visual.scale * Vector3(1.3, 0.05, 1.3), DEATH_SHRINK_TIME)
	else:
		tween.tween_interval(DEATH_SHRINK_TIME)
	if then_free:
		tween.tween_callback(_unit.queue_free)


func _update_overlay() -> void:
	var overlay: Material = _tint
	if _flash_left > 0.0:
		overlay = _flash_material
	elif _highlighted:
		overlay = _highlight_material
	if _body != null:
		_body.material_overlay = overlay
	for part: MeshInstance3D in _parts:
		if is_instance_valid(part):
			part.material_overlay = overlay


static func _make_overlay(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material
