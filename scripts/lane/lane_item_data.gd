class_name LaneItemData
extends Resource
## An item of the "Битва баз" mode: bought at the castle, carried by the side's builder (up to
## LaneRules.item_slots), dropped on the ground in a chest (ItemChest) or sold back at the castle.
## What it does is worked out by BuilderItems on the builder.

enum Kind {
	## The builder shoots like a tower.
	WAND,
	## Allies around the builder run faster.
	SPEED_AURA,
	## Allies around the builder heal for a share of their attack damage.
	LIFE_STEAL_AURA,
}

@export var display_name: String = "Item"
## Two or three words for the inventory slot.
@export var short_name: String = ""
@export_multiline var description: String = ""
@export var kind: Kind = Kind.WAND
@export_range(0, 10000) var price: int = 100
## Color of the slot and of the chest's lid.
@export var color: Color = Color(0.8, 0.7, 0.3)

@export_group("Aura")
## Allies whose center is this close to the builder get the aura, meters.
@export_range(0.0, 100.0, 0.5) var radius: float = 18.0
## +0.15 = 15% faster (speed aura) / 15% of the attack damage healed (life steal aura).
@export_range(0.0, 2.0, 0.01) var value: float = 0.15

@export_group("Wand")
@export_range(0.0, 1000.0, 1.0) var damage: float = 30.0
@export_range(0.5, 50.0, 0.5) var attack_range: float = 10.0
## Seconds between shots.
@export_range(0.1, 10.0, 0.05) var cooldown: float = 0.8
@export var projectile_scene: PackedScene
@export_range(1.0, 100.0, 0.5) var projectile_speed: float = 16.0
## Magic: ignores armor.
@export var magic: bool = true
