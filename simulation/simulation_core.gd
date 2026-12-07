
class_name SimulationCore
extends RefCounted

# Сигнал обновления симуляции
signal tick_completed(tick: int)

# Настройки симуляции
const TICK_INTERVAL: float = 0.1
const MAX_TICKS_PER_UPDATE: int = 20
const TICK_ROUNDING_TOLERANCE: float = 1e-12
const OVERLOAD_NOTICE_DELAY: float = 0.5

# Текущее состояние
var current_tick: int = 0
var simulation_speed: float = 1.0
var is_paused: bool = false

# Накопленное время
var _accumulator: float = 0.0
var _overload_seconds: float = 0.0
var _overload_updates: int = 0


# Обновление симуляции
func update(delta: float) -> void:
	if is_paused:
		return

	_accumulator += delta * simulation_speed

	var processed_ticks: int = 0

	# Десятичные доли секунды могут оказаться чуть ниже границы тика.
	while not is_paused and _accumulator + TICK_ROUNDING_TOLERANCE >= TICK_INTERVAL:
		if processed_ticks >= MAX_TICKS_PER_UPDATE:
			break

		_accumulator = maxf(0.0, _accumulator - TICK_INTERVAL)
		_process_tick()
		processed_ticks += 1

	if not is_paused and _accumulator + TICK_ROUNDING_TOLERANCE >= TICK_INTERVAL:
		_overload_seconds += delta
		_overload_updates += 1
	else:
		_overload_seconds = 0.0
		_overload_updates = 0


# Выполнение одного шага симуляции
func _process_tick() -> void:
	current_tick += 1
	tick_completed.emit(current_tick)


# Установка скорости симуляции
func set_speed(new_speed: float) -> void:
	simulation_speed = clampf(new_speed, 0.1, 50.0)


# Управление паузой
func set_paused(value: bool) -> void:
	is_paused = value
	if is_paused:
		_overload_seconds = 0.0
		_overload_updates = 0


func is_falling_behind() -> bool:
	return _overload_updates >= 2 and _overload_seconds >= OVERLOAD_NOTICE_DELAY


# Получение прошедшего времени симуляции
func get_simulation_time() -> float:
	return current_tick * TICK_INTERVAL
