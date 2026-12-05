extends Node3D
## Green ring at the point of a move command. Shrinks and disappears.

@export var lifetime: float = 0.6


func _ready() -> void:
	var tween: Tween = create_tween()
	tween.tween_property(self, "scale", Vector3(0.2, 1.0, 0.2), lifetime)
	tween.tween_callback(queue_free)
