extends Node
## Temporary: Esc returns to the main menu (until a pause menu exists).


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		get_tree().paused = false
		get_tree().change_scene_to_file(ScenePaths.MAIN_MENU)
