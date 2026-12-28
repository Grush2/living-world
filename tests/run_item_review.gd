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
	for index in range(panel._recipient.item_count):
		if panel._recipient.get_item_metadata(index) == nearby.id:
			panel._recipient.select(index)
			break
	panel._transfer.pressed.emit()
	_step(game.simulation)
	if system.get_item(id).owner_id != nearby.id or system.equipped_id(hero.id) != -1:
		_fail("Кнопка передачи не перенесла тот же экземпляр")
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
	if not game.save_slot.error.is_empty() or restored == null or restored.owner_id != recipient_id:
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
		"debug_slot": true, "equip": true, "unequip": true, "transfer": true, "save_and_load": true,
		"default_save_untouched": true
	}, "	"))
	report.close()
	print("ITEM-001 UI and isolated save: OK")
	quit(0)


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
