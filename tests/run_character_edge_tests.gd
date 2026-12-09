extends SceneTree

const Tool = preload("res://tools/prepare_character_edges.gd")
const Composite = preload("res://tools/prepare_body_composite.gd")
const Alignment = preload("res://tools/prepare_body_alignment.gd")
const Preview = preload("res://tests/modular_clothing_preview.gd")
const Scene: PackedScene = preload("res://tests/modular_clothing_preview.tscn")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var sources: Array[String] = [Alignment.OUTPUT + "reference_master.png", Composite.OUTPUT + "composite_master.png",
		Alignment.OUTPUT + "flux_master.png", Alignment.OUTPUT + "alignment.json", Composite.OUTPUT + "composite.json"]
	var digests: Dictionary[String, String] = {}
	for path: String in sources:
		digests[path] = FileAccess.get_sha256(path)
	var temporary: String = args[0].path_join("edges-repeat")
	if not Tool.build(temporary):
		quit(1)
		return
	var files: PackedStringArray = DirAccess.get_files_at(temporary)
	var same: bool = files.size() == 9
	for file: String in files:
		same = same and FileAccess.get_sha256(temporary.path_join(file)) == FileAccess.get_sha256(Tool.OUTPUT + file)
	_check(same, "PNG диагностики, выходы и манифест воспроизводимы")
	var intact: bool = true
	for path: String in digests:
		intact = intact and not digests[path].is_empty() and digests[path] == FileAccess.get_sha256(path)
	_check(intact, "Исходники и метаданные сохранены")
	var exact: bool = true
	var alpha: bool = true
	var coverage: bool = true
	var cleaned: bool = true
	for index in range(Tool.IDS.size()):
		var id: String = Tool.IDS[index]
		var source: Image = Composite.read_png(sources[index])
		var output: Image = Composite.read_png(Tool.OUTPUT + id + "_master.png")
		var marks: Image = Composite.read_png(Tool.OUTPUT + id + "_changes.png")
		for y in range(source.get_height()):
			for x in range(source.get_width()):
				var before: Color = source.get_pixel(x, y)
				var after: Color = output.get_pixel(x, y)
				exact = exact and (before.a < Tool.SOLID_ALPHA or before == after)
				alpha = alpha and before.a == after.a
				coverage = coverage and (before.a > 0.0 or after.a == 0.0)
				cleaned = cleaned and ((before != after) == (marks.get_pixel(x, y).a > 0.0))
		var first: Dictionary = Tool.clean(source)["counts"]
		var second: Dictionary = Tool.clean(output)["counts"]
		cleaned = cleaned and first["changed"] > 0 and second["changed"] < first["changed"] * 0.1
	_check(exact, "Внутренние пиксели сохранены RGBA")
	_check(alpha, "Альфа идентична попиксельно")
	_check(coverage, "За границами исходного силуэта нет новых пикселей покрытия")
	_check(cleaned, "Число подозрительных цветов уменьшилось и карта изменений точна")
	var scene: Preview = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	var anchor: Vector2 = Alignment.point(scene.data["anchor"])
	var foot := Vector2(510, 610)
	var stable: bool = scene.initialized
	var modes: bool = true
	for mode in range(11, 17):
		scene.select_mode(mode)
		modes = modes and scene.mode == mode and not scene.edge_control.disabled
		modes = modes and scene.diff.visible == Preview.PAIRS.has(mode)
		for res in [1, 2, 3]:
			scene.resolution = res
			for mirror: bool in [true, false]:
				scene.mirrored = mirror
				var sample: Vector2 = anchor if res == 1 else (
					(anchor - Alignment.point(scene.data["canvas"])) * float(scene.data["low_factor"]))
				stable = stable and scene.texture_to_screen(4, sample, foot).distance_to(foot) < 0.001
				stable = stable and scene.texture_to_screen(5, sample, foot).distance_to(foot) < 0.001
	scene.edge_view = 1
	modes = modes and scene._texture(4) == scene.edge_alpha[0] and scene._texture(5) == scene.edge_alpha[1]
	scene.detail = 3
	scene.select_mode(8)
	modes = modes and scene.edge_view == 0 and scene.detail == 0
	_check(stable, "Опора стабильна в мастере, 128 px, B и при зеркале")
	_check(modes, "Все шесть режимов очистки и диагностика альфы")
	print("Character edges: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
