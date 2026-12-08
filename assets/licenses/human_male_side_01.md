# Боковой спрайт мужчины-человека

Предварительно утверждённый визуальный эталон предоставлен разработчиком. Исходник — `art_sources/characters/human_male_side_01.png`, 1024 × 1024. SHA-256 — `7f95debedcc338ab644803fe19ec2d8df54b7b739dc94e9b094f69889edc1ef2`. Сведения о модели, способе генерации и отдельной лицензии исходника не указаны.

Профиль `plant` удаляет неоднородный пурпурный фон, корректирует цвет по краям и масштабирует силуэт одним коэффициентом с учётом альфа-канала. Обрезка исходного силуэта — 203 × 967, результат — PNG 32 × 128 с прозрачным полем 3 пикселя. При импорте включены mipmaps. Точка опоры в игровом PNG — (16; 124,5) пикселя от верхнего левого угла.

```powershell
& $godotExe --headless --path . --script res://tools/process_nature_sprite.gd -- art_sources/characters/human_male_side_01.png assets/characters/human_male_side_01.png 128 0.5 plant
& $godotExe --headless --path . --editor --import
```

Для возврата к предыдущему виду задайте `TEXTURE = preload("res://assets/characters/human_male_01.png")` в [human_visual.gd](../../presentation/characters/human_visual.gd). Прежняя привязка будет использована автоматически. Режим сравнения `previous` в бенчмарке использует тот же PNG и его исходную привязку.
