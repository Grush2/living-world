"""Собирает материалы 004.5.1 из кадров Godot и проверяет декодирование."""
import argparse
import json
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("review", type=Path)
parser.add_argument("ffmpeg", type=Path)
args = parser.parse_args()
root = args.review.resolve()
frames = root / "frames"
font = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", 22)
names = ["Дубинка", "Меч", "Топор", "Молоток", "Копьё", "Посох", "Щит", "Округлый предмет"]
outputs = []

def sheet(name, title, samples, columns):
    width, height = 570, 321
    rows = (len(samples) + columns - 1) // columns
    canvas = Image.new("RGB", (columns * width, 54 + rows * (height + 44)), "#172332")
    draw = ImageDraw.Draw(canvas)
    draw.text((14, 14), title, font=font, fill="white")
    for index, (source, caption) in enumerate(samples):
        x, y = index % columns * width, 54 + index // columns * (height + 44)
        with Image.open(frames / (source + ".png")) as frame:
            canvas.paste(frame.convert("RGB").resize((width, height), Image.Resampling.LANCZOS), (x, y))
        draw.text((x + 12, y + height + 8), caption, font=font, fill="white")
    destination = root / name
    canvas.save(destination)
    with Image.open(destination) as check:
        check.verify()
    outputs.append(destination)

sheet("01_one_hand.png", "Правая и левая кисти   •   в каждом кадре A / B / C слева направо",
      [(f"one_{i:02d}_{side}", f"{name} · {label}") for i, name in enumerate(names)
       for side, label in [("r", "правая"), ("l", "левая")]], 2)
sheet("02_dual_wield.png", "Два независимых предмета",
      [("switch_009", "Правая: меч · левая: щит"),
       ("switch_033", "Правая: молоток · левая: округлый предмет")], 2)
sheet("03_two_hands.png", "Синий — ведущий хват, жёлтый — опорная кисть, розовый — точка на предмете",
      [(f"two_{i:03d}", f"Кадр {i} · смена ведущей кисти через 24 кадра") for i in [3,20,36,55,72,90]], 2)
sheet("04_profiles.png", "A / B / C   •   одна экипировка при независимых фазах",
      [("switch_015", "Меч и щит"), ("switch_040", "Молоток и округлый предмет")], 2)
sheet("05_attachment_comparison.png", "Слева — AnimationPlayer и Skeleton3D   •   справа — GPU и матрицы",
      [(f"compare_{i}", f"Фаза {i*7} · поворот {i*.7:.1f} рад") for i in range(3)], 2)

video_results = {}
for name, prefix in [("06_equipment_switch.mp4", "switch"), ("07_two_hands.mp4", "two"),
                     ("08_independent_equipment.mp4", "independent")]:
    path = root / name
    subprocess.run([str(args.ffmpeg), "-v", "error", "-xerror", "-y", "-framerate", "24",
                    "-i", str(frames / (prefix + "_%03d.png")), "-frames:v", "96",
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(path)], check=True)
    decoded = subprocess.check_output([str(args.ffmpeg), "-v", "error", "-xerror", "-i", str(path),
                                       "-f", "framemd5", "-"], text=True)
    hashes = [line.split(",")[-1].strip() for line in decoded.splitlines() if not line.startswith("#")]
    assert len(hashes) == 96 and len(set(hashes)) > 1, (name, len(hashes))
    video_results[name] = {"decoded": len(hashes), "distinct": len(set(hashes)), "seconds": 4}
    outputs.append(path)

(root / "review_paths.txt").write_text("\n".join(map(str, outputs))+"\n", encoding="utf-8")
(root / "video_checks.json").write_text(json.dumps(video_results, indent=2), encoding="utf-8")
print(json.dumps(video_results))
