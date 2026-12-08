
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

# Доля естественного запаса за игровую секунду. Параметры прототипа.
const REGROWTH_RATES: Array[float] = [
	0.001, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.01, 0.0025
]
const REGROWTH_INTERVAL: int = 10
const MAX_STOCK: float = 3.4028234663852886e38

class Regrowth:
	var stock: float
	var tick: int

	func _init(start_stock: float, start_tick: int) -> void:
		stock = start_stock
		tick = start_tick

var regrowth_tick: int = 0
var regrowth_buckets: Array[Dictionary] = []
var regrowth_totals := PackedFloat64Array()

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
	regrowth_totals.resize(RESOURCE_COUNT)
	for phase in range(REGROWTH_INTERVAL):
		var bucket: Dictionary[int, Regrowth] = {}
		regrowth_buckets.append(bucket)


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

	if not is_valid_resource(resource_type) or not is_finite(amount) or amount < 0.0 or amount > MAX_STOCK:
		return

	var index: int = get_resource_index(
		x, y, resource_type
	)

	if amounts[index] < capacities[index]:
		regrowth_bucket(index).erase(index)
	amounts[index] = amount
	capacities[index] = amount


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

	if not is_valid_resource(resource_type) or not is_finite(requested_amount) or requested_amount <= 0.0:
		return 0.0

	var index: int = get_resource_index(
		x, y, resource_type
	)

	var before: float = amounts[index]
	amounts[index] = _rounded_remainder(before, requested_amount)
	if amounts[index] < before:
		_track_regrowth(index, resource_type)
	return before - amounts[index]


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

	var after: float = _rounded_remainder(before, maximum)
	var debit: float = before - after
	if debit <= 0.0 or debit > maximum or not inventory.add(resource_type, debit):
		return 0.0
	amounts[index] = after
	_track_regrowth(index, resource_type)
	return debit


static func _rounded_remainder(before: float, maximum: float) -> float:
	var rounded := PackedFloat32Array([maxf(before - maximum, 0.0)])
	if before - rounded[0] <= maximum:
		return rounded[0]
	# Округляем вверх, если ближайшее значение списало бы больше лимита.
	var bits: PackedByteArray = rounded.to_byte_array()
	bits.encode_u32(0, bits.decode_u32(0) + 1)
	return bits.decode_float(0)


func is_renewable(resource_type: int) -> bool:
	return is_valid_resource(resource_type) and REGROWTH_RATES[resource_type] > 0.0


func _track_regrowth(index: int, resource_type: int) -> void:
	if is_renewable(resource_type) and amounts[index] < capacities[index]:
		var bucket: Dictionary[int, Regrowth] = regrowth_bucket(index)
		var source: Regrowth = bucket.get(index)
		if source == null:
			bucket[index] = Regrowth.new(amounts[index], regrowth_tick)
		else:
			source.stock = amounts[index]
			source.tick = maxi(source.tick, last_regrowth_tick(index, regrowth_tick))


func regrowth_bucket(index: int) -> Dictionary[int, Regrowth]:
	return regrowth_buckets[index % REGROWTH_INTERVAL]


static func last_regrowth_tick(index: int, tick: int) -> int:
	return tick - posmod(tick - index % REGROWTH_INTERVAL, REGROWTH_INTERVAL)


func rebuild_regrowth(tick: int) -> void:
	regrowth_tick = tick
	for bucket in regrowth_buckets:
		bucket.clear()
	for index in range(amounts.size()):
		if amounts[index] < capacities[index]:
			_track_regrowth(index, index % RESOURCE_COUNT)


func step_regrowth(tick: int) -> int:
	regrowth_tick = tick
	var bucket: Dictionary[int, Regrowth] = regrowth_buckets[tick % REGROWTH_INTERVAL]
	if bucket.is_empty():
		return 0
	var processed: int = bucket.size()
	for index in bucket.keys():
		var source: Regrowth = bucket[index]
		var kind: int = index % RESOURCE_COUNT
		var before: float = amounts[index]
		amounts[index] = stock_at(index, source, tick)
		regrowth_totals[kind] += amounts[index] - before
		if amounts[index] == capacities[index]:
			bucket.erase(index)
	return processed


func stock_at(index: int, source: Regrowth, tick: int) -> float:
	var limit: float = capacities[index]
	var growth: float = (tick - source.tick) * SimulationCore.TICK_INTERVAL
	return minf(limit, source.stock + limit * REGROWTH_RATES[index % RESOURCE_COUNT] * growth)


func debug_set_stock_fraction(cell: Vector2i, kind: int, fraction: float) -> bool:
	if not OS.is_debug_build() or not is_finite(fraction) or fraction < 0.0 or fraction > 1.0:
		return false
	var capacity: float = get_capacity(cell.x, cell.y, kind)
	if capacity <= 0.0:
		return false
	_debug_store_stock(get_resource_index(cell.x, cell.y, kind), kind, capacity * fraction)
	return true


func debug_advance_stock(cell: Vector2i, kind: int, ticks: int) -> bool:
	if not OS.is_debug_build() or not is_renewable(kind) or ticks <= 0 or ticks > 36000:
		return false
	if get_capacity(cell.x, cell.y, kind) <= 0.0:
		return false
	var index: int = get_resource_index(cell.x, cell.y, kind)
	var before: float = amounts[index]
	var source := Regrowth.new(before, regrowth_tick)
	_debug_store_stock(index, kind, stock_at(index, source, regrowth_tick + ticks))
	regrowth_totals[kind] += amounts[index] - before
	return amounts[index] > before


func _debug_store_stock(index: int, kind: int, stock: float) -> void:
	amounts[index] = stock
	# Rebase just this source at the real tick. Future scheduled ticks must not replay virtual time.
	var bucket: Dictionary[int, Regrowth] = regrowth_bucket(index)
	bucket.erase(index)
	_track_regrowth(index, kind)


# Восстановление ресурса
func regenerate(
	x: int,
	y: int,
	resource_type: int,
	amount: float
) -> void:

	if not is_inside(x, y):
		return

	if not is_renewable(resource_type) or not is_finite(amount) or amount <= 0.0:
		return

	var index: int = get_resource_index(
		x, y, resource_type
	)

	amounts[index] = minf(amounts[index] + amount, capacities[index])
	if amounts[index] == capacities[index]:
		regrowth_bucket(index).erase(index)
	else:
		_track_regrowth(index, resource_type)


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
