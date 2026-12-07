
class_name ResourceData
extends RefCounted

# Стабильные идентификаторы природных ресурсов. Существующие номера сохраняются.
enum ResourceType {
	WOOD = 0,
	STONE = 1,
	CLAY = 2,
	SAND = 3,
	IRON_ORE = 4,
	COPPER_ORE = 5,
	TIN_ORE = 6,
	GOLD_ORE = 7,
	COAL = 8,
	WILD_FOOD = 9,
	FISH = 10
}

const RESOURCE_COUNT: int = 11

# Названия ресурсов
const RESOURCE_NAMES: Array[String] = [
	"Древесина",
	"Камень",
	"Глина",
	"Песок",
	"Железная руда",
	"Медная руда",
	"Оловянная руда",
	"Золото",
	"Уголь",
	"Съедобные растения",
	"Рыба"
]

# Восстанавливаемые ресурсы
const RENEWABLE_RESOURCES: Array[int] = [
	ResourceType.WOOD,
	ResourceType.WILD_FOOD,
	ResourceType.FISH
]

var width: int
var height: int

# Текущее количество ресурсов
var amounts: PackedFloat32Array = PackedFloat32Array()

# Максимальное естественное количество
var capacities: PackedFloat32Array = PackedFloat32Array()

# Плодородие почвы
var fertility: PackedFloat32Array = PackedFloat32Array()


# Инициализация
func _init(
	map_width: int,
	map_height: int
) -> void:

	width = map_width
	height = map_height

	var cell_count: int = width * height

	amounts.resize(cell_count * RESOURCE_COUNT)
	capacities.resize(cell_count * RESOURCE_COUNT)
	fertility.resize(cell_count)


# Проверка координат
func is_inside(x: int, y: int) -> bool:
	return (
		x >= 0 and x < width
		and y >= 0 and y < height
	)


# Получение индекса ресурса
func get_resource_index(
	x: int,
	y: int,
	resource_type: int
) -> int:

	return (
		(y * width + x) * RESOURCE_COUNT
		+ resource_type
	)


# Проверка типа ресурса
static func is_valid_resource(resource_type: int) -> bool:
	return (
		resource_type >= 0
		and resource_type < RESOURCE_COUNT
	)


# Начальное количество ресурса
func set_initial_amount(
	x: int,
	y: int,
	resource_type: int,
	amount: float
) -> void:

	if not is_inside(x, y):
		return

	if not is_valid_resource(resource_type):
		return

	var index: int = get_resource_index(
		x, y, resource_type
	)

	amounts[index] = maxf(amount, 0.0)
	capacities[index] = maxf(amount, 0.0)


# Получение количества ресурса
func get_amount(
	x: int,
	y: int,
	resource_type: int
) -> float:

	if not is_inside(x, y):
		return 0.0

	if not is_valid_resource(resource_type):
		return 0.0

	return amounts[
		get_resource_index(x, y, resource_type)
	]


# Получение максимального количества
func get_capacity(
	x: int,
	y: int,
	resource_type: int
) -> float:

	if not is_inside(x, y):
		return 0.0

	if not is_valid_resource(resource_type):
		return 0.0

	return capacities[
		get_resource_index(x, y, resource_type)
	]


# Добыча ресурса
func extract(
	x: int,
	y: int,
	resource_type: int,
	requested_amount: float
) -> float:

	if not is_inside(x, y):
		return 0.0

	if not is_valid_resource(resource_type):
		return 0.0

	var index: int = get_resource_index(
		x, y, resource_type
	)

	var extracted: float = minf(
		amounts[index],
		maxf(requested_amount, 0.0)
	)

	amounts[index] -= extracted

	return extracted


# Перенос из клетки в инвентарь без промежуточного изменения запаса.
func collect_into(cell: Vector2i, resource_type: int, maximum: float, inventory: InventoryData) -> float:
	if inventory == null or not is_inside(cell.x, cell.y) or not is_valid_resource(resource_type):
		return 0.0
	if not is_finite(maximum) or maximum <= 0.0:
		return 0.0
	var index: int = get_resource_index(cell.x, cell.y, resource_type)
	var before: float = amounts[index]
	if not is_finite(before) or before <= 0.0:
		return 0.0

	# Считаем списание по фактическому Float32, который будет записан в карту.
	var rounded := PackedFloat32Array([maxf(before - maximum, 0.0)])
	var after: float = rounded[0]
	if before - after > maximum:
		# Округление вниз могло списать больше лимита. Берём следующее значение Float32.
		var bits := rounded.to_byte_array()
		bits.encode_u32(0, bits.decode_u32(0) + 1)
		after = bits.decode_float(0)
	var debit: float = before - after
	if debit <= 0.0 or debit > maximum or not inventory.add(resource_type, debit):
		return 0.0
	amounts[index] = after
	return debit


func is_renewable(resource_type: int) -> bool:
	return resource_type in RENEWABLE_RESOURCES


# Восстановление ресурса
func regenerate(
	x: int,
	y: int,
	resource_type: int,
	amount: float
) -> void:

	if not is_inside(x, y):
		return

	if not is_renewable(resource_type):
		return

	var index: int = get_resource_index(
		x, y, resource_type
	)

	amounts[index] = minf(
		amounts[index] + maxf(amount, 0.0),
		capacities[index]
	)


# Установка плодородия
func set_fertility(
	x: int,
	y: int,
	value: float
) -> void:

	if not is_inside(x, y):
		return

	fertility[y * width + x] = clampf(
		value, 0.0, 1.0
	)


# Получение плодородия
func get_fertility(x: int, y: int) -> float:

	if not is_inside(x, y):
		return 0.0

	return fertility[y * width + x]
