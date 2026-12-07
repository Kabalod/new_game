class_name HeroData
extends UnitData
## Hero parameters on top of UnitData: attributes, mana, levels and abilities.
## max_health, attack_damage, armor and health_regen from UnitData are the BASE values;
## attributes are added on top (see Hero).

enum Attribute { STRENGTH, AGILITY, INTELLIGENCE }

## The primary attribute also adds attack damage.
@export var primary_attribute: Attribute = Attribute.STRENGTH
## Color of the hero's details (nose, blade), to tell heroes of one side apart.
@export var accent_color: Color = Color(0.95, 0.85, 0.2)

@export_group("Attributes")
@export var base_strength: float = 22.0
@export var strength_per_level: float = 2.7
@export var base_agility: float = 14.0
@export var agility_per_level: float = 1.5
@export var base_intelligence: float = 16.0
@export var intelligence_per_level: float = 1.8

@export_group("Attribute bonuses")
@export var health_per_strength: float = 25.0
@export var health_regen_per_strength: float = 0.05
@export var armor_per_agility: float = 0.3
## +2% attack speed per point of agility.
@export var attack_speed_per_agility: float = 0.02
@export var mana_per_intelligence: float = 15.0
@export var mana_regen_per_intelligence: float = 0.05
@export var damage_per_primary: float = 1.0

@export_group("Mana")
@export var base_mana: float = 0.0
@export var base_mana_regen: float = 0.01

@export_group("Leveling")
@export_range(1, 100) var max_level: int = 10
## Experience needed to go from level 1 to 2.
@export var xp_first_level: float = 200.0
## Each next level needs this much more than the previous one.
@export var xp_step: float = 100.0
@export var skill_points_at_start: int = 1
@export var skill_points_per_level: int = 1

## Abilities in slot order: Q, W, E, R.
@export var abilities: Array[AbilityData] = []
