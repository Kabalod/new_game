class_name SkillButton
extends VBoxContainer
## One ability on the bottom panel: "+" to learn it, the big button to cast it,
## level dots under it. The HUD calls `refresh` every frame.

signal cast_pressed(index: int)
signal learn_pressed(index: int)

var index: int = 0
var _hotkey_text: String = ""

@onready var _learn_button: Button = %LearnButton
@onready var _cast_button: Button = %CastButton
@onready var _hotkey_label: Label = %HotkeyLabel
@onready var _mana_label: Label = %ManaLabel
@onready var _cooldown_shade: ColorRect = %CooldownShade
@onready var _cooldown_label: Label = %CooldownLabel
@onready var _level_label: Label = %LevelLabel


func _ready() -> void:
	_learn_button.pressed.connect(func() -> void: learn_pressed.emit(index))
	_cast_button.pressed.connect(func() -> void: cast_pressed.emit(index))


func setup(ability_index: int, ability: AbilityData, hotkey: String) -> void:
	index = ability_index
	_hotkey_text = hotkey
	_cast_button.text = ability.short_name
	_hotkey_label.text = hotkey
	_cast_button.add_theme_stylebox_override("normal", _make_style(ability.icon_color.darkened(0.25)))
	_cast_button.add_theme_stylebox_override("hover", _make_style(ability.icon_color))
	_cast_button.add_theme_stylebox_override("pressed", _make_style(ability.icon_color.lightened(0.2)))
	_cast_button.add_theme_stylebox_override("disabled", _make_style(ability.icon_color.darkened(0.7)))
	_cast_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func refresh(hero: Hero) -> void:
	var ability: AbilityData = hero.get_ability(index)
	var level: int = hero.ability_levels[index]
	var max_level: int = ability.get_max_level()

	var learnable: bool = hero.can_learn_ability(index)
	_learn_button.disabled = not learnable
	_learn_button.modulate.a = 1.0 if learnable else 0.0
	_learn_button.mouse_filter = Control.MOUSE_FILTER_STOP if learnable else Control.MOUSE_FILTER_IGNORE

	_level_label.text = "●".repeat(level) + "○".repeat(max_level - level)
	_mana_label.text = str(roundi(ability.get_mana_cost(maxi(level, 1))))
	_cast_button.disabled = level == 0

	var cooldown: float = hero.get_cooldown_left(index)
	_cooldown_shade.visible = cooldown > 0.0
	_cooldown_label.text = str(ceili(cooldown)) if cooldown > 0.0 else ""
	var no_mana: bool = level > 0 and hero.mana < ability.get_mana_cost(level)
	_cast_button.modulate = Color(0.55, 0.6, 1.0) if no_mana else Color.WHITE

	_cast_button.tooltip_text = _make_tooltip(hero, ability, level)
	_learn_button.tooltip_text = "Изучить: " + ability.display_name


func _make_tooltip(hero: Hero, ability: AbilityData, level: int) -> String:
	var lines: PackedStringArray = []
	lines.append("%s [%s]" % [ability.display_name, _hotkey_text])
	lines.append(ability.description)
	for ability_level: int in range(1, ability.get_max_level() + 1):
		var marker: String = "▶ " if ability_level == level else "   "
		var line: String = "%sУр. %d: %s. Мана %d, перезарядка %d с" % [
			marker, ability_level,
			ability.effect.describe(ability_level) if ability.effect != null else "",
			roundi(ability.get_mana_cost(ability_level)), roundi(ability.get_cooldown(ability_level))]
		var required: int = ability.get_required_hero_level(ability_level)
		if ability_level > level and hero.level < required:
			line += " (нужен %d ур. героя)" % required
		lines.append(line)
	return "\n".join(lines)


static func _make_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	style.set_border_width_all(2)
	style.border_color = color.lightened(0.35)
	return style
