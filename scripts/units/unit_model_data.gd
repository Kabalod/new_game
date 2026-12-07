class_name UnitModelData
extends Resource
## A 3D model with animations for a unit (UnitData.model). One model file (for example a KayKit
## character) serves many unit kinds: each kind hides the parts it doesn't carry, can put extra
## items in the hands and picks its own animations. Applied by UnitModel.

## The model (.glb / .gltf) with an AnimationPlayer inside.
@export var scene: PackedScene
## Size of the model in the game (KayKit characters are about 2.2 m tall at 1.0).
@export_range(0.1, 5.0, 0.01) var scale: float = 0.8
## Turn of the model around Y, degrees (glTF models look to +Z, units walk to −Z).
@export_range(-180.0, 180.0, 1.0) var turn_degrees: float = 180.0
## Names of the model's parts to hide (weapons and shields this kind doesn't use).
@export var hidden_parts: PackedStringArray = []
## Extra items put in the hands (models of separate weapon files), may be empty.
@export var right_hand: PackedScene
@export var left_hand: PackedScene
## Bones the hand items hang on.
@export var right_hand_bone: StringName = &"handslot.r"
@export var left_hand_bone: StringName = &"handslot.l"

@export_group("Animations")
@export var anim_idle: StringName = &"Idle"
@export var anim_move: StringName = &"Running_A"
@export var anim_attack: StringName = &"1H_Melee_Attack_Chop"
@export var anim_cast: StringName = &"Spellcast_Shoot"
@export var anim_death: StringName = &"Death_A"
## Played instead of idle while the unit works (the builder at a site).
@export var anim_work: StringName = &"1H_Melee_Attack_Chop"
## The move animation plays at normal speed when the unit walks this fast, m/s.
@export_range(0.5, 20.0, 0.1) var move_anim_speed: float = 4.5
