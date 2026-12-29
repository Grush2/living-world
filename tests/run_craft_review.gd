extends SceneTree

const STONE := ResourceData.ResourceType.STONE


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
	var actor := hero.id
	var home := hero.get_cell(MovementSystem.TILE_SIZE)
	var movement: PathMovementSystem = game.movement_system
	var source := Vector2i(-1, -1)
	for radius in range(10):
		for offset: Vector2i in [Vector2i(radius, 0), Vector2i(-radius, 0), Vector2i(0, radius), Vector2i(0, -radius)]:
			var cell := home + offset
			if (game.resources.get_amount(cell.x, cell.y, STONE) >= 1.0
				and not movement.navigation.find_path(hero.position, GatherSystem.cell_center(cell)).is_empty()):
				source = cell
				break
		if source.x >= 0:
			break
	if source.x < 0:
		_fail("На карте не найден доступный камень")
		return
	game.simulation.enqueue_command(GatherCommand.new(game.local_player.id, actor, source, STONE))
	for tick in range(160):
		_step(game.simulation, 1)
		if hero.inventory.get_amount(STONE) == 1.0:
			break
	game.character_inspector.show_player_character()
	var panel: Control = game.character_inspector.item_panel
	if (hero.inventory.get_amount(STONE) != 1.0 or panel._craft.disabled
		or hero.knows_stone_chopper or panel._craft.text != "Попробовать обработать камень"):
		_fail("Сбор не открыл кнопку изготовления")
		return
	if not await _capture(review_dir.path_join("01_probe_available.png")):
		_fail("Не сохранился кадр доступной пробы")
		return
	panel._craft.pressed.emit()
	_step(game.simulation, 15)
	game.character_inspector.show_player_character()
	if not panel._craft.disabled or not panel._craft.text.contains("%"):
		_fail("Инспектор не показал прогресс")
		return
	if not await _capture(review_dir.path_join("02_probe_in_progress.png")):
		_fail("Не сохранился кадр изготовления")
		return
	game._activate_debug_save()
	game.save_slot = SaveSlot.new(review_dir.get_base_dir().path_join("technical/craft_test_save.json"))
	game._save_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	game._load_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	_step(game.simulation, 15)
	hero = game.character_registry.get_character(actor)
	var ids: Array = game.command_processor.items.item_ids(actor)
	if ids.size() != 1 or hero.inventory.get_amount(STONE) != 0.0 or not hero.knows_stone_chopper:
		_fail("После загрузки рубило изготовилось некорректно")
		return
	var item: CommandProcessor.ItemSystem.Item = game.command_processor.items.get_item(ids[0])
	game.character_inspector.show_player_character()
	panel = game.character_inspector.item_panel
	if panel._craft.text != "Изготовить каменное рубило" or not panel._result.text.contains("Открыт рецепт"):
		_fail("Инспектор не показал открытие рецепта")
		return
	game.player_hud._refresh()
	if not await _capture(review_dir.path_join("03_recipe_discovered.png")):
		_fail("Не сохранился кадр результата")
		return
	var report := FileAccess.open(review_dir.path_join("04_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "stone_cell": [source.x, source.y], "item_id": str(item.id),
		"gathered_stone": 1.0, "remaining_stone": 0.0, "item_quality": item.quality,
		"item_condition": item.condition, "probe_without_recipe": true, "load_mid_probe": true,
		"recipe_unlocked": hero.knows_stone_chopper, "craft_button_after_discovery": true
	}, "\t"))
	report.close()
	print("TECHTREE-001 UI and isolated save: OK")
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
