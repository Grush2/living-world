extends SceneTree

const Keyer = preload("res://tools/process_nature_sprite.gd")
const SPEC := "res://tools/body_alignment_landmarks.json"
const OUTPUT := "res://assets/characters/body_alignment_experiment/"
const NAMES: Array[String] = ["reference", "flux", "chatgpt"]
const TARGET_HEIGHT := 128.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or args.size() > 2:
		printerr("Usage: <full frame 000002.png> [output folder]")
		quit(2)
		return
	quit(0 if build(args[0], args[1] if args.size() == 2 else OUTPUT) else 1)


static func point(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))


static func build(reference: String, destination: String) -> bool:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	var folder: String = ProjectSettings.globalize_path(destination).replace("\\", "/").simplify_path()
	var originals: String = ProjectSettings.globalize_path("res://art_sources").replace("\\", "/")
	if folder.to_lower().begins_with(originals.to_lower()) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var sources: Dictionary = spec["sources"]
	sources["reference"] = reference
	var low_factor: float = TARGET_HEIGHT / float(spec["reference_height"])
	var canvas: Array = spec["canvas"]
	var low_origin := Vector2(float(canvas[0]), float(canvas[1]))
	var low_size := Vector2i((Vector2(float(canvas[2]), float(canvas[3])) * low_factor).ceil())
	var images: Dictionary = {}
	for name: String in NAMES:
		var source: String = sources[name]
		var native := Image.new()
		if native.load_png_from_buffer(FileAccess.get_file_as_bytes(source)) != OK:
			push_error("Не удалось открыть ", source)
			return false
		native.convert(Image.FORMAT_RGBA8)
		if name != "reference" and not Keyer.remove_background(native, "plant", true):
			return false
		var fit: Transform2D = Transform2D.IDENTITY if name == "reference" else _fit(spec, name)
		var scale_value: float = fit.x.x
		var visible_bounds: Rect2i = native.get_used_rect()
		var low: Image = _bake(native, fit.affine_inverse(), low_origin, low_size, low_factor)
		var master: String = name + "_master.png"
		var reduced: String = name + "_128.png"
		if native.save_png(folder.path_join(master)) != OK or low.save_png(folder.path_join(reduced)) != OK:
			return false
		var points: Dictionary = {}
		for row: Dictionary in spec["points"]:
			if row[name] != null:
				var mapped: Vector2 = fit * point(row[name])
				points[row["id"]] = [mapped.x, mapped.y]
		images[name] = {"master": master, "reduced": reduced, "source_size": [native.get_width(), native.get_height()],
			"source_sha256": FileAccess.get_sha256(source), "scale": scale_value,
			"offset": [fit.origin.x, fit.origin.y], "points": points,
			"alpha_bounds": [visible_bounds.position.x, visible_bounds.position.y, visible_bounds.size.x, visible_bounds.size.y],
			"scanlines": _scanlines(native, fit.affine_inverse(), canvas)}
	var positions: Array[Dictionary] = []
	for row: Dictionary in spec["points"]:
		positions.append({"id": row["id"], "label": row["label"], "kind": row["kind"], "fit": row["id"] in spec["fit"]})
	var manifest: Dictionary = {"version": 1, "source_frame": 2, "images": images, "points": positions,
		"anchor": spec["anchor"], "canvas": canvas, "reference_height": spec["reference_height"],
		"low_factor": low_factor, "reduced_size": [low_size.x, low_size.y]}
	var file: FileAccess = FileAccess.open(folder.path_join("alignment.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(manifest, "\t", true, true) + "\n")
	return true


static func _fit(spec: Dictionary, name: String) -> Transform2D:
	var a: Array[Vector2] = []
	var b: Array[Vector2] = []
	var center_a := Vector2.ZERO
	var center_b := Vector2.ZERO
	for mark: Dictionary in spec["points"]:
		if mark["id"] in spec["fit"]:
			a.append(point(mark[name]))
			b.append(point(mark["reference"]))
			center_a += a[-1]
			center_b += b[-1]
	center_a /= float(a.size())
	center_b /= float(b.size())
	var dot_sum: float = 0.0
	var energy: float = 0.0
	for index in range(a.size()):
		var delta: Vector2 = a[index] - center_a
		dot_sum += delta.dot(b[index] - center_b)
		energy += delta.length_squared()
	var ratio: float = dot_sum / energy
	return Transform2D(0.0, Vector2.ONE * ratio, 0.0, center_b - center_a * ratio)


static func _bake(image: Image, inverse: Transform2D, origin: Vector2, size: Vector2i, factor: float) -> Image:
	var result: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	# Усреднение подвыборок в премультиплированном виде не переносит цвет прозрачных пикселей.
	var native_step: Vector2 = inverse.basis_xform(Vector2.ONE / factor)
	var samples: int = clampi(ceili(native_step.x), 2, 8)
	var area := Rect2i(Vector2i.ZERO, image.get_size())
	for y in range(size.y):
		for x in range(size.x):
			var total := Color(0, 0, 0, 0)
			for sy in range(samples):
				for sx in range(samples):
					var position: Vector2 = inverse * (origin + (Vector2(x, y) + Vector2(sx + 0.5, sy + 0.5) / samples) / factor)
					var pixel := Vector2i(position.floor())
					if area.has_point(pixel):
						var rgba: Color = image.get_pixelv(pixel)
						total += Color(rgba.r * rgba.a, rgba.g * rgba.a, rgba.b * rgba.a, rgba.a)
			if total.a > 0.0:
				result.set_pixel(x, y, Color(total.r / total.a, total.g / total.a, total.b / total.a, total.a / (samples * samples)))
	return result


static func _scanlines(image: Image, inverse: Transform2D, canvas: Array) -> Dictionary:
	var result: Dictionary = {}
	var area := Rect2i(Vector2i.ZERO, image.get_size())
	for y: int in [59, 190, 245, 330, 420, 502]:
		var runs: Array[int] = []
		var length: int = 0
		for x in range(int(canvas[0]), int(canvas[0]) + int(canvas[2])):
			var sample := Vector2i((inverse * Vector2(x, y)).floor())
			if area.has_point(sample) and image.get_pixelv(sample).a >= 0.75:
				length += 1
			elif length > 0:
				runs.append(length)
				length = 0
		if length > 0:
			runs.append(length)
		result[str(y)] = runs
	return result
