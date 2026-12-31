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
	# Нужен гарантированный запас и на повторный сбор после сна, и на конкурирующих NPC.
	game.resources.set_initial_amount(cell.x, cell.y, WOOD, 24.0)
	game.resources.set_initial_amount(cell.x, cell.y, ResourceData.ResourceType.WILD_FOOD, 24.0)
	var controller: PlayerController = game.player_controller
	var position := controller.get_global_transform_with_canvas() * GatherSystem.cell_center(cell)
	var hud: PlayerHUD = game.player_hud
	var hydration := CharacterNeeds.Need.HYDRATION
	hero.needs.set_value(hydration, 0.0)
	hud._refresh()
	if hud._water_bar.value != 0.0:
		_fail("Пустая шкала жажды должна означать, что герой не напился")
		return
	hero.needs.set_value(hydration, 100.0)
	hud._refresh()
	if hud._water_bar.value != 100.0:
		_fail("При полном насыщении водой шкала жажды должна показывать 100%")
		return
	hud._policy_button.pressed.emit()
	if (not hud._policy_dialog.visible or hud._policy_checks.size() != 8 or hud._policy_checks[hud.PersonalPolicyCommand.BUILD].button_pressed or hud._policy_checks[REST].button_pressed
		or hud._policy_dialog.get_ok_button().visible or hud._policy_sliders[CharacterAction.ActionType.DRINK].value != 75.0
		or not await _capture(review_dir.path_join("01_policies.png"))):
		_fail("Три независимых переключателя должны быть выключены по умолчанию")
		return
	hud._policy_checks[REST].button_pressed = true
	hud._policy_sliders[REST].value = 65
	hud._policy_sliders[CharacterAction.ActionType.DRINK].value = 55
	_step(game.simulation, 1)
	if not hud._policy_dialog.visible or game.local_player.policy_deficits[REST - CharacterAction.ActionType.EAT] != 35:
		_fail("Порог отдыха не применился при открытом окне")
		return
	hud._policy_dialog.close_requested.emit()
	if game.local_player.policy_deficits[CharacterAction.ActionType.DRINK - CharacterAction.ActionType.EAT] != 45:
		_fail("Порог питья должен совпадать с направлением шкалы жажды")
		return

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
	if game.local_player.policy_deficits[REST - CharacterAction.ActionType.EAT] != 35:
		_fail("Установленный порог отдыха не пережил загрузку")
		return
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
	hud._policy_button.pressed.emit()
	hud._policy_checks[REST].button_pressed = false
	hud._policy_sliders[-1].value = 2
	if not await _capture(review_dir.path_join("05_stock_target.png")):
		_fail("Не сохранился кадр настройки запаса")
		return
	hud._policy_dialog.close_requested.emit()
	for tick in range(260):
		_step(game.simulation, 1)
		if hero.inventory.get_amount(ResourceData.ResourceType.WILD_FOOD) == 2.0:
			break
	_step(game.simulation, 30)
	if (game.local_player.plant_stock_target != 2 or hero.inventory.get_amount(ResourceData.ResourceType.WILD_FOOD) != 2.0
		or game.command_processor.action_queue.get_action_count(hero.id) != 0):
		_fail("Запас ягод не остановился на указанной величине")
		return
	hud._refresh()
	game.character_inspector.show_player_character()
	if not await _capture(review_dir.path_join("06_stock_reached.png")):
		_fail("Не сохранился кадр достигнутого запаса")
		return
	var report := FileAccess.open(review_dir.path_join("07_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "switches_default_off": true, "rest_toggle_from_menu": true,
		"automatic_rest": true, "save_during_policy_rest": true,
		"gather_resumed": true, "manual_stop": true, "policy_remained_enabled": true,
		"rest_threshold_percent": 65, "immediate_threshold": true, "stock_target": 2, "stock_reached": true,
		"thirst_full_percent": 100, "drink_threshold_display_percent": 55,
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
