
class_name SimulationCore
extends RefCounted

# Сигнал обновления симуляции
signal tick_completed(tick: int)

# Настройки симуляции
const TICK_INTERVAL: float = 0.1
const MAX_TICKS_PER_UPDATE: int = 20
const TICK_ROUNDING_TOLERANCE: float = 1e-12

# Текущее состояние
var current_tick: int = 0
var simulation_speed: float = 1.0
var is_paused: bool = false

# Накопленное время
var _accumulator: float = 0.0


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


# Получение прошедшего времени симуляции
func get_simulation_time() -> float:
	return current_tick * TICK_INTERVAL
