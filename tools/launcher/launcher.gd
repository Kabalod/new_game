extends Control
## Launcher: finds the newest game build in GitHub Releases, downloads it,
## unpacks it into the user folder and starts the game.
## Windows: files live in %APPDATA%\NewGameLauncher.

const REPO: String = "Kabalod/new_game"
const RELEASES_URL: String = "https://api.github.com/repos/%s/releases?per_page=30"
const TAG_PREFIX: String = "build-"
const STATE_PATH: String = "user://installed.json"
const GAME_DIR: String = "user://game"
const DOWNLOAD_PATH: String = "user://download.zip"
const HEADERS: PackedStringArray = ["User-Agent: NewGameLauncher", "Accept: application/vnd.github+json"]

@onready var _versions_label: Label = %VersionsLabel
@onready var _notes_label: Label = %NotesLabel
@onready var _status_label: Label = %StatusLabel
@onready var _progress: ProgressBar = %ProgressBar
@onready var _play_button: Button = %PlayButton
@onready var _check_button: Button = %CheckButton
@onready var _api_request: HTTPRequest = %ApiRequest
@onready var _download_request: HTTPRequest = %DownloadRequest

var _installed_tag: String = ""
var _latest_tag: String = ""
var _pending_tag: String = ""
var _busy: bool = false


func _ready() -> void:
	_api_request.request_completed.connect(_on_releases_received)
	_download_request.request_completed.connect(_on_download_completed)
	_play_button.pressed.connect(_on_play_pressed)
	_check_button.pressed.connect(check_for_updates)
	_installed_tag = _load_installed_tag()
	_progress.visible = false
	_notes_label.text = ""
	check_for_updates()


func _process(_delta: float) -> void:
	if _pending_tag.is_empty():
		return
	var total: int = _download_request.get_body_size()
	var done: int = _download_request.get_downloaded_bytes()
	if total > 0:
		_progress.value = 100.0 * done / total
		# Updated every frame, so set the label directly (no log spam).
		_status_label.text = "Скачиваю %s: %.1f из %.1f МБ" % [_pending_tag, done / 1048576.0, total / 1048576.0]


func check_for_updates() -> void:
	if _busy:
		return
	_set_busy(true)
	_set_status("Проверяю обновления…")
	var err: Error = _api_request.request(RELEASES_URL % REPO, HEADERS)
	if err != OK:
		_fail("Не удалось отправить запрос (ошибка %d)." % err)


func _on_releases_received(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Нет связи с GitHub (результат %d, код %d)." % [result, code])
		return
	var releases: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not releases is Array:
		_fail("GitHub вернул непонятный ответ.")
		return

	var best: Dictionary = {}
	var best_number: int = -1
	for release: Variant in releases:
		if not release is Dictionary:
			continue
		var rel: Dictionary = release
		var tag: String = rel.get("tag_name", "")
		if rel.get("draft", false) or rel.get("prerelease", false) or not tag.begins_with(TAG_PREFIX):
			continue
		var number: int = tag.trim_prefix(TAG_PREFIX).to_int()
		if number > best_number:
			best_number = number
			best = rel
	if best.is_empty():
		_fail("На GitHub пока нет ни одной сборки игры.")
		return

	_latest_tag = best["tag_name"]
	_notes_label.text = "Что нового: " + String(best.get("body", "")).strip_edges().get_slice("\n", 0)
	if _latest_tag == _installed_tag and _is_installed(_installed_tag):
		_set_busy(false)
		_set_status("Установлена последняя версия. Можно играть!")
		return

	var url: String = ""
	for asset: Variant in best.get("assets", []):
		if asset is Dictionary and (asset as Dictionary).get("name", "") == _asset_name():
			url = (asset as Dictionary).get("browser_download_url", "")
	if url.is_empty():
		_fail("В сборке %s нет файла %s." % [_latest_tag, _asset_name()])
		return
	_start_download(_latest_tag, url)


func _start_download(tag: String, url: String) -> void:
	_pending_tag = tag
	_progress.value = 0.0
	_progress.visible = true
	_download_request.download_file = DOWNLOAD_PATH
	var err: Error = _download_request.request(url, PackedStringArray(["User-Agent: NewGameLauncher"]))
	if err != OK:
		_pending_tag = ""
		_fail("Не удалось начать загрузку (ошибка %d)." % err)


func _on_download_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var tag: String = _pending_tag
	_pending_tag = ""
	_progress.visible = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Загрузка не удалась (результат %d, код %d)." % [result, code])
		return
	_set_status("Устанавливаю %s…" % tag)
	await get_tree().process_frame
	var error_text: String = _install(tag)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DOWNLOAD_PATH))
	if not error_text.is_empty():
		_fail(error_text)
		return
	_installed_tag = tag
	_save_installed_tag(tag)
	_remove_old_versions(tag)
	_set_busy(false)
	_set_status("Обновлено до %s. Можно играть!" % tag)


## Unpacks the downloaded zip into user://game/<tag>. Returns "" on success.
func _install(tag: String) -> String:
	var target: String = ProjectSettings.globalize_path(GAME_DIR.path_join(tag))
	_remove_dir_recursive(target)
	DirAccess.make_dir_recursive_absolute(target)
	var zip := ZIPReader.new()
	if zip.open(ProjectSettings.globalize_path(DOWNLOAD_PATH)) != OK:
		return "Скачанный архив повреждён."
	for file_name: String in zip.get_files():
		var out_path: String = target.path_join(file_name)
		if file_name.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(out_path)
			continue
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			zip.close()
			return "Не удалось записать файл %s." % out_path
		file.store_buffer(zip.read_file(file_name))
		file.close()
	zip.close()
	var exe: String = target.path_join(_executable_name())
	if not FileAccess.file_exists(exe):
		return "В архиве нет файла %s." % _executable_name()
	if OS.get_name() != "Windows":
		OS.execute("chmod", ["+x", exe])
	return ""


func _on_play_pressed() -> void:
	var exe: String = ProjectSettings.globalize_path(GAME_DIR.path_join(_installed_tag).path_join(_executable_name()))
	if not FileAccess.file_exists(exe):
		_fail("Игра не установлена.")
		return
	var pid: int = OS.create_process(exe, [])
	if pid == -1:
		_fail("Не удалось запустить игру.")
		return
	get_tree().quit()


func _fail(text: String) -> void:
	_set_busy(false)
	if _is_installed(_installed_tag):
		text += "\nМожно запустить установленную версию."
	_set_status(text)


func _set_busy(busy: bool) -> void:
	_busy = busy
	_check_button.disabled = busy
	_play_button.disabled = busy or not _is_installed(_installed_tag)
	_versions_label.text = "Установлена: %s    Последняя: %s" % [
		_installed_tag if not _installed_tag.is_empty() else "нет",
		_latest_tag if not _latest_tag.is_empty() else "?",
	]


func _set_status(text: String) -> void:
	_status_label.text = text
	print("[launcher] ", text.replace("\n", " "))


func _is_installed(tag: String) -> bool:
	if tag.is_empty():
		return false
	return FileAccess.file_exists(ProjectSettings.globalize_path(GAME_DIR.path_join(tag).path_join(_executable_name())))


func _asset_name() -> String:
	return "game-windows.zip" if OS.get_name() == "Windows" else "game-linux.zip"


func _executable_name() -> String:
	return "NewGame.exe" if OS.get_name() == "Windows" else "NewGame.x86_64"


func _load_installed_tag() -> String:
	if not FileAccess.file_exists(STATE_PATH):
		return ""
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(STATE_PATH))
	if data is Dictionary:
		return (data as Dictionary).get("tag", "")
	return ""


func _save_installed_tag(tag: String) -> void:
	var file := FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"tag": tag}))


func _remove_old_versions(keep_tag: String) -> void:
	var root: String = ProjectSettings.globalize_path(GAME_DIR)
	var dir := DirAccess.open(root)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		if sub != keep_tag:
			_remove_dir_recursive(root.path_join(sub))


func _remove_dir_recursive(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	for sub: String in dir.get_directories():
		_remove_dir_recursive(path.path_join(sub))
	DirAccess.remove_absolute(path)
