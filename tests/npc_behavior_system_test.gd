class_name NpcBehaviorSystemTest
extends RefCounted

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0

	print("")
	print("=== AI-001: ТЕСТЫ ПОВЕДЕНИЯ NPC ===")

	_test_utility_ai()
	_test_behavior_system()

	print("")
	print("Пройдено: ", passed)
	print("Провалено: ", failed)
	print("========================================")
	print("")

	return failed == 0


func _test_utility_ai() -> void:
	var satiety: int = CharacterNeeds.Need.SATIETY
	var energy: int = CharacterNeeds.Need.ENERGY

	var needs := CharacterNeeds.new()

	# Тест 1. Удовлетворённый NPC исследует мир.
	_check(
		NpcUtilityAI.choose_action(
			needs, 0.0, true, true
		) == NpcUtilityAI.Action.EXPLORE,
		"Исследование при удовлетворённых потребностях"
	)

	# Тест 2. Голод побуждает искать пищу.
	needs.set_value(satiety, 10.0)

	_check(
		NpcUtilityAI.choose_action(
			needs, 0.0, true, true
		) == NpcUtilityAI.Action.FORAGE,
		"Поиск пищи при голоде"
	)

	# Тест 3. Усталый персонаж выбирает отдых.
	needs = CharacterNeeds.new()

	needs.set_value(energy, 10.0)

	_check(
		NpcUtilityAI.choose_action(
			needs, 0.0, true, true
		) == NpcUtilityAI.Action.REST,
		"Отдых при усталости"
	)

	# Тест 4. Нельзя выбрать недоступную пищу.
	needs = CharacterNeeds.new()

	needs.set_value(satiety, 10.0)

	_check(
		NpcUtilityAI.choose_action(
			needs, 0.0, true, false
		) == NpcUtilityAI.Action.EXPLORE,
		"Учёт доступности пищи"
	)

	# Тест 5. Нет подходящего действия.
	needs = CharacterNeeds.new()

	_check(
		NpcUtilityAI.choose_action(
			needs, 0.0, false, false
		) == NpcUtilityAI.Action.IDLE,
		"Бездействие при отсутствии возможностей"
	)

	# Тест 6. Конкурирующие потребности.
	needs.set_value(satiety, 0.0)
	needs.set_value(energy, 0.0)

	_check(
		NpcUtilityAI.choose_action(
			needs, 0.0, true, true
		) == NpcUtilityAI.Action.REST,
		"Сравнение конкурирующих потребностей"
	)

	# Тест 7. Черта влияет на оценку.
	needs = CharacterNeeds.new()

	var curious_scores: PackedFloat64Array = NpcUtilityAI.evaluate(
		needs, 100.0, true, false
	)

	var indifferent_scores: PackedFloat64Array = NpcUtilityAI.evaluate(
		needs, -100.0, true, false
	)

	_check(
		curious_scores[NpcUtilityAI.Action.EXPLORE]
		> indifferent_scores[NpcUtilityAI.Action.EXPLORE],
		"Влияние любознательности"
	)

	# Тест 8. Характер не определяет
	# поведение полностью.
	needs.set_value(satiety, 10.0)

	_check(
		NpcUtilityAI.choose_action(
			needs, -100.0, true, true
		) == NpcUtilityAI.Action.FORAGE,
		"Потребности могут преобладать над характером"
	)

	# Тест 9. Не реализованное действие
	# не создаётся искусственно.
	needs = CharacterNeeds.new()

	needs.set_value(
		CharacterNeeds.Need.HYDRATION,
		0.0
	)

	_check(
		NpcUtilityAI.choose_action(
			needs, 0.0, false, false
		) == NpcUtilityAI.Action.IDLE,
		"Отсутствие искусственного питья"
	)


func _test_behavior_system() -> void:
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
		3
	)

	if group.size() < 3:
		_check(false, "Создание тестового населения")
		return

	var hero: CharacterData = group[0]
	var hungry_npc: CharacterData = group[1]
	var tired_npc: CharacterData = group[2]

	var manager := PlayerManager.new(registry)

	var player := manager.create_player(
		"Тестовый игрок"
	)

	if not manager.assign_character(
		player.id,
		hero.id
	):
		_check(false, "Назначение главного персонажа")
		return

	var movement := PathMovementSystem.new(
		world,
		registry
	)

	var ai := NpcBehaviorSystem.new(
		world,
		resources,
		registry,
		manager,
		movement,
		12345
	)

	var satiety: int = CharacterNeeds.Need.SATIETY
	var energy: int = CharacterNeeds.Need.ENERGY

	hero.needs.set_value(satiety, 10.0)
	hero.needs.set_value(energy, 10.0)

	var hero_position: Vector2 = hero.position

	hungry_npc.needs.set_value(satiety, 10.0)
	hungry_npc.needs.set_value(energy, 100.0)

	tired_npc.needs.set_value(satiety, 100.0)
	tired_npc.needs.set_value(energy, 10.0)

	var food_cell := Vector2i(
		floori(
			hungry_npc.position.x
			/ MovementSystem.TILE_SIZE
		),
		floori(
			hungry_npc.position.y
			/ MovementSystem.TILE_SIZE
		)
	)

	# Создаём контролируемый запас пищи
	# на клетке тестового NPC.
	resources.set_initial_amount(
		food_cell.x,
		food_cell.y,
		ResourceData.ResourceType.WILD_FOOD,
		2.0
	)

	ai.update(1.0)

	# Тест 10. AI не управляет героем.
	_check(
		ai.get_current_action(hero.id) == NpcUtilityAI.Action.IDLE
		and not movement.is_moving(hero.id),
		"Исключение главного персонажа из AI"
	)

	# Тест 11. NPC выбирает пищу.
	_check(
		ai.get_current_action(hungry_npc.id) == NpcUtilityAI.Action.FORAGE
		and hungry_npc.activity == CharacterData.Activity.EATING,
		"Начало приёма пищи"
	)

	# Тест 12. Усталый NPC начинает отдых.
	_check(
		ai.get_current_action(tired_npc.id) == NpcUtilityAI.Action.REST
		and tired_npc.activity == CharacterData.Activity.SLEEPING,
		"Начало отдыха"
	)

	ai.update(1.0)

	# Тест 13. Пища не расходуется
	# до завершения действия.
	_check(
		_close(
			resources.get_amount(
				food_cell.x,
				food_cell.y,
				ResourceData.ResourceType.WILD_FOOD
			),
			2.0
		)
		and _close(
			hungry_npc.needs.get_value(satiety),
			10.0
		),
		"Длительность приёма пищи"
	)

	# Тест 14. Отдых восстанавливает бодрость.
	_check(
		_close(
			tired_npc.needs.get_value(energy),
			10.0 + NpcBehaviorSystem.REST_RECOVERY_RATE
		),
		"Восстановление бодрости"
	)

	ai.update(1.0)

	# Тест 15. Пища реально расходуется.
	_check(
		_close(
			resources.get_amount(
				food_cell.x,
				food_cell.y,
				ResourceData.ResourceType.WILD_FOOD
			),
			1.0
		)
		and _close(
			hungry_npc.needs.get_value(satiety),
			10.0 + NpcBehaviorSystem.FOOD_SATIETY
		),
		"Потребление реального ресурса"
	)

	# Тест 16. Если пища исчезла до завершения
	# действия, сытость не восстанавливается.
	resources.extract(
		food_cell.x,
		food_cell.y,
		ResourceData.ResourceType.WILD_FOOD,
		100.0
	)

	var before: float = hungry_npc.needs.get_value(
		satiety
	)

	ai.update(2.0)

	_check(
		_close(
			hungry_npc.needs.get_value(satiety),
			before
		)
		and resources.get_amount(
			food_cell.x,
			food_cell.y,
			ResourceData.ResourceType.WILD_FOOD
		) == 0.0,
		"Защита от получения несуществующей пищи"
	)

	# Тест 17. AI не меняет состояние героя.
	_check(
		hero.position == hero_position
		and hero.needs.get_value(satiety) == 10.0
		and hero.needs.get_value(energy) == 10.0,
		"Сохранение ручного управления"
	)

	# Тест 18. Мёртвые NPC не принимают решения.
	tired_npc.die()

	ai.update(1.0)

	_check(
		ai.get_current_action(tired_npc.id) == NpcUtilityAI.Action.IDLE,
		"Удаление действия после смерти"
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
