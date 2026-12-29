class_name GatherSystemTest
extends RefCounted

const WOOD: int = ResourceData.ResourceType.WOOD
const FOOD: int = ResourceData.ResourceType.WILD_FOOD
const HOME := Vector2i(1, 1)
const SOURCE := Vector2i(3, 1)
const TICKS: int = GatherSystem.CYCLE_TICKS

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0
	_test_route_and_cycle()
	_test_repeat_and_migration()
	_test_rejections()
	_test_queue_and_cancellation()
	_test_stock_contention()
	_test_time()
	return failed == 0


func _test_route_and_cycle() -> void:
	var game := Fixture.new()
	game.gather(SOURCE)
	_check(game.hero.inventory.is_empty() and not game.movement.is_moving(game.hero.id),
		"При получении команды мир не меняется")
	game.step()
	_check(game.movement.is_moving(game.hero.id) and not game.movement.get_remaining_path(game.hero.id).is_empty()
		and game.targets() == PackedVector2Array([GatherSystem.cell_center(SOURCE)]), "Герой строит маршрут A* к источнику")
	_check(game.actions.get_gather_text(game.hero.id) == "Движение к источнику"
		and game.hero.inventory.is_empty() and game.stock(SOURCE) == 3.5, "Ресурс нельзя получить удалённо")
	var route_ticks := ceili((SOURCE.x - HOME.x) * MovementSystem.TILE_SIZE / game.movement.get_movement_speed(game.hero) / SimulationCore.TICK_INTERVAL)
	game.step(route_ticks - 1)
	_check(game.hero.position == GatherSystem.cell_center(SOURCE)
		and game.actions.get_gather_text(game.hero.id) == "Сбор веток — 0%", "Сбор начинается при прибытии")
	game.step(TICKS - 1)
	_check(game.hero.get_skill(&"gathering") == 0.0, "До передачи ресурса практики нет")
	_check(game.actions.get_gather_text(game.hero.id) == "Сбор веток — 95%"
		and game.hero.inventory.is_empty() and game.stock(SOURCE) == 3.5, "До завершения 20 тиков запасы не меняются")
	game.step()
	_check(game.hero.inventory.get_amount(WOOD) == 1.0 and game.stock(SOURCE) == 2.5
		and game.actions.get_action_count(game.hero.id) == 0, "Завершение списывает и зачисляет ровно единицу")
	game.step(2 * TICKS)
	_check(game.hero.get_skill(&"gathering") == 1.0, "Завершённый сбор даёт практику один раз")
	_check(game.hero.inventory.get_amount(WOOD) == 1.0 and game.stock(SOURCE) == 2.5 + game.resources.regrowth_totals[WOOD],
		"Завершённое действие не выдаёт ресурс повторно")


func _test_repeat_and_migration() -> void:
	var local := Fixture.new()
	local.resources.set_initial_amount(HOME.x, HOME.y, ResourceData.ResourceType.STONE, 2.0)
	local.resources.set_initial_amount(SOURCE.x, SOURCE.y, ResourceData.ResourceType.STONE, 6.0)
	local.runner.enqueue_command(GatherCommand.new(local.player.id, local.hero.id, HOME, ResourceData.ResourceType.STONE, false, true))
	local.step(2 * TICKS + 1)
	_check(local.hero.inventory.get_amount(ResourceData.ResourceType.STONE) == 2.0
		and local.targets() == PackedVector2Array([GatherSystem.cell_center(SOURCE)]),
		"Длительный сбор повторяет цикл и выбирает доступный источник того же сырья")
	local.step(3 * TICKS)
	local.stop()
	local.step()
	var stopped_stock := local.stock(SOURCE, ResourceData.ResourceType.STONE)
	local.step(2 * TICKS)
	_check(stopped_stock < 6.0 and local.stock(SOURCE, ResourceData.ResourceType.STONE) == stopped_stock
		and local.actions.get_action_count(local.hero.id) == 0, "Остановка прерывает длительный сбор")

	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var home := hero.get_cell(MovementSystem.TILE_SIZE)
	game.resources.set_initial_amount(home.x, home.y, WOOD, 5.0)
	game.commands.execute(GatherCommand.new(game.local_player.id, hero.id, home, WOOD, false, true))
	for tick in range(5):
		game.runner.update(SimulationCore.TICK_INTERVAL)
	var codec := SimulationSnapshot.new()
	var snapshot := codec.capture(game)
	var legacy := snapshot.duplicate(true)
	legacy["schema_version"] = 13
	for queue: Dictionary in legacy["runtime"]["queues"]:
		if queue["gather"] != null:
			queue["gather"].erase("repeat")
	var restored := codec.restore(snapshot)
	var old := codec.restore(legacy)
	_check(restored != null and old != null, "Загружаются текущая схема и сохранение до длительного сбора")
	if restored == null or old == null:
		return
	for tick in range(2 * TICKS):
		restored.runner.update(SimulationCore.TICK_INTERVAL)
		old.runner.update(SimulationCore.TICK_INTERVAL)
	_check(restored.registry.get_character(hero.id).inventory.get_amount(WOOD) == 2.0
		and old.registry.get_character(hero.id).inventory.get_amount(WOOD) == 1.0,
		"Длительный сбор продолжается после загрузки; начатая старая команда остаётся разовой")


func _test_rejections() -> void:
	var game := Fixture.new()
	game.move(SOURCE)
	game.move(HOME, true)
	game.gather(Vector2i.ZERO)
	game.gather(Vector2i(2, 1))
	game.gather(SOURCE, ResourceData.ResourceType.IRON_ORE)
	game.gather(Vector2i(7, 1), WOOD, true)
	game.gather(Vector2i(-1, 0))
	game.runner.enqueue_command(GatherCommand.new(game.player.id, game.other.id, SOURCE, WOOD))
	game.step()
	_check(game.results == ["", "", "Источник недоступен", "Источник исчерпан",
		"Этот ресурс пока нельзя собирать", "Нет маршрута к источнику", "Источник недоступен",
		"Игрок не управляет этим персонажем"], "Отказы объясняют причину и проверяют полномочия")
	_check(game.targets() == PackedVector2Array([GatherSystem.cell_center(SOURCE), GatherSystem.cell_center(HOME)])
		and game.other.inventory.is_empty(), "Отклонённые команды сохраняют маршрут и очередь")


func _test_queue_and_cancellation() -> void:
	var game := Fixture.new()
	game.gather(SOURCE)
	game.step()
	game.stop()
	game.step()
	_check(not game.movement.is_moving(game.hero.id) and game.targets().is_empty()
		and game.stock(SOURCE) == 3.5, "S отменяет движение и сбор без списания")

	game = Fixture.new()
	game.gather(HOME)
	game.step(6)
	game.stop()
	game.step(TICKS)
	_check(game.hero.inventory.is_empty() and game.stock(HOME) == 4.0
		and game.targets().is_empty(), "S отменяет начатый сбор")

	game = Fixture.new()
	game.move(SOURCE)
	game.gather(SOURCE, WOOD, true)
	game.move(HOME, true)
	game.step()
	_check(game.actions.get_action_count(game.hero.id) == 3
		and game.actions.get_gather_text(game.hero.id).contains("ожидание"), "Смешанная очередь хранит ожидание сбора")
	game.step(19)
	_check(game.hero.position == GatherSystem.cell_center(SOURCE) and game.hero.inventory.is_empty(),
		"Следующий маршрут ждёт окончания сбора")
	game.step(35)
	_check(game.hero.position == GatherSystem.cell_center(HOME) and game.hero.inventory.get_amount(WOOD) == 1.0,
		"Движение, сбор и следующее движение выполняются по порядку")

	game = Fixture.new()
	game.gather(HOME)
	game.step(5)
	game.gather(SOURCE)
	game.step(3 * TICKS)
	_check(game.stock(HOME) == 4.0 and game.stock(SOURCE) == 2.5 + game.resources.regrowth_totals[WOOD]
		and game.hero.inventory.get_amount(WOOD) == 1.0, "Новый сбор заменяет ранее начатый")
	game.gather(SOURCE)
	game.step(2)
	game.move(HOME)
	game.step(2 * TICKS)
	_check(game.stock(SOURCE) == 2.5 + game.resources.regrowth_totals[WOOD]
		and game.hero.inventory.get_amount(WOOD) == 1.0 and game.hero.position == GatherSystem.cell_center(HOME),
		"Маршрут заменяет начатый сбор")
	_check(game.hero.get_skill(&"gathering") == 1.0, "Обе отмены не дают практики")

	game = Fixture.new()
	game.gather(HOME)
	for index in range(ActionQueueSystem.MAX_ACTIONS):
		game.gather(SOURCE, WOOD, true)
	game.step()
	_check(game.actions.get_action_count(game.hero.id) == ActionQueueSystem.MAX_ACTIONS
		and game.results.back() == "Очередь действий переполнена", "Общий лимит учитывает сбор и действующую задачу")
	game.hero.die()
	game.step(2 * TICKS)
	_check(game.hero.inventory.is_empty() and game.targets().is_empty() and game.stock(HOME) == 4.0,
		"Смерть отменяет сбор и оставшиеся действия")


func _test_stock_contention() -> void:
	var game := Fixture.new()
	game.resources.set_initial_amount(HOME.x, HOME.y, FOOD, 0.3)
	var before: float = game.stock(HOME, FOOD)
	game.gather(HOME, FOOD)
	game.step(TICKS + 1)
	_check(game.stock(HOME, FOOD) == 0.0 and game.hero.inventory.get_amount(FOOD) == before,
		"Дробный остаток выдаётся точно по фактическому Float32")
	_check(game.hero.get_skill(&"gathering") == before, "Практика равна фактическому дробному остатку")

	game = Fixture.new()
	game.resources.set_initial_amount(HOME.x, HOME.y, FOOD, 0.75)
	game.gather(HOME, FOOD)
	game.step(TICKS)
	game.resources.extract(HOME.x, HOME.y, FOOD, 0.75)
	game.step()
	_check(game.hero.inventory.is_empty() and game.stock(HOME, FOOD) == 0.0
		and game.errors == ["Источник исчерпан"], "Исчерпание источника во время сбора не даёт бесплатной награды")
	_check(game.hero.get_skill(&"gathering") == 0.0, "Пустой источник не даёт практики")

	game = Fixture.new()
	game.hero.inventory.add(WOOD, 1e308)
	game.gather(HOME)
	game.step(TICKS + 1)
	_check(game.stock(HOME) == 4.0 and game.hero.inventory.get_amount(WOOD) == 1e308
		and game.errors == ["Не удалось перенести ресурс в инвентарь"], "Отказ инвентаря не уменьшает источник")
	_check(game.hero.get_skill(&"gathering") == 0.0, "Отказ инвентаря не даёт практики")
	game.resources.set_initial_amount(HOME.x, HOME.y, WOOD, 1e30)
	var huge: float = game.stock(HOME)
	var inventory := InventoryData.new()
	_check(game.resources.collect_into(HOME, WOOD, 1.0, inventory) == 0.0 and inventory.is_empty()
		and game.stock(HOME) == huge, "Округление карты не создаёт бесплатный ресурс")

	game = Fixture.new()
	game.other.position = GatherSystem.cell_center(HOME)
	game.resources.set_initial_amount(HOME.x, HOME.y, FOOD, 1.25)
	game.gather(HOME, FOOD)
	game.runner.enqueue_command(GatherCommand.new(game.other_player.id, game.other.id, HOME, FOOD))
	game.step(TICKS + 1)
	_check(game.hero.get_skill(&"gathering") == 1.0 and game.other.get_skill(&"gathering") == 0.25,
		"Соперники получают практику только за свою долю")
	_check(game.hero.inventory.get_amount(FOOD) == 1.0 and game.other.inventory.get_amount(FOOD) == 0.25
		and game.stock(HOME, FOOD) == 0.0, "Два сборщика делят фактический остаток в порядке исполнения")


func _test_time() -> void:
	var game := Fixture.new()
	game.runner.set_paused(true)
	game.gather(HOME)
	game.step(5)
	_check(game.runner.get_current_tick() == 0 and game.results.is_empty()
		and game.stock(HOME) == 4.0, "Команда на паузе ожидает тика")
	game.runner.set_paused(false)
	game.step(5)
	var progress: String = game.actions.get_gather_text(game.hero.id)
	game.runner.set_paused(true)
	game.step(TICKS)
	_check(game.actions.get_gather_text(game.hero.id) == progress and game.hero.inventory.is_empty(),
		"Пауза замораживает прогресс начатого сбора")
	game.runner.set_paused(false)
	game.step(TICKS - 4)
	_check(game.hero.inventory.get_amount(WOOD) == 1.0, "После паузы сбор продолжается с прежнего тика")

	var normal := Fixture.new()
	normal.gather(SOURCE)
	normal.step(40)
	for speed: float in [2.0, 5.0]:
		var accelerated := Fixture.new()
		accelerated.gather(SOURCE)
		accelerated.runner.set_speed(speed)
		accelerated.step(roundi(40.0 / speed))
		_check(accelerated.snapshot() == normal.snapshot(), "Сбор воспроизводится на скорости ×%d" % int(speed))


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error("[FAIL] " + label)


class Fixture:
	var world := WorldData.new(8, 8, 42)
	var resources := ResourceData.new(8, 8)
	var registry := CharacterRegistry.new()
	var hero: CharacterData
	var other: CharacterData
	var player: PlayerData
	var players := PlayerManager.new(registry)
	var other_player: PlayerData
	var movement: PathMovementSystem
	var actions: ActionQueueSystem
	var runner: SimulationRunner
	var results: Array[String] = []
	var errors: Array[String] = []

	func _init() -> void:
		world.terrain.fill(WorldData.Terrain.PLAINS)
		world.terrain[0] = WorldData.Terrain.DEEP_WATER
		for y in range(world.height):
			world.terrain[world.get_index(6, y)] = WorldData.Terrain.DEEP_WATER
		hero = registry.create_character()
		hero.position = GatherSystem.cell_center(HOME)
		other = registry.create_character()
		other.position = GatherSystem.cell_center(Vector2i(5, 5))
		player = players.create_player()
		players.assign_character(player.id, hero.id)
		other_player = players.create_player()
		players.assign_character(other_player.id, other.id)
		resources.set_initial_amount(HOME.x, HOME.y, WOOD, 4.0)
		resources.set_initial_amount(SOURCE.x, SOURCE.y, WOOD, 3.5)
		resources.set_initial_amount(7, 1, WOOD, 3.0)
		movement = PathMovementSystem.new(world, registry)
		var commands := CommandProcessor.new(players, movement, resources)
		actions = commands.action_queue
		var needs := NeedsSystem.new(registry, movement, world.world_seed)
		var behavior := NpcBehaviorSystem.new(
			world, resources, registry, players, movement, actions, world.world_seed
		)
		runner = SimulationRunner.new(commands, needs, behavior)
		runner.command_resolved.connect(_on_result)
		actions.action_failed.connect(_on_error)

	func _on_result(_sequence: int, _issuer: int, _accepted: bool, reason: String, _tick: int) -> void:
		results.append(reason)

	func _on_error(_character: int, reason: String) -> void:
		errors.append(reason)

	func gather(cell: Vector2i, resource: int = WOOD, append: bool = false) -> void:
		runner.enqueue_command(GatherCommand.new(player.id, hero.id, cell, resource, append))

	func move(cell: Vector2i, append: bool = false) -> void:
		runner.enqueue_command(MovementCommand.new(player.id, hero.id, GatherSystem.cell_center(cell),
			MovementCommand.CommandType.MOVE, append))

	func stop() -> void:
		runner.enqueue_command(MovementCommand.new(player.id, hero.id, Vector2.ZERO, MovementCommand.CommandType.STOP))

	func step(count: int = 1) -> void:
		for index in range(count):
			runner.update(SimulationCore.TICK_INTERVAL)

	func stock(cell: Vector2i, resource: int = WOOD) -> float:
		return resources.get_amount(cell.x, cell.y, resource)

	func targets() -> PackedVector2Array:
		return actions.get_queued_targets(hero.id)

	func snapshot() -> Array:
		return [runner.get_current_tick(), hero.position, hero.inventory.get_contents(), resources.amounts,
			hero.needs.get_value(CharacterNeeds.Need.SATIETY), hero.skills, targets(), results]
