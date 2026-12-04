
extends Node2D

# Настройки мира
const WORLD_WIDTH: int = 128
const WORLD_HEIGHT: int = 128

# -1 означает случайный seed
const WORLD_SEED: int = -1

# Ядро симуляции
var simulation: SimulationCore = SimulationCore.new()

# Данные и генератор мира
var world: WorldData
var world_generator: WorldGenerator = WorldGenerator.new()

# Данные и генератор ресурсов
var resources: ResourceData
var resource_generator: ResourceGenerator = ResourceGenerator.new()

# Отображение мира
var world_renderer: WorldRenderer

# Интерфейс проверки ресурсов
var resource_inspector: ResourceInspector


# Запуск игры
func _ready() -> void:

	simulation.tick_completed.connect(_on_tick_completed)

	print("Living World: запуск симуляции")

	# Диагностика запуска тестов
	print("Отладочная сборка: ", OS.is_debug_build())
	print("Начинаем тестирование NPC-001")

	# Автоматическое тестирование персонажей
	var character_test := CharacterDataTest.new()
	var test_result: bool = character_test.run()

	print("Результат тестирования: ", test_result)

	# Остановка игры при провале тестов
	if not test_result:
		push_error("Тесты персонажа не пройдены")
		get_tree().quit(1)
		return

	# Создание игрового мира
	_generate_world()


# Генерация мира
func _generate_world() -> void:

	var selected_seed: int = WORLD_SEED

	if selected_seed == -1:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		selected_seed = rng.randi_range(0, 2147483647)

	# Генерация ландшафта
	world = world_generator.generate(
		WORLD_WIDTH,
		WORLD_HEIGHT,
		selected_seed
	)

	# Генерация природных ресурсов
	resources = resource_generator.generate(world)

	# Отображение карты
	world_renderer = WorldRenderer.new()

	add_child(world_renderer)
	world_renderer.set_world(world)

	# Вписываем карту в игровое окно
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

	# Создание инспектора ресурсов
	resource_inspector = ResourceInspector.new()

	add_child(resource_inspector)

	resource_inspector.setup(
		world,
		resources,
		world_renderer
	)

	print("Мир успешно создан")
	print("Seed: ", selected_seed)
	print("Размер: ", WORLD_WIDTH, " x ", WORLD_HEIGHT)
	print("Количество клеток: ", WORLD_WIDTH * WORLD_HEIGHT)
	print("Природные ресурсы успешно созданы")

	_print_resource_statistics()


# Статистика ресурсов мира
func _print_resource_statistics() -> void:

	print("")
	print("=== РЕСУРСЫ МИРА ===")

	var totals := PackedFloat64Array()
	totals.resize(ResourceData.RESOURCE_COUNT)

	for y in range(world.height):
		for x in range(world.width):

			for i in range(ResourceData.RESOURCE_COUNT):

				totals[i] += resources.get_amount(
					x, y, i
				)

	for i in range(ResourceData.RESOURCE_COUNT):

		print(
			ResourceData.RESOURCE_NAMES[i],
			": ",
			roundi(totals[i])
		)

	print("====================")
	print("")


# Обновление симуляции
func _process(delta: float) -> void:

	simulation.update(delta)


# Обработка тика
func _on_tick_completed(tick: int) -> void:

	if tick % 100 == 0:

		print(
			"Тик: ", tick,
			" | Время симуляции: ",
			simulation.get_simulation_time(),
			" сек."
		)
