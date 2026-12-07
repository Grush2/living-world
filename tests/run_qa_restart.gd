extends SceneTree

const CHECKPOINT_TICK: int = 9


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["write", "resume"] or not args[1].get_file().begins_with("qa-restart-"):
		push_error("Используйте write или resume с отдельным путём qa-restart-*.json")
		quit(2)
		return
	var path: String = args[1]
	var expected_path: String = path + ".expected"
	var slot := SaveSlot.new(path)
	if args[0] == "write":
		if FileAccess.file_exists(path) or FileAccess.file_exists(expected_path):
			push_error("Файл QA уже существует, используйте новый путь")
			quit(1)
			return
		var game: SavedSimulation = SaveGameTest.new()._fixture()
		var hero: CharacterData = game.players.get_controlled_character(game.local_player.id)
		var worker: PlayerData = game.players.get_player(game.local_player.id + 1)
		game.runner.enqueue_command(MovementCommand.new(game.local_player.id, hero.id,
			GatherSystem.cell_center(Vector2i(12, 1))))
		game.runner.enqueue_command(GatherCommand.new(game.local_player.id, hero.id, Vector2i(12, 2), 0, true))
		game.runner.enqueue_command(GatherCommand.new(worker.id, worker.controlled_character_id, Vector2i(2, 2), 0))
		for tick in range(CHECKPOINT_TICK):
			game.runner.update(SimulationCore.TICK_INTERVAL)
		game.runner.set_speed(5.0)
		game.runner.set_paused(true)
		_append_move(game.runner, game.local_player.id, hero.id)
		if not slot.save(game):
			push_error(slot.error)
			quit(1)
			return
		var outcomes: Array[Array] = _continue(game.runner, game.local_player.id, hero.id)
		var final_slot := SaveSlot.new(expected_path)
		if not final_slot.save(game):
			push_error(final_slot.error)
			quit(1)
			return
		var events := FileAccess.open(expected_path + ".events", FileAccess.WRITE)
		if events == null or not events.store_string(JSON.stringify(outcomes)):
			push_error("Не удалось сохранить ожидаемые события QA")
			quit(1)
			return
		events.close()
		print("QA restart write PID=", OS.get_process_id(), " SHA256=", FileAccess.get_sha256(expected_path))
		quit(0)
		return

	var scene: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	var old_runner: SimulationRunner = scene.simulation
	scene.save_slot = slot
	scene._load_game()
	var runner: SimulationRunner = scene.simulation
	if runner == old_runner or runner.get_current_tick() != CHECKPOINT_TICK or not runner.is_paused() 			or runner.get_speed() != 5.0 or scene.character_registry.get_count() != 4:
		push_error("Главная сцена не восстановила сохранённую игру")
		quit(1)
		return
	var outcomes: Array[Array] = _continue(runner, scene.local_player.id, scene.local_player.controlled_character_id)
	var result_path: String = path + ".actual"
	scene.save_slot = SaveSlot.new(result_path)
	scene._save_game()
	var hash: String = FileAccess.get_sha256(result_path)
	if hash.is_empty() or hash != FileAccess.get_sha256(expected_path) 			or JSON.stringify(outcomes) != FileAccess.get_file_as_string(expected_path + ".events"):
		push_error("Состояние или результаты команд после перезапуска отличаются")
		quit(1)
		return
	print("QA restart resume PID=", OS.get_process_id(), " SHA256=", hash, " events=", outcomes.size())
	quit(0)


func _append_move(runner: SimulationRunner, player: int, actor: int) -> void:
	runner.enqueue_command(MovementCommand.new(player, actor, GatherSystem.cell_center(Vector2i(12, 4)),
		MovementCommand.CommandType.MOVE, true))


func _continue(runner: SimulationRunner, player: int, actor: int) -> Array[Array]:
	var outcomes: Array[Array] = []
	runner.command_resolved.connect(func(sequence: int, issuer: int, accepted: bool, reason: String, tick: int) -> void:
		outcomes.append([sequence, issuer, accepted, reason, tick])
	)
	runner.set_paused(false)
	for frame in range(50):
		if frame == 10:
			_append_move(runner, player, actor)
		runner.update(SimulationCore.TICK_INTERVAL)
	return outcomes
