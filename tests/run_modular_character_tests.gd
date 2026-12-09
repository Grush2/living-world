extends SceneTree

const Builder = preload("res://tools/process_modular_character.gd")
const Preview: PackedScene = preload("res://tests/modular_character_preview.tscn")
const ASSETS := "res://assets/characters/modular"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Builder.SPEC))
	var originals: Dictionary[String, String] = {}
	for item: Dictionary in spec["sources"].values():
		var path: String = "res://" + str(item["path"])
		originals[path] = FileAccess.get_sha256(path)
	_check(originals.size() == 2 and not "" in originals.values(), "Оба полноразмерных источника доступны")
	var one: String = args[0].path_join("first")
	var two: String = args[0].path_join("second")
	if not Builder.build(one) or not Builder.build(two):
		_check(false, "Две независимые обработки")
		quit(1)
		return
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(one.path_join("modules.json")))
	var ids: Dictionary[String, bool] = {}
	var links: bool = true
	var alpha: bool = true
	var pivots: bool = true
	var targets: int = 0
	var files: Array[String] = ["modules.json", "body_reference.png", "outfit_reference.png"]
	for entry: Dictionary in manifest["modules"]:
		var id: String = entry["id"]
		ids[id] = true
		targets += int(id != "tunic_skirt_probe")
		var name: Variant = entry["texture"]
		if name == null:
			links = links and entry["quality"] == "D" and entry["pivot_px"] == null
			continue
		files.append(name)
		var path: String = one.path_join(name)
		links = links and FileAccess.file_exists(path) and entry["quality"] != "D"
		var image: Image = Image.load_from_file(path)
		if image == null or image.is_empty():
			alpha = false
			continue
		var extent: Vector2 = Builder.point(entry["texture_size"])
		var pivot: Vector2 = Builder.point(entry["pivot_px"])
		var uv: Vector2 = Builder.point(entry["pivot_uv"])
		var source: Dictionary = manifest["sources"][entry["category"]]
		var rect: Array = entry["source_rect"]
		var absolute := Vector2(float(rect[0]), float(rect[1]))
		var joint: Vector2 = Builder.point(source["pivots"][entry["bone"]])
		var parent_joint: Vector2 = Builder.point(source["pivots"][entry["parent_bone"]])
		pivots = pivots and Rect2(Vector2.ZERO, extent).has_point(pivot) and uv.is_equal_approx(pivot / extent)
		pivots = pivots and (pivot + absolute).is_equal_approx(joint)
		pivots = pivots and Builder.point(entry["local_offset"]).is_equal_approx(joint - parent_joint)
		alpha = alpha and image.detect_alpha() != Image.ALPHA_NONE and image.get_used_rect().has_area()
		links = links and Vector2(image.get_size()) == extent
	_check(targets == 29 and ids.size() == manifest["modules"].size(), "29 целей и уникальные идентификаторы")
	_check(alpha, "Кадры модулей содержат непрозрачный рисунок и прозрачные области")
	_check(links, "Ссылки, размеры и отсутствие растра у D")
	_check(pivots, "Опоры, относительные смещения и нормализованные координаты")
	var deterministic: bool = true
	var committed: bool = true
	for name: String in files:
		var hash: String = FileAccess.get_sha256(one.path_join(name))
		deterministic = deterministic and not hash.is_empty() and hash == FileAccess.get_sha256(two.path_join(name))
		committed = committed and hash == FileAccess.get_sha256(ASSETS.path_join(name))
	_check(deterministic, "Повторная обработка побайтно воспроизводима")
	_check(committed, "Текущий набор мастеров совпадает с повторной обработкой")
	var intact: bool = true
	for path: String in originals:
		intact = intact and not originals[path].is_empty() and originals[path] == FileAccess.get_sha256(path)
	_check(intact, "Оригинальные изображения не изменились")
	var preview: Node2D = Preview.instantiate()
	root.add_child(preview)
	await process_frame
	_check(preview.get("initialized") and preview.get("textures").size() == files.size() - 1, "Изолированная сцена загружает весь набор")
	print("Modular character: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
