class_name SettingsPanel
extends PanelContainer
## Settings: fullscreen and volume. Changes are applied and saved at once.

signal closed

@onready var _fullscreen_check: CheckButton = %FullscreenCheck
@onready var _volume_slider: HSlider = %VolumeSlider
@onready var _volume_value: Label = %VolumeValue
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	_volume_slider.value_changed.connect(_on_volume_changed)
	_back_button.pressed.connect(_close)


func open() -> void:
	_fullscreen_check.set_pressed_no_signal(GameSettings.fullscreen)
	_volume_slider.set_value_no_signal(GameSettings.master_volume * 100.0)
	_update_volume_label()
	show()
	_back_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	hide()
	closed.emit()


func _on_fullscreen_toggled(pressed: bool) -> void:
	GameSettings.set_fullscreen(pressed)


func _on_volume_changed(value: float) -> void:
	GameSettings.set_master_volume(value / 100.0)
	_update_volume_label()


func _update_volume_label() -> void:
	_volume_value.text = "%d%%" % roundi(_volume_slider.value)
