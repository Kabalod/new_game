class_name GameHud
extends CanvasLayer
## Bottom panel (WC3 style) for the selected unit:
## name, level and experience, health and mana, attributes, and the hero's abilities.
## For an enemy only name and health are shown. (Later: a shop's goods for a shop building.)

const HOTKEYS: PackedStringArray = ["Q", "W", "E", "R"]
const SKILL_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/skill_button.tscn")
const TOAST_TIME: float = 2.5

@export var player_controller: PlayerController

var _unit: Unit = null
var _hero: Hero = null
var _skill_buttons: Array[SkillButton] = []
var _toast_tween: Tween = null

@onready var _content: Control = %Content
@onready var _empty_label: Label = %EmptyLabel
@onready var _name_label: Label = %NameLabel
@onready var _level_label: Label = %LevelLabel
@onready var _xp_bar: ProgressBar = %XpBar
@onready var _xp_label: Label = %XpLabel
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
@onready var _toast: Label = %LevelUpToast


func _ready() -> void:
	_toast.visible = false
	_hero = player_controller.hero
	for i: int in _hero.get_ability_count():
		var button: SkillButton = SKILL_BUTTON_SCENE.instantiate()
		_skill_row.add_child(button)
		button.setup(i, _hero.get_ability(i), HOTKEYS[i] if i < HOTKEYS.size() else "")
		button.cast_pressed.connect(player_controller.cast_ability)
		button.learn_pressed.connect(player_controller.learn_ability)
		_skill_buttons.append(button)
	_hero.leveled_up.connect(_on_hero_leveled_up)
	player_controller.selection_changed.connect(_on_selection_changed)
	_on_selection_changed(player_controller.selected)


func _on_selection_changed(unit: Unit) -> void:
	_unit = unit
	var has_unit: bool = _unit != null
	_content.visible = has_unit
	_empty_label.visible = not has_unit
	var is_hero: bool = has_unit and _unit == _hero
	for node: Control in [_level_label, _xp_bar, _xp_label, _mana_bar, _stats_grid, _skills_box]:
		node.visible = is_hero
	_process(0.0)


func _process(_delta: float) -> void:
	if _unit == null:
		return
	if not is_instance_valid(_unit):
		_on_selection_changed(null)
		return
	_name_label.text = _unit.data.display_name
	var max_health: float = _unit.get_max_health()
	_health_bar.max_value = max_health
	_health_bar.value = _unit.health
	_health_text.text = "%d / %d" % [ceili(_unit.health), roundi(max_health)]
	if _unit == _hero:
		_refresh_hero()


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
		_skill_points_label.text = "Очков навыков нет"
		_skill_points_label.modulate = Color(0.7, 0.7, 0.7)
	for button: SkillButton in _skill_buttons:
		button.refresh(_hero)


func _attribute_text(title: String, value: int, is_primary: bool) -> String:
	return "%s%s: %d" % ["★ " if is_primary else "", title, value]


func _on_hero_leveled_up(level: int) -> void:
	_toast.text = "Новый уровень: %d!\nВыделите героя и вложите очко навыка (+)" % level
	_toast.visible = true
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(TOAST_TIME)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)
	_toast_tween.tween_callback(_toast.hide)
