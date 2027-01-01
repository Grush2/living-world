extends SceneTree

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	game.set_process(false)
	game.npc_behavior_system.trace_actions = false
	Engine.max_fps = 60
	for window_size: Vector2i in [Vector2i(1152, 648), Vector2i(520, 360), Vector2i(1280, 500), Vector2i(2400, 1350)]:
		root.size = window_size
		await process_frame
		await process_frame
		var sizing: Rect2 = root.get_visible_rect()
		var panels: Array[Control] = [
			game.save_controls.get_child(0), game.time_controls._panel,
			game.character_inspector._panel, game.resource_inspector._panel, game.player_hud._panel,
		]
		_check_layout(sizing, panels)
		_key(KEY_F4)
		await process_frame
		_check_layout(sizing, [panels[0], panels[1], game.needs_inspector._panel, panels[4]])
		_key(KEY_F1)
		_check(not game.needs_inspector._panel.visible and game.character_inspector._panel.visible,
			"F1 закрывает F4 и показывает героя")
		await _check_menu_at_edge(game)
		print("QA layout physical=", window_size, " logical=", sizing.size)

	root.size = Vector2i(1152, 648)
	await process_frame
	await process_frame
	var scroll: ScrollContainer = game.character_inspector._scroll
	_key(KEY_HOME)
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

	await _check_context_menu(game, hero)
	await _check_keyboard_focus(game, hero)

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

	_key(KEY_F2)
	await _check_water_ui(game, hero)
	_check_resource_inspector(game, hero)

	var directory: String = OS.get_environment("TEMP")
	if directory.is_empty():
		directory = "user://"
	var path: String = directory.path_join("qa-gui-slot-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	game.save_slot = SaveSlot.new(path)
	_key(KEY_SPACE)
	_key(KEY_3)
	var saved_tick: int = runner.get_current_tick()
	var saved_target: Vector2 = _walkable_screen_target(game, hero)
	_mouse(saved_target, MOUSE_BUTTON_RIGHT)
	var pending_count: int = runner._pending.size()
	_check(pending_count == 1, "ПКМ на паузе оставляет ожидающую команду")
	var controls: SaveControls = game.save_controls
	_key(KEY_ESCAPE)
	await process_frame
	_check(paused and controls._overlay.visible, "Esc открывает меню и ставит дерево игры на паузу")
	var save_button := controls.save_button
	var load_button := controls.load_button
	_mouse(save_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await process_frame
	await process_frame
	_check(FileAccess.file_exists(path) and runner._pending.size() == pending_count, "Клик сохраняет очередь во временный QA-слот")
	_mouse(load_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await process_frame
	_check(controls._confirmation.visible and game.simulation == runner, "Клик загрузки ожидает подтверждения")
	_mouse(Vector2(900, 410), MOUSE_BUTTON_RIGHT)
	_key(KEY_E)
	_key(KEY_S)
	_key(KEY_1)
	_check(controls._confirmation.visible and not game.player_controller._cell_menu.visible
		and runner._pending.size() == pending_count and runner.is_paused() and runner.get_speed() == 5.0,
		"Окно загрузки перехватывает команды карты и клавиши времени")
	controls._confirmation.get_ok_button().pressed.emit()
	for frame in 6:
		await process_frame
	_check(game.simulation != runner and game.simulation.is_paused() and game.simulation.get_speed() == 5.0
		and game.simulation.get_current_tick() == saved_tick, "Загрузка сохраняет паузу, скорость и тик")
	_check(pending_count == 1 and game.simulation._pending.size() == pending_count and game.simulation._pending[0].command is MovementCommand,
		"Загрузка восстанавливает команду ПКМ из очереди")
	_key(KEY_ESCAPE)
	_check(not paused and not controls._overlay.visible and game.simulation.is_paused(),
		"Возобновление сохраняет паузу игрового времени")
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


func _check_menu_at_edge(game: Node2D) -> void:
	var controller: PlayerController = game.player_controller
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	var old_offset: Vector2 = game.world_renderer.position
	var point: Vector2 = root.get_visible_rect().get_center() - Vector2(40, 100)
	var hero_screen: Vector2 = controller.get_global_transform_with_canvas() * hero.position
	game.world_renderer.position += point - hero_screen
	_motion(point)
	_key(KEY_E)
	await process_frame
	var menu: PopupMenu = controller._cell_menu
	var transform: Transform2D = Transform2D.IDENTITY if menu.is_embedded() else root.get_screen_transform()
	var bounds: Rect2 = transform * root.get_visible_rect()
	_check(menu.visible and menu.position == Vector2i(transform * point + Vector2(8, 8)),
		"В центре окна меню открывается сразу справа и ниже курсора")
	_key(KEY_ESCAPE)
	await process_frame
	var edge: Vector2 = root.get_visible_rect().end - Vector2(3, 3)
	game.world_renderer.position += edge - point
	_motion(edge)
	_key(KEY_E)
	await process_frame
	var menu_rect := Rect2(Vector2(menu.position), Vector2(menu.size))
	_check(menu.visible and bounds.grow(1.0).encloses(menu_rect), "Меню клетки помещается у нижнего правого края")
	_key(KEY_ESCAPE)
	game.world_renderer.position = old_offset


func _check_keyboard_focus(game: Node2D, hero: CharacterData) -> void:
	var point: Vector2 = _walkable_screen_target(game, hero)
	var controller: PlayerController = game.player_controller
	var menu: PopupMenu = controller._cell_menu
	var passive := Button.new()
	passive.position = Vector2(700, 30)
	root.add_child(passive)
	passive.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.physical_keycode == KEY_E:
			passive.accept_event()
	)
	passive.grab_focus()
	for logical: Key in [KEY_E, 0x423 as Key]:
		_motion(point)
		_key(KEY_E, logical != KEY_E, logical)
		_check(menu.visible and controller._menu_append == (logical != KEY_E),
			"Физическая E открывает меню при фокусе обычного контрола, логический код %d" % logical)
		_key(KEY_ESCAPE)
		await process_frame
		passive.grab_focus()
	passive.free()
	_motion(point)
	_key(KEY_PAUSE, false, KEY_E)
	_check(menu.visible and not controller._menu_append, "Виртуальная E открывает меню с ошибочным физическим кодом Pause")
	_key(KEY_ESCAPE)
	await process_frame
	_motion(point)
	_key(KEY_PAUSE, true, KEY_E)
	_check(menu.visible and controller._menu_append, "Виртуальная Shift + E открывает меню в режиме очереди")
	_key(KEY_ESCAPE)
	await process_frame

	var editor := LineEdit.new()
	editor.position = Vector2(700, 30)
	root.add_child(editor)
	editor.grab_focus()
	_motion(point)
	_key(KEY_E, false, 0x423 as Key)
	_key(KEY_S, false, 0x42B as Key)
	var paused: bool = game.simulation.is_paused()
	_key(KEY_SPACE)
	_key(KEY_F4)
	_check(not menu.visible and game.simulation._pending.is_empty() and editor.text == "уы",
		"При фокусе поля ввода кириллические буквы вводятся как текст")
	_check(game.simulation.is_paused() == paused and not game.needs_inspector._panel.visible,
		"Поле ввода блокирует клавиши времени и инспектора")
	editor.free()

	for append: bool in [false, true]:
		_mouse(point, MOUSE_BUTTON_RIGHT, true, append)
		_check(menu.visible and controller._menu_append == append, "Ctrl + ПКМ открывает меню с режимом %s" % str(append))
		_key(KEY_ESCAPE)
		await process_frame


func _check_water_ui(game: Node2D, hero: CharacterData) -> void:
	var queue: ActionQueueSystem = game.command_processor.action_queue
	var source: Vector2i = queue.drinking.source_for_shore(queue.drinking.nearest_shore(hero.position))
	_check(source != WaterMap.INVALID_CELL, "У героя есть пресная вода")
	if source == WaterMap.INVALID_CELL:
		return
	game.resource_inspector._show_cell(source.x, source.y)
	_check("Пресная вода" in game.resource_inspector._label.text, "Инспектор клетки показывает тип воды")
	var local_point: Vector2 = GatherSystem.cell_center(source)
	var screen: Vector2 = game.player_controller.get_global_transform_with_canvas() * local_point
	# Подводим клетку под центр окна, чтобы панели не перехватили тестовый клик.
	var center: Vector2 = root.get_visible_rect().get_center()
	var previous_offset: Vector2 = game.world_renderer.position
	game.world_renderer.position += center - screen
	await process_frame
	screen = game.player_controller.get_global_transform_with_canvas() * local_point
	_mouse(screen, MOUSE_BUTTON_RIGHT)
	game.world_renderer.position = previous_offset
	var runner: SimulationRunner = game.simulation
	_check(runner._pending.size() == 1 and runner._pending[0].command is DrinkCommand, "ПКМ на пресной воде ставит питьё")
	if runner._pending.is_empty():
		return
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


func _check_context_menu(game: Node2D, hero: CharacterData) -> void:
	var point: Vector2 = _walkable_screen_target(game, hero)
	_check(point != Vector2.ZERO, "Для проверки меню доступна проходимая клетка")
	if point == Vector2.ZERO:
		return
	var controller: PlayerController = game.player_controller
	var runner: SimulationRunner = game.simulation
	var menu: PopupMenu = controller._cell_menu
	var world_point: Vector2 = controller.make_canvas_position_local(point)
	var cell: Vector2i = controller._to_cell(world_point)
	for offset in range(40):
		_motion(point + Vector2(offset, 0))
	await process_frame
	_check(runner._pending.is_empty() and not controller._context_hint.text.contains("Переместиться"),
		"Движение курсора обновляет подсказку без постановки команд")
	_motion(point)
	_key(KEY_E, true)
	_check(menu.visible and controller._menu_cell == cell and controller._menu_append and menu.get_item_id(0) == PlayerController.MENU_MOVE,
		"Shift + E открывает меню с фиксированной целью в режиме очереди")
	if not menu.visible:
		return
	_motion(Vector2(580, 390))
	menu.set_focused_item(menu.get_item_index(PlayerController.MENU_MOVE))
	_key(KEY_ENTER)
	await process_frame
	var pending: SimulationCommand = runner._pending[0].command if not runner._pending.is_empty() else null
	_check(not menu.visible and pending is MovementCommand and pending.append_to_queue
		and pending.target_position == GatherSystem.cell_center(cell),
		"Отпускание Shift и смена позиции курсора сохраняют цель и режим меню")
	runner.update(SimulationCore.TICK_INTERVAL)

	# Наблюдение за NPC не меняет адресата самих команд.
	_key(KEY_F4)
	var npc_selected: bool = false
	for index in range(game.needs_inspector._character_ids.size()):
		if game.needs_inspector._character_ids[index] != hero.id:
			game.needs_inspector._character_selector.select(index)
			game.needs_inspector._character_selector.item_selected.emit(index)
			npc_selected = true
			break
	_mouse(point, MOUSE_BUTTON_RIGHT, false, true)
	pending = runner._pending[0].command if not runner._pending.is_empty() else null
	_check(npc_selected and pending is MovementCommand and pending.character_id == hero.id and pending.append_to_queue,
		"Shift + ПКМ добавляет действие героя, пока F4 показывает NPC")
	runner.update(SimulationCore.TICK_INTERVAL)
	_key(KEY_F1)

	_motion(point)
	_key(KEY_E)
	_check(menu.visible and not controller._menu_append and menu.get_item_id(0) == PlayerController.MENU_MOVE, "E открывает меню без лишнего заголовка")
	if menu.visible:
		await process_frame
		await process_frame
		var move_index: int = menu.get_item_index(PlayerController.MENU_MOVE)
		var mouse_target: Vector2 = _find_menu_item(menu, move_index)
		_check(mouse_target != Vector2.ZERO, "Пункт движения найден событиями движения мыши")
		if mouse_target != Vector2.ZERO:
			_mouse(mouse_target, MOUSE_BUTTON_LEFT, false, true)
			await process_frame
			pending = runner._pending[0].command if not runner._pending.is_empty() else null
			_check(not menu.visible and pending is MovementCommand and pending.append_to_queue,
				"Shift + щелчок по пункту обычного меню добавляет команду")
	runner.update(SimulationCore.TICK_INTERVAL)
	menu.hide()

	_motion(point)
	_key(KEY_E)
	_key(KEY_ESCAPE)
	await process_frame
	_check(not menu.visible and runner._pending.is_empty(), "Esc закрывает меню без команды")
	_motion(point)
	_key(KEY_E)
	await process_frame
	_mouse(Vector2(1000, 60), MOUSE_BUTTON_RIGHT)
	await process_frame
	_check(not menu.visible and runner._pending.is_empty(), "ПКМ вне меню закрывает его без щелчка по миру")
	var hud: Vector2 = game.player_hud._panel.get_global_rect().get_center()
	_mouse(hud, MOUSE_BUTTON_RIGHT)
	_motion(hud)
	_key(KEY_E)
	_check(not menu.visible and runner._pending.is_empty(), "HUD блокирует ПКМ и меню по E")
	_key(KEY_S)
	runner.update(SimulationCore.TICK_INTERVAL)
	_check(game.command_processor.action_queue.get_action_count(hero.id) == 0, "S очищает очередь после контекстных действий")


func _find_menu_item(menu: PopupMenu, item: int) -> Vector2:
	var to_logical: Transform2D = Transform2D.IDENTITY if menu.is_embedded() else root.get_screen_transform().affine_inverse()
	for y in range(6, menu.size.y - 3, 3):
		var point: Vector2 = to_logical * (Vector2(menu.position) + Vector2(menu.size.x / 2.0, y))
		_motion(point)
		if menu.get_focused_item() == item:
			return point
	return Vector2.ZERO


func _check_resource_inspector(game: Node2D, hero: CharacterData) -> void:
	var cell: Vector2i = hero.get_cell()
	var resources: ResourceData = game.resources
	var food: int = ResourceData.ResourceType.WILD_FOOD
	resources.set_initial_amount(cell.x, cell.y, food, 1.0)
	resources.extract(cell.x, cell.y, food, 1.0)
	game.resource_inspector._show_cell(cell.x, cell.y)
	var description: String = game.resource_inspector._label.text
	_check("Ягоды: 0 / 1 · 0%" in description and "Полное восстановление за 100 с" in description,
		"Инспектор сохраняет строку истощённого источника и показывает скорость")
	for i in range(ResourceData.REGROWTH_INTERVAL * 3):
		game.simulation.update(SimulationCore.TICK_INTERVAL)
	game.resource_inspector._show_cell(cell.x, cell.y)
	_check(game.resource_inspector._label.text != description, "Инспектор показывает восстановившийся запас")


func _walkable_screen_target(game: Node2D, hero: CharacterData) -> Vector2:
	for y in range(150, 415, 20):
		for x in range(390, 750, 20):
			var screen := Vector2(x, y)
			var point: Vector2 = game.player_controller.make_canvas_position_local(screen)
			if game.character_renderer.find_character_at(point) != null:
				continue
			if point.distance_to(hero.position) > MovementSystem.TILE_SIZE and not game.movement_system.navigation.find_path(hero.position, point).is_empty():
				return screen
	return Vector2.ZERO


func _check_layout(bounds: Rect2, panels: Array[Control]) -> void:
	for index in range(panels.size()):
		var rect: Rect2 = panels[index].get_global_rect()
		_check(bounds.encloses(rect), "Панель внутри окна: %s %s" % [panels[index].get_path(), rect])
		for other in range(index):
			_check(not rect.intersects(panels[other].get_global_rect()), "Панели не пересекаются: %s / %s" %
				[panels[index].get_path(), panels[other].get_path()])


func _key(code: Key, shift: bool = false, logical: Key = KEY_NONE) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code if logical == KEY_NONE else logical
		if logical in [0x423, 0x42B]:
			event.unicode = logical if shift else logical + 0x20
		event.pressed = pressed
		event.shift_pressed = pressed and shift
		root.push_input(event, true)


func _mouse(point: Vector2, button: MouseButton, ctrl: bool = false, shift: bool = false, viewport: Viewport = root) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.pressed = pressed
		viewport.push_input(event, true)


func _motion(point: Vector2, viewport: Viewport = root) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = Vector2(0, 3)
	event.velocity = Vector2(0, 180)
	viewport.push_input(event, true)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error(label)
