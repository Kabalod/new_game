# New Game (рабочее название)

Hero defense для ПК в духе пользовательских карт Warcraft 3: игрок управляет одним героем и защищает базу от волн монстров. 3D, камера сверху под наклоном. На первом этапе графика из простых фигур.

**Движок:** Godot 4.7 (рендер Forward+), язык GDScript 4.

## Как открыть

1. Установите [Godot 4.7](https://godotengine.org/download) (обычную версию, не .NET).
2. Запустите Godot → **Import** → выберите файл `project.godot` в этой папке.
   Или из терминала: `godot project.godot`
3. **F5** запускает игру.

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
```

## Git LFS

Крупные файлы (`.glb`, `.fbx`, `.png`, `.wav`, `.ogg`) хранятся через Git LFS. Перед добавлением таких файлов установите его: `git lfs install`.
