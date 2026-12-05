class_name OrderLabel
extends Label3D
## Debug text over a unit: its current order and attack phase.
## Put it as a direct child of a Unit. F3 shows and hides all of them (see DebugPanel).

const GROUP: StringName = &"debug_labels"

var _unit: Unit


func _ready() -> void:
	add_to_group(GROUP)
	visible = DebugPanel.labels_visible
	_unit = get_parent() as Unit
	assert(_unit != null, "OrderLabel must be a direct child of a Unit")
	_unit.order_changed.connect(func(_order: Unit.Order) -> void: _refresh())
	_unit.attack_phase_changed.connect(func(_phase: Unit.AttackPhase) -> void: _refresh())
	_unit.died.connect(func() -> void: text = "DEAD")
	_refresh()


func _refresh() -> void:
	var text_value: String = Unit.Order.keys()[_unit.current_order]
	if _unit.attack_phase != Unit.AttackPhase.NONE:
		text_value += " · " + Unit.AttackPhase.keys()[_unit.attack_phase]
	text = text_value
