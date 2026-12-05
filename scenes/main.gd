extends Node2D

const WORLD_WIDTH: int = 128
const WORLD_HEIGHT: int = 128
const WORLD_SEED: int = -1
const STARTING_POPULATION: int = 8

var simulation: SimulationCore = SimulationCore.new()

var world: WorldData
var world_generator: WorldGenerator = WorldGenerator.new()

var resources: ResourceData
var resource_generator: ResourceGenerator = ResourceGenerator.new()

var character_registry: CharacterRegistry = CharacterRegistry.new()
var character_generator: CharacterGenerator

var player_manager: PlayerManager
var local_player: PlayerData

var movement_system: MovementSystem
var command_processor: CommandProcessor
var player_controller: PlayerController

var world_renderer: WorldRenderer
var character_renderer: CharacterRenderer

var resource_inspector: ResourceInspector
var character_inspector: CharacterInspector
var player_hud: PlayerHUD

var camera_controller: WorldCameraController

var needs_system: NeedsSystem
var needs_inspector: NeedsInspector

var npc_behavior_system: NpcBehaviorSystem


func _ready() -> void:
	simulation.tick_completed.connect(_on_tick_completed)

	print("Living World: запуск симуляции")

	if OS.is_debug_build():
		if not _run_tests():
			push_error("Автоматические тесты не пройдены")
			get_tree().quit(1)
			return

	_generate_world()

	if not _generate_population():
		get_tree().quit(1)
		return

	if not _create_player():
		get_tree().quit(1)
		return

	_create_control_systems()
	_create_player_interface()
	_create_camera()
	_create_needs_system()
	_create_npc_behavior_system()

	print("")
	print("Управление персонажем:")
	print("ЛКМ — инспектор")
	print("ПКМ — перемещение с поиском пути")
	print("Shift + ПКМ — добавить точку в очередь")
	print("S — остановиться и очистить очередь")
	print("F1 — информация о главном персонаже")
	print("F4 — инспектор потребностей")

	print("")
	print("Управление камерой:")
	print("Колесо мыши — масштабирование")
	print("Средняя кнопка мыши — перемещение камеры")
	print("Стрелки клавиатуры — перемещение камеры")
	print("F2 — центрирование на персонаже")
	print("F3 — включение и отключение слежения")
	print("Home — глобальный обзор")


# Автоматические тесты.
func _run_tests() -> bool:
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
		NpcNeedsRecoveryTest.new()
	]

	var total_passed: int = 0
	var total_failed: int = 0

	var successful_suites: int = 0
	var failed_suites: int = 0

	var complete_counts: bool = true

	for test_suite in test_suites:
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


func _read_test_counter(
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


# Генерация мира.
func _generate_world() -> void:
	var selected_seed: int = WORLD_SEED

	if selected_seed == -1:
		var rng := RandomNumberGenerator.new()
		rng.randomize()

		selected_seed = rng.randi_range(0, 2147483647)

	world = world_generator.generate(
		WORLD_WIDTH,
		WORLD_HEIGHT,
		selected_seed
	)

	resources = resource_generator.generate(world)

	world_renderer = WorldRenderer.new()

	add_child(world_renderer)

	world_renderer.set_world(world)

	var viewport_size: Vector2 = get_viewport_rect().size

	var map_size := Vector2(
		WORLD_WIDTH * WorldRenderer.TILE_SIZE,
		WORLD_HEIGHT * WorldRenderer.TILE_SIZE
	)

	var fit_scale: float = minf(
		viewport_size.x / map_size.x,
		viewport_size.y / map_size.y
	)

	world_renderer.scale = Vector2.ONE * fit_scale

	world_renderer.position = (
		viewport_size - map_size * fit_scale
	) / 2.0

	resource_inspector = ResourceInspector.new()

	add_child(resource_inspector)

	resource_inspector.setup(
		world,
		resources,
		world_renderer
	)

	print("")
	print("Мир успешно создан")
	print("Seed: ", selected_seed)
	print("Размер: ", WORLD_WIDTH, " x ", WORLD_HEIGHT)

	print(
		"Количество клеток: ",
		WORLD_WIDTH * WORLD_HEIGHT
	)

	print("Природные ресурсы сгенерированы")

	_print_resource_statistics()


# Генерация стартового населения.
func _generate_population() -> bool:
	character_generator = CharacterGenerator.new(
		world.world_seed ^ 86420
	)

	var starting_group := character_generator.generate_starting_group(
		character_registry,
		world,
		resources,
		STARTING_POPULATION
	)

	if starting_group.size() != STARTING_POPULATION:
		push_error("Не удалось создать стартовую группу")
		return false

	character_renderer = CharacterRenderer.new()

	world_renderer.add_child(character_renderer)

	character_renderer.z_index = 1

	character_renderer.setup(character_registry)

	print("")
	print("Стартовое население создано")
	print("Персонажей: ", starting_group.size())

	return true


# Создание игрока.
func _create_player() -> bool:
	player_manager = PlayerManager.new(character_registry)

	local_player = player_manager.create_player(
		"Локальный игрок"
	)

	var living_characters := character_registry.get_living_characters()

	if living_characters.is_empty():
		push_error("Нет доступных персонажей")
		return false

	var rng := RandomNumberGenerator.new()

	rng.seed = world.world_seed ^ 741852

	var selected_index: int = rng.randi_range(
		0,
		living_characters.size() - 1
	)

	var selected_character: CharacterData = (
		living_characters[selected_index]
	)

	if not player_manager.assign_character(
		local_player.id,
		selected_character.id
	):
		push_error("Не удалось назначить главного персонажа")
		return false

	character_renderer.set_player_character(
		selected_character.id
	)

	print("")
	print("Локальный игрок создан")
	print("ID главного персонажа: ", selected_character.id)

	return true


# Создание системы управления.
func _create_control_systems() -> void:
	movement_system = PathMovementSystem.new(
		world,
		character_registry
	)

	command_processor = CommandProcessor.new(
		player_manager,
		movement_system
	)

	player_controller = PlayerController.new()

	world_renderer.add_child(player_controller)

	player_controller.z_index = 2

	player_controller.setup(
		player_manager,
		command_processor,
		movement_system,
		character_renderer,
		local_player.id
	)

	print("Система движения подключена")
	print("Обработчик команд подключён")
	print("Система очереди действий подключена")
	print("Навигационная сетка создана")
	print("Система поиска пути подключена")


# Создание интерфейса игрока.
func _create_player_interface() -> void:
	character_inspector = CharacterInspector.new()

	add_child(character_inspector)

	character_inspector.setup(
		character_renderer,
		player_manager,
		local_player.id
	)

	player_hud = PlayerHUD.new()

	add_child(player_hud)

	player_hud.setup(
		player_manager,
		local_player.id
	)

	character_inspector.show_player_character()


# Подключение камеры.
func _create_camera() -> void:
	camera_controller = WorldCameraController.new()

	add_child(camera_controller)

	var map_size := Vector2(
		world.width * WorldRenderer.TILE_SIZE,
		world.height * WorldRenderer.TILE_SIZE
	)

	camera_controller.setup(
		world_renderer,
		character_renderer,
		player_controller,
		player_manager,
		local_player.id,
		map_size
	)


# Подключение системы потребностей.
func _create_needs_system() -> void:
	needs_system = NeedsSystem.new(
		character_registry,
		movement_system,
		world.world_seed
	)

	needs_inspector = NeedsInspector.new()

	add_child(needs_inspector)

	needs_inspector.setup(
		needs_system,
		character_registry,
		player_manager,
		local_player.id,
		resource_inspector,
		character_inspector
	)

	print("")
	print("Система потребностей подключена")

	print(
		"Зарегистрировано состояний потребностей: ",
		needs_system.get_state_count()
	)


# Подключение автономного поведения NPC.
func _create_npc_behavior_system() -> void:
	npc_behavior_system = NpcBehaviorSystem.new(
		world,
		resources,
		character_registry,
		player_manager,
		movement_system,
		world.world_seed,
		OS.is_debug_build()
	)

	# Инспектор получает информацию о действиях NPC.
	character_inspector.set_behavior_system(
		npc_behavior_system
	)

	print("Система Utility AI подключена")
	print("Автономное поведение NPC активировано")


# Статистика природных ресурсов.
func _print_resource_statistics() -> void:
	var totals := PackedFloat64Array()

	totals.resize(ResourceData.RESOURCE_COUNT)

	for y in range(world.height):
		for x in range(world.width):
			for i in range(ResourceData.RESOURCE_COUNT):
				totals[i] += resources.get_amount(x, y, i)

	print("")
	print("=== ПРИРОДНЫЕ РЕСУРСЫ ===")

	for i in range(ResourceData.RESOURCE_COUNT):
		print(
			ResourceData.RESOURCE_NAMES[i],
			": ",
			roundi(totals[i])
		)


# Обновление симуляции.
func _process(delta: float) -> void:
	simulation.update(delta)


func _on_tick_completed(tick: int) -> void:
	# 1. Потребности.
	if needs_system != null:
		needs_system.update(
			SimulationCore.TICK_INTERVAL
		)

	# 2. Автономное поведение NPC.
	if npc_behavior_system != null:
		npc_behavior_system.update(
			SimulationCore.TICK_INTERVAL
		)

	# 3. Перемещение персонажей.
	if movement_system != null:
		movement_system.update(
			SimulationCore.TICK_INTERVAL
		)

	# 4. Очередь команд игрока.
	if command_processor != null:
		command_processor.update()

	if tick % 100 == 0:
		print(
			"Тик: ",
			tick,
			" | Время симуляции: ",
			tick * SimulationCore.TICK_INTERVAL,
			" сек."
		)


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
