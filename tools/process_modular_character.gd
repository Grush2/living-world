extends SceneTree

const Keyer = preload("res://tools/process_nature_sprite.gd")
const SPEC := "res://tools/modular_character_masks.json"
const OUTPUT := "res://assets/characters/modular"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	quit(0 if build(args[0] if not args.is_empty() else OUTPUT) else 1)


static func point(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))


static func build(folder: String) -> bool:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	var sources: Dictionary = spec["sources"]
	var images: Dictionary[String, Image] = {}
	var target: String = ProjectSettings.globalize_path(folder).replace("\\", "/").simplify_path()
	var originals: String = ProjectSettings.globalize_path("res://art_sources").replace("\\", "/")
	if target.to_lower().begins_with(originals.to_lower()) or DirAccess.make_dir_recursive_absolute(target) != OK:
		return false
	for category: String in sources:
		var source: Dictionary = sources[category]
		var path: String = "res://" + str(source["path"])
		var image: Image = Image.load_from_file(path)
		if image == null or image.is_empty():
			printerr("Отсутствует исходник: ", path)
			return false
		image.convert(Image.FORMAT_RGBA8)
		if not Keyer.remove_background(image, "plant", true):
			return false
		images[category] = image
		source["sha256"] = FileAccess.get_sha256(path)
		source["bounds"] = _rect_array(image.get_used_rect())
		source["texture"] = category + "_reference.png"
		if image.get_region(image.get_used_rect()).save_png(target.path_join(source["texture"])) != OK:
			return false
	var modules: Array = []
	for rule: Dictionary in spec["modules"]:
		var metadata: Dictionary = _write_module(rule, sources[rule["source"]], images[rule["source"]], target)
		if metadata.is_empty():
			return false
		modules.append(metadata)
	var file: FileAccess = FileAccess.open(target.path_join("modules.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": 1, "sources": sources, "modules": modules}, "\t", true, true) + "\n")
	return true


static func _write_module(rule: Dictionary, source: Dictionary, image: Image, target: String) -> Dictionary:
	var pivots: Dictionary = source["pivots"]
	var pivot: Vector2 = point(pivots[rule["bone"]])
	var offset: Vector2 = pivot - point(pivots[rule["parent"]])
	var id: String = rule["id"]
	var metadata: Dictionary = {
		"id": id, "bone": rule["bone"], "parent_bone": rule["parent"], "order": rule["z"],
		"quality": rule["quality"], "notes_ru": rule["notes"], "category": rule["source"],
		"side": "left" if id.ends_with("_left") else ("right" if id.ends_with("_right") else "center"),
		"source_path": source["path"], "source_size": [image.get_width(), image.get_height()],
		"local_offset": [offset.x, offset.y], "texture": null, "texture_size": null,
		"pivot_px": null, "pivot_uv": null, "source_rect": null,
	}
	if rule["quality"] == "D":
		return metadata
	var polygon := PackedVector2Array()
	var bounds := Rect2(pivot, Vector2.ZERO)
	for pair: Array in rule["polygon"]:
		var vertex: Vector2 = point(pair)
		polygon.append(vertex)
		bounds = bounds.expand(vertex)
	# Поля включают точку вращения даже у неполного фрагмента.
	var region := Rect2i(Vector2i(bounds.position.floor()), Vector2i(bounds.size.ceil())).grow(2)
	var sprite := Image.create_empty(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
	const SAMPLES: Array[Vector2] = [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]
	for y in range(region.size.y):
		for x in range(region.size.x):
			var source_pixel: Vector2i = region.position + Vector2i(x, y)
			if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(source_pixel):
				continue
			var color: Color = image.get_pixelv(source_pixel)
			if color.a == 0.0:
				continue
			# Кожа между ремнями остаётся частью тела.
			if id.begins_with("sandal_") and color.r > 0.62 and color.g > 0.34 and color.b > 0.22 and color.r - color.g > 0.1:
				continue
			var coverage: int = 0
			for sample: Vector2 in SAMPLES:
				coverage += int(Geometry2D.is_point_in_polygon(Vector2(source_pixel) + sample, polygon))
			if coverage > 0:
				color.a *= coverage * 0.25
				sprite.set_pixel(x, y, color)
	var used: Rect2i = sprite.get_used_rect()
	if not used.has_area():
		return {}
	var crop: Rect2i = used.expand(Vector2i(pivot) - region.position).grow(2).intersection(Rect2i(Vector2i.ZERO, sprite.get_size()))
	sprite = sprite.get_region(crop)
	region.position += crop.position
	region.size = crop.size
	var local_pivot: Vector2 = pivot - Vector2(region.position)
	var uv: Vector2 = local_pivot / Vector2(region.size)
	var filename: String = id + ".png"
	if sprite.save_png(target.path_join(filename)) != OK:
		return {}
	metadata["texture"] = filename
	metadata["texture_size"] = [region.size.x, region.size.y]
	metadata["pivot_px"] = [local_pivot.x, local_pivot.y]
	metadata["pivot_uv"] = [uv.x, uv.y]
	metadata["source_rect"] = _rect_array(region)
	return metadata


static func _rect_array(rect: Rect2i) -> Array[int]:
	return [rect.position.x, rect.position.y, rect.size.x, rect.size.y]
