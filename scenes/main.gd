
extends Node2D

# Создание ядра симуляции
var simulation: SimulationCore = SimulationCore.new()


# Запуск игры
func _ready() -> void:
	simulation.tick_completed.connect(_on_tick_completed)
	print("Living World: запуск симуляции")


# Обновление игры
func _process(delta: float) -> void:
	simulation.update(delta)


# Проверка работы симуляции
func _on_tick_completed(tick: int) -> void:
	if tick % 10 == 0:
		print(
			"Тик: ", tick,
			" | Время симуляции: ",
			simulation.get_simulation_time(),
			" сек."
		)
