class_name SnapshotReader
extends RefCounted

const FLOAT32_MAX: float = 3.4028234663852886e38
const MAX_ID: int = 9223372036854775806
var error: String = ""


func reject(field: String) -> void:
	if error.is_empty():
		error = "Некорректное поле сохранения: " + field


func object(value: Variant, field: String) -> Dictionary:
	if value is Dictionary:
		return value
	reject(field)
	return {}


func items(value: Variant, field: String, maximum: int, exact: int = -1) -> Array:
	if value is Array and value.size() <= maximum and (exact < 0 or value.size() == exact):
		return value
	reject(field)
	return []


func string(value: Variant, field: String) -> String:
	if value is String and value.length() <= 4096:
		return value
	reject(field)
	return ""


func flag(value: Variant, field: String) -> bool:
	if value is bool:
		return value
	reject(field)
	return false


func number(value: Variant, field: String, low: float = 0.0, high: float = 1.7976931348623157e308) -> float:
	if value is float or value is int:
		var result: float = float(value)
		if is_finite(result) and result >= low and result <= high:
			return result
	reject(field)
	return low


func small_int(value: Variant, field: String, low: int, high: int) -> int:
	var result: float = number(value, field, low, high)
	if result == floorf(result):
		return int(result)
	reject(field)
	return low


# JSON числа проходят через double. Храним идентификаторы и полные состояния RNG строками.
func integer_text(value: Variant, field: String) -> int:
	if value is String and value.length() <= 20 and value.is_valid_int():
		var result: int = value.to_int()
		if str(result) == value:
			return result
	reject(field)
	return 0


func identifier(value: Variant, field: String, optional: bool = false) -> int:
	var id: int = integer_text(value, field)
	if (optional and id == -1) or (id > 0 and id <= MAX_ID):
		return id
	reject(field)
	return -1


static func pair(value: Vector2) -> Array:
	return [value.x, value.y]


static func cell_pair(value: Vector2i) -> Array:
	return [value.x, value.y]


func position(value: Variant, field: String, world: WorldData) -> Vector2:
	var data: Array = items(value, field, 2, 2)
	if data.is_empty():
		return Vector2.ZERO
	var point := Vector2(number(data[0], field), number(data[1], field))
	if not point.is_finite() or not Rect2(Vector2.ZERO, Vector2(world.width, world.height) * MovementSystem.TILE_SIZE).has_point(point):
		reject(field)
	return point


func cell(value: Variant, field: String, world: WorldData) -> Vector2i:
	var data: Array = items(value, field, 2, 2)
	if data.is_empty():
		return Vector2i.ZERO
	return Vector2i(small_int(data[0], field, 0, world.width - 1), small_int(data[1], field, 0, world.height - 1))


func floats(value: Variant, field: String, size: int, low: float, high: float) -> PackedFloat32Array:
	var data: Array = items(value, field, size, size)
	var result := PackedFloat32Array()
	result.resize(data.size())
	for i in range(data.size()):
		result[i] = number(data[i], field, low, high)
	return result


func bytes(value: Variant, field: String, size: int, high: int) -> PackedByteArray:
	var data: Array = items(value, field, size, size)
	var result := PackedByteArray()
	result.resize(data.size())
	for i in range(data.size()):
		result[i] = small_int(data[i], field, 0, high)
	return result
