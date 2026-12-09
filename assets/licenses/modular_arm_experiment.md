# Происхождение экспериментальной руки

Лист human_male_arm_test_01.png предоставлен разработчиком, сгенерирован через ChatGPT. Источник находится в `art_sources/characters/modular/`, его размер 2172 × 724. SHA-256 — `408f6b32103e3a2857995647c4e96c56e7f723b6b8e7bba17edd40523024c7dd`. Отдельные сведения о лицензии и настройках генерации не предоставлены.

Четыре листа в `art_sources/characters/references/` использованы для сравнения внешнего вида. human_male_reference_01.png задаёт пропорции, палитру и фасон. human_male_rig_reference_01.png показывает относительные положения суставов. human_male_body_turnaround_01.png помогает сверить профиль. human_male_modules_reference_01.png показывает варианты силуэтов сгибания и кистей. Пиксели из этих листов в новые модули не переносились.

Отдельный [инструмент](../../tools/process_modular_arm.gd) выделяет три прямоугольные области листа, удаляет светлый фон, вычитает белую примесь из полупрозрачных пикселей и обрезает альфа-границы с полем 4 пикселя. Мастера 513 × 694, 751 × 367 и 510 × 347 сохраняют исходный масштаб. Рукав остаётся частью плечевого PNG. Настройки импорта и калибровка входят в комплект.

Запуск из корня проекта с путём к Godot в `$godotExe` и существующей папкой отчёта в `$reportDir`.

```powershell
& $godotExe --headless --path . --script res://tools/process_modular_arm.gd
& $godotExe --headless --path . --editor --import
& $godotExe --headless --path . --script res://tests/run_modular_arm_tests.gd -- $reportDir
& $godotExe --path . res://tests/modular_arm_preview.tscn -- --report $reportDir
```
