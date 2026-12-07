class_name LaneRules
extends Resource
## Numbers of the "Битва баз" mode: two bases face each other, every few seconds
## troops walk out of every building, players build and upgrade buildings.
## Stored in data/lane/rules.tres.

## Seconds between waves.
@export_range(1.0, 120.0, 0.5) var wave_interval: float = 10.0
## Seconds before the first wave.
@export_range(0.0, 120.0, 0.5) var first_wave_delay: float = 5.0

@export_group("Gold")
## Later gold comes with every wave (`BuildingData.gold_per_wave` of the castle and of every
## building) and for kills (`UnitData.gold_reward` of the victim).
@export_range(0, 100000) var start_gold: int = 250
## Other resources at the start. Wood and stone pay for buildings and upgrades, food for troops.
@export_range(0, 100000) var start_wood: int = 120
@export_range(0, 100000) var start_stone: int = 40
@export_range(0, 100000) var start_food: int = 30

@export_group("Builders")
## Buildings are built by the side's one builder: a placed building waits until the builder walks
## there and builds it (one site after another). The builder can't be hurt and enemies ignore him.
## Upgrades need no builder but take time too.
@export var builder_scene: PackedScene
@export var builder_data: UnitData

@export_group("Hero")
## Bought at the castle, each of them once (up to three at a time). A dead hero doesn't come back
## by itself: it is bought again, at the level it died with, for hero_price + hero_price_per_level × level.
@export var hero_scene: PackedScene
@export var heroes: Array[HeroData] = []
@export_range(0, 10000) var hero_price: int = 350
@export_range(0, 1000) var hero_price_per_level: int = 30
## The hero gets experience for every enemy dying this close to it, meters…
@export_range(1.0, 100.0, 0.5) var hero_xp_radius: float = 15.0
## …this much per point of the dead one's maximum health.
@export_range(0.0, 5.0, 0.01) var hero_xp_per_health: float = 0.25
## Potions sold at the castle; they go into a hero's bag (stacks of ItemData.max_stack).
@export var potions: Array[ItemData] = []

@export_group("Items")
## Sold at the castle; the builder carries them.
@export var items: Array[LaneItemData] = []
@export_range(1, 12) var item_slots: int = 6
## The builder or a hero buys at the castle only when its edge is this close to the castle's edge, meters.
@export_range(1.0, 30.0, 0.5) var shop_range: float = 5.0
## Share of the price paid back when an item is sold at the castle.
@export_range(0.0, 1.0, 0.05) var item_sell_share: float = 0.5
## Building time: base seconds plus seconds per 100 resources of its price (gold + wood + stone).
@export_range(0.0, 120.0, 0.5) var build_time_base: float = 4.0
@export_range(0.0, 120.0, 0.5) var build_seconds_per_100: float = 6.0
## Upgrade time, the same way. While upgrading a building sends no troops.
@export_range(0.0, 120.0, 0.5) var upgrade_time_base: float = 3.0
@export_range(0.0, 120.0, 0.5) var upgrade_seconds_per_100: float = 5.0



@export_group("Bank")
## Buying income at the bank: pay this gold for `bank_income_amount` more gold every wave.
@export_range(0, 10000) var bank_income_price: int = 150
## Each purchase makes the next one this much dearer.
@export_range(0, 10000) var bank_income_price_step: int = 25
@export_range(0, 1000) var bank_income_amount: int = 12
## Trade happens in lots of this many units of a resource.
@export_range(1, 1000) var bank_lot: int = 10
## Gold for selling one lot (cheap) and for buying one lot (dear), per resource.
@export var bank_sell_price: Dictionary = {&"wood": 4, &"stone": 5, &"food": 4}
@export var bank_buy_price: Dictionary = {&"wood": 25, &"stone": 30, &"food": 25}

@export_group("Forge")
## Cost of a forge improvement level 1; level N costs N times as much.
@export_range(0, 10000) var forge_gold: int = 80
@export_range(0, 10000) var forge_wood: int = 30
@export_range(0, 10000) var forge_stone: int = 30
## Levels of each forge improvement.
@export_range(1, 10) var forge_levels: int = 3

## Selling gives back this share of the gold spent on the building and its upgrades.
@export_range(0.0, 1.0, 0.05) var sell_refund: float = 0.5

@export_group("Nuclear strike")
## The castle's "Ядерный удар": kills every unit in the circle (not buildings); can't be aimed
## at the enemy base.
@export_range(1.0, 40.0, 0.5) var nuke_radius: float = 8.0
@export_range(1.0, 600.0, 1.0) var nuke_cooldown: float = 90.0
## Seconds from the match start until the first strike is ready.
@export_range(0.0, 600.0, 1.0) var nuke_first_delay: float = 60.0
## Seconds between the warning circle and the blast.
@export_range(0.0, 10.0, 0.1) var nuke_delay: float = 1.5

@export_group("Limits")
## Buildings per player (the castle and the towers don't count).
@export_range(1, 200) var max_buildings: int = 50
## Defense towers per player.
@export_range(0, 20) var max_towers: int = 4
## Tower spots on the tower line are this far apart, meters.
@export_range(1.0, 10.0, 0.5) var tower_spot_step: float = 3.5
## A side's buildings stop sending troops while it has this many alive.
@export_range(10, 1000) var max_units_per_side: int = 120
## Building spots form a grid with this step, meters.
@export_range(1.0, 10.0, 0.5) var build_grid_step: float = 4.0

@export_group("Sides")
@export var player_color: Color = Color(0.25, 0.45, 0.95)
@export var enemy_color: Color = Color(0.9, 0.25, 0.2)
## Color variant of the building models (assets/models/kaykit/buildings/<color>/) for each side.
@export var player_model_color: String = "blue"
## Red gradient over enemy heroes and the frame of their health bar.
@export var enemy_hero_color: Color = Color(0.95, 0.1, 0.08)
@export var enemy_model_color: String = "red"
## Factions to choose from at the start (the computer takes another one).
@export var factions: Array[FactionData] = []


## Seconds of work for something with this price.
func work_time(cost: Dictionary, base: float, per_100: float) -> float:
	var total: int = 0
	for kind: StringName in cost:
		total += int(cost[kind])
	return base + per_100 * total / 100.0
