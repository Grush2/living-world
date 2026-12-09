extends SceneTree

const SOURCE := "res://art_sources/characters/modular/human_male_arm_test_01.png"
const OUTPUT := "res://assets/characters/arm_experiment"
const IDS: Array[String] = ["upper_arm", "forearm", "hand"]
const CUTS: Array[int] = [0, 650, 1530, 2172]
const PADDING := 4
const STARTS: Array[Vector2i] = [Vector2i(250, 198), Vector2i(835, 386), Vector2i(1614, 478)]
const ENDS: Array[Vector2i] = [Vector2i(480, 627), Vector2i(1423, 502), Vector2i(1894, 530)]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	quit(0 if build(args[0] if not args.is_empty() else OUTPUT) else 1)


static func build(output: String) -> bool:
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(SOURCE)) != OK or image.get_size() != Vector2i(2172, 724):
		push_error("Ожидается исходный лист руки 2172 × 724")
		return false
	image.convert(Image.FORMAT_RGBA8)
	var folder: String = ProjectSettings.globalize_path(output).replace("\\", "/").simplify_path()
	var originals: String = ProjectSettings.globalize_path("res://art_sources").replace("\\", "/")
	if folder.to_lower().begins_with(originals.to_lower()) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var records: Array[Dictionary] = []
	for index in range(IDS.size()):
		var left: int = CUTS[index]
		var slab: Image = image.get_region(Rect2i(left, 0, CUTS[index + 1] - left, image.get_height()))
		_key_light(slab)
		var bounds: Rect2i = slab.get_used_rect()
		if not bounds.has_area():
			return false
		var master: Image = Image.create_empty(bounds.size.x + 2 * PADDING, bounds.size.y + 2 * PADDING, false, Image.FORMAT_RGBA8)
		master.blit_rect(slab, bounds, Vector2i.ONE * PADDING)
		var origin: Vector2i = bounds.position + Vector2i(left, 0) - Vector2i.ONE * PADDING
		var start: Vector2i = STARTS[index] - origin
		var end: Vector2i = ENDS[index] - origin
		var filename: String = IDS[index] + ".png"
		if master.save_png(folder.path_join(filename)) != OK:
			return false
		records.append({"id": IDS[index], "texture": filename, "pivot": [start.x, start.y],
			"end": [end.x, end.y], "size": [master.get_width(), master.get_height()]})
	var file: FileAccess = FileAccess.open(folder.path_join("arm.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": 1, "source": SOURCE, "sha256": FileAccess.get_sha256(SOURCE),
		"parts": records}, "\t", true, true) + "\n")
	return true


static func _key_light(image: Image) -> void:
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			var lowest: float = minf(pixel.r, minf(pixel.g, pixel.b))
			var alpha: float = clampf((0.978 - lowest) / 0.19, 0.0, 1.0)
			if alpha <= 0.01:
				image.set_pixel(x, y, Color.TRANSPARENT)
			elif alpha < 1.0:
				# Убираем белую примесь с полупрозрачного пикселя по модели белой подложки.
				var rgb: Color = (pixel - Color.WHITE * (1.0 - alpha)) / alpha
				image.set_pixel(x, y, Color(clampf(rgb.r, 0, 1), clampf(rgb.g, 0, 1), clampf(rgb.b, 0, 1), pixel.a * alpha))
