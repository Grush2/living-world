class_name PathfindingSystemTest
extends RefCounted

var passed: int = 0
var failed: int = 0

var _blocked_cells: Dictionary = {}


func run() -> bool:
	passed = 0
	failed = 0

	print("")
	print("=== CTRL-003: ТЕСТЫ ПОИСКА ПУТИ ===")

	_test_navigation()
	_test_integration()

	print("")
	print("Пройдено: ", passed)
	print("Провалено: ", failed)
	print("========================================")
	print("")

	return failed == 0


func _test_navigation() -> void:
	_blocked_cells.clear()

	var navigation := _create_navigation()

	var start := Vector2(16, 16)
	var target := Vector2(208, 16)

	# Тест 1. Прямой маршрут.
	var path: PackedVector2Array = navigation.find_path(
		start,
		target
	)

	_check(
		path.size() == 1
		and path[0] == target,
		"Прямой маршрут"
	)

	# Тест 2. Движение по диагонали.
	target = Vector2(208, 208)
	path = navigation.find_path(start, target)

	_check(
		path.size() == 1
		and path[0] == target,
		"Диагональный маршрут"
	)

	# Тест 3. Движение в пределах одной клетки.
	target = Vector2(20, 24)
	path = navigation.find_path(start, target)

	_check(
		path.size() == 1
		and path[0] == target,
		"Движение внутри клетки"
	)

	# Тест 4. Достижение точной позиции.
	target = Vector2(195, 200)
	path = navigation.find_path(start, target)

	_check(
		not path.is_empty()
		and path[path.size() - 1] == target,
		"Сохранение точной конечной позиции"
	)

	_blocked_cells[Vector2i(3, 3)] = true
	navigation = _create_navigation()

	# Тест 5. Заблокированная цель.
	_check(
		navigation.find_path(
			start,
			Vector2(112, 112)
		).is_empty(),
		"Запрет недоступной цели"
	)

	# Тест 6. Заблокированная стартовая позиция.
	_check(
		navigation.find_path(
			Vector2(112, 112),
			start
		).is_empty(),
		"Запрет недоступной стартовой позиции"
	)

	# Тест 7. Граница мира.
	_check(
		navigation.find_path(
			start,
			Vector2(-32, -32)
		).is_empty(),
		"Защита границ мира"
	)

	# Тест 8. Обход препятствия.
	_blocked_cells.clear()

	for y in range(1, 6):
		_blocked_cells[Vector2i(3, y)] = true

	navigation = _create_navigation()

	path = navigation.find_path(
		Vector2(16, 112),
		Vector2(208, 112)
	)

	_check(
		path.size() > 1
		and path[path.size() - 1] == Vector2(208, 112)
		and _route_is_walkable(
			navigation,
			Vector2(16, 112),
			path
		),
		"Обход препятствия"
	)

	# Тест 9. Нельзя пройти между углами.
	_blocked_cells.clear()
	_blocked_cells[Vector2i(1, 0)] = true
	_blocked_cells[Vector2i(0, 1)] = true

	navigation = _create_navigation()

	_check(
		navigation.find_path(
			Vector2(16, 16),
			Vector2(48, 48)
		).is_empty(),
		"Запрет срезания углов"
	)

	# Тест 10. Полностью разделённые территории.
	_blocked_cells.clear()

	for y in range(7):
		_blocked_cells[Vector2i(3, y)] = true

	navigation = _create_navigation()

	_check(
		navigation.find_path(
			Vector2(16, 112),
			Vector2(208, 112)
		).is_empty(),
		"Обнаружение недостижимой территории"
	)


func _test_integration() -> void:
	var world := WorldGenerator.new().generate(
		128,
		128,
		12345
	)

	var resources := ResourceGenerator.new().generate(
		world
	)

	var registry := CharacterRegistry.new()
	var generator := CharacterGenerator.new(54321)

	var group := generator.generate_starting_group(
		registry,
		world,
		resources,
		8
	)

	if group.is_empty():
		_check(false, "Создание тестового персонажа")
		return

	var character: CharacterData = group[0]

	var manager := PlayerManager.new(registry)

	var player := manager.create_player(
		"Тестовый игрок"
	)

	if not manager.assign_character(
		player.id,
		character.id
	):
		_check(false, "Назначение тестового персонажа")
		return

	var movement := PathMovementSystem.new(
		world,
		registry
	)

	var processor := CommandProcessor.new(
		manager,
		movement
	)

	var queue: ActionQueueSystem = processor.action_queue

	var detour: PackedVector2Array = _find_detour(
		world,
		movement.navigation
	)

	if detour.size() != 2:
		_check(false, "Поиск тестового препятствия")
		return

	var start: Vector2 = detour[0]
	var target: Vector2 = detour[1]

	character.position = start

	var move_command := MovementCommand.new(
		player.id,
		character.id,
		target
	)

	var return_command := MovementCommand.new(
		player.id,
		character.id,
		start,
		MovementCommand.CommandType.MOVE,
		true
	)

	# Тест 11. Назначение реального маршрута.
	_check(
		processor.execute(move_command)
		and movement.is_moving(character.id)
		and movement.get_remaining_path(character.id).size() > 1
		and movement.get_target(character.id) == target,
		"Назначение маршрута персонажу"
	)

	# Тест 12. Добавление следующего действия.
	_check(
		processor.execute(return_command)
		and queue.get_action_count(character.id) == 2,
		"Совместимость с очередью действий"
	)

	# Тест 13. Промежуточная точка
	# не считается завершением действия.
	movement.update(1000.0)
	processor.update()

	_check(
		movement.is_moving(character.id)
		and movement.get_target(character.id) == target
		and queue.get_action_count(character.id) == 2,
		"Сохранение цели на промежуточном участке"
	)

	# Тест 14. Завершение всего маршрута и очереди.
	var second_action_started: bool = false

	for index in range(4096):
		movement.update(1000.0)
		processor.update()

		if movement.is_moving(character.id):
			if movement.get_target(character.id) == start:
				second_action_started = true
		else:
			break

	_check(
		second_action_started
		and not movement.is_moving(character.id)
		and queue.get_action_count(character.id) == 0
		and character.position.distance_to(start) <= 0.1,
		"Выполнение нескольких маршрутов подряд"
	)

	# Тест 15. Остановка.
	queue.cancel(character.id)
	character.position = start

	processor.execute(move_command)
	processor.execute(return_command)

	var stop_command := MovementCommand.new(
		player.id,
		character.id,
		character.position,
		MovementCommand.CommandType.STOP
	)

	_check(
		processor.execute(stop_command)
		and not movement.is_moving(character.id)
		and movement.get_remaining_path(character.id).is_empty()
		and queue.get_action_count(character.id) == 0,
		"Отмена маршрута и очереди"
	)

	# Тест 16. Некорректная команда
	# не сбрасывает действующий маршрут.
	character.position = start

	processor.execute(move_command)
	processor.execute(return_command)

	var invalid_command := MovementCommand.new(
		player.id,
		character.id,
		Vector2(-100, -100)
	)

	_check(
		not processor.execute(invalid_command)
		and movement.get_target(character.id) == target
		and queue.get_action_count(character.id) == 2,
		"Сохранение маршрута при ошибочной команде"
	)

	# Тест 17. Очистка после смерти.
	character.die()

	movement.update(0.1)
	processor.update()

	_check(
		not movement.is_moving(character.id)
		and movement.get_remaining_path(character.id).is_empty()
		and queue.get_action_count(character.id) == 0,
		"Удаление маршрута после смерти персонажа"
	)


# Создаём искусственную тестовую карту 7 x 7.
func _create_navigation() -> PathfindingSystem:
	return PathfindingSystem.new(
		Vector2i(7, 7),
		Callable(self, "_is_test_walkable")
	)


func _is_test_walkable(position: Vector2) -> bool:
	var cell := Vector2i(
		floori(position.x / PathfindingSystem.TILE_SIZE),
		floori(position.y / PathfindingSystem.TILE_SIZE)
	)

	return not _blocked_cells.has(cell)


# Проверяем, что маршрут не проходит
# через заблокированные клетки.
func _route_is_walkable(
	navigation: PathfindingSystem,
	start: Vector2,
	path: PackedVector2Array
) -> bool:
	var previous: Vector2 = start

	for target in path:
		var distance: float = previous.distance_to(target)
		var steps: int = maxi(
			1,
			ceili(distance / 2.0)
		)

		var previous_cell: Vector2i = navigation.position_to_cell(
			previous
		)

		for index in range(1, steps + 1):
			var position: Vector2 = previous.lerp(
				target,
				float(index) / float(steps)
			)

			var cell: Vector2i = navigation.position_to_cell(
				position
			)

			if not navigation.is_cell_walkable(cell):
				return false

			# Проверяем углы при диагональном движении.
			if cell.x != previous_cell.x and cell.y != previous_cell.y:
				if not navigation.is_cell_walkable(
					Vector2i(cell.x, previous_cell.y)
				):
					return false

				if not navigation.is_cell_walkable(
					Vector2i(previous_cell.x, cell.y)
				):
					return false

			previous_cell = cell

		previous = target

	return true


# Ищем в сгенерированном мире препятствие,
# которое можно обойти.
func _find_detour(
	world: WorldData,
	navigation: PathfindingSystem
) -> PackedVector2Array:
	for y in range(world.height):
		var has_start: bool = false
		var has_obstacle: bool = false
		var start := Vector2.ZERO

		for x in range(world.width):
			var cell := Vector2i(x, y)

			if navigation.is_cell_walkable(cell):
				var position: Vector2 = navigation.cell_to_position(
					cell
				)

				if has_start and has_obstacle:
					var path: PackedVector2Array = navigation.find_path(
						start,
						position
					)

					if path.size() > 1:
						return PackedVector2Array([
							start,
							position
						])

				start = position
				has_start = true
				has_obstacle = false

			elif has_start:
				has_obstacle = true

	return PackedVector2Array()


func _check(condition: bool, test_name: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)
