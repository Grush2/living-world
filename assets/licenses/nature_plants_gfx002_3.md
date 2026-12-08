# Кустарники и съедобные растения GFX-002.3

Шесть исходных PNG предоставлены разработчиком и одобрены для подготовки. Модель, workflow и отдельная лицензия ассетов в задании не указаны. Исходники остаются в `art_sources/nature`.

| Исходный файл | SHA-256 |
| --- | --- |
| `plant_berries_blue_01.png` | `6dd3ea07eec34b07a75a12b60913157c270fc0fb4e4d83de63c71f84a7197ecc` |
| `plant_berries_red_01.png` | `91791c84f8fc90599400fd6a200a4070fd03a6dbf0f16ec9a9545687367559a3` |
| `plant_edible_herbs_01.png` | `c8b7a24d45e1f4e114c243c0bc7587cf88738d5eb5f9bd549d6e90eb2824a512` |
| `shrub_dry_01.png` | `541355b59c1ee86c9081f906e81fb81eb4261482c3c04dfaa96d2c0766784e60` |
| `shrub_temperate_01.png` | `dd1fe15fc3676b21baa3a3e408475c1f2b03332baaf6c91f6468ed72b0ad85f6` |
| `shrub_tropical_01.png` | `6420405916df0c63e37ee6bf2215d5d23651a7197f4da5e1baa3613feb821da0` |

Профиль `plant` использует цвет углового пикселя и различие цветности для удаления пурпурного фона, в том числе затемнённого под нарисованной тенью. `blue_berries` добавляет защиту пикселей с выраженным синим каналом. Оба профиля сохраняют полупрозрачные края, обрезают пустые поля и масштабируют изображение с предварительно умноженной альфой.

Воспроизведение рабочих PNG на Godot 4.7.2 из корня проекта:

```powershell
Get-ChildItem art_sources/nature/*.png | Where-Object Name -Match '^(plant|shrub)' | ForEach-Object {
    $profile = if ($_.Name -match 'blue') { 'blue_berries' } else { 'plant' }
    $size = if ($_.Name -match 'herbs|_red_') { 64 } else { 128 }
    & $godotExe --headless --path . --script res://tools/process_nature_sprite.gd -- $_.FullName "assets/nature/$($_.Name)" $size 0.5 $profile
    if ($LASTEXITCODE -ne 0) { throw "Не обработан спрайт $($_.Name)" }
}
```

Для сравнения сохраните каждый спрайт в трёх разрешениях в подкаталогах `64`, `128` и `256` одной папки. Запустите `--script res://tests/run_plant_sprite_review.gd -- "<папка снимков>"`. Верхний ряд каждого снимка — 64, средний — 128, нижний — 256.

Общий атлас игрового мира собирается из готовых PNG командой `--headless --path . --script res://tools/build_tree_atlas.gd -- plants`. После сборки выполните импорт ресурсов Godot. Снимки из обычной сцены и тест отдельного сохранения запускаются через `--script res://tests/run_plant_world_gui.gd -- "<существующая папка снимков>"`.

Сравнение рендера запускается через `--script res://tests/run_terrain_benchmark.gd -- 128 water natural plants overview`. Используйте `diverse` для базы GFX-002.2, `256` для большей карты и `100`, `1000`, `5000` или `10000` вместо `natural` для искусственного объёма.
