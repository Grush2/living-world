extends SceneTree

const Builder = preload("res://tools/prepare_body_alignment.gd")
const Preview = preload("res://tests/modular_clothing_preview.gd")
const Scene: PackedScene = preload("res://tests/modular_clothing_preview.tscn")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or not DirAccess.dir_exists_absolute(args[1]):
		quit(2)
		return
	var sources: Dictionary[String, String] = {
		args[0]: "d7695c840305b1f573790aa2bc49c1ffa141eb4d7deb35021c7c62fbf20bce7f",
		"res://art_sources/characters/modular/human_male_walk_body_frame_02_flux.png":
			"ccad04ff8a3f1bd26a9343350eafd7fe94f6b03d6d5f63546313308f73522383",
		"res://art_sources/characters/modular/human_male_walk_body_frame_02_chatgpt.png":
			"98c58b36d06ca892f11fc21619b83e023da0d4fbd1b6917d192777ad10e30ee3",
	}
	var before: bool = _matches(sources)
	var folder: String = args[1].path_join("alignment-repeat")
	if not Builder.build(args[0], folder):
		push_error("Повторная обработка завершилась ошибкой")
		quit(1)
		return
	var files: PackedStringArray = DirAccess.get_files_at(folder)
	var deterministic: bool = files.size() == 7
	for file: String in files:
		var hash: String = FileAccess.get_sha256(folder.path_join(file))
		deterministic = deterministic and not hash.is_empty() and hash == FileAccess.get_sha256(Builder.OUTPUT + file)
	_check(deterministic, "Повторная обработка даёт те же 6 PNG и манифест")
	_check(before and _matches(sources), "Хеши всех трёх исходников сохранены")
	var scene: Preview = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	if not scene.initialized:
		quit(1)
		return
	var alpha: bool = true
	var sizes: bool = true
	var low_size := Vector2i(Builder.point(scene.data["reduced_size"]))
	for index in range(Builder.NAMES.size()):
		var row: Dictionary = scene.data["images"][Builder.NAMES[index]]
		var native: Image = scene.masters[index].get_image()
		var reduced: Image = scene.reduced[index].get_image()
		alpha = alpha and native.detect_alpha() == Image.ALPHA_BLEND and native.get_pixel(0, 0).a == 0.0
		alpha = alpha and reduced.detect_alpha() == Image.ALPHA_BLEND and reduced.get_pixel(0, 0).a == 0.0
		sizes = sizes and native.get_size() == Vector2i(Builder.point(row["source_size"])) and reduced.get_size() == low_size
	_check(alpha, "И мастера, и версии 128 px имеют прозрачные края")
	_check(sizes, "Разрешения оригиналов сохранены, малые версии используют общий холст")
	var foot := Vector2(420, 575)
	var anchor: Vector2 = Builder.point(scene.data["anchor"])
	var consistent: bool = true
	for index in [1, 2]:
		scene.resolution = 1
		var native_size: Vector2 = scene.masters[index].get_size()
		var rect: Rect2 = scene._image_rect(index, foot)
		consistent = consistent and is_equal_approx(rect.size.x / native_size.x, rect.size.y / native_size.y)
		scene.corrections[index] = 1.2
		var enlarged: Rect2 = scene._image_rect(index, foot)
		consistent = consistent and enlarged.size.is_equal_approx(rect.size * 1.2)
		scene.reset_alignment()
	_check(consistent, "Исходное и изменённое выравнивание равномерны по X и Y")
	var anchored: bool = true
	var mirror: bool = true
	var sample: Vector2 = anchor + Vector2(20, -240)
	for resolution in range(4):
		scene.resolution = resolution
		scene.mirrored = false
		var projected: Vector2 = scene._project(scene.aligned_offset(1, sample), foot)
		scene.mirrored = true
		var reflected: Vector2 = scene._project(scene.aligned_offset(1, sample), foot)
		anchored = anchored and scene._project(scene.aligned_offset(1, anchor), foot) == foot
		mirror = mirror and is_equal_approx(reflected.x + projected.x, 2.0 * foot.x) and is_equal_approx(reflected.y, projected.y)
	_check(anchored, "Все масштабы и зеркало удерживают общий якорь")
	_check(mirror, "Зеркало отражает X относительно опоры без изменения Y")
	var modes: bool = true
	scene.show_diff = true
	for index in range(Preview.TITLES.size()):
		scene.select_mode(index)
		modes = modes and scene.mode == index and scene.alternate == -1 and scene.diff.visible == Preview.PAIRS.has(index)
		scene.flip_comparison()
		modes = modes and scene.alternate == (0 if Preview.PAIRS.has(index) else -1)
	scene.flip_comparison()
	modes = modes and scene.alternate == 1
	scene.shifts[1] = Vector2(17, 25)
	scene.reset_alignment()
	modes = modes and scene.shifts[1] == Vector2.ZERO and scene.corrections[1] == 1.0
	_check(modes, "Режимы, разностная маска, быстрое переключение и сброс")
	print("Body alignment: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _matches(sources: Dictionary[String, String]) -> bool:
	for source: String in sources:
		if FileAccess.get_sha256(source) != sources[source]:
			return false
	return true


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
