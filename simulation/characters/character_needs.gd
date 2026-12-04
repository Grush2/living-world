
class_name CharacterNeeds
extends RefCounted

enum Need {
	SATIETY,
	HYDRATION,
	ENERGY,
	SAFETY,
	SOCIAL,
	COMFORT,
	HYGIENE,
	ENTERTAINMENT
}

const NEED_COUNT: int = 8

const NEED_NAMES: Array[String] = [
	"Сытость",
	"Утоление жажды",
	"Бодрость",
	"Безопасность",
	"Социализация",
	"Комфорт",
	"Гигиена",
	"Развлечения"
]

const MIN_VALUE: float = 0.0
const MAX_VALUE: float = 100.0

var values: PackedFloat32Array = PackedFloat32Array()


# Начальные потребности
func _init() -> void:

	values.resize(NEED_COUNT)
	values.fill(MAX_VALUE)


# Получение потребности
func get_value(need: int) -> float:

	if need < 0 or need >= NEED_COUNT:
		return 0.0

	return values[need]


# Установка значения
func set_value(need: int, value: float) -> void:

	if need < 0 or need >= NEED_COUNT:
		return

	values[need] = clampf(
		value,
		MIN_VALUE,
		MAX_VALUE
	)


# Изменение потребности
func modify(need: int, amount: float) -> void:

	if need < 0 or need >= NEED_COUNT:
		return

	set_value(
		need,
		get_value(need) + amount
	)


# Степень неудовлетворённости потребности
func get_deficit(need: int) -> float:

	if need < 0 or need >= NEED_COUNT:
		return 0.0

	return MAX_VALUE - get_value(need)


# Проверка критического состояния
func is_critical(need: int) -> bool:

	if need < 0 or need >= NEED_COUNT:
		return false

	return get_value(need) <= 15.0
