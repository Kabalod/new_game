class_name GameState
extends Node
## Rules of one game: lives, gold, hero respawn, defeat.
## Lives drop when enemies reach the base; at zero the game is over (the tree is paused).

signal lives_changed(lives: int)
signal gold_changed(gold: int)
signal game_over(waves_survived: int)

@export var hero: Hero
@export var base: PlayerBase
@export var wave_manager: WaveManager
@export var starting_lives: int = 20
@export var starting_gold: int = 100
## Respawn time = base + per_level × hero level, seconds.
@export var respawn_time_base: float = 5.0
@export var respawn_time_per_level: float = 2.0

var lives: int = 0
var gold: int = 0
var is_over: bool = false
## Seconds until the dead hero comes back (0 while the hero is alive).
var hero_respawn_left: float = 0.0


func _ready() -> void:
	lives = starting_lives
	gold = starting_gold
	hero.killed_unit.connect(_on_hero_killed_unit)
	hero.died.connect(_on_hero_died)
	base.enemy_reached.connect(_on_enemy_reached)


func _process(delta: float) -> void:
	if hero_respawn_left > 0.0:
		hero_respawn_left -= delta
		if hero_respawn_left <= 0.0:
			hero_respawn_left = 0.0
			hero.revive(base.hero_spawn.global_position)


func add_gold(amount: int) -> void:
	gold += amount
	gold_changed.emit(gold)


## Takes gold if there is enough; returns whether it did.
func spend_gold(amount: int) -> bool:
	if amount > gold:
		return false
	gold -= amount
	gold_changed.emit(gold)
	return true


func _on_hero_killed_unit(victim: Unit) -> void:
	add_gold(victim.data.gold_reward)


func _on_hero_died() -> void:
	hero_respawn_left = respawn_time_base + respawn_time_per_level * hero.level


func _on_enemy_reached(enemy: Unit) -> void:
	if is_over:
		return
	lives = maxi(0, lives - enemy.data.lives_cost)
	lives_changed.emit(lives)
	if lives == 0:
		is_over = true
		# Waves survived = waves fully beaten before the one that broke through.
		game_over.emit(maxi(0, wave_manager.wave_number - 1))
		get_tree().paused = true
