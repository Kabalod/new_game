class_name LaneBuilding
extends Unit
## A building of the "Битва баз" mode (also the castle and the towers). It is a Unit, so troops
## can attack it like any other target. It never walks; only towers hit back (their attack is in
## `BuildingData.stats`, and Unit's idle logic shoots the nearest enemy in range).
## The looks (walls, roof, upgrade marks) are made in code from the building's size.

signal upgraded(level: int)
## A tower fell asleep (no health left) / woke up after the repair.
signal fell_asleep
signal woke_up
## Building work is done: it works from now on.
signal constructed

const ROOF_HEIGHT_SHARE: float = 0.55
const PIP_SIZE: float = 0.35
const OBSTACLE_DEPTH: float = 0.5
## Width of the attack range ring, meters.
const RANGE_RING_WIDTH: float = 0.15
const RANGE_RING_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)
## A sleeping tower: squat and see-through.
const SLEEP_SCALE: Vector3 = Vector3(0.9, 0.35, 0.9)
const SLEEP_TRANSPARENCY: float = 0.5

## What this building is. Set by `setup` before it enters the scene.
var building: BuildingData
## Upgrades done (0 = just built).
var level: int = 0
var is_castle: bool = false

var _team_color: Color = Color.WHITE
var _roof_color: Color = Color.WHITE
var _pips: Node3D
## Color variant of the building model (set by LaneSide before adding), see BuildingData.model_name.
var model_color: String = ""
var _range_ring: MeshInstance3D
var _repairing: bool = false
## Building work: seconds of builder work left and in all (0 left = built and working).
var construction_left: float = 0.0
var construction_time: float = 0.0
## The builder working on (or walking to) this site, if any.
var builder: Unit = null
## Timed upgrade in progress: seconds left and in all. No troops meanwhile.
var upgrade_left: float = 0.0
var upgrade_time: float = 0.0

## A site starts with this share of its health and gets the rest as it is built.
const CONSTRUCTION_START_HEALTH: float = 0.2
## Look of a site: low and see-through, growing with the work.
const CONSTRUCTION_MIN_HEIGHT: float = 0.25
const CONSTRUCTION_TRANSPARENCY: float = 0.45


## Call before adding to the scene.
func setup(building_data: BuildingData, side_team: Unit.Team, team_color: Color, roof_color: Color,
		castle: bool = false) -> void:
	building = building_data
	data = building_data.stats
	team = side_team
	is_castle = castle
	_team_color = team_color
	_roof_color = roof_color
	# A tower is not removed when it falls: it sleeps and repairs itself.
	free_on_death = not building_data.is_tower


func _ready() -> void:
	assert(building != null, "LaneBuilding needs setup() before entering the scene")
	_build_shape()
	_build_visual()
	var bar: HealthBar = get_node_or_null("HealthBar") as HealthBar
	if bar != null:
		bar.height = get_visual_height() + 0.8
		bar.fill_color = _team_color.lightened(0.2)
	super._ready()
	if building.is_tower:
		died.connect(_fall_asleep)
	else:
		died.connect(_stop_blocking_paths)


func _process(delta: float) -> void:
	if upgrade_left > 0.0 and not is_dead:
		upgrade_left -= delta
		if upgrade_left <= 0.0:
			upgrade_left = 0.0
			apply_upgrade()
	if not _repairing:
		return
	var maximum: float = get_max_health()
	health = minf(maximum, health + maximum / building.repair_time * delta)
	health_changed.emit(health, maximum)
	if health >= maximum:
		_wake_up()


## Sold: disappears like a destroyed building, but nobody gets a reward and a tower doesn't sleep.
func remove_sold() -> void:
	if died.is_connected(_fall_asleep):
		died.disconnect(_fall_asleep)
		died.connect(_stop_blocking_paths)
	free_on_death = true
	_die()


## A building on its way out: the next navigation bake must not cut it out of the ground.
func _stop_blocking_paths() -> void:
	var obstacle: NavigationObstacle3D = get_node_or_null("NavigationObstacle3D") as NavigationObstacle3D
	if obstacle != null:
		obstacle.affect_navigation_mesh = false


## A tower that is asleep and repairing itself (it stays in its side's list and spot).
func is_repairing() -> bool:
	return _repairing


func shows_health_when_dead() -> bool:
	return _repairing


## Gold this building adds every wave: its own and that of every upgrade done.
func get_gold_per_wave() -> int:
	return get_income(&"gold")


## A resource this building adds every wave: its own and that of every upgrade done.
func get_income(kind: StringName) -> int:
	var total: int = building.get_income(kind)
	for i: int in level:
		total += building.upgrades[i].get_income(kind)
	return total


func _fall_asleep() -> void:
	_repairing = true
	health = 0.0
	# After the death squash of UnitLook (it also resets the see-through): a low see-through ruin.
	var tween: Tween = create_tween()
	tween.tween_interval(UnitLook.DEATH_SHRINK_TIME)
	tween.tween_callback(_show_asleep)
	fell_asleep.emit()


func _show_asleep() -> void:
	if not _repairing:
		return
	var visual: Node3D = $Visual
	create_tween().tween_property(visual, "scale", SLEEP_SCALE, 0.3)
	for child: Node in visual.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).transparency = SLEEP_TRANSPARENCY


func _wake_up() -> void:
	_repairing = false
	revive(global_position)
	_mover.set_avoidance(false)
	# Death cleared the buffs: give back the stat skills of the upgrades (casters stay as nodes).
	for i: int in level:
		var skill: UnitSkill = building.upgrades[i].skill
		if skill is StatSkill:
			skill.attach(self)
	health = get_max_health()
	health_changed.emit(health, get_max_health())
	woke_up.emit()


func can_upgrade() -> bool:
	return not is_dead and is_ready() and not is_upgrading() and building.get_next_upgrade(level) != null


## Built (not a site waiting for or getting builder work).
func is_ready() -> bool:
	return construction_left <= 0.0


func is_upgrading() -> bool:
	return upgrade_left > 0.0


## Can send troops, bring resources, offer its service: built and not in the middle of an upgrade
## (an upgrade only stops troops).
func is_working() -> bool:
	return not is_dead and is_ready()


## 0..1 of the current building work or upgrade, or −1 when there is none (for the bar).
func get_progress() -> float:
	if not is_ready():
		return 1.0 - construction_left / construction_time
	if is_upgrading():
		return 1.0 - upgrade_left / upgrade_time
	return -1.0


## Turns a just placed building into a site that needs `seconds` of builder work.
func start_construction(seconds: float) -> void:
	construction_time = maxf(seconds, 0.1)
	construction_left = construction_time
	health = get_max_health() * CONSTRUCTION_START_HEALTH
	health_changed.emit(health, get_max_health())
	_update_construction_look()


## A builder worked on the site for `seconds`. Returns true when the building is done.
func add_work(seconds: float) -> bool:
	if is_ready() or is_dead:
		return true
	var share: float = minf(seconds, construction_left) / construction_time
	construction_left -= seconds
	heal(get_max_health() * (1.0 - CONSTRUCTION_START_HEALTH) * share)
	if construction_left <= 0.0:
		finish_construction()
		return true
	_update_construction_look()
	return false


func finish_construction() -> void:
	construction_left = 0.0
	builder = null
	_update_construction_look()
	constructed.emit()
	stats_changed.emit()


## Starts the timed upgrade (paid already); `apply_upgrade` runs when it ends.
func start_upgrade(seconds: float) -> void:
	upgrade_time = maxf(seconds, 0.1)
	upgrade_left = upgrade_time
	stats_changed.emit()


## Towers shoot only once built.
func can_attack() -> bool:
	return is_ready() and super.can_attack()


func _update_construction_look() -> void:
	var visual: Node3D = get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var done: float = 1.0 if is_ready() else 1.0 - construction_left / construction_time
	visual.scale = Vector3(1.0, lerpf(CONSTRUCTION_MIN_HEIGHT, 1.0, done), 1.0)
	var see_through: float = 0.0 if is_ready() else CONSTRUCTION_TRANSPARENCY
	for child: Node in visual.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).transparency = see_through


func get_next_upgrade() -> BuildingUpgrade:
	return building.get_next_upgrade(level)


## Done by LaneSide after it took the gold.
func apply_upgrade() -> void:
	if not can_upgrade():
		return
	level += 1
	if building.is_tower:
		_upgrade_tower(building.upgrades[level - 1])
	_update_pips()
	upgraded.emit(level)
	stats_changed.emit()


## The looks of a building that is not in the scene (for build icons). Call on a fresh instance
## after `setup`, instead of adding it to the scene; free the instance afterwards.
func make_preview() -> Node3D:
	_build_visual()
	var visual: Node3D = $Visual
	remove_child(visual)
	return visual


## Towers: how far from the tower's center an enemy's edge may be to get shot.
func get_attack_reach() -> float:
	return data.body_radius + data.attack_range


## Shows or hides the attack range ring (towers only; on selection).
func set_range_visible(value: bool) -> void:
	if not building.is_tower:
		return
	if _range_ring == null:
		_range_ring = make_range_ring(get_attack_reach())
		add_child(_range_ring)
	_range_ring.visible = value


## A flat ring on the ground showing an attack range (also used by the build ghost).
static func make_range_ring(radius: float) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = RANGE_RING_COLOR
	var torus := TorusMesh.new()
	torus.inner_radius = radius - RANGE_RING_WIDTH
	torus.outer_radius = radius
	torus.rings = 64
	torus.material = material
	var ring := MeshInstance3D.new()
	ring.name = "RangeRing"
	ring.mesh = torus
	ring.position.y = 0.05
	ring.scale = Vector3(1.0, 0.05, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## A tower upgrade makes the tower itself stronger and gives it the skill.
func _upgrade_tower(upgrade: BuildingUpgrade) -> void:
	var old_max_health: float = get_max_health()
	health_multiplier += upgrade.health_bonus
	damage_multiplier += upgrade.damage_bonus
	_on_max_health_changed(old_max_health)
	if upgrade.skill != null:
		upgrade.skill.attach(self)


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


const MODEL_PATH: String = "res://assets/models/kaykit/buildings/%s/building_%s_%s.gltf"


## The model file for this building and side, or "" when there is none.
func get_model_path() -> String:
	if building.model_name.is_empty() or model_color.is_empty():
		return ""
	var path: String = MODEL_PATH % [model_color, building.model_name, model_color]
	return path if ResourceLoader.exists(path) else ""


## Height of what is drawn (for the health bar).
func get_visual_height() -> float:
	return _model_height if _model_height > 0.0 else building.height * (1.0 + ROOF_HEIGHT_SHARE)


var _model_height: float = 0.0


## A model from the building kit, fit to the building's width; the upgrade pips go in front.
func _build_model_visual(visual: Node3D, path: String) -> void:
	var model: Node3D = (load(path) as PackedScene).instantiate()
	model.name = "Model"
	var bounds: AABB = UnitModel.local_bounds(model)
	var width: float = maxf(bounds.size.x, bounds.size.z)
	var fit: float = data.body_radius * 2.0 * building.model_width / maxf(width, 0.01)
	model.scale = Vector3.ONE * fit
	model.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * fit
	visual.add_child(model)
	_model_height = bounds.size.y * fit
	_pips = Node3D.new()
	_pips.name = "Pips"
	_pips.position = Vector3(0.0, _model_height * 0.5, -data.body_radius * 1.0)
	visual.add_child(_pips)
	_update_pips()


func _build_visual() -> void:
	var visual: Node3D = $Visual
	var model_path: String = get_model_path()
	if not model_path.is_empty():
		_build_model_visual(visual, model_path)
		return
	var radius: float = data.body_radius
	var height: float = building.height
	var walls_material := _material(_team_color.darkened(0.15))
	var roof_material := _material(building.accent_color if building.behind_base else _roof_color)
	if building.is_tower:
		_build_tower_visual(visual, walls_material)
		return
	_add_prop(visual)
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


## Tower: round walls, a wider top with the faction's color and a glowing piece of the tower's
## own color (its kind).
func _build_tower_visual(visual: Node3D, walls_material: StandardMaterial3D) -> void:
	var radius: float = data.body_radius
	var height: float = building.height
	var walls := CylinderMesh.new()
	walls.top_radius = radius * 0.8
	walls.bottom_radius = radius
	walls.height = height
	walls.material = walls_material
	_add_mesh(visual, "Body", walls, Vector3(0.0, height * 0.5, 0.0))
	var top := CylinderMesh.new()
	top.top_radius = radius * 1.05
	top.bottom_radius = radius * 0.95
	top.height = height * 0.15
	top.material = _material(_roof_color)
	_add_mesh(visual, "Top", top, Vector3(0.0, height + top.height * 0.5, 0.0))
	var accent := SphereMesh.new()
	accent.radius = radius * 0.4
	accent.height = radius * 0.8
	accent.material = _material(building.accent_color, 0.6)
	_add_mesh(visual, "Accent", accent, Vector3(0.0, height + top.height + accent.radius, 0.0))
	_pips = Node3D.new()
	_pips.name = "Pips"
	_pips.position = Vector3(0.0, height * 0.7, -radius * 0.92)
	visual.add_child(_pips)
	_update_pips()


## Economy buildings: a small decoration in front, so each kind is easy to tell at a glance.
func _add_prop(visual: Node3D) -> void:
	var radius: float = data.body_radius
	var front: float = -radius * 1.1
	match building.prop:
		BuildingData.Prop.FIELD:
			# Rows of crops on a brown field.
			var field := BoxMesh.new()
			field.size = Vector3(radius * 2.2, 0.06, radius * 0.9)
			field.material = _material(Color(0.42, 0.3, 0.16))
			_add_mesh(visual, "Field", field, Vector3(0.0, 0.03, front - radius * 0.2))
			var crop := BoxMesh.new()
			crop.size = Vector3(radius * 2.0, 0.25, 0.12)
			crop.material = _material(Color(0.85, 0.75, 0.25))
			for i: int in 3:
				_add_mesh(visual, "Crop", crop, Vector3(0.0, 0.15, front - radius * 0.2 + (i - 1) * 0.28))
		BuildingData.Prop.LOGS:
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.18
			log_mesh.bottom_radius = 0.18
			log_mesh.height = radius * 1.6
			log_mesh.material = _material(Color(0.45, 0.28, 0.14))
			for i: int in 3:
				var node := _add_mesh(visual, "Log", log_mesh,
					Vector3((i - 1) * 0.38, 0.18 + (0.3 if i == 1 else 0.0), front))
				node.rotation.z = PI * 0.5
		BuildingData.Prop.STONES:
			var rock := SphereMesh.new()
			rock.radius = 0.35
			rock.height = 0.55
			rock.material = _material(Color(0.55, 0.55, 0.58))
			for i: int in 3:
				_add_mesh(visual, "Stone", rock, Vector3((i - 1) * 0.6, 0.25, front + (i % 2) * 0.3))
		BuildingData.Prop.ANVIL:
			var anvil := BoxMesh.new()
			anvil.size = Vector3(0.7, 0.45, 0.35)
			anvil.material = _material(Color(0.2, 0.2, 0.22))
			_add_mesh(visual, "Anvil", anvil, Vector3(0.0, 0.23, front))
			var chimney := BoxMesh.new()
			chimney.size = Vector3(0.45, building.height * 1.6, 0.45)
			chimney.material = _material(Color(0.3, 0.28, 0.27))
			_add_mesh(visual, "Chimney", chimney, Vector3(radius * 0.5, building.height * 0.8, radius * 0.4))
		BuildingData.Prop.COINS:
			var coin := CylinderMesh.new()
			coin.top_radius = 0.22
			coin.bottom_radius = 0.22
			coin.height = 0.08
			coin.material = _material(Color(1.0, 0.82, 0.2), 0.6)
			for i: int in 5:
				_add_mesh(visual, "Coin", coin, Vector3(0.0, 0.05 + i * 0.09, front))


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
