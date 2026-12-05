class_name SimulationClockTest
extends RefCounted

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0
	var step: float = SimulationCore.TICK_INTERVAL
	var clock := SimulationCore.new()
	var emitted: Array[int] = []
	clock.tick_completed.connect(func(tick: int) -> void: emitted.append(tick))
	clock.update(0.04)
	_check(clock.current_tick == 0 and emitted.is_empty(), "До фиксированного шага тик не исполняется")
	clock.update(0.06)
	_check(clock.current_tick == 1 and emitted == [1], "На границе шага исполняется ровно один тик")
	clock.update(0.25)
	_check(emitted == [1, 2, 3], "При длинном кадре тики идут по порядку")
	clock.update(0.05)
	_check(clock.current_tick == 4 and is_equal_approx(clock.get_simulation_time(), 4 * step),
		"Остаток времени сохраняется до следующего обновления")

	clock = SimulationCore.new()
	clock.update(0.04)
	clock.set_paused(true)
	clock.update(10.0)
	_check(clock.current_tick == 0, "Пауза останавливает тики")
	clock.set_paused(false)
	clock.update(0.06)
	_check(clock.current_tick == 1, "Пауза сохраняет остаток и не копит время")

	clock = SimulationCore.new()
	clock.set_speed(2.0)
	clock.update(0.15)
	_check(clock.current_tick == 3, "Скорость ×2 влияет на число тиков")
	clock.set_speed(0.5)
	clock.update(step)
	_check(clock.current_tick == 3, "Замедление оставляет неполный шаг")
	clock.update(step)
	_check(clock.current_tick == 4, "Замедление накапливает дробные шаги")
	clock.set_speed(100.0)
	_check(clock.simulation_speed == 50.0, "Действующая верхняя граница скорости")
	clock.set_speed(0.0)
	_check(clock.simulation_speed == 0.1, "Действующая нижняя граница скорости")

	clock = SimulationCore.new()
	var limit: int = SimulationCore.MAX_TICKS_PER_UPDATE
	clock.update((limit + 3.5) * step)
	_check(clock.current_tick == limit, "За обновление исполняется не больше лимита тиков")
	clock.update(0.0)
	_check(clock.current_tick == limit + 3, "Целые тики сверх лимита остаются в накопителе")
	clock.update(step * 0.5)
	_check(clock.current_tick == limit + 4, "Дробный остаток после лимита сохраняется")
	return failed == 0


func _check(condition: bool, test_name: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)
