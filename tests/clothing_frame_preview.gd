extends RefCounted

const Builder = preload("res://tools/prepare_clothing_frame.gd")
const Alignment = preload("res://tools/prepare_body_alignment.gd")
const PNG = preload("res://tools/prepare_body_composite.gd")
const TITLES: Array[String] = ["Собранный персонаж", "Базовое тело", "Туника отдельно",
	"Брюки отдельно", "Пояс отдельно", "Сандалии отдельно", "Очищенный оригинал",
	"Оригинал + сборка", "Разница с оригиналом", "Порядок слоёв",
	"Скрытые участки", "Возможное просвечивание"]
const COLORS: Array[Color] = [Color("#649bd8"), Color("#65bb86"), Color("#e6bc61"), Color("#d589d2")]
const ALL := 15
var worn: int = ALL
var mode: int = 0
var weight: float = 0.5
var frame: Dictionary
var body: Image
var original: Image
var layers: Array[Image] = []
var hidden: Array[Image] = []
var cached: Dictionary = {}


func load_sources() -> bool:
	frame = JSON.parse_string(FileAccess.get_file_as_string(Alignment.OUTPUT + "alignment.json"))
	body = PNG.read_png(Builder.BODY)
	original = PNG.read_png(Builder.REFERENCE)
	if body == null or original == null:
		return false
	for id: String in Builder.IDS:
		var layer: Image = PNG.read_png(Builder.OUTPUT + id + "_master.png")
		var gap: Image = PNG.read_png(Builder.OUTPUT + id + "_missing.png")
		if layer == null or gap == null:
			return false
		layers.append(layer)
		hidden.append(gap)
	return true


func set_worn(value: int) -> void:
	worn = value & ALL
	cached.clear()


func set_mode(value: int) -> void:
	mode = clampi(value, 0, TITLES.size() - 1)
	cached.clear()


func set_weight(value: float) -> void:
	weight = clampf(value, 0.0, 1.0)
	cached.clear()


func assembly(bits: int, colored: bool = false) -> Image:
	var result: Image = body.duplicate()
	var rect := Rect2i(Vector2i.ZERO, body.get_size())
	for index in range(layers.size()):
		if (bits & (1 << index)) == 0:
			continue
		var layer: Image = layers[index]
		if colored:
			layer = layer.duplicate()
			for y in range(rect.size.y):
				for x in range(rect.size.x):
					var a: float = layer.get_pixel(x, y).a
					if a > 0.0:
						layer.set_pixel(x, y, Color(COLORS[index], a))
		result.blend_rect(layer, rect, Vector2i.ZERO)
	return result


func _diagnostic(result: Image, kind: int) -> Image:
	for y in range(result.get_height()):
		for x in range(result.get_width()):
			var pixel: Color = result.get_pixel(x, y)
			if kind == 8:
				var source: Color = original.get_pixel(x, y)
				var delta: float = maxf(absf(source.a - pixel.a),
					maxf(absf(source.r * source.a - pixel.r * pixel.a),
					maxf(absf(source.g * source.a - pixel.g * pixel.a), absf(source.b * source.a - pixel.b * pixel.a))))
				result.set_pixel(x, y, Color(1.0, 0.54, 0.14, delta))
			else:
				var missing: bool = false
				var covered: bool = false
				for index in range(layers.size()):
					if (worn & (1 << index)) != 0:
						missing = missing or hidden[index].get_pixel(x, y).a > 0.0
						covered = covered or layers[index].get_pixel(x, y).a >= 0.85
				if missing and (kind == 10 or not covered and body.get_pixel(x, y).a > 0.5):
					var mark := Color(1.0, 0.24, 0.62, 0.62) if kind == 10 else Color(1.0, 0.18, 0.06, 0.8)
					result.set_pixel(x, y, pixel.blend(mark))
	return result


func display_image() -> Image:
	match mode:
		1: return body
		2: return layers[1]
		3: return layers[0]
		4: return layers[2]
		5: return layers[3]
		6: return original
		7:
			if weight == 0.0:
				return original
			if weight == 1.0:
				return assembly(worn)
			var mixed: Image = assembly(worn)
			for y in range(mixed.get_height()):
				for x in range(mixed.get_width()):
					var first: Color = original.get_pixel(x, y)
					var second: Color = mixed.get_pixel(x, y)
					var a: float = lerpf(first.a, second.a, weight)
					if a > 0.0:
						var left := Vector3(first.r, first.g, first.b) * first.a
						var right := Vector3(second.r, second.g, second.b) * second.a
						var rgb: Vector3 = left.lerp(right, weight) / a
						mixed.set_pixel(x, y, Color(rgb.x, rgb.y, rgb.z, a))
			return mixed
		8, 10, 11: return _diagnostic(assembly(worn), mode)
		9: return assembly(worn, true)
		_: return assembly(worn)


func texture(small: bool) -> ImageTexture:
	if not cached.has(small):
		var raster: Image = display_image()
		if small:
			raster = Builder.reduce(raster, frame)
		cached[small] = ImageTexture.create_from_image(raster)
	return cached[small]


func image_rect(foot: Vector2, scale_value: float, small: bool, mirror: bool) -> Rect2:
	var start: Vector2 = Alignment.point(frame["canvas"]) if small else Vector2.ZERO
	var origin: Vector2 = (start - Alignment.point(frame["anchor"])) * scale_value
	var extent: Vector2 = Vector2(texture(small).get_size()) * scale_value
	if small:
		extent /= float(frame["low_factor"])
	if mirror:
		origin.x = -origin.x - extent.x
	return Rect2(foot + origin, extent)
