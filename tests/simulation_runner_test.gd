class_name SimulationRunnerTest
extends RefCounted

const STEP: float = SimulationCore.TICK_INTERVAL
const FIRST_TARGET := Vector2(208, 48)
const SECOND_TARGET := Vector2(208, 112)

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0
	_test_order_and_actions()
	_test_rejections()
	_test_pause_and_snapshot()
	_test_commands_during_tick()
	_test_reproducibility()
	_test_time_controls()
	_test_speed_reproducibility()
	_test_overload()
	return failed == 0


func _test_time_controls() -> void:
	var game := Fixture.new()
	_check(not game.runner.is_paused() and game.runner.get_speed() == 1.0,
		"Симуляция стартует на ×1 без паузы")
	for speed: float in [1.0, 2.0, 5.0]:
		game = Fixture.new()
		game.runner.set_speed(speed)
		game.runner.update(0.2)
		_check(game.runner.get_current_tick() == roundi(2.0 * speed),
			"Число тиков соответствует скорости ×%s" % str(speed))

	game = Fixture.new()
	game.runner.enqueue_command(game.move(FIRST_TARGET))
	game.runner.update(STEP * 0.4)
	game.runner.set_paused(true)
	game.runner.enqueue_command(game.move(SECOND_TARGET, true))
	var snapshot: Array = game.snapshot()
	game.runner.set_speed(5.0)
	game.runner.update(99.0)
	_check(game.runner.is_paused() and game.runner.get_speed() == 5.0 and game.snapshot() == snapshot
		and game.trace.is_empty(), "На паузе не обновляются потребности, ИИ, движение и команды")
	game.runner.set_paused(false)
	game.runner.update(STEP * 0.12)
	_check(game.runner.get_current_tick() == 1 and game.runner.get_speed() == 5.0
		and is_equal_approx(game.runner.get_simulation_time(), STEP),
		"Возобновление использует ×5 и сохранённый остаток без времени паузы")
	_check(game.targets() == PackedVector2Array([FIRST_TARGET, SECOND_TARGET])
		and game.results == [[1, true, "", 1], [2, true, "", 1]],
		"Команды до паузы и во время паузы применены на первом тике")


func _test_speed_reproducibility() -> void:
	var baseline := Fixture.new()
	baseline.runner.enqueue_command(baseline.move(FIRST_TARGET))
	baseline.runner.update(1.0)
	baseline.runner.enqueue_command(baseline.move(SECOND_TARGET, true))
	baseline.runner.update(1.0)
	for speed: float in [2.0, 5.0]:
		var game := Fixture.new()
		game.runner.set_speed(speed)
		game.runner.enqueue_command(game.move(FIRST_TARGET))
		game.runner.update(1.0 / speed)
		game.runner.enqueue_command(game.move(SECOND_TARGET, true))
		game.runner.update(1.0 / speed)
		_check(game.snapshot() == baseline.snapshot(),
			"На ×%s одинаковые тики и команды дают то же состояние" % str(speed))

	var game := Fixture.new()
	game.runner.update(STEP * 0.6)
	game.runner.set_speed(2.0)
	game.runner.update(STEP * 0.2)
	_check(game.runner.get_current_tick() == 1,
		"Переключение скорости сохраняет ранее накопленное время")


func _test_overload() -> void:
	var game := Fixture.new()
	game.runner.set_speed(5.0)
	var limit: int = SimulationCore.MAX_TICKS_PER_UPDATE
	game.runner.update(1.0)
	_check(game.runner.get_current_tick() == limit and not game.runner.is_falling_behind(),
		"Разовый длинный кадр ограничен лимитом без предупреждения")
	game.runner.update(0.5)
	_check(game.runner.get_current_tick() == 2 * limit and game.runner.is_falling_behind(),
		"При устойчивом остатке появляется предупреждение")
	game.runner.set_paused(true)
	game.runner.update(5.0)
	_check(not game.runner.is_falling_behind() and game.runner.get_current_tick() == 2 * limit,
		"Пауза скрывает предупреждение и сохраняет накопленные тики")
	game.runner.set_paused(false)
	for update_index in range(2):
		game.runner.update(0.0)
	_check(game.runner.get_current_tick() == 75 and not game.runner.is_falling_behind(),
		"После догоняющих обновлений исполнены все 75 накопленных тиков")


func _test_order_and_actions() -> void:
	var game := Fixture.new()
	var first: int = game.runner.enqueue_command(game.move(FIRST_TARGET))
	var second: int = game.runner.enqueue_command(game.move(SECOND_TARGET, true))
	game.runner.update(STEP * 0.5)
	_check(game.results.is_empty() and not game.movement.is_moving(game.hero.id)
		and game.hero.position == Vector2(48, 48), "Команды не меняют мир до тика")
	game.runner.update(STEP * 0.5)
	_check(game.results == [[first, true, "", 1], [second, true, "", 1]] and second == first + 1,
		"Команды выполняются на одном тике в порядке приёма")
	_check(game.targets() == PackedVector2Array([FIRST_TARGET, SECOND_TARGET])
		and game.hero.position.x > 48.0, "Замена и добавление действуют до движения на тике")
	_check(game.trace == ["command", "command", "needs", "ai", "movement", "actions",
		"result", "result", "tick"], "Порядок всех систем и публикации")

	game.runner.enqueue_command(game.move(Vector2(112, 208)))
	game.runner.update(STEP)
	_check(game.targets() == PackedVector2Array([Vector2(112, 208)]),
		"Обычное движение заменяет существующую очередь")
	game.runner.enqueue_command(game.move(SECOND_TARGET, true))
	game.runner.enqueue_command(game.stop())
	game.runner.update(STEP)
	_check(game.targets().is_empty() and not game.movement.is_moving(game.hero.id),
		"Остановка очищает движение и очередь действий")
	var count: int = game.results.size()
	game.runner.update(STEP * 3)
	_check(game.results.size() == count and game.targets().is_empty(),
		"Выполненные команды не обрабатываются повторно")


func _test_rejections() -> void:
	var game := Fixture.new()
	var foreign := MovementCommand.new(game.player.id, game.other.id, FIRST_TARGET)
	var foreign_sequence: int = game.runner.enqueue_command(foreign)
	var blocked: int = game.runner.enqueue_command(game.move(Vector2(16, 16)))
	game.runner.update(STEP)
	_check(game.results.has([foreign_sequence, false, "Игрок не управляет этим персонажем", 1])
		and not game.movement.is_moving(game.other.id), "Команда чужому персонажу отклоняется")
	_check(game.results.has([blocked, false, "Целевая позиция недоступна", 1])
		and game.targets().is_empty(), "Недоступная цель отклоняется с причиной")

	var dead: int = game.runner.enqueue_command(game.move(FIRST_TARGET))
	game.hero.die()
	game.runner.update(STEP)
	_check(game.results.has([dead, false, "Персонаж мёртв", 2]) and game.targets().is_empty(),
		"Жизнеспособность проверяется в момент исполнения")

	game = Fixture.new()
	var previous_owner: int = game.runner.enqueue_command(game.move(FIRST_TARGET))
	game.players.assign_character(game.player.id, game.replacement.id)
	game.players.assign_character(game.players.get_character_owner(game.other.id), game.hero.id)
	game.runner.update(STEP)
	_check(game.results.has([previous_owner, false, "Игрок не управляет этим персонажем", 1])
		and game.targets().is_empty(), "Смена героя учитывается после приёма команды")
	var unknown: int = game.runner.enqueue_command(
		SimulationCommand.new(game.player.id, game.replacement.id)
	)
	game.runner.update(STEP)
	_check(game.results.has([unknown, false, "Неизвестный тип команды", 2]),
		"Неподдерживаемая команда отклоняется")


func _test_pause_and_snapshot() -> void:
	var game := Fixture.new()
	game.runner.set_paused(true)
	var original := game.move(FIRST_TARGET)
	var sequence: int = game.runner.enqueue_command(original)
	original.target_position = SECOND_TARGET
	original.command_type = MovementCommand.CommandType.STOP
	original.player_id = -1
	original.character_id = game.other.id
	original.append_to_queue = true
	game.runner.update(STEP * 10)
	_check(game.runner.get_current_tick() == 0 and game.targets().is_empty() and game.results.is_empty(),
		"Пауза сохраняет ожидающую команду без изменения мира")
	game.runner.set_paused(false)
	game.runner.update(STEP)
	_check(game.targets() == PackedVector2Array([FIRST_TARGET])
		and game.results == [[sequence, true, "", 1]], "Команда использует снимок данных после паузы")


func _test_commands_during_tick() -> void:
	var game := Fixture.new()
	game.commands.action_queue.queue_changed.connect(game.enqueue_during_action, CONNECT_ONE_SHOT)
	var first: int = game.runner.enqueue_command(game.move(FIRST_TARGET))
	game.runner.update(STEP)
	_check(game.targets() == PackedVector2Array([FIRST_TARGET]) and game.runner.get_current_tick() == 1
		and game.results == [[first, true, "", 1]], "Команда из обработчика не запускает рекурсивный тик")
	game.runner.update(STEP)
	_check(game.targets().is_empty() and game.results.back() == [first + 1, true, "", 2],
		"Команда, принятая при выполнении другой команды, исполняется на следующем тике")

	game = Fixture.new()
	game.needs.on_update = game.enqueue_during_needs
	game.runner.update(STEP)
	_check(game.results.is_empty() and game.targets().is_empty(),
		"Команда из системы откладывается даже при пустом начальном пакете")
	game.runner.update(STEP)
	_check(game.results == [[1, true, "", 2]], "Отложенная системой команда выполняется один раз")

	game = Fixture.new()
	game.runner.tick_completed.connect(game.pause_and_enqueue, CONNECT_ONE_SHOT)
	game.runner.update(STEP * 2)
	_check(game.runner.get_current_tick() == 1 and game.results.is_empty(),
		"Пауза между тиками останавливает догоняющее обновление")
	game.runner.set_paused(false)
	game.runner.update(0.0)
	_check(game.results == [[1, true, "", 2]],
		"Команда из публикации применяется после возобновления накопленного тика")


func _test_reproducibility() -> void:
	var first := Fixture.new()
	var second := Fixture.new()
	for game: Fixture in [first, second]:
		game.runner.enqueue_command(game.move(FIRST_TARGET))
		game.runner.enqueue_command(game.move(SECOND_TARGET, true))
	_advance_pair(first, second)
	for game: Fixture in [first, second]:
		game.runner.enqueue_command(game.stop())
		game.runner.enqueue_command(game.move(SECOND_TARGET))
	_advance_pair(first, second)
	_check(first.snapshot() == second.snapshot() and first.results.size() == 4,
		"Одинаковые команды и границы тиков воспроизводят состояние при разных кадрах")


func _advance_pair(first: Fixture, second: Fixture) -> void:
	for index in range(10):
		first.runner.update(STEP)
	second.runner.update(STEP * 10)


func _check(condition: bool, test_name: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)


class Fixture:
	var hero: CharacterData
	var other: CharacterData
	var replacement: CharacterData
	var player: PlayerData
	var players: PlayerManager
	var movement: TracedMovement
	var needs: TracedNeeds
	var commands: TracedCommands
	var runner: SimulationRunner
	var trace: Array[String] = []
	var results: Array[Array] = []
	var _registry := CharacterRegistry.new()
	var _resources := ResourceData.new(8, 8)

	func _init() -> void:
		var world := WorldData.new(8, 8, 12345)
		world.terrain.fill(WorldData.Terrain.PLAINS)
		world.terrain[0] = WorldData.Terrain.DEEP_WATER
		hero = _registry.create_character()
		hero.position = Vector2(48, 48)
		other = _registry.create_character()
		other.position = Vector2(80, 48)
		replacement = _registry.create_character()
		replacement.position = Vector2(80, 80)
		players = PlayerManager.new(_registry)
		player = players.create_player()
		players.assign_character(player.id, hero.id)
		players.assign_character(players.create_player().id, other.id)
		movement = TracedMovement.new(world, _registry)
		commands = TracedCommands.new(players, movement)
		needs = TracedNeeds.new(_registry, movement, world.world_seed)
		var behavior := TracedBehavior.new(
			world, _resources, _registry, players, movement, commands.action_queue, world.world_seed
		)
		movement.trace = trace
		commands.trace = trace
		needs.trace = trace
		behavior.trace = trace
		runner = SimulationRunner.new(commands, needs, behavior)
		runner.command_resolved.connect(_on_result)
		runner.tick_completed.connect(_on_tick)

	func move(target: Vector2, append: bool = false) -> MovementCommand:
		return MovementCommand.new(player.id, hero.id, target, MovementCommand.CommandType.MOVE, append)

	func stop() -> MovementCommand:
		return MovementCommand.new(player.id, hero.id, Vector2.ZERO, MovementCommand.CommandType.STOP)

	func targets() -> PackedVector2Array:
		return commands.action_queue.get_queued_targets(hero.id)

	func enqueue_during_action(_character_id: int) -> void:
		runner.enqueue_command(stop())
		runner.update(SimulationCore.TICK_INTERVAL)

	func enqueue_during_needs() -> void:
		runner.enqueue_command(move(FIRST_TARGET))
		needs.on_update = Callable()

	func pause_and_enqueue(_tick: int) -> void:
		runner.set_paused(true)
		runner.enqueue_command(move(FIRST_TARGET))

	func snapshot() -> Array:
		var characters: Array[Array] = []
		for character in _registry.get_living_characters():
			var values: Array[float] = []
			for index in range(CharacterNeeds.NEED_COUNT):
				values.append(character.needs.get_value(index))
			characters.append([character.id, character.position, character.activity, values,
				movement.get_remaining_path(character.id)])
		return [runner.get_current_tick(), characters, targets(), _resources.amounts, results]

	func _on_result(sequence: int, _player_id: int, accepted: bool, reason: String, tick: int) -> void:
		trace.append("result")
		results.append([sequence, accepted, reason, tick])

	func _on_tick(_tick: int) -> void:
		trace.append("tick")


class TracedCommands extends CommandProcessor:
	var trace: Array[String]

	func execute(command: SimulationCommand) -> bool:
		trace.append("command")
		return super.execute(command)

	func update() -> void:
		trace.append("actions")
		super.update()


class TracedMovement extends PathMovementSystem:
	var trace: Array[String]

	func update(delta: float) -> void:
		trace.append("movement")
		super.update(delta)


class TracedNeeds extends NeedsSystem:
	var trace: Array[String]
	var on_update: Callable

	func update(delta: float) -> void:
		trace.append("needs")
		if on_update.is_valid():
			on_update.call()
		super.update(delta)


class TracedBehavior extends NpcBehaviorSystem:
	var trace: Array[String]

	func update(delta: float, tick: int = -1) -> void:
		trace.append("ai")
		super.update(delta, tick)
