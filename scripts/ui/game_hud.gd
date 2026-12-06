class_name GameHud
extends CanvasLayer
## The game's interface (WC3 style).
## Top bar: wave, countdown and "next wave" button, lives, gold, hero respawn timer.
## Bottom panel shows the selection (hidden when nothing is selected):
##   hero  → level, experience, health, mana, attributes, abilities, inventory;
##   enemy → name, reward, health, damage, armor, attack speed, range, move speed, attack type;
##   shop  → its goods (buy when the hero is near).
## Game over screen when lives run out.

const HOTKEYS: PackedStringArray = ["Q", "W", "E", "R"]
const SKILL_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/skill_button.tscn")
const TOAST_TIME: float = 2.5
const SLOT_SIZE: Vector2 = Vector2(52, 52)

@export var player_controller: PlayerController
@export var game_state: GameState
@export var wave_manager: WaveManager

var _selected: Node3D = null
var _hero: Hero = null
var _skill_buttons: Array[SkillButton] = []
var _slot_buttons: Array[Button] = []
var _shop_buttons: Array[Button] = []
var _shown_shop: Shop = null
var _toast_tween: Tween = null

@onready var _bottom_panel: Control = $BottomPanel
@onready var _content: Control = %Content
@onready var _empty_label: Label = %EmptyLabel
@onready var _name_label: Label = %NameLabel
@onready var _level_label: Label = %LevelLabel
@onready var _xp_bar: ProgressBar = %XpBar
@onready var _xp_label: Label = %XpLabel
@onready var _bars_box: Control = %BarsBox
@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_text: Label = %HealthText
@onready var _mana_bar: ProgressBar = %ManaBar
@onready var _mana_text: Label = %ManaText
@onready var _stats_grid: GridContainer = %StatsGrid
@onready var _strength_label: Label = %StrengthLabel
@onready var _agility_label: Label = %AgilityLabel
@onready var _intelligence_label: Label = %IntelligenceLabel
@onready var _damage_label: Label = %DamageLabel
@onready var _armor_label: Label = %ArmorLabel
@onready var _attack_speed_label: Label = %AttackSpeedLabel
@onready var _skills_box: Control = %SkillsBox
@onready var _skill_points_label: Label = %SkillPointsLabel
@onready var _skill_row: HBoxContainer = %SkillRow
@onready var _inventory_box: Control = %InventoryBox
@onready var _inventory_grid: GridContainer = %InventoryGrid
@onready var _shop_box: Control = %ShopBox
@onready var _shop_hint: Label = %ShopHint
@onready var _shop_grid: GridContainer = %ShopGrid
@onready var _toast: Label = %LevelUpToast
@onready var _wave_label: Label = %WaveLabel
@onready var _countdown_label: Label = %CountdownLabel
@onready var _next_wave_button: Button = %NextWaveButton
@onready var _lives_label: Label = %LivesLabel
@onready var _gold_label: Label = %GoldLabel
@onready var _respawn_label: Label = %RespawnLabel
@onready var _game_over_panel: Control = %GameOverPanel
@onready var _game_over_text: Label = %GameOverText
@onready var _restart_button: Button = %RestartButton
@onready var _menu_button: Button = %MenuButton


func _ready() -> void:
	_toast.visible = false
	_game_over_panel.visible = false
	_respawn_label.visible = false
	_hero = player_controller.hero
	for i: int in _hero.get_ability_count():
		var button: SkillButton = SKILL_BUTTON_SCENE.instantiate()
		_skill_row.add_child(button)
		button.setup(i, _hero.get_ability(i), HOTKEYS[i] if i < HOTKEYS.size() else "")
		button.cast_pressed.connect(player_controller.cast_ability)
		button.learn_pressed.connect(player_controller.learn_ability)
		_skill_buttons.append(button)
	for slot: int in Hero.INVENTORY_SIZE:
		var slot_button: Button = _make_square_button()
		slot_button.pressed.connect(player_controller.use_item.bind(slot))
		_inventory_grid.add_child(slot_button)
		_slot_buttons.append(slot_button)
	_hero.leveled_up.connect(_on_hero_leveled_up)
	player_controller.selection_changed.connect(_on_selection_changed)
	_next_wave_button.pressed.connect(wave_manager.call_next_wave_now)
	wave_manager.wave_started.connect(_on_wave_started)
	game_state.game_over.connect(_on_game_over)
	_restart_button.pressed.connect(_on_restart_pressed)
	_menu_button.pressed.connect(_on_menu_pressed)
	_on_selection_changed(player_controller.selected)


func _on_selection_changed(selected: Node3D) -> void:
	_selected = selected
	var unit: Unit = selected as Unit
	var shop: Shop = selected as Shop
	_bottom_panel.visible = selected != null
	_content.visible = selected != null
	_empty_label.visible = selected == null
	var is_hero: bool = unit != null and unit == _hero
	for node: Control in [_xp_bar, _xp_label, _mana_bar, _skills_box, _inventory_box]:
		node.visible = is_hero
	_level_label.visible = unit != null
	_stats_grid.visible = unit != null
	_bars_box.visible = unit != null
	_shop_box.visible = shop != null
	if shop != null and shop != _shown_shop:
		_build_shop_buttons(shop)
	_process(0.0)


func _process(_delta: float) -> void:
	_refresh_top_bar()
	if _selected == null:
		return
	if not is_instance_valid(_selected):
		_on_selection_changed(null)
		return
	if _selected is Shop:
		_refresh_shop(_selected as Shop)
		return
	var unit: Unit = _selected as Unit
	_name_label.text = unit.data.display_name
	var max_health: float = unit.get_max_health()
	_health_bar.max_value = max_health
	_health_bar.value = unit.health
	_health_text.text = "%d / %d" % [ceili(unit.health), roundi(max_health)]
	if unit == _hero:
		_refresh_hero()
	else:
		_refresh_other_unit(unit)


# --- Top bar ------------------------------------------------------------------

func _refresh_top_bar() -> void:
	var number: int = wave_manager.wave_number
	_wave_label.text = "Волна %d" % number if number > 0 else "Волна —"
	if wave_manager.state == WaveManager.State.PAUSE:
		var boss: String = " (БОСС!)" if wave_manager.is_next_wave_boss() else ""
		_countdown_label.text = "До волны %d%s: %d с" % [number + 1, boss, ceili(wave_manager.countdown)]
		_next_wave_button.visible = true
	else:
		_countdown_label.text = "Врагов: %d" % wave_manager.get_alive_count()
		_next_wave_button.visible = false
	_lives_label.text = "Жизни: %d" % game_state.lives
	_gold_label.text = "Золото: %d" % game_state.gold
	_respawn_label.visible = game_state.hero_respawn_left > 0.0
	if _respawn_label.visible:
		_respawn_label.text = "Герой воскреснет через %d с" % ceili(game_state.hero_respawn_left)


# --- Hero ---------------------------------------------------------------------

func _refresh_hero() -> void:
	_level_label.text = "Уровень %d" % _hero.level
	if _hero.is_max_level():
		_xp_bar.value = _xp_bar.max_value
		_xp_label.text = "Максимальный уровень"
	else:
		_xp_bar.max_value = _hero.get_experience_needed()
		_xp_bar.value = _hero.experience
		_xp_label.text = "Опыт %d / %d" % [roundi(_hero.experience), roundi(_hero.get_experience_needed())]
	_mana_bar.max_value = maxf(_hero.get_max_mana(), 1.0)
	_mana_bar.value = _hero.mana
	_mana_text.text = "%d / %d" % [floori(_hero.mana), roundi(_hero.get_max_mana())]

	var primary: HeroData.Attribute = _hero.get_primary_attribute()
	_strength_label.text = _attribute_text("Сила", _hero.get_strength(), primary == HeroData.Attribute.STRENGTH)
	_agility_label.text = _attribute_text("Ловкость", _hero.get_agility(), primary == HeroData.Attribute.AGILITY)
	_intelligence_label.text = _attribute_text("Интеллект", _hero.get_intelligence(), primary == HeroData.Attribute.INTELLIGENCE)
	_damage_label.text = "Урон: %d" % roundi(_hero.get_attack_damage())
	_armor_label.text = "Броня: %.1f" % _hero.get_armor()
	_attack_speed_label.text = "Атака: раз в %.2f с" % (_hero.data.attack_cooldown / _hero.get_attack_speed())

	if _hero.skill_points > 0:
		_skill_points_label.text = "Очки навыков: %d — нажмите «+»" % _hero.skill_points
		_skill_points_label.modulate = Color(1.0, 0.85, 0.3)
	else:
		_skill_points_label.text = "Навыки"
		_skill_points_label.modulate = Color(0.7, 0.7, 0.7)
	for button: SkillButton in _skill_buttons:
		button.refresh(_hero)
	_refresh_inventory()


## Enemy (or any non-hero unit): reward and combat numbers in the same places as the hero's.
func _refresh_other_unit(unit: Unit) -> void:
	_level_label.text = "Награда: %d золота, %d опыта" % [unit.data.gold_reward, roundi(unit.data.xp_reward)]
	_strength_label.text = "Дальность: %.1f м" % unit.data.attack_range
	_agility_label.text = "Скорость: %.1f" % unit.get_move_speed()
	var attack_type: String = "ближняя"
	if unit.is_ranged():
		attack_type = "магия (сквозь броню)" if unit.data.attack_is_magic else "дальняя"
	_intelligence_label.text = "Атака: " + attack_type
	_damage_label.text = "Урон: %d" % roundi(unit.get_attack_damage())
	_armor_label.text = "Броня: %.1f" % unit.get_armor()
	_attack_speed_label.text = "Атака: раз в %.2f с" % (unit.data.attack_cooldown / unit.get_attack_speed())


func _refresh_inventory() -> void:
	for slot: int in _slot_buttons.size():
		var button: Button = _slot_buttons[slot]
		var item: ItemData = _hero.items[slot]
		if item == null:
			button.text = str(slot + 1)
			button.tooltip_text = "Пустой слот"
			_style_square_button(button, Color(0.16, 0.16, 0.2))
			button.modulate = Color(0.6, 0.6, 0.6)
			continue
		button.modulate = Color.WHITE
		var charges: String = " ×%d" % _hero.item_charges[slot] if item.is_consumable else ""
		button.text = "%s%s" % [item.short_name, charges]
		var hint: String = "\nНажмите %d, чтобы использовать" % (slot + 1) if item.is_consumable else ""
		button.tooltip_text = item.get_tooltip() + hint
		_style_square_button(button, item.icon_color.darkened(0.3))


func _attribute_text(title: String, value: int, is_primary: bool) -> String:
	return "%s%s: %d" % ["★ " if is_primary else "", title, value]


# --- Shop ---------------------------------------------------------------------

func _build_shop_buttons(shop: Shop) -> void:
	_shown_shop = shop
	for button: Button in _shop_buttons:
		button.queue_free()
	_shop_buttons.clear()
	for i: int in shop.items.size():
		var item: ItemData = shop.items[i]
		var button: Button = _make_square_button()
		button.custom_minimum_size = Vector2(64, 64)
		button.text = "%s\n%d" % [item.short_name, item.cost]
		_style_square_button(button, item.icon_color.darkened(0.3))
		button.pressed.connect(player_controller.buy_item.bind(i))
		_shop_grid.add_child(button)
		_shop_buttons.append(button)


func _refresh_shop(shop: Shop) -> void:
	_name_label.text = shop.display_name
	var in_range: bool = shop.is_hero_in_range(_hero)
	_shop_hint.text = "Нажмите на товар, чтобы купить" if in_range \
		else "Подведите героя к лавке, чтобы покупать"
	for i: int in _shop_buttons.size():
		var item: ItemData = shop.items[i]
		var problem: String = shop.get_buy_problem(_hero, item, game_state.gold)
		var button: Button = _shop_buttons[i]
		button.disabled = problem != ""
		button.modulate = Color.WHITE if problem == "" else Color(0.6, 0.6, 0.6)
		button.tooltip_text = item.get_tooltip() + ("\n\n" + problem if problem != "" else "")


# --- Buttons ------------------------------------------------------------------

func _make_square_button() -> Button:
	var button := Button.new()
	button.custom_minimum_size = SLOT_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 12)
	return button


func _style_square_button(button: Button, color: Color) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = color.lightened(0.15) if state == "hover" else color
		style.set_corner_radius_all(5)
		style.set_border_width_all(2)
		style.border_color = color.lightened(0.35)
		button.add_theme_stylebox_override(state, style)


# --- Events -------------------------------------------------------------------

func _on_hero_leveled_up(level: int) -> void:
	_show_toast("Новый уровень: %d!\nВыделите героя и вложите очко навыка (+)" % level)


func _on_wave_started(number: int, is_boss: bool) -> void:
	_show_toast("Волна %d%s" % [number, " — БОСС!" if is_boss else ""])


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(TOAST_TIME)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)
	_toast_tween.tween_callback(_toast.hide)


func _on_game_over(waves_survived: int) -> void:
	_game_over_text.text = "Враги прорвались к базе.\nПережито волн: %d\nУровень героя: %d" % [waves_survived, _hero.level]
	_game_over_panel.visible = true


func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(ScenePaths.MAIN_MENU)
