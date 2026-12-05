class_name ActionQueueSystemTest
extends RefCounted

var passed: int = 0
var failed: int = 0

var movement: MovementSystem
var processor: CommandProcessor
var queue: ActionQueueSystem

var character: CharacterData
var other: CharacterData
var player: PlayerData

var points: PackedVector2Array


func run() -> bool:
	passed = 0
	failed = 0

	print("")
	print("=== CTRL-002: ТЕСТЫ ОЧЕРЕДИ ДЕЙСТВИЙ ===")

	var world := WorldGenerator.new().generate(128, 128, 12345)
	var resources := ResourceGenerator.new().generate(world)
	var registry := CharacterRegistry.new()

	var generator := CharacterGenerator.new(54321)

	var group := generator.generate_starting_group(
		registry,
		world,
		resources,
		8
	)

	if group.size() < 2:
		push_error("Не удалось создать тестовых персонажей")
		return false

	character = group[0]
	other = group[1]

	var manager := PlayerManager.new(registry)
	player = manager.create_player("Тестовый игрок")

	if not manager.assign_character(player.id, character.id):
		push_error("Не удалось назначить тестового персонажа")
		return false

	movement = MovementSystem.new(world, registry)
	processor = CommandProcessor.new(manager, movement)
	queue = processor.action_queue

	points = _find_test_route(world)

	if points.size() != 4:
		push_error("Не найден тестовый маршрут")
		return false

	_reset()

	# Тест 1. Добавление действия при пустой очереди.
	_check(
		_send_move(points[1], true)
		and movement.is_moving(character.id)
		and queue.get_action_count(character.id) == 1,
		"Добавление первого действия"
	)

	# Тест 2. Добавление второй цели.
	_check(
		_send_move(points[2], true)
		and queue.get_action_count(character.id) == 2,
		"Добавление второй цели"
	)

	# Тест 3. Добавление третьей цели.
	_check(
		_send_move(points[3], true)
		and queue.get_action_count(character.id) == 3,
		"Добавление третьей цели"
	)

	# Тест 4. Правильный порядок целей.
	var targets: PackedVector2Array = queue.get_queued_targets(
		character.id
	)

	_check(
		targets.size() == 3
		and targets[0] == points[1]
		and targets[1] == points[2]
		and targets[2] == points[3],
		"Сохранение порядка действий"
	)

	# Тест 5. Переход ко второй цели.
	_tick()

	_check(
		character.position.distance_to(points[1]) < 0.1
		and movement.get_target(character.id) == points[2]
		and queue.get_action_count(character.id) == 2,
		"Переход ко второй цели"
	)

	# Тест 6. Переход к третьей цели.
	_tick()

	_check(
		character.position.distance_to(points[2]) < 0.1
		and movement.get_target(character.id) == points[3]
		and queue.get_action_count(character.id) == 1,
		"Переход к третьей цели"
	)

	# Тест 7. Завершение очереди.
	_tick()

	_check(
		character.position.distance_to(points[3]) < 0.1
		and not movement.is_moving(character.id)
		and queue.get_action_count(character.id) == 0,
		"Завершение всех действий"
	)

	# Тест 8. Замена очереди новой командой.
	_reset()
	_send_move(points[1], false)
	_send_move(points[2], true)

	_check(
		_send_move(points[3], false)
		and movement.get_target(character.id) == points[3]
		and queue.get_action_count(character.id) == 1,
		"Замена очереди"
	)

	# Тест 9. Недоступная цель не разрушает очередь.
	_reset()
	_send_move(points[1], false)
	_send_move(points[2], true)

	var invalid_target := Vector2(-100.0, -100.0)

	var invalid_append: bool = _send_move(invalid_target, true)
	var invalid_replace: bool = _send_move(invalid_target, false)

	_check(
		not invalid_append
		and not invalid_replace
		and queue.get_action_count(character.id) == 2
		and movement.get_target(character.id) == points[1],
		"Защита очереди от недоступных целей"
	)

	# Тест 10. Остановка.
	var stop_command := MovementCommand.new(
		player.id,
		character.id,
		character.position,
		MovementCommand.CommandType.STOP
	)

	_check(
		processor.execute(stop_command)
		and not movement.is_moving(character.id)
		and queue.get_action_count(character.id) == 0,
		"Остановка и очистка очереди"
	)

	# Тест 11. Ограничение размера очереди.
	_reset()

	var all_added: bool = true

	for index in range(ActionQueueSystem.MAX_ACTIONS):
		if not _send_move(points[1], true):
			all_added = false

	_check(
		all_added
		and not _send_move(points[2], true)
		and queue.get_action_count(character.id) == ActionQueueSystem.MAX_ACTIONS,
		"Ограничение размера очереди"
	)

	# Тест 12. Запрет управления чужим персонажем.
	var foreign_command := MovementCommand.new(
		player.id,
		other.id,
		points[2],
		MovementCommand.CommandType.MOVE,
		true
	)

	_check(
		not processor.execute(foreign_command)
		and queue.get_action_count(other.id) == 0,
		"Запрет команд чужому персонажу"
	)

	# Тест 13. Очистка очереди при препятствии.
	_reset()

	var blocked_route: PackedVector2Array = _find_blocked_route(world)

	if blocked_route.size() == 2:
		character.position = blocked_route[0]

		var route_started: bool = _send_move(
			blocked_route[1],
			false
		)

		var pending_added: bool = _send_move(points[1], true)

		movement.update(1000.0)
		processor.update()

		_check(
			route_started
			and pending_added
			and not movement.is_moving(character.id)
			and queue.get_action_count(character.id) == 0
			and character.position.distance_to(blocked_route[1]) > 0.1,
			"Очистка очереди при препятствии"
		)
	else:
		_check(false, "Не найден маршрут с препятствием")

	# Тест 14. Очистка очереди после смерти.
	_reset()
	_send_move(points[1], false)
	_send_move(points[2], true)

	character.die()
	_tick()

	_check(
		not movement.is_moving(character.id)
		and queue.get_action_count(character.id) == 0,
		"Очистка очереди после смерти"
	)

	print("")
	print("Пройдено: ", passed)
	print("Провалено: ", failed)
	print("========================================")
	print("")

	return failed == 0


func _send_move(target: Vector2, append: bool) -> bool:
	var command := MovementCommand.new(
		player.id,
		character.id,
		target,
		MovementCommand.CommandType.MOVE,
		append
	)

	return processor.execute(command)


func _reset() -> void:
	queue.cancel(character.id)
	character.position = points[0]


func _tick() -> void:
	movement.update(10.0)
	processor.update()


func _check(condition: bool, test_name: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)


# Ищем четыре соседние проходимые клетки.
func _find_test_route(world: WorldData) -> PackedVector2Array:
	for y in range(world.height):
		var result := PackedVector2Array()

		for x in range(world.width):
			var position := _cell_center(x, y)

			if movement.is_position_walkable(position):
				result.append(position)

				if result.size() == 4:
					return result
			else:
				result.clear()

	return PackedVector2Array()


# Ищем две проходимые точки,
# между которыми есть препятствие.
func _find_blocked_route(
	world: WorldData
) -> PackedVector2Array:
	for y in range(world.height):
		var has_start: bool = false
		var has_obstacle: bool = false
		var start_position := Vector2.ZERO

		for x in range(world.width):
			var position := _cell_center(x, y)

			if movement.is_position_walkable(position):
				if has_start and has_obstacle:
					return PackedVector2Array([
						start_position,
						position
					])

				start_position = position
				has_start = true
				has_obstacle = false
			elif has_start:
				has_obstacle = true

	return PackedVector2Array()


func _cell_center(x: int, y: int) -> Vector2:
	return Vector2(
		(float(x) + 0.5) * MovementSystem.TILE_SIZE,
		(float(y) + 0.5) * MovementSystem.TILE_SIZE
	)
