extends SceneTree

const Keyer = preload("res://tools/process_nature_sprite.gd")
const GUTTER := 8
const DESCRIPTOR_SIZE := Vector2i(24, 48)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 4:
		printerr("Usage: <config.json> <ffmpeg.exe> <output folder> <new work folder>")
		quit(2)
		return
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	quit(0 if config is Dictionary and build(config, args[1], args[2], args[3]) else 1)


static func build(config: Dictionary, ffmpeg: String, destination: String, work: String) -> bool:
	var input: String = ProjectSettings.globalize_path(config.get("input", ""))
	var output: String = ProjectSettings.globalize_path(destination).replace("\\", "/").simplify_path()
	var scratch: String = ProjectSettings.globalize_path(work).replace("\\", "/").simplify_path()
	var source_folder: String = ProjectSettings.globalize_path("res://art_sources").replace("\\", "/")
	if (output.to_lower().begins_with(source_folder.to_lower())
			or scratch.to_lower().begins_with(source_folder.to_lower())
			or output.to_lower() == scratch.to_lower() or not FileAccess.file_exists(input)):
		push_error("Используйте разные каталоги вывода и мастеров вне art_sources")
		return false
	var raw: String = scratch.path_join("raw")
	var masters: String = scratch.path_join("masters")
	if DirAccess.dir_exists_absolute(raw):
		push_error("Укажите новую рабочую папку без каталога raw")
		return false
	for folder: String in [output, raw, masters]:
		if DirAccess.make_dir_recursive_absolute(folder) != OK:
			return false
	var log_lines: Array = []
	var status: int = OS.execute(ffmpeg, ["-nostdin", "-hide_banner", "-loglevel", "error", "-i", input,
		"-map", "0:v:0", "-fps_mode", "passthrough", "-start_number", "0", raw.path_join("%06d.png")], log_lines, true)
	if status != 0:
		push_error("Ошибка FFmpeg: ", log_lines)
		return false
	var renders: Array[Image] = []
	var bounds: Array[Rect2i] = []
	var grounds: Array[float] = []
	var middles: Array[float] = []
	var heights: Array[float] = []
	var names: PackedStringArray = DirAccess.get_files_at(raw)
	names.sort()
	for name: String in names:
		var image: Image = Image.load_from_file(raw.path_join(name))
		if image == null or image.is_empty():
			return false
		image.convert(Image.FORMAT_RGBA8)
		var key: String = config.get("background", "auto")
		if not _remove_key(image, key):
			return false
		var solid: Rect2i = _bounds(image)
		if not solid.has_area():
			return false
		bounds.append(solid)
		grounds.append(solid.end.y)
		heights.append(solid.size.y)
		middles.append(_body_center(image, solid))
		renders.append(image.get_region(image.get_used_rect()))
		# Сохраняем координаты полной альфы, используемые при компоновке.
		bounds[-1] = image.get_used_rect()
	if renders.size() < 3:
		return false
	var heights_sorted: Array[float] = heights.duplicate()
	heights_sorted.sort()
	var reference_height: float = heights_sorted[heights_sorted.size() >> 1]
	var extents: Rect2i = Rect2i()
	var locations: Array[Vector2i] = []
	for index in range(renders.size()):
		var samples: Array[float] = []
		for near in range(maxi(0, index - 2), mini(renders.size(), index + 3)):
			samples.append(grounds[near])
		samples.sort()
		var ground: float = samples[samples.size() >> 1]
		var offset: Vector2i = bounds[index].position - Vector2i(roundi(middles[index]), roundi(ground))
		var frame := Rect2i(offset, bounds[index].size)
		extents = frame if index == 0 else extents.merge(frame)
		locations.append(offset)
	extents = extents.grow(2)
	var anchor: Vector2i = -extents.position
	var descriptors: Array[Image] = []
	for index in range(renders.size()):
		var master: Image = Image.create_empty(extents.size.x, extents.size.y, false, Image.FORMAT_RGBA8)
		master.blit_rect(renders[index], Rect2i(Vector2i.ZERO, renders[index].get_size()), anchor + locations[index])
		if master.save_png(masters.path_join("%06d.png" % index)) != OK:
			return false
		renders[index] = master
		var descriptor: Image = master.duplicate()
		descriptor.resize(DESCRIPTOR_SIZE.x, DESCRIPTOR_SIZE.y, Image.INTERPOLATE_BILINEAR)
		descriptors.append(descriptor)
	var candidates: Array[Dictionary] = _cycles(descriptors, int(config.get("cycle_min", 12)), int(config.get("cycle_max", 32)))
	var start: int = int(config.get("start", -1))
	var end: int = int(config.get("end_exclusive", -1))
	if start < 0 and not candidates.is_empty():
		start = candidates[0]["start"]
		end = candidates[0]["end"]
	var source_fps: float = float(config.get("source_fps", 16.0))
	var speed: float = float(config.get("speed", 1.0))
	if start < 0 or end > renders.size() or end - start < 2 or source_fps <= 0.0 or speed <= 0.0:
		push_error("Некорректный диапазон кадров или скорость")
		return false
	var atlases: Dictionary = {}
	for target: Variant in config.get("heights", [64, 128, 256]):
		var entry: Dictionary = _atlas(renders, output, int(target), reference_height, anchor)
		if entry.is_empty():
			return false
		atlases[str(int(target))] = entry
	var variants: Dictionary = {}
	var duration: float = (end - start) / (source_fps * speed)
	for count: Variant in config.get("counts", [8, 12, 0]):
		var order: Array[int] = frame_order(start, end, int(count))
		if order.is_empty():
			return false
		variants[str(int(count))] = {"order": order, "fps": order.size() / duration, "duration": duration}
	var report: Dictionary = {"version": 1, "source_sha256": FileAccess.get_sha256(input),
		"source_count": renders.size(), "source_fps": source_fps, "speed": speed, "start": start, "end_exclusive": end,
		"reference_height": reference_height, "master_size": [extents.size.x, extents.size.y],
		"master_anchor": [anchor.x, anchor.y], "atlases": atlases, "variants": variants}
	var analysis: FileAccess = FileAccess.open(scratch.path_join("cycle-candidates.json"), FileAccess.WRITE)
	if analysis != null:
		analysis.store_string(JSON.stringify(candidates.slice(0, 40), "\t", true, true))
	var file: FileAccess = FileAccess.open(output.path_join("animation.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	print("Frames: ", renders.size(), " · cycle [", start, ", ", end, ") · ", duration, "s")
	return true


static func frame_order(start: int, end: int, count: int) -> Array[int]:
	var result: Array[int] = []
	var length: int = end - start
	var used: int = length if count == 0 else mini(count, length)
	for index in range(used):
		result.append(start + floori(float(index * length) / used))
	return result


static func _remove_key(image: Image, configured: String) -> bool:
	var key: Color = Color.from_string(configured, Color.TRANSPARENT)
	if configured == "auto":
		key = (image.get_pixel(4, 4) + image.get_pixel(image.get_width() - 5, 4)
			+ image.get_pixel(4, image.get_height() - 5) + image.get_pixel(image.get_width() - 5, image.get_height() - 5)) * 0.25
	if key.a == 0.0:
		return false
	if minf(key.r, key.b) - key.g > 0.15:
		image.set_pixel(0, 0, key)
		return Keyer.remove_background(image, "plant", true)
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			var difference: float = Vector3(pixel.r - key.r, pixel.g - key.g, pixel.b - key.b).length()
			var coverage: float = smoothstep(0.06, 0.32, difference)
			if coverage <= 0.01:
				image.set_pixel(x, y, Color.TRANSPARENT)
			elif coverage < 1.0:
				var rgb: Color = (pixel - key * (1.0 - coverage)) / coverage
				image.set_pixel(x, y, Color(clampf(rgb.r, 0, 1), clampf(rgb.g, 0, 1), clampf(rgb.b, 0, 1), pixel.a * coverage))
	return true


static func _bounds(image: Image) -> Rect2i:
	var left: int = image.get_width()
	var top: int = image.get_height()
	var right: int = -1
	var bottom: int = -1
	var alpha_bounds: Rect2i = image.get_used_rect()
	for y in range(alpha_bounds.position.y, alpha_bounds.end.y):
		for x in range(alpha_bounds.position.x, alpha_bounds.end.x):
			if image.get_pixel(x, y).a >= 0.75:
				left = mini(left, x)
				top = mini(top, y)
				right = maxi(right, x)
				bottom = maxi(bottom, y)
	return Rect2i(left, top, right - left + 1, bottom - top + 1)


static func _body_center(image: Image, bounds: Rect2i) -> float:
	var sum: float = 0.0
	var weight: float = 0.0
	for y in range(bounds.position.y + roundi(bounds.size.y * 0.27), bounds.position.y + roundi(bounds.size.y * 0.44)):
		for x in range(bounds.position.x, bounds.end.x):
			var alpha: float = image.get_pixel(x, y).a
			sum += x * alpha
			weight += alpha
	return sum / weight if weight > 0.0 else bounds.get_center().x


static func _cycles(frames: Array[Image], minimum: int, maximum: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for start in range(1, frames.size() - maxi(minimum, 2)):
		for end in range(start + maxi(minimum, 2), mini(frames.size() - 1, start + maximum + 1)):
			var sum: float = 0.0
			for y in range(DESCRIPTOR_SIZE.y):
				var weight: float = 2.0 if y >= DESCRIPTOR_SIZE.y * 0.56 else 1.0
				for x in range(DESCRIPTOR_SIZE.x):
					var a: float = frames[start].get_pixel(x, y).a
					var b: float = frames[end].get_pixel(x, y).a
					var va: float = frames[start + 1].get_pixel(x, y).a - frames[start - 1].get_pixel(x, y).a
					var vb: float = frames[end + 1].get_pixel(x, y).a - frames[end - 1].get_pixel(x, y).a
					sum += weight * (absf(a - b) + 0.5 * absf(va - vb))
			result.append({"start": start, "end": end, "score": sum / float(frames[0].get_width() * frames[0].get_height())})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] < b["score"])
	return result


static func _atlas(frames: Array[Image], output: String, height: int, reference: float, anchor: Vector2i) -> Dictionary:
	if height < 16 or height > 512:
		return {}
	var factor: float = height / reference
	var area := Vector2i((Vector2(frames[0].get_size()) * factor).ceil())
	var stride: Vector2i = area + Vector2i.ONE * (GUTTER * 2)
	var columns: int = ceili(sqrt(float(frames.size()) * stride.y / stride.x))
	var size := Vector2i(columns * stride.x, ceili(float(frames.size()) / columns) * stride.y)
	if size.x > 8192 or size.y > 8192:
		push_error("Атлас слишком большой, уменьшите разрешение или исходный ролик")
		return {}
	var atlas: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var rectangles: Array = []
	for index in range(frames.size()):
		var frame: Image = frames[index].duplicate()
		frame.premultiply_alpha()
		frame.resize(area.x, area.y, Image.INTERPOLATE_LANCZOS)
		for y in range(area.y):
			for x in range(area.x):
				var pixel: Color = frame.get_pixel(x, y)
				if pixel.a > 0.0:
					frame.set_pixel(x, y, Color(minf(pixel.r / pixel.a, 1.0), minf(pixel.g / pixel.a, 1.0), minf(pixel.b / pixel.a, 1.0), pixel.a))
		@warning_ignore("integer_division")
		var base: Vector2i = Vector2i(index % columns, index / columns) * stride + Vector2i.ONE * GUTTER
		atlas.blit_rect(frame, Rect2i(Vector2i.ZERO, area), base)
		rectangles.append([base.x, base.y, area.x, area.y])
	var filename: String = "walk_%d.png" % height
	if atlas.save_png(output.path_join(filename)) != OK:
		return {}
	var local_anchor: Vector2 = Vector2(anchor) * Vector2(area) / Vector2(frames[0].get_size())
	return {"texture": filename, "height": height, "size": [size.x, size.y], "rectangles": rectangles,
		"anchor": [local_anchor.x, local_anchor.y], "padding": GUTTER}
