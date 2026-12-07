class_name LaneHeroPanels
extends Control
## Hero parts of the "Битва баз" screen, made in code; part of LaneHud.
##   Top left: a card per bought hero — portrait, level, health and mana; a click (or F1 F2 F3)
##     selects the hero and points the camera at it.
##   Bottom middle: the selected squad — a portrait per hero; the active one is bigger and lit,
##     a click on another makes it the active one.
##   The selection frame while LMB is dragged.

signal hero_card_pressed(index: int)
signal squad_member_pressed(hero: Hero)
## The builder's portrait in the squad window: select only the builder.
signal squad_builder_pressed

const CARD_SIZE: Vector2 = Vector2(210, 58)
const PORTRAIT: float = 50.0
const SQUAD_SIZE: float = 54.0
const SQUAD_ACTIVE_SIZE: float = 76.0
const BAR_HEIGHT: float = 7.0
const HEALTH_COLOR: Color = Color(0.25, 0.85, 0.3)
const MANA_COLOR: Color = Color(0.3, 0.55, 1.0)
const ACTIVE_BORDER: Color = Color(1.0, 0.85, 0.3)

var _side: LaneSide
var _icons: BuildIcons
## The HUD's bottom panel: the squad window sits right above it.
var _bottom: Control
var _portraits: Array[Texture2D] = []
## Per hero: {"button", "name", "health", "mana", "dead"}.
var _cards: Array[Dictionary] = []
var _card_column: VBoxContainer
var _squad_panel: PanelContainer
var _squad_row: HBoxContainer
var _squad: Array[Hero] = []
var _active: Hero = null
var _frame: Panel
## The squad window lives in the HUD's middle panel (not floating above the bottom bar).
var _docked: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_column = VBoxContainer.new()
	_card_column.position = Vector2(8.0, 40.0)
	_card_column.add_theme_constant_override("separation", 4)
	add_child(_card_column)
	_squad_panel = PanelContainer.new()
	_squad_panel.visible = false
	add_child(_squad_panel)
	_squad_row = HBoxContainer.new()
	_squad_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_squad_row.add_theme_constant_override("separation", 6)
	_squad_panel.add_child(_squad_row)
	_frame = Panel.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.3, 1.0, 0.4, 0.12)
	style.border_color = Color(0.4, 1.0, 0.5, 0.9)
	style.set_border_width_all(1)
	_frame.add_theme_stylebox_override("panel", style)
	_frame.visible = false
	add_child(_frame)


func setup(side: LaneSide, icons: BuildIcons, bottom: Control) -> void:
	_side = side
	_icons = icons
	_bottom = bottom
	for card: Dictionary in _cards:
		(card.button as Node).queue_free()
	_cards.clear()
	_portraits.clear()
	for index: int in side.rules.heroes.size():
		_portraits.append(icons.make_hero_icon(side, index))
		_cards.append(_make_card(index))
	show_squad([], null, false)


## Height taken by the squad window above the bottom panel (0 when hidden or docked).
func get_squad_height() -> float:
	return _squad_panel.size.y + 6.0 if _squad_panel.visible and not _docked else 0.0


## Moves the squad window into `parent` (the HUD's middle panel), as child number `index`.
func dock_squad(parent: Control, index: int) -> void:
	if _docked:
		return
	_docked = true
	remove_child(_squad_panel)
	parent.add_child(_squad_panel)
	parent.move_child(_squad_panel, index)


func show_frame(rect: Rect2) -> void:
	_frame.visible = rect.size != Vector2.ZERO
	_frame.position = rect.position
	_frame.size = rect.size


func show_squad(squad: Array[Hero], active: Hero, with_builder: bool = false) -> void:
	_squad = squad.duplicate()
	_active = active
	for child: Node in _squad_row.get_children():
		child.queue_free()
	_squad_panel.visible = squad.size() + (1 if with_builder else 0) > 1
	for hero: Hero in squad:
		var index: int = _side.heroes.find(hero)
		var button := Button.new()
		var big: bool = hero == active
		button.custom_minimum_size = Vector2.ONE * (SQUAD_ACTIVE_SIZE if big else SQUAD_SIZE)
		button.icon = _portraits[index] if index >= 0 else null
		button.expand_icon = true
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "%s, уровень %d" % [hero.data.display_name, hero.level]
		if big:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.35, 0.3, 0.1, 0.9)
			style.border_color = ACTIVE_BORDER
			style.set_border_width_all(3)
			button.add_theme_stylebox_override("normal", style)
			button.add_theme_stylebox_override("hover", style)
		else:
			button.modulate = Color(0.8, 0.8, 0.8)
		button.pressed.connect(func() -> void: squad_member_pressed.emit(hero))
		_squad_row.add_child(button)
	if with_builder:
		var builder_button := Button.new()
		builder_button.text = "Строи-\nтель"
		builder_button.add_theme_font_size_override("font_size", 11)
		builder_button.custom_minimum_size = Vector2.ONE * SQUAD_SIZE
		builder_button.focus_mode = Control.FOCUS_NONE
		builder_button.modulate = Color(0.8, 0.8, 0.8)
		builder_button.tooltip_text = "Строитель (идёт вместе с отрядом по ПКМ). Щелчок — выбрать только его."
		builder_button.pressed.connect(func() -> void: squad_builder_pressed.emit())
		_squad_row.add_child(builder_button)
	_squad_panel.reset_size()


func _process(_delta: float) -> void:
	if _side == null:
		return
	for index: int in _cards.size():
		_update_card(index)
	if _squad_panel.visible and _bottom != null and not _docked:
		var panel_size: Vector2 = _squad_panel.get_combined_minimum_size()
		_squad_panel.size = panel_size
		_squad_panel.position = Vector2((size.x - panel_size.x) * 0.5,
			_bottom.position.y - panel_size.y - 6.0)


func _make_card(index: int) -> Dictionary:
	var button := Button.new()
	button.custom_minimum_size = CARD_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "Щелчок или F%d: выбрать героя и навести на него камеру" % (index + 1)
	button.pressed.connect(func() -> void: hero_card_pressed.emit(index))
	_card_column.add_child(button)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 4.0
	row.offset_right = -4.0
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	var portrait := TextureRect.new()
	portrait.texture = _portraits[index]
	portrait.custom_minimum_size = Vector2.ONE * PORTRAIT
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(portrait)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(label)
	var health: ColorRect = _make_bar(column, HEALTH_COLOR)
	var mana: ColorRect = _make_bar(column, MANA_COLOR)
	return {"button": button, "name": label, "health": health, "mana": mana}


## A dark strip with a colored fill; returns the fill.
func _make_bar(parent: Control, color: Color) -> ColorRect:
	var back := ColorRect.new()
	back.color = Color(0.05, 0.05, 0.05, 0.9)
	back.custom_minimum_size = Vector2(0.0, BAR_HEIGHT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(back)
	var fill := ColorRect.new()
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.position = Vector2(1.0, 1.0)
	back.add_child(fill)
	return fill


func _update_card(index: int) -> void:
	var card: Dictionary = _cards[index]
	var button: Button = card.button
	var level: int = _side.get_hero_level(index)
	button.visible = level > 0
	if level == 0:
		return
	var data: HeroData = _side.rules.heroes[index]
	var alive: bool = _side.has_hero(index)
	var hero: Hero = _side.heroes[index] if alive else null
	(card.name as Label).text = "F%d %s · ур. %d%s" % [index + 1, data.display_name, level, "" if alive else " · погиб"]
	button.modulate = Color.WHITE if alive else Color(0.55, 0.55, 0.55)
	var health_share: float = hero.health / hero.get_max_health() if alive else 0.0
	var mana_share: float = hero.mana / hero.get_max_mana() if alive and hero.get_max_mana() > 0.0 else 0.0
	_set_fill(card.health, health_share)
	_set_fill(card.mana, mana_share)


func _set_fill(fill: ColorRect, share: float) -> void:
	var back: Control = fill.get_parent() as Control
	fill.size = Vector2(maxf(0.0, (back.size.x - 2.0) * clampf(share, 0.0, 1.0)), BAR_HEIGHT - 2.0)
