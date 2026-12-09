# Происхождение изображений сравнения тела

Одетый прозрачный кадр №2 взят из полноразмерных мастеров GFX-002.5.4.2. Его происхождение прослеживается до утверждённого MP4. Кандидат FLUX предоставлен разработчиком из локального ComfyUI с FLUX.2 Klein 4B Base, кандидат ChatGPT — из генерации изображений ChatGPT. Отдельные условия поставки, лицензии исходных изображений и настройки генерации кандидатов не предоставлены. [Происхождение исходного видео](video_walk_experiment.md)

| Исходник | SHA-256 |
| --- | --- |
| Полноразмерный мастер `000002.png` | `d7695c840305b1f573790aa2bc49c1ffa141eb4d7deb35021c7c62fbf20bce7f` |
| `art_sources/characters/modular/human_male_walk_body_frame_02_flux.png` | `ccad04ff8a3f1bd26a9343350eafd7fe94f6b03d6d5f63546313308f73522383` |
| `art_sources/characters/modular/human_male_walk_body_frame_02_chatgpt.png` | `98c58b36d06ca892f11fc21619b83e023da0d4fbd1b6917d192777ad10e30ee3` |

Инструмент удаляет пурпурный фон существующим профилем plant с подавлением ореола. Одетый кадр остаётся в исходных координатах. Точки размечены вручную, преобразования вычисляются без вращения, неодинаковых осевых масштабов и поправок частей тела. Полноразмерные мастера, версии для эталонной высоты 128 px и манифест хранятся в `assets/characters/body_alignment_experiment/`.

Из корня проекта передайте полный путь к кадру №2 в `$frameMaster`, путь к Godot в `$godotExe` и существующий каталог отчёта в `$reportDir`. Кадр №2 при необходимости можно повторно получить инструментом обработки утверждённого видео.

```powershell
& $godotExe --headless --path . --script res://tools/prepare_body_alignment.gd -- $frameMaster
& $godotExe --headless --path . --editor --import
& $godotExe --headless --path . --script res://tests/run_body_alignment_tests.gd -- $frameMaster $reportDir
& $godotExe --path . res://tests/modular_clothing_preview.tscn -- --report $reportDir
```

[Метод и результаты](../../docs/BODY_ALIGNMENT_EXPERIMENT.md)
