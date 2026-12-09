extends SceneTree

const Builder = preload("res://tools/process_modular_arm.gd")
const Rig = preload("res://tests/modular_arm_preview.gd")
const Scene: PackedScene = preload("res://tests/modular_arm_preview.tscn")
const SOURCE_HASH := "408f6b32103e3a2857995647c4e96c56e7f723b6b8e7bba17edd40523024c7dd"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var source_before: String = FileAccess.get_sha256(Builder.SOURCE)
	var first: String = args[0].path_join("arm-build-a")
	var second: String = args[0].path_join("arm-build-b")
	if not Builder.build(first) or not Builder.build(second):
		push_error("Не удалось воспроизвести ассеты")
		quit(1)
		return
	var files: Array[String] = ["arm.json"]
	var modules: int = 0
	var transparent: bool = true
	for part: String in Builder.IDS:
		var filename: String = part + ".png"
		files.append(filename)
		var image: Image = Image.load_from_file(first.path_join(filename))
		if image == null or image.is_empty():
			transparent = false
			continue
		modules += 1
		var bounds: Rect2i = image.get_used_rect()
		transparent = transparent and bounds.position == Vector2i.ONE * Builder.PADDING
		transparent = transparent and bounds.end == image.get_size() - Vector2i.ONE * Builder.PADDING
		transparent = transparent and image.detect_alpha() == Image.ALPHA_BLEND
	_check(modules == 3, "Три независимых PNG")
	_check(transparent, "Полупрозрачные края и прозрачные технические поля")
	var identical: bool = true
	for filename: String in files:
		var hash: String = FileAccess.get_sha256(first.path_join(filename))
		identical = identical and not hash.is_empty()
		identical = identical and hash == FileAccess.get_sha256(second.path_join(filename))
		identical = identical and hash == FileAccess.get_sha256(Builder.OUTPUT.path_join(filename))
	_check(identical, "Две обработки и сохранённый комплект совпадают")
	_check(source_before == SOURCE_HASH and source_before == FileAccess.get_sha256(Builder.SOURCE), "Исходник совпадает с исходным SHA-256")
	var rig: Rig = Scene.instantiate()
	root.add_child(rig)
	await process_frame
	var hierarchy: bool = rig.initialized and rig.bones.size() == Rig.NAMES.size()
	for index in range(rig.bones.size()):
		var expected: Node = rig.skeleton if index == 0 else rig.bones[index - 1]
		hierarchy = hierarchy and rig.bones[index].get_parent() == expected and rig.bones[index].name == Rig.NAMES[index]
	_check(hierarchy, "Иерархия Skeleton2D и шести Bone2D")
	rig.set_mode(1)
	rig.set_pose(Vector3.ZERO)
	var wrist_offset: Vector2 = rig.bones[4].global_position - rig.bones[0].global_position
	rig.set_pose(Vector3(90, 0, 0))
	_check((rig.bones[4].global_position - rig.bones[0].global_position).is_equal_approx(wrist_offset.rotated(-PI * 0.5)),
		"Запястье наследует вращение плеча")
	var joined: bool = true
	for pose: Vector3 in Rig.PRESETS + [Vector3(24, 98, 35), Vector3(-25, 30, -40)]:
		rig.set_pose(pose)
		for index in range(2):
			var distal: Vector2 = rig.sprites[index].to_global(rig.endpoints[index] - rig.pivots[index])
			var proximal: Vector2 = rig.sprites[index + 1].global_position
			joined = joined and distal.distance_to(proximal) < 0.001
	_check(joined, "Локоть и запястье совпадают во всех пробных позах")
	rig.pivots[0] += Vector2(5, -3)
	rig.scales[1] *= 1.15
	rig.overlap = 2
	rig.set_mode(3)
	rig.reset_calibration()
	_check(rig.pivots == rig.default_pivots and rig.scales == rig.default_scales and rig.pose == Vector3.ZERO
		and rig.overlap == 0 and rig.mode == 1, "Сброс и остановка цикла")
	var states: bool = true
	for index in range(Rig.MODES.size()):
		rig.set_mode(index)
		states = states and rig.skeleton.visible == (index != 0) and rig.is_processing() == (index == 3)
		states = states and rig.mode_option.selected == index
	_check(states and is_equal_approx(rig.skeleton.scale.x, 40.0 / 650.0), "Пять режимов и масштаб B")
	var main_path: String = ProjectSettings.get_setting("application/run/main_scene")
	var main: PackedScene = load(main_path) as PackedScene
	var production: Node = main.instantiate()
	_check(not production is Rig and production.find_child("ModularArmPreview", true, false) == null
		and main.resource_path.ends_with("/main.tscn"), "Риг не подключён к основной сцене")
	production.free()
	print("Modular arm: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
