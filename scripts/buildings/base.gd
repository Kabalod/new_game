class_name PlayerBase
extends Node3D
## The player's base. Enemies walk to `goal_point`; one that enters the GoalArea is removed
## and `enemy_reached` is emitted (the player loses lives). The hero respawns at `hero_spawn`.

signal enemy_reached(enemy: Unit)

@onready var goal_area: Area3D = $GoalArea
@onready var goal_point: Marker3D = $GoalPoint
@onready var hero_spawn: Marker3D = $HeroSpawn


func _ready() -> void:
	goal_area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	var unit: Unit = body as Unit
	if unit == null or unit.is_dead or unit.team != Unit.Team.ENEMY:
		return
	enemy_reached.emit(unit)
	unit.queue_free()
