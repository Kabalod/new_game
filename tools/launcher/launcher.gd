extends Control
## Launcher: finds the newest game build in GitHub Releases, downloads it,
## unpacks it into the user folder and starts the game.
## Windows: files live in %APPDATA%\NewGameLauncher.
## On Windows it lives in the system tray (notification area): closing the
## window or pressing Play hides it there, and it keeps checking for updates.

const REPO: String = "Kabalod/new_game"
const RELEASES_URL: String = "https://api.github.com/repos/%s/releases?per_page=30"
## Backup when the GitHub API refuses (it allows only 60 requests an hour per address)
## or can't be reached: this page redirects to the newest release ".../releases/tag/build-N".
const LATEST_PAGE_URL: String = "https://github.com/%s/releases/latest"
const DOWNLOAD_URL: String = "https://github.com/%s/releases/download/%s/%s"
const TAG_PREFIX: String = "build-"
const STATE_PATH: String = "user://installed.json"
const GAME_DIR: String = "user://game"
const DOWNLOAD_PATH: String = "user://download.zip"
const HEADERS: PackedStringArray = ["User-Agent: NewGameLauncher", "Accept: application/vnd.github+json"]
## Local port used to make sure only one launcher runs at a time.
const INSTANCE_PORT: int = 47631

enum TrayItem { OPEN, PLAY, CHECK, QUIT }

@onready var _versions_label: Label = %VersionsLabel
@onready var _notes_label: Label = %NotesLabel
@onready var _status_label: Label = %StatusLabel
@onready var _progress: ProgressBar = %ProgressBar
@onready var _play_button: Button = %PlayButton
@onready var _check_button: Button = %CheckButton
@onready var _api_request: HTTPRequest = %ApiRequest
@onready var _download_request: HTTPRequest = %DownloadRequest
@onready var _tray: StatusIndicator = %Tray
@onready var _tray_menu: PopupMenu = %TrayMenu
@onready var _check_timer: Timer = %CheckTimer

var _installed_tag: String = ""
var _latest_tag: String = ""
var _pending_tag: String = ""
var _busy: bool = false
var _tray_supported: bool = false
var _instance_server: TCPServer = TCPServer.new()
## Asks the backup page; doesn't follow the redirect, we only need where it points.
var _latest_request: HTTPRequest = HTTPRequest.new()
## Why the API check failed (shown if the backup fails too).
var _api_problem: String = ""


func _ready() -> void:
	if not _claim_single_instance():
		return
	_setup_tray()
	_check_timer.timeout.connect(check_for_updates)
	_api_request.request_completed.connect(_on_releases_received)
	_latest_request.max_redirects = 0
	_latest_request.timeout = 20.0
	add_child(_latest_request)
	_latest_request.request_completed.connect(_on_latest_page_received)
	_download_request.request_completed.connect(_on_download_completed)
	_play_button.pressed.connect(_on_play_pressed)
	_check_button.pressed.connect(check_for_updates)
	_installed_tag = _load_installed_tag()
	_progress.visible = false
	_notes_label.text = ""
	check_for_updates()


func _process(_delta: float) -> void:
	# Another launcher was started: it asks us to show the window.
	if _instance_server.is_listening() and _instance_server.is_connection_available():
		_instance_server.take_connection().disconnect_from_host()
		_show_window()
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
		_check_latest_page("результат %d, код %d" % [result, code])
		return
	var releases: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not releases is Array:
		_check_latest_page("непонятный ответ")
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

	_notes_label.text = "Что нового: " + String(best.get("body", "")).strip_edges().get_slice("\n", 0)
	var url: String = ""
	for asset: Variant in best.get("assets", []):
		if asset is Dictionary and (asset as Dictionary).get("name", "") == _asset_name():
			url = (asset as Dictionary).get("browser_download_url", "")
	_use_latest(best["tag_name"], url)


## Backup check: the "latest release" page redirects to the newest build's page.
func _check_latest_page(api_problem: String) -> void:
	_api_problem = api_problem
	_set_status("Проверяю обновления (запасной способ)…")
	var err: Error = _latest_request.request(LATEST_PAGE_URL % REPO, HEADERS)
	if err != OK:
		_fail("Нет связи с GitHub (%s; запасной способ: ошибка %d)." % [_api_problem, err])


func _on_latest_page_received(result: int, code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	var tag: String = ""
	# With redirects off, Godot reports the redirect itself as "redirect limit reached".
	var answered: bool = result == HTTPRequest.RESULT_SUCCESS or result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED
	if answered and code >= 300 and code < 400:
		for header: String in headers:
			if header.to_lower().begins_with("location:"):
				tag = header.substr(header.find(":") + 1).strip_edges().get_file()
	if not tag.begins_with(TAG_PREFIX):
		_fail("Нет связи с GitHub (%s; запасной способ: результат %d, код %d)." % [_api_problem, result, code])
		return
	_notes_label.text = ""
	_use_latest(tag, DOWNLOAD_URL % [REPO, tag, _asset_name()])


## Downloads `tag` from `url` unless it is already installed.
func _use_latest(tag: String, url: String) -> void:
	_latest_tag = tag
	if _latest_tag == _installed_tag and _is_installed(_installed_tag):
		_set_busy(false)
		_set_status("Установлена последняя версия. Можно играть!")
		return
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
	if _tray_supported:
		_hide_to_tray()
	else:
		get_tree().quit()


func _notification(what: int) -> void:
	# Window close button: hide to the tray instead of quitting.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _tray_supported:
		_hide_to_tray()


## Returns false (and quits) if another launcher is already running.
func _claim_single_instance() -> bool:
	if _instance_server.listen(INSTANCE_PORT, "127.0.0.1") == OK:
		return true
	# Port is busy: another launcher is running. Ask it to show itself.
	var peer := StreamPeerTCP.new()
	if peer.connect_to_host("127.0.0.1", INSTANCE_PORT) == OK:
		for i: int in 20:
			peer.poll()
			if peer.get_status() != StreamPeerTCP.STATUS_CONNECTING:
				break
			OS.delay_msec(25)
		peer.disconnect_from_host()
	get_tree().quit()
	return false


func _setup_tray() -> void:
	_tray_supported = DisplayServer.has_feature(DisplayServer.FEATURE_STATUS_INDICATOR)
	_tray.visible = _tray_supported
	if not _tray_supported:
		return
	get_tree().auto_accept_quit = false
	_tray_menu.add_item("Открыть", TrayItem.OPEN)
	_tray_menu.add_item("Играть", TrayItem.PLAY)
	_tray_menu.add_item("Проверить обновления", TrayItem.CHECK)
	_tray_menu.add_separator()
	_tray_menu.add_item("Выход", TrayItem.QUIT)
	_tray_menu.id_pressed.connect(_on_tray_item)


func _on_tray_item(id: int) -> void:
	match id:
		TrayItem.OPEN:
			_show_window()
		TrayItem.PLAY:
			_on_play_pressed()
		TrayItem.CHECK:
			check_for_updates()
		TrayItem.QUIT:
			get_tree().quit()


func _hide_to_tray() -> void:
	get_window().hide()
	if get_window().visible:
		# Fallback if the main window cannot be hidden.
		get_window().mode = Window.MODE_MINIMIZED


func _show_window() -> void:
	get_window().show()
	if get_window().mode == Window.MODE_MINIMIZED:
		get_window().mode = Window.MODE_WINDOWED
	get_window().grab_focus()
	DisplayServer.window_move_to_foreground()


func _fail(text: String) -> void:
	_set_busy(false)
	if _is_installed(_installed_tag):
		text += "\nМожно запустить установленную версию."
	_set_status(text)


func _set_busy(busy: bool) -> void:
	_busy = busy
	_check_button.disabled = busy
	_play_button.disabled = busy or not _is_installed(_installed_tag)
	if _tray_supported:
		_tray_menu.set_item_disabled(_tray_menu.get_item_index(TrayItem.PLAY), _play_button.disabled)
		_tray_menu.set_item_disabled(_tray_menu.get_item_index(TrayItem.CHECK), busy)
	_versions_label.text = "Установлена: %s    Последняя: %s" % [
		_installed_tag if not _installed_tag.is_empty() else "нет",
		_latest_tag if not _latest_tag.is_empty() else "?",
	]


func _set_status(text: String) -> void:
	_status_label.text = text
	if _tray_supported:
		# Windows limits tray tooltips to ~127 characters.
		_tray.tooltip = ("New Game: " + text.get_slice("\n", 0)).left(120)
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
