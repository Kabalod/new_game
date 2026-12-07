class_name LaneHud
extends CanvasLayer
## Screen of the "Битва баз" mode, built in code:
## top bar (resources), big wave timer in the middle at the top, hero cards top left (LaneHeroPanels),
## and the bottom bar like in WC3: the minimap on the left, the selection in the middle (squad
## portraits, info, the builder's slots or the hero's bag) and the command card on the right
## (square buttons: abilities, "Построить", upgrades, the castle shop…). Faction choice at the
## start, win/lose screen.
## It only shows things and reports button presses with signals; LaneMatch does the rest.

signal faction_chosen(index: int)
signal build_pressed(index: int)
signal upgrade_pressed
signal restart_pressed
signal menu_pressed
## Test button: gold for both players.
signal gold_cheat_pressed
signal sell_pressed
signal nuke_pressed
## The "Строитель" button (nothing selected) / a point on the minimap.
signal select_builder_pressed
signal minimap_clicked(point: Vector3)
## An inventory slot of the builder was clicked / an item bought at the castle.
signal item_slot_pressed(slot: int)
signal buy_item_pressed(item: LaneItemData)
## The hero: bought at the castle; ability cast / learned by its button.
signal buy_hero_pressed(index: int)
signal hero_ability_pressed(index: int)
signal hero_learn_pressed(index: int)
signal hero_auto_pressed
signal hero_stop_pressed
## A potion bought at the castle for hero `hero_index` / a slot of the active hero's bag clicked.
signal buy_potion_pressed(item: ItemData, hero_index: int)
signal hero_item_pressed(slot: int)
## A hero card (top left) / a portrait in the squad window was clicked.
signal hero_card_pressed(index: int)
signal squad_member_pressed(hero: Hero)
## Forge improvement chosen (class of troops and stat, see LaneForge).
signal research_pressed(troop_class: StringName, stat: StringName)
## Bank: action is &"income", &"sell" or &"buy"; kind is the resource for trade.
signal bank_pressed(action: StringName, kind: StringName)

## How often the texts are refreshed, seconds.
const REFRESH_TIME: float = 0.2
const MESSAGE_TIME: float = 2.5
const FONT_SIZE: int = 16
## Command card: 4 × 3 square buttons.
const CARD_COLUMNS: int = 4
const CARD_BUTTON: Vector2 = Vector2(64, 58)
const MINIMAP_SIZE: Vector2 = Vector2(240, 60)
const INFO_MIN_WIDTH: float = 300.0
## Menus of the command card.
const MENU_ROOT: StringName = &""
const MENU_BUILD: StringName = &"build"
const MENU_ECONOMY: StringName = &"economy"
const MENU_LEARN: StringName = &"learn"
const MENU_HEROES: StringName = &"heroes"
const MENU_SHOP: StringName = &"shop"
const MENU_FORGE: StringName = &"forge"
## Gold the test button gives to each player.
const CHEAT_GOLD: int = 2000
## And this much wood, stone and food.
const CHEAT_RESOURCE: int = 500

var _side: LaneSide
var _selected: Unit = null
var _wave_number: int = 0
var _wave_time_left: float = 0.0
var _refresh_left: float = 0.0
var _message_left: float = 0.0

var _top_label: Label
var _wave_label: Label
var _icons: BuildIcons
var _message_label: Label
var _bottom: Control
## Command card buttons: [{button, text: Callable, enabled: Callable, dim: Callable}].
var _service_grid: GridContainer
var _service_entries: Array[Dictionary] = []
var _service_of: Unit = null
## What the card shows now: the selection, its open menu, and the forge class.
var _card_key: String = ""
var _card_menu: StringName = MENU_ROOT
## Forge menu: the class of troops being looked at.
var _forge_class: StringName = &""
var _group: Array[LaneBuilding] = []
## Pictures of the build list entries (index as in FactionData.get_build_list()).
var _build_icons: Array[Texture2D] = []
var _info_label: Label
var _center_column: VBoxContainer
var _minimap: LaneMinimap
## Set by LaneMatch: true while the player is placing a building or aiming (Esc cancels that first).
var is_busy_aiming: Callable = func() -> bool: return false
## The builder's inventory slots and the one being moved (−1 = none).
var _slot_row: HBoxContainer
var _slot_buttons: Array[Button] = []
var _held_slot: int = -1

const SLOT_SIZE: Vector2 = Vector2(62, 34)
var _hero_panels: LaneHeroPanels
var _auto_button: Button
## The active hero's bag (6 slots), under its abilities.
var _bag_row: HBoxContainer
var _bag_buttons: Array[Button] = []
## The text above the bottom panel ("Этот персонаж не может купить предмет").
var _notice_label: Label
var _notice_left: float = 0.0

const NOTICE_TIME: float = 2.5
const CANT_BUY_TEXT: String = "Этот персонаж не может купить предмет"
const NO_BUYER_TEXT: String = "У замка никого нет: выберите строителя или героя и ПКМ по замку"
var _choice_overlay: Control
var _choice_list: VBoxContainer
var _end_overlay: Control
var _end_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_icons = BuildIcons.new()
	_icons.name = "BuildIcons"
	add_child(_icons)
	_build_top_bar()
	_build_bottom()
	_hero_panels = LaneHeroPanels.new()
	_hero_panels.name = "HeroPanels"
	add_child(_hero_panels)
	_hero_panels.hero_card_pressed.connect(func(index: int) -> void: hero_card_pressed.emit(index))
	_hero_panels.squad_member_pressed.connect(func(hero: Hero) -> void: squad_member_pressed.emit(hero))
	_hero_panels.squad_builder_pressed.connect(func() -> void: select_builder_pressed.emit())
	_notice_label = Label.new()
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_label.add_theme_font_size_override("font_size", 18)
	_notice_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	_notice_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_notice_label.add_theme_constant_override("outline_size", 6)
	_notice_label.visible = false
	add_child(_notice_label)
	_build_choice_overlay()
	_build_end_overlay()
	_bottom.visible = false
	_end_overlay.visible = false


# --- Called by LaneMatch ----------------------------------------------------

func show_faction_choice(factions: Array[FactionData]) -> void:
	for child: Node in _choice_list.get_children():
		child.queue_free()
	for i: int in factions.size():
		var faction: FactionData = factions[i]
		var button := _make_button("%s\n%s" % [faction.display_name, faction.description])
		button.custom_minimum_size = Vector2(460, 90)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(func() -> void: faction_chosen.emit(i))
		_choice_list.add_child(button)
	_choice_overlay.visible = true


func set_player_side(side: LaneSide) -> void:
	_side = side
	_choice_overlay.visible = false
	_bottom.visible = true
	_build_icons.clear()
	for building: BuildingData in side.faction.get_build_list():
		_build_icons.append(_icons.make_icon(building, side))
	for button: Button in _slot_buttons:
		button.queue_free()
	_slot_buttons.clear()
	for slot: int in side.rules.item_slots:
		var button := _make_button("")
		button.add_theme_font_size_override("font_size", 10)
		button.custom_minimum_size = SLOT_SIZE
		button.clip_text = true
		button.pressed.connect(func() -> void: item_slot_pressed.emit(slot))
		_slot_row.add_child(button)
		_slot_buttons.append(button)
	_hero_panels.setup(side, _icons, _bottom)
	_hero_panels.dock_squad(_center_column, 0)
	if not side.items_changed.is_connected(_refresh_slots):
		side.items_changed.connect(_refresh_slots)
	_refresh_slots()
	_refresh()


## The selected heroes (LaneController.squad_changed): the squad window and the active hero.
func show_squad(squad: Array[Hero], active: Hero, with_builder: bool = false) -> void:
	_hero_panels.show_squad(squad, active, with_builder)


## The selection frame being dragged (zero size = none).
func show_frame(rect: Rect2) -> void:
	_hero_panels.show_frame(rect)


## The item being moved (highlighted slot), from LaneController.held_item_changed.
func show_held_item(slot: int) -> void:
	_held_slot = slot
	_refresh_slots()


func _refresh_slots() -> void:
	if _side == null:
		return
	for slot: int in _slot_buttons.size():
		var button: Button = _slot_buttons[slot]
		var item: LaneItemData = _side.items[slot] if slot < _side.items.size() else null
		button.text = "—" if item == null else item.short_name
		button.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5) if item == null else item.color.lightened(0.3))
		button.modulate = Color(1.6, 1.6, 0.8) if slot == _held_slot else Color.WHITE
		button.tooltip_text = "Пустой слот строителя. Предметы покупаются в замке." if item == null else \
			"%s\n%s\nЩелчок — взять: потом щелчок по своему замку продаёт за %dз, по земле — строитель выбросит его в сундук." % [
			item.display_name, item.description, _side.get_item_sell_price(item)]


func set_wave(number: int, time_left: float) -> void:
	_wave_number = number
	_wave_time_left = time_left


func show_selection(unit: Unit) -> void:
	if unit != _selected:
		_card_menu = MENU_ROOT
		_forge_class = &""
	_selected = unit
	_rebuild_service(true)
	_refresh()


## The minimap: the map's forest, both sides and the camera (called by LaneMatch at the start).
func setup_minimap(forest: Array[Rect2], sides: Array[LaneSide], camera: CameraRig) -> void:
	_minimap.setup(forest, sides, camera)


## Double-click selection: all these buildings act together.
func show_group(group: Array[LaneBuilding]) -> void:
	_group = group.duplicate()
	_refresh()


func show_message(text: String) -> void:
	_message_label.text = text
	_message_label.visible = true
	_message_left = MESSAGE_TIME


func show_end(won: bool) -> void:
	_end_label.text = "Победа!" if won else "Поражение"
	_end_label.add_theme_color_override("font_color",
		Color(1.0, 0.85, 0.3) if won else Color(1.0, 0.4, 0.35))
	_end_overlay.visible = true


func _input(event: InputEvent) -> void:
	# Before Esc-to-menu: Esc first closes an open menu of the command card.
	if event.is_action_pressed("cancel") and not is_busy_aiming.call() and close_card_menu():
		get_viewport().set_input_as_handled()


# --- Refresh ----------------------------------------------------------------

func _process(delta: float) -> void:
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_message_label.visible = false
	if _notice_left > 0.0:
		_notice_left -= delta
		_notice_label.visible = _notice_left > 0.0
		var label_size: Vector2 = _notice_label.get_combined_minimum_size()
		_notice_label.size = label_size
		_notice_label.position = Vector2((get_viewport().get_visible_rect().size.x - label_size.x) * 0.5,
			_bottom.position.y - label_size.y - 6.0)
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_TIME
		_refresh()


func _refresh() -> void:
	if _side == null:
		return
	_wave_label.text = "%s через %d" % ["Первая волна" if _wave_number == 0 else "Волна %d" % (_wave_number + 1),
		ceili(_wave_time_left)]
	_top_label.text = ("Золото %d +%d · Дерево %d +%d · Камень %d +%d · Еда %d +%d (войскам −%d)   |   "
		+ "Постройки %d/%d · Башни %d/%d · Войска %d · Строитель: %s") % [
		_side.gold, _side.get_income(&"gold"), _side.wood, _side.get_income(&"wood"),
		_side.stone, _side.get_income(&"stone"), _side.food, _side.get_income(&"food"), _side.get_food_need(),
		_side.get_building_count(), _side.rules.max_buildings,
		_side.get_tower_count(), _side.rules.max_towers, _side.get_alive_troops(),
		("занят, строек %d" % _side.get_sites().size()) if not _side.get_sites().is_empty() else "свободен"]
	if _card_key != _make_card_key():
		_rebuild_service(true)
	for entry: Dictionary in _service_entries:
		var button: Button = entry.button
		button.text = (entry.text as Callable).call()
		button.disabled = not (entry.enabled as Callable).call()
		var dim: Callable = entry.dim
		button.modulate = Color(1.0, 1.0, 1.0, 0.45) if dim.is_valid() and dim.call() else Color.WHITE
	_refresh_info()


func _refresh_info() -> void:
	if _selected == null or not is_instance_valid(_selected) or _selected.is_dead:
		_selected = null
		_info_label.text = "Ничего не выбрано.\nСтроитель (B или кнопка справа) строит здания: «Построить» и «Хозяйство». Замок — герои, лавка, ядерный удар. F1–F3: герои, рамка ЛКМ: отряд героев. Миникарта слева: щелчок двигает камеру."
		_slot_row.visible = false
		_bag_row.visible = false
		return
	var building: LaneBuilding = _selected as LaneBuilding
	var hero: Hero = _selected as Hero
	var own_hero: bool = hero != null and _side.heroes.has(hero)
	_slot_row.visible = _selected == _side.builder
	_refresh_bag(hero if own_hero else null)
	if building != null:
		var group_size: int = _group.filter(func(b: LaneBuilding) -> bool:
			return is_instance_valid(b) and not b.is_dead).size()
		_info_label.text = _building_info(building)
		if group_size > 1:
			_info_label.text = "Выбрано: %s ×%d — улучшение и продажа для всех\n%s" % [
				building.building.display_name, group_size, _info_label.text]
	elif hero != null:
		_info_label.text = _hero_info(hero)
	elif _selected == _side.builder:
		_info_label.text = "Строитель (ваш): бессмертен, враги его не замечают. Строит здания в том порядке, в каком их поставили; за линию башен не ходит.\nПКМ — идти и стоять там (новая постройка снова отправит строить), ПКМ по замку — к лавке. «Построить», «Хозяйство», «Лавка» — справа. Слоты ниже — его предметы."
	else:
		_info_label.text = _trooper_info(_selected)


func _building_info(building: LaneBuilding) -> String:
	var data: BuildingData = building.building
	var owner_text: String = "ваше" if building.team == _side.team else "враг"
	var lines: PackedStringArray = []
	if building.is_castle:
		lines.append("%s (%s). Падёт замок — партия проиграна." % [data.display_name, owner_text])
		lines.append("Ядерный удар (N): круг радиусом %.0f м, через %.1f с все юниты в нём гибнут (свои тоже), здания целы. Бить можно куда угодно, кроме базы противника. Перезарядка %d с." % [
			_side.rules.nuke_radius, _side.rules.nuke_delay, roundi(_side.rules.nuke_cooldown)])
	else:
		lines.append("%s (%s) · улучшений %d/%d" % [data.display_name, owner_text, building.level, data.get_max_level()])
		if not building.is_ready():
			var who: String = "строитель работает" if building.builder != null and is_instance_valid(building.builder) \
				and not building.builder.is_dead else "ждёт свободного строителя"
			lines.append("Строится: %d%% (%s), пока не работает" % [roundi(building.get_progress() * 100.0), who])
		elif building.is_upgrading():
			lines.append("Улучшается: %d%% — пока не выпускает войска" % roundi(building.get_progress() * 100.0))
	lines.append("Здоровье %d/%d · броня %.0f" % [roundi(building.health), roundi(building.get_max_health()), building.get_armor()])
	var produce: PackedStringArray = []
	for kind: StringName in LaneSide.RESOURCES:
		if building.get_income(kind) > 0:
			produce.append("+%d %s" % [building.get_income(kind), LaneSide.RESOURCE_NAMES[kind]])
	if not produce.is_empty():
		lines.append("Каждую волну: %s" % ", ".join(produce))
	if data.is_tower and not _mana_line(building).is_empty():
		lines.append(_mana_line(building))
	if data.is_tower:
		lines.append("Башня: урон %d, выстрел раз в %.1f с, дальность %.1f м" % [
			roundi(building.get_attack_damage()), data.stats.attack_cooldown, data.stats.attack_range])
		lines.append(_attack_kind(data.stats))
	if data.unit_data != null:
		lines.append("Выпускает: %s ×%d, еда %d за воина (+%d%% здоровья, +%d%% урона)" % [data.unit_data.display_name,
			data.units_per_wave, data.food_per_unit, roundi(building.get_troop_health_bonus() * 100.0),
			roundi(building.get_troop_damage_bonus() * 100.0)])
	for i: int in data.upgrades.size():
		var upgrade: BuildingUpgrade = data.upgrades[i]
		if upgrade.skill == null:
			continue
		var mark: String = "✓" if i < building.level else "%d." % (i + 1)
		var kind: String = "активный" if upgrade.skill.is_active() else "пассивный"
		lines.append("  %s %s (%s): %s" % [mark, upgrade.skill.display_name, kind, upgrade.skill.describe()])
	return "\n".join(lines)


## "Мана 40/100 (+1.5/с)" for a unit with mana, or "".
func _mana_line(unit: Unit) -> String:
	var pool: UnitMana = UnitMana.of(unit)
	if pool == null:
		return ""
	return "Мана %d/%d (+%.1f/с)" % [roundi(pool.mana), roundi(pool.max_mana), pool.get_regen()]


## The bag of the active hero: one button per slot ("Лечение ×3"), a click uses the potion.
func _refresh_bag(hero: Hero) -> void:
	_bag_row.visible = hero != null
	if hero == null:
		return
	for slot: int in _bag_buttons.size():
		var button: Button = _bag_buttons[slot]
		var item: ItemData = hero.items[slot] if slot < hero.items.size() else null
		if item == null:
			button.text = "—"
			button.tooltip_text = "Пустой слот сумки. Зелья покупаются в замке."
			button.disabled = true
			button.remove_theme_color_override("font_color")
			continue
		var charges: int = hero.item_charges[slot]
		button.text = "%s ×%d" % [item.short_name, charges] if item.is_consumable else item.short_name
		button.add_theme_color_override("font_color", item.icon_color.lightened(0.35))
		button.tooltip_text = "%s\n%s\nЩелчок — выпить." % [item.get_tooltip(), "Осталось: %d" % charges]
		button.disabled = not item.is_consumable


func _hero_info(hero: Hero) -> String:
	var lines: PackedStringArray = []
	var owner_text: String = "ваш" if hero.team == _side.team else "враг"
	var xp_text: String = "максимум" if hero.is_max_level() else "опыт %d/%d" % [roundi(hero.experience),
		roundi(hero.get_experience_needed())]
	lines.append("%s (%s) · уровень %d, %s · очков навыков %d" % [hero.data.display_name, owner_text, hero.level,
		xp_text, hero.skill_points])
	lines.append("Здоровье %d/%d · мана %d/%d · урон %d · броня %.1f" % [roundi(hero.health),
		roundi(hero.get_max_health()), roundi(hero.mana), roundi(hero.get_max_mana()),
		roundi(hero.get_attack_damage()), hero.get_armor()])
	lines.append("Сила %d · ловкость %d · разум %d" % [hero.get_strength(), hero.get_agility(), hero.get_intelligence()])
	if hero.team == _side.team:
		var brain: LaneHeroBrain = hero.get_node_or_null("LaneHeroBrain") as LaneHeroBrain
		if brain != null:
			lines.append("Автоуправление: %s" % (("вкл" + (", ведёт бой сам" if brain.active else "")) if brain.auto_enabled else "выкл"))
		lines.append("ПКМ: идти / атаковать (весь отряд). Q W E R: навыки, S: стоп.")
	return "\n".join(lines)


func _trooper_info(unit: Unit) -> String:
	var lines: PackedStringArray = []
	var owner_text: String = "ваш" if unit.team == _side.team else "враг"
	lines.append("%s (%s)" % [unit.data.display_name, owner_text])
	lines.append("Здоровье %d/%d · урон %d · броня %.0f · дальность %.1f м" % [roundi(unit.health),
		roundi(unit.get_max_health()), roundi(unit.get_attack_damage()), unit.get_armor(), unit.data.attack_range])
	lines.append(_attack_kind(unit.data))
	var mana_line: String = _mana_line(unit)
	if not mana_line.is_empty():
		lines.append(mana_line)
	var soldier: LaneSoldier = unit.get_node_or_null("LaneSoldier") as LaneSoldier
	if soldier != null:
		lines.append("Из здания: %s" % soldier.source_name)
		for skill: UnitSkill in soldier.skills:
			lines.append("  ✓ %s: %s" % [skill.display_name, skill.describe()])
	return "\n".join(lines)


func _building_tooltip(building: BuildingData) -> String:
	var text: String = "%s — %s, строится %d с\n%s" % [building.display_name, _cost_words(building.get_cost()),
		roundi(_side.rules.work_time(building.get_cost(), _side.rules.build_time_base, _side.rules.build_seconds_per_100)),
		building.description]
	var produce: PackedStringArray = []
	for kind: StringName in LaneSide.RESOURCES:
		if building.get_income(kind) > 0:
			produce.append("+%d %s" % [building.get_income(kind), LaneSide.RESOURCE_NAMES[kind]])
	if not produce.is_empty():
		text += "\nКаждую волну: %s" % ", ".join(produce)
	if building.unit_data != null:
		var unit: UnitData = building.unit_data
		text += "\nКаждую волну: %s ×%d (здоровье %d, урон %d), еда %d за воина" % [unit.display_name,
			building.units_per_wave, roundi(unit.max_health), roundi(unit.attack_damage), building.food_per_unit]
		text += "\n" + _attack_kind(unit)
	if building.is_tower:
		var stats: UnitData = building.stats
		text += "\nБашня: урон %d, выстрел раз в %.1f с, дальность %.1f м, здоровье %d" % [
			roundi(stats.attack_damage), stats.attack_cooldown, stats.attack_range, roundi(stats.max_health)]
		text += "\n" + _attack_kind(stats)
		text += "\nСтроится на линии у дороги, не больше %d. Улучшения усиливают саму башню." \
			% _side.rules.max_towers
		text += "\nБез здоровья засыпает: не стреляет, враги её не замечают и идут мимо; за %d с чинится и встаёт того же уровня." \
			% roundi(building.repair_time)
	for i: int in building.upgrades.size():
		var upgrade: BuildingUpgrade = building.upgrades[i]
		var what: String = upgrade.skill.display_name if upgrade.skill != null else ""
		var gains: String = _income_text(upgrade)
		if not gains.is_empty():
			what += (", " if not what.is_empty() else "") + gains
		text += "\nУлучшение %d (%s): %s" % [i + 1, LaneSide.cost_text(upgrade.get_cost()), what]
	return text


## "120 золота, 40 дерева" for a tooltip.
func _cost_words(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for kind: StringName in LaneSide.RESOURCES:
		if int(cost.get(kind, 0)) > 0:
			parts.append("%d %s" % [int(cost[kind]), LaneSide.RESOURCE_NAMES[kind]])
	return ", ".join(parts) if not parts.is_empty() else "даром"


## "доход +6 золота, +8 дерева" for what an upgrade adds every wave.
func _income_text(upgrade: BuildingUpgrade) -> String:
	var parts: PackedStringArray = []
	for kind: StringName in LaneSide.RESOURCES:
		if upgrade.get_income(kind) > 0:
			parts.append("+%d %s" % [upgrade.get_income(kind), LaneSide.RESOURCE_NAMES[kind]])
	return ("доход " + ", ".join(parts)) if not parts.is_empty() else ""


## "Летает · дальний бой: земля и воздух" and the like.
func _attack_kind(data: UnitData) -> String:
	var attack: String
	if data.projectile_scene == null:
		attack = "ближний бой: только по земле"
	elif data.hits_air:
		attack = "дальний бой: по земле и по воздуху"
	else:
		attack = "дальний бой: только по земле"
	if data.splash_radius > 0.0:
		attack += ", урон по площади (радиус %.1f м, к краю слабее)" % data.splash_radius
	if data.is_flying:
		return "Летает · " + attack
	return attack.left(1).to_upper() + attack.substr(1)


# --- Building the screen ----------------------------------------------------

func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_top_label = Label.new()
	_top_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_top_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_top_label)
	var cheat := _make_button("+%d золота и ресурсов обоим" % CHEAT_GOLD)
	cheat.tooltip_text = "Тестовая кнопка: даёт по %d золота и по %d дерева, камня и еды вам и компьютеру" % [
		CHEAT_GOLD, CHEAT_RESOURCE]
	cheat.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	cheat.offset_top = 36.0
	cheat.offset_right = -8.0
	cheat.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	cheat.pressed.connect(func() -> void: gold_cheat_pressed.emit())
	add_child(cheat)
	_wave_label = Label.new()
	_wave_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_wave_label.offset_top = 36.0
	_wave_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_label.add_theme_font_size_override("font_size", 30)
	_wave_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_wave_label.add_theme_constant_override("outline_size", 8)
	add_child(_wave_label)
	_message_label = Label.new()
	_message_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_message_label.offset_top = 80.0
	_message_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message_label.add_theme_font_size_override("font_size", 20)
	_message_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_message_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_message_label.add_theme_constant_override("outline_size", 6)
	_message_label.visible = false
	add_child(_message_label)


func _build_bottom() -> void:
	# Anchored to the bottom and growing up: as tall as its content needs.
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = 0.0
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	_bottom = row
	# Left: the minimap.
	var map_panel := PanelContainer.new()
	row.add_child(map_panel)
	var map_box := CenterContainer.new()
	map_panel.add_child(map_box)
	_minimap = LaneMinimap.new()
	_minimap.custom_minimum_size = MINIMAP_SIZE
	_minimap.point_clicked.connect(func(point: Vector3) -> void: minimap_clicked.emit(point))
	map_box.add_child(_minimap)
	# Middle: what is selected.
	var info_panel := PanelContainer.new()
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_panel.custom_minimum_size = Vector2(INFO_MIN_WIDTH, CARD_BUTTON.y * 3.0 + 16.0)
	row.add_child(info_panel)
	_center_column = VBoxContainer.new()
	_center_column.add_theme_constant_override("separation", 4)
	info_panel.add_child(_center_column)
	_info_label = Label.new()
	_info_label.add_theme_font_size_override("font_size", 13)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center_column.add_child(_info_label)
	_slot_row = HBoxContainer.new()
	_slot_row.add_theme_constant_override("separation", 3)
	_slot_row.visible = false
	_center_column.add_child(_slot_row)
	_bag_row = HBoxContainer.new()
	_bag_row.add_theme_constant_override("separation", 3)
	_bag_row.visible = false
	_center_column.add_child(_bag_row)
	for slot: int in Hero.INVENTORY_SIZE:
		var bag_button := _make_button("")
		bag_button.add_theme_font_size_override("font_size", 10)
		bag_button.custom_minimum_size = SLOT_SIZE
		bag_button.clip_text = true
		bag_button.pressed.connect(func() -> void: hero_item_pressed.emit(slot))
		_bag_row.add_child(bag_button)
		_bag_buttons.append(bag_button)
	# Right: the command card.
	var card_panel := PanelContainer.new()
	row.add_child(card_panel)
	_service_grid = GridContainer.new()
	_service_grid.columns = CARD_COLUMNS
	_service_grid.add_theme_constant_override("h_separation", 3)
	_service_grid.add_theme_constant_override("v_separation", 3)
	card_panel.add_child(_service_grid)


# --- Forge and bank -------------------------------------------------------------

## What decides the card's buttons: rebuilt when it changes.
func _make_card_key() -> String:
	var who: String = str(_selected.get_instance_id()) if _selected != null and is_instance_valid(_selected) \
		and not _selected.is_dead else "-"
	return "%s|%s|%s|%d" % [who, _card_menu, _forge_class, _group.size()]


## Fills the command card for the selection and its open menu.
func _rebuild_service(force: bool = false) -> void:
	var key: String = _make_card_key()
	if key == _card_key and not force:
		return
	_card_key = key
	_service_of = _selected
	for child: Node in _service_grid.get_children():
		child.queue_free()
	_service_entries.clear()
	if _side == null:
		return
	var unit: Unit = _selected if _selected != null and is_instance_valid(_selected) and not _selected.is_dead else null
	if unit == null:
		_add_service_button(func() -> String: return "Строитель\n(B)", func() -> bool: return true,
			func() -> void: select_builder_pressed.emit(), "Выбрать строителя: он строит здания.")
		return
	if unit == _side.builder:
		_build_builder_card()
		return
	var hero: Hero = unit as Hero
	if hero != null:
		if _side.heroes.has(hero):
			_build_hero_buttons(hero)
		return
	var building: LaneBuilding = unit as LaneBuilding
	if building != null and building == _side.castle:
		_build_castle_card()
		return
	if building == null or not _side.buildings.has(building):
		return
	_build_building_card(building)


func _open_menu(menu: StringName) -> void:
	_card_menu = menu
	_rebuild_service.call_deferred(true)


## Esc: back to the card's first page (true if a menu was open).
func close_card_menu() -> bool:
	if _card_menu == MENU_ROOT:
		return false
	_forge_class = &""
	_open_menu(MENU_ROOT)
	return true


func _add_back_button() -> void:
	_add_service_button(func() -> String: return "← Назад\n(Esc)", func() -> bool: return true,
		func() -> void: close_card_menu(), "Назад")


## Builder: "Построить" (troops and towers) and "Хозяйство" (behind the castle), each opening the
## building icons.
func _build_builder_card() -> void:
	if _card_menu == MENU_SHOP:
		_build_shop_buttons()
		_add_back_button()
		return
	var list: Array[BuildingData] = _side.faction.get_build_list()
	if _card_menu == MENU_BUILD or _card_menu == MENU_ECONOMY:
		var economy: bool = _card_menu == MENU_ECONOMY
		for i: int in list.size():
			var building: BuildingData = list[i]
			if building.behind_base != economy:
				continue
			var key_text: String = "Клавиша %d\n" % (i + 1) if i < LaneController.BUILD_ACTIONS.size() else ""
			_add_service_button(func() -> String: return LaneSide.cost_text(building.get_cost()),
				func() -> bool: return true,
				func() -> void: build_pressed.emit(i),
				key_text + _building_tooltip(building),
				func() -> bool: return not _side.can_pay(building.get_cost()),
				_build_icons[i] if i < _build_icons.size() else null)
		_add_back_button()
		return
	_add_service_button(func() -> String: return "Построить", func() -> bool: return true,
		func() -> void: _open_menu(MENU_BUILD), "Войска и башни: казармы, стрельбища, башни на линии у дороги.")
	_add_service_button(func() -> String: return "Хозяйство", func() -> bool: return true,
		func() -> void: _open_menu(MENU_ECONOMY), "Здания за замком: лесопилка, каменоломня, ферма, кузница, банк.")
	_add_shop_entry(_side.builder)


## Castle: heroes, the shop (builder items and potions) and the nuclear strike.
func _build_castle_card() -> void:
	if _card_menu == MENU_HEROES:
		_build_hero_shop()
		_add_back_button()
		return
	if _card_menu == MENU_SHOP:
		_build_shop_buttons()
		_add_back_button()
		return
	_add_service_button(func() -> String: return "Герои", func() -> bool: return true,
		func() -> void: _open_menu(MENU_HEROES), "Купить или вернуть героя.")
	_add_service_button(func() -> String: return "Лавка", func() -> bool: return true,
		func() -> void: _open_menu(MENU_SHOP), "Предметы строителя и зелья для героев.")
	_add_service_button(
		func() -> String:
			return "Ядерный\nудар (N)" if _side.nuke_cooldown_left <= 0.0 else "Ядерный\n%d с" % ceili(_side.nuke_cooldown_left),
		func() -> bool: return _side.nuke_cooldown_left <= 0.0,
		func() -> void: nuke_pressed.emit(),
		"Круг радиусом %.0f м: через %.1f с все юниты в нём гибнут (свои тоже), здания целы. Нельзя по базе противника. Перезарядка %d с." % [
			_side.rules.nuke_radius, _side.rules.nuke_delay, roundi(_side.rules.nuke_cooldown)])


## Any other own building: upgrade, sell and its service (forge, bank).
func _build_building_card(building: LaneBuilding) -> void:
	if _card_menu == MENU_FORGE:
		_build_forge_buttons()
		return
	var group_size: int = maxi(1, _group.size())
	_add_service_button(
		func() -> String:
			var next: BuildingUpgrade = building.get_next_upgrade() if is_instance_valid(building) else null
			if next == null:
				return "Улучшено\nдо предела"
			return "Улучшить (U)\n%s" % LaneSide.cost_text(next.get_cost()),
		func() -> bool:
			if not is_instance_valid(building):
				return false
			var next: BuildingUpgrade = building.get_next_upgrade()
			return next != null and building.is_ready() and not building.is_upgrading() and _side.can_pay(next.get_cost()),
		func() -> void: upgrade_pressed.emit(),
		_upgrade_tooltip(building, group_size))
	_add_service_button(
		func() -> String:
			if group_size > 1:
				return "Продать\nвсе (X)"
			return "Продать (X)\n+%s" % LaneSide.cost_text(_side.get_sell_price(building)) if is_instance_valid(building) else "",
		func() -> bool: return true,
		func() -> void: sell_pressed.emit(),
		"Продать здание (возвращается часть цены)")
	match building.building.service:
		BuildingData.Service.FORGE:
			_build_forge_buttons()
		BuildingData.Service.BANK:
			_build_bank_buttons()


func _upgrade_tooltip(building: LaneBuilding, group_size: int) -> String:
	var next: BuildingUpgrade = building.get_next_upgrade()
	if next == null:
		return "Улучшено до предела"
	var seconds: int = roundi(_side.rules.work_time(next.get_cost(), _side.rules.upgrade_time_base,
		_side.rules.upgrade_seconds_per_100))
	var text: String = "Улучшить: %s, %d с (в это время здание не выпускает войска)" % [_cost_words(next.get_cost()), seconds]
	if group_size > 1:
		text += "\nДля всех выбранных: %s за каждое" % LaneSide.cost_text(next.get_cost())
	var gains: String = _income_text(next)
	if not gains.is_empty():
		text += "\n" + gains
	if next.skill != null:
		text += "\nНавык воинов: %s — %s" % [next.skill.display_name, next.skill.describe()]
	return text


## Forge: on the building's card the four troop classes; a class opens its five improvements.
func _build_forge_buttons() -> void:
	if _card_menu != MENU_FORGE:
		for troop_class: StringName in LaneForge.CLASSES:
			_add_service_button(
				func() -> String:
					var done: int = 0
					for stat: StringName in LaneForge.STATS:
						done += _side.get_research_level(troop_class, stat)
					return "%s\n%d/%d" % [LaneForge.CLASS_NAMES[troop_class], done,
						LaneForge.STATS.size() * _side.rules.forge_levels],
				func() -> bool: return true,
				func() -> void:
					_forge_class = troop_class
					_open_menu(MENU_FORGE),
				"Кузница: улучшения для класса «%s»" % LaneForge.CLASS_NAMES[troop_class])
		return
	var troop_class: StringName = _forge_class
	for stat: StringName in LaneForge.STATS:
		var tooltip: String = "%s: %s — %s" % [LaneForge.CLASS_NAMES[troop_class], LaneForge.STAT_NAMES[stat],
			LaneForge.describe(stat)]
		_add_service_button(
			func() -> String:
				var cost: Dictionary = _side.get_research_cost(troop_class, stat)
				return "%s %d/%d%s" % [LaneForge.STAT_NAMES[stat], _side.get_research_level(troop_class, stat),
					_side.rules.forge_levels, "" if cost.is_empty() else "\n" + LaneSide.cost_text(cost)],
			func() -> bool:
				var cost: Dictionary = _side.get_research_cost(troop_class, stat)
				return not cost.is_empty() and _side.can_pay(cost),
			func() -> void: research_pressed.emit(troop_class, stat), tooltip)
	_add_back_button()


## Castle, "Герои": buy or bring back each hero.
func _build_hero_shop() -> void:
	for index: int in _side.rules.heroes.size():
		var data: HeroData = _side.rules.heroes[index]
		_add_service_button(
			func() -> String:
				if _side.has_hero(index):
					return "%s\nв бою" % data.display_name
				var level: int = maxi(1, _side.get_hero_level(index))
				return "%s\nур. %d, %dз" % [data.display_name, level, _side.get_hero_price(index)],
			func() -> bool: return not _side.has_hero(index) and _side.gold >= _side.get_hero_price(index),
			func() -> void: buy_hero_pressed.emit(index),
			"%s: %s\nКачается до %d уровня: 3 навыка, ультимейт и пассивный навык +2 ко всем характеристикам. Опыт — за врагов, погибших рядом. Погибший герой не возвращается сам: его покупают снова, дороже на %dз за уровень, и он выходит с тем же уровнем." % [
				data.display_name, ", ".join(data.abilities.map(func(a: AbilityData) -> String: return a.display_name)),
				data.max_level, _side.rules.hero_price_per_level])


## "Лавка" (castle card, or the builder's / a hero's card at the castle): what is sold. The buyer
## is whoever stands at the castle (LaneSide.get_shop_buyer, red arrow over it); the other kind of
## goods is faded and says it can't be bought.
func _build_shop_buttons() -> void:
	for item: LaneItemData in _side.rules.items:
		_add_service_button(func() -> String: return "%s\n%dз" % [item.short_name, item.price],
			func() -> bool:
				var buyer: Unit = _side.get_shop_buyer()
				return buyer != _side.builder or (_side.gold >= item.price and _side.get_free_slot() >= 0),
			func() -> void:
				var buyer: Unit = _side.get_shop_buyer()
				if buyer == null:
					show_notice(NO_BUYER_TEXT)
				elif buyer != _side.builder:
					show_notice(CANT_BUY_TEXT)
				else:
					buy_item_pressed.emit(item),
			"%s — %d золота\n%s\nТолько для строителя (%d слотов): он должен стоять у замка." % [
				item.display_name, item.price, item.description, _side.rules.item_slots],
			func() -> bool: return _side.get_shop_buyer() != _side.builder)
	for potion: ItemData in _side.rules.potions:
		_add_service_button(
			func() -> String:
				var hero: Hero = _side.get_shop_buyer() as Hero
				if hero == null:
					return "%s\n%dз" % [potion.short_name, potion.cost]
				return "%s %d/%d\n%dз" % [potion.short_name, hero.count_item(potion), potion.max_stack, potion.cost],
			func() -> bool:
				var hero: Hero = _side.get_shop_buyer() as Hero
				return hero == null or (hero.can_add_item(potion) and _side.gold >= potion.cost),
			func() -> void:
				var buyer: Unit = _side.get_shop_buyer()
				var hero: Hero = buyer as Hero
				if buyer == null:
					show_notice(NO_BUYER_TEXT)
				elif hero == null:
					show_notice(CANT_BUY_TEXT)
				else:
					buy_potion_pressed.emit(potion, _side.heroes.find(hero)),
			potion.get_tooltip() + "\nТолько для героев: зелье попадает в сумку героя, который стоит у замка; пьётся щелчком в сумке.",
			func() -> bool: return not (_side.get_shop_buyer() is Hero))


## "Лавка" on the builder's or a hero's card: bright when it stands at the castle; opens the shop
## with it as the buyer.
func _add_shop_entry(unit: Unit) -> void:
	_add_service_button(func() -> String: return "Лавка",
		func() -> bool: return true,
		func() -> void:
			if not _side.is_at_shop(unit):
				show_notice("Подойдите к замку: ПКМ по замку")
				return
			_side.set_shop_buyer(unit)
			_open_menu(MENU_SHOP),
		"Покупки в замке. Светится, когда этот персонаж стоит у замка (ПКМ по замку — подойти).",
		func() -> bool: return not _side.is_at_shop(unit))


## A short text right above the bottom panel (and the squad window), for a few seconds.
func show_notice(text: String) -> void:
	_notice_label.text = text
	_notice_label.visible = true
	_notice_left = NOTICE_TIME


## Hero: Q W E R and the passive; "Повысить уровень +N" opens the abilities that can be learned
## now; stop and the automatic control switch.
func _build_hero_buttons(hero: Hero) -> void:
	var count: int = hero.get_ability_count()
	var keys: PackedStringArray = ["Q", "W", "E", "R", ""]
	if _card_menu == MENU_SHOP:
		_build_shop_buttons()
		_add_back_button()
		return
	if _card_menu == MENU_LEARN:
		for i: int in count:
			var ability: AbilityData = hero.get_ability(i)
			if ability.get_max_level() <= hero.ability_levels[i]:
				continue
			_add_service_button(
				func() -> String:
					if not is_instance_valid(hero):
						return ""
					var next: int = hero.ability_levels[i] + 1
					if next > ability.get_max_level():
						return "%s\nмакс." % ability.short_name
					if hero.level < ability.get_required_hero_level(next):
						return "%s\nс ур. %d" % [ability.short_name, ability.get_required_hero_level(next)]
					return "%s\nур. %d" % [ability.short_name if ability.is_passive() else "+ " + ability.short_name, next],
				func() -> bool: return is_instance_valid(hero) and hero.can_learn_ability(i),
				func() -> void:
					hero_learn_pressed.emit(i)
					if is_instance_valid(hero) and hero.skill_points <= 1:
						close_card_menu(),
				"Изучить «%s»\n%s" % [ability.display_name, ability.description])
		_add_back_button()
		return
	for i: int in count:
		var ability: AbilityData = hero.get_ability(i)
		_add_service_button(
			func() -> String:
				if not is_instance_valid(hero):
					return ""
				var level: int = hero.ability_levels[i]
				if ability.is_passive():
					return "%s\nур. %d" % [ability.short_name, level]
				var head: String = "%s %s" % [keys[i] if i < keys.size() else "", ability.short_name]
				if level == 0:
					return head + "\n—"
				var cooldown: float = hero.get_cooldown_left(i)
				return "%s\n%s" % [head, ("%d с" % ceili(cooldown)) if cooldown > 0.0 \
					else "%d маны" % roundi(ability.get_mana_cost(level))],
			func() -> bool: return is_instance_valid(hero) and not ability.is_passive() and hero.ability_levels[i] > 0,
			func() -> void: hero_ability_pressed.emit(i),
			"%s (уровень навыка %d)\n%s" % [ability.display_name, hero.ability_levels[i], ability.description],
			func() -> bool: return is_instance_valid(hero) and not hero.get_cast_problem(i).is_empty())
	_add_service_button(
		func() -> String:
			var points: int = hero.skill_points if is_instance_valid(hero) else 0
			return "Повысить\nуровень +%d" % points if points > 0 else "Повысить\nуровень",
		func() -> bool: return is_instance_valid(hero) and hero.skill_points > 0,
		func() -> void: _open_menu(MENU_LEARN),
		"Очки навыков: открыть навыки, которые можно изучить сейчас. Число — сколько очков свободно.")
	_add_service_button(func() -> String: return "Стоп\n(S)", func() -> bool: return true,
		func() -> void: hero_stop_pressed.emit(), "Остановить выбранных героев")
	_add_service_button(
		func() -> String:
			var brain: LaneHeroBrain = hero.get_node_or_null("LaneHeroBrain") as LaneHeroBrain if is_instance_valid(hero) else null
			return "Авто:\n%s" % ("вкл" if brain != null and brain.auto_enabled else "выкл"),
		func() -> bool: return true,
		func() -> void: hero_auto_pressed.emit(),
		"Автоуправление. Включено: герой, простоявший 10 с с полным здоровьем, сам идёт на врага, применяет все навыки и отходит домой при малом здоровье (если путь не перекрыт). Любой ваш приказ возвращает управление вам.")
	_add_shop_entry(hero)


func _build_bank_buttons() -> void:
	_add_service_button(
		func() -> String: return "Доход +%d\n%dз" % [
			_side.rules.bank_income_amount, _side.get_bank_income_price()],
		func() -> bool: return _side.gold >= _side.get_bank_income_price(),
		func() -> void: bank_pressed.emit(&"income", &""),
		"Каждая покупка дороже предыдущей на %d золота" % _side.rules.bank_income_price_step)
	for kind: StringName in [&"wood", &"stone", &"food"]:
		var lot: int = _side.rules.bank_lot
		_add_service_button(
			func() -> String: return "Продать %d%s\n+%dз" % [lot, LaneSide.RESOURCE_MARKS[kind],
				int(_side.rules.bank_sell_price[kind])],
			func() -> bool: return _side.get_amount(kind) >= lot,
			func() -> void: bank_pressed.emit(&"sell", kind), "Продажа невыгодная")
		_add_service_button(
			func() -> String: return "Купить %d%s\n%dз" % [lot, LaneSide.RESOURCE_MARKS[kind],
				int(_side.rules.bank_buy_price[kind])],
			func() -> bool: return _side.gold >= int(_side.rules.bank_buy_price[kind]),
			func() -> void: bank_pressed.emit(&"buy", kind), "Покупка дорогая")


## `dim` (optional): the button looks faded while it returns true (it stays clickable).
## A square button of the command card; `icon` (optional) is drawn above the text.
func _add_service_button(text: Callable, enabled: Callable, pressed: Callable, tooltip: String,
		dim: Callable = Callable(), icon: Texture2D = null) -> void:
	var button := _make_button(text.call())
	button.add_theme_font_size_override("font_size", 10)
	button.custom_minimum_size = CARD_BUTTON
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.clip_text = true
	if icon != null:
		button.icon = icon
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
		button.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	button.tooltip_text = tooltip
	button.pressed.connect(pressed)
	_service_grid.add_child(button)
	_service_entries.append({"button": button, "text": text, "enabled": enabled, "dim": dim})
	button.disabled = not enabled.call()
	button.modulate = Color(1.0, 1.0, 1.0, 0.45) if dim.is_valid() and dim.call() else Color.WHITE


func _build_choice_overlay() -> void:
	var column: VBoxContainer = _make_overlay("Битва баз: выберите фракцию")
	_choice_overlay = column.get_meta(&"overlay")
	_choice_list = VBoxContainer.new()
	_choice_list.add_theme_constant_override("separation", 10)
	column.add_child(_choice_list)
	var hint := Label.new()
	hint.text = "Компьютер возьмёт другую фракцию. Разрушьте его главное здание."
	column.add_child(hint)


func _build_end_overlay() -> void:
	var column: VBoxContainer = _make_overlay("")
	_end_overlay = column.get_meta(&"overlay")
	_end_label = column.get_child(0) as Label
	_end_label.add_theme_font_size_override("font_size", 40)
	var again := _make_button("Ещё раз")
	again.pressed.connect(func() -> void: restart_pressed.emit())
	column.add_child(again)
	var menu := _make_button("В главное меню")
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	column.add_child(menu)


## Dark full-screen layer with a centered panel; returns the panel's column.
func _make_overlay(title_text: String) -> VBoxContainer:
	var overlay := ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.6)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side_name: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side_name, 20)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	column.set_meta(&"overlay", overlay)
	overlay.visible = false
	return column


func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	return button
