class_name NeedsSystemTest
extends RefCounted

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0

	print("")
	print("=== NEEDS-001: ТЕСТЫ ПОТРЕБНОСТЕЙ ===")

	_test_character_needs()
	_test_needs_system()

	print("")
	print("Пройдено: ", passed)
	print("Провалено: ", failed)
	print("========================================")
	print("")

	return failed == 0


func _test_character_needs() -> void:
	var satiety: int = CharacterNeeds.Need.SATIETY
	var hydration: int = CharacterNeeds.Need.HYDRATION
	var energy: int = CharacterNeeds.Need.ENERGY

	var needs := CharacterNeeds.new()

	# Тест 1. Сохранение восьми потребностей.
	var all_full: bool = true

	for need in range(CharacterNeeds.NEED_COUNT):
		if needs.get_value(need) != 100.0:
			all_full = false

	_check(
		CharacterNeeds.NEED_COUNT == 8
		and CharacterNeeds.NEED_NAMES.size() == 8
		and needs.values.size() == 8
		and all_full,
		"Совместимость с исходной моделью"
	)

	# Тест 2. Ограничение диапазона.
	needs.set_value(satiety, -10.0)
	needs.set_value(hydration, 150.0)
	needs.set_value(energy, 50.0)

	_check(
		needs.get_value(satiety) == 0.0
		and needs.get_value(hydration) == 100.0
		and needs.get_value(energy) == 50.0,
		"Ограничение диапазона потребностей"
	)

	# Тест 3. Некорректные данные.
	needs.set_value(-1, 50.0)
	needs.set_value(satiety, NAN)

	_check(
		needs.get_value(satiety) == 0.0
		and needs.get_value(-1) == 0.0,
		"Защита от некорректных данных"
	)

	needs = CharacterNeeds.new()
	needs.advance(10.0, false)

	# Тест 4. Рост голода.
	_check(
		_close(
			needs.get_deficit(satiety),
			CharacterNeeds.HUNGER_RATE * 10.0
		),
		"Рост голода"
	)

	# Тест 5. Рост жажды.
	_check(
		_close(
			needs.get_deficit(hydration),
			CharacterNeeds.THIRST_RATE * 10.0
		),
		"Рост жажды"
	)

	# Тест 6. Усталость в покое.
	_check(
		_close(
			needs.get_deficit(energy),
			CharacterNeeds.FATIGUE_IDLE_RATE * 10.0
		),
		"Усталость в покое"
	)

	# Тест 7. Усталость при движении.
	var moving_needs := CharacterNeeds.new()

	moving_needs.advance(10.0, true)

	_check(
		_close(
			moving_needs.get_deficit(energy),
			CharacterNeeds.FATIGUE_MOVING_RATE * 10.0
		)
		and moving_needs.get_value(energy) < needs.get_value(energy),
		"Повышенная усталость при движении"
	)

	# Тест 8. Минимальные значения.
	needs.advance(10000.0, true)

	_check(
		needs.get_value(satiety) == 0.0
		and needs.get_value(hydration) == 0.0
		and needs.get_value(energy) == 0.0,
		"Ограничение минимальных значений"
	)

	# Тест 9. Остальные потребности не меняются.
	var other_needs_unchanged: bool = true

	for need in range(
		CharacterNeeds.Need.SAFETY,
		CharacterNeeds.NEED_COUNT
	):
		if needs.get_value(need) != 100.0:
			other_needs_unchanged = false

	_check(
		other_needs_unchanged,
		"Сохранение остальных потребностей"
	)

	# Тест 10. Некорректное время.
	needs = CharacterNeeds.new()

	needs.set_value(satiety, 20.0)
	needs.set_value(hydration, 30.0)
	needs.set_value(energy, 40.0)

	needs.advance(-10.0, true)
	needs.advance(0.0, true)
	needs.advance(NAN, true)

	_check(
		needs.get_value(satiety) == 20.0
		and needs.get_value(hydration) == 30.0
		and needs.get_value(energy) == 40.0,
		"Защита от некорректного времени"
	)

	# Тест 11. Удовлетворение потребности.
	_check(
		needs.satisfy(satiety, 15.0)
		and needs.get_value(satiety) == 35.0,
		"Удовлетворение потребности"
	)

	# Тест 12. Максимальные значения.
	_check(
		needs.satisfy(satiety, 100.0)
		and needs.get_value(satiety) == 100.0,
		"Ограничение при удовлетворении"
	)

	# Тест 13. Некорректное удовлетворение.
	_check(
		not needs.satisfy(hydration, -10.0)
		and not needs.satisfy(hydration, 0.0)
		and not needs.satisfy(hydration, NAN)
		and needs.get_value(hydration) == 30.0,
		"Защита от некорректного удовлетворения"
	)

	# Тест 14. Срочность.
	needs = CharacterNeeds.new()

	needs.set_value(satiety, 41.0)
	needs.set_value(hydration, 40.0)
	needs.set_value(energy, 15.0)

	_check(
		needs.get_urgency(satiety) == CharacterNeeds.Urgency.NORMAL
		and needs.get_urgency(hydration) == CharacterNeeds.Urgency.HIGH
		and needs.get_urgency(energy) == CharacterNeeds.Urgency.CRITICAL
		and needs.is_critical(energy),
		"Определение срочности"
	)

	# Тест 15. Нет срочных потребностей.
	needs = CharacterNeeds.new()

	_check(
		needs.get_most_urgent_need() == CharacterNeeds.NO_NEED,
		"Отсутствие срочной потребности"
	)

	# Тест 16. Приоритет и равные значения.
	needs.set_value(satiety, 30.0)
	needs.set_value(hydration, 5.0)
	needs.set_value(energy, 20.0)

	var correct_priority: bool = (
		needs.get_most_urgent_need() == hydration
	)

	needs.set_value(satiety, 10.0)
	needs.set_value(hydration, 10.0)
	needs.set_value(energy, 10.0)

	_check(
		correct_priority
		and needs.get_most_urgent_need() == satiety,
		"Выбор приоритетной потребности"
	)


func _test_needs_system() -> void:
	var world := WorldGenerator.new().generate(
		128,
		128,
		12345
	)

	var resources := ResourceGenerator.new().generate(
		world
	)

	var registry := CharacterRegistry.new()

	var generator := CharacterGenerator.new(
		54321
	)

	var group := generator.generate_starting_group(
		registry,
		world,
		resources,
		8
	)

	if group.size() < 2:
		_check(false, "Создание тестового населения")
		return

	var character: CharacterData = group[0]
	var other: CharacterData = group[1]

	var movement := MovementSystem.new(
		world,
		registry
	)

	var system := NeedsSystem.new(
		registry,
		movement,
		12345
	)

	var needs: CharacterNeeds = system.get_needs(
		character.id
	)

	var other_needs: CharacterNeeds = system.get_needs(
		other.id
	)

	if needs == null or other_needs == null:
		_check(false, "Регистрация потребностей")
		return

	var satiety: int = CharacterNeeds.Need.SATIETY

	# Тест 17. Единственный источник данных.
	_check(
		system.get_state_count() == group.size()
		and system.get_needs(-999) == null
		and needs == character.needs
		and other_needs == other.needs,
		"Использование исходных потребностей персонажей"
	)

	# Тест 18. Независимость персонажей.
	var other_satiety: float = other_needs.get_value(
		satiety
	)

	needs.set_value(
		satiety,
		70.0
	)

	_check(
		_close(
			other_needs.get_value(satiety),
			other_satiety
		)
		and character.needs.get_value(satiety) == 70.0,
		"Независимость потребностей персонажей"
	)

	# Тест 19. Обновление по интервалу.
	system.update(0.5)

	var unchanged: bool = _close(
		needs.get_value(satiety),
		70.0
	)

	system.update(0.5)

	_check(
		unchanged
		and _close(
			needs.get_value(satiety),
			70.0 - CharacterNeeds.HUNGER_RATE
		),
		"Интервальное обновление"
	)

	# Тест 20. Учёт нескольких интервалов.
	var before: float = needs.get_value(satiety)

	system.update(3.25)
	system.update(0.75)

	_check(
		_close(
			needs.get_value(satiety),
			before - CharacterNeeds.HUNGER_RATE * 4.0
		),
		"Учёт прошедшего времени"
	)

	# Тест 21. Прекращение обновления после смерти.
	var dead_satiety: float = needs.get_value(satiety)

	other_needs.set_value(satiety, 70.0)

	character.die()

	system.update(1.0)

	_check(
		_close(
			needs.get_value(satiety),
			dead_satiety
		)
		and other_needs.get_value(satiety) < 70.0,
		"Прекращение обновления после смерти"
	)


func _close(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func _check(
	condition: bool,
	test_name: String
) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)
