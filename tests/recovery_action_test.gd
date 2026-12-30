class_name RecoveryActionTest
extends RefCounted

const FOOD: int = RecoveryActionSystem.FOOD
const EAT: int = CharacterAction.ActionType.EAT
const REST: int = CharacterAction.ActionType.REST
const SATIETY: int = CharacterNeeds.Need.SATIETY
const ENERGY: int = CharacterNeeds.Need.ENERGY
const STEP: float = SimulationCore.TICK_INTERVAL

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0
	_test_food_and_rejection()
	_test_eat_until_full()
	_test_rest_and_queue()
	_test_pacing_and_npcs()
	_test_save_and_legacy()
	return failed == 0


func _test_eat_until_full() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var hero := _hero(game)
	hero.inventory.add(FOOD, 5.0)
	hero.needs.set_value(SATIETY, 20.0)
	_request(game, EAT)
	_step(game, 60)
	_check(hero.needs.get_value(SATIETY) == 100.0 and hero.activity == CharacterData.Activity.IDLE
		and _near(hero.inventory.get_amount(FOOD), 2.125),
		"Одна команда еды насыщает и оставляет неиспользованные порции")


func _test_food_and_rejection() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var hero: CharacterData = _hero(game)
	var results: Array[String] = []
	_observe_results(game, results)
	hero.inventory.add(FOOD, 1.25)
	hero.needs.set_value(SATIETY, 20.0)
	_request(game, EAT)
	_step(game, 19)
	_check(hero.inventory.get_amount(FOOD) == 1.375 and hero.activity == CharacterData.Activity.EATING
		and hero.needs.get_value(SATIETY) < 20.0, "Порция остаётся в инвентаре до окончания приёма пищи")
	_step(game, 1)
	var cost := CharacterNeeds.HUNGER_RATE * 2.0
	_check(hero.inventory.get_amount(FOOD) == 0.375 and _near(hero.needs.get_value(SATIETY), 55.0 - cost)
		and results == [""], "Герой съедает одну единицу и получает 35 пунктов сытости с учётом расхода")
	hero.needs.set_value(SATIETY, 20.0)
	_request(game, EAT)
	_step(game, 20)
	_check(hero.inventory.is_empty() and _near(hero.needs.get_value(SATIETY), 20.0 + 0.375 * 35.0 - cost),
		"Дробная порция восстанавливает сытость пропорционально")

	_move(game, Vector2i(12, 1))
	_request(game, REST, true)
	_request(game, EAT)
	_step(game, 1)
	_check(results.back() == "Нет съедобных растений" and game.movement.is_moving(hero.id)
		and game.commands.action_queue.get_action_count(hero.id) == 2,
		"Отказ без пищи сохраняет текущий маршрут и очередь")

	game = SaveGameTest.new()._fixture()
	hero = _hero(game)
	hero.needs.set_value(SATIETY, 10.0)
	_request(game, EAT)
	_step(game, 5)
	_stop(game, hero)
	_step(game, 25)
	_check(hero.inventory.get_amount(FOOD) == 0.125 and hero.needs.get_value(SATIETY) < 10.0
		and hero.activity != CharacterData.Activity.EATING, "S отменяет еду до списания и восстановления")

	_request(game, EAT)
	_step(game, 5)
	hero.inventory.remove(FOOD, 0.125)
	var before: float = hero.needs.get_value(SATIETY)
	_step(game, 20)
	_check(hero.needs.get_value(SATIETY) <= before and game.commands.action_queue.get_action_count(hero.id) == 0,
		"Исчезнувшая во время еды порция не восстанавливает сытость")

	game = SaveGameTest.new()._fixture()
	hero = _hero(game)
	hero.inventory.add(FOOD, 1.0)
	hero.needs.set_value(SATIETY, 95.0)
	_request(game, EAT)
	_step(game, 20)
	_check(hero.needs.get_value(SATIETY) == 100.0 and hero.inventory.get_amount(FOOD) == 0.125,
		"Сытость ограничена сотней, снимается только одна порция")


func _test_rest_and_queue() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var hero: CharacterData = _hero(game)
	hero.needs.set_value(ENERGY, 10.0)
	_move(game, Vector2i(12, 1))
	_step(game, 3)
	var before: Vector2 = hero.position
	_request(game, REST)
	_step(game, 47)
	_check(hero.position == before and hero.activity == CharacterData.Activity.SLEEPING
		and _near(hero.needs.get_value(ENERGY), 10.0 + 32.0 - 5.0 * CharacterNeeds.FATIGUE_IDLE_RATE),
		"Отдых останавливает движение и восстанавливает бодрость порциями")
	_step(game, 3)
	_check(hero.activity == CharacterData.Activity.SLEEPING and _near(hero.needs.get_value(ENERGY), 50.0 - 5.0 * CharacterNeeds.FATIGUE_IDLE_RATE),
		"Отдых продолжается после первых пяти секунд")
	_step(game, 70)
	_check(hero.activity == CharacterData.Activity.IDLE and hero.needs.get_value(ENERGY) == 100.0,
		"Длительный отдых завершается при 100% бодрости")
	_request(game, REST)
	_step(game, 4)
	_stop(game, hero)
	var energy_before: float = hero.needs.get_value(ENERGY)
	_step(game, 16)
	_check(hero.activity == CharacterData.Activity.IDLE and hero.needs.get_value(ENERGY) < energy_before,
		"После отмены отдыха новые порции бодрости не начисляются")

	game = SaveGameTest.new()._fixture()
	hero = _hero(game)
	hero.needs.set_value(SATIETY, 20.0)
	hero.needs.set_value(ENERGY, 10.0)
	var seen: Array[int] = []
	game.runner.tick_completed.connect(func(_tick: int) -> void:
		if seen.is_empty() or seen[-1] != hero.activity:
			seen.append(hero.activity)
	)
	_move(game, Vector2i(12, 1))
	game.runner.enqueue_command(GatherCommand.new(game.local_player.id, hero.id, Vector2i(12, 2),
		ResourceData.ResourceType.WOOD, true))
	_request(game, EAT, true)
	_request(game, REST, true)
	_move(game, Vector2i(12, 3), true)
	_step(game, 1)
	_check(game.commands.action_queue.get_action_count(hero.id) == 5
		and game.commands.action_queue.get_queued_targets(hero.id).size() == 3,
		"Питание и отдых входят в смешанную очередь, но не рисуют ложные цели")
	for tick in range(400):
		if game.commands.action_queue.get_action_count(hero.id) == 0:
			break
		_step(game, 1)
	_check(seen.has(CharacterData.Activity.EATING) and seen.has(CharacterData.Activity.SLEEPING)
		and seen.find(CharacterData.Activity.EATING) < seen.find(CharacterData.Activity.SLEEPING)
		and hero.position == GatherSystem.cell_center(Vector2i(12, 3))
		and hero.inventory.get_amount(ResourceData.ResourceType.WOOD) == 1.0
		and hero.inventory.get_amount(FOOD) == 0.0, "Смешанная очередь выполняет сбор, еду и отдых по порядку")


func _test_pacing_and_npcs() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var hero: CharacterData = _hero(game)
	hero.needs.set_value(SATIETY, 5.0)
	var npc: CharacterData = game.registry.get_character(hero.id + 2)
	var results: Array[String] = []
	_observe_results(game, results)
	game.runner.enqueue_command(RecoveryCommand.new(game.local_player.id, npc.id, REST))
	_step(game, 21)
	_check(results == ["Игрок не управляет этим персонажем"], "Игрок не может приказать отдыхать чужому NPC")
	_check(hero.inventory.get_amount(FOOD) == 0.125 and hero.activity == CharacterData.Activity.IDLE,
		"Голодный герой сам не расходует личную пищу")
	_check(npc.inventory.get_amount(FOOD) == 0.0 and npc.needs.get_value(SATIETY) > 12.0,
		"NPC по-прежнему ест автономно")

	var baseline: String = ""
	var baseline_accumulator: float = 0.0
	for speed: float in [1.0, 2.0, 5.0]:
		game = SaveGameTest.new()._fixture()
		hero = _hero(game)
		game.runner.set_paused(true)
		_request(game, EAT)
		game.runner.update(10.0)
		_check(game.runner.get_current_tick() == 0 and hero.inventory.get_amount(FOOD) == 0.125,
			"Команда питания ждёт снятия паузы на ×%d" % int(speed))
		game.runner.set_speed(speed)
		game.runner.set_paused(false)
		for frame in range(int(10.0 / speed)):
			game.runner.update(STEP)
		var remaining: float = game.commands.action_queue.get_recovery_action(hero.id).remaining
		game.runner.set_paused(true)
		game.runner.update(5.0)
		_check(game.commands.action_queue.get_recovery_action(hero.id).remaining == remaining,
			"Пауза замораживает начатую еду на ×%d" % int(speed))
		game.runner.set_paused(false)
		for frame in range(int(50.0 / speed)):
			game.runner.update(STEP)
		game.runner.set_speed(1.0)
		var data: Dictionary = SimulationSnapshot.new().capture(game)
		var accumulator: float = data["runtime"]["clock"]["accumulator"]
		# Группировка тиков по кадрам даёт субтиковую погрешность double.
		data["runtime"]["clock"].erase("accumulator")
		var snapshot: String = JSON.stringify(data, "", true, true)
		if baseline.is_empty():
			baseline = snapshot
			baseline_accumulator = accumulator
		_check(snapshot == baseline and absf(accumulator - baseline_accumulator) <= SimulationCore.TICK_ROUNDING_TOLERANCE,
			"Одинаковые тики питания и ИИ дают то же состояние на ×%d" % int(speed))


func _test_save_and_legacy() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var hero: CharacterData = _hero(game)
	var helper: PlayerData = game.players.get_player(game.local_player.id + 1)
	var worker: CharacterData = game.players.get_controlled_character(helper.id)
	worker.needs.set_value(ENERGY, 10.0)
	_request(game, EAT)
	game.runner.enqueue_command(RecoveryCommand.new(helper.id, worker.id, REST))
	_step(game, 13)
	game.runner.set_paused(true)
	_request(game, REST, true)
	var path: String = OS.get_environment("TEMP")
	if path.is_empty():
		path = OS.get_environment("TMPDIR")
	if path.is_empty():
		path = "user://"
	path = path.path_join("living-world-recovery-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	var slot := SaveSlot.new(path)
	var saved: bool = slot.save(game)
	var loaded: SavedSimulation = slot.load_game() if saved else null
	_check(loaded != null, "Файл сохраняет начатые еду, отдых и входящую команду: " + slot.error)
	if loaded != null:
		_check(_snapshot(loaded) == _snapshot(game), "Таймеры и команда ожидания восстанавливаются точно")
		for current: SavedSimulation in [game, loaded]:
			current.runner.set_paused(false)
			_step(current, 70)
		_check(_snapshot(loaded) == _snapshot(game) and _hero(loaded).inventory.is_empty(),
			"После загрузки порция списывается один раз, отдых продолжается")
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)

	game = SaveGameTest.new()._fixture()
	_step(game, 13)
	var codec := SimulationSnapshot.new()
	var legacy: Dictionary = codec.capture(game)
	legacy["schema_version"] = 1
	legacy["game_version"] = "0.0.1"
	var runtime: Dictionary = legacy["runtime"]
	var kept: Array[Dictionary] = []
	var old_timers: Dictionary = {}
	for queue: Dictionary in runtime["queues"]:
		if queue["autonomous_recovery"]:
			old_timers[queue["actor"]] = queue["recovery"]
		else:
			queue.erase("recovery")
			queue.erase("autonomous_recovery")
			kept.append(queue)
	runtime["queues"] = kept
	for job: Dictionary in runtime["npc"]["jobs"]:
		var timer: Dictionary = old_timers.get(job["actor"], {})
		job["remaining"] = timer.get("remaining", 0.0)
		job["rest_elapsed"] = timer.get("rest_elapsed", 0.0)
	var migrated: SavedSimulation = codec.restore(JSON.parse_string(JSON.stringify(legacy, "", true, true)))
	_check(migrated != null and old_timers.size() == 2, "Схема 1 переносит старые таймеры еды и отдыха NPC")
	if migrated != null:
		_step(game, 60)
		_step(migrated, 60)
		_check(_snapshot(migrated) == _snapshot(game), "Сохранение 0.0.1 продолжает игру без сброса таймеров")


func _hero(game: SavedSimulation) -> CharacterData:
	return game.players.get_controlled_character(game.local_player.id)


func _request(game: SavedSimulation, kind: int, append: bool = false) -> void:
	game.runner.enqueue_command(RecoveryCommand.new(game.local_player.id, _hero(game).id, kind, append))


func _move(game: SavedSimulation, cell: Vector2i, append: bool = false) -> void:
	game.runner.enqueue_command(MovementCommand.new(game.local_player.id, _hero(game).id,
		GatherSystem.cell_center(cell), MovementCommand.CommandType.MOVE, append))


func _stop(game: SavedSimulation, hero: CharacterData) -> void:
	game.runner.enqueue_command(MovementCommand.new(game.local_player.id, hero.id, hero.position,
		MovementCommand.CommandType.STOP))


func _step(game: SavedSimulation, ticks: int) -> void:
	for tick in range(ticks):
		game.runner.update(STEP)


func _observe_results(game: SavedSimulation, results: Array[String]) -> void:
	game.runner.command_resolved.connect(func(_sequence: int, _player: int, _accepted: bool, reason: String, _tick: int) -> void:
		results.append(reason)
	)


func _snapshot(game: SavedSimulation) -> String:
	return JSON.stringify(SimulationSnapshot.new().capture(game), "", true, true)


func _near(actual: float, expected: float) -> bool:
	return absf(actual - expected) < 0.001


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error("[FAIL] " + label)
