extends SceneTree

const WOOD := ResourceData.ResourceType.WOOD
const BUNDLE := InventoryData.PREPARED_BRANCHES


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
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	var home := hero.get_cell(MovementSystem.TILE_SIZE)
	var source := Vector2i(-1, -1)
	var movement: PathMovementSystem = game.movement_system
	for radius in range(10):
		for offset: Vector2i in [Vector2i(radius, 0), Vector2i(-radius, 0), Vector2i(0, radius), Vector2i(0, -radius)]:
			var cell := home + offset
			if (game.resources.get_amount(cell.x, cell.y, WOOD) >= 2.0
				and not movement.navigation.find_path(hero.position, GatherSystem.cell_center(cell)).is_empty()):
				source = cell
				break
		if source.x >= 0:
			break
	if source.x < 0:
		_fail("Не найдена доступная древесина")
		return
	for amount in range(1, 3):
		game.simulation.enqueue_command(GatherCommand.new(game.local_player.id, hero.id, source, WOOD))
		for tick in range(160):
			_step(game.simulation, 1)
			if hero.inventory.get_amount(WOOD) == amount:
				break
	game.character_inspector.show_player_character()
	var panel: Control = game.character_inspector.item_panel
	if hero.inventory.get_amount(WOOD) != 2.0 or panel._manual_branches.disabled or not panel._chopper_branches.disabled:
		_fail("Инспектор неверно показал доступность способов")
		return
	panel._manual_branches.pressed.emit()
	_step(game.simulation, 20)
	game.character_inspector.show_player_character()
	if not await _capture(review_dir.path_join("01_manual_work.png")):
		_fail("Не сохранился кадр ручной подготовки")
		return
	_step(game.simulation, ActionQueueSystem.MANUAL_BRANCH_TICKS - 20)
	if hero.inventory.get_amount(BUNDLE) != 1.0 or hero.inventory.get_amount(WOOD) != 1.0:
		_fail("Ручной способ дал неправильный результат")
		return
	game._give_test_chopper()
	game.character_inspector.show_player_character()
	panel._equip.pressed.emit()
	_step(game.simulation, 1)
	if panel._chopper_branches.disabled:
		_fail("Рубило в руке не открыло быстрый способ")
		return
	panel._chopper_branches.pressed.emit()
	_step(game.simulation, ActionQueueSystem.CHOPPER_BRANCH_TICKS)
	game.character_inspector.show_player_character()
	game.player_hud._refresh()
	if hero.inventory.get_amount(BUNDLE) != 2.0 or not await _capture(review_dir.path_join("02_tool_result.png")):
		_fail("Не подтверждён результат с рубилом")
		return
	var report := FileAccess.open(review_dir.path_join("03_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "wood_gathered": 2, "prepared_bundles": 2, "wood_left": hero.inventory.get_amount(WOOD),
		"manual_ticks": ActionQueueSystem.MANUAL_BRANCH_TICKS, "chopper_ticks": ActionQueueSystem.CHOPPER_BRANCH_TICKS,
		"manual_button": true, "chopper_button": true, "test_chopper_from_isolated_debug_slot": true
	}, "\t"))
	report.close()
	print("TOOL-001 UI: OK")
	quit(0)


func _step(simulation: SimulationRunner, ticks: int) -> void:
	simulation.set_paused(false)
	for index in range(ticks):
		simulation.update(SimulationCore.TICK_INTERVAL)
	simulation.set_paused(true)


func _capture(path: String) -> bool:
	for index in range(4):
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image.save_png(path) == OK and Image.load_from_file(path).get_data() == image.get_data()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
