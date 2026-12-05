class_name WaveManager
extends Node
## Runs the waves: pause → spawn the wave's enemies → wait until they are all gone → pause…
## Endless: numbers keep growing, enemies get stronger (see WaveSet).

enum State { PAUSE, SPAWNING, FIGHTING }

## How many random spots to try before giving up and using the spawn point itself.
const SPAWN_ATTEMPTS: int = 20

signal wave_started(number: int, is_boss: bool)
signal wave_cleared(number: int)

@export var wave_set: WaveSet
## Where enemies appear.
@export var spawn_point: Node3D
## Enemies walk to the base's goal point.
@export var base: PlayerBase
## Spawned enemies are added here.
@export var enemies_root: Node3D
## Enemies appear at a random spot within this radius around the spawn point.
@export var spawn_radius: float = 2.0

var state: State = State.PAUSE
## The current (or last) wave number; 0 before the first wave.
var wave_number: int = 0
## Seconds left in the pause before the next wave.
var countdown: float = 0.0

## [PackedScene, interval] for every enemy still to spawn in this wave.
var _queue: Array[Array] = []
var _spawn_left: float = 0.0
var _alive: int = 0


func _ready() -> void:
	assert(wave_set != null and not wave_set.waves.is_empty(), "WaveManager needs a WaveSet with waves")
	countdown = wave_set.first_pause


## "Next wave now" button: skip the rest of the pause.
func call_next_wave_now() -> void:
	if state == State.PAUSE:
		countdown = 0.0


func get_alive_count() -> int:
	return _alive


func is_next_wave_boss() -> bool:
	return wave_set.get_wave(wave_number + 1).is_boss


func _process(delta: float) -> void:
	match state:
		State.PAUSE:
			countdown -= delta
			if countdown <= 0.0:
				_start_wave()
		State.SPAWNING:
			_spawn_left -= delta
			while _spawn_left <= 0.0 and not _queue.is_empty():
				var next: Array = _queue.pop_front()
				_spawn_enemy(next[0])
				_spawn_left += next[1]
			if _queue.is_empty():
				state = State.FIGHTING
		State.FIGHTING:
			if _alive <= 0:
				wave_cleared.emit(wave_number)
				state = State.PAUSE
				countdown = wave_set.pause_between_waves


func _start_wave() -> void:
	wave_number += 1
	var wave: WaveData = wave_set.get_wave(wave_number)
	var extra: int = wave_set.get_cycle(wave_number) * wave_set.extra_count_per_cycle
	_queue.clear()
	for entry: WaveEntry in wave.entries:
		for i: int in entry.count + extra:
			_queue.append([entry.enemy_scene, entry.interval])
	_spawn_left = 0.0
	state = State.SPAWNING
	wave_started.emit(wave_number, wave.is_boss)


## A random spot near the spawn point that no other unit stands on (bodies must not overlap).
## If the area is crowded, the radius grows a little with every try.
func _find_spawn_spot(radius: float) -> Vector3:
	var center: Vector3 = spawn_point.global_position
	for attempt: int in SPAWN_ATTEMPTS:
		var reach: float = spawn_radius + attempt * 0.25
		var offset := Vector2.from_angle(randf() * TAU) * randf() * reach
		var spot: Vector3 = center + Vector3(offset.x, 0.0, offset.y)
		if _is_spot_free(spot, radius):
			return spot
	return center


func _is_spot_free(spot: Vector3, radius: float) -> bool:
	for node: Node in get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		var flat := Vector2(unit.global_position.x - spot.x, unit.global_position.z - spot.z)
		if flat.length() < unit.data.body_radius + radius + 0.05:
			return false
	return true


func _spawn_enemy(scene: PackedScene) -> void:
	var enemy: Unit = scene.instantiate()
	enemy.health_multiplier = wave_set.get_health_multiplier(wave_number)
	enemy.damage_multiplier = wave_set.get_damage_multiplier(wave_number)
	enemies_root.add_child(enemy, true)
	enemy.global_position = _find_spawn_spot(enemy.data.body_radius)
	_alive += 1
	enemy.tree_exited.connect(func() -> void: _alive -= 1)
	var ai: EnemyAI = enemy.get_node_or_null("EnemyAI") as EnemyAI
	if ai != null:
		ai.set_goal(base.goal_point.global_position)
