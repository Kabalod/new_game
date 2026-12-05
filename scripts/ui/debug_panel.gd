class_name DebugPanel
extends Label
## Debug text in the corner: FPS and the hero's state. F3 ("toggle_debug") shows and hides it,
## together with the order labels over units (group OrderLabel.GROUP).

@export var hero: Unit

## Whether order labels over units are shown (new units read it when they appear).
static var labels_visible: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_level_up"):
		# Cheat for testing: enough experience for the next level.
		var as_hero: Hero = hero as Hero
		if as_hero != null and not as_hero.is_max_level():
			as_hero.gain_experience(as_hero.get_experience_needed() - as_hero.experience)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_debug"):
		visible = not visible
		labels_visible = visible
		get_tree().set_group(OrderLabel.GROUP, "visible", visible)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines: PackedStringArray = []
	lines.append("FPS: %d" % Engine.get_frames_per_second())
	if hero != null and is_instance_valid(hero):
		lines.append("Order: %s" % Unit.Order.keys()[hero.current_order])
		lines.append("HP: %d / %d" % [roundi(hero.health), roundi(hero.get_max_health())])
		var target: Unit = hero.get_attack_target()
		if target != null and is_instance_valid(target):
			lines.append("Target: %s (HP %d)" % [target.name, roundi(target.health)])
		else:
			lines.append("Target: -")
		lines.append("Attack phase: %s" % Unit.AttackPhase.keys()[hero.attack_phase])
	lines.append("F3: hide    F4: +1 level")
	text = "\n".join(lines)
