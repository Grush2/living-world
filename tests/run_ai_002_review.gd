extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var review_dir := args[0]
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	var npc: CharacterData
	for actor: CharacterData in game.character_registry.get_living_characters():
		if game.player_manager.get_character_owner(actor.id) == -1:
			npc = actor
			break
	if npc == null:
		_fail("Отсутствует NPC")
		return
	var home := npc.get_cell(MovementSystem.TILE_SIZE)
	var movement: PathMovementSystem = game.movement_system
	var source := Vector2i(-1, -1)
	for direction in WaterMap.DIRECTIONS:
		var cell: Vector2i = home + direction * 2
		if not movement.navigation.find_path(npc.position, GatherSystem.cell_center(cell)).is_empty():
			source = cell
			break
	if source.x < 0:
		_fail("Не найден источник для демонстрации")
		return
	var food := NpcBehaviorSystem.FOOD
	var radius := NpcBehaviorSystem.SEARCH_RADIUS
	for y in range(home.y - radius, home.y + radius + 1):
		for x in range(home.x - radius, home.x + radius + 1):
			if game.resources.is_inside(x, y):
				game.resources.set_initial_amount(x, y, food, 0.0)
	game.resources.set_initial_amount(source.x, source.y, food, 1.0)
	npc.needs.set_value(CharacterNeeds.Need.SATIETY, 10.0)
	npc.needs.set_value(CharacterNeeds.Need.HYDRATION, 100.0)
	npc.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
	_step(game.simulation)
	var behavior: NpcBehaviorSystem = game.npc_behavior_system
	var before := behavior.get_activity_text(npc.id)
	if before != "Движение к источнику" or not await _capture(game, npc, review_dir.path_join("01_approach.png")):
		_fail("NPC не начал подход")
		return
	game.resources.extract(source.x, source.y, food, 1.0)
	_step(game.simulation)
	var after := behavior.get_activity_text(npc.id)
	if not after.contains("Источник исчерпан") or movement.is_moving(npc.id):
		_fail("NPC не остановил подход к пустому источнику")
		return
	if not await _capture(game, npc, review_dir.path_join("02_depleted.png")):
		_fail("Не удалось сохранить остановку")
		return
	npc.needs.set_value(CharacterNeeds.Need.ENERGY, 5.0)
	for tick in range(10):
		_step(game.simulation)
		if npc.activity == CharacterData.Activity.SLEEPING:
			break
	var rest := behavior.get_activity_text(npc.id)
	if rest != "Отдых" or not await _capture(game, npc, review_dir.path_join("03_rest_fallback.png")):
		_fail("NPC не переключился на отдых")
		return
	var report := FileAccess.open(review_dir.path_join("04_scenario.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не удалось сохранить протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "npc": npc.get_full_name(), "source": [source.x, source.y],
		"before_depletion": before, "after_depletion": after, "after_fatigue": rest
	}, "\t"))
	report.close()
	print("AI-002 on-map depletion and rest: OK")
	quit(0)


func _step(runner: SimulationRunner) -> void:
	runner.set_paused(false)
	runner.update(SimulationCore.TICK_INTERVAL)
	runner.set_paused(true)


func _capture(game: Node, npc: CharacterData, path: String) -> bool:
	var inspector: CharacterInspector = game.character_inspector
	inspector.select_character(npc)
	for frame in range(4):
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image.save_png(path) == OK and Image.load_from_file(path).get_data() == image.get_data()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
