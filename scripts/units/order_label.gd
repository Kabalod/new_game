class_name OrderLabel
extends Label3D
## Debug text over a unit: its current order and attack phase.
## Put it as a direct child of a Unit. F3 shows and hides all of them (see DebugPanel).

const GROUP: StringName = &"debug_labels"

var _unit: Unit


func _ready() -> void:
	add_to_group(GROUP)
	visible = DebugPanel.labels_visible
	set_process(visible)
	visibility_changed.connect(func() -> void: set_process(visible))
	_unit = get_parent() as Unit
	assert(_unit != null, "OrderLabel must be a direct child of a Unit")
	_unit.died.connect(func() -> void: text = "DEAD")
	_refresh()


func _process(_delta: float) -> void:
	if visible and not _unit.is_dead:
		_refresh()


func _refresh() -> void:
	var text_value: String = Unit.Order.keys()[_unit.current_order]
	if _unit.get_queued_order_count() > 0:
		text_value += " +%d" % _unit.get_queued_order_count()
	if _unit.is_waiting:
		text_value += " · WAIT"
	if _unit.attack_phase != Unit.AttackPhase.NONE:
		text_value += " · " + Unit.AttackPhase.keys()[_unit.attack_phase]
	text = text_value
