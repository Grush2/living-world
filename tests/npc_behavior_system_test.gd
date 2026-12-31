class_name NpcBehaviorSystemTest
extends RefCounted

const WorldClock = preload("res://simulation/world_clock.gd")

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0

	print("")
	print("=== AI-001: ТЕСТЫ ПОВЕДЕНИЯ NPC ===")

	_test_utility_ai()
	_test_behavior_system()
	_test_food_inventory_and_routes()
	_test_reserve_and_competition()
	_test_depletion_during_approach()
	_test_task_cancellation()
	_test_scheduler_and_time()
	_test_meal_in_needs_inspector()
	_test_meal_on_needs_update_tick()
	_test_two_days()
	_test_night_fallback()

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

	var commands := CommandProcessor.new(manager, movement, resources)
	var ai := NpcBehaviorSystem.new(
		world,
		resources,
		registry,
		manager,
		movement,
		commands.action_queue,
		12345
	)

	var satiety: int = CharacterNeeds.Need.SATIETY
	var energy: int = CharacterNeeds.Need.ENERGY

	hero.needs.set_value(satiety, 10.0)
	hero.needs.set_value(energy, 10.0)

	var hero_position: Vector2 = hero.position

	# После первой порции NPC всё ещё хочет есть вне расписания.
	const LOW_SATIETY := 5.0
	hungry_npc.needs.set_value(satiety, LOW_SATIETY)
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

	_advance(ai, commands, 1)

	# Тест 10. AI не управляет героем.
	_check(
		ai.get_current_action(hero.id) == NpcUtilityAI.Action.IDLE
		and not movement.is_moving(hero.id),
		"Исключение главного персонажа из AI"
	)

	# Тест 11. NPC выбирает пищу.
	_check(
		ai.get_current_action(hungry_npc.id) == NpcUtilityAI.Action.FORAGE
		and commands.action_queue.get_gather_text(hungry_npc.id) == "Сбор ягод — 0%",
		"Начало сбора перед приёмом пищи"
	)

	# Тест 12. Усталый NPC начинает отдых.
	_check(
		ai.get_current_action(tired_npc.id) == NpcUtilityAI.Action.REST
		and tired_npc.activity == CharacterData.Activity.SLEEPING,
		"Начало отдыха"
	)

	# Тест 13. До завершения сбора запасы карты и сытость прежние.
	_advance(ai, commands, GatherSystem.CYCLE_TICKS - 1)
	_check(
		resources.get_amount(food_cell.x, food_cell.y, NpcBehaviorSystem.FOOD) == 2.0
		and hungry_npc.inventory.is_empty()
		and _close(hungry_npc.needs.get_value(satiety), LOW_SATIETY),
		"Сбор выдерживает длительность действия"
	)

	# Тест 14. Отдых восстанавливает бодрость.
	_check(
		_close(tired_npc.needs.get_value(energy), 10.0 + 3.0 * NpcBehaviorSystem.REST_RECOVERY_RATE),
		"Восстановление бодрости"
	)

	# Тест 15. Пища из отдельной порции сначала попадает в инвентарь.
	_advance(ai, commands, 1)
	var gathered: bool = hungry_npc.inventory.get_amount(NpcBehaviorSystem.FOOD) == 1.0
	_advance(ai, commands, 20)
	_check(
		gathered and hungry_npc.inventory.is_empty()
		and resources.get_amount(food_cell.x, food_cell.y, NpcBehaviorSystem.FOOD) == 1.0
		and _close(hungry_npc.needs.get_value(satiety), LOW_SATIETY + NpcBehaviorSystem.FOOD_SATIETY),
		"Потребление реального ресурса из инвентаря"
	)

	# Тест 16. Убираем ресурс из уже начатого приёма пищи.
	_check(hungry_npc.get_skill(&"gathering") == 1.0, "NPC получает практику за сбор, еда её не дублирует")
	_advance(ai, commands, GatherSystem.CYCLE_TICKS + 1)
	var eating: bool = hungry_npc.activity == CharacterData.Activity.EATING
	hungry_npc.inventory.remove(NpcBehaviorSystem.FOOD, 1.0)
	var before: float = hungry_npc.needs.get_value(satiety)
	_advance(ai, commands, 20)
	_check(
		eating and _close(hungry_npc.needs.get_value(satiety), before)
		and resources.get_amount(food_cell.x, food_cell.y, NpcBehaviorSystem.FOOD) == 0.0,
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

	_advance(ai, commands, 1)

	_check(
		ai.get_current_action(tired_npc.id) == NpcUtilityAI.Action.IDLE,
		"Удаление действия после смерти"
	)


func _advance(ai: NpcBehaviorSystem, commands: CommandProcessor, ticks: int) -> void:
	for tick in range(ticks):
		ai.update(SimulationCore.TICK_INTERVAL)
		commands.movement_system.update(SimulationCore.TICK_INTERVAL)
		commands.update()


func _test_food_inventory_and_routes() -> void:
	var game := FoodFixture.new()
	var npc: CharacterData = game.npcs[0]
	npc.inventory.add(NpcBehaviorSystem.FOOD, 0.375)
	game.stock(game.home, 2.0)
	game.step()
	_check(npc.activity == CharacterData.Activity.EATING and not game.movement.is_moving(npc.id)
		and game.food(game.home) == 2.0, "NPC использует личный запас до поиска источника")
	game.step(19)
	var before: float = npc.needs.get_value(CharacterNeeds.Need.SATIETY)
	game.step()
	_check(npc.inventory.is_empty() and _close(npc.needs.get_value(CharacterNeeds.Need.SATIETY) - before,
		0.375 * NpcBehaviorSystem.FOOD_SATIETY) and game.food(game.home) == 2.0,
		"Дробная порция списывается из инвентаря и пропорционально восстанавливает сытость")

	game = FoodFixture.new()
	npc = game.npcs[0]
	var blocked := Vector2i(5, 4)
	var reachable := Vector2i(0, 4)
	game.stock(blocked, 4.0)
	game.stock(reachable, 1.0)
	game.step()
	_check(game.movement.get_target(npc.id) == GatherSystem.cell_center(reachable)
		and game.ai.get_activity_text(npc.id) == "Движение к источнику",
		"Ближайшая изолированная клетка не блокирует достижимую альтернативу")
	game.step(GatherSystem.CYCLE_TICKS + 25)
	_check(game.food(reachable) == game.resources.regrowth_totals[NpcBehaviorSystem.FOOD] and game.food(blocked) == 4.0
		and npc.inventory.get_amount(NpcBehaviorSystem.FOOD) == 1.0
		and npc.activity == CharacterData.Activity.EATING, "После маршрута и сбора NPC начинает есть без повторного решения")

	game = FoodFixture.new()
	npc = game.npcs[0]
	for y in range(1, 8):
		game.stock(Vector2i(5, y), 1.0)
	game.stock(reachable, 1.0)
	_check(not game.ai._try_gather_food(npc, 1.0)
		and game.ai._food_search[npc.id].unreachable.size() == NpcBehaviorSystem.MAX_FOOD_ROUTE_ATTEMPTS,
		"Поиск останавливается после ограниченного числа недостижимых кандидатов")
	_check(game.ai._try_gather_food(npc, 1.0)
		and game.movement.get_target(npc.id) == GatherSystem.cell_center(reachable),
		"Следующий поиск пропускает известные недостижимые цели из той же клетки")


func _test_reserve_and_competition() -> void:
	var game := FoodFixture.new()
	var npc: CharacterData = game.npcs[0]
	npc.needs.set_value(CharacterNeeds.Need.SATIETY, 100.0)
	npc.personality.set_value(CharacterPersonality.Trait.CURIOSITY, -100.0)
	npc.inventory.add(NpcBehaviorSystem.FOOD, 1.7)
	game.stock(game.home, 6.31)
	game.step(GatherSystem.CYCLE_TICKS + 1)
	var reserve: float = npc.inventory.get_amount(NpcBehaviorSystem.FOOD)
	_check(reserve <= NpcBehaviorSystem.FOOD_RESERVE_TARGET and _close(reserve, 1.7)
		and npc.inventory.get_contents().size() == 1,
		"NPC не добывает часть порции ради дробного остатка до цели")
	game.step(30)
	_check(_close(npc.inventory.get_amount(NpcBehaviorSystem.FOOD), reserve),
		"Заполненный запас не ведёт к постоянному сбору")

	game = FoodFixture.new(2)
	game.hero.position = GatherSystem.cell_center(game.home)
	game.stock(game.home, 2.25)
	game.runner.enqueue_command(GatherCommand.new(game.player.id, game.hero.id, game.home, NpcBehaviorSystem.FOOD))
	game.step(GatherSystem.CYCLE_TICKS + 1)
	var total: float = game.hero.inventory.get_amount(NpcBehaviorSystem.FOOD)
	for contestant in game.npcs:
		total += contestant.inventory.get_amount(NpcBehaviorSystem.FOOD)
	_check(game.food(game.home) == 0.25 and total == 2.0 and game.hero.inventory.get_amount(NpcBehaviorSystem.FOOD) == 1.0
		and game.npcs[1].inventory.get_amount(NpcBehaviorSystem.FOOD) == 0.0,
		"Герой и два NPC делят остаток через одну очередь без дублирования")

	game = FoodFixture.new(2)
	game.stock(game.home, 1.0)
	game.step(GatherSystem.CYCLE_TICKS + 1)
	_check(game.npcs[1].inventory.is_empty() and game.food(game.home) == 0.0
		and game.ai.get_activity_text(game.npcs[1].id).contains("Источник исчерпан"),
		"NPC получает причину отказа, когда соперник забирает последнюю порцию")


func _test_depletion_during_approach() -> void:
	var game := FoodFixture.new()
	var npc := game.npcs[0]
	var source := game.home + Vector2i.LEFT * 2
	game.stock(source, 1.0)
	game.step()
	_check(game.movement.is_moving(npc.id) and game.queue.get_gather_text(npc.id) == "Движение к источнику",
		"NPC вышел за пищей на удалённую клетку")
	game.resources.extract(source.x, source.y, NpcBehaviorSystem.FOOD, 1.0)
	game.step()
	_check(not game.movement.is_moving(npc.id) and game.queue.get_action_count(npc.id) == 0
		and npc.inventory.is_empty() and game.ai.get_activity_text(npc.id).contains("Источник исчерпан"),
		"Истощение по пути сразу освобождает цель и сохраняет причину")
	npc.needs.set_value(CharacterNeeds.Need.ENERGY, 5.0)
	game.step()
	_check(npc.activity == CharacterData.Activity.SLEEPING,
		"После истощения NPC переключается на отдых без повторной попытки идти к пустому месту")


func _test_task_cancellation() -> void:
	var game := FoodFixture.new()
	var npc: CharacterData = game.npcs[0]
	game.stock(game.home, 1.0)
	game.step(4)
	_check(game.queue.get_action_count(npc.id) == 1 and npc.activity != CharacterData.Activity.EATING
		and not game.movement.is_moving(npc.id), "Сбор не запускает параллельное питание или исследование")
	game.players.assign_character(game.player.id, npc.id)
	game.step(25)
	_check(game.queue.get_action_count(npc.id) == 0 and npc.inventory.is_empty()
		and game.ai.get_current_action(npc.id) == NpcUtilityAI.Action.IDLE and game.food(game.home) == 1.0,
		"Назначение NPC героем отменяет сбор и отключает автономное управление")

	game = FoodFixture.new()
	npc = game.npcs[0]
	npc.inventory.add(NpcBehaviorSystem.FOOD, 1.0)
	game.step(3)
	var before: float = npc.needs.get_value(CharacterNeeds.Need.SATIETY)
	npc.die()
	game.step(25)
	_check(npc.inventory.get_amount(NpcBehaviorSystem.FOOD) == 1.0
		and npc.needs.get_value(CharacterNeeds.Need.SATIETY) == before,
		"Смерть отменяет начатый приём пищи")

	game = FoodFixture.new()
	npc = game.npcs[0]
	game.stock(game.home, 1.0)
	game.step(4)
	npc.die()
	game.step(GatherSystem.CYCLE_TICKS)
	_check(npc.inventory.is_empty() and game.food(game.home) == 1.0 and game.queue.get_action_count(npc.id) == 0,
		"Смерть NPC отменяет незавершённый сбор без списания")


func _test_scheduler_and_time() -> void:
	var game := FoodFixture.new(100)
	for npc in game.npcs:
		npc.needs.set_value(CharacterNeeds.Need.ENERGY, 5.0)
	game.step(ceili(100.0 / NpcBehaviorSystem.DECISIONS_PER_TICK))
	var resting: int = 0
	for npc in game.npcs:
		resting += int(npc.activity == CharacterData.Activity.SLEEPING)
	_check(resting == 100, "Круговой бюджет обслуживает всех 100 готовых NPC за один обход")
	var crowd := FoodFixture.new(1000)
	for npc in crowd.npcs:
		npc.needs.set_value(CharacterNeeds.Need.ENERGY, 5.0)
	crowd.step()
	resting = 0
	for npc in crowd.npcs:
		resting += int(npc.activity == CharacterData.Activity.SLEEPING)
	_check(resting > 0 and resting <= 30, "Нагрузка первого тика ограничена при одновременной усталости тысячи NPC")
	crowd.step(34)
	resting = 0
	for npc in crowd.npcs:
		resting += int(npc.activity == CharacterData.Activity.SLEEPING)
	_check(resting == 1000, "Все 1000 уставших NPC получили решение за 35 тиков")

	var normal := FoodFixture.new(2)
	var fast := FoodFixture.new(2)
	for fixture: FoodFixture in [normal, fast]:
		fixture.stock(fixture.home, 2.25)
		fixture.step(8)
		fixture.runner.set_paused(true)
		fixture.step(60)
	_check(fast.runner.get_current_tick() == 8 and fast.food(fast.home) == 2.25
		and fast.ai.get_activity_text(fast.npcs[0].id) == "Сбор ягод — 18%",
		"Пауза сохраняет прогресс автономного сбора")
	normal.runner.set_paused(false)
	normal.step(50)
	fast.runner.set_paused(false)
	fast.runner.set_speed(5.0)
	fast.step(10)
	_check(normal.snapshot() == fast.snapshot(), "Сбор, еда и потребности воспроизводятся при ускорении")


func _test_meal_in_needs_inspector() -> void:
	const SATIETY: int = CharacterNeeds.Need.SATIETY
	const FOOD: int = NpcBehaviorSystem.FOOD
	for speed: int in [1, 2, 5]:
		var game := FoodFixture.new()
		var npc: CharacterData = game.npcs[0]
		var amount: float = 1.0
		game.stock(game.home, amount)
		var renderer := CharacterRenderer.new()
		var character_inspector := CharacterInspector.new()
		character_inspector._create_interface()
		character_inspector.setup(renderer, game.players, game.player.id)
		character_inspector.set_behavior_system(game.ai)
		character_inspector.show_player_character()
		var inspector := NeedsInspector.new()
		inspector.setup(game.needs_system, game.registry, game.players, game.player.id, null, character_inspector)
		inspector._toggle_panel()
		var npc_index: int = inspector._character_ids.find(npc.id)
		inspector._character_selector.select(npc_index)
		inspector._character_selector.item_selected.emit(npc_index)
		inspector._toggle_panel()
		inspector._toggle_panel()
		var selection_kept: bool = inspector._character_ids[inspector._character_selector.selected] == npc.id
		_check(selection_kept, "F4 повторно открывает выбранного NPC на ×%d" % speed)

		game.runner.set_speed(speed)
		var meal: Array[float] = []
		var last: Array[float] = [npc.inventory.get_amount(FOOD), npc.needs.get_value(SATIETY)]
		game.runner.tick_completed.connect(func(_tick: int) -> void:
			var food: float = npc.inventory.get_amount(FOOD)
			var satiety: float = npc.needs.get_value(SATIETY)
			if food < last[0] and meal.is_empty():
				meal.assign([last[0], food, last[1], satiety])
			last.assign([food, satiety])
		)
		game.step(ceili((GatherSystem.CYCLE_TICKS + 5.0) / speed))
		inspector._process(NeedsInspector.REFRESH_INTERVAL)
		_check(game.food(game.home) == 0.0 and npc.inventory.get_amount(FOOD) == amount
			and inspector._activity_label.text == "Действие: Приём пищи",
			"Сбор зачислен перед приёмом пищи и виден в F4 на ×%d" % speed)
		if speed == 5:
			npc.needs.set_value(SATIETY, 95.0)
		game.step(ceili(20.0 / speed))
		inspector._process(NeedsInspector.REFRESH_INTERVAL)
		_check(meal.size() == 4 and meal[0] == amount and meal[1] == 0.0
			and _close(meal[3], minf(100.0, meal[2] + amount * 35.0)),
			"Реальный тик списывает пищу и восстанавливает сытость на ×%d" % speed)
		var visible_satiety: float = inspector._bars[SATIETY].value
		_check(absf(visible_satiety - npc.needs.get_value(SATIETY)) <= 0.1
			and absf(visible_satiety - game.hero.needs.get_value(SATIETY)) > 1.0,
			"После еды F4 показывает сытость наблюдаемого NPC на ×%d" % speed)
		inspector.free()
		character_inspector.free()
		renderer.free()


func _test_meal_on_needs_update_tick() -> void:
	const SATIETY: int = CharacterNeeds.Need.SATIETY
	var game := FoodFixture.new()
	var npc: CharacterData = game.npcs[0]
	var owner := game.players.create_player()
	game.players.assign_character(owner.id, npc.id)
	game.stock(game.home, 1.0)
	game.step(9)
	game.players.release_character(owner.id)
	game.step(GatherSystem.CYCLE_TICKS + 20)
	var before: float = npc.needs.get_value(SATIETY)
	game.step()
	_check(game.runner.get_current_tick() == GatherSystem.CYCLE_TICKS + 30 and npc.inventory.is_empty()
		and _close(npc.needs.get_value(SATIETY), before - CharacterNeeds.HUNGER_RATE + 35.0),
		"На общем тике расход потребности и восстановление от еды применяются вместе")


func _test_two_days() -> void:
	var game := FoodFixture.new(1, true)
	var actor := game.npcs[0]
	actor.needs.set_value(CharacterNeeds.Need.SATIETY, 80.0)
	actor.needs.set_value(CharacterNeeds.Need.HYDRATION, 100.0)
	actor.inventory.add(NpcBehaviorSystem.FOOD, 8.0)
	var meals: Array[String] = []
	var drinks: int = 0
	var sleep_ticks: int = 0
	var woke: int = 0
	var all_meals_on_time := true
	for tick in range(1, 2 * WorldClock.TICKS_PER_DAY + 1):
		var before := actor.activity
		game.step()
		if actor.activity != before:
			if actor.activity == CharacterData.Activity.EATING:
				meals.append(WorldClock.formatted_time(tick))
				all_meals_on_time = all_meals_on_time and WorldClock.meal_time(tick)
			if actor.activity == CharacterData.Activity.DRINKING:
				drinks += 1
		if WorldClock.phase(tick) == WorldClock.Phase.NIGHT and actor.activity == CharacterData.Activity.SLEEPING:
			sleep_ticks += 1
		if tick % 14400 == 14100 and actor.activity != CharacterData.Activity.SLEEPING:
			woke += 1
	print("TIME-002 48h: meals ", meals, ", drinks ", drinks, ", night sleep ticks ", sleep_ticks)
	_check(meals.size() == 4 and all_meals_on_time and drinks >= 4,
		"Два дня с доступными запасами: два окна еды в сутки, питьё по потребности")
	_check(sleep_ticks >= 9400 and woke == 2 and game.hero.activity == CharacterData.Activity.IDLE,
		"Две ночи вне шалаша, пробуждение и отсутствие навязанного распорядка героя")


func _test_night_fallback() -> void:
	var game := FoodFixture.new()
	game.runner._clock.current_tick = 9000
	var actor := game.npcs[0]
	actor.needs.set_value(CharacterNeeds.Need.HYDRATION, 5.0)
	game.step(15)
	_check(actor.activity == CharacterData.Activity.SLEEPING and actor.inventory.is_empty(),
		"Без жилья, доступной еды и воды NPC может переночевать снаружи")
	actor.inventory.add(NpcBehaviorSystem.FOOD, 1.0)
	game.step(40)
	_check(actor.inventory.is_empty() and actor.needs.get_value(CharacterNeeds.Need.SATIETY) > 40.0,
		"Критический голод прерывает ночной сон при появлении пищи")


class FoodFixture:
	var world := WorldData.new(12, 12, 42)
	var resources := ResourceData.new(12, 12)
	var registry := CharacterRegistry.new()
	var players := PlayerManager.new(registry)
	var player: PlayerData
	var hero: CharacterData
	var npcs: Array[CharacterData] = []
	var home := Vector2i(3, 4)
	var movement: PathMovementSystem
	var queue: ActionQueueSystem
	var ai: NpcBehaviorSystem
	var runner: SimulationRunner
	var needs_system: NeedsSystem

	func _init(count: int = 1, fresh_water: bool = false) -> void:
		world.terrain.fill(WorldData.Terrain.PLAINS)
		for y in range(world.height):
			world.terrain[world.get_index(4, y)] = WorldData.Terrain.DEEP_WATER
		if fresh_water:
			world.water_types[world.get_index(4, 4)] = WorldData.WaterType.FRESH
		hero = registry.create_character()
		hero.position = GatherSystem.cell_center(Vector2i(10, 4))
		player = players.create_player()
		players.assign_character(player.id, hero.id)
		for index in range(count):
			var npc := registry.create_character()
			npc.position = GatherSystem.cell_center(home)
			npcs.append(npc)
		movement = PathMovementSystem.new(world, registry)
		var commands := CommandProcessor.new(players, movement, resources)
		queue = commands.action_queue
		needs_system = NeedsSystem.new(registry, movement, world.world_seed)
		for npc in npcs:
			npc.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
			npc.needs.set_value(CharacterNeeds.Need.SATIETY, 10.0)
		ai = NpcBehaviorSystem.new(world, resources, registry, players, movement, queue, 42)
		runner = SimulationRunner.new(commands, needs_system, ai)

	func step(ticks: int = 1) -> void:
		for tick in range(ticks):
			runner.update(SimulationCore.TICK_INTERVAL)

	func stock(cell: Vector2i, amount: float) -> void:
		resources.set_initial_amount(cell.x, cell.y, NpcBehaviorSystem.FOOD, amount)

	func food(cell: Vector2i) -> float:
		return resources.get_amount(cell.x, cell.y, NpcBehaviorSystem.FOOD)

	func snapshot() -> Array:
		var states: Array[Array] = []
		for npc in npcs:
			states.append([npc.position, npc.activity, npc.inventory.get_contents(),
				npc.needs.get_value(CharacterNeeds.Need.SATIETY), ai.get_activity_text(npc.id)])
		return [runner.get_current_tick(), resources.amounts, states]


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
