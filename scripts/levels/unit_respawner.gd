class_name UnitRespawner
extends Node3D
## Brings back dead units: every Unit that is a direct child of this node respawns at its
## starting place `respawn_time` seconds after death (for training dummies).

@export var respawn_time: float = 10.0


func _ready() -> void:
	for child: Node in get_children():
		var unit: Unit = child as Unit
		if unit != null:
			_watch(unit, unit.scene_file_path, unit.transform)


func _watch(unit: Unit, scene_path: String, spawn_transform: Transform3D) -> void:
	unit.died.connect(_on_unit_died.bind(scene_path, spawn_transform))


func _on_unit_died(scene_path: String, spawn_transform: Transform3D) -> void:
	await get_tree().create_timer(respawn_time, false).timeout
	if not is_inside_tree():
		return
	var unit: Unit = (load(scene_path) as PackedScene).instantiate()
	unit.transform = spawn_transform
	add_child(unit, true)
	_watch(unit, scene_path, spawn_transform)
