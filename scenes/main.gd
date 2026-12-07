extends Node2D

const WORLD_WIDTH: int = 128
const WORLD_HEIGHT: int = 128
const WORLD_SEED: int = -1
const STARTING_POPULATION: int = 8

var simulation: SimulationRunner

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
	print("Living World: запуск симуляции")

	if OS.is_debug_build():
		if not TestSuiteRunner.run():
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
	_create_needs_system()
	_create_npc_behavior_system()
	simulation = SimulationRunner.new(command_processor, needs_system, npc_behavior_system)
	simulation.tick_completed.connect(_on_tick_completed)
	player_hud.setup(player_manager, local_player.id, command_processor.action_queue, simulation)
	var time_controls := TimeControls.new()
	add_child(time_controls)
	time_controls.setup(simulation)
	_create_player_controller()
	_create_camera()

	print("")
	print("Управление персонажем:")
	print("ЛКМ — инспектор")
	print("ПКМ — перемещение с поиском пути")
	print("Ctrl + ПКМ — меню клетки и сбор ресурсов")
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
		movement_system,
		resources
	)

	print("Система движения подключена")
	print("Обработчик команд подключён")
	print("Система очереди действий подключена")
	print("Навигационная сетка создана")
	print("Система поиска пути подключена")


func _create_player_controller() -> void:
	player_controller = PlayerController.new()

	world_renderer.add_child(player_controller)

	player_controller.z_index = 2

	player_controller.setup(
		player_manager,
		simulation,
		command_processor.action_queue,
		movement_system,
		character_renderer,
		local_player.id
	)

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

	character_inspector.action_queue = command_processor.action_queue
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
		command_processor.action_queue,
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
	if simulation != null:
		simulation.update(delta)


func _on_tick_completed(tick: int) -> void:
	if tick % 100 == 0:
		print(
			"Тик: ",
			tick,
			" | Время симуляции: ",
			tick * SimulationCore.TICK_INTERVAL,
			" сек."
		)
