class_name LaneController
extends Node
## Mouse and keys in the "Битва баз" mode.
##   1, 2, 3… or a build button → a see-through building follows the mouse
##     (green = can build here, red = can't); LMB builds, Shift+LMB builds and keeps going,
##     RMB or Esc cancels.
##   LMB on a building or a trooper selects it (the HUD shows its info), on the ground deselects.
##   U upgrades the selected building.

## Emitted when the selected building or trooper changes (null = nothing selected).
signal selection_changed(selected: Unit)
## A short text for the player ("Не хватает золота").
signal message(text: String)

const RAY_LENGTH: float = 500.0
## Units and buildings are on physics layer 3 (value 4), flying units on layer 4 (value 8).
const UNIT_MASK: int = 4 | Unit.AIR_LAYER
const GHOST_OK_COLOR: Color = Color(0.3, 1.0, 0.4, 0.45)
const GHOST_BAD_COLOR: Color = Color(1.0, 0.25, 0.2, 0.45)
## Actions that start building the 1st, 2nd, 3rd… entry of the faction's build list
## (buildings, then towers).
const BUILD_ACTIONS: Array[StringName] = [&"item_1", &"item_2", &"item_3", &"item_4", &"item_5", &"item_6",
	&"item_7", &"item_8"]

@export var camera: Camera3D
## The see-through building is added here.
@export var ghost_parent: Node3D

## The player's side; set by LaneMatch when the match starts.
var side: LaneSide
var selected: Unit = null

var _placing: BuildingData = null
## Aiming the castle's nuclear strike (the ghost is then a flat circle of the blast).
var _aiming_nuke: bool = false
var _ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D
## Attack range of the tower being placed (child of the ghost).
var _ghost_ring: MeshInstance3D


func _ready() -> void:
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost = MeshInstance3D.new()
	_ghost.name = "BuildGhost"
	_ghost.visible = false
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Follows the mouse every frame: drawn where it is, not interpolated.
	_ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ghost_parent.add_child.call_deferred(_ghost)


func is_placing() -> bool:
	return _placing != null or _aiming_nuke


## Starts aiming the castle's nuclear strike: LMB strikes, RMB/Esc cancels.
func start_nuke_targeting() -> void:
	if side == null:
		return
	if side.castle == null or side.castle.is_dead:
		message.emit("Замок разрушен")
		return
	if side.nuke_cooldown_left > 0.0:
		message.emit("Ядерный удар будет готов через %d с" % ceili(side.nuke_cooldown_left))
		return
	cancel_placement()
	if _ghost_ring != null:
		_ghost_ring.queue_free()
		_ghost_ring = null
	_aiming_nuke = true
	var disc := CylinderMesh.new()
	disc.top_radius = side.rules.nuke_radius
	disc.bottom_radius = side.rules.nuke_radius
	disc.height = 0.1
	disc.material = _ghost_material
	_ghost.mesh = disc
	_update_ghost()


## Sells the selected building of the player.
func sell_selected() -> void:
	var building: LaneBuilding = selected as LaneBuilding
	if side == null or building == null or not side.buildings.has(building):
		message.emit("Выберите своё здание")
		return
	var price: int = side.get_sell_price(building)
	select(null)
	var problem: String = side.sell(building)
	message.emit(problem if not problem.is_empty() else "Продано за %d золота" % price)


## Starts placing entry number `index` (0-based) of the faction's build list.
func start_placement(index: int) -> void:
	if side == null:
		return
	var list: Array[BuildingData] = side.faction.get_build_list()
	if index < 0 or index >= list.size():
		return
	var building: BuildingData = list[index]
	_aiming_nuke = false
	if side.gold < building.cost:
		message.emit("Не хватает золота: нужно %d" % building.cost)
		return
	_placing = building
	var mesh := CylinderMesh.new()
	mesh.top_radius = building.stats.body_radius
	mesh.bottom_radius = building.stats.body_radius
	mesh.height = building.height
	mesh.material = _ghost_material
	_ghost.mesh = mesh
	if _ghost_ring != null:
		_ghost_ring.queue_free()
		_ghost_ring = null
	if building.is_tower:
		_ghost_ring = LaneBuilding.make_range_ring(building.stats.body_radius + building.stats.attack_range)
		_ghost_ring.position.y = -building.height * 0.5 + 0.05
		_ghost.add_child(_ghost_ring)
	_update_ghost()


func cancel_placement() -> void:
	_placing = null
	_aiming_nuke = false
	_ghost.visible = false


func upgrade_selected() -> void:
	var building: LaneBuilding = selected as LaneBuilding
	if side == null or building == null:
		message.emit("Выберите своё здание")
		return
	if building.is_castle:
		message.emit("Замок не улучшается")
		return
	var problem: String = side.upgrade(building)
	if not problem.is_empty():
		message.emit(problem)


func select(unit: Unit) -> void:
	if unit == selected:
		return
	if selected != null and is_instance_valid(selected):
		selected.set_highlighted(false)
		if selected is LaneBuilding:
			(selected as LaneBuilding).set_range_visible(false)
		if selected.died.is_connected(_on_selected_died):
			selected.died.disconnect(_on_selected_died)
	selected = unit
	if selected != null:
		selected.set_highlighted(true)
		if selected is LaneBuilding:
			(selected as LaneBuilding).set_range_visible(true)
		selected.died.connect(_on_selected_died)
	selection_changed.emit(selected)


func _on_selected_died() -> void:
	select(null)


func _input(event: InputEvent) -> void:
	# Before the GUI and before Esc-to-menu: Esc and RMB only cancel placing.
	if not is_placing():
		return
	var right_click: bool = event is InputEventMouseButton and event.pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT
	if right_click or event.is_action_pressed("cancel"):
		cancel_placement()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if side == null:
		return
	for i: int in BUILD_ACTIONS.size():
		if event.is_action_pressed(BUILD_ACTIONS[i]):
			start_placement(i)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("upgrade_building"):
		upgrade_selected()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("sell_building"):
		sell_selected()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("nuke"):
		start_nuke_targeting()
		get_viewport().set_input_as_handled()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	if _aiming_nuke:
		_try_nuke(click.position)
	elif _placing != null:
		_try_place(click.position, click.shift_pressed)
	else:
		select(_unit_at(click.position))


func _process(_delta: float) -> void:
	if is_placing():
		_update_ghost()


func _try_nuke(screen_position: Vector2) -> void:
	var point: Variant = _ground_point(screen_position)
	if point == null:
		return
	var problem: String = side.nuke(point)
	if not problem.is_empty():
		message.emit(problem)
		return
	cancel_placement()


func _try_place(screen_position: Vector2, keep_placing: bool) -> void:
	var point: Variant = _ground_point(screen_position)
	if point == null:
		return
	var building: BuildingData = _placing
	var problem: String = side.build(building, point)
	if not problem.is_empty():
		message.emit(problem)
		return
	if not keep_placing or side.gold < building.cost:
		cancel_placement()


func _update_ghost() -> void:
	var point: Variant = _ground_point(get_viewport().get_mouse_position())
	if point == null:
		_ghost.visible = false
		return
	if _aiming_nuke:
		_ghost.visible = true
		_ghost.global_position = (point as Vector3) + Vector3(0.0, 0.06, 0.0)
		_ghost_material.albedo_color = GHOST_OK_COLOR if side.check_nuke(point).is_empty() else GHOST_BAD_COLOR
		return
	var spot: Vector3 = side.snap(_placing, point)
	_ghost.visible = true
	_ghost.global_position = spot + Vector3(0.0, _placing.height * 0.5, 0.0)
	var ok: bool = side.check_build(_placing, spot).is_empty()
	_ghost_material.albedo_color = GHOST_OK_COLOR if ok else GHOST_BAD_COLOR


## Point on the flat ground (height 0) under the mouse, or null.
func _ground_point(screen_position: Vector2) -> Variant:
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var direction: Vector3 = camera.project_ray_normal(screen_position)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, direction)


func _unit_at(screen_position: Vector2) -> Unit:
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to, UNIT_MASK)
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var unit: Unit = hit.collider as Unit
	if unit == null or unit.is_dead:
		return null
	return unit
