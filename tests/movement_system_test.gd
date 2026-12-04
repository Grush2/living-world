
class_name MovementSystemTest
extends RefCounted

var _passed: int = 0
var _failed: int = 0


func run() -> bool:

	_passed = 0
	_failed = 0

	print("")
	print("=== CTRL-001: ТЕСТЫ ДВИЖЕНИЯ ===")

	# Создаём тестовый мир
	var world := WorldData.new(16, 16, 12345)

	world.terrain.fill(
		WorldData.Terrain.PLAINS
	)

	# Создаём вертикальную полосу воды
	for y in range(world.height):

		world.terrain[
			world.get_index(5, y)
		] = WorldData.Terrain.DEEP_WATER

	# Создаём непроходимое высокогорье
	world.terrain[
		world.get_index(2, 2)
	] = WorldData.Terrain.HIGH_MOUNTAINS

	var registry := CharacterRegistry.new()

	var character := registry.create_character()

	var other_character := registry.create_character()

	character.position = Vector2(48, 48)

	other_character.position = Vector2(48, 80)

	var manager := PlayerManager.new(registry)

	var player := manager.create_player(
		"Тестовый игрок"
	)

	manager.assign_character(
		player.id,
		character.id
	)

	var movement := MovementSystem.new(
		world,
		registry
	)

	var processor := CommandProcessor.new(
		manager,
		movement
	)

	# Тест 1
	_check(
		movement.is_position_walkable(
			Vector2(48, 48)
		),
		"Равнина проходима"
	)

	# Тест 2
	_check(
		not movement.is_position_walkable(
			Vector2(176, 48)
		),
		"Глубокая вода непроходима"
	)

	# Тест 3
	_check(
		not movement.is_position_walkable(
			Vector2(80, 80)
		),
		"Высокогорье непроходимо"
	)

	# Тест 4
	_check(
		not movement.is_position_walkable(
			Vector2(-10, -10)
		),
		"Выход за границы мира запрещён"
	)

	# Тест 5
	_check(
		not movement.is_moving(character.id),
		"Отсутствие начального движения"
	)

	# Тест 6
	_check(
		processor.execute(
			MovementCommand.new(
				player.id,
				character.id,
				Vector2(112, 48)
			)
		),
		"Принятие корректной команды"
	)

	# Тест 7
	_check(
		movement.is_moving(character.id)
		and character.activity == CharacterData.Activity.MOVING,
		"Переход в состояние движения"
	)

	# Тест 8
	var original_position: Vector2 = (
		character.position
	)

	movement.update(0.1)

	_check(
		character.position.x > original_position.x,
		"Изменение координат персонажа"
	)

	# Тест 9
	_check(
		other_character.position == Vector2(48, 80),
		"Другие жители не перемещаются"
	)

	# Тест 10
	for i in range(20):

		movement.update(0.1)

	_check(
		character.position.is_equal_approx(
			Vector2(112, 48)
		),
		"Достижение целевой позиции"
	)

	# Тест 11
	_check(
		not movement.is_moving(character.id)
		and character.activity == CharacterData.Activity.IDLE,
		"Автоматическая остановка у цели"
	)

	# Тест 12
	_check(
		not processor.execute(
			MovementCommand.new(
				player.id,
				other_character.id,
				Vector2(112, 80)
			)
		),
		"Запрет управления чужим персонажем"
	)

	# Тест 13
	_check(
		not processor.execute(
			MovementCommand.new(
				player.id,
				character.id,
				Vector2(176, 48)
			)
		),
		"Запрет назначения цели в воде"
	)

	# Тест 14
	_check(
		not processor.execute(
			MovementCommand.new(
				9999,
				character.id,
				Vector2(48, 48)
			)
		),
		"Запрет команды неизвестного игрока"
	)

	# Тест 15
	processor.execute(
		MovementCommand.new(
			player.id,
			character.id,
			Vector2(48, 48)
		)
	)

	processor.execute(
		MovementCommand.new(
			player.id,
			character.id,
			Vector2(144, 48)
		)
	)

	_check(
		movement.get_target(character.id)
		== Vector2(144, 48),
		"Замена предыдущей цели"
	)

	# Тест 16
	_check(
		processor.execute(
			MovementCommand.new(
				player.id,
				character.id,
				character.position,
				MovementCommand.CommandType.STOP
			)
		)
		and not movement.is_moving(character.id),
		"Принудительная остановка"
	)

	# Тест 17
	processor.execute(
		MovementCommand.new(
			player.id,
			character.id,
			Vector2(240, 48)
		)
	)

	for i in range(30):

		movement.update(0.1)

	_check(
		character.position.x < 160.0
		and not movement.is_moving(character.id),
		"Остановка перед водным препятствием"
	)

	# Тест 18
	character.position = Vector2(48, 48)

	character.attributes.set_value(
		CharacterAttributes.Attribute.AGILITY,
		10.0
	)

	var normal_speed: float = (
		movement.get_movement_speed(character)
	)

	character.attributes.set_value(
		CharacterAttributes.Attribute.AGILITY,
		30.0
	)

	_check(
		movement.get_movement_speed(character)
		> normal_speed,
		"Ловкость влияет на скорость"
	)

	# Тест 19
	movement.set_target(
		character.id,
		Vector2(112, 48)
	)

	character.die()

	movement.update(0.1)

	_check(
		not movement.is_moving(character.id)
		and character.activity == CharacterData.Activity.DEAD,
		"Прекращение движения после смерти"
	)

	# Тест 20
	_check(
		not processor.execute(
			MovementCommand.new(
				player.id,
				character.id,
				Vector2(112, 48)
			)
		),
		"Запрет управления мёртвым персонажем"
	)

	print("-----------------------------")
	print("Пройдено: ", _passed)
	print("Провалено: ", _failed)
	print("=============================")
	print("")

	return _failed == 0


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
