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

enum Urgency {
	NORMAL,
	HIGH,
	CRITICAL
}

const NEED_COUNT: int = 8
const NO_NEED: int = -1

const NEED_NAMES: Array[String] = [
	"Сытость",
	"Жажда",
	"Бодрость",
	"Безопасность",
	"Социализация",
	"Комфорт",
	"Гигиена",
	"Развлечения"
]

const MIN_VALUE: float = 0.0
const MAX_VALUE: float = 100.0

const HIGH_THRESHOLD: float = 60.0
const CRITICAL_THRESHOLD: float = 85.0

const WorldClock = preload("res://simulation/world_clock.gd")
const DAY_SECONDS: float = WorldClock.TICKS_PER_DAY * SimulationCore.TICK_INTERVAL
# За сутки расходуются две полные порции еды. Пить нужно чаще.
const HUNGER_RATE: float = 70.0 / DAY_SECONDS
const THIRST_RATE: float = 120.0 / DAY_SECONDS

const FATIGUE_IDLE_RATE: float = 0.07
const FATIGUE_MOVING_RATE: float = 0.085

var values: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	values.resize(NEED_COUNT)
	values.fill(MAX_VALUE)


func get_value(need: int) -> float:
	if not _is_valid_need(need):
		return 0.0

	return values[need]


func set_value(need: int, value: float) -> void:
	if not _is_valid_need(need):
		return

	if not is_finite(value):
		return

	values[need] = clampf(
		value,
		MIN_VALUE,
		MAX_VALUE
	)


func modify(need: int, amount: float) -> void:
	if not _is_valid_need(need):
		return

	if not is_finite(amount):
		return

	set_value(
		need,
		get_value(need) + amount
	)


func get_deficit(need: int) -> float:
	if not _is_valid_need(need):
		return 0.0

	return MAX_VALUE - get_value(need)


func is_critical(need: int) -> bool:
	if not _is_valid_need(need):
		return false

	return get_value(need) <= 15.0


# Восстановление потребности.
func satisfy(need: int, amount: float) -> bool:
	if not _is_valid_need(need):
		return false

	if not is_finite(amount) or amount <= 0.0:
		return false

	modify(need, amount)

	return true


# Естественное расходование потребностей.
func advance(delta_seconds: float, is_moving: bool) -> void:
	if not is_finite(delta_seconds):
		return

	if delta_seconds <= 0.0:
		return

	modify(
		Need.SATIETY,
		-HUNGER_RATE * delta_seconds
	)

	modify(
		Need.HYDRATION,
		-THIRST_RATE * delta_seconds
	)

	var fatigue_rate: float = FATIGUE_IDLE_RATE

	if is_moving:
		fatigue_rate = FATIGUE_MOVING_RATE

	modify(
		Need.ENERGY,
		-fatigue_rate * delta_seconds
	)


func get_urgency(need: int) -> int:
	var deficit: float = get_deficit(need)

	if deficit >= CRITICAL_THRESHOLD:
		return Urgency.CRITICAL

	if deficit >= HIGH_THRESHOLD:
		return Urgency.HIGH

	return Urgency.NORMAL


func get_most_urgent_need() -> int:
	var result: int = NO_NEED
	var highest_deficit: float = -1.0

	for need in range(NEED_COUNT):
		var deficit: float = get_deficit(need)

		if deficit < HIGH_THRESHOLD:
			continue

		if deficit > highest_deficit:
			highest_deficit = deficit
			result = need

	return result


func _is_valid_need(need: int) -> bool:
	return need >= 0 and need < NEED_COUNT
