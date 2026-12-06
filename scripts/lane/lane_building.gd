class_name LaneBuilding
extends Unit
## A building of the "Битва баз" mode (also the castle). It is a Unit, so troops can attack it
## like any other target, but it never walks or hits back.
## The looks (walls, roof, upgrade marks) are made in code from the building's size.

signal upgraded(level: int)

const ROOF_HEIGHT_SHARE: float = 0.55
const PIP_SIZE: float = 0.35
const OBSTACLE_DEPTH: float = 0.5

## What this building is. Set by `setup` before it enters the scene.
var building: BuildingData
## Upgrades done (0 = just built).
var level: int = 0
var is_castle: bool = false

var _team_color: Color = Color.WHITE
var _roof_color: Color = Color.WHITE
var _pips: Node3D


## Call before adding to the scene.
func setup(building_data: BuildingData, side_team: Unit.Team, team_color: Color, roof_color: Color,
		castle: bool = false) -> void:
	building = building_data
	data = building_data.stats
	team = side_team
	is_castle = castle
	_team_color = team_color
	_roof_color = roof_color


func _ready() -> void:
	assert(building != null, "LaneBuilding needs setup() before entering the scene")
	_build_shape()
	_build_visual()
	var bar: HealthBar = get_node_or_null("HealthBar") as HealthBar
	if bar != null:
		bar.height = building.height * (1.0 + ROOF_HEIGHT_SHARE) + 0.8
		bar.fill_color = _team_color.lightened(0.2)
	super._ready()


func can_upgrade() -> bool:
	return not is_dead and building.get_next_upgrade(level) != null


func get_next_upgrade() -> BuildingUpgrade:
	return building.get_next_upgrade(level)


## Done by LaneSide after it took the gold.
func apply_upgrade() -> void:
	if not can_upgrade():
		return
	level += 1
	_update_pips()
	upgraded.emit(level)
	stats_changed.emit()


## Extra troop health from all upgrades done (+0.4 = 40% more).
func get_troop_health_bonus() -> float:
	var total: float = 0.0
	for i: int in level:
		total += building.upgrades[i].health_bonus
	return total


func get_troop_damage_bonus() -> float:
	var total: float = 0.0
	for i: int in level:
		total += building.upgrades[i].damage_bonus
	return total


## Skills the troops get from the upgrades done.
func get_troop_skills() -> Array[UnitSkill]:
	var result: Array[UnitSkill] = []
	for i: int in level:
		if building.upgrades[i].skill != null:
			result.append(building.upgrades[i].skill)
	return result


func _build_shape() -> void:
	var radius: float = data.body_radius
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = building.height
	var collision: CollisionShape3D = $CollisionShape3D
	collision.shape = shape
	collision.position = Vector3(0.0, building.height * 0.5, 0.0)
	# Cuts a hole in the walkable ground, so troops path around the building.
	var obstacle: NavigationObstacle3D = get_node_or_null("NavigationObstacle3D") as NavigationObstacle3D
	if obstacle != null:
		var corners: PackedVector3Array = []
		for i: int in 8:
			var angle: float = TAU * i / 8.0
			corners.append(Vector3(cos(angle), 0.0, sin(angle)) * radius)
		obstacle.vertices = corners
		# Starts a little below the ground surface, so the ground under the building is cut out too.
		obstacle.position = Vector3(0.0, -OBSTACLE_DEPTH, 0.0)
		obstacle.height = building.height + OBSTACLE_DEPTH


func _build_visual() -> void:
	var visual: Node3D = $Visual
	var radius: float = data.body_radius
	var height: float = building.height
	var walls_material := _material(_team_color.darkened(0.15))
	var roof_material := _material(_roof_color)
	# Walls: "Body" is what flashes on a hit and lights up when selected.
	var walls := BoxMesh.new()
	walls.size = Vector3(radius * 1.5, height, radius * 1.5)
	walls.material = walls_material
	_add_mesh(visual, "Body", walls, Vector3(0.0, height * 0.5, 0.0))
	# Roof: a four-sided cone.
	var roof := CylinderMesh.new()
	roof.top_radius = 0.0
	roof.bottom_radius = radius * 1.2
	roof.height = height * ROOF_HEIGHT_SHARE
	roof.radial_segments = 4
	roof.material = roof_material
	var roof_node := _add_mesh(visual, "Roof", roof, Vector3(0.0, height + roof.height * 0.5, 0.0))
	roof_node.rotation.y = PI * 0.25
	if is_castle:
		# Four corner towers.
		var tower := CylinderMesh.new()
		tower.top_radius = radius * 0.28
		tower.bottom_radius = radius * 0.32
		tower.height = height * 1.35
		tower.material = walls_material
		var cap := CylinderMesh.new()
		cap.top_radius = 0.0
		cap.bottom_radius = radius * 0.38
		cap.height = height * 0.5
		cap.material = roof_material
		for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var spot := Vector3(corner.x, 0.0, corner.y) * radius * 0.72
			_add_mesh(visual, "Tower", tower, spot + Vector3(0.0, tower.height * 0.5, 0.0))
			_add_mesh(visual, "TowerCap", cap, spot + Vector3(0.0, tower.height + cap.height * 0.5, 0.0))
	# Door on the side the troops walk out of is added by LaneSide turning the building.
	var door := BoxMesh.new()
	door.size = Vector3(radius * 0.5, height * 0.55, 0.1)
	door.material = _material(Color(0.2, 0.13, 0.08))
	_add_mesh(visual, "Door", door, Vector3(0.0, height * 0.275, -radius * 0.76))
	_pips = Node3D.new()
	_pips.name = "Pips"
	_pips.position = Vector3(0.0, height * 0.75, -radius * 0.78)
	visual.add_child(_pips)
	_update_pips()


## One gold mark on the front wall per upgrade done.
func _update_pips() -> void:
	if _pips == null:
		return
	for child: Node in _pips.get_children():
		child.queue_free()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * PIP_SIZE
	mesh.material = _material(Color(1.0, 0.82, 0.2), 1.0)
	for i: int in level:
		var x: float = (i - (level - 1) * 0.5) * PIP_SIZE * 1.6
		_add_mesh(_pips, "Pip", mesh, Vector3(x, 0.0, 0.0))


func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance, true)
	return instance


func _material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material
