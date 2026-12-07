extends SceneTree

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.npc_behavior_system.trace_actions = false
	Engine.max_fps = 60
	for window_size: Vector2i in [Vector2i(1152, 648), Vector2i(520, 360), Vector2i(1280, 500)]:
		root.size = window_size
		await process_frame
		await process_frame
		var sizing: Rect2 = root.get_visible_rect()
		var panels: Array[Control] = [
			game.save_controls.get_child(0), game.time_controls.get_child(0).get_child(0),
			game.character_inspector._panel, game.resource_inspector._panel, game.player_hud._panel,
		]
		_check_layout(sizing, panels)
		_key(KEY_F4)
		await process_frame
		_check_layout(sizing, [panels[0], panels[1], game.needs_inspector._panel, panels[4]])
		_key(KEY_F1)
		_check(not game.needs_inspector._panel.visible and game.character_inspector._panel.visible,
			"F1 закрывает F4 и показывает героя")
		print("QA layout physical=", window_size, " logical=", sizing.size)

	root.size = Vector2i(1152, 648)
	await process_frame
	await process_frame
	var scroll: ScrollContainer = game.character_inspector._scroll
	var scale_before: Vector2 = game.world_renderer.scale
	for count in range(5):
		_mouse(scroll.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await process_frame
	await process_frame
	_check(scroll.scroll_vertical > 0 and game.world_renderer.scale == scale_before,
		"Колесо прокручивает инспектор и не меняет масштаб карты")
	_key(KEY_F2)
	_check(game.world_renderer.scale != scale_before, "F2 приближает героя")
	_key(KEY_F3)
	_key(KEY_HOME)

	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	_key(KEY_F4)
	var needs: NeedsInspector = game.needs_inspector
	for index in range(needs._character_ids.size()):
		if needs._character_ids[index] != hero.id:
			needs._character_selector.select(index)
			needs._character_selector.item_selected.emit(index)
			break
	var selected: int = needs._character_ids[needs._character_selector.selected]
	_key(KEY_F4)
	_key(KEY_F4)
	_check(selected != hero.id and needs._character_ids[needs._character_selector.selected] == selected,
		"F4 сохраняет выбранного NPC отдельно от героя")
	_key(KEY_F1)

	var target: Vector2 = _walkable_screen_target(game, hero)
	var runner: SimulationRunner = game.simulation
	_check(target != Vector2.ZERO, "Достижимая клетка в открытой части карты")
	if target != Vector2.ZERO:
		_mouse(target, MOUSE_BUTTON_RIGHT)
		runner.update(SimulationCore.TICK_INTERVAL)
		_check(game.movement_system.is_moving(hero.id), "ПКМ запускает движение по маршруту")
		_mouse(target, MOUSE_BUTTON_RIGHT, true)
		_check(game.player_controller._cell_menu.visible, "Ctrl + ПКМ открывает меню, не отправляя команду")
		game.player_controller._cell_menu.hide()
		_key(KEY_S)
		runner.update(SimulationCore.TICK_INTERVAL)
		_check(not game.movement_system.is_moving(hero.id), "S отменяет движение")

	await _check_water_ui(game, hero)

	var directory: String = OS.get_environment("TEMP")
	if directory.is_empty():
		directory = "user://"
	var path: String = directory.path_join("qa-gui-slot-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	game.save_slot = SaveSlot.new(path)
	_key(KEY_SPACE)
	_key(KEY_3)
	var saved_tick: int = runner.get_current_tick()
	var controls: SaveControls = game.save_controls
	var buttons: HBoxContainer = controls.get_child(0).get_child(0).get_child(0)
	var save_button: Button = buttons.get_child(0)
	var load_button: Button = buttons.get_child(1)
	_mouse(save_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await process_frame
	await process_frame
	_check(FileAccess.file_exists(path) and runner._pending.is_empty(), "Клик сохранения пишет только временный QA-слот")
	_mouse(load_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await process_frame
	_check(controls._confirmation.visible and game.simulation == runner, "Клик загрузки ожидает подтверждения")
	controls._confirmation.get_ok_button().pressed.emit()
	await process_frame
	await process_frame
	_check(game.simulation != runner and game.simulation.is_paused() and game.simulation.get_speed() == 5.0
		and game.simulation.get_current_tick() == saved_tick, "Загрузка сохраняет паузу, скорость и тик")
	_key(KEY_F4)
	_check(game.needs_inspector._panel.visible and game.player_controller.simulation == game.simulation,
		"Инспектор и контроллер переподключены после загрузки")
	_key(KEY_F1)
	_key(KEY_F2)
	_check(game.character_inspector._panel.visible, "Камера и F1 работают после загрузки")
	DirAccess.remove_absolute(path)

	runner = game.simulation
	game.npc_behavior_system.trace_actions = false
	runner.set_paused(false)
	game.set_process(true)
	for speed: float in [1.0, 5.0]:
		runner.set_speed(speed)
		for frame in range(30):
			await process_frame
		var start: int = Time.get_ticks_usec()
		var previous: int = start
		var frames := PackedFloat64Array()
		var tick_at_start: int = runner.get_current_tick()
		var debt: float = 0.0
		for frame in range(180):
			await process_frame
			var now: int = Time.get_ticks_usec()
			frames.append((now - previous) / 1000.0)
			previous = now
			debt = maxf(debt, runner._clock._accumulator)
		frames.sort()
		print("QA render ", JSON.stringify({
			"speed": speed, "frames": frames.size(), "fps": frames.size() * 1000000.0 / (previous - start),
			"frame_p95_ms": frames[170], "max_frame_ms": frames[-1],
			"ticks": runner.get_current_tick() - tick_at_start, "max_debt_ticks": floori(debt / SimulationCore.TICK_INTERVAL),
		}))
	print("QA GUI failures: ", _failures)
	quit(0 if _failures == 0 else 1)


func _check_water_ui(game: Node2D, hero: CharacterData) -> void:
	var queue: ActionQueueSystem = game.command_processor.action_queue
	var source: Vector2i = queue.drinking.source_for_shore(queue.drinking.nearest_shore(hero.position))
	_check(source != WaterMap.INVALID_CELL, "У героя есть пресная вода")
	if source == WaterMap.INVALID_CELL:
		return
	game.resource_inspector._show_cell(source.x, source.y)
	_check("Пресная вода" in game.resource_inspector._label.text, "Инспектор клетки показывает тип воды")
	var local_point: Vector2 = GatherSystem.cell_center(source)
	var camera: WorldCameraController = game.camera_controller
	var zoom: float = game.world_renderer.scale.x
	camera._apply_view(zoom, WorldCameraController.calculate_center_offset(local_point, root.get_visible_rect().size, zoom))
	await process_frame
	var screen: Vector2 = game.player_controller.get_global_transform_with_canvas() * local_point
	_mouse(screen, MOUSE_BUTTON_RIGHT, true)
	var menu: PopupMenu = game.player_controller._cell_menu
	var item: int = menu.get_item_index(PlayerController.MENU_DRINK)
	var opened: bool = menu.visible and item >= 0 and not menu.is_item_disabled(item)
	_check(opened, "Ctrl + ПКМ на пресном источнике открывает действие питья")
	if not opened:
		return
	menu.id_pressed.emit(PlayerController.MENU_DRINK)
	menu.hide()
	var action: CharacterAction
	for tick in range(250):
		game.simulation.update(SimulationCore.TICK_INTERVAL)
		action = queue.get_recovery_action(hero.id)
		if action != null and action.phase == CharacterAction.Phase.RECOVER:
			break
	game.player_hud._refresh()
	_check("Пьёт воду" in game.player_hud._hint_label.text
		and "Пьёт воду" in game.character_inspector.get_activity_text(hero),
		"HUD и инспектор показывают питьё героя")
	_key(KEY_S)
	game.simulation.update(SimulationCore.TICK_INTERVAL)


func _walkable_screen_target(game: Node2D, hero: CharacterData) -> Vector2:
	for y in range(150, 415, 20):
		for x in range(390, 750, 20):
			var screen := Vector2(x, y)
			var point: Vector2 = game.player_controller.make_canvas_position_local(screen)
			if point.distance_to(hero.position) > MovementSystem.TILE_SIZE and not 					game.movement_system.navigation.find_path(hero.position, point).is_empty():
				return screen
	return Vector2.ZERO


func _check_layout(bounds: Rect2, panels: Array[Control]) -> void:
	for index in range(panels.size()):
		var rect: Rect2 = panels[index].get_global_rect()
		_check(bounds.encloses(rect), "Панель внутри окна: %s %s" % [panels[index].get_path(), rect])
		for other in range(index):
			_check(not rect.intersects(panels[other].get_global_rect()), "Панели не пересекаются: %s / %s" %
				[panels[index].get_path(), panels[other].get_path()])


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _mouse(point: Vector2, button: MouseButton, ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.ctrl_pressed = ctrl
		event.pressed = pressed
		root.push_input(event, true)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error(label)
