# New Game (рабочее название)

Hero defense для ПК в духе пользовательских карт Warcraft 3: игрок управляет одним героем и защищает базу от волн монстров. 3D, камера сверху под наклоном. На первом этапе графика из простых фигур.

**Движок:** Godot 4.7, язык GDScript 4, рендер Forward+. Платформа: Windows.

## Как поиграть (лаунчер)

1. Скачайте **`Launcher.exe`** со страницы [Releases → Launcher](https://github.com/Kabalod/new_game/releases/tag/launcher) (один раз).
2. Запустите. Windows может предупредить «Система Windows защитила ваш компьютер», потому что у программы нет платной подписи: **«Подробнее» → «Выполнить в любом случае»**.
3. Лаунчер сам найдёт последнюю сборку, скачает её и включит кнопку **«Играть»**.

Новая сборка появляется автоматически через 3–5 минут после каждого `git push` в `main`. Игра и настройки лаунчера лежат в `%APPDATA%\NewGameLauncher`.

## Как открыть

1. Установите [Godot 4.7](https://godotengine.org/download) (обычную версию, не .NET).
2. Запустите Godot → **Import** → выберите файл `project.godot` в этой папке.
   Или из терминала: `godot project.godot`
3. **F5** запускает игру.

## Сборки

- Автоматически: `.github/workflows/build.yml` при каждом push в `main` собирает игру (Windows и Linux) и лаунчер, публикует релиз `build-<N>` и хранит последние 10 сборок. Ход сборки виден во вкладке **Actions**.
- Вручную: `godot --headless --export-release "Windows" build/windows/NewGame.exe` (нужны шаблоны экспорта Godot 4.7.2).
- Лаунчер — отдельный проект Godot в `tools/launcher/`.

## Документация

| Файл | Что внутри |
|---|---|
| [`AGENTS.md`](AGENTS.md) | Главные правила для ИИ-ассистентов (Claude, GPT, Cursor). **Читать перед любой работой.** |
| [`.cursor/rules/godot.mdc`](.cursor/rules/godot.mdc) | Краткая версия правил, которую Cursor применяет автоматически |
| [`docs/GDD.md`](docs/GDD.md) | Дизайн-документ: концепция, управление, объём MVP |
| [`docs/ROADMAP.md`](docs/ROADMAP.md) | План задач с критериями проверки |

## Структура

```
scenes/   сцены (main, units, ui, levels)
scripts/  скрипты (core, units, abilities, items, waves, ui)
data/     параметры игры в Resource-файлах (heroes, abilities, items, enemies, waves)
assets/   модели, текстуры, звук, шрифты, эффекты
docs/     документация
tools/    лаунчер (отдельный проект Godot)
```

## Git LFS

Крупные файлы (`.glb`, `.fbx`, `.png`, `.wav`, `.ogg`) хранятся через Git LFS. Перед добавлением таких файлов установите его: `git lfs install`.
