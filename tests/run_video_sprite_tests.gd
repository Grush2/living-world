extends SceneTree

const Pipeline = preload("res://tools/video_sprite_pipeline.gd")
const Preview = preload("res://tests/character_animation_preview.gd")
const Scene: PackedScene = preload("res://tests/character_animation_preview.tscn")
const CONFIG := "res://tools/walk_video_experiment.json"
const WORKFLOW := "res://art_sources/workflows/wan22_14b_character_walk_01.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or not DirAccess.dir_exists_absolute(args[1]):
		quit(2)
		return
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	var source: String = config["input"]
	var video_before: String = FileAccess.get_sha256(source)
	var workflow_before: String = FileAccess.get_sha256(WORKFLOW)
	var output: String = args[1].path_join("repeat-output")
	var work: String = args[1].path_join("repeat-work")
	if not Pipeline.build(config, args[0], output, work):
		push_error("Повторная сборка не удалась")
		quit(1)
		return
	var names: PackedStringArray = DirAccess.get_files_at(output)
	var deterministic: bool = names.size() == 4
	for name: String in names:
		var hash: String = FileAccess.get_sha256(output.path_join(name))
		deterministic = deterministic and not hash.is_empty() and hash == FileAccess.get_sha256(Preview.ROOT + name)
	_check(deterministic, "Побайтное совпадение PNG и манифеста")
	_check(not video_before.is_empty() and not workflow_before.is_empty()
		and video_before == FileAccess.get_sha256(source) and workflow_before == FileAccess.get_sha256(WORKFLOW),
		"Видео и workflow остались неизменны")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output.path_join("animation.json")))
	var masters: PackedStringArray = DirAccess.get_files_at(work.path_join("masters"))
	var raw: PackedStringArray = DirAccess.get_files_at(work.path_join("raw"))
	_check(raw.size() == 65 and masters.size() == raw.size() and data["source_count"] == raw.size(), "Все 65 кадров декодированы")
	var alpha: bool = true
	var unified: bool = true
	var master_size := Vector2i(int(data["master_size"][0]), int(data["master_size"][1]))
	var anchor := Vector2i(int(data["master_anchor"][0]), int(data["master_anchor"][1]))
	for name: String in masters:
		var frame: Image = Image.load_from_file(work.path_join("masters").path_join(name))
		alpha = alpha and frame.detect_alpha() == Image.ALPHA_BLEND
		unified = unified and frame.get_size() == master_size and Rect2i(Vector2i.ZERO, master_size).has_point(anchor)
	_check(alpha, "Кадры имеют полупрозрачную альфу")
	_check(unified, "Мастера используют один холст и точку опоры")
	var regions: bool = true
	var scale_correct: bool = true
	for height: int in Preview.HEIGHTS:
		var entry: Dictionary = data["atlases"][str(height)]
		var image: Image = Image.load_from_file(output.path_join(entry["texture"]))
		var extent: Vector2i = image.get_size()
		var rectangles: Array = entry["rectangles"]
		regions = regions and rectangles.size() == raw.size()
		for index in range(rectangles.size()):
			var values: Array = rectangles[index]
			var region := Rect2i(int(values[0]), int(values[1]), int(values[2]), int(values[3]))
			var margin: int = int(entry["padding"])
			var padded: Rect2i = region.grow(margin)
			regions = regions and Rect2i(Vector2i.ZERO, extent).encloses(padded)
			regions = regions and image.get_pixelv(padded.position).a == 0.0
			for other in range(index):
				var r: Array = rectangles[other]
				regions = regions and not padded.intersects(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])).grow(margin))
			var expected: Vector2 = (Vector2(master_size) * (height / float(data["reference_height"]))).ceil()
			scale_correct = scale_correct and Vector2(region.size) == expected
			var point: Array = entry["anchor"]
			scale_correct = scale_correct and Vector2(float(point[0]), float(point[1])).is_equal_approx(Vector2(anchor) * expected / Vector2(master_size))
	_check(regions, "Области атласов не пересекаются и имеют прозрачные поля")
	_check(scale_correct, "Один масштаб и согласованные опоры для всех областей")
	var order_correct: bool = true
	var start: int = int(data["start"])
	var end: int = int(data["end_exclusive"])
	for count: int in Preview.COUNTS:
		var entry: Dictionary = data["variants"][str(count)]
		var order: Array = entry["order"]
		order_correct = order_correct and order.size() == (end - start if count == 0 else count)
		order_correct = order_correct and is_equal_approx(order.size() / float(entry["fps"]), float(end - start) / data["source_fps"])
		for index in range(order.size()):
			order_correct = order_correct and order[index] >= start and order[index] < end
			if index > 0:
				order_correct = order_correct and order[index] > order[index - 1]
	_check(order_correct, "Порядок прямой, варианты сохраняют длительность")
	var preview: Preview = Scene.instantiate()
	root.add_child(preview)
	await process_frame
	var valid_scene: bool = preview.initialized
	preview.advance(-1)
	valid_scene = valid_scene and preview.current == preview.order.size() - 1
	preview.advance(1)
	valid_scene = valid_scene and preview.current == 0
	preview.start = 7
	preview.end = 25
	preview.count = 0
	preview.refresh_cycle()
	_check(valid_scene and preview.order.front() == 7 and preview.order.back() == 25, "Просмотр зацикливается и принимает ручной диапазон")
	var normal: Vector2 = preview.frame_scale()
	preview.mirrored = true
	var flipped: Vector2 = preview.frame_scale()
	_check(flipped == Vector2(-normal.x, normal.y), "Отражение меняет только направление X вокруг точки опоры")
	print("Video sprite: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
