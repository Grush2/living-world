# Первый спрайт человека

Одобренный тестовый спрайт предоставлен разработчиком. В исходной папке у файла имя `art_sources/characters/Flux2-Klein_00041_.png`. SHA-256 — `c6a8e11c7525320c4ded26e5512a792c88e89c738731915339821d7dee2518ff`. Точная версия модели, workflow и отдельная лицензия изображения в задании не указаны. Исходник хранится без изменений.

Профиль `plant` существующего инструмента сравнивает цветность пикселей с цветом фона в углу, удаляет пурпурный фон и подавляет ореол. Обрезка сохраняет 3 пикселя прозрачного поля. Результат с mipmaps импортируется из `assets/characters/human_male_01.png`.

```powershell
& $godotExe --headless --path . --script res://tools/process_nature_sprite.gd -- art_sources/characters/Flux2-Klein_00041_.png assets/characters/human_male_01.png 128 0.5 plant
& $godotExe --headless --path . --editor --import
```

Для сравнения сохраните варианты в одной папке под именами `human-64.png`, `human-128.png`, `human-256.png` и `human-512.png`. Проверки и снимки запускаются через `--script res://tests/run_human_visual_gui.gd -- "<папка>"`. Для рендер-бенчмарка используйте `--script res://tests/run_terrain_benchmark.gd -- 256 water natural ground characters:1000:sprites`. Альтернативы — `markers` для старого вида, `dense` вместо количества для концентрированной группы.
