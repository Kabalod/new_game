class_name Hero
extends Unit
## The player's hero: attributes (strength, agility, intelligence), mana, experience,
## levels and four abilities (Q, W, E, R). Numbers come from HeroData.

signal mana_changed(current: float, maximum: float)
signal experience_changed(experience: float, needed: float, level: int)
signal leveled_up(level: int)
## Ability levels, skill points or cooldown readiness changed.
signal abilities_changed
signal ability_cast(index: int)
## Items were added, used up or moved.
signal inventory_changed

const INVENTORY_SIZE: int = 6

var level: int = 1
## Experience gathered on the current level.
var experience: float = 0.0
var skill_points: int = 0
var mana: float = 0.0
## Learned level of each ability (0 = not learned), in slot order.
var ability_levels: Array[int] = []

## Inventory slots (null = empty) and charges of consumables in them.
var items: Array[ItemData] = []
var item_charges: Array[int] = []

var _cooldowns: Array[float] = []
var _hero_data: HeroData


func _ready() -> void:
	_hero_data = data as HeroData
	assert(_hero_data != null, "Hero '%s' needs HeroData, not plain UnitData" % name)
	skill_points = _hero_data.skill_points_at_start
	items.resize(INVENTORY_SIZE)
	item_charges.resize(INVENTORY_SIZE)
	for i: int in _hero_data.abilities.size():
		ability_levels.append(0)
		_cooldowns.append(0.0)
	super._ready()
	mana = get_max_mana()
	mana_changed.emit(mana, get_max_mana())
	killed_unit.connect(_on_killed_unit)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_dead:
		return
	if mana < get_max_mana():
		_set_mana(mana + get_mana_regen() * delta)
	for i: int in _cooldowns.size():
		if _cooldowns[i] > 0.0:
			_cooldowns[i] = maxf(0.0, _cooldowns[i] - delta)
			if _cooldowns[i] == 0.0:
				abilities_changed.emit()


# --- Attributes -------------------------------------------------------------

func get_strength() -> int:
	return floori(_hero_data.base_strength + _hero_data.strength_per_level * (level - 1)) + int(_item_total(&"bonus_strength")) + _passive_attributes()


func get_agility() -> int:
	return floori(_hero_data.base_agility + _hero_data.agility_per_level * (level - 1)) + int(_item_total(&"bonus_agility")) + _passive_attributes()


func get_intelligence() -> int:
	return floori(_hero_data.base_intelligence + _hero_data.intelligence_per_level * (level - 1)) + int(_item_total(&"bonus_intelligence")) + _passive_attributes()


## Bonus to all attributes from learned passive abilities.
func _passive_attributes() -> int:
	var total: int = 0
	for i: int in ability_levels.size():
		total += _hero_data.abilities[i].passive_all_attributes * ability_levels[i]
	return total


func get_primary_attribute_value() -> int:
	match _hero_data.primary_attribute:
		HeroData.Attribute.AGILITY:
			return get_agility()
		HeroData.Attribute.INTELLIGENCE:
			return get_intelligence()
	return get_strength()


func get_primary_attribute() -> HeroData.Attribute:
	return _hero_data.primary_attribute


func get_max_health() -> float:
	return super.get_max_health() + get_strength() * _hero_data.health_per_strength + _item_total(&"bonus_max_health")


func get_health_regen() -> float:
	return super.get_health_regen() + get_strength() * _hero_data.health_regen_per_strength + _item_total(&"bonus_health_regen")


func get_attack_damage() -> float:
	return super.get_attack_damage() + get_primary_attribute_value() * _hero_data.damage_per_primary + _item_total(&"bonus_damage")


func get_armor() -> float:
	return super.get_armor() + get_agility() * _hero_data.armor_per_agility + _item_total(&"bonus_armor")


func get_attack_speed() -> float:
	return super.get_attack_speed() + get_agility() * _hero_data.attack_speed_per_agility + _item_total(&"bonus_attack_speed")


func get_move_speed() -> float:
	return super.get_move_speed() + _item_total(&"bonus_move_speed")


func get_max_mana() -> float:
	return _hero_data.base_mana + get_intelligence() * _hero_data.mana_per_intelligence + _item_total(&"bonus_max_mana")


func get_mana_regen() -> float:
	return _hero_data.base_mana_regen + get_intelligence() * _hero_data.mana_regen_per_intelligence + _item_total(&"bonus_mana_regen")


# --- Inventory --------------------------------------------------------------

func has_free_item_slot() -> bool:
	return items.has(null)


## A stacking item (max_stack > 1) goes onto its stack while it isn't full; others need a free slot.
func can_add_item(item: ItemData) -> bool:
	if item.max_stack > 1 and items.has(item):
		return item_charges[items.find(item)] + item.charges <= item.max_stack
	return has_free_item_slot()


## How many of `item` the hero carries (charges of a stack, or 1 per slot).
func count_item(item: ItemData) -> int:
	var total: int = 0
	for slot: int in items.size():
		if items[slot] == item:
			total += maxi(1, item_charges[slot])
	return total


## Puts the item into the first free slot; returns false if the inventory is full.
func add_item(item: ItemData) -> bool:
	if not can_add_item(item):
		return false
	if item.max_stack > 1 and items.has(item):
		var stack: int = items.find(item)
		_change_items(func() -> void: item_charges[stack] += item.charges)
		return true
	var slot: int = items.find(null)
	_change_items(func() -> void:
		items[slot] = item
		item_charges[slot] = item.charges if item.is_consumable else 0)
	return true


## Uses a consumable in `slot` (potions). Returns whether something happened.
func use_item(slot: int) -> bool:
	if is_dead or slot < 0 or slot >= items.size():
		return false
	var item: ItemData = items[slot]
	if item == null or not item.is_consumable:
		return false
	heal(item.heal_amount)
	_set_mana(mana + item.mana_amount)
	if item.invulnerable_time > 0.0:
		var shield := UnitBuff.new(&"potion_invulnerable", item.invulnerable_time)
		shield.invulnerable = true
		add_buff(shield)
		InvulnerableShell.show_on(self, item.invulnerable_time)
	if item.invisible_time > 0.0:
		var cloak := UnitBuff.new(GhostWalk.BUFF_ID, item.invisible_time)
		cloak.invisible = true
		cloak.breaks_on_attack = true
		add_buff(cloak)
		GhostWalk.start(self)
	_change_items(func() -> void:
		item_charges[slot] -= 1
		if item_charges[slot] <= 0:
			items[slot] = null)
	return true


## Applies a change to the inventory, keeping missing health/mana the same if maximums change.
func _change_items(change: Callable) -> void:
	var old_max_health: float = get_max_health()
	var old_max_mana: float = get_max_mana()
	change.call()
	_on_max_health_changed(old_max_health)
	var new_max_mana: float = get_max_mana()
	_set_mana(minf(mana + maxf(0.0, new_max_mana - old_max_mana), new_max_mana), true)
	inventory_changed.emit()
	stats_changed.emit()


func _item_total(property: StringName) -> float:
	var total: float = 0.0
	for item: ItemData in items:
		if item != null:
			total += float(item.get(property))
	return total


# --- Experience and levels --------------------------------------------------

## Experience needed to go from the current level to the next.
func get_experience_needed() -> float:
	return _hero_data.xp_first_level + _hero_data.xp_step * (level - 1)


func is_max_level() -> bool:
	return level >= _hero_data.max_level


func gain_experience(amount: float) -> void:
	if is_dead or is_max_level() or amount <= 0.0:
		return
	experience += amount
	while not is_max_level() and experience >= get_experience_needed():
		experience -= get_experience_needed()
		_level_up()
	if is_max_level():
		experience = 0.0
	experience_changed.emit(experience, get_experience_needed(), level)


func _level_up() -> void:
	var old_max_health: float = get_max_health()
	var old_max_mana: float = get_max_mana()
	level += 1
	skill_points += _hero_data.skill_points_per_level
	_on_max_health_changed(old_max_health)
	_set_mana(mana + get_max_mana() - old_max_mana, true)
	leveled_up.emit(level)
	stats_changed.emit()
	abilities_changed.emit()


func _on_killed_unit(victim: Unit) -> void:
	gain_experience(victim.data.xp_reward)


# --- Abilities --------------------------------------------------------------

func get_ability(index: int) -> AbilityData:
	return _hero_data.abilities[index]


func get_ability_count() -> int:
	return _hero_data.abilities.size()


func get_cooldown_left(index: int) -> float:
	return _cooldowns[index]


## Whether a skill point can go into this ability right now.
func can_learn_ability(index: int) -> bool:
	if is_dead or skill_points <= 0:
		return false
	var ability: AbilityData = get_ability(index)
	var next_level: int = ability_levels[index] + 1
	if next_level > ability.get_max_level():
		return false
	return level >= ability.get_required_hero_level(next_level)


func learn_ability(index: int) -> bool:
	if not can_learn_ability(index):
		return false
	var old_max_health: float = get_max_health()
	var old_max_mana: float = get_max_mana()
	ability_levels[index] += 1
	skill_points -= 1
	if get_ability(index).is_passive():
		_on_max_health_changed(old_max_health)
		_set_mana(mana + get_max_mana() - old_max_mana, true)
		stats_changed.emit()
	abilities_changed.emit()
	return true


## Brings back the level, experience and learned abilities a hero had (bought again after
## dying, in the "Битва баз" mode), with full health and mana. Call after it is in the scene.
func restore_progress(saved: Dictionary) -> void:
	level = int(saved.level)
	experience = float(saved.experience)
	skill_points = int(saved.skill_points)
	var levels: Array = saved.ability_levels
	for i: int in mini(levels.size(), ability_levels.size()):
		ability_levels[i] = int(levels[i])
	if saved.has("items"):
		items.assign(saved.items)
		item_charges.assign(saved.item_charges)
		inventory_changed.emit()
	health = get_max_health()
	health_changed.emit(health, get_max_health())
	_set_mana(get_max_mana(), true)
	experience_changed.emit(experience, get_experience_needed(), level)
	stats_changed.emit()
	abilities_changed.emit()


func save_progress() -> Dictionary:
	return {"level": level, "experience": experience, "skill_points": skill_points,
		"ability_levels": ability_levels.duplicate(), "items": items.duplicate(), "item_charges": item_charges.duplicate()}


## Why the ability can't be cast now ("" = it can).
func get_cast_problem(index: int) -> String:
	if is_dead:
		return "Герой мёртв"
	if get_ability(index).is_passive():
		return "Пассивный навык, действует всегда"
	if ability_levels[index] == 0:
		return "Навык не изучен"
	if _cooldowns[index] > 0.0:
		return "Навык перезаряжается"
	if mana < get_ability(index).get_mana_cost(ability_levels[index]):
		return "Не хватает маны"
	if get_ability(index).effect != null:
		return get_ability(index).effect.get_cast_problem(self)
	return ""


func cast_ability(index: int) -> bool:
	if get_cast_problem(index) != "":
		return false
	var ability: AbilityData = get_ability(index)
	var ability_level: int = ability_levels[index]
	_set_mana(mana - ability.get_mana_cost(ability_level))
	_cooldowns[index] = ability.get_cooldown(ability_level)
	# A cast interrupts a swing in progress but keeps the current order.
	_cancel_attack()
	break_stealth()
	play_cast_animation(ability.cast_animation)
	if ability.effect != null:
		ability.effect.apply(self, ability_level)
	if ability.cast_effect != null:
		var burst: Node3D = ability.cast_effect.instantiate()
		burst.set("color", ability.icon_color)
		get_parent().add_child(burst)
		burst.global_position = global_position
	ability_cast.emit(index)
	abilities_changed.emit()
	return true


func _set_mana(value: float, always_emit: bool = false) -> void:
	var clamped: float = clampf(value, 0.0, get_max_mana())
	if clamped == mana and not always_emit:
		return
	mana = clamped
	mana_changed.emit(mana, get_max_mana())
