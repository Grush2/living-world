extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/title_screen.tscn")
	await scene_changed
	var title := current_scene as SaveControls
	_check(title.new_game_button.is_visible_in_tree() and not paused, "Новая игра из главного меню")
	_check(title.load_button.disabled == not FileAccess.file_exists(SaveSlot.DEFAULT_PATH), "Доступность загрузки по файлу")
	await _capture("01_title")
	_check(not title.new_game_button.has_focus(), "При запуске кнопка без обводки фокуса")
	title.new_game_button.pressed.emit()
	_check(is_instance_valid(title.loading), "Есть экран создания мира")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().is_empty():
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("00_loading.png"))
	await scene_changed
	await _wait_for_world()
	var game := current_scene
	var controls: SaveControls = game.save_controls
	var temporary_path := "user://test-menu-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.save_slot = SaveSlot.new(temporary_path)
	_key(KEY_ESCAPE)
	_check(paused and controls._overlay.visible, "Esc открыл меню")
	var saved_tick: int = game.simulation.get_current_tick()
	await create_timer(0.25).timeout
	_check(game.simulation.get_current_tick() == saved_tick, "В меню время мира остановлено")
	await _capture("02_pause")
	controls.save_button.pressed.emit()
	await process_frame
	_check(FileAccess.file_exists(temporary_path), "Сохранение в меню")
	var runner: SimulationRunner = game.simulation
	controls.load_button.pressed.emit()
	_check(controls._confirmation.visible and game.simulation == runner, "Подтверждение загрузки")
	controls._confirmation.get_ok_button().pressed.emit()
	_check(is_instance_valid(controls.loading), "При загрузке виден экран ожидания")
	for frame in 6:
		await process_frame
	_check(game.simulation != runner and paused and game.simulation.get_current_tick() == saved_tick,
		"Загрузка в меню сохраняет паузу и восстанавливает мир")
	controls.settings_button.pressed.emit()
	_check(controls._settings.visible and not controls._menu.visible, "Настройки")
	_key(KEY_ESCAPE)
	_check(not controls._settings.visible and paused, "Возврат из настроек в меню")
	controls.resume_button.pressed.emit()
	_check(not paused and not controls._overlay.visible, "Возобновление")
	_key(KEY_ESCAPE)
	controls.title_button.pressed.emit()
	_check(controls._leave_confirmation.visible, "Подтверждение перед выходом из мира")
	controls._leave_confirmation.get_ok_button().pressed.emit()
	await scene_changed
	_check(current_scene is SaveControls and not paused, "Возвращение в главное меню")
	var next_title := current_scene as SaveControls
	next_title.new_game_button.pressed.emit()
	await scene_changed
	await _wait_for_world()
	_check(current_scene.simulation != runner and current_scene.simulation.get_current_tick() <= 1,
		"Новый мир без перезапуска приложения")
	DirAccess.remove_absolute(temporary_path)
	print("Pause menu failures: ", failures)
	quit(0 if failures == 0 else 1)


func _wait_for_world() -> void:
	var steps := 0
	var last := -1.0
	var captured := false
	for frame in 240:
		var screen := root.get_node_or_null("WorldLoading") as SaveControls.LoadingScreen
		if screen == null:
			break
		_check(screen.bar.value >= last, "Индикатор не откатывается")
		if screen.bar.value > last:
			steps += 1
			last = screen.bar.value
		if screen.bar.ratio >= 0.4 and not captured and DisplayServer.get_name() != "headless":
			captured = true
			await RenderingServer.frame_post_draw
			if not OS.get_cmdline_user_args().is_empty():
				var path := OS.get_cmdline_user_args()[0].path_join("04_stages.png")
				_check(root.get_texture().get_image().save_png(path) == OK, "Снимок прогресса")
		await process_frame
	_check(steps >= 3 and not root.has_node("WorldLoading"), "Индикатор сменил этапы и закрылся")


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key)


func _capture(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	for index in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var png := args[0].path_join(name + ".png")
	var image := root.get_texture().get_image()
	_check(image.save_png(png) == OK and Image.load_from_file(png).get_data() == image.get_data(), name)


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
