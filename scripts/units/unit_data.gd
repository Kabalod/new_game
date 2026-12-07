class_name UnitData
extends Resource
## Parameters shared by all units (hero and enemies).
## Values live in .tres files in data/, not in code.

@export var display_name: String = "Unit"
@export_range(1.0, 100000.0, 1.0) var max_health: float = 100.0
## Radius of the unit's body, in meters. Attack range is counted from the body's edge.
@export_range(0.1, 5.0, 0.05) var body_radius: float = 0.4
## Armor: each point lowers physical damage (WC3 formula: 5 armor ≈ −23%).
@export_range(-20.0, 100.0, 0.1) var armor: float = 0.0
## Health restored per second.
@export_range(0.0, 100.0, 0.01) var health_regen: float = 0.0
## Experience the killer gets.
@export_range(0.0, 10000.0, 1.0) var xp_reward: float = 0.0
## Gold the player gets for the kill.
@export_range(0, 10000) var gold_reward: int = 0
## Lives the player loses when this enemy reaches the base.
@export_range(0, 100) var lives_cost: int = 1

## 3D model with animations; empty = the simple shapes of the unit's scene.
@export var model: UnitModelData

@export_group("Movement")
## Movement speed in meters per second.
@export_range(0.5, 20.0, 0.1) var move_speed: float = 5.0
## How fast the unit turns, in degrees per second.
@export_range(30.0, 2000.0, 10.0) var turn_speed: float = 450.0
## The unit walks only when it faces the path within this angle;
## otherwise it first turns on the spot (like in WC3).
@export_range(5.0, 180.0, 1.0) var max_move_angle: float = 60.0

@export_group("Attack")
## Damage of one hit.
@export_range(0.0, 10000.0, 0.5) var attack_damage: float = 10.0
## Distance from this unit's edge to the target's edge from which it can hit (melee ≈ 0.5–1).
@export_range(0.1, 30.0, 0.05) var attack_range: float = 0.8
## Time from one hit to the next, in seconds (WC3 "cooldown").
@export_range(0.1, 10.0, 0.05) var attack_cooldown: float = 1.5
## Windup: time from the start of the swing to the hit. A new order during it cancels the hit.
@export_range(0.0, 5.0, 0.05) var attack_point: float = 0.35
## Follow-through after the hit. Any new order skips it at once.
@export_range(0.0, 5.0, 0.05) var attack_backswing: float = 0.5
## Ranged units: what flies to the target (damage on arrival). Empty = melee hit.
@export var projectile_scene: PackedScene
## Meters per second.
@export_range(1.0, 100.0, 0.5) var projectile_speed: float = 14.0
## Magic attack: armor doesn't lower its damage.
@export var attack_is_magic: bool = false
## Ranged units: can hit flying units. Melee units never hit flying units.
@export var hits_air: bool = true
## Area damage around the spot the shell lands on, meters (0 = only the target).
## Full damage at the spot, down to none at the edge. Needs a SplashProjectile scene.
@export_range(0.0, 10.0, 0.1) var splash_radius: float = 0.0

@export_group("Flying")
## Flies over the forest and over ground units; only ranged units with `hits_air` can hit it.
@export var is_flying: bool = false
## Height of the body above the ground, meters.
@export_range(0.5, 20.0, 0.1) var flying_height: float = 3.5

@export_group("AI")
## Enemies notice a hostile unit closer than this and start attacking it.
@export_range(0.0, 50.0, 0.5) var acquire_range: float = 6.0
## Enemies give up the chase this far from where they stood, and walk back.
@export_range(1.0, 100.0, 0.5) var leash_range: float = 15.0
