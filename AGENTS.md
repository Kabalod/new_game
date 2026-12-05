# AGENTS.md — правила для ИИ-ассистентов

Этот файл обязателен к прочтению **перед любой работой** с проектом (Claude, GPT, Cursor и любой другой ИИ).
Описание игры: `docs/GDD.md`. План задач: `docs/ROADMAP.md`.

Проект: hero defense в духе пользовательских карт Warcraft 3, 3D, ПК.
Движок: **Godot 4.7** (см. `config/features` в `project.godot`), язык **GDScript 4**.
Рендер: **Forward+** на ПК и в редакторе, **Compatibility (WebGL 2)** в браузере (`rendering_method.web` в `project.godot`).

**Основная проверка идёт в браузере.** После `git push` GitHub Actions (`.github/workflows/web.yml`) собирает веб-версию и выкладывает её на GitHub Pages примерно за 3–5 минут. Всё, что делается, обязано работать в веб-сборке (см. раздел 6).

---

## 1. Общение с владельцем проекта

- Владелец проекта не профессиональный программист. Все пояснения пиши **на русском, простым языком**.
- **Одна задача за раз.** Делай небольшие изменения, а не всё сразу.
- **Перед крупным изменением** (новая система, несколько файлов, переделка архитектуры) кратко опиши план и **дождись «ок»**.
- **После каждого изменения** напиши:
  1. что изменено (список файлов);
  2. **как проверить в браузере**: закоммитить и отправить (`git push`), дождаться сборки (вкладка Actions на GitHub), открыть ссылку игры, что нажать и что должно произойти. Для быстрой проверки можно также запустить в редакторе (F5);
  3. что сделать руками в редакторе, если это нужно.
- Если чего-то не знаешь или в задаче не хватает данных, **спроси**, а не выдумывай. Открытые вопросы помечены в `docs/GDD.md` словом `РЕШИТЬ:`.
- Не делай того, о чём не просили (лишние рефакторинги, «улучшения» в других файлах).

## 2. Только Godot 4 и GDScript 4

Код в стиле Godot 3 **запрещён**. Модели часто путают версии, поэтому проверяй себя по таблице:

| ❌ Godot 3 (запрещено) | ✅ Godot 4 (правильно) |
|---|---|
| `yield(obj, "signal")` | `await obj.signal` |
| `connect("pressed", self, "_on_pressed")` | `pressed.connect(_on_pressed)` |
| `emit_signal("died")` | `died.emit()` |
| `export var hp = 10` | `@export var hp: int = 10` |
| `onready var x = $X` | `@onready var x: Node3D = $X` |
| `tool` | `@tool` |
| `var x setget set_x, get_x` | `var x: int: set(value): ... get: ...` |
| `KinematicBody` / `KinematicBody2D` | `CharacterBody3D` / `CharacterBody2D` |
| `move_and_slide(velocity, Vector3.UP)` | задать `velocity`, затем `move_and_slide()` без аргументов |
| `Spatial` | `Node3D` |
| `MeshInstance`, `Camera`, `Area`, `RayCast` | `MeshInstance3D`, `Camera3D`, `Area3D`, `RayCast3D` |
| `RayCast.cast_to` | `RayCast3D.target_position` |
| `Navigation`, `NavigationMeshInstance`, `get_simple_path()` | `NavigationRegion3D` + `NavigationAgent3D` (`target_position`, `get_next_path_position()`) |
| `translation` | `position` |
| `scene.instance()` | `scene.instantiate()` |
| `get_tree().change_scene("res://...")` | `get_tree().change_scene_to_file("res://...")` |
| `PoolStringArray`, `PoolVector3Array` | `PackedStringArray`, `PackedVector3Array` |
| `rand_range()`, `deg2rad()`, `stepify()`, `str2var()` | `randf_range()`, `deg_to_rad()`, `snapped()`, `str_to_var()` |
| `OS.get_ticks_msec()` | `Time.get_ticks_msec()` |
| `BUTTON_LEFT`, `BUTTON_RIGHT` | `MOUSE_BUTTON_LEFT`, `MOUSE_BUTTON_RIGHT` |
| `File`, `Directory` | `FileAccess`, `DirAccess` |
| узел `Tween` | `var t := create_tween()` |
| `funcref(obj, "m")` | `Callable(obj, "m")` или просто `obj.m` |
| `.empty()` | `.is_empty()` |
| `Engine.editor_hint` | `Engine.is_editor_hint()` |
| `get_world()` | `get_world_3d()` |
| `remote`, `master`, `puppet` | `@rpc(...)` |

Если сомневаешься, существует ли метод или класс в Godot 4.7, скажи об этом прямо, а не угадывай.

## 3. Стиль GDScript

- **Статическая типизация везде, где возможно**: у переменных, параметров, возвращаемых значений, `@export`, `@onready`, у массивов (`Array[EnemyData]`) и словарей (`Dictionary[String, int]`).
  ```gdscript
  @export var data: HeroData
  @onready var agent: NavigationAgent3D = $NavigationAgent3D
  var _target: Unit = null

  func take_damage(amount: float, source: Unit) -> void:
  ```
- Для повторно используемых скриптов используй `class_name`.
- Имена: файлы и папки в `snake_case`, классы в `PascalCase`, функции и переменные в `snake_case`, константы в `UPPER_CASE`, приватные члены начинаются с `_`.
- Один скрипт отвечает за одну вещь. Если скрипт длиннее ~300 строк, предложи разделить его.
- Без «магических чисел» в игровой логике (см. раздел 4).
- Узлы по пути (`$A/B/C`) ищи только внутри своей сцены. Не обращайся к узлам чужих сцен через `get_node("../../..")`.

## 4. Данные игры — в Resource-файлах

- **Урон, здоровье, скорость, цены, награды, кулдауны, состав волн** и т.п. хранятся в Resource-файлах (`.tres`) в папке `data/`, **а не в коде**.
- Класс ресурса описывается скриптом с `class_name ... extends Resource` и полями `@export` (например, `scripts/units/hero_data.gd` → `data/heroes/*.tres`).
- В скрипты такие данные попадают через `@export var data: SomeData`.
- Допустимые константы в коде: технические (имена групп, слои коллизий, допуски вроде `0.01`).

Папки `data/`: `heroes/`, `abilities/`, `items/`, `enemies/`, `waves/`.

## 5. Архитектура и связь между системами

- Системы общаются **через сигналы**. Узел сообщает «со мной что-то случилось» (`died`, `health_changed`, `wave_started`), а не управляет чужими узлами напрямую.
- Правило: **«вызов вниз, сигнал вверх»**. Родитель может вызывать методы детей, а ребёнок только испускает сигналы.
- Глобальные события (смерть юнита, золото, начало и конец волны) идут через одну автозагрузку-шину событий (`scripts/core/event_bus.gd`, когда она появится). Не плодить автозагрузки без согласования.
- Избегай жёстких зависимостей: не ищи узлы по абсолютным путям (`/root/Main/...`), используй `@export`-ссылки, группы или сигналы.
- Герой и враги строятся на общей основе «юнит» (здоровье, приказы, атака), чтобы логику не дублировать.

Структура папок:
```
scenes/   main, units, ui, levels      — сцены (.tscn)
scripts/  core, units, abilities, items, waves, ui — скрипты (.gd)
data/     heroes, abilities, items, enemies, waves — параметры (.tres)
assets/   models, textures, audio, fonts, vfx      — графика и звук
docs/     GDD.md, ROADMAP.md
```

## 6. Ограничения веб-сборки

Игра должна работать в браузере. Поэтому:
- Используй только возможности, которые поддерживает рендер **Compatibility**. **Запрещены**: SDFGI, VoxelGI, SSAO, SSIL, SSR, объёмный туман, compute-шейдеры, `RenderingDevice`. Если эффект есть только в Forward+, предупреди и предложи замену.
- Сборка **однопоточная**: не используй `Thread`, `WorkerThreadPool` и `Semaphore` для игровой логики, не полагайся на фоновую загрузку.
- Только GDScript: никаких C# и GDExtension (в вебе не поддерживаются).
- **Горячие клавиши браузера не перехватываются**: Ctrl+W (закрыть вкладку), Ctrl+T, Ctrl+N, Ctrl+Tab, F11 и т.п. Не назначай на них игровые действия.
- Звук в браузере включается только после первого клика или нажатия клавиши игрока, это нормально.
- Сохранения через `user://` в вебе хранятся в браузере (IndexedDB).
- Следи за размером ресурсов: всё скачивается при каждом открытии ссылки.
- `export_presets.cfg` и `.github/workflows/web.yml` меняй только по прямой просьбе.

## 7. Опасные файлы

- **Никогда не редактируй папку `.godot/`** и файлы **`*.import`**. Их создаёт и обновляет сам Godot.
- **`.tscn` и `.tres`** править текстом можно только аккуратно:
  - не меняй и не удаляй `uid="..."`, `[ext_resource ... id="..."]`, `[sub_resource ... id="..."]` без необходимости;
  - если добавляешь ресурс, следи, чтобы `id` был уникальным, а `load_steps` в заголовке был корректным;
  - не переименовывай и не перемещай файлы, на которые ссылаются сцены, иначе ссылки сломаются.
  - **Если сомневаешься**, не правь файл, а объясни пошагово, что сделать руками в редакторе Godot.
- **`project.godot`** правь только по необходимости (действия ввода, автозагрузки, главная сцена, слои). Каждое изменение называй явно.
- Не удаляй файлы без явного разрешения.

## 8. Git

- Сообщения коммитов **на английском**, коротко и по делу, в повелительном наклонении: `Add hero move command`, `Fix attack cancel on stop`.
- Один коммит — одна логическая задача.
- Не коммить `.godot/`, сборки (`build/`) и временные файлы (см. `.gitignore`).
- Каждый `git push` в `main` обновляет веб-версию игры по ссылке.
