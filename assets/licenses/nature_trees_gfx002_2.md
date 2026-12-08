# Спрайты деревьев GFX-002.2

Все девять исходных PNG предоставлены разработчиком и одобрены к внедрению в игру. Файлы перенесены из `art_sources/nautre` в `art_sources/nature` без переименования файлов и изменения их содержимого. Расширения PNG одинарные.

Происхождение дуба подтверждено разработчиком — ComfyUI, FLUX.2 Klein 4B Base. Веса этой модели распространяются по Apache 2.0. Для остальных восьми изображений модель, workflow и отдельная лицензия ассетов в задании не указаны. [Паспорт дуба](nature_tree_oak_01.md)

| Исходный файл | SHA-256 |
| --- | --- |
| `tree_birch_01.png` | `d196b6287500d7b2da7a78e7beb5cacdf163d633e887d9394d6e164d5d6c2fe7` |
| `tree_fir_01.png` | `11851326ab03a991856e62a8cb6ce6cf93eb79c64964e248b3e111ce285ce53a` |
| `tree_kapok_01.png` | `46ea2cfc0f74d1a9139c97d09bc0eb80eb2d91abc4183b196b156cbdbd611340` |
| `tree_maple_01.png` | `52e1fac808f6cf22b1d727baea94743bd8fe846e2c73116b7f93e6a59d726f19` |
| `tree_oak_01.png` | `48f2fe80c0091edfbdc6d219d9053f96c41c0e60d772db1808ce11b0975c01c5` |
| `tree_palm_01.png` | `882da2e678f5a673fddc39624d1d8b967241d555db8439a2875866e6d53380ba` |
| `tree_pine_01.png` | `46a214fdbc455ddfefe12f50469987047f434059083ebc044bc4a5ab5262815e` |
| `tree_spruce_01.png` | `b164971e21cea2f9946905bb8f7c4dfe8f3101ef32d618de2cdb6d2a386371cf` |
| `tree_tropical_01.png` | `401dc5ed2bed5429f57e533c5219b12f1f934c1ce12ec75a96ffb3c63b0478e4` |

Подготовка воспроизводится в Godot 4.7.2 из корня проекта. Переменная `$godotExe` содержит полный путь к консольному Godot.

```powershell
foreach ($tree in 'oak','birch','maple','pine','spruce','fir','palm','tropical','kapok') {
    $profile = if ($tree -in 'palm','spruce','fir') { $tree } else { 'plain' }
    & $godotExe --headless --path . --script res://tools/process_nature_sprite.gd -- "art_sources/nature/tree_${tree}_01.png" "assets/nature/tree_${tree}_01.png" 256 0.5 $profile
    if ($LASTEXITCODE -ne 0) { throw "Не обработан спрайт $tree" }
}
& $godotExe --headless --path . --script res://tools/build_tree_atlas.gd
& $godotExe --headless --path . --editor --import
```

Профили пальмы и ели убирают тень, выделяя затемнённый пурпурный фон около основания. Профиль пихты снижает голубую составляющую, сохраняя отличие от ели. Точка привязки в атласе оценивается по нескольким нижним строкам ствола или корней. У девяти PNG и атласа включён импорт mipmaps.

Графические проверки и снимки запускаются с `--script res://tests/run_tree_variety_gui.gd -- "<существующая папка снимков>"`. Для сравнения производительности используйте `--script res://tests/run_terrain_benchmark.gd -- 128 water natural diverse`. Аргумент `natural` можно заменить на `100`, `1000` или `10000`. Для базы GFX-002.1 передайте `oak` вместо `diverse`. Для процедурной карты 256 × 256 передайте `256 water natural`.
