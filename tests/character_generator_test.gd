
class_name CharacterGeneratorTest
extends RefCounted

var _passed: int = 0
var _failed: int = 0


# Запуск тестов
func run() -> bool:

	_passed = 0
	_failed = 0

	print("")
	print("=== NPC-002: ТЕСТЫ ГЕНЕРАЦИИ ===")

	var registry := CharacterRegistry.new()

	var generator := CharacterGenerator.new(12345)

	var first: CharacterData = generator.generate_character(
		registry,
		Vector2i(10, 10)
	)

	var second: CharacterData = generator.generate_character(
		registry,
		Vector2i(11, 10)
	)

	_check(
		first.id == 1,
		"Первый идентификатор"
	)

	_check(
		second.id == 2,
		"Последовательность идентификаторов"
	)

	_check(
		first.id != second.id,
		"Отсутствие повторяющихся ID"
	)

	_check(
		registry.get_count() == 2,
		"Количество персонажей"
	)

	_check(
		registry.get_character(first.id) == first,
		"Поиск персонажа по ID"
	)

	_check(
		registry.get_character(9999) == null,
		"Поиск отсутствующего персонажа"
	)

	_check(
		not first.first_name.is_empty(),
		"Генерация имени"
	)

	_check(
		first.age >= 18.0 and first.age <= 45.0,
		"Возраст персонажа"
	)

	_check(
		first.sex == CharacterData.Sex.MALE
		or first.sex == CharacterData.Sex.FEMALE,
		"Пол персонажа"
	)

	_check(
		first.get_cell() == Vector2i(10, 10),
		"Начальное местоположение"
	)

	_check(
		first.health == 100.0,
		"Начальное здоровье"
	)

	_check(
		first.skills.is_empty(),
		"Отсутствие начальных навыков"
	)

	_check(
		first.knowledge.is_empty(),
		"Отсутствие начальных знаний"
	)

	var attributes_valid: bool = true

	for attribute_id in range(
		CharacterAttributes.ATTRIBUTE_COUNT
	):

		var value: float = first.attributes.get_value(
			attribute_id
		)

		if value < 6.0 or value > 14.0:

			attributes_valid = false

	_check(
		attributes_valid,
		"Диапазон характеристик"
	)

	var needs_valid: bool = true

	for need_id in range(
		CharacterNeeds.NEED_COUNT
	):

		var value: float = first.needs.get_value(
			need_id
		)

		if value < 75.0 or value > 100.0:

			needs_valid = false

	_check(
		needs_valid,
		"Диапазон потребностей"
	)

	var personality_valid: bool = true

	for trait_id in range(
		CharacterPersonality.TRAIT_COUNT
	):

		var value: float = first.personality.get_value(
			trait_id
		)

		if value < -100.0 or value > 100.0:

			personality_valid = false

	_check(
		personality_valid,
		"Диапазон черт характера"
	)

	# Проверка воспроизводимости генерации
	var other_registry := CharacterRegistry.new()

	var other_generator := CharacterGenerator.new(12345)

	var repeated: CharacterData = (
		other_generator.generate_character(
			other_registry,
			Vector2i(10, 10)
		)
	)

	_check(
		first.first_name == repeated.first_name
		and first.age == repeated.age
		and first.sex == repeated.sex
		and first.attributes.values == repeated.attributes.values
		and first.needs.values == repeated.needs.values
		and first.personality.values == repeated.personality.values,
		"Воспроизводимость генерации по seed"
	)

	# Проверка поиска территории
	var test_world := WorldData.new(16, 16, 12345)

	var test_resources := ResourceData.new(16, 16)

	test_world.terrain.fill(
		WorldData.Terrain.PLAINS
	)

	var group_registry := CharacterRegistry.new()

	var group := generator.generate_starting_group(
		group_registry,
		test_world,
		test_resources,
		8
	)

	_check(
		group.size() == 8,
		"Генерация стартовой группы"
	)

	var occupied_cells: Dictionary = {}

	var positions_valid: bool = true

	var finder := SpawnLocationFinder.new()
	_check(finder.find_spawn_location(test_world, test_resources, 8).distance_to(Vector2i(8, 8)) <= 1.5,
		"При равных условиях группа появляется у центра")
	for kind in [ResourceData.ResourceType.WOOD, ResourceData.ResourceType.STONE, ResourceData.ResourceType.WILD_FOOD]:
		test_resources.set_initial_amount(4, 8, kind, 50.0)
	var camp := finder.find_spawn_location(test_world, test_resources, 8)
	_check(Vector2i(4, 8) in finder.get_spawn_cells(test_world, camp, 8),
		"Доступные ветки, камень и пища важнее пустого центра")
	_check(camp == finder.find_spawn_location(test_world, test_resources, 8),
		"Старт воспроизводим при той же карте")

	for character in group:

		var cell: Vector2i = character.get_cell()

		if not finder.is_walkable(test_world, cell):

			positions_valid = false

		if occupied_cells.has(cell):

			positions_valid = false

		occupied_cells[cell] = true

	_check(
		group.size() == 8 and positions_valid,
		"Уникальные проходимые клетки"
	)

	# Проверка мира без суши
	test_world.terrain.fill(
		WorldData.Terrain.DEEP_WATER
	)

	var empty_registry := CharacterRegistry.new()

	var impossible_group := generator.generate_starting_group(
		empty_registry,
		test_world,
		test_resources,
		8
	)

	_check(
		impossible_group.is_empty()
		and empty_registry.get_count() == 0,
		"Запрет появления жителей в воде"
	)

	# Проверка смерти
	first.die()

	_check(
		registry.get_living_count() == 1,
		"Количество живых персонажей"
	)

	_check(
		registry.get_count() == 2,
		"Сохранение умершего персонажа"
	)

	_check(
		registry.get_living_characters().size() == 1,
		"Фильтрация живых персонажей"
	)

	print("-----------------------------")
	print("Пройдено: ", _passed)
	print("Провалено: ", _failed)
	print("=============================")
	print("")

	return _failed == 0


# Проверка отдельного условия
func _check(
	condition: bool,
	test_name: String
) -> void:

	if condition:

		_passed += 1

		print("[OK] ", test_name)

	else:

		_failed += 1

		push_error("[FAIL] " + test_name)
