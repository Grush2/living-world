extends SceneTree

const Alignment = preload("res://tools/prepare_body_alignment.gd")
const Edges = preload("res://tools/prepare_character_edges.gd")
const PNG = preload("res://tools/prepare_body_composite.gd")
const MASKS := "res://tools/clothing_frame_02_masks.json"
const OUTPUT := "res://assets/characters/clothing_frame_02/"
const IDS: Array[String] = ["trousers", "tunic", "belt", "sandals"]
const REFERENCE := Edges.OUTPUT + "reference_master.png"
const BODY := Edges.OUTPUT + "composite_master.png"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	quit(0 if build(args[0] if not args.is_empty() else OUTPUT) else 1)


static func _regions(rows: Array) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for coordinates: Array in rows:
		var polygon := PackedVector2Array()
		for point: Array in coordinates:
			polygon.append(Alignment.point(point))
		result.append(polygon)
	return result


static func _inside(point: Vector2, regions: Array[PackedVector2Array]) -> bool:
	for polygon: PackedVector2Array in regions:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
	return false


static func reduce(image: Image, frame: Dictionary) -> Image:
	return Alignment._bake(image, Transform2D.IDENTITY, Alignment.point(frame["canvas"]),
		Vector2i(Alignment.point(frame["reduced_size"])), float(frame["low_factor"]))


static func build(destination: String) -> bool:
	var output: String = ProjectSettings.globalize_path(destination).replace("\\", "/").simplify_path()
	var project: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	if output.to_lower().begins_with(project.to_lower()) and output != ProjectSettings.globalize_path(OUTPUT).trim_suffix("/"):
		push_error("Используйте каталог эксперимента или временную папку вне проекта.")
		return false
	var source: Image = PNG.read_png(REFERENCE)
	var body: Image = PNG.read_png(BODY)
	if source == null or body == null or source.get_size() != body.get_size():
		return false
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		return false
	var frame: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Alignment.OUTPUT + "alignment.json"))
	var masks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MASKS))
	var skin: Array[PackedVector2Array] = _regions(masks["skin_exclusions"])
	var regions: Dictionary = {}
	var hidden: Dictionary = {}
	var layers: Dictionary = {}
	var missing: Dictionary = {}
	var extent: Vector2i = source.get_size()
	for id: String in IDS:
		regions[id] = _regions(masks[id])
		hidden[id] = _regions(masks["missing"][id])
		layers[id] = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
		missing[id] = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	for y in range(extent.y):
		for x in range(extent.x):
			var point := Vector2(x + 0.5, y + 0.5)
			var pixel: Color = source.get_pixel(x, y)
			var owner: String = ""
			if pixel.a > 0.0 and not _inside(point, skin):
				for index in range(IDS.size() - 1, -1, -1):
					var id: String = IDS[index]
					if _inside(point, regions[id]):
						owner = id
						layers[id].set_pixel(x, y, pixel)
						break
			for id: String in IDS:
				if id != owner and _inside(point, hidden[id]):
					missing[id].set_pixel(x, y, Color(1.0, 0.25, 0.65, 0.65))
	for id: String in IDS:
		var layer: Image = layers[id]
		if layer.save_png(output.path_join(id + "_master.png")) != OK \
			or reduce(layer, frame).save_png(output.path_join(id + "_128.png")) != OK \
			or missing[id].save_png(output.path_join(id + "_missing.png")) != OK:
			return false
	var manifest: FileAccess = FileAccess.open(output.path_join("clothing.json"), FileAccess.WRITE)
	if manifest == null:
		return false
	manifest.store_string(JSON.stringify({"version": 1, "frame": 2, "order_after_body": IDS,
		"anchor": frame["anchor"], "canvas": frame["canvas"], "reduced_size": frame["reduced_size"],
		"low_factor": frame["low_factor"], "mask_path": MASKS, "reference_sha256": FileAccess.get_sha256(REFERENCE),
		"body_sha256": FileAccess.get_sha256(BODY), "masks_sha256": FileAccess.get_sha256(MASKS)}, "\t") + "\n")
	return true
