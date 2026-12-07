class_name BuilderItems
extends Node
## Child of the builder of the "Битва баз" mode: makes the items in LaneSide.items work.
##   Wand: shoots the nearest enemy in range, like a tower, walking or building. Wands stack:
##     each one shoots on its own, at a different enemy when there are several.
##   Auras: every PULSE seconds allies around the builder get a short buff (speed, life steal).
##     The same aura twice works once.

const PULSE: float = 0.25
## Aura buffs last a bit longer than a pulse, so they don't flicker.
const AURA_TIME: float = 0.6
const SPEED_BUFF: StringName = &"item_speed_aura"
const LIFE_STEAL_BUFF: StringName = &"item_life_steal_aura"

var side: LaneSide

var _unit: Unit
var _pulse_left: float = 0.0
## Per inventory slot: seconds until that wand shoots again, and its target.
var _shot_left: Dictionary = {}
var _wand_targets: Dictionary = {}


func _ready() -> void:
	_unit = get_parent() as Unit
	assert(_unit != null and side != null, "BuilderItems needs a Unit parent and a side")


func _physics_process(delta: float) -> void:
	for slot: int in side.items.size():
		var item: LaneItemData = side.items[slot]
		if item == null or item.kind != LaneItemData.Kind.WAND:
			_shot_left.erase(slot)
			_wand_targets.erase(slot)
			continue
		var left: float = float(_shot_left.get(slot, 0.0)) - delta
		_shot_left[slot] = left
		if left <= 0.0:
			_shoot(slot, item)
	_pulse_left -= delta
	if _pulse_left > 0.0:
		return
	_pulse_left = PULSE
	var speed: LaneItemData = _first(LaneItemData.Kind.SPEED_AURA)
	var life_steal: LaneItemData = _first(LaneItemData.Kind.LIFE_STEAL_AURA)
	if speed == null and life_steal == null:
		return
	var reach: float = maxf(speed.radius if speed else 0.0, life_steal.radius if life_steal else 0.0)
	var here: Vector3 = _unit.global_position
	for ally: Unit in UnitGrid.units_near(get_tree(), here, reach):
		if ally.is_dead or ally.team != _unit.team or ally is LaneBuilding or ally == _unit:
			continue
		var distance: float = UnitMover.flat_distance(here, ally.global_position)
		if speed != null and distance <= speed.radius:
			_give(ally, SPEED_BUFF, &"move_speed_bonus", speed.value)
		if life_steal != null and distance <= life_steal.radius \
				and LaneForge.class_of(ally.data) != &"siege":
			_give(ally, LIFE_STEAL_BUFF, &"life_steal", life_steal.value)


func _first(kind: LaneItemData.Kind) -> LaneItemData:
	for item: LaneItemData in side.items:
		if item != null and item.kind == kind:
			return item
	return null


func _give(ally: Unit, id: StringName, property: StringName, value: float) -> void:
	if ally.extend_buff(id, AURA_TIME):
		return
	var buff := UnitBuff.new(id, AURA_TIME)
	buff.set(property, value)
	ally.add_buff(buff)


## One wand's shot: at the nearest enemy in range that no other wand is aiming at (if all of
## them are, the nearest one).
func _shoot(slot: int, wand: LaneItemData) -> void:
	var here: Vector3 = _unit.global_position
	var taken: Array = []
	for other_slot: int in _wand_targets:
		if other_slot != slot:
			taken.append(_wand_targets[other_slot])
	var best: Unit = null
	var best_gap: float = INF
	var best_free: bool = false
	for other: Unit in UnitGrid.units_near(get_tree(), here, wand.attack_range + _unit.data.body_radius):
		if other.is_dead or not _unit.is_hostile_to(other) or other.is_invisible() or other.is_invulnerable():
			continue
		var gap: float = _unit.edge_distance_to(other)
		if gap > wand.attack_range:
			continue
		var free: bool = not taken.has(other)
		if (free and not best_free) or (free == best_free and gap < best_gap):
			best = other
			best_gap = gap
			best_free = free
	if best == null:
		_shot_left[slot] = PULSE  # look again soon
		_wand_targets.erase(slot)
		return
	_shot_left[slot] = wand.cooldown
	_wand_targets[slot] = best
	if wand.projectile_scene == null:
		best.take_damage(wand.damage, _unit, wand.magic)
		return
	var projectile: Projectile = wand.projectile_scene.instantiate()
	_unit.get_parent().add_child(projectile)
	projectile.launch(_unit, best, wand.damage, wand.projectile_speed, wand.magic)
