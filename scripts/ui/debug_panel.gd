class_name DebugPanel
extends Label
## Debug text in the corner: FPS and the hero's state. F3 ("toggle_debug") shows and hides it,
## together with the order labels over units (group OrderLabel.GROUP).

@export var hero: Unit


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		visible = not visible
		get_tree().set_group(OrderLabel.GROUP, "visible", visible)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines: PackedStringArray = []
	lines.append("FPS: %d" % Engine.get_frames_per_second())
	if hero != null and is_instance_valid(hero):
		lines.append("Order: %s" % Unit.Order.keys()[hero.current_order])
		lines.append("HP: %d / %d" % [roundi(hero.health), roundi(hero.data.max_health)])
		var target: Unit = hero.get_attack_target()
		if target != null and is_instance_valid(target):
			lines.append("Target: %s (HP %d)" % [target.name, roundi(target.health)])
		else:
			lines.append("Target: -")
		lines.append("Attack phase: %s" % Unit.AttackPhase.keys()[hero.attack_phase])
	lines.append("F3: hide")
	text = "\n".join(lines)
