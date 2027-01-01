class_name SaveGameTest
extends RefCounted

const FOOD: int = ResourceData.ResourceType.WILD_FOOD
const WOOD: int = ResourceData.ResourceType.WOOD

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0
	_test_snapshot_and_continuation()
	_test_last_gather_tick()
	_test_validation()
	_test_slot()
	return failed == 0


func _test_snapshot_and_continuation() -> void:
	var game: SavedSimulation = _fixture()
	var hero: CharacterData = game.players.get_controlled_character(game.local_player.id)
	var helper: PlayerData = game.players.get_player(game.local_player.id + 1)
	var worker: CharacterData = game.players.get_controlled_character(helper.id)
	game.resources.set_initial_amount(2, 2, WOOD, 1.375)
	worker.attributes = CharacterAttributes.new()
	worker.improve_skill(&"gathering", 100.125)
	_send_move(game, hero.id, Vector2i(12, 1))
	game.runner.enqueue_command(GatherCommand.new(game.local_player.id, hero.id, Vector2i(12, 2), WOOD, true))
	_send_move(game, hero.id, Vector2i(12, 3), true)
	game.runner.enqueue_command(GatherCommand.new(helper.id, worker.id, Vector2i(2, 2), WOOD))
	_step(game, 9)
	game.runner.set_speed(5.0)
	game.runner.update(0.004)
	game.runner.set_paused(true)
	game.runner._next_sequence = 9007199254741999
	_send_move(game, hero.id, Vector2i(12, 4), true)

	var codec := SimulationSnapshot.new()
	var snapshot: Dictionary = codec.capture(game)
	var loaded: SavedSimulation = _roundtrip(game)
	_check(loaded != null, "JSON восстанавливает независимую симуляцию")
	if loaded == null:
		return
	var restored: Dictionary = codec.capture(loaded)
	_check(_json(snapshot["world"]) == _json(restored["world"]), "Seed, карта и все клеточные данные восстановлены")
	_check(_json(snapshot["characters"]) == _json(restored["characters"]), "Характеристики, потребности и связи персонажей восстановлены")
	_check(loaded.resources.get_amount(2, 2, WOOD) == 1.375
		and loaded.registry.get_character(hero.id).inventory.get_amount(FOOD) == 0.125,
		"Дробные ресурсы и инвентари сохраняются")
	_check(loaded.movement.is_moving(hero.id) and loaded.movement.get_remaining_path(hero.id) == game.movement.get_remaining_path(hero.id)
		and loaded.registry.get_character(hero.id).position == hero.position, "Маршрут и движение восстановлены")
	var restored_actions: ActionQueueSystem = loaded.commands.action_queue
	_check(restored_actions.get_gather_text(worker.id) == "Сбор веток — 44%", "Сбор восстановлен посередине цикла")
	_check(loaded.behavior.get_activity_text(hero.id + 2) == "Приём пищи"
		and loaded.behavior.get_activity_text(hero.id + 3) == "Отдых", "Незавершённое питание и отдых восстановлены")
	_check(restored_actions.get_action_count(hero.id) == 3, "Смешанная очередь восстановлена")
	_check(loaded.runner._pending.size() == 1 and loaded.runner._pending[0].sequence == 9007199254741999,
		"Ожидающая команда и порядковый номер восстановлены")
	_check(loaded.players.get_controlled_character(loaded.local_player.id).id == hero.id,
		"Игрок и управление героем восстановлены")
	_check(loaded.runner.is_paused() and loaded.runner.get_current_tick() == 9, "Пауза и номер тика восстановлены")
	_check(loaded.runner.get_speed() == 5.0 and loaded.runner._clock._accumulator == game.runner._clock._accumulator,
		"Скорость ×5 и дробное накопленное время восстановлены")
	_check(hero.id > 9007199254740992 and loaded.registry._next_id == game.registry._next_id
		and loaded.players._next_player_id == game.players._next_player_id
		and loaded.character_generator._rng.state == game.character_generator._rng.state
		and loaded.behavior._rng.state == game.behavior._rng.state,
		"Большие ID, счётчики и состояния RNG не теряют точность")
	_check(_json(snapshot) == _json(restored), "Канонический снимок совпадает сразу после восстановления")

	var live_results: Array[Array] = []
	var loaded_results: Array[Array] = []
	_record_results(game, live_results)
	_record_results(loaded, loaded_results)
	for state: SavedSimulation in [game, loaded]:
		state.runner.update(32.0)
		state.runner.set_paused(false)
		state.runner.update(0.016)
		_step(state, 10)
		_send_move(state, hero.id, Vector2i(12, 4), true)
		_step(state, 17)
	var live: Dictionary = codec.capture(game)
	var trained: CharacterData = loaded.registry.get_character(worker.id)
	_check(trained.total_level() == 100 and trained.skill_progress(&"gathering") == 14, "Загрузка в середине сбора даёт практику ровно один раз")
	var replay: Dictionary = codec.capture(loaded)
	_check(_json(live) == _json(replay) and live_results == loaded_results and not live_results.is_empty(),
		"Одинаковые тики и команды воспроизводят состояние и результаты после загрузки")
	_check(loaded.registry.get_character(worker.id).inventory.get_amount(WOOD) == 1.0
		and loaded.resources.get_amount(2, 2, WOOD) == 0.375 + loaded.resources.regrowth_totals[WOOD],
		"Ресурс незавершённого сбора выдаётся один раз")
	var repeated: SavedSimulation = _roundtrip(loaded)
	_check(repeated != null and repeated.registry.get_character(worker.id).get_skill(&"gathering") == trained.get_skill(&"gathering"),
		"Навык выше 100 с дробной частью сохраняется после повторной загрузки")
	_check(repeated != null and _json(codec.capture(repeated)) == _json(replay),
		"Повторный цикл сохраняет состояние без повторного запуска действий")


func _test_last_gather_tick() -> void:
	var game := _fixture()
	var helper := game.players.get_player(game.local_player.id + 1)
	var worker := game.players.get_controlled_character(helper.id)
	game.resources.set_initial_amount(2, 2, WOOD, 1.375)
	worker.improve_skill(&"gathering", 100.0)
	game.runner.enqueue_command(GatherCommand.new(helper.id, worker.id, Vector2i(2, 2), WOOD))
	_step(game, GatherSystem.cycle_ticks(worker))
	var pending := _roundtrip(game)
	_check(pending != null and pending.registry.get_character(worker.id).get_skill(&"gathering") == 100.0
		and pending.commands.action_queue.get_gather_text(worker.id).ends_with("94%"),
		"Старое значение 100 загружается перед последним тиком без аванса")
	if pending == null:
		return
	_step(pending, 1)
	var done := _roundtrip(pending)
	if done == null:
		_check(false, "Снимок завершённого сбора загружается")
		return
	_step(done, 2)
	var restored := done.registry.get_character(worker.id)
	_check(restored.total_level() == 100 and restored.skill_progress(&"gathering") == 1 and restored.last_gather_gain == 0.0
		and restored.inventory.get_amount(WOOD) == 1.0, "Загрузка до и после последнего тика не дублирует практику")


func _test_validation() -> void:
	var game: SavedSimulation = _fixture()
	var codec := SimulationSnapshot.new()
	var raw: Dictionary = codec.capture(game)
	raw["schema_version"] = 99
	_check(codec.restore(raw) == null and codec.error.contains("версия"), "Неизвестная версия отклоняется")
	raw = codec.capture(game)
	raw["world"]["elevation"].pop_back()
	_check(codec.restore(raw) == null and codec.error.contains("elevation"), "Размер массива карты проверяется")
	for invalid: float in [-0.1, INF, NAN]:
		raw = codec.capture(game)
		raw["characters"][0]["skills"]["gathering"] = invalid
		_check(codec.restore(raw) == null and codec.error.contains("skills"), "Недопустимый навык отклонён: " + str(invalid))
	raw = codec.capture(game)
	raw["characters"][0]["knowledge"]["botany"] = 101.0
	_check(codec.restore(raw) == null and codec.error.contains("knowledge"), "Знания по-прежнему ограничены 100")
	raw = codec.capture(game)
	raw["resources"]["amounts"][0] = -1.0
	_check(codec.restore(raw) == null and codec.error.contains("amounts"), "Отрицательный запас отклоняется")
	raw = codec.capture(game)
	raw["characters"][1]["id"] = raw["characters"][0]["id"]
	_check(codec.restore(raw) == null and codec.error.contains("повтор"), "Повтор ID отклоняется")
	raw = codec.capture(game)
	raw["characters"][1]["mother"] = "9000000000000222"
	_check(codec.restore(raw) == null and codec.error.contains("ссылка"), "Повреждённая ссылка между персонажами отклоняется")
	raw = codec.capture(game)
	raw["players"][1]["controlled"] = raw["players"][0]["controlled"]
	_check(codec.restore(raw) == null and codec.error.contains("владение"), "Двойное управление персонажем отклоняется")
	raw = codec.capture(game)
	raw["characters"][0]["position"] = [-1.0, 0.0]
	_check(codec.restore(raw) == null and codec.error.contains("position"), "Координаты персонажа проверяются")


func _test_slot() -> void:
	var directory: String = OS.get_environment("TEMP")
	if directory.is_empty():
		directory = OS.get_environment("TMPDIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("user://")
	var path: String = directory.path_join("living-world-save-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	var slot := SaveSlot.new(path)
	var game: SavedSimulation = _fixture()
	_check(slot.load_game() == null and slot.error.contains("отсутствует"), "Отсутствующий слот обрабатывается")
	var saved: bool = slot.save(game)
	_check(saved, "Запись и проверка временного файла: " + slot.error)
	if not saved:
		return
	var codec := SimulationSnapshot.new()
	var first: String = FileAccess.get_file_as_string(path)
	var initial: SavedSimulation = slot.load_game()
	_check(initial != null and _json(codec.capture(initial)) == _json(codec.capture(game)), "Файл читается обратно без потерь")
	_check(initial != null and initial.tutorial_flags == 0 and not first.contains("tutorial_flags"),
		"Сохранение без данных обучения загружается с подсказками по умолчанию")
	_step(game, 5)
	game.tutorial_flags = 7
	_check(slot.save(game) and FileAccess.get_file_as_string(path + ".bak") == first, "Предыдущая версия хранится в резервной копии")
	var with_guide := slot.load_game()
	_check(with_guide != null and with_guide.tutorial_flags == 7
		and _json(codec.capture(with_guide)) == _json(codec.capture(game)), "Прогресс подсказок сохраняется отдельно от снимка симуляции")
	var current: String = FileAccess.get_file_as_string(path)
	DirAccess.make_dir_absolute(path + ".tmp")
	_check(not slot.save(game) and FileAccess.get_file_as_string(path) == current
		and FileAccess.get_file_as_string(path + ".bak") == first, "Ошибка записи сохраняет основной файл и резервную копию")
	DirAccess.remove_absolute(path + ".tmp")
	var bad := FileAccess.open(path, FileAccess.WRITE)
	if bad != null:
		bad.store_string("{ broken")
		bad.close()
	var unchanged: String = _json(codec.capture(game))
	_check(slot.load_game() == null and slot.error.contains("Повреждённый") and slot.error.contains(".bak"),
		"Повреждённый файл отклоняется и резервная копия не загружается скрытно")
	_check(_json(codec.capture(game)) == unchanged, "Ошибка загрузки не меняет текущую симуляцию")
	_check(slot.save(game) and FileAccess.get_file_as_string(path + ".bak") == first,
		"Повреждённый основной файл не затирает исправную копию")
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _fixture() -> SavedSimulation:
	var game := SavedSimulation.new()
	game.world = WorldGenerator.new().generate(16, 16, 981518787)
	game.world.terrain.fill(WorldData.Terrain.PLAINS)
	WaterMap.classify(game.world)
	game.resources = ResourceData.new(16, 16)
	game.resources.set_initial_amount(2, 2, WOOD, 0.375)
	game.resources.set_initial_amount(12, 2, WOOD, 5.25)
	game.registry = CharacterRegistry.new()
	game.registry._next_id = 9007199254740993
	game.character_generator = CharacterGenerator.new(game.world.world_seed ^ 86420)
	var hero := game.character_generator.generate_character(game.registry, Vector2i(1, 1))
	var worker := game.character_generator.generate_character(game.registry, Vector2i(2, 2))
	var hungry := game.character_generator.generate_character(game.registry, Vector2i(3, 3))
	var tired := game.character_generator.generate_character(game.registry, Vector2i(4, 4))
	hero.children_ids.append(worker.id)
	worker.father_id = hero.id
	hero.skills[&"test_skill"] = 47.5
	worker.knowledge[&"test_knowledge"] = 25.25
	hero.inventory.add(FOOD, 0.125)
	hungry.inventory.add(FOOD, 0.625)
	game.players = PlayerManager.new(game.registry)
	game.players._next_player_id = 9007199254741193
	game.local_player = game.players.create_player("Герой")
	game.local_player.unlocked_automation[&"test_ability"] = true
	var helper := game.players.create_player("Сборщик")
	game.players.assign_character(game.local_player.id, hero.id)
	game.players.assign_character(helper.id, worker.id)
	game.movement = PathMovementSystem.new(game.world, game.registry)
	game.commands = CommandProcessor.new(game.players, game.movement, game.resources)
	game.needs = NeedsSystem.new(game.registry, game.movement, game.world.world_seed)
	hungry.needs.set_value(CharacterNeeds.Need.SATIETY, 12.0)
	hungry.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
	tired.needs.set_value(CharacterNeeds.Need.ENERGY, 10.0)
	tired.needs.set_value(CharacterNeeds.Need.SATIETY, 100.0)
	game.behavior = NpcBehaviorSystem.new(
		game.world, game.resources, game.registry, game.players,
		game.movement, game.commands.action_queue, game.world.world_seed
	)
	game.runner = SimulationRunner.new(game.commands, game.needs, game.behavior)
	return game


func _roundtrip(game: SavedSimulation) -> SavedSimulation:
	var codec := SimulationSnapshot.new()
	var result: SavedSimulation = codec.restore(JSON.parse_string(_json(codec.capture(game))))
	if result == null:
		print(codec.error)
	return result


func _send_move(game: SavedSimulation, actor: int, cell: Vector2i, append: bool = false) -> void:
	game.runner.enqueue_command(MovementCommand.new(game.local_player.id, actor, GatherSystem.cell_center(cell),
		MovementCommand.CommandType.MOVE, append))


func _step(game: SavedSimulation, ticks: int) -> void:
	for tick in range(ticks):
		game.runner.update(SimulationCore.TICK_INTERVAL / game.runner.get_speed())


func _record_results(game: SavedSimulation, results: Array[Array]) -> void:
	game.runner.command_resolved.connect(func(sequence: int, player: int, accepted: bool, reason: String, tick: int) -> void:
		results.append([sequence, player, accepted, reason, tick])
	)


func _json(value: Variant) -> String:
	return JSON.stringify(value, "", true, true)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error("[FAIL] " + label)
