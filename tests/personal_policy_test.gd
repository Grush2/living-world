extends RefCounted

const Policy = preload("res://simulation/commands/personal_policy_command.gd")
const Build = preload("res://simulation/commands/build_command.gd")
const ENERGY := CharacterNeeds.Need.ENERGY
const FOOD := ResourceData.ResourceType.WILD_FOOD
const WOOD := ResourceData.ResourceType.WOOD
const REST := CharacterAction.ActionType.REST
const EAT := CharacterAction.ActionType.EAT
const DRINK := CharacterAction.ActionType.DRINK
const SOURCE := Vector2i(12, 2)

var passed: int = 0
var failed: int = 0


func run() -> bool:
	_test_food_and_water()
	_test_interrupted_gather()
	_test_build_and_manual_priority()
	_test_custom_settings()
	_test_stock_targets()
	_test_regrowth_policy()
	_test_automatic_construction()
	_test_repeat_limit()
	_test_work_order()
	return failed == 0


func _test_regrowth_policy() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var orders := game.commands.action_queue
	game.resources.set_initial_amount(1, 1, FOOD, 1.0)
	game.resources.extract(1, 1, FOOD, 0.96)
	_check(not orders.start_policy_gather(hero, 2, FOOD),
		"Первые ростки не блокируют следующую работу автосбора")
	game.resources.set_initial_amount(3, 1, FOOD, 1.0)
	_check(orders.start_policy_gather(hero, 2, FOOD)
		and orders._pending[hero.id].gather_action.source_cell == Vector2i(3, 1),
		"Для запаса герой предпочитает доступную порцию ближайшим росткам")


func _test_stock_targets() -> void:
	var game := SaveGameTest.new()._fixture()
	var player := game.local_player
	var hero := game.players.get_controlled_character(player.id)
	const STONE := ResourceData.ResourceType.STONE
	game.resources.set_initial_amount(1, 1, WOOD, 6.0)
	game.resources.set_initial_amount(1, 1, STONE, 6.0)
	hero.inventory.add(WOOD, 0.25)
	var codec := SimulationSnapshot.new()
	var previous := codec.capture(game)
	previous["schema_version"] = 17
	for record: Dictionary in previous["players"]:
		record.erase("wood_stock_target")
		record.erase("stone_stock_target")
	var legacy := codec.restore(previous)
	_check(legacy != null and legacy.local_player.stock_targets[WOOD] == 0 and legacy.local_player.stock_targets[STONE] == 0,
		"Схема 17 не запускает сбор новых ресурсов")
	_check(not game.commands.execute(Policy.new(player.id, hero.id, Policy.WOOD_STOCK, false, 51)),
		"Нельзя задать запас веток за пределами шкалы")
	game.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.PLANT_STOCK, false, 2))
	game.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.WOOD_STOCK, false, 3))
	game.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.STONE_STOCK, false, 2))
	var copy := SaveGameTest.new()._roundtrip(game)
	_check(copy != null and copy.runner._pending.size() == 3, "Ожидающие команды трёх запасов загружаются")
	if copy == null:
		return
	_step(copy, 5)
	var saved := SaveGameTest.new()._roundtrip(copy)
	_check(saved != null and saved.commands.action_queue.get_action_count(hero.id) > 0,
		"Сбор веток загружается при отсутствии доступных растений")
	if saved == null:
		return
	saved.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.STONE_STOCK, false, 1))
	_step(saved, 180)
	var bag := saved.registry.get_character(hero.id).inventory
	_check(bag.get_amount(WOOD) == 3.0 and bag.get_amount(STONE) == 1.0,
		"Ветки и камни достигают независимых целей с учётом дробного остатка")
	bag.remove(STONE, 1.0)
	_step(saved, 50)
	_check(bag.get_amount(STONE) == 1.0, "После расхода камней запас пополняется")
	bag.remove(WOOD, 1.0)
	_step(saved, 12)
	saved.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.WOOD_STOCK, false, 0))
	_step(saved, 50)
	_check(bag.get_amount(WOOD) == 2.0 and saved.local_player.stock_targets[STONE] == 1,
		"Отключение веток оставляет настройку камней")


func _test_automatic_construction() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var id := game.local_player.id
	var here := hero.get_cell(MovementSystem.TILE_SIZE)
	var queue := game.commands.action_queue
	const BUNDLES := InventoryData.PREPARED_BRANCHES
	_check(game.commands.execute(Build.new(id, hero.id, Build.Action.PLACE, here)), "Площадка для автодостройки")
	var site := queue.construction.sites[here]
	hero.inventory.add(BUNDLES, 2.0)
	_enable(game, hero, Policy.BUILD)
	_step(game, 25)
	_check(site.bundles == 0 and site.labor == 0, "Автостройка ждёт достаточного запаса")
	hero.inventory.add(BUNDLES, 1.0)
	_step(game, 22)
	var pending: ActionQueueSystem.PendingQueue = queue._pending.get(hero.id)
	_check(site.bundles == 3 and site.labor > 0 and pending != null and pending.policy_build, "Автостройка доставляет связки и начинает работу")
	var saved := SaveGameTest.new()._roundtrip(game)
	_check(saved != null and saved.local_player.personal_policy == Policy.BUILD_BIT, "Переключатель и активная автостройка загружаются")
	if saved == null:
		return
	var restored := saved.commands.action_queue.construction.sites[here]
	var progress := restored.labor
	saved.runner.enqueue_command(Policy.new(id, hero.id, Policy.BUILD, false))
	_step(saved, 25)
	_check(restored.labor == progress and restored.bundles == 3, "Выключение оставляет материалы и прогресс на площадке")
	_enable(saved, saved.registry.get_character(hero.id), Policy.BUILD)
	_step(saved, 80)
	_check(restored.is_complete(), "Повторное включение завершает уже обеспеченную площадку")
	var player := saved.local_player
	player.personal_policy = 0
	var codec := SimulationSnapshot.new()
	var old := codec.capture(saved)
	old["schema_version"] = 18
	var legacy := codec.restore(old)
	_check(legacy != null and legacy.local_player.personal_policy == 0, "Схема 18 открывается без автостройки")


func _test_repeat_limit() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	game.resources.set_initial_amount(1, 1, WOOD, 50.0)
	game.runner.enqueue_command(GatherCommand.new(game.local_player.id, hero.id, Vector2i(1, 1), WOOD, false, true))
	_step(game, 25)
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, Policy.WOOD_STOCK, false, 5))
	_step(game, 180)
	_check(hero.inventory.get_amount(WOOD) == 5.0 and game.commands.action_queue.get_action_count(hero.id) == 0,
		"Лимит 5 останавливает уже запущенный через меню длительный сбор веток")


func _test_work_order() -> void:
	var game := SaveGameTest.new()._fixture()
	var player := game.local_player
	var hero := game.players.get_controlled_character(player.id)
	var here := hero.get_cell(MovementSystem.TILE_SIZE)
	game.resources.set_initial_amount(here.x, here.y, WOOD, 20.0)
	hero.inventory.add(InventoryData.PREPARED_BRANCHES, 3.0)
	game.commands.execute(Build.new(player.id, hero.id, Build.Action.PLACE, here))
	game.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.BUILD, true))
	game.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.WOOD_STOCK, false, 5))
	var first: Array[int] = [Policy.WOOD_STOCK, Policy.BUILD, Policy.STONE_STOCK, Policy.PLANT_STOCK]
	game.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.PRIORITIES, false, -1, first))
	var restored := SaveGameTest.new()._roundtrip(game)
	_check(restored != null, "Ожидающий порядок работ загружается")
	if restored == null:
		return
	_step(restored, 5)
	var queue := restored.commands.action_queue
	_check(queue._pending[hero.id].gather_action != null and restored.local_player.work_order == first,
		"Сбор выше стройки запускается первым")
	var saved := SaveGameTest.new()._roundtrip(restored)
	_check(saved != null and saved.local_player.work_order == first, "Выбранный порядок работ переживает загрузку")
	restored.runner.enqueue_command(Policy.new(player.id, hero.id, Policy.PRIORITIES, false, -1, Policy.TASKS))
	_step(restored, 5)
	_check(queue.construction.sites[here].labor > 0, "Перенос стройки выше сбора переключает работу")
	_step(restored, 300)
	_check(queue.construction.sites[here].is_complete() and restored.registry.get_character(hero.id).inventory.get_amount(WOOD) == 5.0,
		"После стройки герой восполняет ветки до пяти")
	var wrong: Array[int] = [Policy.BUILD, Policy.BUILD, Policy.STONE_STOCK, Policy.PLANT_STOCK]
	_check(not restored.commands.execute(Policy.new(player.id, hero.id, Policy.PRIORITIES, false, -1, wrong)),
		"Нельзя повторить занятие в списке приоритетов")


func _test_food_and_water() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var codec := SimulationSnapshot.new()
	var previous := codec.capture(game)
	previous["schema_version"] = 14
	for player: Dictionary in previous["players"]:
		player.erase("personal_policy")
		player.erase("policy_retry_tick")
	var legacy := codec.restore(previous)
	_check(legacy != null and legacy.local_player.personal_policy == 0, "Схема 14 загружается с выключенной автоматизацией")
	hero.needs.set_value(CharacterNeeds.Need.SATIETY, 45.0)
	_step(game, 25)
	_check(hero.inventory.get_amount(FOOD) == 0.125, "Старые и новые игры начинают с выключенной автоматизацией")
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id + 1, EAT, true))
	_step(game, 1)
	_check(game.local_player.personal_policy == 0, "Чужой персонаж не может получить настройку игрока")
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, EAT, true))
	var fixture := SaveGameTest.new()._roundtrip(game)
	_check(fixture != null and fixture.runner._pending.size() == 1, "Ожидающий переключатель восстанавливается")
	_step(game, 25)
	_check(hero.inventory.get_amount(FOOD) == 0.0 and game.commands.action_queue.get_recovery_action(hero.id) == null,
		"Автоеда использует реальный запас и останавливается без еды")

	game = WaterSurvivalTest.new()._fixture()
	hero = game.players.get_controlled_character(game.local_player.id)
	hero.needs.set_value(CharacterNeeds.Need.HYDRATION, 45.0)
	_enable(game, hero, DRINK)
	var recovery := game.commands.action_queue.get_recovery_action(hero.id)
	_check(recovery != null and recovery.action_type == DRINK
		and game.world.get_water_type(recovery.source_cell) == WorldData.WaterType.FRESH, "Автопитьё выбирает пресную воду")
	_step(game, 100)
	_check(hero.needs.get_value(CharacterNeeds.Need.HYDRATION) > 85.0, "Автопитьё восстанавливает воду у берега")


func _test_interrupted_gather() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	hero.needs.set_value(ENERGY, 40.0)
	game.commands.execute(GatherCommand.new(game.local_player.id, hero.id, SOURCE, WOOD))
	_enable(game, hero, REST)
	var queue := game.commands.action_queue
	_check(queue._pending[hero.id].policy_recovery and hero.inventory.get_amount(WOOD) == 0.0,
		"Сбор отложен на время отдыха без списания запаса")
	var saved := SaveGameTest.new()._roundtrip(game)
	_check(saved != null and saved.local_player.personal_policy == (1 << REST), "Сохранение хранит настройки и прерванную работу")
	if saved == null:
		return
	var saved_hero := saved.registry.get_character(hero.id)
	_step(saved, 240)
	_check(saved_hero.inventory.get_amount(WOOD) == 1.0, "После загрузки отдых завершается и сбор возобновляется один раз")

	game.resources.extract(SOURCE.x, SOURCE.y, WOOD, game.resources.get_amount(SOURCE.x, SOURCE.y, WOOD))
	game.resources.set_initial_amount(SOURCE.x, SOURCE.y, WOOD, 0.0)
	var errors: Array[String] = []
	queue.action_failed.connect(func(id: int, reason: String) -> void:
		if id == hero.id:
			errors.append(reason)
	)
	_step(game, 90)
	_check(hero.inventory.get_amount(WOOD) == 0.0 and errors.has("Источник исчерпан")
		and queue.get_action_count(hero.id) == 0, "Исчезнувший источник объяснён, сбор не возобновляется")


func _test_build_and_manual_priority() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var cell := hero.get_cell(MovementSystem.TILE_SIZE)
	var queue := game.commands.action_queue
	game.commands.execute(Build.new(game.local_player.id, hero.id, Build.Action.PLACE, cell))
	hero.inventory.add(InventoryData.PREPARED_BRANCHES, 3.0)
	game.commands.execute(Build.new(game.local_player.id, hero.id, Build.Action.WORK, cell))
	_step(game, 5)
	var site := queue.construction.sites[cell]
	hero.needs.set_value(ENERGY, 40.0)
	_enable(game, hero, REST)
	_check(queue._pending[hero.id].resume_build == cell and site.labor == 5,
		"Отдых сохраняет положение и уже выполненную работу на стройплощадке")
	_step(game, 140)
	_check(site.is_complete() and hero.inventory.get_amount(InventoryData.PREPARED_BRANCHES) == 0.0,
		"Возобновлённая стройка завершается без повторного расхода")
	hero.needs.set_value(ENERGY, 35.0)
	_step(game, 25)
	game.runner.enqueue_command(MovementCommand.new(game.local_player.id, hero.id, Vector2.ZERO, MovementCommand.CommandType.STOP))
	_step(game, 30)
	_check(queue.get_action_count(hero.id) == 0 and hero.needs.get_value(ENERGY) < 60.0,
		"S прекращает автоматическое действие и удерживает ручной приоритет")
	_step(game, 25)
	_check(queue.get_recovery_action(hero.id) != null, "Автоматизация возвращается после паузы ручного приоритета")
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, REST, false))
	_step(game, 1)
	_check(queue.get_action_count(hero.id) == 0 and game.local_player.personal_policy == 0,
		"Выключение переключателя прекращает текущий автоотдых")


func _test_custom_settings() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	hero.needs.set_value(ENERGY, 50.0)
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, REST, true))
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, REST, false, 60))
	_step(game, 1)
	_check(game.commands.action_queue.get_recovery_action(hero.id) == null, "Индивидуальный порог отдыха заменяет исходный")
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, REST, false, 25))
	_step(game, 21)
	_check(game.commands.action_queue.get_recovery_action(hero.id) != null, "После смены порога отдых запускается")
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, REST, false))
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, Policy.PLANT_STOCK, false, 2))
	game.resources.set_initial_amount(1, 1, FOOD, 8.0)
	_step(game, 24)
	var saved := SaveGameTest.new()._roundtrip(game)
	_check(saved != null and saved.local_player.plant_stock_target == 2 and saved.local_player.policy_deficits[REST - CharacterAction.ActionType.EAT] == 25,
		"Настроенный запас и порог сохраняются во время сбора")
	if saved == null:
		return
	_step(saved, 105)
	_check(saved.registry.get_character(hero.id).inventory.get_amount(FOOD) == 2.0 and saved.commands.action_queue.get_action_count(hero.id) == 0,
		"Сбор запаса прекращается ровно на цели, включая последнюю дробную порцию")


func _enable(game: SavedSimulation, hero: CharacterData, kind: int) -> void:
	game.runner.enqueue_command(Policy.new(game.local_player.id, hero.id, kind, true))
	_step(game, 1)


func _step(game: SavedSimulation, count: int) -> void:
	for index in range(count):
		game.runner.update(SimulationCore.TICK_INTERVAL)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
