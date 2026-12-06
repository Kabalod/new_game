extends Control
## Main menu: Play, "Битва баз" (second mode), Settings, Quit. Shows the build number in the corner.

@onready var _menu_buttons: Control = %MenuButtons
@onready var _play_button: Button = %PlayButton
@onready var _lane_button: Button = %LaneButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton
@onready var _settings_panel: SettingsPanel = %SettingsPanel
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	_play_button.pressed.connect(_on_play_pressed)
	_lane_button.pressed.connect(_on_lane_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	_settings_panel.closed.connect(_on_settings_closed)
	_version_label.text = _build_version()
	_settings_panel.hide()
	_play_button.grab_focus()


## Build number written by the GitHub build (e.g. "build-7"); "dev" in the editor.
func _build_version() -> String:
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	return version if not version.is_empty() else "dev"


func _on_play_pressed() -> void:
	get_tree().change_scene_to_file(ScenePaths.GAME)


func _on_lane_pressed() -> void:
	get_tree().change_scene_to_file(ScenePaths.LANE_GAME)


func _on_settings_pressed() -> void:
	_menu_buttons.hide()
	_settings_panel.open()


func _on_settings_closed() -> void:
	_menu_buttons.show()
	_settings_button.grab_focus()


func _on_quit_pressed() -> void:
	get_tree().quit()
