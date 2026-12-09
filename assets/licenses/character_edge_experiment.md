# Происхождение экспериментальной очистки краёв

Новые ресурсы производны от одетого мастера кадра №2 и мастера Composite. Исходные PNG сохранены. FLUX использован только как контроль. [Одетый кадр](video_walk_experiment.md) · [Composite](body_composite_experiment.md)

Манифест `assets/characters/edge_cleanup_experiment/edges.json` содержит хеши мастеров, число изменённых пикселей, параметры обработки и общую опору. В каталоге находятся очищенные мастера, версии для эталонной высоты 128 px, изображения альфы и карты изменений. Анатомические правки не внесены.

```powershell
& $godotExe --headless --path . --script res://tools/prepare_character_edges.gd
& $godotExe --headless --path . --editor --import
& $godotExe --headless --path . --script res://tests/run_character_edge_tests.gd -- $reportDir
& $godotExe --path . res://tests/modular_clothing_preview.tscn -- --edge-report $reportDir
```

`$reportDir` — существующий каталог. [Диагностика, метод и ограничения](../../docs/CHARACTER_EDGE_EXPERIMENT.md)
