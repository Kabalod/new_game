class_name ItemChest
extends Node3D
## A chest on the ground holding one item (LaneItemData) the builder dropped. The player clicks it
## to send the builder to pick it up. Any side's builder can pick it up.

const GROUP: StringName = &"lane_chests"
## Clicks this close to the chest (on the ground) count as clicks on it, meters.
const CLICK_RADIUS: float = 1.2

var item: LaneItemData


func _ready() -> void:
	add_to_group(GROUP)
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.8, 0.5, 0.55)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.5, 0.32, 0.15)
	mesh.material = wood
	box.mesh = mesh
	box.position.y = 0.25
	add_child(box)
	var lid := MeshInstance3D.new()
	var lid_mesh := BoxMesh.new()
	lid_mesh.size = Vector3(0.86, 0.14, 0.6)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = item.color if item != null else Color(0.8, 0.7, 0.3)
	lid_mesh.material = paint
	lid.mesh = lid_mesh
	lid.position.y = 0.55
	add_child(lid)


## The chest nearest to `point` within CLICK_RADIUS, or null.
static func find_near(tree: SceneTree, point: Vector3) -> ItemChest:
	var best: ItemChest = null
	var best_distance: float = CLICK_RADIUS
	for node: Node in tree.get_nodes_in_group(GROUP):
		var chest: ItemChest = node as ItemChest
		var distance: float = UnitMover.flat_distance(chest.global_position, point)
		if distance <= best_distance:
			best = chest
			best_distance = distance
	return best
