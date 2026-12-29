extends SceneTree

const ENERGY := CharacterNeeds.Need.ENERGY
const REST := CharacterAction.ActionType.REST
const WOOD := ResourceData.ResourceType.WOOD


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
	game.simulation.set_paused(true)
	game.player_hud.guide.set_enabled(false)
	game.player_hud._refresh()
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	var cell := hero.get_cell(MovementSystem.TILE_SIZE)
	var controller: PlayerController = game.player_controller
	var position := controller.get_global_transform_with_canvas() * GatherSystem.cell_center(cell)
	var hud: PlayerHUD = game.player_hud
	var menu := hud._policy_button.get_popup()
	hud._policy_button.show_popup()
	if menu.item_count != 3 or menu.is_item_checked(menu.get_item_index(REST)) or not await _capture(review_dir.path_join("01_policies.png")):
		_fail("Три независимых переключателя должны быть выключены по умолчанию")
		return
	menu.id_pressed.emit(REST)
	menu.hide()
	_step(game.simulation, 1)

	controller._open_cell_menu(position, false)
	if controller._cell_menu.get_item_index(WOOD) < 0:
		_fail("У контрольной клетки нет доступных веток")
		return
	controller._cell_menu.id_pressed.emit(WOOD)
	controller._cell_menu.hide()
	_step(game.simulation, 10)
	hero.needs.set_value(ENERGY, 40.0)
	for tick in range(90):
		_step(game.simulation, 1)
		if game.command_processor.action_queue.get_activity_text(hero.id) == "Авто: Отдых":
			break
	var before := hero.inventory.get_amount(WOOD)
	hud._refresh()
	if not hud._hint_label.text.contains("Авто: Отдых") or not await _capture(review_dir.path_join("02_auto_rest.png")):
		_fail("Автоотдых не начался")
		return
	game.save_slot = SaveSlot.new(review_dir.get_base_dir().path_join("technical/review_save.json"))
	game._save_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	game._load_game()
	hero = game.player_manager.get_controlled_character(game.local_player.id)
	hud = game.player_hud
	for tick in range(160):
		_step(game.simulation, 1)
		if hero.inventory.get_amount(WOOD) > before and game.command_processor.action_queue.get_gather_text(hero.id).begins_with("Сбор веток"):
			break
	hud._refresh()
	if hero.inventory.get_amount(WOOD) != before + 1.0 or not await _capture(review_dir.path_join("03_resumed.png")):
		_fail("Сбор после сохранённого автоотдыха не возобновился")
		return

	hero.needs.set_value(ENERGY, 35.0)
	for tick in range(45):
		_step(game.simulation, 1)
		if game.command_processor.action_queue.get_activity_text(hero.id) == "Авто: Отдых":
			break
	if game.command_processor.action_queue.get_activity_text(hero.id) != "Авто: Отдых":
		_fail("Автоотдых не начался для проверки отмены")
		return
	game.player_controller._stop_movement()
	_step(game.simulation, 5)
	hud._refresh()
	if (game.command_processor.action_queue.get_action_count(hero.id) != 0
		or game.local_player.personal_policy != (1 << REST) or not await _capture(review_dir.path_join("04_stopped.png"))):
		_fail("Ручная остановка не прервала авторежим")
		return
	var report := FileAccess.open(review_dir.path_join("05_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "switches_default_off": true, "rest_toggle_from_menu": true,
		"automatic_rest": true, "save_during_policy_rest": true,
		"gather_resumed": true, "manual_stop": true, "policy_remained_enabled": true,
	}, "\t"))
	report.close()
	print("POLICY-001 UI and save: OK")
	quit(0)


func _step(runner: SimulationRunner, count: int) -> void:
	runner.set_paused(false)
	for tick in range(count):
		runner.update(SimulationCore.TICK_INTERVAL)
	runner.set_paused(true)


func _capture(path: String) -> bool:
	for index in range(4):
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image.save_png(path) == OK and Image.load_from_file(path).get_data() == image.get_data()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
