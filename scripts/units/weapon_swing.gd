class_name WeaponSwing
extends Node3D
## Weapon in the unit's hand that shows the attack cycle:
##   windup    → slowly pulls back (as long as the windup lasts);
##   hit       → snaps forward fast (damage happens here);
##   backswing → returns to rest;
##   cancel    → drops straight back to rest (the hit never happened).
## Put it under the unit's Visual node: the weapon then grows, fades and dies with the body.
## Poses are angles in degrees and offsets in meters from where the node stands in the scene.

@export_group("Poses")
@export var rest_rotation: Vector3 = Vector3(-50.0, 0.0, 0.0)
@export var windup_rotation: Vector3 = Vector3(40.0, 0.0, 0.0)
@export var strike_rotation: Vector3 = Vector3(-120.0, 0.0, 0.0)
@export var windup_offset: Vector3 = Vector3.ZERO
@export var strike_offset: Vector3 = Vector3.ZERO

@export_group("Timing")
## How long the snap forward at the hit takes, seconds.
@export_range(0.02, 0.5, 0.01) var strike_time: float = 0.08
## How long the drop back after a cancelled windup takes, seconds.
@export_range(0.02, 0.5, 0.01) var cancel_time: float = 0.12

@export_group("Extras")
## Shown only during the windup and grows with it (a nocked arrow, a magic glow).
@export var windup_only: Node3D
## Size of `windup_only` when the windup starts (it grows to full size by the hit).
@export_range(0.0, 1.0, 0.05) var windup_only_start_scale: float = 0.3

var _unit: Unit
var _rest_position: Vector3 = Vector3.ZERO
var _last_phase: Unit.AttackPhase = Unit.AttackPhase.NONE
var _tween: Tween


func _ready() -> void:
	_unit = owner as Unit
	_rest_position = position
	_apply_pose(rest_rotation, Vector3.ZERO)
	_set_extra(false, 0.0)
	if _unit != null:
		_unit.attack_phase_changed.connect(_on_attack_phase_changed)


func _on_attack_phase_changed(phase: Unit.AttackPhase) -> void:
	var previous: Unit.AttackPhase = _last_phase
	_last_phase = phase
	match phase:
		Unit.AttackPhase.WINDUP:
			_play_windup()
		Unit.AttackPhase.BACKSWING:
			_play_strike()
		Unit.AttackPhase.NONE:
			if previous == Unit.AttackPhase.WINDUP:
				_play_cancel()
			else:
				_play_back_to_rest(cancel_time)


func _play_windup() -> void:
	var time: float = maxf(_unit.data.attack_point / _unit.get_attack_speed(), 0.01)
	_set_extra(true, windup_only_start_scale)
	_restart_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween_pose(windup_rotation, windup_offset, time)
	if windup_only != null:
		_tween.parallel().tween_property(windup_only, "scale", Vector3.ONE, time)


## The hit: snap forward, then slowly come back to rest over the backswing.
func _play_strike() -> void:
	_set_extra(false, 0.0)
	var back_time: float = maxf(_unit.data.attack_backswing / _unit.get_attack_speed(), strike_time)
	_restart_tween()
	_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween_pose(strike_rotation, strike_offset, strike_time)
	_tween.chain().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween_pose(rest_rotation, Vector3.ZERO, back_time)


## Cancelled windup: the weapon drops back at once, with a little bounce.
func _play_cancel() -> void:
	_set_extra(false, 0.0)
	_restart_tween()
	_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween_pose(rest_rotation, Vector3.ZERO, cancel_time)


func _play_back_to_rest(time: float) -> void:
	_set_extra(false, 0.0)
	_restart_tween()
	_tween_pose(rest_rotation, Vector3.ZERO, time)


func _restart_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()


func _tween_pose(rotation_degrees_to: Vector3, offset: Vector3, time: float) -> void:
	_tween.tween_property(self, "rotation_degrees", rotation_degrees_to, time)
	_tween.parallel().tween_property(self, "position", _rest_position + offset, time)


func _apply_pose(rotation_degrees_to: Vector3, offset: Vector3) -> void:
	rotation_degrees = rotation_degrees_to
	position = _rest_position + offset


func _set_extra(visible_now: bool, start_scale: float) -> void:
	if windup_only == null:
		return
	windup_only.visible = visible_now
	if visible_now:
		windup_only.scale = Vector3.ONE * start_scale
