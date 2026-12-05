extends Node
## Autoload "GameSettings": player settings (window mode, volume).
## Saved to user://settings.cfg and applied on game start.

signal changed

const SAVE_PATH: String = "user://settings.cfg"

var fullscreen: bool = false
## 0.0 = silent, 1.0 = full volume.
var master_volume: float = 0.8


func _ready() -> void:
	_load()
	_apply()


func set_fullscreen(value: bool) -> void:
	fullscreen = value
	_apply()
	_save()
	changed.emit()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply()
	_save()
	changed.emit()


func _apply() -> void:
	var wanted: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != wanted:
		DisplayServer.window_set_mode(wanted)
	var bus: int = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, master_volume <= 0.001)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.001)))


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	fullscreen = config.get_value("video", "fullscreen", fullscreen)
	master_volume = config.get_value("audio", "master_volume", master_volume)


func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("audio", "master_volume", master_volume)
	config.save(SAVE_PATH)
