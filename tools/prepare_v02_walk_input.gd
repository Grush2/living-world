extends SceneTree

const Reference = preload("res://tools/prepare_human_male_base_v02.gd")
const SOURCE := "res://assets/characters/human_male_base_v02/master.png"
const OUTPUT := "res://art_sources/characters/animations/human_male_base_v02_walk_input.png"
const SIZE := Vector2i(640, 640)
const BACKGROUND := Color(1.0, 0.0, 1.0)
const SOURCE_CROP := Rect2i(376, 0, 264, 1488)
const SILHOUETTE_CENTER := Vector2(508.0, 743.5)
const SCALE := 500.0 / 1473.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var destination: String = args[0] if not args.is_empty() else OUTPUT
	if FileAccess.get_sha256(SOURCE) != Reference.SOURCE_SHA:
		push_error("Мастер v02 не совпал по SHA-256.")
		quit(1)
		return
	var source: Image = Reference.InputImage.read_png(SOURCE)
	if source == null:
		quit(1)
		return
	var crop: Image = source.get_region(SOURCE_CROP)
	var origin: Vector2 = SILHOUETTE_CENTER - Vector2(SOURCE_CROP.position) - Vector2(SIZE) / (2.0 * SCALE)
	var resized: Image = Reference.Alignment._bake(crop, Transform2D.IDENTITY, origin, SIZE, SCALE)
	var result: Image = Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
	result.fill(BACKGROUND)
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			var pixel: Color = resized.get_pixel(x, y)
			if pixel.a > 0.0:
				result.set_pixel(x, y, BACKGROUND.blend(pixel))
	var png: PackedByteArray = result.save_png_to_buffer()
	if FileAccess.file_exists(destination) and FileAccess.get_file_as_bytes(destination) != png:
		push_error("По указанному пути уже есть другой файл. Укажите свободный путь.")
		quit(1)
		return
	if not FileAccess.file_exists(destination):
		var file: FileAccess = FileAccess.open(destination, FileAccess.WRITE)
		if file == null:
			quit(1)
			return
		file.store_buffer(png)
		file.close()
	print(ProjectSettings.globalize_path(destination), " · SHA-256 ", FileAccess.get_sha256(destination))
	quit()
