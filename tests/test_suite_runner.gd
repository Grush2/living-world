class_name TestSuiteRunner
extends RefCounted


# Автоматические тесты.
static func run(on_suite: Callable = Callable()) -> bool:
	var test_suites: Array[Object] = [
		CharacterDataTest.new(),
		CharacterGeneratorTest.new(),
		PlayerManagerTest.new(),
		MovementSystemTest.new(),
		ActionQueueSystemTest.new(),
		PathfindingSystemTest.new(),
		WorldCameraTest.new(),
		NeedsSystemTest.new(),
		NpcBehaviorSystemTest.new(),
		NpcNeedsRecoveryTest.new(),
		ReproducibilityTest.new(),
		SimulationClockTest.new(),
		SimulationRunnerTest.new(),
		InventoryDataTest.new(),
		preload("res://tests/item_system_test.gd").new(),
		preload("res://tests/craft_test.gd").new(),
		preload("res://tests/tool_test.gd").new(),
		preload("res://tests/survival_test.gd").new(),
		preload("res://tests/construction_test.gd").new(),
		preload("res://tests/hut_rest_test.gd").new(),
		GatherSystemTest.new(),
		SaveGameTest.new(),
		RecoveryActionTest.new(),
		WaterSurvivalTest.new(),
		ResourceRegrowthTest.new(),
		ContextCommandTest.new(),
		preload("res://tests/first_session_guide_test.gd").new(),
		preload("res://tests/personal_policy_test.gd").new(),
		preload("res://tests/npc_settler_test.gd").new(),
		preload("res://tests/terrain_surface_test.gd").new()
	]

	var total_passed: int = 0
	var total_failed: int = 0

	var successful_suites: int = 0
	var failed_suites: int = 0

	var complete_counts: bool = true

	for test_suite in test_suites:
		if on_suite.is_valid():
			await on_suite.call(successful_suites + failed_suites, test_suites.size())
		var result: bool = bool(
			test_suite.call("run")
		)

		var passed_count: int = _read_test_counter(
			test_suite,
			"passed"
		)

		var failed_count: int = _read_test_counter(
			test_suite,
			"failed"
		)

		if passed_count < 0 or failed_count < 0:
			complete_counts = false

			push_error(
				"Не удалось получить счётчики тестов"
			)
		else:
			total_passed += passed_count
			total_failed += failed_count

		if result and passed_count >= 0 and failed_count == 0:
			successful_suites += 1
		else:
			failed_suites += 1

	print("")
	print("========================================")
	print("=== ОБЩИЕ РЕЗУЛЬТАТЫ ТЕСТИРОВАНИЯ ===")
	print("========================================")

	if complete_counts:
		print(
			"Всего тестов: ",
			total_passed + total_failed
		)
	else:
		print("Внимание: итоговый подсчёт неполный")

	print("Пройдено: ", total_passed)
	print("Провалено: ", total_failed)

	print(
		"Успешных групп: ",
		successful_suites,
		" / ",
		test_suites.size()
	)

	print("Групп с ошибками: ", failed_suites)
	print("========================================")
	print("")

	if complete_counts and failed_suites == 0 and total_failed == 0:
		print("Все автоматические тесты пройдены")
		return true

	return false


static func _read_test_counter(
	test_suite: Object,
	counter_name: String
) -> int:
	for property in test_suite.get_property_list():
		var property_name: String = str(property["name"])

		if property_name == counter_name:
			return int(test_suite.get(property_name))

		if property_name == "_" + counter_name:
			return int(test_suite.get(property_name))

	return -1


# Дополнительные тесты восстановления потребностей.
class NpcNeedsRecoveryTest:
	extends RefCounted

	var passed: int = 0
	var failed: int = 0


	func _check(condition: bool, message: String) -> void:
		if condition:
			passed += 1
			print("[OK] ", message)
		else:
			failed += 1
			push_error("[FAIL] " + message)


	func run() -> bool:
		passed = 0
		failed = 0

		print("")
		print("=== AI-001: ВОССТАНОВЛЕНИЕ ПОТРЕБНОСТЕЙ ===")

		var needs := CharacterNeeds.new()

		# Тест 1.
		needs.set_value(
			CharacterNeeds.Need.SATIETY,
			0.0
		)

		needs.satisfy(
			CharacterNeeds.Need.SATIETY,
			35.0
		)

		_check(
			is_equal_approx(
				needs.get_value(CharacterNeeds.Need.SATIETY),
				35.0
			),
			"Еда восстанавливает сытость с нуля"
		)

		# Тест 2.
		needs.set_value(
			CharacterNeeds.Need.ENERGY,
			0.0
		)

		needs.satisfy(
			CharacterNeeds.Need.ENERGY,
			8.0
		)

		_check(
			is_equal_approx(
				needs.get_value(CharacterNeeds.Need.ENERGY),
				8.0
			),
			"Отдых восстанавливает бодрость с нуля"
		)

		# Тест 3.
		needs.set_value(
			CharacterNeeds.Need.SATIETY,
			90.0
		)

		needs.satisfy(
			CharacterNeeds.Need.SATIETY,
			35.0
		)

		_check(
			is_equal_approx(
				needs.get_value(CharacterNeeds.Need.SATIETY),
				100.0
			),
			"Восстановление ограничено 100"
		)

		# Тест 4.
		needs.set_value(
			CharacterNeeds.Need.ENERGY,
			10.0
		)

		needs.advance(1.0, false)

		needs.satisfy(
			CharacterNeeds.Need.ENERGY,
			8.0
		)

		_check(
			needs.get_value(
				CharacterNeeds.Need.ENERGY
			) > 10.0,
			"Отдых перекрывает естественный расход бодрости"
		)

		print("Пройдено: ", passed)
		print("Провалено: ", failed)

		return failed == 0
