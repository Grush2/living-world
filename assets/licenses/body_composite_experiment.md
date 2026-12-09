# Происхождение Composite кадра №2

Composite производен от прозрачного одетого мастера кадра №2 и выровненного мастера FLUX из предыдущего этапа. Исходники и готовые кандидаты сохранены. Новая генерация не использовалась. [Происхождение изображений](body_alignment_experiment.md)

| Мастер | SHA-256 |
| --- | --- |
| reference_master.png | `d7695c840305b1f573790aa2bc49c1ffa141eb4d7deb35021c7c62fbf20bce7f` |
| flux_master.png | `980b51e64e66a9ac279725a9d60bf10d36214406e0e2cc4b586e4e4d8d8b03d8` |

[Полигональные маски](../../tools/body_composite_masks.json) заданы вручную в координатах одетого кадра. [Инструмент](../../tools/prepare_body_composite.gd) применяет сохранённый равномерный масштаб и перенос FLUX. Для масок используется узкое смешивание по альфе, без глобальной перекраски и размытия. Манифест фиксирует источник, регистрационные параметры, опору, хеш масок и число пикселей каждого происхождения.

Запуск из корня проекта с путём к Godot в `$godotExe` и существующей папкой отчёта в `$reportDir`.

```powershell
& $godotExe --headless --path . --script res://tools/prepare_body_composite.gd
& $godotExe --headless --path . --editor --import
& $godotExe --headless --path . --script res://tests/run_body_composite_tests.gd -- $reportDir
& $godotExe --path . res://tests/modular_clothing_preview.tscn -- --report $reportDir
```

[Отчёт Composite](../../docs/BODY_COMPOSITE_EXPERIMENT.md)
