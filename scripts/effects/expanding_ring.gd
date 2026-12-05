extends Node3D
## Flat ring that grows to `end_radius` and fades out (stomp shock wave).

@export var end_radius: float = 3.0
@export var lifetime: float = 0.35

@onready var _ring: MeshInstance3D = $Ring


func _ready() -> void:
	scale = Vector3(0.2, 1.0, 0.2)
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector3(end_radius, 1.0, end_radius), lifetime) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_ring, "transparency", 1.0, lifetime).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)
