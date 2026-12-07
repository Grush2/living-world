
class_name WorldData
extends RefCounted

# Типы местности
enum Terrain {
	DEEP_WATER,
	SHALLOW_WATER,
	COAST,
	PLAINS,
	HILLS,
	MOUNTAINS,
	HIGH_MOUNTAINS
}

# Типы биомов
enum Biome {
	WATER,
	TUNDRA,
	TAIGA,
	GRASSLAND,
	TEMPERATE_FOREST,
	STEPPE,
	DESERT,
	SAVANNA,
	TROPICAL_FOREST
}

enum WaterType { NONE, FRESH, SALT }

# Размеры мира
var width: int
var height: int
var world_seed: int

# Данные клеток
var elevation: PackedFloat32Array = PackedFloat32Array()
var temperature: PackedFloat32Array = PackedFloat32Array()
var moisture: PackedFloat32Array = PackedFloat32Array()

var terrain: PackedByteArray = PackedByteArray()
var biome: PackedByteArray = PackedByteArray()
var water_types: PackedByteArray = PackedByteArray()


# Инициализация мира
func _init(
	map_width: int,
	map_height: int,
	map_seed: int
) -> void:

	width = map_width
	height = map_height
	world_seed = map_seed

	var cell_count: int = width * height

	elevation.resize(cell_count)
	temperature.resize(cell_count)
	moisture.resize(cell_count)
	terrain.resize(cell_count)
	biome.resize(cell_count)
	water_types.resize(cell_count)


func get_water_type(cell: Vector2i) -> int:
	return water_types[get_index(cell.x, cell.y)] if is_inside(cell.x, cell.y) else WaterType.NONE


func get_water_name(cell: Vector2i) -> String:
	match get_water_type(cell):
		WaterType.FRESH:
			return "Пресная вода"
		WaterType.SALT:
			return "Солёная вода"
	return ""


# Получение индекса клетки
func get_index(x: int, y: int) -> int:
	return y * width + x


# Проверка границ карты
func is_inside(x: int, y: int) -> bool:
	return (
		x >= 0 and x < width
		and y >= 0 and y < height
	)


# Получение высоты клетки
func get_elevation(x: int, y: int) -> float:
	if not is_inside(x, y):
		return 0.0

	return elevation[get_index(x, y)]


# Установка высоты клетки
func set_elevation(
	x: int,
	y: int,
	value: float
) -> void:

	if not is_inside(x, y):
		return

	elevation[get_index(x, y)] = value


# Получение температуры
func get_temperature(x: int, y: int) -> float:
	if not is_inside(x, y):
		return 0.0

	return temperature[get_index(x, y)]


# Получение влажности
func get_moisture(x: int, y: int) -> float:
	if not is_inside(x, y):
		return 0.0

	return moisture[get_index(x, y)]


# Получение типа местности
func get_terrain(x: int, y: int) -> int:
	if not is_inside(x, y):
		return -1

	return terrain[get_index(x, y)]


# Получение биома
func get_biome(x: int, y: int) -> int:
	if not is_inside(x, y):
		return -1

	return biome[get_index(x, y)]


# Проверка наличия воды
func is_water(x: int, y: int) -> bool:
	if not is_inside(x, y):
		return false

	var terrain_type: int = get_terrain(x, y)

	return (
		terrain_type == Terrain.DEEP_WATER
		or terrain_type == Terrain.SHALLOW_WATER
	)
