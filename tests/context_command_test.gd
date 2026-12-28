class_name ContextCommandTest
extends RefCounted

var passed: int
var failed: int


func run() -> bool:
	print("\n=== CTRL-005: КОНТЕКСТНЫЕ КОМАНДЫ ===")
	_test_physical_bindings()
	_test_visual_interpolation()
	_test_follow_primary()
	_test_repeat_destination()
	_test_change_destination()
	var game: SavedSimulation = WaterSurvivalTest.new()._fixture()
	var hero: CharacterData = game.players.get_controlled_character(game.local_player.id)
	var controller := PlayerController.new()
	controller.player_manager = game.players
	controller.player_id = game.local_player.id
	controller.simulation = game.runner
	controller.action_queue = game.commands.action_queue
	controller.movement_system = game.movement
	var source := Vector2i(12, 2)
	var target: Vector2 = GatherSystem.cell_center(source)
	var results: Array[Array] = []
	SaveGameTest.new()._record_results(game, results)
	controller._request_primary(target + Vector2(12, -9), false)
	var command: SimulationCommand = game.runner._pending[0].command
	_check(command is MovementCommand and command.character_id == hero.id,
		"Основное действие на древесине отправляет движение героя")
	_step(game)
	_check(game.movement.get_target(hero.id) == target, "Клик ближе к краю клетки направляет героя в центр")
	controller._request_primary(GatherSystem.cell_center(WaterSurvivalTest.FRESH), true)
	command = game.runner._pending[0].command
	_check(command is DrinkCommand and command.append_to_queue, "Shift добавляет питьё по пресной воде")
	_step(game)
	_check(game.commands.action_queue.get_action_count(hero.id) == 2, "Питьё добавлено после движения")
	for cell: Vector2i in [WaterSurvivalTest.SALT, WaterSurvivalTest.SEALED]:
		controller._request_primary(GatherSystem.cell_center(cell), false)
		_step(game)
		_check(not results[-1][2], "Вода без пригодного берега отклонена для клетки %s" % str(cell))
		_check(game.movement.get_target(hero.id) == target and game.commands.action_queue.get_action_count(hero.id) == 2,
			"Отказ сохраняет маршрут и очередь для клетки %s" % str(cell))
	_check("Солёная" in results[-2][3] and "маршрута" in results[-1][3], "Отказы объясняют причину")

	game.runner.set_paused(true)
	game.runner.set_speed(5.0)
	controller._request_primary(GatherSystem.cell_center(WaterSurvivalTest.FRESH), false)
	game.runner.update(1.0)
	_check(game.movement.get_target(hero.id) == target and game.runner._pending.size() == 1,
		"На паузе контекстное действие остаётся входящей командой")
	var codec := SimulationSnapshot.new()
	var snapshot: Dictionary = codec.capture(game)
	var loaded: SavedSimulation = codec.restore(snapshot)
	_check(snapshot.get("schema_version") == SimulationSnapshot.SCHEMA_VERSION and loaded != null
		and loaded.commands.action_queue.get_action_count(hero.id) == 2
		and loaded.runner._pending[0].command is DrinkCommand,
		"Текущая схема восстанавливает очередь и ожидающее питьё")
	if loaded != null:
		loaded.runner.set_paused(false)
		var before: int = loaded.runner.get_current_tick()
		loaded.runner.update(0.1)
		var drink: CharacterAction = loaded.commands.action_queue.get_recovery_action(hero.id)
		_check(loaded.runner.get_current_tick() == before + 5 and drink != null
			and drink.action_type == CharacterAction.ActionType.DRINK, "На ×5 герой начинает подход к пресной воде")
	controller._stop_movement()
	game.runner.set_paused(false)
	game.runner.update(0.1)
	_check(game.commands.action_queue.get_action_count(hero.id) == 0, "S отменяет очередь вместе с питьём")
	controller.free()
	return failed == 0


func _test_change_destination() -> void:
	var game := GatherSystemTest.Fixture.new()
	var next := GatherSystem.cell_center(Vector2i(2, 1))
	game.move(Vector2i(5, 1))
	game.step()
	var forward := true
	for tick in range(12):
		var before := game.hero.position
		game.move(Vector2i(2, 3 + tick % 2))
		game.step()
		forward = forward and game.hero.position.x > before.x and game.hero.position.y == next.y
		if game.hero.position == next:
			break
	_check(forward and game.hero.position == next, "При смене цели каждый тик герой завершает начатый шаг")
	game.step()
	_check(game.hero.position.x == next.x and game.hero.position.y > next.y,
		"Герой поворачивает в соседней клетке до старой точки поворота")
	var diagonal := GatherSystemTest.Fixture.new()
	diagonal.move(Vector2i(4, 4))
	diagonal.step()
	diagonal.move(Vector2i(4, 2))
	_check(diagonal.hero.position.x > GatherSystem.cell_center(GatherSystemTest.HOME).x,
		"Начато движение по диагонали")
	diagonal.step()
	_check(diagonal.movement.get_remaining_path(diagonal.hero.id)[0] == GatherSystem.cell_center(Vector2i(2, 2)),
		"При смене цели на диагонали сохраняется следующий центр")


func _test_repeat_destination() -> void:
	var game := GatherSystemTest.Fixture.new()
	var target := GatherSystem.cell_center(GatherSystemTest.SOURCE)
	var previous := game.hero.position
	var forward := true
	var starts: Array[int] = []
	game.movement.movement_started.connect(func(id: int) -> void: starts.append(id))
	for tick in range(40):
		game.move(GatherSystemTest.SOURCE)
		game.step()
		forward = forward and game.hero.position.x > previous.x
		previous = game.hero.position
		if previous == target:
			break
	_check(forward and previous == target, "Непрерывные клики по одной цели ведут вперёд до центра клетки")
	_check(starts.size() == 1, "Повтор команды не перезапускает активный маршрут")


func _test_follow_primary() -> void:
	var game: SavedSimulation = WaterSurvivalTest.new()._fixture()
	var controller := PlayerController.new()
	controller.player_manager = game.players
	controller.player_id = game.local_player.id
	controller.simulation = game.runner
	controller.action_queue = game.commands.action_queue
	controller.movement_system = game.movement
	controller.follow_controls = true
	var source := Vector2i(12, 2)
	var center := GatherSystem.cell_center(source)
	var wood := ResourceData.ResourceType.WOOD
	controller._request_primary(center, false)
	_check(game.runner._pending.back().command is MovementCommand,
		"ЛКМ на клетке с несколькими действиями по умолчанию перемещает")
	controller._menu_cell = source
	controller._on_menu_selected(wood)
	controller._request_primary(center, true)
	var remembered: SimulationCommand = game.runner._pending.back().command
	_check(remembered is GatherCommand and remembered.append_to_queue,
		"ЛКМ повторяет выбранный сбор, Shift добавляет его в очередь")
	controller._request_primary(GatherSystem.cell_center(WaterSurvivalTest.FRESH), false)
	_check(game.runner._pending.back().command is DrinkCommand,
		"На воде ЛКМ выбирает единственное доступное действие")
	controller.follow_controls = false
	controller._request_primary(center, false)
	_check(game.runner._pending.back().command is MovementCommand,
		"Выход из игрового управления возвращает прежнее основное действие")
	controller.free()


func _test_visual_interpolation() -> void:
	var registry := CharacterRegistry.new()
	var hero := registry.create_character()
	var renderer := CharacterRenderer.new()
	renderer.setup(registry)
	renderer.sample_simulation_positions()
	hero.position = Vector2(6, 8)
	renderer.sample_simulation_positions()
	renderer.set_visual_fraction(0.5)
	_check(renderer.visual_position(hero) == Vector2(3, 4) and hero.position == Vector2(6, 8),
		"Между тиками видна промежуточная позиция, симуляция сохраняет свою")
	renderer.sample_simulation_positions()
	_check(renderer.visual_position(hero) == hero.position and renderer.visual_segment(hero.id) == Vector2.ZERO,
		"Отображение останавливается после последнего участка пути")
	renderer.free()


func _test_physical_bindings() -> void:
	for action: StringName in [&"world_context_menu", &"world_stop"]:
		var physical: Key = KEY_E if action == &"world_context_menu" else KEY_S
		var binding: InputEventKey = InputMap.action_get_events(action)[0]
		_check(binding.physical_keycode == physical and binding.keycode == KEY_NONE,
			"InputMap привязывает %s к физической клавише" % action)
		var event := InputEventKey.new()
		event.pressed = true
		event.physical_keycode = physical
		event.keycode = (0x423 if physical == KEY_E else 0x42B) as Key
		event.unicode = 0x443 if physical == KEY_E else 0x44B
		_check(event.is_action_pressed(action), "Кириллический логический код не меняет действие %s" % action)
		event.shift_pressed = true
		_check(event.is_action_pressed(action), "Shift распознаётся вместе с физической клавишей %s" % action)
		event.keycode = physical
		event.physical_keycode = KEY_PAUSE
		_check(not event.is_action_pressed(action) and PlayerController.is_keyboard_action_pressed(event, action),
			"Виртуальная клавиша Windows распознаётся без корректного скан-кода %s" % action)
		event.physical_keycode = KEY_NONE
		_check(PlayerController.is_keyboard_action_pressed(event, action), "Распознаётся событие без скан-кода %s" % action)
		event.physical_keycode = KEY_A
		_check(not PlayerController.is_keyboard_action_pressed(event, action), "Другой физический код сохраняет приоритет %s" % action)


func _step(game: SavedSimulation) -> void:
	game.runner.update(SimulationCore.TICK_INTERVAL)


func _check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", message)
	else:
		failed += 1
		push_error("[FAIL] " + message)
