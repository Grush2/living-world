# Происхождение экспериментальной ходьбы

Видео и workflow предоставлены разработчиком. Видео создано локально в ComfyUI с Wan 2.2 I2V 14B FP8 по утверждённому боковому PNG человека. Официальная карточка Wan2.2-I2V-A14B указывает Apache 2.0. Ссылки на конкретный дистрибутив квантованных весов и условия поставки дополнительных компонентов в задании отсутствуют. [Официальная карточка Wan](https://huggingface.co/Wan-AI/Wan2.2-I2V-A14B)

| Исходник | SHA-256 |
| --- | --- |
| `art_sources/characters/animations/human_male_walk_test_01.mp4` | `fb8127c0aab38320a45a0b2646dd1f32125a7717b11390af3e662ed698f959f7` |
| `art_sources/workflows/wan22_14b_character_walk_01.json` | `da3eb776f6782c440823ace78fd6f93dcf4fcfcee9ce9393f5d472eb5628c1ff` |

FFprobe показал H.264, YUV420p, 640 × 640, 16 FPS, 65 кадров и 4,0625 с. Внешние параметры сохранённого workflow задают 640 × 640, длительность 4 с и Turbo Mode false. В графе присутствуют 20 шагов, CFG 3,5, разделитель 10 и выход 16 FPS. Открытый параметр noise_seed узла генерации сохранён как 341773425211107, а не указанный в описании 123456. MP4 сам по себе не подтверждает использованный seed. Это расхождение следует учитывать при попытке воспроизвести генерацию. Конвейер обработки использует сам MP4, поэтому остаётся воспроизводимым без повторной генерации.

FFmpeg 7.0.2 найден в существующей установке Overwolf. Новое ПО не устанавливалось. Для других компьютеров путь к FFmpeg задаётся явно. [Сборки Windows на странице FFmpeg](https://ffmpeg.org/download.html#build-windows)

Запуск из корня проекта. `$godotExe` и `$ffmpegExe` — пути к существующим исполняемым файлам. `$workDir` — новый каталог для lossless PNG и мастеров. `$reportDir` — существующий каталог отчёта, в котором тест создаст отдельные подпапки.

```powershell
& $godotExe --headless --path . --script res://tools/video_sprite_pipeline.gd -- res://tools/walk_video_experiment.json $ffmpegExe res://assets/characters/video_experiment $workDir
& $godotExe --headless --path . --editor --import
& $godotExe --headless --path . --script res://tests/run_video_sprite_tests.gd -- $ffmpegExe $reportDir
& $godotExe --path . res://tests/character_animation_preview.tscn -- --report $reportDir
```

Для компактного кандидата повторно используются пиксели разрешения 128 px, уже сохранённые в экспериментальном PNG. [Инструмент упаковки](../../tools/pack_walk_candidate.gd)

```powershell
& $godotExe --headless --path . --script res://tools/pack_walk_candidate.gd
& $godotExe --headless --path . --editor --import
& $godotExe --headless --path . --script res://tests/run_walk_acceptance_tests.gd -- $reportDir
```

Для другого ролика задайте input, source_fps, background, heights, counts и speed в копии конфигурации. background принимает auto или цвет HTML. Начало включается, end_exclusive исключается, нумерация с нуля. start = -1 включает поиск кандидата с диапазоном cycle_min и cycle_max. Для конфигурации указывайте res:// или абсолютные пути. Текущий режим предполагает постоянную частоту исходных кадров. [Оценка цикла и атласов](../../docs/VIDEO_SPRITE_EXPERIMENT.md)
