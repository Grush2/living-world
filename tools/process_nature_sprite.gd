extends SceneTree

const PADDING := 3


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 3 or (args[2] != "native" and args[2].to_int() < 16):
		printerr("Usage: <source.png> <output.png> <long side|native> [normalized trunk x] [palm|spruce|fir|plant|blue_berries]")
		quit(2)
		return
	var source: String = _absolute(args[0])
	var destination: String = _absolute(args[1])
	if source.nocasecmp_to(destination) == 0:
		printerr("Source and destination must be different files.")
		quit(2)
		return
	var image: Image = Image.load_from_file(source)
	if image == null or image.is_empty():
		quit(1)
		return
	image.convert(Image.FORMAT_RGBA8)
	var profile: String = args[4] if args.size() > 4 else ""
	if not remove_background(image, profile, args[2] == "native"):
		printerr("The top-left pixel must be clean magenta background.")
		quit(2)
		return
	if args[2] == "native":
		quit(0 if image.save_png(destination) == OK else 1)
		return
	_resize_and_save(image, args, destination, profile)


static func remove_background(image: Image, profile: String, despill: bool) -> bool:
	var key: Color = image.get_pixel(0, 0)
	var key_chroma: float = _magenta(key)
	var plant: bool = profile in ["plant", "blue_berries"]
	var key_hue: Vector3 = _chromaticity(key)
	if key_chroma < (0.15 if plant else 0.4):
		return false
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			# Estimate the background fraction from magenta excess over green.
			var coverage: float = 1.0 - clampf((_magenta(pixel) - 0.015) / (key_chroma - 0.07), 0.0, 1.0)
			if plant:
				# Dark backdrop shadows share the key's chromaticity, even when their brightness drops.
				var hue_distance: float = _chromaticity(pixel).distance_to(key_hue)
				coverage *= smoothstep(0.028, 0.11, hue_distance)
				if profile == "blue_berries":
					# A blue surface has a stronger blue channel than red; magenta has both.
					coverage = maxf(coverage, smoothstep(0.045, 0.14, pixel.b - pixel.r))
			if profile in ["palm", "spruce"] and float(y) / image.get_height() > 0.87:
				# Ground shadows darken the magenta backdrop but retain its hue.
				var saturation: float = _magenta(pixel) / maxf(maxf(pixel.r, pixel.b), 0.001)
				coverage *= 1.0 - smoothstep(0.39, 0.63, saturation)
			if coverage <= 0.015 or pixel.a == 0.0:
				image.set_pixel(x, y, Color.TRANSPARENT)
			elif coverage < 1.0:
				var unmixed: Color = (pixel - key * (1.0 - coverage)) / coverage
				var rgb := Color(clampf(unmixed.r, 0.0, 1.0),
					clampf(unmixed.g, 0.0, 1.0), clampf(unmixed.b, 0.0, 1.0), pixel.a * coverage)
				if despill:
					var spill: float = maxf(_magenta(rgb) - 0.025, 0.0)
					rgb.r = maxf(rgb.r - spill, 0.0)
					rgb.b = maxf(rgb.b - spill, 0.0)
				image.set_pixel(x, y, rgb)
	return true


func _resize_and_save(image: Image, args: PackedStringArray, destination: String, profile: String) -> void:
	var bounds: Rect2i = image.get_used_rect()
	if bounds.has_area() == false:
		quit(1)
		return
	image = image.get_region(bounds)
	var final_side: int = args[2].to_int()
	var factor: float = float(final_side - 2 * PADDING) / maxi(bounds.size.x, bounds.size.y)
	var size := Vector2i((Vector2(bounds.size) * factor).round())
	size = size.max(Vector2i.ONE)
	image.premultiply_alpha()
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	for y in range(size.y):
		for x in range(size.x):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.0:
				var rgb: Color = Color(minf(pixel.r / pixel.a, 1.0),
					minf(pixel.g / pixel.a, 1.0), minf(pixel.b / pixel.a, 1.0), pixel.a)
				# Neutralize remaining spill on soft edges, including resampling overshoot.
				if rgb.a < 1.0:
					var spill: float = maxf(_magenta(rgb) - 0.025, 0.0)
					rgb.r -= spill
					rgb.b -= spill
				if profile == "fir":
					var cyan: float = maxf(minf(rgb.g, rgb.b) - rgb.r, 0.0)
					rgb.b -= cyan * 0.64
					rgb.r += cyan * 0.32
				image.set_pixel(x, y, rgb)
			else:
				image.set_pixel(x, y, Color.TRANSPARENT)
	var output: Image = Image.create_empty(size.x + 2 * PADDING, size.y + 2 * PADDING, false, Image.FORMAT_RGBA8)
	output.fill(Color.TRANSPARENT)
	output.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(PADDING, PADDING))
	var trunk_x: float = args[3].to_float() if args.size() > 3 else 0.5
	var anchor := Vector2(PADDING + size.x * clampf(trunk_x, 0.0, 1.0), PADDING + size.y)
	print("bounds=", bounds, " size=", output.get_size(), " anchor=", anchor / Vector2(output.get_size()))
	quit(0 if output.save_png(destination) == OK else 1)


static func _magenta(color: Color) -> float:
	return minf(color.r, color.b) - color.g


static func _chromaticity(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b) / maxf(color.r + color.g + color.b, 0.001)


func _absolute(path: String) -> String:
	var global_path: String = ProjectSettings.globalize_path(path.replace("\\", "/"))
	if global_path.is_absolute_path():
		return global_path.simplify_path()
	return ProjectSettings.globalize_path("res://").path_join(global_path).simplify_path()
