class_name LaneMatch
extends Node3D
## Root of the "Битва баз" mode. Order of a match:
##   faction choice → both castles appear → every `wave_interval` seconds both sides send troops →
##   the side whose castle falls loses.
## The player builds through LaneController; the computer plays with LaneAI.

@export var rules: LaneRules
@export var building_scene: PackedScene
@export_group("Map")
## Its walkable surface is baked again whenever a building appears or falls.
@export var navigation_region: NavigationRegion3D
@export var buildings_root: Node3D
@export var units_root: Node3D
@export var player_castle_point: Marker3D
@export var enemy_castle_point: Marker3D
## Where each side may build (X and Z on the ground).
@export var player_zone: Rect2 = Rect2(-72.0, -20.0, 24.0, 40.0)
@export var enemy_zone: Rect2 = Rect2(48.0, -20.0, 24.0, 40.0)
## Gathering zone of each side at the start of the road: troops pass it, then take the road.
@export var player_rally: Vector3 = Vector3(-42.0, 0.0, 0.0)
@export var enemy_rally: Vector3 = Vector3(42.0, 0.0, 0.0)
## Radius of a gathering zone, meters (troops count it as passed inside it).
@export_range(1.0, 10.0, 0.5) var rally_radius: float = 3.5
## Tower lines: strips along both sides of the road at its start, where the forest steps back
## (see LaneForest.blocks), so every tower spot is right at the roadside.
@export var player_tower_lines: Array[Rect2] = [Rect2(-44.0, 7.0, 14.0, 3.0), Rect2(-44.0, -10.0, 14.0, 3.0)]
## Each side's base: from the map end to where the forest starts. The enemy's nuclear strike
## can't be aimed here and spares the units inside.
@export var player_base: Rect2 = Rect2(-120.0, -30.0, 76.0, 60.0)
@export var enemy_base: Rect2 = Rect2(44.0, -30.0, 76.0, 60.0)
## Behind each castle: where the economy (lumber mill, quarry, farm, forge, bank) is built.
@export var player_economy_zone: Rect2 = Rect2(-116.0, -20.0, 28.0, 40.0)
@export var enemy_economy_zone: Rect2 = Rect2(88.0, -20.0, 28.0, 40.0)
@export var enemy_tower_lines: Array[Rect2] = [Rect2(30.0, 7.0, 14.0, 3.0), Rect2(30.0, -10.0, 14.0, 3.0)]
@export_group("Parts")
@export var controller: LaneController
@export var hud: LaneHud
@export var camera_rig: CameraRig

var player: LaneSide
var enemy: LaneSide
var wave_number: int = 0
var running: bool = false

var _wave_left: float = 0.0
var _rebake_pending: bool = false


## This mode has big crowds: game logic runs at this many ticks per second (instead of the
## project's 60), and physics interpolation keeps the motion on screen smooth.
const PHYSICS_TICKS: int = 30

var _old_physics_ticks: int = 60
var _old_interpolation: bool = false


func _enter_tree() -> void:
	_old_physics_ticks = Engine.physics_ticks_per_second
	_old_interpolation = get_tree().physics_interpolation
	Engine.physics_ticks_per_second = PHYSICS_TICKS
	get_tree().physics_interpolation = true
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	HealthBar.only_on_alt = false
	Engine.physics_ticks_per_second = _old_physics_ticks
	get_tree().physics_interpolation = _old_interpolation
	get_tree().node_added.disconnect(_on_node_added)


## A new object is placed right after it is added (shots, effects, buildings): without a reset
## it would be drawn sliding in from where it was added.
func _on_node_added(node: Node) -> void:
	var node_3d: Node3D = node as Node3D
	if node_3d != null:
		node_3d.reset_physics_interpolation.call_deferred()


func _ready() -> void:
	HealthBar.only_on_alt = true
	assert(rules != null and not rules.factions.is_empty(), "LaneMatch needs LaneRules with factions")
	# Moved every frame in _process: drawn where it is, not interpolated.
	camera_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	hud.faction_chosen.connect(start)
	hud.build_pressed.connect(controller.start_placement)
	hud.upgrade_pressed.connect(controller.upgrade_selected)
	hud.restart_pressed.connect(_on_restart_pressed)
	hud.menu_pressed.connect(_on_menu_pressed)
	hud.gold_cheat_pressed.connect(_on_gold_cheat_pressed)
	hud.sell_pressed.connect(controller.sell_selected)
	hud.nuke_pressed.connect(controller.start_nuke_targeting)
	controller.selection_changed.connect(hud.show_selection)
	controller.message.connect(hud.show_message)
	controller.group_changed.connect(hud.show_group)
	controller.held_item_changed.connect(hud.show_held_item)
	controller.selection_changed.connect(func(unit: Unit) -> void:
		camera_rig.set_wasd_enabled(not unit is Hero))
	controller.squad_changed.connect(hud.show_squad)
	controller.box_changed.connect(hud.show_frame)
	controller.focus_requested.connect(camera_rig.focus_on)
	hud.hero_card_pressed.connect(controller.focus_hero)
	hud.squad_member_pressed.connect(controller.set_active_hero)
	hud.hero_auto_pressed.connect(controller.toggle_hero_auto)
	hud.hero_stop_pressed.connect(controller.stop_squad)
	hud.select_builder_pressed.connect(controller.select_builder)
	hud.minimap_clicked.connect(camera_rig.focus_on)
	controller.notice.connect(hud.show_notice)
	hud.is_busy_aiming = controller.is_placing
	hud.buy_potion_pressed.connect(func(item: ItemData, hero_index: int) -> void:
		_report(player.buy_potion(item, hero_index)))
	hud.hero_item_pressed.connect(controller.use_hero_item)
	hud.buy_hero_pressed.connect(func(index: int) -> void:
		var problem: String = player.buy_hero(index)
		_report(problem)
		if problem.is_empty():
			controller.select(player.heroes[index]))
	hud.hero_ability_pressed.connect(controller.cast_hero_ability)
	hud.hero_learn_pressed.connect(controller.learn_hero_ability)
	hud.item_slot_pressed.connect(controller.hold_item)
	hud.buy_item_pressed.connect(func(item: LaneItemData) -> void: _report(player.buy_item(item)))
	hud.research_pressed.connect(func(troop_class: StringName, stat: StringName) -> void:
		_report(player.do_research(troop_class, stat)))
	hud.bank_pressed.connect(_on_bank_pressed)
	navigation_region.bake_finished.connect(_on_bake_finished)
	hud.show_faction_choice(rules.factions)


## Starts the match: the player plays faction `index`, the computer another one.
func start(index: int) -> void:
	if running:
		return
	var player_faction: FactionData = rules.factions[index]
	var others: Array[FactionData] = rules.factions.filter(
		func(f: FactionData) -> bool: return f != player_faction)
	var enemy_faction: FactionData = others.pick_random() if not others.is_empty() else player_faction
	player = _make_side("PlayerSide", Unit.Team.PLAYER, player_faction, rules.player_color, player_zone,
		1.0, player_castle_point.global_position, player_rally, player_tower_lines)
	enemy = _make_side("EnemySide", Unit.Team.ENEMY, enemy_faction, rules.enemy_color, enemy_zone,
		-1.0, enemy_castle_point.global_position, enemy_rally, enemy_tower_lines)
	player.base_area = player_base
	enemy.base_area = enemy_base
	player.economy_zone = player_economy_zone
	enemy.economy_zone = enemy_economy_zone
	_add_ground_mark(player_economy_zone, rules.player_color, 0.2)
	_add_ground_mark(enemy_economy_zone, rules.enemy_color, 0.2)
	player.food_short.connect(func(missing: int) -> void:
		hud.show_message("Не хватило еды: %d воинов не вышли в этой волне" % missing))
	player.enemy = enemy
	enemy.enemy = player
	var ai := LaneAI.new()
	ai.name = "LaneAI"
	enemy.add_child(ai)
	player.castle_destroyed.connect(_finish.bind(false))
	enemy.castle_destroyed.connect(_finish.bind(true))
	# The first bake waits for the castles: troops must walk around them from the start.
	navigation_region.bake_navigation_mesh(false)
	controller.side = player
	hud.set_player_side(player)
	var forest: LaneForest = navigation_region.get_node_or_null("Forest") as LaneForest
	hud.setup_minimap(forest.blocks if forest != null else [] as Array[Rect2], [player, enemy] as Array[LaneSide], camera_rig)
	camera_rig.center_target = player.castle
	camera_rig.focus_on(player.castle.global_position + Vector3(14.0, 0.0, 0.0))
	player.start()
	enemy.start()
	_wave_left = rules.first_wave_delay
	running = true


func _make_side(side_name: String, team: Unit.Team, faction: FactionData, color: Color, zone: Rect2,
		direction: float, castle_point: Vector3, rally: Vector3, tower_lines: Array[Rect2]) -> LaneSide:
	var side := LaneSide.new()
	side.name = side_name
	side.setup(team, faction, rules, color, zone, direction, building_scene, buildings_root, units_root)
	side.model_color = rules.player_model_color if team == Unit.Team.PLAYER else rules.enemy_model_color
	side.rally_point = rally
	side.rally_radius = rally_radius
	side.tower_lines = tower_lines
	add_child(side)
	side.place_castle(castle_point)
	side.buildings_changed.connect(_request_rebake)
	_add_rally_mark(rally, color)
	for line: Rect2 in tower_lines:
		_add_tower_line_mark(line, color)
	return side


## A see-through strip of the side's color on the ground: where its towers may stand.
func _add_tower_line_mark(line: Rect2, color: Color) -> void:
	_add_ground_mark(line, color, 0.35)


## A see-through rectangle of `color` on the ground.
func _add_ground_mark(line: Rect2, color: Color, alpha: float) -> void:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color.darkened(0.3), alpha)
	var plane := PlaneMesh.new()
	plane.size = line.size
	plane.material = material
	var mark := MeshInstance3D.new()
	mark.name = "TowerLineMark"
	mark.mesh = plane
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	mark.global_position = Vector3(line.get_center().x, 0.025, line.get_center().y)


## A see-through circle of the side's color on the ground: its gathering zone.
func _add_rally_mark(point: Vector3, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color, 0.3)
	var disc := CylinderMesh.new()
	disc.top_radius = rally_radius
	disc.bottom_radius = rally_radius
	disc.height = 0.02
	disc.material = material
	var mark := MeshInstance3D.new()
	mark.name = "RallyMark"
	mark.mesh = disc
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	mark.global_position = point + Vector3(0.0, 0.03, 0.0)


func _process(delta: float) -> void:
	if not running:
		return
	_wave_left -= delta
	if _wave_left <= 0.0:
		_wave_left += rules.wave_interval
		wave_number += 1
		player.spawn_wave()
		enemy.spawn_wave()
	hud.set_wave(wave_number, _wave_left)


func _finish(player_won: bool) -> void:
	if not running:
		return
	running = false
	player.stop()
	enemy.stop()
	controller.cancel_placement()
	hud.show_end(player_won)
	get_tree().paused = true


## Buildings cut holes in the walkable ground: bake it again (in the background).
func _request_rebake() -> void:
	if navigation_region.is_baking():
		_rebake_pending = true
		return
	navigation_region.bake_navigation_mesh(true)


func _on_bake_finished() -> void:
	if _rebake_pending:
		_rebake_pending = false
		_request_rebake.call_deferred()


func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_bank_pressed(action: StringName, kind: StringName) -> void:
	match action:
		&"income":
			_report(player.buy_income())
		&"sell":
			_report(player.sell_resource(kind))
		&"buy":
			_report(player.buy_resource(kind))


## Shows an error text from a player action ("" = done, nothing to show).
func _report(problem: String) -> void:
	if not problem.is_empty():
		hud.show_message(problem)


func _on_gold_cheat_pressed() -> void:
	if player == null or enemy == null:
		return
	for side: LaneSide in [player, enemy]:
		side.add_gold(LaneHud.CHEAT_GOLD)
		for kind: StringName in [&"wood", &"stone", &"food"]:
			side.add_resource(kind, LaneHud.CHEAT_RESOURCE)
	hud.show_message("+%d золота и по %d дерева, камня и еды обоим игрокам" % [LaneHud.CHEAT_GOLD,
		LaneHud.CHEAT_RESOURCE])


func _on_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(ScenePaths.MAIN_MENU)
