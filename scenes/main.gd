
extends Node2D

# Настройки мира
const WORLD_WIDTH: int = 128
const WORLD_HEIGHT: int = 128
const WORLD_SEED: int = -1

# Настройки стартовой группы
const STARTING_POPULATION: int = 8

# Ядро симуляции
var simulation: SimulationCore = SimulationCore.new()

# Данные и генератор мира
var world: WorldData
var world_generator: WorldGenerator = WorldGenerator.new()

# Данные и генератор ресурсов
var resources: ResourceData
var resource_generator: ResourceGenerator = ResourceGenerator.new()

# Реестр и генератор персонажей
var character_registry: CharacterRegistry = CharacterRegistry.new()

var character_generator: CharacterGenerator

# Система игроков
var player_manager: PlayerManager
var local_player: PlayerData

# Отображение мира
var world_renderer: WorldRenderer

# Отображение персонажей
var character_renderer: CharacterRenderer

# Интерфейс
var resource_inspector: ResourceInspector
var character_inspector: CharacterInspector
var player_hud: PlayerHUD


# Запуск игры
func _ready() -> void:

	simulation.tick_completed.connect(
		_on_tick_completed
	)

	print("Living World: запуск симуляции")

	# Автоматическое тестирование
	if not _run_tests():

		push_error(
			"Автоматические тесты не пройдены"
		)

		get_tree().quit(1)

		return

	# Создание мира
	_generate_world()

	# Создание жителей
	if not _generate_population():

		get_tree().quit(1)

		return

	# Создание игрока
	if not _create_player():

		get_tree().quit(1)

		return

	# Создание интерфейса
	_create_player_interface()


# Автоматические тесты
func _run_tests() -> bool:

	var character_test := CharacterDataTest.new()

	if not character_test.run():

		return false

	var generator_test := CharacterGeneratorTest.new()

	if not generator_test.run():

		return false

	var player_test := PlayerManagerTest.new()

	if not player_test.run():

		return false

	print("Все автоматические тесты пройдены")

	return true


# Генерация мира
func _generate_world() -> void:

	var selected_seed: int = WORLD_SEED

	if selected_seed == -1:

		var rng := RandomNumberGenerator.new()

		rng.randomize()

		selected_seed = rng.randi_range(
			0,
			2147483647
		)

	# Генерация ландшафта
	world = world_generator.generate(
		WORLD_WIDTH,
		WORLD_HEIGHT,
		selected_seed
	)

	# Генерация ресурсов
	resources = resource_generator.generate(
		world
	)

	# Отображение карты
	world_renderer = WorldRenderer.new()

	add_child(world_renderer)

	world_renderer.set_world(world)

	# Вписываем карту в игровое окно
	var viewport_size: Vector2 = (
		get_viewport_rect().size
	)

	var map_size := Vector2(
		WORLD_WIDTH * WorldRenderer.TILE_SIZE,
		WORLD_HEIGHT * WorldRenderer.TILE_SIZE
	)

	var fit_scale: float = minf(
		viewport_size.x / map_size.x,
		viewport_size.y / map_size.y
	)

	world_renderer.scale = (
		Vector2.ONE * fit_scale
	)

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

	print(
		"Размер: ",
		WORLD_WIDTH,
		" x ",
		WORLD_HEIGHT
	)

	print(
		"Количество клеток: ",
		WORLD_WIDTH * WORLD_HEIGHT
	)

	print(
		"Природные ресурсы успешно созданы"
	)

	_print_resource_statistics()


# Генерация населения
func _generate_population() -> bool:

	character_generator = CharacterGenerator.new(
		world.world_seed ^ 86420
	)

	var starting_group := (
		character_generator.generate_starting_group(
			character_registry,
			world,
			resources,
			STARTING_POPULATION
		)
	)

	if starting_group.size() != STARTING_POPULATION:

		push_error(
			"Не удалось создать стартовую группу"
		)

		return false

	# Создание отображения жителей
	character_renderer = CharacterRenderer.new()

	world_renderer.add_child(character_renderer)

	character_renderer.z_index = 1

	character_renderer.setup(
		character_registry
	)

	# Вывод информации о населении
	print("")
	print("=== НАСЕЛЕНИЕ МИРА ===")

	print(
		"Всего персонажей: ",
		character_registry.get_count()
	)

	print(
		"Живых персонажей: ",
		character_registry.get_living_count()
	)

	for character in starting_group:

		var sex_name: String = "Мужчина"

		if character.sex == CharacterData.Sex.FEMALE:

			sex_name = "Женщина"

		print(
			"ID: ", character.id,
			" | Имя: ", character.get_full_name(),
			" | Пол: ", sex_name,
			" | Возраст: ", int(character.age),
			" | Клетка: ", character.get_cell()
		)

	print("======================")
	print("")

	return true


# Создание главного персонажа
func _create_player() -> bool:

	player_manager = PlayerManager.new(
		character_registry
	)

	local_player = player_manager.create_player(
		"Локальный игрок"
	)

	var living_characters := (
		character_registry.get_living_characters()
	)

	if living_characters.is_empty():

		push_error(
			"Нет доступных персонажей для игрока"
		)

		return false

	# Случайный выбор жителя
	var rng := RandomNumberGenerator.new()

	rng.seed = world.world_seed ^ 741852

	var selected_index: int = rng.randi_range(
		0,
		living_characters.size() - 1
	)

	var selected_character: CharacterData = (
		living_characters[selected_index]
	)

	# Привязка игрока
	var assigned: bool = (
		player_manager.assign_character(
			local_player.id,
			selected_character.id
		)
	)

	if not assigned:

		push_error(
			"Не удалось назначить главного персонажа"
		)

		return false

	# Золотое обозначение на карте
	character_renderer.set_player_character(
		selected_character.id
	)

	print("")
	print("=== ГЛАВНЫЙ ПЕРСОНАЖ ===")

	print(
		"ID игрока: ",
		local_player.id
	)

	print(
		"ID персонажа: ",
		selected_character.id
	)

	print(
		"Имя: ",
		selected_character.get_full_name()
	)

	print(
		"Возраст: ",
		int(selected_character.age)
	)

	print(
		"Клетка: ",
		selected_character.get_cell()
	)

	print("========================")
	print("")

	return true


# Создание интерфейса игрока
func _create_player_interface() -> void:

	# Инспектор персонажей
	character_inspector = CharacterInspector.new()

	add_child(character_inspector)

	character_inspector.setup(
		character_renderer,
		player_manager,
		local_player.id
	)

	# Постоянная панель игрока
	player_hud = PlayerHUD.new()

	add_child(player_hud)

	player_hud.setup(
		player_manager,
		local_player.id
	)

	# Сразу показываем главного персонажа
	character_inspector.show_player_character()


# Статистика ресурсов
func _print_resource_statistics() -> void:

	print("")
	print("=== РЕСУРСЫ МИРА ===")

	var totals := PackedFloat64Array()

	totals.resize(
		ResourceData.RESOURCE_COUNT
	)

	for y in range(world.height):

		for x in range(world.width):

			for i in range(
				ResourceData.RESOURCE_COUNT
			):

				totals[i] += resources.get_amount(
					x,
					y,
					i
				)

	for i in range(
		ResourceData.RESOURCE_COUNT
	):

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
