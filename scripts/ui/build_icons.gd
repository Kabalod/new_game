class_name BuildIcons
extends Node
## Draws build-button pictures from the game's own models: for a troop building, the trooper it
## sends (in the side's color); for a tower, the tower. Each picture is a small SubViewport with its
## own world, rendered once.

const ICON_SIZE: int = 96
const BUILDING_SCENE: PackedScene = preload("res://scenes/lane/lane_building.tscn")
## The camera looks from the front, a bit from the side and from above.
const VIEW_DIRECTION: Vector3 = Vector3(0.55, 0.5, -1.0)


## Picture for `building` of `side`.
func make_icon(building: BuildingData, side: LaneSide) -> Texture2D:
	return _render(_make_model(building, side))


## Portrait of hero number `index` of `side` (in its colors).
func make_hero_icon(side: LaneSide, index: int) -> Texture2D:
	var hero: Hero = side.rules.hero_scene.instantiate()
	side.paint_hero(hero, side.rules.heroes[index])
	var visual: Node3D = hero.get_node_or_null("Visual") as Node3D
	if visual != null:
		hero.remove_child(visual)
		visual.owner = null
	hero.free()
	return _render(visual)


func _render(model: Node3D) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(ICON_SIZE, ICON_SIZE)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	if model != null:
		viewport.add_child(model)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, 150.0, 0.0)
	viewport.add_child(light)
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	environment.background_mode = Environment.BG_CLEAR_COLOR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)
	var bounds: AABB = _bounds(model) if model != null else AABB(Vector3.ZERO, Vector3.ONE)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(bounds.size.y, maxf(bounds.size.x, bounds.size.z)) * 1.25
	var center: Vector3 = bounds.get_center()
	camera.position = center + VIEW_DIRECTION.normalized() * (bounds.size.length() + 5.0)
	viewport.add_child(camera)
	camera.look_at_from_position(camera.position, center, Vector3.UP)
	camera.current = true
	return viewport.get_texture()


func _make_model(building: BuildingData, side: LaneSide) -> Node3D:
	if building.unit_scene == null or building.is_tower:
		var instance: LaneBuilding = BUILDING_SCENE.instantiate()
		instance.setup(building, side.team, side.color, side.faction.color)
		var preview: Node3D = instance.make_preview()
		instance.free()
		return preview
	var unit: Node = building.unit_scene.instantiate()
	var visual: Node3D = unit.get_node_or_null("Visual") as Node3D
	if visual != null:
		unit.remove_child(visual)
		visual.owner = null
		var body: MeshInstance3D = visual.get_node_or_null("Body") as MeshInstance3D
		if body != null:
			var material := StandardMaterial3D.new()
			material.albedo_color = side.color
			body.material_override = material
	unit.free()
	return visual


## Box around every mesh of `model`, in the model's own space (it is not in a scene yet).
func _bounds(model: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for node: Node in model.find_children("*", "VisualInstance3D", true, false):
		var instance := node as VisualInstance3D
		var to_model: Transform3D = Transform3D.IDENTITY
		var walker: Node = instance
		while walker != model and walker is Node3D:
			to_model = (walker as Node3D).transform * to_model
			walker = walker.get_parent()
		var box: AABB = to_model * instance.get_aabb()
		result = box if first else result.merge(box)
		first = false
	if first:
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	return result
