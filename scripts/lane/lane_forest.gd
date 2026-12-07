class_name LaneForest
extends Node3D
## Forest of the "Битва баз" map. Fills the given rectangles with trees (simple shapes) and makes
## them impassable: a wall body for collisions and an obstacle that cuts the walkable ground.
## Must be a child of the NavigationRegion3D, and it is built in `_ready`, before the first bake.
## The space between the forest blocks is the road.

## Trees grow in these rectangles (X and Z on the ground).
## Near each base the forest steps back from the road (x 30..44, |z| 7..10): the tower lines.
@export var blocks: Array[Rect2] = [
	Rect2(-30.0, 7.0, 60.0, 23.0),
	Rect2(-30.0, -30.0, 60.0, 23.0),
	Rect2(-44.0, 10.0, 14.0, 20.0),
	Rect2(-44.0, -30.0, 14.0, 20.0),
	Rect2(30.0, 10.0, 14.0, 20.0),
	Rect2(30.0, -30.0, 14.0, 20.0),
	Rect2(-120.0, 23.0, 76.0, 7.0),
	Rect2(-120.0, -30.0, 76.0, 7.0),
	Rect2(44.0, 23.0, 76.0, 7.0),
	Rect2(44.0, -30.0, 76.0, 7.0),
]
## Meters between neighboring trees (before the random shift).
@export_range(1.0, 10.0, 0.1) var tree_spacing: float = 2.4
## Same seed — same forest every match.
@export var random_seed: int = 7
@export var trunk_color: Color = Color(0.36, 0.25, 0.16)
@export var crown_color: Color = Color(0.17, 0.36, 0.18)

## Physics layer 2 (value 2): obstacles. Units collide with it, nothing else is needed.
const OBSTACLE_LAYER: int = 2
## The wall and the obstacle are this tall; the obstacle starts below the ground to cut it out.
const WALL_HEIGHT: float = 4.0
const OBSTACLE_DEPTH: float = 0.5
## Random shift of a tree from its grid spot, as a part of the spacing.
const JITTER: float = 0.35
const TRUNK_HEIGHT: float = 1.2
const TRUNK_RADIUS: float = 0.22
const CROWN_HEIGHT: float = 3.0
const CROWN_RADIUS: float = 1.25


func _ready() -> void:
	var points: Array[Vector3] = _tree_points()
	_add_trees(points)
	for block: Rect2 in blocks:
		_add_block(block)


## True if the ground point lies in the forest.
func has_point(point: Vector3) -> bool:
	for block: Rect2 in blocks:
		if block.has_point(Vector2(point.x, point.z)):
			return true
	return false


func _tree_points() -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var points: Array[Vector3] = []
	for block: Rect2 in blocks:
		var columns: int = maxi(1, floori(block.size.x / tree_spacing))
		var rows: int = maxi(1, floori(block.size.y / tree_spacing))
		var step := Vector2(block.size.x / columns, block.size.y / rows)
		for column: int in columns:
			for row: int in rows:
				var jitter := Vector2(rng.randf_range(-JITTER, JITTER), rng.randf_range(-JITTER, JITTER))
				var flat: Vector2 = block.position + (Vector2(column, row) + Vector2(0.5, 0.5) + jitter) * step
				points.append(Vector3(flat.x, 0.0, flat.y))
	return points


## All trees are drawn by two MultiMeshes (trunks and crowns): hundreds of trees cost two draws.
func _add_trees(points: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1
	var trunk := CylinderMesh.new()
	trunk.top_radius = TRUNK_RADIUS
	trunk.bottom_radius = TRUNK_RADIUS
	trunk.height = TRUNK_HEIGHT
	trunk.material = _material(trunk_color)
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = CROWN_RADIUS
	crown.height = CROWN_HEIGHT
	crown.material = _material(crown_color)
	var trunks: MultiMesh = _multimesh(trunk, points.size())
	var crowns: MultiMesh = _multimesh(crown, points.size())
	for i: int in points.size():
		var size: float = rng.randf_range(0.8, 1.25)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3.ONE * size)
		trunks.set_instance_transform(i, Transform3D(basis, points[i] + Vector3(0.0, TRUNK_HEIGHT * 0.5 * size, 0.0)))
		crowns.set_instance_transform(i, Transform3D(basis,
			points[i] + Vector3(0.0, (TRUNK_HEIGHT + CROWN_HEIGHT * 0.5) * size, 0.0)))
	for mesh: MultiMesh in [trunks, crowns]:
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = mesh
		add_child(instance)


func _multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = count
	return multimesh


## One block: a wall that stops bodies and an obstacle that cuts the walkable ground.
func _add_block(block: Rect2) -> void:
	var center := Vector3(block.get_center().x, 0.0, block.get_center().y)
	var body := StaticBody3D.new()
	body.collision_layer = OBSTACLE_LAYER
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(block.size.x, WALL_HEIGHT, block.size.y)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = center + Vector3(0.0, WALL_HEIGHT * 0.5, 0.0)
	add_child(body)

	var obstacle := NavigationObstacle3D.new()
	obstacle.affect_navigation_mesh = true
	obstacle.avoidance_enabled = false
	var half := Vector3(block.size.x * 0.5, 0.0, block.size.y * 0.5)
	obstacle.vertices = PackedVector3Array([
		Vector3(-half.x, 0.0, -half.z), Vector3(half.x, 0.0, -half.z),
		Vector3(half.x, 0.0, half.z), Vector3(-half.x, 0.0, half.z),
	])
	obstacle.height = WALL_HEIGHT + OBSTACLE_DEPTH
	obstacle.position = center + Vector3(0.0, -OBSTACLE_DEPTH, 0.0)
	add_child(obstacle)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
