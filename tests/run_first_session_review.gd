extends SceneTree

const Build = preload("res://simulation/commands/build_command.gd")
const ENERGY := CharacterNeeds.Need.ENERGY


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
	var hud: PlayerHUD = game.player_hud
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	var controller: PlayerController = game.player_controller
	var cell := hero.get_cell(MovementSystem.TILE_SIZE)
	var point := controller.get_global_transform_with_canvas() * GatherSystem.cell_center(cell)

	var intro := hud._guide_label.text
	if intro.is_empty() or not await _capture(review_dir.path_join("01_controls.png")):
		_fail("Подсказка управления не показана")
		return
	controller._open_cell_menu(point, false)
	controller._cell_menu.hide()
	if hud._guide_label.text == intro:
		_fail("После открытия меню осталась та же подсказка")
		return

	hero.needs.set_value(ENERGY, 68.0)
	hud._refresh()
	if (not hud._guide_label.text.contains("Отдохнуть") or hud._guide_label.text.contains("шалаш")
		or hud._water_bar.value != roundf(hero.needs.get_value(CharacterNeeds.Need.HYDRATION))
		or not await _capture(review_dir.path_join("02_rest.png"))):
		_fail("При снижении бодрости нет подсказки об обычном отдыхе")
		return
	hero.needs.set_value(ENERGY, 90.0)
	game.simulation.enqueue_command(Build.new(game.local_player.id, hero.id, Build.Action.PLACE, cell))
	_step(game.simulation, 1)
	controller._open_cell_menu(point, false)
	var work := controller._cell_menu.get_item_index(PlayerController.MENU_WORK_HUT)
	if work < 0 or not controller._cell_menu.is_item_disabled(work):
		_fail("Нет ожидаемого отказа при нехватке связок")
		return
	controller._cell_menu.hide()
	if not hud._guide_label.text.contains("Сбор веток") or not await _capture(review_dir.path_join("03_materials.png")):
		_fail("Отказ по материалам не дал подсказку")
		return

	var wood := ResourceData.ResourceType.WOOD
	controller._open_cell_menu(point, false)
	var gather := controller._cell_menu.get_item_index(wood)
	if gather < 0 or controller._cell_menu.is_item_disabled(gather):
		_fail("На контрольной клетке нет веток для проверки обхода нехватки")
		return
	controller._cell_menu.id_pressed.emit(wood)
	controller._cell_menu.hide()
	_step(game.simulation, GatherSystem.CYCLE_TICKS + 4)
	game.character_inspector.show_player_character()
	hud._refresh()
	var manual: Button = game.character_inspector.item_panel._manual_branches
	if (manual.disabled or not manual.text.begins_with("Связать ветки") or manual.text.contains("игр.")
		or not hud._guide_label.text.contains("Связать ветки") or hud._guide_label.text.contains("Сбор веток")
		or not await _capture(review_dir.path_join("04_prepare.png"))):
		_fail("После сбора веток подсказка должна указать на доступную ручную подготовку")
		return
	manual.pressed.emit()
	_step(game.simulation, ActionQueueSystem.MANUAL_BRANCH_TICKS + 2)
	if not hero.inventory.has_amount(InventoryData.PREPARED_BRANCHES, 1.0):
		_fail("Ручная подготовка не дала связку")
		return

	hud._rest_button.pressed.emit()
	for tick in range(60):
		_step(game.simulation, 1)
		if hero.needs.get_value(ENERGY) == 100.0:
			break
	hud._refresh()
	if hero.needs.get_value(ENERGY) != 100.0 or hud._guide_panel.visible:
		_fail("Игрок должен завершить обычный отдых без строительства")
		return
	hud._guide_button.button_pressed = false
	game.save_slot = SaveSlot.new(review_dir.get_base_dir().path_join("technical/review_save.json"))
	game._save_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	game._load_game()
	hud = game.player_hud
	hero = game.player_manager.get_controlled_character(game.local_player.id)
	hero.needs.set_value(ENERGY, 68.0)
	hud._refresh()
	if not game.save_slot.error.is_empty() or hud._guide_button.button_pressed or hud._guide_panel.visible:
		_fail("Отключение подсказок не пережило загрузку")
		return
	hud._guide_button.button_pressed = true
	if hud._guide_panel.visible or not await _capture(review_dir.path_join("05_learned.png")):
		_fail("Освоенная подсказка появилась заново после загрузки")
		return

	var report := FileAccess.open(review_dir.path_join("06_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "controls_shown": true, "menu_learned": true, "rest_hint_shown": true,
		"shortage_explained": true, "bundle_prepared_by_hand": true, "rest_completed_without_hut": true,
		"opt_out_restored": true, "learned_hints_restored": true,
		"thirst_shows_hydration": true, "rest_hint_omits_hut": true, "branch_action_label_matches_hint": true,
	}, "\t"))
	report.close()
	print("TUTOR-001 UI and save: OK")
	quit(0)


func _step(runner: SimulationRunner, ticks: int) -> void:
	runner.set_paused(false)
	for index in range(ticks):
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
