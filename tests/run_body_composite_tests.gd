extends SceneTree

const Tool = preload("res://tools/prepare_body_composite.gd")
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
	var json_path: String = Alignment.OUTPUT + "alignment.json"
	var hashes: Dictionary[String, String] = {}
	for file: String in ["alignment.json", "reference_master.png", "flux_master.png", "chatgpt_master.png",
		"reference_128.png", "flux_128.png", "chatgpt_128.png"]:
		hashes[file] = FileAccess.get_sha256(Alignment.OUTPUT + file)
	var temporary: String = args[0].path_join("composite-repeat")
	if not Tool.build(temporary):
		quit(1)
		return
	var same: bool = true
	for file: String in Tool.FILES:
		var hash: String = FileAccess.get_sha256(temporary.path_join(file))
		same = same and not hash.is_empty() and hash == FileAccess.get_sha256(Tool.OUTPUT + file)
	_check(same, "PNG, маски и манифест воспроизводимы")
	var intact: bool = true
	for file: String in hashes:
		intact = intact and not hashes[file].is_empty() and hashes[file] == FileAccess.get_sha256(Alignment.OUTPUT + file)
	_check(intact, "Все прежние мастера, версии и манифест сохранены")
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Tool.OUTPUT + "composite.json"))
	var alignment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	var reference: Image = Tool.read_png(Alignment.OUTPUT + "reference_master.png")
	var master: Image = Tool.read_png(Tool.OUTPUT + "composite_master.png")
	var reduced: Image = Tool.read_png(Tool.OUTPUT + "composite_128.png")
	var weight: Image = Tool.read_png(Tool.OUTPUT + "original_weight.png")
	var transition: Image = Tool.read_png(Tool.OUTPUT + "transition.png")
	var provenance: Image = Tool.read_png(Tool.OUTPUT + "provenance.png")
	var exact: bool = true
	var mask_valid: bool = true
	var top: int = 0
	var mid: int = 0
	for y in range(master.get_height()):
		for x in range(master.get_width()):
			var a: float = weight.get_pixel(x, y).a
			var visible: bool = master.get_pixel(x, y).a > 0.0
			if a == 1.0:
				exact = exact and master.get_pixel(x, y) == reference.get_pixel(x, y)
				top += int(visible)
			var blends: bool = a > 0.0 and a < 1.0 and visible
			mask_valid = mask_valid and (transition.get_pixel(x, y).a > 0.0) == blends
			mask_valid = mask_valid and (provenance.get_pixel(x, y).a > 0.0) == visible
			mid += int(blends)
	for location: Vector2i in [Vector2i(105, 50), Vector2i(85, 100), Vector2i(95, 290), Vector2i(120, 346)]:
		exact = exact and weight.get_pixelv(location).a == 1.0 and reference.get_pixelv(location).a > 0.0
	_check(exact and top == int(meta["pixel_counts"]["original"]), "Защищённые пиксели головы, шеи, предплечья и кисти совпадают RGBA")
	_check(mask_valid and mid == int(meta["pixel_counts"]["transition"]) and mid > 0 and weight.get_pixel(90, 510).a == 0.0,
		"Вес, визуализация стыков и происхождение согласованы")
	_check(master.get_size() == reference.get_size() and master.detect_alpha() == Image.ALPHA_BLEND
		and reduced.detect_alpha() == Image.ALPHA_BLEND and master.get_pixel(0, 0).a == 0.0 and reduced.get_pixel(0, 0).a == 0.0,
		"Мастер и уменьшенная версия с прозрачностью")
	_check(meta["reference_height"] == alignment["reference_height"] and meta["low_factor"] == alignment["low_factor"]
		and meta["canvas"] == alignment["canvas"] and meta["flux_scale"] == alignment["images"]["flux"]["scale"],
		"Единые масштаб, холст и регистрация FLUX")

	var scene: Preview = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	var anchor: Vector2 = Alignment.point(meta["anchor"])
	var foot := Vector2(560, 650)
	var fixed: bool = meta["anchor"] == alignment["anchor"]
	for res in range(4):
		scene.resolution = res
		for mirror: bool in [true, false]:
			scene.mirrored = mirror
			var sample: Vector2 = anchor if res < 2 else (anchor - Alignment.point(meta["canvas"])) * float(meta["low_factor"])
			fixed = fixed and scene.texture_to_screen(3, sample, foot).distance_to(foot) < 0.001
	_check(fixed, "Опора Composite стабильна в четырёх масштабах и при отражении")
	var modes: bool = scene.initialized
	for index in [7, 8, 9, 10]:
		scene.select_mode(index)
		modes = modes and scene.mode == index and not scene.origin_toggle.disabled
		if index >= 9:
			modes = modes and scene.diff.visible
			scene.flip_comparison()
			modes = modes and scene.origin_toggle.disabled
			scene.flip_comparison()
			modes = modes and not scene.origin_toggle.disabled
	_check(modes, "Четыре новых режима, маска пары и быстрый переход к Composite")
	print("Body composite: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
