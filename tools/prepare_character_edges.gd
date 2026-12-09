extends SceneTree

const Composite = preload("res://tools/prepare_body_composite.gd")
const Alignment = preload("res://tools/prepare_body_alignment.gd")
const OUTPUT := "res://assets/characters/edge_cleanup_experiment/"
const IDS: Array[String] = ["reference", "composite"]
const SEARCH_RADIUS := 3
const FALLBACK_RADIUS := 5
const SOLID_ALPHA := 0.97
const DIRECTIONS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	quit(0 if build(args[0] if not args.is_empty() else OUTPUT) else 1)


static func build(destination: String) -> bool:
	var output: String = ProjectSettings.globalize_path(destination).replace("\\", "/").simplify_path()
	var originals: String = ProjectSettings.globalize_path("res://art_sources").replace("\\", "/")
	if output.to_lower().begins_with(originals.to_lower()) or DirAccess.make_dir_recursive_absolute(output) != OK:
		return false
	var frame: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Alignment.OUTPUT + "alignment.json"))
	var composite: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Composite.OUTPUT + "composite.json"))
	var sources: Dictionary[String, String] = {
		"reference": Alignment.OUTPUT + "reference_master.png", "composite": Composite.OUTPUT + "composite_master.png"}
	var images: Dictionary = {}
	for id: String in IDS:
		var source: Image = Composite.read_png(sources[id])
		if source == null:
			return false
		var result: Dictionary = clean(source)
		var image: Image = result["image"]
		var changes: Image = result["changes"]
		var low: Image = Alignment._bake(image, Transform2D.IDENTITY, Alignment.point(frame["canvas"]),
			Vector2i(Alignment.point(frame["reduced_size"])), float(frame["low_factor"]))
		var alpha_view: Image = Image.create_empty(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8)
		for y in range(source.get_height()):
			for x in range(source.get_width()):
				var a: float = source.get_pixel(x, y).a
				alpha_view.set_pixel(x, y, Color(a, a, a, 1.0))
		var rasters: Array[Image] = [image, low, changes, alpha_view]
		var roles: Array[String] = ["master", "128", "changes", "alpha"]
		var row: Dictionary = {"source_sha256": FileAccess.get_sha256(sources[id]), "counts": result["counts"],
			"points": frame["images"]["reference"]["points"] if id == "reference" else composite["points"],
			"scale": 1.0, "offset": [0.0, 0.0]}
		for index in range(roles.size()):
			var filename: String = id + "_" + roles[index] + ".png"
			if rasters[index].save_png(output.path_join(filename)) != OK:
				return false
			row["reduced" if roles[index] == "128" else roles[index]] = filename
		images[id] = row
		print(id, " ", result["counts"])
	var flux: Image = Composite.read_png(Alignment.OUTPUT + "flux_master.png")
	if flux == null:
		return false
	var flux_counts: Dictionary = clean(flux)["counts"]
	var file: FileAccess = FileAccess.open(output.path_join("edges.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": 1, "source_frame": 2, "images": images,
		"anchor": frame["anchor"], "canvas": frame["canvas"], "reference_height": frame["reference_height"],
		"low_factor": frame["low_factor"], "radius": SEARCH_RADIUS, "fallback_radius": FALLBACK_RADIUS, "solid_alpha": SOLID_ALPHA,
		"flux_diagnostic_only": flux_counts}, "\t", true, true) + "\n")
	return true


static func clean(source: Image) -> Dictionary:
	var result: Image = source.duplicate()
	var extent: Vector2i = source.get_size()
	var marks: Image = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var counts: Dictionary = {"partial": 0, "green_before": 0, "magenta_before": 0, "white_before": 0,
		"green_after": 0, "magenta_after": 0, "white_after": 0, "changed": 0}
	var bounds := Rect2i(Vector2i.ZERO, extent)
	for y in range(extent.y):
		for x in range(extent.x):
			var position := Vector2i(x, y)
			var pixel: Color = source.get_pixelv(position)
			if pixel.a <= 0.0 or pixel.a >= SOLID_ALPHA:
				continue
			counts["partial"] += 1
			var neighbor: Color = _interior(source, position, bounds, SEARCH_RADIUS)
			if neighbor.a == 0.0 and pixel.a < 0.45 and not classify(pixel, Color.BLACK).is_empty():
				neighbor = _interior(source, position, bounds, FALLBACK_RADIUS)
			if neighbor.a == 0.0:
				continue
			var kind: String = classify(pixel, neighbor)
			if kind.is_empty():
				continue
			counts[kind + "_before"] += 1
			# Оценка цвета по близким внутренним пикселям, без изменения покрытия.
			var changed: Color = pixel.lerp(neighbor, 0.88)
			changed.a = pixel.a
			if classify(changed, neighbor) == "green":
				changed.g = minf(changed.g, maxf(changed.r, changed.b) + 0.02)
			result.set_pixelv(position, changed)
			var after: String = classify(result.get_pixelv(position), neighbor)
			if not after.is_empty():
				counts[after + "_after"] += 1
			counts["changed"] += 1
			var shade: Color = Color.CYAN if kind == "green" else (Color.HOT_PINK if kind == "magenta" else Color.YELLOW)
			marks.set_pixelv(position, shade)
	return {"image": result, "changes": marks, "counts": counts}


static func classify(pixel: Color, neighbor: Color) -> String:
	var green: float = pixel.g - maxf(pixel.r, pixel.b)
	var purple: float = minf(pixel.r, pixel.b) - pixel.g
	if green > 0.025 and green > neighbor.g - maxf(neighbor.r, neighbor.b) + 0.035:
		return "green"
	if purple > 0.08 and purple > minf(neighbor.r, neighbor.b) - neighbor.g + 0.06:
		return "magenta"
	var lowest: float = minf(minf(pixel.r, pixel.g), pixel.b)
	var highest: float = maxf(maxf(pixel.r, pixel.g), pixel.b)
	if lowest > 0.69 and highest - lowest < 0.24 and lowest > minf(minf(neighbor.r, neighbor.g), neighbor.b) + 0.12:
		return "white"
	return ""


static func _interior(image: Image, point: Vector2i, bounds: Rect2i, radius: int) -> Color:
	var sum := Color(0, 0, 0, 0)
	var weight: float = 0.0
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var delta := Vector2i(x, y)
			var distance: int = delta.length_squared()
			var p: Vector2i = point + delta
			if distance == 0 or distance > radius * radius or not bounds.has_point(p):
				continue
			var pixel: Color = image.get_pixelv(p)
			if pixel.a < SOLID_ALPHA:
				continue
			var support: int = 0
			for direction: Vector2i in DIRECTIONS:
				var side: Vector2i = p + direction
				support += int(bounds.has_point(side) and image.get_pixelv(side).a >= SOLID_ALPHA)
			if support >= 2:
				var local: float = 1.0 / distance
				weight += local
				sum += pixel * local
	return sum / weight if weight > 0.0 else Color.TRANSPARENT
