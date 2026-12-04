
class_name CharacterPersonality
extends RefCounted

enum Trait {
	COURAGE,
	DILIGENCE,
	GENEROSITY,
	PEACEFULNESS,
	HONESTY,
	CURIOSITY,
	SELF_CONTROL,
	ALTRUISM,
	SOCIABILITY,
	AMBITION,
	TRUST,
	TOLERANCE
}

const TRAIT_COUNT: int = 12

const NEGATIVE_NAMES: Array[String] = [
	"Трусость",
	"Лень",
	"Жадность",
	"Агрессивность",
	"Лживость",
	"Безразличие",
	"Импульсивность",
	"Эгоизм",
	"Замкнутость",
	"Покорность",
	"Недоверчивость",
	"Нетерпимость"
]

const POSITIVE_NAMES: Array[String] = [
	"Храбрость",
	"Трудолюбие",
	"Щедрость",
	"Миролюбие",
	"Честность",
	"Любознательность",
	"Самоконтроль",
	"Альтруизм",
	"Общительность",
	"Амбициозность",
	"Доверчивость",
	"Толерантность"
]

const MIN_VALUE: float = -100.0
const MAX_VALUE: float = 100.0

var values: PackedFloat32Array = PackedFloat32Array()


# Нейтральная личность
func _init() -> void:

	values.resize(TRAIT_COUNT)
	values.fill(0.0)


# Получение черты характера
func get_value(trait_id: int) -> float:

	if trait_id < 0 or trait_id >= TRAIT_COUNT:
		return 0.0

	return values[trait_id]


# Установка черты характера
func set_value(trait_id: int, value: float) -> void:

	if trait_id < 0 or trait_id >= TRAIT_COUNT:
		return

	values[trait_id] = clampf(
		value,
		MIN_VALUE,
		MAX_VALUE
	)


# Изменение характера
func modify(trait_id: int, amount: float) -> void:

	if trait_id < 0 or trait_id >= TRAIT_COUNT:
		return

	set_value(
		trait_id,
		get_value(trait_id) + amount
	)


# Нормализованное значение для ИИ
func get_normalized(trait_id: int) -> float:

	return get_value(trait_id) / 100.0


# Название выраженной черты
func get_trait_name(trait_id: int) -> String:

	if trait_id < 0 or trait_id >= TRAIT_COUNT:
		return ""

	var value: float = get_value(trait_id)

	if value >= 30.0:
		return POSITIVE_NAMES[trait_id]

	if value <= -30.0:
		return NEGATIVE_NAMES[trait_id]

	return "Нейтрально"
