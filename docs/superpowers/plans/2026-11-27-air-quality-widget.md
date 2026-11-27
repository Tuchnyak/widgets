# Air Quality AM Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Плазмоид с одним цветным кольцом и числом AQI для Еревана или района.

**Architecture:** Один QML-файл по образцу `claude-usage/contents/ui/main.qml`. Два
`Plasma5Support.DataSource` (`executable`): первый раз в минуту читает конфиг,
второй раз в 10 минут запрашивает API; смена slug меняет команду второго и запускает
запрос сразу.

**Tech Stack:** QML, KDE Plasma 6, `sh`, `sed`, `curl`.

**Spec:** `docs/superpowers/specs/2026-11-27-air-quality-widget-design.md`

## Global Constraints

- Каталог `air-quality-am/`, id `local.air-quality-am`, версия `0.1.0`, лицензия MIT.
- Конфиг `~/.config/air-quality-am/config.txt`.
- URL `https://airquality.am/ru/air-quality-app/v1/region/{slug}.json`, `User-Agent: air-quality-am-plasmoid/0.1`.
- slug: `^[a-z0-9-]+$`.
- Зависимости времени выполнения: только `curl` и стандартные утилиты shell.
- Тексты интерфейса по-русски, комментарии в коде по-английски.
- Корневые README и `claude-usage/` не меняются.
- Автотесты в репозиторий не добавляются; проверочные скрипты живут в scratchpad.
- `git commit` только по явной просьбе пользователя.

## Review Focus

- Конфиг с CRLF, отступами и пробелами в конце: место читается правильно (Task 1).
- Пустой существующий конфиг: не перезаписывается, виджет серый с причиной (Task 1).
- HTTP 200, но `aqi` равен `null` или нет `measurement_time`: серое, не «0, зелёный» (Task 2).
- Ответ по прежнему месту после переключения: игнорируется (Task 2).
- Сон ноутбука: после пробуждения старое значение серое не позже чем через минуту (Task 2).

---

### Task 1: Метаданные и чтение конфига

**Files:**
- Create: `air-quality-am/metadata.json`
- Create: `air-quality-am/contents/ui/main.qml`

**Interfaces:**
- Produces: `readonly property string configCommand` — склейка строковых литералов в
  двойных кавычках, без выражений; в stdout первое место с `>>>` без пробелов и `\r`
  по краям, либо пусто.

- [ ] **Step 1: Проверочный скрипт `$SCRATCH/test_config.py`.** Берёт литералы
  `configCommand` из `main.qml` (`ast.literal_eval` каждого), выполняет
  `sh -c <команда>` с временным `HOME`, путь к которому содержит пробел. Проверки:

| Конфиг до запуска | stdout | Файл после |
|---|---|---|
| нет файла | `arabkir` | 12 строк из spec, байт в байт |
| `"- yerevan\r\n  >>>  kentron  \r\n"` | `kentron` | не изменён |
| `">>> avan\n>>> erebuni\n"` | `avan` | не изменён |
| `"- avan\n"` | пусто | не изменён |
| пустой файл | пусто | не изменён |
| `">>> a;rm -rf x\n"` | `a;rm -rf x` (отсеивает QML) | не изменён |

- [ ] **Step 2: Запустить, увидеть FAIL** (нет `main.qml`).
- [ ] **Step 3: Создать `metadata.json`** по образцу `claude-usage/metadata.json`
  (`Name`: `Air Quality AM`, `Category`: `Environment and Weather`, `Icon`: `weather-fog`)
  и `main.qml` с `PlasmoidItem` и `configCommand`.
- [ ] **Step 4: `python3 -I $SCRATCH/test_config.py`** — все 6 случаев PASS.

### Task 2: Запрос, состояние, кольцо и плашка

**Files:**
- Modify: `air-quality-am/contents/ui/main.qml`

**Interfaces:**
- Consumes: `configCommand`.
- Produces: `fetchCommand(slug: string): string`; состояние `slug: string`,
  `configError: string`, `reading: var` (`null` или `{title, aqi, pm25, pm10, measured: Date}`),
  `failed: bool`, `now: date`.

Решения:
- Источник конфига: `interval: 60000`; каждый ответ обновляет `now`.
- Источник данных: `interval: 600000`, `connectedSources` пуст при пустом `slug`.
  Ответ принимается, только если `source === fetchCommand(slug)`.
- `fetchCommand`: `curl -sS --max-time 15 -A <UA> -w '\n%{http_code}' <URL>`.
- Смена `slug` сбрасывает `reading` и `failed`.
- Успех: код 200, JSON, `aqi` — число `>= 0`, `measurement_time` разбирается в дату.
  `title` при отсутствии равен slug. `pm2.5` / `pm10` не числа → `–`.
- `stale`: `now - reading.measured > 3600000`. Кольцо серое
  (`Kirigami.Theme.disabledTextColor`) при `configError`, `failed`, `stale` или без `reading`.
- Цвета по `Math.round(aqi)`: `<=50` `#2ea44f`, `<=100` `#e6c200`, `<=150` `#f57c00`,
  `<=200` `#d32f2f`, `<=300` `#8e44ad`, выше `#795548`.
- Категории в том же порядке: «Чистый воздух», «Небольшое загрязнение»,
  «Опасный для чувствительных людей», «Вредный воздух», «Очень вредный воздух»,
  «Чрезвычайно опасное загрязнение».
- Кольцо: `stroke = max(2, d * 0.16)`, цифра `d * 0.48`, `Text.Fit`,
  `minimumPixelSize: 6`, один `PathAngleArc` на 360°.
- Размеры: `side`, `minSide`, `Layout.*` как в `claude-usage`, но на одно кольцо.
- Плашка: `toolTipMainText` = `<title>: AQI <n>`; `toolTipSubText` — категория,
  `PM2.5: <v> мкг/м³`, `PM10: <v> мкг/м³`, `Замер в HH:mm`; при `failed || stale`
  строка «Данные устарели».
- Без `reading`: заголовок «Качество воздуха», текст — `configError`, иначе
  «Не удалось получить данные» при `failed`, иначе «Загрузка…».
- `configError`: «В конфиге не выбрано место (отметьте строку знаками >>>)» или
  «Недопустимое название места в конфиге (только a-z, 0-9, -)», затем путь к конфигу.

- [ ] **Step 1: Стенд в `$SCRATCH`.** Подставной `curl` в `$SCRATCH/fakebin`,
  печатающий содержимое `$SCRATCH/response`; временный `HOME`. Код виджета ради
  проверки не меняется.
- [ ] **Step 2: Реализовать** по списку решений.
- [ ] **Step 3: `qmllint air-quality-am/contents/ui/main.qml`** — без ошибок синтаксиса.
- [ ] **Step 4: Прогон на стенде.** Ожидания:

| Подстановка | Кольцо / число | Плашка |
|---|---|---|
| aqi 50, 100, 150, 151, 201, 301 | green, yellow, orange, red, purple, brown | своя категория |
| aqi 500 | brown, `500` помещается | |
| код 404 после успеха | серое, прежнее число | Данные устарели |
| `measurement_time` 2 часа назад | серое, число | Данные устарели |
| 200, `aqi: null` / без `measurement_time` | серое, `–` | Не удалось получить данные |
| нет `pm10` | цветное | `PM10: –` |
| конфиг без `>>>` / `>>> a;b` | серое, `–`, curl не вызван | причина |
| смена `>>>` на ходу | новое место не позже минуты | новое название |
| свежий замер, затем curl молчит, прошёл порог | серое не позже минуты после порога | Данные устарели |

- [ ] **Step 5: Повторить Task 1 Step 4** — PASS.

### Task 3: README, установка и живая проверка

**Files:**
- Create: `air-quality-am/README.md`

- [ ] **Step 1: README по-русски:** что показывает, цвета, требования, установка /
  обновление / удаление через `kpackagetool6`, конфиг, когда кольцо серое, источник
  данных — ссылка на airquality.am.
- [ ] **Step 2: Живой запрос** командой из `fetchCommand('arabkir')`: HTTP 200, есть
  `aqi`, `pm2.5`, `pm10`, `measurement_time`.
- [ ] **Step 3: `kpackagetool6 --type Plasma/Applet --install air-quality-am`** —
  успех; запуск `plasmawindowed local.air-quality-am` без ошибок QML.
- [ ] **Step 4: Проверка в панели пользователем** (добавить виджет, навести курсор).
  Перезапуск `plasmashell` — только с согласия пользователя.
