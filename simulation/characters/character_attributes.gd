
class_name CharacterAttributes
extends RefCounted

enum Attribute {
	STRENGTH,
	AGILITY,
	ENDURANCE,
	INTELLIGENCE,
	PERCEPTION,
	CHARISMA
}

const ATTRIBUTE_COUNT: int = 6

const ATTRIBUTE_NAMES: Array[String] = [
	"Сила",
	"Ловкость",
	"Выносливость",
	"Интеллект",
	"Восприятие",
	"Харизма"
]

const MIN_VALUE: float = 1.0
const MAX_VALUE: float = 100.0
const DEFAULT_VALUE: float = 10.0

var values: PackedFloat32Array = PackedFloat32Array()


# Начальные характеристики
func _init() -> void:
	values.resize(ATTRIBUTE_COUNT)
	values.fill(DEFAULT_VALUE)


# Получение характеристики
func get_value(attribute: int) -> float:

	if attribute < 0 or attribute >= ATTRIBUTE_COUNT:
		return 0.0

	return values[attribute]


# Установка характеристики
func set_value(attribute: int, value: float) -> void:

	if attribute < 0 or attribute >= ATTRIBUTE_COUNT:
		return

	values[attribute] = clampf(
		value,
		MIN_VALUE,
		MAX_VALUE
	)


# Изменение характеристики
func modify(attribute: int, amount: float) -> void:

	if attribute < 0 or attribute >= ATTRIBUTE_COUNT:
		return

	set_value(
		attribute,
		get_value(attribute) + amount
	)
