extends SceneTree

const Pipeline = preload("res://tools/prepare_human_male_base_v02.gd")
const Preview = preload("res://tests/base_reference_v02_preview.gd")
const Scene: PackedScene = preload("res://tests/base_reference_v02_preview.tscn")
var passed: int
var failed: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var source_sha: String = FileAccess.get_sha256(Pipeline.SOURCE)
	_check(source_sha == Pipeline.SOURCE_SHA and source_sha == FileAccess.get_sha256(Pipeline.OUTPUT + "master.png"),
		"Approved source and transparent master have the same bytes")
	var output: String = args[0].path_join("base-v02-rebuild")
	var same: bool = Pipeline.build(output)
	for filename: String in ["master.png", "256.png", "128.png", "64.png", "reference.json"]:
		same = same and FileAccess.get_sha256(output.path_join(filename)) == FileAccess.get_sha256(Pipeline.OUTPUT + filename)
	_check(same and FileAccess.get_sha256(Pipeline.SOURCE) == source_sha, "Rebuild is byte-identical and source is unchanged")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Pipeline.OUTPUT + "reference.json"))
	var master: Image = Pipeline.InputImage.read_png(Pipeline.OUTPUT + "master.png")
	var anchor: Vector2 = Pipeline.Alignment.point(data["contact"])
	var x: int = floori(anchor.x)
	var y: int = floori(anchor.y - 0.5)
	var alpha_top: float = master.get_pixel(x, y).a
	var alpha_bottom: float = master.get_pixel(x, y + 1).a
	var edge_y: float = y + 0.5 + inverse_lerp(alpha_top, alpha_bottom, 0.5)
	_check(master.get_size() == Vector2i(1024, 1536) and master.get_pixel(0, 0).a == 0.0
		and alpha_top > 0.5 and alpha_bottom < 0.5 and absf(anchor.y - edge_y) < 0.02,
		"Master has transparency and the annotated sole crosses half alpha at the anchor")
	var variants_ok: bool = true
	var registration_ok: bool = true
	var crop_origin: Vector2 = Pipeline.Alignment.point(data["crop"])
	for height: int in Pipeline.HEIGHTS:
		var row: Dictionary = data["variants"][str(height)]
		var image: Image = Pipeline.InputImage.read_png(Pipeline.OUTPUT + "%d.png" % height)
		var factor: float = float(row["factor"])
		var position: Vector2 = Pipeline.Alignment.point(row["contact"])
		variants_ok = variants_ok and image.get_height() == height and image.get_width() == ceili(float(data["crop"][2]) * factor)
		variants_ok = variants_ok and image.get_pixel(0, 0).a == 0.0 and image.get_used_rect().has_area()
		registration_ok = registration_ok and (position / factor + crop_origin).distance_to(anchor) < 0.01
	_check(variants_ok, "256, 128 and 64 px use proportional transparent canvases")
	_check(registration_ok, "Each variant uses the same master anchor")
	var annotations_ok: bool = true
	for mark: Array in data["landmarks"]:
		var hidden: bool = mark[1] == "hidden"
		annotations_ok = annotations_ok and (hidden == (mark[2] == null))
		if not hidden:
			var point: Vector2 = Pipeline.Alignment.point(mark[2])
			annotations_ok = annotations_ok and Rect2(Vector2.ZERO, Vector2(master.get_size())).has_point(point)
	_check(annotations_ok, "Hidden landmarks have no coordinates")
	var preview: Preview = Scene.instantiate()
	root.add_child(preview)
	await process_frame
	var controls_ok: bool = preview.textures.size() == 4 and preview.source_is_local and preview.composite != null
	for index in range(Preview.MODES.size()):
		preview.options[0].select(index)
		preview.options[0].item_selected.emit(index)
		preview.switches[0].button_pressed = index % 2 == 0
		await process_frame
		controls_ok = controls_ok and preview.mode == index and preview.detail_control.disabled == (index == 6)
	_check(controls_ok, "All preview modes select successfully and preserve the legacy comparison")
	print("Base reference v02: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		printerr("[FAIL] ", label)
