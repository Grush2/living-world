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
	game.simulation.set_paused(true)
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	var nearby: CharacterData
	for candidate: CharacterData in game.character_registry.get_living_characters():
		if game.command_processor.items.can_receive(hero, candidate):
			nearby = candidate
			break
	if nearby == null:
		_fail("На карте отсутствует получатель рядом с героем")
		return
	var receiver_player: PlayerData = game.player_manager.create_player("Проверка передачи")
	game.player_manager.assign_character(receiver_player.id, nearby.id)
	var movement: PathMovementSystem = game.movement_system
	var home := hero.get_cell(MovementSystem.TILE_SIZE)
	var distant := false
	for offset: Vector2i in [Vector2i(-4, 0), Vector2i(4, 0), Vector2i(0, -4), Vector2i(-4, -2), Vector2i(4, -2), Vector2i(0, -5)]:
		var destination := GatherSystem.cell_center(home + offset)
		var occupied := false
		for actor: CharacterData in game.character_registry.get_living_characters():
			occupied = occupied or actor.position.distance_to(destination) < MovementSystem.TILE_SIZE
		if not occupied and not movement.navigation.find_path(hero.position, destination).is_empty():
			nearby.position = destination
			distant = true
			break
	if not distant:
		_fail("Не найдена дальняя клетка получателя")
		return
	hero.inventory.add(ResourceData.ResourceType.WOOD, 1.75)
	var give := _find_button(game.developer_tools, "Выдать тестовое рубило герою")
	if give == null:
		_fail("Не найдена кнопка выдачи")
		return
	give.pressed.emit()
	var system: CommandProcessor.ItemSystem = game.command_processor.items
	var owned := system.item_ids(hero.id)
	if owned.size() != 1 or not game._debug_save_active or game.save_slot._path == ProjectSettings.globalize_path(SaveSlot.DEFAULT_PATH):
		_fail("Выдача должна создать один предмет и переключить слот")
		return
	var id: int = owned[0]
	game.character_inspector.show_player_character()
	var panel: Control = game.character_inspector.item_panel
	panel._equip.pressed.emit()
	_step(game.simulation)
	if system.equipped_id(hero.id) != id:
		_fail("Кнопка экипировки не сработала")
		return
	if not await _capture(review_dir.path_join("01_equipped.png")):
		_fail("Кадр экипировки не сохранился")
		return
	panel._equip.pressed.emit()
	_step(game.simulation)
	if system.equipped_id(hero.id) != -1 or system.get_item(id).owner_id != hero.id:
		_fail("Снятие не сохранило предмет")
		return
	panel._equip.pressed.emit()
	_step(game.simulation)
	var controller: PlayerController = game.player_controller
	var renderer: CharacterRenderer = game.character_renderer
	_click_recipient(renderer, nearby)
	if (not controller._cell_menu.visible or controller._transfer_target_id != nearby.id
		or controller._cell_menu.get_item_text(1) != "Передать"
		or controller._cell_menu.is_item_disabled(1)):
		_fail("ПКМ по получателю не открыл «Передать»: окно %s, цель %d, ожидалась %d" %
			[controller._cell_menu.visible, controller._transfer_target_id, nearby.id])
		return
	controller._cell_menu.id_pressed.emit(controller._cell_menu.get_item_id(1))
	for frame in range(4):
		await process_frame
	if not controller._cell_menu.visible or controller._cell_menu.get_item_metadata(1) != id:
		_fail("Выбор «Передать» не показал нужное рубило")
		return
	if not await _capture(review_dir.path_join("04_transfer_menu.png")):
		_fail("Не удалось сохранить кадр контекстного меню")
		return
	controller._cell_menu.id_pressed.emit(controller._cell_menu.get_item_id(1))
	controller._cell_menu.hide()
	_step(game.simulation)
	if not movement.is_moving(hero.id) or system.get_item(id).owner_id != hero.id:
		_fail("Предмет должен остаться у героя на первом тике подхода")
		return
	for tick in range(160):
		if system.get_item(id).owner_id == nearby.id:
			break
		_step(game.simulation)
	if system.get_item(id).owner_id != nearby.id or system.equipped_id(hero.id) != -1:
		_fail("Контекстное меню не передало тот же экземпляр")
		return
	_click_recipient(renderer, nearby)
	if not controller._cell_menu.visible or controller._transfer_target_id != nearby.id:
		_fail("При повторном ПКМ должна открыться передача сырья")
		return
	controller._cell_menu.id_pressed.emit(controller._cell_menu.get_item_id(1))
	for frame in range(2):
		await process_frame
	var choice: Variant = controller._cell_menu.get_item_metadata(2)
	if not choice is Array or choice != [ResourceData.ResourceType.WOOD, 1.75]:
		_fail("В списке передачи нет всего дробного запаса древесины")
		return
	controller._cell_menu.id_pressed.emit(controller._cell_menu.get_item_id(2))
	_step(game.simulation)
	if nearby.inventory.get_amount(ResourceData.ResourceType.WOOD) != 1.75 or hero.inventory.has_amount(ResourceData.ResourceType.WOOD, 0.01):
		_fail("Дробное сырьё не передано")
		return
	var recipient_id := nearby.id
	var test_slot := review_dir.get_base_dir().path_join("technical/item_test_save.json")
	game.save_slot = SaveSlot.new(test_slot)
	game._save_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	game._load_game()
	var restored: CommandProcessor.ItemSystem.Item = game.command_processor.items.get_item(id)
	var receiver: CharacterData = game.character_registry.get_character(recipient_id)
	if (not game.save_slot.error.is_empty() or restored == null or restored.owner_id != recipient_id
		or receiver.inventory.get_amount(ResourceData.ResourceType.WOOD) != 1.75):
		_fail("Предмет не восстановлен с тем же владельцем")
		return
	game.character_inspector.select_character(game.character_registry.get_character(recipient_id))
	if not await _capture(review_dir.path_join("02_transferred_and_loaded.png")):
		_fail("Кадр получателя не сохранился")
		return
	var report := FileAccess.open(review_dir.path_join("03_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не удалось сохранить протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "item": str(id), "owner_before": str(hero.id), "owner_after_load": str(recipient_id),
		"debug_slot": true, "equip": true, "unequip": true, "context_menu_transfer": true, "save_and_load": true,
		"approach_before_transfer": true, "wood_transferred": 1.75,
		"default_save_untouched": true
	}, "	"))
	report.close()
	print("ITEM-001 UI and isolated save: OK")
	quit(0)


func _click_recipient(renderer: CharacterRenderer, recipient: CharacterData) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = renderer.get_global_transform_with_canvas() * renderer.visual_position(recipient)
	print("ПКМ по получателю: ", click.position)
	click.global_position = click.position
	root.push_input(click)


func _step(simulation: SimulationRunner) -> void:
	simulation.set_paused(false)
	simulation.update(SimulationCore.TICK_INTERVAL)
	simulation.set_paused(true)


func _capture(path: String) -> bool:
	for index in range(4):
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image.save_png(path) == OK and Image.load_from_file(path).get_data() == image.get_data()


func _find_button(node: Node, label: String) -> Button:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text == label:
			return button
	return null


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
