class_name UnitGrid
extends RefCounted
## Spatial grid of all units, so "who is near this point" checks only nearby cells instead of
## every unit on the map. Rebuilt lazily, at most once per physics frame (positions can lag one
## frame behind, which is far below any range used in the game).

## Cell size, meters. About the usual search distance.
const CELL: float = 4.0

static var _built_frame: int = -1
static var _built_tree: SceneTree = null
static var _cells: Dictionary = {}
## Same, keyed by the spot a melee unit claimed next to its target (see Unit.get_claimed_slot).
static var _claim_cells: Dictionary = {}
## Largest body radius among the units: added to search distances measured edge to edge.
static var _max_radius: float = 0.0


## Live units whose center is within `radius` of `point` (flat distance), plus some a bit farther
## (callers check the exact distance themselves). Includes dead-but-not-freed units: callers skip
## them like before.
static func units_near(tree: SceneTree, point: Vector3, radius: float) -> Array[Unit]:
	_ensure_built(tree)
	return _collect(_cells, point, radius + _max_radius)


## Units whose claimed attack spot may be within `radius` of `point` (callers check exactly).
static func claims_near(tree: SceneTree, point: Vector3, radius: float) -> Array[Unit]:
	_ensure_built(tree)
	return _collect(_claim_cells, point, radius)


static func _collect(cells: Dictionary, point: Vector3, reach: float) -> Array[Unit]:
	var result: Array[Unit] = []
	var low := Vector2i(floori((point.x - reach) / CELL), floori((point.z - reach) / CELL))
	var high := Vector2i(floori((point.x + reach) / CELL), floori((point.z + reach) / CELL))
	for cx: int in range(low.x, high.x + 1):
		for cz: int in range(low.y, high.y + 1):
			var cell: Variant = cells.get(Vector2i(cx, cz))
			if cell == null:
				continue
			for item: Variant in cell:
				if is_instance_valid(item):
					result.append(item as Unit)
	return result


## Largest body radius among the units (for edge-to-edge searches).
static func get_max_radius(tree: SceneTree) -> float:
	_ensure_built(tree)
	return _max_radius


static func _ensure_built(tree: SceneTree) -> void:
	var frame: int = Engine.get_physics_frames()
	if frame == _built_frame and tree == _built_tree:
		return
	_built_frame = frame
	_built_tree = tree
	_cells.clear()
	_claim_cells.clear()
	_max_radius = 0.0
	for node: Node in tree.get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null:
			continue
		_add(_cells, unit.global_position, unit)
		var claimed: Variant = unit.get_claimed_slot()
		if claimed != null:
			_add(_claim_cells, claimed as Vector3, unit)
		_max_radius = maxf(_max_radius, unit.data.body_radius)


static func _add(cells: Dictionary, position: Vector3, unit: Unit) -> void:
	var key := Vector2i(floori(position.x / CELL), floori(position.z / CELL))
	var cell: Variant = cells.get(key)
	if cell == null:
		cells[key] = [unit] as Array[Unit]
	else:
		(cell as Array[Unit]).append(unit)
