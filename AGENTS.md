# AGENTS.md — правила для ИИ-ассистентов

Этот файл обязателен к прочтению **перед любой работой** с проектом (Claude, GPT, Cursor и любой другой ИИ).
Описание игры: `docs/GDD.md`. План задач: `docs/ROADMAP.md`.

Проект: hero defense в духе пользовательских карт Warcraft 3, 3D, ПК.
Движок: **Godot 4.7** (см. `config/features` в `project.godot`), язык **GDScript 4**.
Рендер: **Forward+**. Целевая платформа: **Windows** (ПК).

**Основная проверка идёт через лаунчер на Windows.** После `git push` GitHub Actions (`.github/workflows/build.yml`) собирает игру и публикует её в GitHub Releases как `build-<N>`. Лаунчер (`tools/launcher/`) сам скачивает новую сборку и запускает игру (см. раздел 6).

---

## 1. Общение с владельцем проекта

- Владелец проекта не профессиональный программист. Все пояснения пиши **на русском, простым языком**.
- **Одна задача за раз.** Делай небольшие изменения, а не всё сразу.
- **Перед крупным изменением** (новая система, несколько файлов, переделка архитектуры) кратко опиши план и **дождись «ок»**.
- **После каждого изменения** напиши:
  1. что изменено (список файлов);
  2. **как проверить**: `git push` → дождаться зелёной галочки в Actions (3–5 минут) → запустить лаунчер (он сам скачает новую версию) → «Играть»; затем что нажать и что должно произойти. Для быстрой проверки можно также запустить в редакторе (F5);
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
- Уже есть автозагрузка `GameSettings` (`scripts/core/game_settings.gd`): настройки игрока (полный экран, громкость), сохраняются в `user://settings.cfg`.
- Пути главных сцен хранятся в `ScenePaths` (`scripts/core/scene_paths.gd`): главное меню `scenes/main/main_menu.tscn` (стартовая сцена) и игра `scenes/main/game.tscn`.
- Избегай жёстких зависимостей: не ищи узлы по абсолютным путям (`/root/Main/...`), используй `@export`-ссылки, группы или сигналы.
- Герой и враги строятся на общей основе «юнит» (здоровье, приказы, атака), чтобы логику не дублировать.
- `Unit` (`scripts/units/unit.gd`): приказы `order_move/attack/stop/hold`, цикл атаки (замах → удар → добивание → перезарядка), `take_damage`, сигналы `health_changed`, `died`, `order_changed`, `attack_phase_changed`. Сторона задаётся полем `team` (PLAYER/ENEMY). Живые юниты лежат в группе `units`.
- `Hero` (`scripts/units/hero.gd`, наследник `Unit`) с данными `HeroData`: характеристики, мана, опыт и уровни, навыки (`cast_ability`, `learn_ability`). Числа статов юнита всегда брать через `get_max_health()`, `get_attack_damage()`, `get_move_speed()` и т. п., а не напрямую из `data`: на них влияют уровень и буфы.
- Навык = `AbilityData` (`data/abilities/*.tres`: имя, мана, перезарядка по уровням) + `effect`, подкласс `AbilityEffect` (`scripts/abilities/`) со своими числами. Временные эффекты делаются через `UnitBuff` и `Unit.add_buff`.
- Выделение и приказы: `PlayerController` (сигнал `selection_changed`). ЛКМ по пустому месту снимает выделение, рамка ЛКМ (`SelectionBox`) выделяет героя. A + ЛКМ даёт `order_attack_move`, Shift передаёт `queued = true` (очередь приказов в `Unit`). WASD двигает камеру (`camera_alt_*`), только пока герой не выделен: иначе это клавиши приказов. Нижняя панель `GameHud` (`scenes/ui/game_hud.tscn`) показывает выделенный юнит; позже для здания-магазина там будет ассортимент.
- Правила партии: `GameState` (жизни, золото, воскрешение героя, поражение с паузой дерева). Волны: `WaveManager` + ресурсы `WaveSet` / `WaveData` / `WaveEntry` (`data/waves/`). База `PlayerBase` (`scripts/buildings/base.gd`) сообщает `enemy_reached`. Лавка `Shop` (`scripts/buildings/shop.gd`) хранит список `ItemData` (`data/items/`). Инвентарь у `Hero` (`items`, `add_item`, `use_item`).
- Уровень `scenes/levels/arena.tscn` сгенерирован скриптом, навигационная сетка в нём запечена. Если двигаешь стены, лавку или замок, перепеки сетку (в редакторе: выделить NavigationRegion3D → Bake NavigationMesh).
- **Главное правило толпы (как в WC3): юниты никогда не проходят друг сквозь друга.** Все юниты сталкиваются (collision_mask = 6: препятствия + юниты) и обходят друг друга через уклонение NavigationAgent3D (RVO). Движение в толпе живёт в `UnitMover` (`scripts/units/unit_mover.gd`), внешний вид юнита (размер, вспышка, подсветка, смерть) в `UnitLook` (`scripts/units/unit_look.gd`). Ближний бой ищет свободное место вокруг цели (`UnitMover._find_attack_slot`); если мест нет, юнит ждёт за спинами (`is_waiting`). Дальний бой (есть `projectile_scene`) стреляет поверх толпы; `attack_is_magic` игнорирует броню. Не отключай столкновения между юнитами ради «чтобы не застревали»: чини застревание в логике движения.
- Оружие юнита: узел `Visual/Weapon` со скриптом `WeaponSwing` (`scripts/units/weapon_swing.gd`). Он слушает `attack_phase_changed` и показывает замах (отводит оружие), удар (резкий взмах), отмену (оружие падает в покой). Позы задаются в инспекторе; `windup_only` — деталь, видимая только во время замаха (стрела, свечение посоха).
- Новые юниты ставь на свободное место (как `WaveManager._find_spawn_spot`), иначе тела появятся друг в друге.
- Дочерние узлы-компоненты юнита слушают его сигналы: `HealthBar` (полоса HP), `OrderLabel` (отладочная надпись, F3), `EnemyAI` (мозг врага: агрессия и возврат домой). Ввод игрока превращает в приказы `PlayerController`.

- Второй режим «Битва баз» (`scenes/main/lane_game.tscn`, скрипты в `scripts/lane/`, данные в `data/lane/`): `LaneMatch` ведёт партию (выбор фракции, волны, победа, перепечка навигации при стройке), `LaneSide` — один игрок (золото, замок, здания, выпуск войск), `LaneAI` — компьютер, `LaneController` — ввод (стройка с «призраком», выбор, улучшение), `LaneHud` (`scripts/ui/lane_hud.gd`) — экран режима, собранный в коде: внизу миникарта `LaneMinimap` (`scripts/ui/lane_minimap.gd`, мир `LaneMinimap.MAP`), окно выбранного и карточка команд (кнопки через `_add_service_button`, меню `_card_menu`: `MENU_BUILD/ECONOMY/LEARN/HEROES/SHOP/FORGE`, перестраивается при смене `_make_card_key()`, Esc закрывает меню через `close_card_menu`). Клавиши стройки работают только при выбранном строителе (`LaneController.select_builder`, действие `select_builder` = B). Здание `LaneBuilding` (`scenes/lane/lane_building.tscn`) — это `Unit` без атаки (`can_attack()` = нет урона), поэтому войска бьют его как обычную цель; `NavigationObstacle3D` вырезает его из навигации. Карта: лес `LaneForest` (`scripts/lane/lane_forest.gd`, узел `NavigationRegion3D/Forest`) строится при запуске из прямоугольников `blocks`: деревья через MultiMesh, стена на слое препятствий и `NavigationObstacle3D`, вырезающий лес из навигации; промежуток между блоками — дорога. Зоны сбора — `LaneMatch.player_rally/enemy_rally`: `LaneSoldier` сначала идёт в зону сбора, потом к вражескому замку. Войска — обычные сцены юнитов: `LaneSide` заменяет им данные (`BuildingData.unit_data`), убирает `EnemyAI`, красит тело в цвет стороны и добавляет `LaneSoldier` (атака с передвижением к вражескому замку). Летающие юниты: `UnitData.is_flying` и `flying_height`. `Unit._lift_into_air` поднимает тело и вид, оставляет тень, переносит тело на слой 4 «air» (значение 8, `Unit.AIR_LAYER`): летуны толкаются только между собой. `UnitMover` ведёт их напрямую, без навигации и уклонения. Кого можно бить, решает `Unit.can_target`: летающего — только дальний бой с `UnitData.hits_air`. Снаряды целятся в `Unit.get_aim_point()`. Площадные удары (`StompEffect`) летающих не задевают, если у эффекта не включено `hits_air`. Урон по площади: `UnitData.splash_radius` + снаряд `SplashProjectile` (`scripts/effects/splash_projectile.gd`, сцена `scenes/effects/siege_shell.tscn`): летит дугой в точку цели, урон спадает линейно от точки до края радиуса (`SplashProjectile.falloff`), летающих и своих не задевает. Осадная машина — сцена `scenes/units/siege_engine.tscn`. Башни: `BuildingData.is_tower`, список `FactionData.towers` (кнопки и клавиши идут после зданий, `FactionData.get_build_list()`), данные в `data/lane/towers/`. Атака башни — в `BuildingData.stats`, стреляет обычная логика простоя `Unit`. Линии башен — `LaneMatch.player_tower_lines/enemy_tower_lines` → `LaneSide.tower_lines`, места через `LaneSide.get_tower_spots()` с шагом `LaneRules.tower_spot_step`, лимит `LaneRules.max_towers` отдельно от `max_buildings`. Улучшения башни применяются к ней самой (`LaneBuilding._upgrade_tower`). Круг дальности — `LaneBuilding.make_range_ring`. Падение башни: `free_on_death = false`, `LaneBuilding._fall_asleep` / `_wake_up` (через `Unit.revive`, StatSkill-баффы навыков выдаются заново), время — `BuildingData.repair_time`; спящая башня остаётся в `LaneSide.buildings` и держит место. Доход улучшения — `BuildingUpgrade.gold_per_wave`, сумма — `LaneBuilding.get_gold_per_wave()`. Ресурсы: `LaneSide.gold/wood/stone/food`, `get_income(kind)`, `can_pay/pay/missing_text`, цены — словари `{&"gold", &"wood", &"stone"}` из `BuildingData.get_cost()` / `BuildingUpgrade.get_cost()`; добыча — `*_per_wave` у здания и улучшений; еда за воина — `BuildingData.food_per_unit`. Хозяйство — `FactionData.economy` (`data/lane/economy/`), `BuildingData.behind_base` (площадка `LaneSide.economy_zone`), `max_count`, `service` (FORGE/BANK), `prop` (украшение). Строители: `LaneBuilder` (`scripts/lane/lane_builder.gd`) — мозг юнита-строителя (сцена и данные в `LaneRules.builder_scene/builder_data`), берёт стройку через `LaneSide.take_build_job`; строитель один (`LaneSide.builder`), `Unit.invulnerable` и вне группы `units` (его никто не находит как цель), предел по X — `LaneSide.get_builder_limit_x()` (дальний край линий башен). Стройка — `LaneBuilding.start_construction/add_work/finish_construction`, `is_ready()`, улучшение по времени — `start_upgrade`/`is_upgrading()`, `is_working()` = достроено и живо; время — `LaneRules.work_time`. В тестах, где нужны готовые здания, вызывать `finish_construction()`. Герои режима: `Hero` с данными `data/lane/heroes/{paladin,sorcerer,ranger}.tres` (список `LaneRules.heroes`, навыки в `data/lane/heroes/abilities/`), на стороне — `LaneSide.heroes` (по слоту на героя, null = нет), покупка — `LaneSide.buy_hero(index)`, автоуправление — узел `LaneHeroBrain` (`scripts/lane/lane_hero_brain.gd`), отряд и рамка — `LaneController.squad/set_squad/set_active_hero/focus_hero` (строитель в отряде — флаг `squad_builder`; рамка отслеживается в `_input`, чтобы отпускание над HUD тоже срабатывало), карточки и окно отряда — `LaneHeroPanels` (`scripts/ui/lane_hero_panels.gd`), портреты — `BuildIcons.make_hero_icon`; зелья — `ItemData` режима героя (`data/lane/potions/`, список `LaneRules.potions`, стопка `ItemData.max_stack`, `Hero.can_add_item/count_item`), покупка — `LaneSide.buy_potion`, покупатель у замка — `LaneSide.get_shop_buyer/set_shop_buyer/is_at_shop` (`LaneRules.shop_range`, красная стрелка `ShopArrow` в `LaneController`), неуязвимость — бафф `UnitBuff.invulnerable` (`Unit.is_invulnerable()`, оболочка `InvulnerableShell`), проход сквозь своих — узел `GhostWalk` (`scripts/units/ghost_walk.gd`: исключения столкновений с союзниками и выключенное уклонение); «нет цели» у навыка — `AbilityEffect.get_cast_problem`; неуязвимых не выбирает целью `Unit.can_target` (поиск неуязвимого врага — `Unit.find_invulnerable_hostile`), надпись «Цель неуязвима» — сигнал `LaneController.notice` → `LaneHud.show_notice`; прогресс погибшего — `LaneSide.hero_saved[index]` (`Hero.save_progress/restore_progress`), опыт — `LaneSide.give_hero_experience`; пассивный навык — `AbilityData.passive_all_attributes`. Предметы: `LaneItemData` (не путать с `ItemData` режима героя) (`data/lane/items/*.tres`, список в `LaneRules.items`), инвентарь — `LaneSide.items` (null = пустой слот), `buy_item/sell_item/drop_item/pick_up`; действие предметов — узел `BuilderItems` на строителе (палочка стреляет, ауры дают баффы `UnitBuff` с `move_speed_bonus`/`life_steal`, продлеваются `Unit.extend_buff`); вампиризм считается в `Unit._hit`. Сундук — `ItemChest`, поручения строителю — `LaneBuilder.give_task`, ход по ПКМ — `LaneBuilder.order_move` (стоит, пока `holding`; `resume_work` после новой постройки), стройки берутся по порядку постановки (`LaneSide.take_build_job`). Мана не-героев — узел `UnitMana` (`scripts/units/unit_mana.gd`, создаёт `CastSkill.attach`), `AutoCaster` тратит `AbilityData.mana_cost`, если у юнита есть `UnitMana`; множитель восстановления — `Unit.mana_regen_multiplier`. Кузница — `LaneForge` (`scripts/lane/lane_forge.gd`), уровни в `LaneSide.research`, применяются при выходе воина; банк — `LaneSide.buy_income/sell_resource/buy_resource`, числа в `LaneRules`. Двойной клик — `LaneController.select_all_like`, группа `group`, сигнал `group_changed`. Продажа — `LaneSide.sell` / `get_sell_price` (`LaneRules.sell_refund`), здание уходит через `LaneBuilding.remove_sold`; у уходящего здания `_stop_blocking_paths` выключает `affect_navigation_mesh`, чтобы перепечка навигации не оставила дыру. Ядерный удар — `LaneSide.check_nuke` / `nuke` → узел `NukeStrike` (`scripts/lane/nuke_strike.gd`), числа в `LaneRules` (группа Nuclear strike), базы сторон — `LaneMatch.player_base/enemy_base` → `LaneSide.base_area`; прицел — режим `_aiming_nuke` в `LaneController`; компьютер — `LaneAI._try_nuke`. Производительность: поиск соседей идёт через `UnitGrid` (`scripts/units/unit_grid.gd`, сетка 4 м, перестраивается раз за физический кадр) — не перебирать группу `units` в частых проверках. Режим «Битва баз» работает на 30 физических тактах с интерполяцией физики (`LaneMatch.PHYSICS_TICKS`, восстанавливается при выходе): объекты, которые двигаются в `_process`, ставить в `PHYSICS_INTERPOLATION_MODE_OFF`, а для экранных привязок брать `get_global_transform_interpolated()`. Новые узлы сбрасывают интерполяцию сами (`LaneMatch._on_node_added`). Модели: `UnitData.model` → `UnitModelData` (`scripts/units/unit_model_data.gd`, файлы в `data/lane/models/`: сцена .glb, масштаб, скрытые части, предметы в руках, имена анимаций), применяет `UnitModel` (`scripts/units/unit_model.gd`: заменяет детей `Visual`, анимации стоит/идёт/удар/каст/работа/смерть, кольцо цвета стороны — `Unit.set_team_color`; вражеские герои — `Unit.mark_as_enemy_hero` из `LaneSide.paint_hero`: шейдер `assets/shaders/enemy_tint.gdshader` как постоянный `material_overlay` через `UnitLook.set_tint`, рамка — `HealthBar.set_frame_color`; полоски воинов только при Alt (действие `show_health_bars`, флаг `HealthBar.only_on_alt` ставит `LaneMatch`), у героев и зданий всегда, цвет — `LaneRules.enemy_hero_color`); анимация удара запускается в `Unit._set_attack_phase`, каста — `Unit.play_cast_animation` (из `Hero.cast_ability` и `AutoCaster`), у навыка — `AbilityData.cast_animation` и `cast_effect` (вспышка `CastBurst`, `scenes/effects/cast_burst.tscn`). Анимации общие для всех юнитов одного файла: не менять у них ничего, кроме повтора (loop) для стоит/идёт/работа. Здания: `BuildingData.model_name` + `model_width`, файл `assets/models/kaykit/buildings/<цвет>/building_<имя>_<цвет>.gltf`, цвет стороны — `LaneRules.player_model_color/enemy_model_color` → `LaneSide.model_color` → `LaneBuilding.model_color`. Модели KayKit — CC0, лицензии лежат рядом (`assets/models/kaykit/LICENSE_*.txt`). Картинки кнопок стройки рисует `BuildIcons` (`scripts/ui/build_icons.gd`): по SubViewport с отдельным миром на иконку, модель — `Visual` из сцены воина или `LaneBuilding.make_preview()` для башен. Заклинания магической башни — `BlastEffect` (`scripts/abilities/blast_effect.gd`): удар по площади вокруг ближайшего врага. Навыки улучшений — `UnitSkill` (`StatSkill`, `OnHitSkill` + `OnHitWatcher`, `CastSkill` через `AutoCaster`).

Структура папок:
```
scenes/   main, units, ui, levels      — сцены (.tscn)
scripts/  core, units, abilities, items, waves, ui — скрипты (.gd)
data/     heroes, abilities, items, enemies, waves — параметры (.tres)
assets/   models, textures, audio, fonts, vfx      — графика и звук
docs/     GDD.md, ROADMAP.md
```

## 6. Сборки и лаунчер

- `.github/workflows/build.yml` при каждом push в `main` собирает игру (Windows и Linux) и лаунчер, публикует релиз `build-<N>` и хранит последние 10 сборок.
- `tools/launcher/` — **отдельный проект Godot** (лаунчер). Основной проект его не видит (`tools/.gdignore`). Не путай их: игровой код не должен попадать в лаунчер и наоборот.
- Лаунчер на Windows живёт в трее: крестик и «Играть» прячут окно туда, каждые 5 минут он сам проверяет и скачивает новую сборку. Работает в одном экземпляре (локальный порт 47631).
- Номер сборки (`build-<N>`) workflow записывает в `application/config/version` перед экспортом; главное меню показывает его в углу (в редакторе — `dev`).
- Имена файлов `NewGame.exe`, `game-windows.zip`, тег `build-*` и репозиторий `Kabalod/new_game` связаны между workflow, `export_presets.cfg` и `tools/launcher/launcher.gd`. Меняешь одно — меняй всё и предупреди.
- `export_presets.cfg`, `.github/workflows/build.yml` и `tools/launcher/` меняй только по прямой просьбе.
- Только GDScript (без C#/.NET): так сборка проще и не требует .NET SDK.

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
- Каждый `git push` в `main` выпускает новую сборку игры для лаунчера.
