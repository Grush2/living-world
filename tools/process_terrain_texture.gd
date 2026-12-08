extends SceneTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3 or not args[1].begins_with("res://assets/") or ".." in args[1]:
		printerr("Укажите PNG, префикс в res://assets/ и при необходимости размер 256, 512 или 1024")
		quit(2)
		return
	var sizes: Array[int] = [256, 512, 1024]
	if args.size() == 3:
		if args[2] not in ["256", "512", "1024"]:
			quit(2)
			return
		sizes = [args[2].to_int()]
	var source_path: String = ProjectSettings.globalize_path(args[0]).simplify_path()
	for size: int in sizes:
		var output_path: String = ProjectSettings.globalize_path("%s_%d.png" % [args[1], size]).simplify_path()
		if output_path.nocasecmp_to(source_path) == 0:
			printerr("Выходной файл совпадает с исходником")
			quit(2)
			return
	var source: Image = Image.load_from_file(source_path)
	if source == null or source.is_empty():
		quit(1)
		return
	source.convert(Image.FORMAT_RGBA8)
	var side: int = mini(source.get_width(), source.get_height())
	var offset: Vector2i = (source.get_size() - Vector2i(side, side)) / 2
	var tile: Image = source.get_region(Rect2i(offset, Vector2i(side, side)))
	tile.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	tile = _join_overlap(tile, false)
	tile = _join_overlap(tile, true)
	var period: Vector2i = tile.get_size()
	# Даём фильтру соседние повторы, чтобы масштабирование тоже было периодическим.
	var repeated := Image.create_empty(period.x * 3, period.y * 3, false, tile.get_format())
	for y in range(3):
		for x in range(3):
			repeated.blit_rect(tile, Rect2i(Vector2i.ZERO, period), Vector2i(x, y) * period)
	for size: int in sizes:
		var scaled: Image = repeated.duplicate()
		scaled.resize(size * 3, size * 3, Image.INTERPOLATE_LANCZOS)
		var result: Image = scaled.get_region(Rect2i(size, size, size, size))
		var output: String = "%s_%d.png" % [args[1], size]
		if result.save_png(output) != OK:
			quit(1)
			return
		print(output)
	quit(0)


func _join_overlap(image: Image, vertical: bool) -> Image:
	const OVERLAP: int = 64
	const CENTER: int = OVERLAP / 2
	var lines: int = image.get_width() if vertical else image.get_height()
	var period: int = (image.get_height() if vertical else image.get_width()) - OVERLAP
	var output_size := Vector2i(lines, period) if vertical else Vector2i(period, lines)
	var path_offsets := PackedByteArray()
	path_offsets.resize(lines * OVERLAP)
	var previous := PackedFloat64Array()
	previous.resize(OVERLAP)
	previous.fill(INF)
	previous[CENTER] = 0.0
	for line in range(1, lines):
		var costs := PackedFloat64Array()
		costs.resize(OVERLAP)
		costs.fill(INF)
		for cross in range(2, OVERLAP - 2):
			var best: int = cross
			for neighbor in range(cross - 1, cross + 2):
				if previous[neighbor] < previous[best]:
					best = neighbor
			var a: Color = _sample(image, line, cross, vertical)
			var b: Color = _sample(image, line, period + cross, vertical)
			var difference := Vector4(a.r - b.r, a.g - b.g, a.b - b.b, a.a - b.a)
			costs[cross] = previous[best] + difference.length_squared()
			path_offsets[line * OVERLAP + cross] = best
		previous = costs
	var result: Image = image.get_region(Rect2i(Vector2i.ZERO, output_size))
	# Фиксируем одну точку на обоих концах, чтобы шов замкнулся после второго прохода.
	var seam: int = CENTER
	for line in range(lines - 1, -1, -1):
		for cross in range(seam + 1):
			var color: Color = _sample(image, line, period + cross, vertical)
			if cross == seam:
				color = color.lerp(_sample(image, line, cross, vertical), 0.5)
			result.set_pixelv(Vector2i(line, cross) if vertical else Vector2i(cross, line), color)
		seam = path_offsets[line * OVERLAP + seam]
	return result


func _sample(image: Image, line: int, cross: int, vertical: bool) -> Color:
	return image.get_pixel(cross, line) if not vertical else image.get_pixel(line, cross)
