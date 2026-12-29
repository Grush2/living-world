extends SceneTree

const WOOD := ResourceData.ResourceType.WOOD
const BUNDLE := InventoryData.PREPARED_BRANCHES
const Construction = preload("res://simulation/world/construction_system.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args.size() > 2 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var review_dir := args[0]
	var removal_review := args.size() == 2 and args[1] == "remove"
	var rest_review := args.size() == 2 and args[1] == "rest"
	var construction_review := not removal_review and not rest_review
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	var movement: PathMovementSystem = game.movement_system
	var home := hero.get_cell(MovementSystem.TILE_SIZE)
	var source := Construction.NO_SITE
	for radius in range(10):
		for offset: Vector2i in [Vector2i(radius, 0), Vector2i(-radius, 0), Vector2i(0, radius), Vector2i(0, -radius)]:
			var candidate := home + offset
			if (game.resources.get_amount(candidate.x, candidate.y, WOOD) >= 3.0
				and not movement.navigation.find_path(hero.position, GatherSystem.cell_center(candidate)).is_empty()):
				source = candidate
				break
		if source != Construction.NO_SITE:
			break
	if source == Construction.NO_SITE:
		_fail("Нет источника древесины для проверки")
		return
	for count in range(1, Construction.BUNDLES_REQUIRED + 1):
		game.simulation.enqueue_command(GatherCommand.new(game.local_player.id, hero.id, source, WOOD))
		for tick in range(160):
			_step(game.simulation, 1)
			if hero.inventory.get_amount(WOOD) == count:
				break
	for count in range(Construction.BUNDLES_REQUIRED):
		game.character_inspector.show_player_character()
		if game.character_inspector.item_panel._manual_branches.disabled:
			_fail("Нельзя подготовить ветки после сбора")
			return
		game.character_inspector.item_panel._manual_branches.pressed.emit()
		_step(game.simulation, ActionQueueSystem.MANUAL_BRANCH_TICKS)
	if hero.inventory.get_amount(BUNDLE) != Construction.BUNDLES_REQUIRED:
		_fail("Не подготовлены три связки")
		return
	var cell := Construction.NO_SITE
	for direction in WaterMap.DIRECTIONS:
		var candidate: Vector2i = source + direction * 2
		if not movement.navigation.find_path(hero.position, GatherSystem.cell_center(candidate)).is_empty():
			cell = candidate
			break
	if cell == Construction.NO_SITE:
		_fail("Нет достижимой клетки для шалаша")
		return
	game.camera_controller.focus_player()
	var controller: PlayerController = game.player_controller
	var site_point: Vector2 = controller.get_global_transform_with_canvas() * GatherSystem.cell_center(cell)
	if not _choose_cell_action(controller, site_point, cell, PlayerController.MENU_PLACE_HUT):
		_fail("В меню клетки нет разметки шалаша")
		return
	_step(game.simulation, 1)
	var construction: Construction = game.command_processor.action_queue.construction
	game.character_inspector.show_player_character()
	_show_site(game, cell)
	if not construction.sites.has(cell) or (construction_review and not await _capture(review_dir.path_join("01_site.png"))):
		_fail("Не показана размеченная площадка")
		return
	if not _choose_cell_action(controller, site_point, cell, PlayerController.MENU_WORK_HUT):
		_fail("В меню площадки нет доставки")
		return
	for tick in range(160):
		_step(game.simulation, 1)
		if construction.sites[cell].labor >= 25:
			break
	game.player_hud._refresh()
	game.character_inspector.show_player_character()
	_show_site(game, cell)
	if construction.sites[cell].labor != 25 or (construction_review and not await _capture(review_dir.path_join("02_in_progress.png"))):
		_fail("Не показана работа с доставленными связками")
		return
	game._activate_debug_save()
	game.save_slot = SaveSlot.new(review_dir.get_base_dir().path_join("technical/build_test_save.json"))
	game._save_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	game._load_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	_step(game.simulation, Construction.LABOR_TICKS - 25)
	construction = game.command_processor.action_queue.construction
	var finished: Construction.Site = construction.sites.get(cell)
	hero = game.player_manager.get_controlled_character(game.local_player.id)
	if (finished == null or not finished.is_complete() or hero.inventory.get_amount(BUNDLE) != 0.0
		or hero.position != GatherSystem.cell_center(cell)):
		_fail("Шалаш не завершён после загрузки")
		return
	game.player_hud._refresh()
	game.character_inspector.show_player_character()
	_show_site(game, cell)
	if removal_review:
		await _review_removal(game, review_dir, cell)
		return
	if rest_review:
		await _review_hut_rest(game, review_dir, cell, source)
		return
	if not await _capture(review_dir.path_join("03_finished_hut.png")):
		_fail("Не сохранился кадр завершённого шалаша")
		return
	var report := FileAccess.open(review_dir.path_join("04_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "wood_cell": [source.x, source.y], "hut_cell": [cell.x, cell.y],
		"gathered_wood": 3, "prepared_by_hand": 3, "delivered_bundles": finished.bundles,
		"labor_ticks_before_load": 25, "labor_ticks_after": finished.labor,
		"used_cell_menu": true, "isolated_save": true, "complete": true,
	}, "\t"))
	report.close()
	print("BUILD-001 on-map construction and isolated save: OK")
	quit(0)


func _review_hut_rest(game: Node, review_dir: String, cell: Vector2i, away: Vector2i) -> void:
	var player: int = game.local_player.id
	var hero: CharacterData = game.player_manager.get_controlled_character(player)
	var hero_id := hero.id
	var energy := CharacterNeeds.Need.ENERGY
	var runner: SimulationRunner = game.simulation
	runner.enqueue_command(MovementCommand.new(player, hero_id, GatherSystem.cell_center(away)))
	for tick in range(90):
		_step(runner, 1)
		if hero.position == GatherSystem.cell_center(away):
			break
	if hero.position != GatherSystem.cell_center(away):
		_fail("Для проверки подхода герой должен отойти от шалаша")
		return
	hero.needs.set_value(energy, 40.0)
	var controller: PlayerController = game.player_controller
	var site_point: Vector2 = controller.get_global_transform_with_canvas() * GatherSystem.cell_center(cell)
	if not _choose_cell_action(controller, site_point, cell, PlayerController.MENU_REST_HUT):
		_fail("В меню готового шалаша нет отдыха")
		return
	_step(runner, 1)
	game.player_hud._refresh()
	_show_site(game, cell)
	if (not game.movement_system.is_moving(hero_id) or not await _capture(review_dir.path_join("01_approach.png"))
		or not game.character_renderer._visible_actors.has(hero)):
		_fail("Герой не начал подход")
		return
	for tick in range(90):
		_step(runner, 1)
		if hero.activity == CharacterData.Activity.SLEEPING:
			break
	if hero.activity != CharacterData.Activity.SLEEPING or hero.position != GatherSystem.cell_center(cell):
		_fail("Герой не начал отдых у шалаша")
		return
	_step(runner, 10)
	var at_save := hero.needs.get_value(energy)
	game.player_hud._refresh()
	_show_site(game, cell)
	if (not await _capture(review_dir.path_join("02_resting.png")) or game.character_renderer._visible_actors.has(hero)
		or game.character_renderer._actor_previews.has(hero_id)):
		_fail("Модель героя видна во время отдыха или не сохранился кадр")
		return
	game.save_slot = SaveSlot.new(review_dir.get_base_dir().path_join("technical/rest_test_save.json"))
	game._save_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	game._load_game()
	var construction: Construction = game.command_processor.action_queue.construction
	hero = game.player_manager.get_controlled_character(player)
	if (not game.save_slot.error.is_empty() or construction.rest_user(cell) != hero_id
		or hero.needs.get_value(energy) != at_save or not game.character_renderer._inside_huts.has(hero_id)):
		_fail("После загрузки потеряно место отдыха или значение бодрости")
		return
	for tick in range(90):
		_step(game.simulation, 1)
		if construction.rest_user(cell) == -1:
			break
	game.player_hud._refresh()
	_show_site(game, cell)
	if (construction.rest_user(cell) != -1 or hero.needs.get_value(energy) != 100.0
		or not await _capture(review_dir.path_join("03_recovered.png")) or not game.character_renderer._visible_actors.has(hero)):
		_fail("Не подтверждены 100% бодрости и освобождение места")
		return
	var energy_at_finish := hero.needs.get_value(energy)
	var wood_before := hero.inventory.get_amount(WOOD)
	controller = game.player_controller
	site_point = controller.get_global_transform_with_canvas() * GatherSystem.cell_center(cell)
	if not _choose_cell_action(controller, site_point, cell, WOOD):
		_fail("В меню клетки нет сбора веток")
		return
	_step(game.simulation, 2 * GatherSystem.CYCLE_TICKS + 3)
	var wood_collected := hero.inventory.get_amount(WOOD) - wood_before
	if wood_collected != 2.0 or game.command_processor.action_queue.get_action_count(hero_id) != 1:
		_fail("Одна команда должна запустить несколько циклов сбора")
		return
	_show_site(game, cell)
	game.player_hud._refresh()
	if not await _capture(review_dir.path_join("04_repeat.png")):
		_fail("Не сохранился кадр длительного сбора")
		return
	game.simulation.enqueue_command(MovementCommand.new(player, hero_id, Vector2.ZERO, MovementCommand.CommandType.STOP))
	_step(game.simulation, 2 * GatherSystem.CYCLE_TICKS)
	if game.command_processor.action_queue.get_action_count(hero_id) != 0 or hero.inventory.get_amount(WOOD) != wood_before + wood_collected:
		_fail("Сбор продолжился после остановки")
		return
	var report := FileAccess.open(review_dir.path_join("05_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол отдыха")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "hut_cell": [cell.x, cell.y], "rest_from_menu": true, "arrival_before_rest": true,
		"energy_at_start": 40.0, "energy_at_save": at_save, "energy_at_finish": energy_at_finish,
		"restored_occupancy": true, "place_released": true, "model_hidden_at_rest": true,
		"model_visible_after_rest": true, "wood_from_one_command": wood_collected, "gather_stopped": true,
	}, "\t"))
	report.close()
	print("BUILD-002 hut rest on map and isolated save: OK")
	quit(0)


func _review_removal(game: Node, review_dir: String, cell: Vector2i) -> void:
	var controller: PlayerController = game.player_controller
	var construction: Construction = game.command_processor.action_queue.construction
	for frame in range(3):
		await RenderingServer.frame_post_draw
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = controller.get_global_transform_with_canvas() * (GatherSystem.cell_center(cell) + Vector2(0, -18))
	click.global_position = click.position
	for confirm in [false, true]:
		root.push_input(click)
		await process_frame
		var index := controller._cell_menu.get_item_index(PlayerController.MENU_REMOVE_HUT)
		if not controller._cell_menu.visible or index < 0 or controller._menu_cell != cell:
			_fail("ПКМ по крыше не открыл меню удаления: попытка %s, клетка %s, видимость %s, позиция %s" %
				[confirm, controller._menu_cell, controller._cell_menu.visible, click.position])
			return
		controller._cell_menu.id_pressed.emit(PlayerController.MENU_REMOVE_HUT)
		controller._cell_menu.hide()
		await process_frame
		await process_frame
		if not controller._remove_dialog.visible:
			_fail("Не появилось подтверждение удаления")
			return
		if not confirm:
			controller._remove_dialog.get_cancel_button().pressed.emit()
			_step(game.simulation, 1)
			await process_frame
			if not construction.sites.has(cell):
				_fail("Отмена удалила постройку")
				return
		else:
			if not await _capture(review_dir.path_join("01_confirm_removal.png")):
				_fail("Не сохранился кадр подтверждения")
				return
			controller._remove_dialog.get_ok_button().pressed.emit()
			_step(game.simulation, 1)
	if construction.sites.has(cell):
		_fail("Подтверждённое удаление не освободило клетку")
		return
	_show_site(game, cell)
	if not await _capture(review_dir.path_join("02_freed_cell.png")):
		_fail("Не сохранился кадр освобождённой клетки")
		return
	var report := FileAccess.open(review_dir.path_join("03_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол удаления")
		return
	report.store_string(JSON.stringify({
		"roof_right_click": true, "confirmation_opened": true, "cancel_preserved_hut": true,
		"confirmed_removal": true, "cell_available_again": construction.placement_error(cell).is_empty()
	}, "\t"))
	report.close()
	print("BUILD-001 context menu removal: OK")
	quit(0)


func _choose_cell_action(controller: PlayerController, position: Vector2, cell: Vector2i, option: int) -> bool:
	controller._open_cell_menu(position, false)
	var index := controller._cell_menu.get_item_index(option)
	if controller._menu_cell != cell or index < 0 or controller._cell_menu.is_item_disabled(index):
		return false
	controller._cell_menu.id_pressed.emit(option)
	controller._cell_menu.hide()
	return true


func _show_site(game: Node, cell: Vector2i) -> void:
	game.resource_inspector.set_process(false)
	game.resource_inspector._show_cell(cell.x, cell.y)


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
