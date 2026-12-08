# Ветки, камни и валун GFX-002.4

Пять исходников предоставлены и визуально одобрены разработчиком. Исходники остаются в `art_sources/nature`. Модель и отдельная лицензия ассетов в задании не указаны.

| Файл | SHA-256 |
| --- | --- |
| `boulder_01.png` | `9c42a9de3ac6af8e467da9e02b80d0ce822755284c34c5f7f5b4a209286ed64e` |
| `branches_01.png` | `ceccf5efd043c12eeb386c8a01de9d43a8a15975412302666a1d3fb6132429bd` |
| `branches_02.png` | `f4e322d2f643b61d093fc7cd2d81cd28b8629ae0688ed902c08e375284be13d2` |
| `stones_01.png` | `92ce06e48aff82fde80d757e33cfb9b2980be60dff25761c9cfd202745f95dd1` |
| `stones_02.png` | `109d7a09d49ed82453f5aa4c477eeeeaec9896a3bef8c0e20a6978fbf4a69668` |

Для обработки из корня проекта в Godot 4.7.2:

```powershell
Get-ChildItem art_sources/nature/*.png | Where-Object Name -Match '^(branches|stones|boulder)' | ForEach-Object {
    $size = if ($_.Name -match '^boulder') { 128 } else { 64 }
    & $godotExe --headless --path . --script res://tools/process_nature_sprite.gd -- $_.FullName "assets/nature/$($_.Name)" $size 0.5 plant
    if ($LASTEXITCODE -ne 0) { throw "Не обработан спрайт $($_.Name)" }
}
& $godotExe --headless --path . --script res://tools/build_tree_atlas.gd -- ground
& $godotExe --headless --path . --editor --import
```

Профиль `plant` удаляет пурпурный фон и затемнённые участки того же оттенка, устраняет цветные ореолы и сохраняет полупрозрачную границу. Все рабочие PNG и общий атлас импортируются с mipmaps.

Сохраните варианты в подкаталогах `64`, `128`, `256` одной папки и запустите `--script res://tests/run_ground_sprite_review.gd -- "<папка>"`. Проверка основной сцены и контактных теней запускается через `--script res://tests/run_ground_world_gui.gd -- "<папка>"`. Производительность измеряется через `--script res://tests/run_terrain_benchmark.gd -- 256 water natural ground lod`. Режим `plants` использует базу GFX-002.3. Вместо `natural` можно задать `10000`, вместо `256` — `128`.
