extends SceneTree

const Alignment = preload("res://tools/prepare_body_alignment.gd")
const SPEC := "res://tools/body_composite_masks.json"
const OUTPUT := "res://assets/characters/body_composite_experiment/"
const SOURCE_DIR := Alignment.OUTPUT
const FILES: Array[String] = ["composite_master.png", "composite_128.png", "original_weight.png",
	"provenance.png", "transition.png", "composite.json"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	quit(0 if build(args[0] if not args.is_empty() else OUTPUT) else 1)


static func read_png(path: String) -> Image:
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


static func build(destination: String) -> bool:
	var folder: String = ProjectSettings.globalize_path(destination).replace("\\", "/").simplify_path()
	var originals: String = ProjectSettings.globalize_path("res://art_sources").replace("\\", "/")
	if folder.to_lower().begins_with(originals.to_lower()) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var alignment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE_DIR + "alignment.json"))
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	var reference_data: Dictionary = alignment["images"]["reference"]
	var flux_data: Dictionary = alignment["images"]["flux"]
	var reference_path: String = SOURCE_DIR + str(reference_data["master"])
	var flux_path: String = SOURCE_DIR + str(flux_data["master"])
	var reference: Image = read_png(reference_path)
	var flux: Image = read_png(flux_path)
	if reference == null or flux == null:
		return false
	var extent: Vector2i = reference.get_size()
	var fit := Transform2D(0.0, Vector2.ONE * float(flux_data["scale"]), 0.0, Alignment.point(flux_data["offset"]))
	# Усреднение FLUX выполняется только при переводе из его исходных пикселей в координаты кадра №2.
	var registered: Image = Alignment._bake(flux, fit.affine_inverse(), Vector2.ZERO, extent, 1.0)
	var polygons: Array[PackedVector2Array] = []
	for zone: Dictionary in spec["zones"]:
		var polygon := PackedVector2Array()
		for vertex: Array in zone["polygon"]:
			polygon.append(Alignment.point(vertex))
		polygons.append(polygon)
	var master: Image = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var weight: Image = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var origins: Image = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var edges: Image = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var protected: int = 0
	var transitions: int = 0
	var restored: int = 0
	var forearm: Vector2 = Alignment.point(spec["forearm_transition_y"])
	for y in range(extent.y):
		for x in range(extent.x):
			var source: Color = reference.get_pixel(x, y)
			var base: Color = registered.get_pixel(x, y)
			if source.a == 0.0 and base.a == 0.0:
				continue
			var w: float = _weight(Vector2(x + 0.5, y + 0.5), polygons, float(spec["transition_px"]), forearm)
			w = roundf(w * 255.0) / 255.0
			var combined: Color = _blend(base, source, w)
			master.set_pixel(x, y, combined)
			weight.set_pixel(x, y, Color(1.0, 1.0, 1.0, w))
			if combined.a <= 0.0:
				continue
			if w >= 1.0:
				protected += 1
				origins.set_pixel(x, y, Color(1.0, 0.63, 0.12, combined.a))
			elif w <= 0.0:
				restored += 1
				origins.set_pixel(x, y, Color(0.21, 0.81, 1.0, combined.a))
			else:
				transitions += 1
				origins.set_pixel(x, y, Color(0.87, 0.48, 0.97, combined.a))
				edges.set_pixel(x, y, Color(0.94, 0.31, 0.82, combined.a))
	var canvas: Array = alignment["canvas"]
	var low: Image = Alignment._bake(master, Transform2D.IDENTITY,
		Alignment.point(canvas), Vector2i(Alignment.point(alignment["reduced_size"])), float(alignment["low_factor"]))
	var rasters: Array[Image] = [master, low, weight, origins, edges]
	for index in range(rasters.size()):
		if rasters[index].save_png(folder.path_join(FILES[index])) != OK:
			return false
	var points: Dictionary = flux_data["points"].duplicate()
	for id: String in ["crown", "chin", "eye", "nose", "neck", "elbow", "wrist", "finger"]:
		if reference_data["points"].has(id):
			points[id] = reference_data["points"][id]
	var report: Dictionary = {"version": 1, "source_frame": 2, "master": FILES[0], "reduced": FILES[1],
		"mask": FILES[2], "provenance": FILES[3], "transition": FILES[4], "scale": 1.0, "offset": [0, 0],
		"anchor": alignment["anchor"], "canvas": canvas, "reference_height": alignment["reference_height"],
		"low_factor": alignment["low_factor"], "points": points, "flux_scale": flux_data["scale"],
		"flux_offset": flux_data["offset"], "mask_spec": SPEC, "mask_spec_sha256": FileAccess.get_sha256(SPEC),
		"sources": {"reference": FileAccess.get_sha256(reference_path), "flux": FileAccess.get_sha256(flux_path)},
		"pixel_counts": {"original": protected, "transition": transitions, "flux": restored}}
	var file: FileAccess = FileAccess.open(folder.path_join(FILES[5]), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	print("Composite · protected ", protected, " · transition ", transitions, " · FLUX ", restored)
	return true


static func _weight(point: Vector2, polygons: Array[PackedVector2Array], width: float, forearm: Vector2) -> float:
	var maximum: float = 0.0
	for index_zone in range(polygons.size()):
		var polygon: PackedVector2Array = polygons[index_zone]
		if not Geometry2D.is_point_in_polygon(point, polygon):
			continue
		var distance: float = width
		for index in range(polygon.size()):
			var edge: Vector2 = Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])
			distance = minf(distance, point.distance_to(edge))
		var proximal: float = smoothstep(forearm.x, forearm.y, point.y) if index_zone == 1 else 1.0
		maximum = maxf(maximum, proximal * smoothstep(0.0, width, distance))
	return maximum


static func _blend(base: Color, source: Color, weight: float) -> Color:
	if weight >= 1.0:
		return source
	if weight <= 0.0:
		return base
	var a: float = lerpf(base.a, source.a, weight)
	if a <= 0.0:
		return Color.TRANSPARENT
	var rgb: Color = (base * base.a * (1.0 - weight) + source * source.a * weight) / a
	return Color(rgb.r, rgb.g, rgb.b, a)
