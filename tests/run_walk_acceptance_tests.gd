extends SceneTree

const Preview = preload("res://tests/character_animation_preview.gd")
const Scene: PackedScene = preload("res://tests/character_animation_preview.tscn")
const Packer = preload("res://tools/pack_walk_candidate.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var preview: Preview = Scene.instantiate()
	root.add_child(preview)
	await process_frame
	if not preview.initialized:
		quit(1)
		return
	var world: Vector2 = preview.world_position()
	var center: Vector2 = GatherSystem.cell_center(Preview.SAMPLE_CELL)
	var character := CharacterData.new(1)
	character.position = world
	_check(world == center and character.get_cell(WorldRenderer.TILE_SIZE) == Preview.SAMPLE_CELL
		and world.y != (Preview.SAMPLE_CELL.y + 1) * WorldRenderer.TILE_SIZE, "Производственная координата находится в центре клетки")
	_check(preview.height == 128 and preview.order.size() == 21 and preview.order.front() == 2
		and preview.order.back() == 22 and is_equal_approx(preview.fps, 16.0)
		and is_equal_approx(preview.order.size() / preview.fps, 1.3125), "Утверждённые параметры загружаются по умолчанию")
	var stable: bool = true
	var mirrored: bool = true
	var mirrored_orientation: bool = true
	for index in range(preview.order.size()):
		preview.current = index
		preview.mirrored = false
		var anchor: Vector2 = preview.animated_anchor(world)
		stable = stable and anchor.distance_to(world) < 0.0001 and anchor.distance_to(preview.static_anchor(world)) < 0.0001
		preview.mirrored = true
		mirrored = mirrored and preview.animated_anchor(world).distance_to(anchor) < 0.0001
		mirrored_orientation = mirrored_orientation and preview.frame_scale().x < 0.0 and preview.frame_scale().y > 0.0
	_check(stable, "Все 21 опоры совпадают с производственной статичной опорой")
	_check(mirrored and mirrored_orientation, "Отражение всех 21 кадров удерживает опору")
	preview.moving = true
	preview.travel = 21.75
	var between: Vector2 = preview.world_position()
	_check(between == world + Vector2(21.75, 0) and preview.cell_at(between) == Preview.SAMPLE_CELL + Vector2i.RIGHT
		and between != GatherSystem.cell_center(preview.cell_at(between))
		and preview.animated_anchor(between).distance_to(between) < 0.0001, "Движение пересекает границу без привязки к центру")

	var source_entry: Dictionary = preview.metadata["atlases"]["128"]
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Packer.OUTPUT + Packer.MANIFEST))
	var compact := Image.new()
	var original := Image.new()
	compact.load_png_from_buffer(FileAccess.get_file_as_bytes(Packer.OUTPUT + Packer.PNG))
	original.load_png_from_buffer(FileAccess.get_file_as_bytes(Packer.SOURCE + str(source_entry["texture"])))
	var layout: bool = saved["frames"].size() == 21 and saved["order"].size() == 21 and saved["anchor"] == source_entry["anchor"]
	layout = layout and int(saved["height"]) == 128 and is_equal_approx(saved["fps"], 16.0)
	layout = layout and is_equal_approx(saved["duration"], 1.3125) and is_equal_approx(saved["world_height_cells"], 1.25)
	var pixels: bool = not compact.is_empty() and not original.is_empty()
	var padding: bool = true
	var seen: Array[Rect2i] = []
	for index in range(saved["frames"].size()):
		var frame: Dictionary = saved["frames"][index]
		var source_index: int = index + 2
		var target_rect: Rect2i = Packer.region(frame["region"])
		var original_rect: Rect2i = Packer.region(source_entry["rectangles"][source_index])
		var padded: Rect2i = target_rect.grow(int(saved["padding"]))
		layout = layout and int(frame["source_frame"]) == source_index and int(saved["order"][index]) == index
		pixels = pixels and compact.get_region(target_rect).get_data() == original.get_region(original_rect).get_data()
		padding = padding and Rect2i(Vector2i.ZERO, compact.get_size()).encloses(padded)
		for other: Rect2i in seen:
			padding = padding and not padded.intersects(other)
		seen.append(padded)
		for y in range(padded.position.y, padded.end.y):
			for x in range(padded.position.x, padded.end.x):
				if not target_rect.has_point(Vector2i(x, y)):
					padding = padding and compact.get_pixel(x, y).a == 0.0
	_check(layout and pixels, "Компактный комплект содержит 21 исходный кадр без повторного ресемплинга")
	var texture: Texture2D = load(Packer.OUTPUT + Packer.PNG) as Texture2D
	_check(padding and texture != null and texture.get_image().has_mipmaps()
		and compact.get_width() * compact.get_height() < original.get_width() * original.get_height(),
		"Прозрачные поля, mipmaps и меньшая площадь")
	var temporary: String = args[0].path_join("walk-candidate-repeat")
	var same: bool = Packer.pack(temporary)
	for filename: String in [Packer.PNG, Packer.MANIFEST]:
		same = same and FileAccess.get_sha256(temporary.path_join(filename)) == FileAccess.get_sha256(Packer.OUTPUT + filename)
	_check(same, "Упаковка воспроизводится побайтно")
	print("Walk acceptance: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
